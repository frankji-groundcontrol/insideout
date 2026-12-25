-- Pictures the person sends the coach. message_id stays NULL until the message
-- they were attached to is saved; the reaper deletes those that never are.
-- Runs as insideout_owner (the migrate runner's role guard).
CREATE TABLE insideout.agent_images (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  conversation_id uuid NOT NULL REFERENCES insideout.agent_conversations(id) ON DELETE CASCADE,
  message_id uuid REFERENCES insideout.agent_messages(id) ON DELETE CASCADE,
  data bytea NOT NULL CHECK (octet_length(data) BETWEEN 1 AND 1048576),
  width int NOT NULL,
  height int NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX ON insideout.agent_images (conversation_id);
CREATE INDEX ON insideout.agent_images (message_id);
ALTER TABLE insideout.agent_images ENABLE ROW LEVEL SECURITY;
ALTER TABLE insideout.agent_images FORCE ROW LEVEL SECURITY;
-- With no actor (the reaper) only unsent pictures are visible, and none can be written.
CREATE POLICY agent_images_all ON insideout.agent_images
  FOR ALL
  USING (
    (insideout.current_user_id() IS NULL AND insideout.agent_images.message_id IS NULL)
    OR insideout._conversation_owner(insideout.agent_images.conversation_id) = insideout.current_user_id()
  )
  WITH CHECK (insideout._conversation_owner(insideout.agent_images.conversation_id) = insideout.current_user_id());
GRANT SELECT, INSERT, UPDATE (message_id), DELETE ON insideout.agent_images TO insideout_app;
