-- Rollback of migrations/0018_feedback_reply.sql: the replies go; the suggestions stay.
-- ORDER: roll the Worker back FIRST, then run this (the new Worker selects these columns).
-- Run by hand: npx wrangler d1 execute DB --remote --file rollbacks/0018_feedback_reply.sql
-- then: DELETE FROM d1_migrations WHERE name = '0018_feedback_reply.sql';
ALTER TABLE feedback DROP COLUMN replied_at;
ALTER TABLE feedback DROP COLUMN reply;
