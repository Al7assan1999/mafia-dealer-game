-- Rollback of migrations/0016_totals.sql: the board goes back to reading every game (the 1.4.x Worker never used these).
-- [Quin Q12] ORDER: roll the Worker back to 1.4.x FIRST, then run this. The 1.5.0 Worker reads these tables on every
-- board request: without them it answers 500. (A Worker rolled back while the tables stay is harmless: the games
-- played meanwhile are counted again by the next rebuild.)
-- Run by hand: npx wrangler d1 execute DB --remote --file rollbacks/0016_totals.sql
-- then: DELETE FROM d1_migrations WHERE name = '0016_totals.sql';
DROP TABLE IF EXISTS counted;
DROP TABLE IF EXISTS totals;
