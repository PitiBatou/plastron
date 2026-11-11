#!/bin/sh
# Checks card2-libmerge (buildroot/package/card2-libmerge) on the host,
# built against this PC's SQLite, on two made-up cards' library.db made from
# TortOS's schema (scripts/fixtures/tortos-library-schema.sql, compared with
# TortOS's src/db.c when TortOS is beside plastron): play sessions added and
# play time summed, the longer of one session kept; favourites a union;
# achievements sent over pending; settings and game details card 2's where
# both differ; a dry run writes nothing; the backups open; a second merge
# changes nothing; card 2 without one gets card 1's whole; a database that
# isn't TortOS's is refused. Needs cc, sqlite3 and SQLite's headers.
set -u
cd "$(dirname "$0")/.."
TORTOS_SRC=${TORTOS_SRC:-../TortOS}
SCHEMA=scripts/fixtures/tortos-library-schema.sql
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; [ -f "$T/log" ] && sed 's/^/     /' "$T/log"; fails=$((fails + 1)); }

if [ -f "$TORTOS_SRC/src/db.c" ]; then
	sed -n '/^static const char \(GAMES_\)\{0,1\}SCHEMA\[\] =/,/;$/{/^	"/{s/^	"//;s/"[;]*$//;p}}' \
		"$TORTOS_SRC/src/db.c" > "$T/schema.now"
	grep -v '^--' $SCHEMA | cmp -s - "$T/schema.now" &&
		ok "the fixture's schema is TortOS's db.c's" ||
		bad "TortOS's library schema changed (src/db.c): card2-libmerge and $SCHEMA need a look"
else
	echo "skip the schema comparison: no TortOS at $TORTOS_SRC"
fi

command -v sqlite3 > /dev/null || { echo "card2-libmerge-check: needs sqlite3"; exit 1; }
cc -std=gnu11 -Wall -Wextra -Werror -O1 -g -fsanitize=address,undefined \
	-o "$T/lm" buildroot/package/card2-libmerge/src/card2-libmerge.c -lsqlite3 ||
	{ echo "card2-libmerge-check: card2-libmerge doesn't build here"; exit 1; }

