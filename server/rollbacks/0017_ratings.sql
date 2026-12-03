-- Rollback of migrations/0017_ratings.sql: the rating goes; history, totals and the 1.5.0 board stay.
-- ORDER: roll the Worker back to 1.6.x FIRST, then run this (the 1.7.0 Worker writes these tables on every online game).
-- Run by hand: npx wrangler d1 execute DB --remote --file rollbacks/0017_ratings.sql
-- then: DELETE FROM d1_migrations WHERE name = '0017_ratings.sql';
DROP TABLE IF EXISTS role_stats;
DROP TABLE IF EXISTS ratings;
DROP TABLE IF EXISTS rating_changes;
DROP TABLE IF EXISTS rated;
