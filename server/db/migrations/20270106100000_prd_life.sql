-- Rejecting a PRD says why, a PRD can be deleted, and its idea is free again
-- (docs/architecture/database-and-rls.md, docs/architecture/alerts.md).

-- Why it was rejected; empty again once it goes back to review.
ALTER TABLE insideout.prds ADD COLUMN review_note text NOT NULL DEFAULT '';

-- Its author, while a member, and the managers of the workspace.
CREATE POLICY prds_delete ON insideout.prds FOR DELETE USING (
  insideout._is_admin(prds.workspace_id, insideout.current_user_id())
  OR (prds.author_id = insideout.current_user_id()
      AND insideout._is_member(prds.workspace_id, insideout.current_user_id())));

-- What a delete takes along, and the tasks it unlinks, for whoever may delete
-- it (no row for anyone else). The chats and tasks of others count too.
CREATE FUNCTION insideout._prd_contents(p_id uuid) RETURNS TABLE (chats bigint, revisions bigint, commits bigint, tasks bigint)
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp STABLE AS $$
  SELECT (SELECT count(*) FROM insideout.agent_conversations WHERE prd_id = d.id),
         (SELECT count(*) FROM insideout.prd_revisions WHERE prd_id = d.id),
         (SELECT count(*) FROM insideout.prd_commits WHERE prd_id = d.id),
         (SELECT count(*) FROM insideout.roadmap_nodes WHERE prd_id = d.id)
  FROM insideout.prds d
  WHERE d.id = p_id AND (insideout._is_admin(d.workspace_id, insideout.current_user_id())
    OR (d.author_id = insideout.current_user_id() AND insideout._is_member(d.workspace_id, d.author_id)))
$$;
REVOKE EXECUTE ON FUNCTION insideout._prd_contents(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION insideout._prd_contents(uuid) TO insideout_app;

-- The idea a deleted PRD came from can be converted again. A manager may not
-- write another person's idea, so the database does it.
CREATE FUNCTION insideout._free_idea() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = insideout, pg_temp AS $$
BEGIN
  UPDATE insideout.ideas SET status = 'inbox'
  WHERE id = OLD.idea_id AND status = 'converted' AND (prd_id IS NULL OR prd_id = OLD.id);
  RETURN NULL;
END
$$;
REVOKE EXECUTE ON FUNCTION insideout._free_idea() FROM PUBLIC;
CREATE TRIGGER prds_free_idea AFTER DELETE ON insideout.prds
  FOR EACH ROW EXECUTE FUNCTION insideout._free_idea();

-- As in 20270105160000, with the reason of a rejection in the notice.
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
    INSERT INTO insideout.notices (workspace_id, user_id, sender_id, kind, prd_id, note)
    VALUES (NEW.workspace_id, NEW.author_id, v_me, 'review_' || NEW.status, NEW.id,
            CASE WHEN NEW.status = 'rejected' THEN NEW.review_note ELSE '' END);
  END IF;
  RETURN NULL;
END
$$;
REVOKE EXECUTE ON FUNCTION insideout._notice_review() FROM PUBLIC;
