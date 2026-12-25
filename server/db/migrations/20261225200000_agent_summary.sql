-- Long coach conversations: notes that stand in for their older part when the
-- model is called. The messages stay. The two coaches replay different things,
-- so each has its own notes: the browser coach's cover its first summary_steps
-- agent messages, the server coach's the transcript up to chat_summary_until.
-- Runs as insideout_owner (the migrate runner's role guard).
ALTER TABLE insideout.agent_conversations
  ADD COLUMN summary text NOT NULL DEFAULT '' CHECK (length(summary) <= 40000),
  ADD COLUMN summary_steps int NOT NULL DEFAULT 0 CHECK (summary_steps >= 0),
  ADD CHECK ((summary = '') = (summary_steps = 0)),
  ADD COLUMN chat_summary text NOT NULL DEFAULT '' CHECK (length(chat_summary) <= 40000),
  ADD COLUMN chat_summary_until timestamptz,
  ADD CHECK ((chat_summary = '') = (chat_summary_until IS NULL));
