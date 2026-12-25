-- The other PRDs the coach read while writing a reply, as [{"id","title"}].
-- The coach saves a source here before it hands the text to the model, so a
-- reply always shows what it read (PRODUCT.md, "Facts, evidence, and privacy").
-- NULL for every reply that read nothing.
ALTER TABLE insideout.agent_messages
  ADD COLUMN IF NOT EXISTS sources jsonb;
