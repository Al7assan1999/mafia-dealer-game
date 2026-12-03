-- Sprint 24 (1.7.0): the points rating (docs/sprint-24-prd.md). Only online games are rated. It only adds tables: the
-- 1.6.x Worker never reads them. The 1.7.0 Worker rates each online game as it is saved; an admin's rebuild replays
-- every online game in order (a dry run first). Rollback: rollbacks/0017_ratings.sql.
-- `rated`: the games rated (a game is rated once, whatever retries). [Quin Q2] active = 0: the game was marked "doesn't
-- count" and its changes were taken back; marked again, it is rated again. `left`: the seats that left it (JSON), kept so
-- a re-rating or a rebuild gives them the same −20 (the history alone doesn't know who walked away).
CREATE TABLE rated (
  game_id TEXT PRIMARY KEY,
  at      INTEGER NOT NULL,
  active  INTEGER NOT NULL DEFAULT 1 CHECK (active IN (0, 1)),
  left    TEXT NOT NULL DEFAULT '[]' CHECK (json_valid(left))
) STRICT;
-- The audit (his §12.3): one row per account per rated game, with every factor, so any rating can be explained.
CREATE TABLE rating_changes (
  game_id   TEXT NOT NULL,
  uid       TEXT NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  seat      INTEGER NOT NULL,
  mode      TEXT NOT NULL,
  season    TEXT NOT NULL,                -- 'YYYY-MM', the UTC month the game ended in
  role      TEXT NOT NULL,                -- the rating role: godfather, framer, silencer are their own
  result    TEXT NOT NULL CHECK (result IN ('win', 'loss', 'draw', 'left')),
  base      INTEGER NOT NULL,
  size      REAL NOT NULL,
  place     REAL NOT NULL,
  mvp       INTEGER NOT NULL,             -- the MVP's +5 (0 if not)
  change    INTEGER NOT NULL,             -- the final change, after the one rounding
  perf      INTEGER NOT NULL,             -- the performance points (his §9), apart from the rating
  played_at INTEGER NOT NULL,
  PRIMARY KEY (game_id, uid)
) STRICT;
CREATE INDEX rating_changes_uid ON rating_changes (uid, played_at);
-- One rating per account, per mode ('*' = all modes), per season ('all' = all time, never reset; 'YYYY-MM' starts at 1000).
CREATE TABLE ratings (
  uid    TEXT NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  mode   TEXT NOT NULL,
  season TEXT NOT NULL,
  rating INTEGER NOT NULL,
  games  INTEGER NOT NULL,
  wins   INTEGER NOT NULL,
  PRIMARY KEY (uid, mode, season)
) STRICT;
CREATE INDEX ratings_board ON ratings (mode, season, rating);
-- Per account and rating role, rated games only (his §10): games, wins, performance points summed.
CREATE TABLE role_stats (
  uid   TEXT NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  role  TEXT NOT NULL,
  games INTEGER NOT NULL,
  wins  INTEGER NOT NULL,
  perf  INTEGER NOT NULL,
  PRIMARY KEY (uid, role)
) STRICT;
