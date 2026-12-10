-- 1.7.4: a suggestion is a conversation. `thread` holds every message after the first, oldest first, as JSON:
-- [{"by":"team"|"player","text":"…","at":<ms>}]. Replying no longer marks it done (the admin does that); a player's
-- answer puts it back to "new" for the admin. `reply`/`replied_at` stay: the 1.7.2–1.7.3 apps still read the team's
-- last message from them. Only adds a nullable column. Rollback: rollbacks/0019_feedback_thread.sql
ALTER TABLE feedback ADD COLUMN thread TEXT CHECK (thread IS NULL OR (json_valid(thread) AND length(thread) <= 40000));
UPDATE feedback SET thread = json_array(json_object('by', 'team', 'text', reply, 'at', replied_at)) WHERE reply IS NOT NULL;
