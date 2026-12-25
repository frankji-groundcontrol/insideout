-- Several chats per PRD: a name the person may give one, and a record of what
-- the browser coach wrote into the PRD, so each change can be shown and undone.
-- Runs as insideout_owner (the migrate runner's role guard).
ALTER TABLE insideout.agent_conversations
  ADD COLUMN title text NOT NULL DEFAULT '' CHECK (length(title) <= 120);

-- message_id is the coach's step that made the change.
CREATE TABLE insideout.agent_prd_writes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  conversation_id uuid NOT NULL REFERENCES insideout.agent_conversations(id) ON DELETE CASCADE,
  message_id uuid NOT NULL REFERENCES insideout.agent_messages(id) ON DELETE CASCADE,
  section text NOT NULL,
  old_text text NOT NULL,
  new_text text NOT NULL,
  undone boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX ON insideout.agent_prd_writes (conversation_id);
CREATE INDEX ON insideout.agent_prd_writes (message_id);
ALTER TABLE insideout.agent_prd_writes ENABLE ROW LEVEL SECURITY;
ALTER TABLE insideout.agent_prd_writes FORCE ROW LEVEL SECURITY;
CREATE POLICY agent_prd_writes_all ON insideout.agent_prd_writes
  FOR ALL
  USING (insideout._conversation_owner(insideout.agent_prd_writes.conversation_id) = insideout.current_user_id())
  WITH CHECK (insideout._conversation_owner(insideout.agent_prd_writes.conversation_id) = insideout.current_user_id());
GRANT SELECT, INSERT, UPDATE, DELETE ON insideout.agent_prd_writes TO insideout_app;
