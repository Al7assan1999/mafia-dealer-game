-- Sprint 22 (1.5.0, D2): running totals for the board and the titles, so an app start reads a row per player instead of
-- every game ever played. One row per player key, per source ('online', 'wifi', 'old'), per day: d = 0 is all time,
-- d > 0 the day (played_at / 86400000) for "Last 30 days". k = '*' holds everyone's sums (the averages); n counts
-- games on those rows. `counted` lists the online and Wi-Fi games included, so a game is added or taken away once.
-- It only adds tables: the 1.4.x Worker never reads them. The 1.5.0 Worker fills them on its first board read.
-- Rollback: rollbacks/0016_totals.sql.
CREATE TABLE totals (
  k    TEXT NOT NULL,                -- 'u:<account id>', 'n:<name key>', or '*'
  src  TEXT NOT NULL CHECK (src IN ('online', 'wifi', 'old')),
  d    INTEGER NOT NULL CHECK (d >= 0),
  uid  TEXT,
  name TEXT NOT NULL DEFAULT '',
  n    INTEGER NOT NULL DEFAULT 0,   -- games ('*' rows only)
  g    INTEGER NOT NULL DEFAULT 0,   -- games played
  w    INTEGER NOT NULL DEFAULT 0,   -- games won
  sv   INTEGER NOT NULL DEFAULT 0,   -- Doctor saves
  ct   INTEGER NOT NULL DEFAULT 0,   -- Mafia caught as the Detective
  fk   INTEGER NOT NULL DEFAULT 0,   -- killed first
  g_mafia INTEGER NOT NULL DEFAULT 0, w_mafia INTEGER NOT NULL DEFAULT 0,
  g_doctor INTEGER NOT NULL DEFAULT 0, w_doctor INTEGER NOT NULL DEFAULT 0,
  g_detective INTEGER NOT NULL DEFAULT 0, w_detective INTEGER NOT NULL DEFAULT 0,
  g_citizen INTEGER NOT NULL DEFAULT 0, w_citizen INTEGER NOT NULL DEFAULT 0,
  g_sniper INTEGER NOT NULL DEFAULT 0, w_sniper INTEGER NOT NULL DEFAULT 0,
  g_jester INTEGER NOT NULL DEFAULT 0, w_jester INTEGER NOT NULL DEFAULT 0,
  g_bodyguard INTEGER NOT NULL DEFAULT 0, w_bodyguard INTEGER NOT NULL DEFAULT 0,
  g_hunter INTEGER NOT NULL DEFAULT 0, w_hunter INTEGER NOT NULL DEFAULT 0,
  g_mayor INTEGER NOT NULL DEFAULT 0, w_mayor INTEGER NOT NULL DEFAULT 0,
  g_watcher INTEGER NOT NULL DEFAULT 0, w_watcher INTEGER NOT NULL DEFAULT 0,
  g_killer INTEGER NOT NULL DEFAULT 0, w_killer INTEGER NOT NULL DEFAULT 0,
  g_cupid INTEGER NOT NULL DEFAULT 0, w_cupid INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (k, src, d)
) STRICT;
CREATE INDEX totals_d ON totals (d, src);

CREATE TABLE counted (
  game_id TEXT PRIMARY KEY,          -- games.id (no foreign key: a deleted game is taken away by the nightly rebuild)
  src     TEXT NOT NULL,
  d       INTEGER NOT NULL
) STRICT;
