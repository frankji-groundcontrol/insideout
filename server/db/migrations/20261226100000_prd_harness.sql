-- The PRD harness (docs/plans/2026-12-25-prd-harness.md): what the person told
-- the browser coach about a PRD, and the reviews of it.
-- Runs as insideout_owner (the migrate runner's role guard).

-- kind: 'said' is a fact in the person's words (quote), 'unknown' a topic they
-- said they cannot answer, 'go' their word to write now, 'field' the industries
-- the coach chose. Private to the person: quotes come from their own chats, and
-- go with the chat they were said in.
CREATE TABLE insideout.prd_facts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  prd_id uuid NOT NULL REFERENCES insideout.prds(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES insideout.users(id) ON DELETE CASCADE,
  conversation_id uuid NOT NULL REFERENCES insideout.agent_conversations(id) ON DELETE CASCADE,
  kind text NOT NULL CHECK (kind IN ('said', 'unknown', 'go', 'field')),
  topic text NOT NULL CHECK (topic ~ '^[a-zA-Z]{0,40}$'),
  body text NOT NULL CHECK (length(body) <= 1000),
  quote text NOT NULL CHECK (length(quote) <= 1000),
  created_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE INDEX ON insideout.prd_facts (prd_id, user_id);
CREATE INDEX ON insideout.prd_facts (conversation_id);
CREATE INDEX ON insideout.prd_facts (user_id);

-- findings is NULL while the reviewer works. A row counts toward the person's
-- daily reviews, so it outlives its chat.
CREATE TABLE insideout.prd_reviews (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  prd_id uuid NOT NULL REFERENCES insideout.prds(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES insideout.users(id) ON DELETE CASCADE,
  conversation_id uuid REFERENCES insideout.agent_conversations(id) ON DELETE SET NULL,
  findings jsonb,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX ON insideout.prd_reviews (prd_id, user_id, created_at);
CREATE INDEX ON insideout.prd_reviews (user_id, created_at);
CREATE INDEX ON insideout.prd_reviews (conversation_id);

ALTER TABLE insideout.prd_facts ENABLE ROW LEVEL SECURITY;
ALTER TABLE insideout.prd_facts FORCE ROW LEVEL SECURITY;
ALTER TABLE insideout.prd_reviews ENABLE ROW LEVEL SECURITY;
ALTER TABLE insideout.prd_reviews FORCE ROW LEVEL SECURITY;
CREATE POLICY prd_facts_all ON insideout.prd_facts FOR ALL
  USING (user_id = insideout.current_user_id())
  WITH CHECK (user_id = insideout.current_user_id());
CREATE POLICY prd_reviews_all ON insideout.prd_reviews FOR ALL
  USING (user_id = insideout.current_user_id())
  WITH CHECK (user_id = insideout.current_user_id());
GRANT SELECT, INSERT, UPDATE, DELETE ON insideout.prd_facts, insideout.prd_reviews TO insideout_app;
