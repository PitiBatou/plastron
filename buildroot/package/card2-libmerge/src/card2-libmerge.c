/* SPDX-License-Identifier: GPL-3.0-or-later */
/*
 * card2-libmerge: merges card 1's TortOS library.db into card 2's, for the
 * RG ARC-S's second SD card (card2-migrate runs it for .userdata/shared).
 *
 *   card2-libmerge CARD1_DB CARD2_DB                what would change
 *   card2-libmerge --write BACKUPS CARD1_DB CARD2_DB   merge it
 *
 * library.db is a database, not a file to copy: SQLite in WAL mode, where the
 * newest rows live in library.db-wal beside it. Copying one card's -wal next
 * to the other card's library.db would replay its pages onto the wrong file,
 * and keeping card 2's file whole would lose what this ARC-S recorded on
 * card 1. So it is merged row by row, by what each row is (TortOS's keys:
 * src/db.c, stats.c, cheevos.c, favorites.c, platform.c, main.c):
 *
 *   sess.<start>.<clock>.<tag>\t<file>   play sessions, one row each, so
 *            card 1's are added and each game's play time is the sum of both
 *            cards'. The same key on both is the same session: the longer kept
 *   fav.<tag>\t<file>                    favourites: added
 *   chv.<game>.<id>                      earned achievements, "s" sent or
 *            "p" pending: added, and "s" wins over "p" (a pending one card 1
 *            already sent isn't sent again)
 *   museart.<dir>, the games table       added; a different one keeps card 2's
 *   coreopt.*, turbo.*, anything else    added; a different one keeps card
 *            2's, and each difference is listed
 *
 * Card 1's database is only read. Before writing, both are saved whole into
 * BACKUPS (VACUUM INTO: one file each, with no -wal to go astray), and
 * card 2's is checked before and after. Nothing may have card 2's database
 * open meanwhile: card2-migrate refuses to write while TortOS, diatom or
 * Muse runs, and asks for TortOS to be stopped first.
 */
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#include <sqlite3.h>

#define SHOW_MAX 20
#define GAME_COLS "folder, file, year, publisher, developer, players, genres," \
                  " esrb, note, synopsis, scraped"

enum { C_SESS, C_FAV, C_CHV, C_ART, C_OPT, C_OTHER, C_N };
static const char *const CLASS_NAME[C_N] = {
	"play sessions", "favourites", "achievements", "Muse album art",
	"core options and turbo", "other settings",
};

static struct {
	int added, same, kept, taken;
	long secs;          /* sessions: card 1's play time added */
	int shown;
} g_c[C_N];

static sqlite3 *g_db;
static bool g_write;

static void die(const char *what)
{
	fprintf(stderr, "card2-libmerge: %s%s%s\n", what, g_db ? ": " : "",
	        g_db ? sqlite3_errmsg(g_db) : "");
	exit(1);
}

static int classify(const char *key)
{
	if (!strncmp(key, "sess.", 5)) return C_SESS;
	if (!strncmp(key, "fav.", 4)) return C_FAV;
	if (!strncmp(key, "chv.", 4)) return C_CHV;
	if (!strncmp(key, "museart.", 8)) return C_ART;
	if (!strncmp(key, "coreopt.", 8) || !strncmp(key, "turbo.", 6)) return C_OPT;
	return C_OTHER;
}

/* Keys hold tabs (tag\tfile); shown as " / " */
static void show(const char *s)
{
	for (; *s; s++)
		if (*s == '\t') fputs(" / ", stdout);
		else putchar(*s);
}

static void exec(const char *sql)
{
	char *err = NULL;
	if (sqlite3_exec(g_db, sql, NULL, NULL, &err) != SQLITE_OK) {
		fprintf(stderr, "card2-libmerge: %s: %s\n", sql, err ? err : "?");
		exit(1);
	}
}

static sqlite3_stmt *prep(const char *sql)
{
	sqlite3_stmt *st;
	if (sqlite3_prepare_v2(g_db, sql, -1, &st, NULL) != SQLITE_OK) die(sql);
	return st;
}