TAB=$(printf '\t')
# A card's library.db: the schema, then rows as "key|value" lines, '|' the
# separator and a literal tab in keys and values where TortOS has one
card() {
	db=$1
	shift
	rm -f "$db" "$db-wal" "$db-shm"
	{
		grep -v '^--' $SCHEMA
		for r; do
			k=${r%%|*} v=${r#*|}
			printf "INSERT INTO settings VALUES('%s', '%s');\n" "$k" "$v"
		done
	} | sqlite3 "$db" > /dev/null
}
get() { sqlite3 "$1" "SELECT value FROM settings WHERE key = '$2';"; }
dump() { sqlite3 "$1" "SELECT key, value FROM settings ORDER BY key; SELECT * FROM games ORDER BY folder, file;"; }

C1=$T/c1.db C2=$T/c2.db
card $C1 \
	"sess.100.1.GB${TAB}Tetris.gb|600${TAB}quit" \
	"sess.200.2.GB${TAB}Tetris.gb|120${TAB}quit" \
	"fav.GB${TAB}Tetris.gb|1" \
	"chv.7.1|s" "chv.7.2|p" "chv.7.3|p" \
	"coreopt.GB.palette|green" "turbo.GB|a" "museart.Music/Album|cover.jpg"
card $C2 \
	"sess.100.1.GB${TAB}Tetris.gb|300${TAB}quit" \
	"sess.300.3.GB${TAB}Tetris.gb|60${TAB}quit" \
	"fav.GBA${TAB}Zelda.gba|1" \
	"chv.7.1|p" "chv.7.2|s" \
	"coreopt.GB.palette|grey"
sqlite3 $C1 "INSERT INTO games(folder, file, year, scraped) VALUES('GB', 'Tetris.gb', '1989', 1), ('GB', 'Kirby.gb', '1992', 1);"
sqlite3 $C2 "INSERT INTO games(folder, file, year, scraped) VALUES('GB', 'Tetris.gb', '1990', 1);"

# A dry run writes nothing
dump $C2 > "$T/before"
"$T/lm" $C1 $C2 > "$T/log" 2>&1 && dump $C2 | cmp -s - "$T/before" &&
	ok "a dry run: card 2 unchanged" || bad "a dry run"

mkdir "$T/b"
if "$T/lm" --write "$T/b" $C1 $C2 > "$T/log" 2>&1; then
	ok "merged"
else bad "merging"; fi
[ "$(get $C2 "sess.100.1.GB${TAB}Tetris.gb")" = "600${TAB}quit" ] &&
	ok "the same session on both: the longer kept" || bad "the same session"
total=$(sqlite3 $C2 "SELECT sum(CAST(value AS INTEGER)) FROM settings WHERE key LIKE 'sess.%Tetris.gb';")
[ "$total" = 780 ] && ok "play time: both cards' sessions, 780 s" || bad "play time ($total)"
[ "$(get $C2 "fav.GB${TAB}Tetris.gb")" = 1 ] && [ "$(get $C2 "fav.GBA${TAB}Zelda.gba")" = 1 ] &&
	ok "favourites: both cards'" || bad "favourites"
[ "$(get $C2 chv.7.1)" = s ] && [ "$(get $C2 chv.7.2)" = s ] && [ "$(get $C2 chv.7.3)" = p ] &&
	ok "achievements: sent over pending either way, pending added" || bad "achievements"
[ "$(get $C2 coreopt.GB.palette)" = grey ] && [ "$(get $C2 turbo.GB)" = a ] &&
	[ "$(get $C2 museart.Music/Album)" = cover.jpg ] &&
	ok "settings: card 2's where both differ, card 1's added" || bad "settings"
[ "$(sqlite3 $C2 "SELECT year FROM games WHERE file = 'Tetris.gb';")" = 1990 ] &&
	[ "$(sqlite3 $C2 "SELECT year FROM games WHERE file = 'Kirby.gb';")" = 1992 ] &&
	ok "game details: card 2's kept, card 1's added" || bad "game details"
[ ! -s $C2-wal ] && ok "library.db one file again (its -wal empty)" || bad "the -wal not folded in"
for f in card1 card2; do
	[ "$(sqlite3 "$T/b/$f-library.db" 'PRAGMA quick_check;')" = ok ] || { bad "the $f backup"; continue; }
done
[ "$(sqlite3 "$T/b/card2-library.db" "SELECT value FROM settings WHERE key = 'coreopt.GB.palette';")" = grey ] &&
	[ "$(sqlite3 "$T/b/card2-library.db" "SELECT count(*) FROM settings WHERE key = 'turbo.GB';")" = 0 ] &&
	ok "the backups open, card 2's as it was" || bad "the backups"

# Again: nothing changes
dump $C2 > "$T/after"
mkdir "$T/b2"
"$T/lm" --write "$T/b2" $C1 $C2 > "$T/log" 2>&1 && dump $C2 | cmp -s - "$T/after" &&
	ok "a second merge changes nothing" || bad "a second merge"
dump $C1 > "$T/c1now"
card "$T/c1ref.db" \
	"sess.100.1.GB${TAB}Tetris.gb|600${TAB}quit" \
	"sess.200.2.GB${TAB}Tetris.gb|120${TAB}quit" \
	"fav.GB${TAB}Tetris.gb|1" \
	"chv.7.1|s" "chv.7.2|p" "chv.7.3|p" \
	"coreopt.GB.palette|green" "turbo.GB|a" "museart.Music/Album|cover.jpg"
sqlite3 "$T/c1ref.db" "INSERT INTO games(folder, file, year, scraped) VALUES('GB', 'Tetris.gb', '1989', 1), ('GB', 'Kirby.gb', '1992', 1);"
dump "$T/c1ref.db" | cmp -s - "$T/c1now" && ok "card 1's only read" || bad "card 1 changed"

# Card 2 without a library.db: card 1's whole, one file
"$T/lm" --write "$T/b" $C1 "$T/new.db" > "$T/log" 2>&1 && dump "$T/new.db" | cmp -s - "$T/c1now" &&
	[ ! -e "$T/new.db-wal" ] && ok "no library.db on card 2: card 1's copied whole" || bad "card 2 without one"

# Not TortOS's: refused, card 2 untouched
sqlite3 "$T/other.db" "CREATE TABLE t(x);"
dump $C2 > "$T/after"
if ! "$T/lm" --write "$T/b" "$T/other.db" $C2 > "$T/log" 2>&1 && dump $C2 | cmp -s - "$T/after"; then
	ok "a database that isn't TortOS's: refused, nothing written"
else bad "a database that isn't TortOS's"; fi

if [ $fails -ne 0 ]; then echo "$fails card2-libmerge check(s) failed"; exit 1; fi
echo "ok: card2-libmerge on TortOS's schema"
