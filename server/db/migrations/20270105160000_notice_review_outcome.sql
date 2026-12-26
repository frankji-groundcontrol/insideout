-- The author hears that a PRD was approved or rejected
-- (docs/architecture/alerts.md).
ALTER TABLE insideout.notices DROP CONSTRAINT notices_kind_check;
ALTER TABLE insideout.notices ADD CONSTRAINT notices_kind_check CHECK (kind IN (
  'urgent', 'finished', 'assigned', 'returned', 'accepted', 'declined', 'access_asked', 'access_refused', 'shared', 'review_asked',
  'review_approved', 'review_rejected'));

-- A PRD that goes to review tells each manager who can open it; a decision
-- tells the author, unless it is theirs. The next status change closes both.
CREATE OR REPLACE FUNCTION insideout._notice_review() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = insideout, pg_temp AS $$
DECLARE
  v_me uuid := COALESCE(insideout.current_user_id(), NEW.author_id);
BEGIN
  UPDATE insideout.notices SET closed_at = now()
  WHERE prd_id = NEW.id AND kind IN ('review_asked', 'review_approved', 'review_rejected') AND closed_at IS NULL;
  IF NEW.status = 'reviewing' THEN
    INSERT INTO insideout.notices (workspace_id, user_id, sender_id, kind, prd_id)
    SELECT NEW.workspace_id, m.user_id, v_me, 'review_asked', NEW.id FROM insideout.workspace_memberships m
    WHERE m.workspace_id = NEW.workspace_id AND m.role = 'admin' AND m.user_id <> v_me
      AND insideout._page_level('prd', NEW.id, m.user_id) >= 1;
  ELSIF NEW.status IN ('approved', 'rejected') AND NEW.author_id <> v_me
    AND insideout._is_member(NEW.workspace_id, NEW.author_id) THEN
    INSERT INTO insideout.notices (workspace_id, user_id, sender_id, kind, prd_id)
    VALUES (NEW.workspace_id, NEW.author_id, v_me, 'review_' || NEW.status, NEW.id);
  END IF;
  RETURN NULL;
END
$$;
REVOKE EXECUTE ON FUNCTION insideout._notice_review() FROM PUBLIC;