static void set(const char *key, const char *value)
{
	static sqlite3_stmt *st;

	if (!g_write) return;
	if (!st) st = prep("INSERT OR REPLACE INTO main.settings(key, value) VALUES(?, ?);");
	sqlite3_bind_text(st, 1, key, -1, SQLITE_TRANSIENT);
	sqlite3_bind_text(st, 2, value, -1, SQLITE_TRANSIENT);
	if (sqlite3_step(st) != SQLITE_DONE) die("writing a setting");
	sqlite3_reset(st);
}

static void check(const char *schema, const char *who)
{
	char sql[64];
	sqlite3_stmt *st;
	const char *r = NULL;

	snprintf(sql, sizeof sql, "PRAGMA %s.quick_check;", schema);
	st = prep(sql);
	if (sqlite3_step(st) != SQLITE_ROW || !(r = (const char *)sqlite3_column_text(st, 0)) ||
	    strcmp(r, "ok")) {
		fprintf(stderr, "card2-libmerge: %s's library.db fails its check (%s); nothing done\n",
		        who, r ? r : sqlite3_errmsg(g_db));
		exit(1);
	}
	sqlite3_finalize(st);
}

static int count(const char *sql)
{
	sqlite3_stmt *st = prep(sql);
	int n = sqlite3_step(st) == SQLITE_ROW ? sqlite3_column_int(st, 0) : -1;
	sqlite3_finalize(st);
	return n;
}

static void pending(const char *when)
{
	printf("Achievements %s: card 1 %d earned, %d pending (not yet sent); card 2 %d earned, %d pending\n",
	       when,
	       count("SELECT count(*) FROM c1.settings WHERE key LIKE 'chv.%';"),
	       count("SELECT count(*) FROM c1.settings WHERE key LIKE 'chv.%' AND value = 'p';"),
	       count("SELECT count(*) FROM main.settings WHERE key LIKE 'chv.%';"),
	       count("SELECT count(*) FROM main.settings WHERE key LIKE 'chv.%' AND value = 'p';"));
}

static void listed(int c, const char *key, const char *v1, const char *v2, const char *verdict)
{
	if (g_c[c].shown++ >= SHOW_MAX) return;
	printf("  %s: ", CLASS_NAME[c]);
	show(key);
	if (v2) {
		fputs(": card 1 \"", stdout); show(v1);
		fputs("\", card 2 \"", stdout); show(v2);
		printf("\"; %s\n", verdict);
	} else {
		fputs(" = \"", stdout); show(v1);
		printf("\"; %s\n", verdict);
	}
}

/* A row card 2 doesn't have */
static void add(const char *key, const char *v1)
{
	int c = classify(key);

	g_c[c].added++;
	if (c == C_SESS) {
		const char *tab = strchr(v1, '\t');
		long s = strtol(v1, NULL, 10);
		if (tab && s > 0) g_c[c].secs += s;
	}
	if (c == C_OPT || c == C_OTHER)
		listed(c, key, v1, NULL, g_write ? "added" : "would add");
	set(key, v1);
}

/* A row both have, with different values */
static void differ(const char *key, const char *v1, const char *v2)
{
	int c = classify(key);
	bool take = false;

	if (c == C_CHV)
		take = v1[0] == 's' && v2[0] != 's';
	else if (c == C_SESS)
		take = strtol(v1, NULL, 10) > strtol(v2, NULL, 10);
	if (take) {
		g_c[c].taken++;
		set(key, v1);
		if (c == C_SESS)
			listed(c, key, v1, v2, g_write ? "took card 1's, the longer" : "would take card 1's, the longer");
		return;
	}
	g_c[c].kept++;
	if (c != C_CHV)
		listed(c, key, v1, v2, g_write ? "kept card 2's" : "would keep card 2's");
}

