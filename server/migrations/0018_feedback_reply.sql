-- 1.7.2: the admin can reply to a suggestion or a problem (the player sees it under "My messages" and gets a push).
-- It only adds two nullable columns: the 1.7.x Worker never reads them. Rollback: rollbacks/0018_feedback_reply.sql
ALTER TABLE feedback ADD COLUMN reply TEXT CHECK (reply IS NULL OR length(reply) BETWEEN 1 AND 500);
ALTER TABLE feedback ADD COLUMN replied_at INTEGER;
