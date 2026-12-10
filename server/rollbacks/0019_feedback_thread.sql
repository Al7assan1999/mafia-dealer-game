-- Rollback of migrations/0019_feedback_thread.sql: the conversations go (the team's last reply stays in `reply`).
-- ORDER: roll the Worker back FIRST, then run this (the new Worker selects this column).
-- Run by hand: npx wrangler d1 execute DB --remote --file rollbacks/0019_feedback_thread.sql
-- then: DELETE FROM d1_migrations WHERE name = '0019_feedback_thread.sql';
ALTER TABLE feedback DROP COLUMN thread;