static void settings(void)
{
	sqlite3_stmt *st = prep(
		"SELECT a.key, a.value, b.value FROM c1.settings a"
		" LEFT JOIN main.settings b ON b.key = a.key ORDER BY a.key;");
	int c;

	/* Collected first: the inserts would otherwise feed back into the join */
	struct row { char *k, *v1, *v2; } *rows = NULL;
	size_t n = 0, cap = 0, i;
	int rc;

	while ((rc = sqlite3_step(st)) == SQLITE_ROW) {
		const char *k = (const char *)sqlite3_column_text(st, 0);
		const char *v1 = (const char *)sqlite3_column_text(st, 1);
		const char *v2 = (const char *)sqlite3_column_text(st, 2);
		if (!k || !v1) continue;
		if (n == cap && !(rows = realloc(rows, (cap = cap ? cap * 2 : 256) * sizeof *rows)))
			die("out of memory");
		rows[n].k = strdup(k);
		rows[n].v1 = strdup(v1);
		rows[n].v2 = v2 ? strdup(v2) : NULL;
		if (!rows[n].k || !rows[n].v1 || (v2 && !rows[n].v2)) die("out of memory");
		n++;
	}
	/* Only the end of the rows ends this: a read error had ended it as the end
	 * did, and the settings read so far were merged and committed as all of
	 * them. die() leaves the transaction uncommitted, so nothing is written. */
	if (rc != SQLITE_DONE) die("reading card 1's settings");
	sqlite3_finalize(st);

	for (i = 0; i < n; i++) {
		if (!rows[i].v2) add(rows[i].k, rows[i].v1);
		else if (strcmp(rows[i].v1, rows[i].v2)) differ(rows[i].k, rows[i].v1, rows[i].v2);
		else g_c[classify(rows[i].k)].same++;
		free(rows[i].k); free(rows[i].v1); free(rows[i].v2);
	}
	free(rows);

	for (c = 0; c < C_N; c++) {
		if (g_c[c].shown > SHOW_MAX)
			printf("  %s: and %d more\n", CLASS_NAME[c], g_c[c].shown - SHOW_MAX);
		printf("%s: %s %d from card 1", CLASS_NAME[c], g_write ? "added" : "would add", g_c[c].added);
		if (c == C_SESS && g_c[c].secs)
			printf(" (%ld h %02ld min of play)", g_c[c].secs / 3600, g_c[c].secs / 60 % 60);
		printf("; the same on both %d", g_c[c].same);
		if (g_c[c].taken)
			printf("; card 1's %s %d%s", g_write ? "taken" : "would be taken",
			       g_c[c].taken,
			       c == C_CHV ? " (sent from card 1, pending on card 2)" : " (longer)");
		if (g_c[c].kept)
			printf("; different, card 2's %s %d", g_write ? "kept" : "would be kept", g_c[c].kept);
		putchar('\n');
	}
}

static void games(void)
{
	int added = count("SELECT count(*) FROM c1.games a WHERE NOT EXISTS"
	                  " (SELECT 1 FROM main.games b WHERE b.folder = a.folder AND b.file = a.file);");
	int both = count("SELECT count(*) FROM c1.games a JOIN main.games b"
	                 " ON b.folder = a.folder AND b.file = a.file;");

	if (added < 0 || both < 0) die("reading the games tables");
	if (g_write)
		exec("INSERT INTO main.games(" GAME_COLS ") SELECT " GAME_COLS " FROM c1.games a WHERE NOT EXISTS"
		     " (SELECT 1 FROM main.games b WHERE b.folder = a.folder AND b.file = a.file);");
	printf("game details (scraped): %s %d from card 1; on both %d (card 2's kept)\n",
	       g_write ? "added" : "would add", added, both);
}

static void backup(const char *schema, const char *dir, const char *name)
{
	char path[1024], sql[64];
	sqlite3_stmt *st;

	snprintf(path, sizeof path, "%s/%s", dir, name);
	snprintf(sql, sizeof sql, "VACUUM %s INTO ?;", schema);
	st = prep(sql);
	sqlite3_bind_text(st, 1, path, -1, SQLITE_TRANSIENT);
	if (sqlite3_step(st) != SQLITE_DONE) die("backing up");
	sqlite3_finalize(st);
	printf("Saved %s\n", path);
}

