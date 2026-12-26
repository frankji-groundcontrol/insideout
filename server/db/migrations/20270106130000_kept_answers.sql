-- The first answer to a creating request that carried an Idempotency-Key, so
-- that a repeat after a lost answer gets it instead of a duplicate
-- (docs/architecture/backend.md). status stays NULL while the first request runs.
-- Runs as insideout_owner (the migrate runner's role guard).
CREATE TABLE insideout.kept_answers (
  user_id uuid NOT NULL REFERENCES insideout.users(id) ON DELETE CASCADE,
  key text NOT NULL CHECK (length(key) BETWEEN 1 AND 200),
  request_hash text NOT NULL,
  status int,
  body text CHECK (octet_length(body) <= 262144),
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, key)
);
ALTER TABLE insideout.kept_answers ENABLE ROW LEVEL SECURITY;
ALTER TABLE insideout.kept_answers FORCE ROW LEVEL SECURITY;
-- With no actor (the reaper) rows can be deleted, none written.
CREATE POLICY kept_answers_all ON insideout.kept_answers
  FOR ALL
  USING (
    insideout.current_user_id() IS NULL
    OR insideout.kept_answers.user_id = insideout.current_user_id()
  )
  WITH CHECK (insideout.kept_answers.user_id = insideout.current_user_id());
GRANT SELECT, INSERT, UPDATE (request_hash, status, body, created_at), DELETE ON insideout.kept_answers TO insideout_app;
