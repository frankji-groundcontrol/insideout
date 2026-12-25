-- A review quotes the PRD and repeats what the person told their coach, so its
-- text goes with the chat it was made in, however the chat goes: deleted, purged
-- after a year or with the account. The row stays: it counts toward the day's
-- reviews. Runs as insideout_owner (the migrate runner's role guard).
CREATE FUNCTION insideout.prd_reviews_drop_text() RETURNS trigger
LANGUAGE plpgsql SET search_path = '' AS $$
BEGIN
  NEW.findings := NULL;
  RETURN NEW;
END $$;
CREATE TRIGGER prd_reviews_drop_text BEFORE UPDATE OF conversation_id ON insideout.prd_reviews
  FOR EACH ROW WHEN (NEW.conversation_id IS NULL) EXECUTE FUNCTION insideout.prd_reviews_drop_text();

-- Those whose chat is gone already. FORCE would hide every row from the owner.
ALTER TABLE insideout.prd_reviews NO FORCE ROW LEVEL SECURITY;
UPDATE insideout.prd_reviews SET findings = NULL WHERE conversation_id IS NULL;
ALTER TABLE insideout.prd_reviews FORCE ROW LEVEL SECURITY;