int main(int argc, char **argv)
{
	const char *backups = NULL, *db1, *db2;
	char uri1[1100], uri2[1100];
	sqlite3_stmt *st;

	if (argc == 5 && !strcmp(argv[1], "--write")) {
		g_write = true;
		backups = argv[2];
		argv += 2;
		argc -= 2;
	}
	if (argc != 3) {
		fprintf(stderr, "usage: card2-libmerge [--write BACKUPS] CARD1_DB CARD2_DB\n");
		return 2;
	}
	db1 = argv[1];
	db2 = argv[2];
	if (access(db1, R_OK)) die("card 1 has no library.db");

	/* Card 1's, read only, always. URIs so mode=ro reaches ATTACH too */
	snprintf(uri1, sizeof uri1, "file:%s?mode=ro", db1);
	snprintf(uri2, sizeof uri2, "file:%s?mode=%s", db2, g_write ? "rw" : "ro");

	if (access(db2, F_OK)) {
		/* Nothing to merge into: card 1's whole, as one file */
		if (sqlite3_open_v2(uri1, &g_db, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, NULL))
			die("opening card 1's library.db");
		check("main", "card 1");
		printf("Card 2 has no library.db: card 1's %s copied whole\n",
		       g_write ? "is" : "would be");
		if (g_write) {
			st = prep("VACUUM main INTO ?;");
			sqlite3_bind_text(st, 1, db2, -1, SQLITE_TRANSIENT);
			if (sqlite3_step(st) != SQLITE_DONE) die("copying card 1's library.db");
			sqlite3_finalize(st);
		}
		sqlite3_close(g_db);
		return 0;
	}

	if (sqlite3_open_v2(uri2, &g_db,
	                    (g_write ? SQLITE_OPEN_READWRITE : SQLITE_OPEN_READONLY) | SQLITE_OPEN_URI,
	                    NULL))
		die("opening card 2's library.db");
	st = prep("ATTACH ? AS c1;");
	sqlite3_bind_text(st, 1, uri1, -1, SQLITE_TRANSIENT);
	if (sqlite3_step(st) != SQLITE_DONE) die("opening card 1's library.db");
	sqlite3_finalize(st);

	check("c1", "card 1");
	check("main", "card 2");
	if (count("SELECT count(*) FROM c1.sqlite_master WHERE name IN ('settings', 'games');") != 2 ||
	    count("SELECT count(*) FROM main.sqlite_master WHERE name IN ('settings', 'games');") != 2)
		die("not TortOS's library.db (no settings and games tables)");

	pending("before");
	if (g_write) {
		backup("c1", backups, "card1-library.db");
		backup("main", backups, "card2-library.db");
		exec("BEGIN IMMEDIATE;");
	}
	settings();
	games();
	if (g_write) {
		exec("COMMIT;");
		/* Into library.db itself, so the result is one file again. Its row says
		 * whether it was: busy, or fewer pages moved than the log holds, and the
		 * merge is safe but still partly in library.db-wal */
		{
			sqlite3_stmt *cp = prep("PRAGMA main.wal_checkpoint(TRUNCATE);");

			if (sqlite3_step(cp) != SQLITE_ROW) die("folding the merge into library.db");
			if (sqlite3_column_int(cp, 0) != 0 ||
			    sqlite3_column_int(cp, 1) != sqlite3_column_int(cp, 2))
				fprintf(stderr, "card2-libmerge: merged, but library.db-wal still holds part of it:"
				        " library.db is not one file yet (SQLite folds it in when it is next opened and closed)\n");
			sqlite3_finalize(cp);
		}
		check("main", "card 2 (after merging)");
		pending("after");
	}
	sqlite3_close(g_db);
	return 0;
}
