-- The browser coach (docs/plans/2026-12-24-coach-browser-agent.md): saved agent
-- steps and workspace files, and a daily limit on AI messages.
-- Runs as insideout_owner (the migrate runner's role guard).

-- step is the message's place in the agent's own history, from 0; payload is
-- the agent's message as it was, with tool output removed (internal/pimsg).
-- Both stay NULL on rows the in-server coach writes. The unique index is what
-- refuses a second tab that saves the same step.
ALTER TABLE insideout.agent_messages
  ADD COLUMN step int CHECK (step >= 0),
  ADD COLUMN payload jsonb,
  ADD CHECK ((step IS NULL) = (payload IS NULL));
CREATE UNIQUE INDEX agent_messages_step ON insideout.agent_messages (conversation_id, step)
  WHERE step IS NOT NULL;

CREATE TABLE insideout.agent_files (
  conversation_id uuid NOT NULL REFERENCES insideout.agent_conversations(id) ON DELETE CASCADE,
  path text NOT NULL CHECK (length(path) BETWEEN 1 AND 200),
  content text NOT NULL CHECK (octet_length(content) <= 65536),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (conversation_id, path)
);
ALTER TABLE insideout.agent_files ENABLE ROW LEVEL SECURITY;
ALTER TABLE insideout.agent_files FORCE ROW LEVEL SECURITY;
CREATE POLICY agent_files_all ON insideout.agent_files
  FOR ALL
  USING (insideout._conversation_owner(insideout.agent_files.conversation_id) = insideout.current_user_id())
  WITH CHECK (insideout._conversation_owner(insideout.agent_files.conversation_id) = insideout.current_user_id());
GRANT SELECT, INSERT, UPDATE, DELETE ON insideout.agent_files TO insideout_app;

-- Per-user sliding windows: 10 a minute, 60 an hour (as before) and now 100 a
-- day. ai_runs has one row per message, so the model calls inside one reply do
-- not count again. The first window that is full answers.
CREATE OR REPLACE FUNCTION insideout.ai_check_rate_limit(p_user_id uuid)
RETURNS TABLE (allowed boolean, current_count int, max_requests int, retry_after_seconds int)
LANGUAGE plpgsql
SET search_path = pg_catalog, insideout
AS $$
DECLARE
  v_window interval;
  v_max int;
  v_count int;
  v_oldest timestamptz;
  v_minute_count int;
BEGIN
  PERFORM pg_advisory_xact_lock(hashtextextended(p_user_id::text, 0));

  FOR v_window, v_max IN
    VALUES (interval '1 minute', 10), (interval '1 hour', 60), (interval '1 day', 100)
  LOOP
    SELECT count(*), min(created_at) INTO v_count, v_oldest
      FROM insideout.ai_runs
      WHERE user_id = p_user_id AND created_at > now() - v_window;
    v_minute_count := COALESCE(v_minute_count, v_count);
    IF v_count >= v_max THEN
      RETURN QUERY SELECT false, v_count, v_max,
        GREATEST(1, ceil(extract(epoch FROM (v_oldest + v_window - now())))::int);
      RETURN;
    END IF;
  END LOOP;

  RETURN QUERY SELECT true, v_minute_count, 10, 0;
END;
$$;
