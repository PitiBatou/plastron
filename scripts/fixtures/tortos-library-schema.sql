-- TortOS's library.db schema (src/db.c, SCHEMA and GAMES_SCHEMA), for
-- scripts/card2-libmerge-check.sh's made-up cards. That check compares this
-- with TortOS's db.c when TortOS is beside plastron, and fails on a change.
PRAGMA journal_mode=WAL;
PRAGMA synchronous=NORMAL;
CREATE TABLE IF NOT EXISTS settings(
  key TEXT PRIMARY KEY NOT NULL,
  value TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS games(
  folder TEXT NOT NULL,
  file TEXT NOT NULL,
  year TEXT,
  publisher TEXT,
  developer TEXT,
  players TEXT,
  genres TEXT,
  esrb TEXT,
  note TEXT,
  synopsis TEXT,
  scraped INTEGER,
  PRIMARY KEY(folder, file)
);
