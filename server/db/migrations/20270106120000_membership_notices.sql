-- What happened to somebody's place in a workspace (docs/architecture/alerts.md):
-- another role, the workspace handed to them, removed, or the workspace deleted.
-- The last two name no workspace row, so they reach a person who is outside
-- now and outlive the workspace; the title is stored for them.
ALTER TABLE insideout.notices
  ALTER COLUMN workspace_id DROP NOT NULL,
  ADD COLUMN workspace_title text;
ALTER TABLE insideout.notices DROP CONSTRAINT notices_kind_check, DROP CONSTRAINT notices_check;
ALTER TABLE insideout.notices
  ADD CONSTRAINT notices_kind_check CHECK (kind IN (
    'urgent', 'finished', 'assigned', 'returned', 'accepted', 'declined', 'access_asked', 'access_refused', 'shared', 'review_asked',
    'review_approved', 'review_rejected', 'made_admin', 'made_member', 'workspace_given', 'removed', 'workspace_deleted')),
  ADD CONSTRAINT notices_about_check CHECK (
    CASE WHEN kind IN ('made_admin', 'made_member', 'workspace_given', 'removed', 'workspace_deleted')
      THEN workspace_title IS NOT NULL AND num_nonnulls(project_id, prd_id, node_id) = 0
        AND (workspace_id IS NULL) = (kind IN ('removed', 'workspace_deleted'))
      ELSE workspace_title IS NULL AND num_nonnulls(project_id, prd_id, node_id) = 1 AND workspace_id IS NOT NULL
    END);

DROP POLICY notices_select ON insideout.notices;
CREATE POLICY notices_select ON insideout.notices FOR SELECT USING (
  (user_id = insideout.current_user_id() OR (sender_id = insideout.current_user_id() AND kind = 'urgent'))
  AND (workspace_id IS NULL OR insideout._is_member(workspace_id, insideout.current_user_id())));

-- Who did it: the reader may share no workspace with them any more, so the
-- users policy hides them. '' for an account that was deleted.
CREATE FUNCTION insideout._notice_sender(p_id uuid) RETURNS text
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp STABLE AS $$
  SELECT CASE WHEN u.email = 'erased:' || u.id THEN '' ELSE u.username END
  FROM insideout.notices n JOIN insideout.users u ON u.id = n.sender_id
  WHERE n.id = p_id AND n.user_id = insideout.current_user_id() AND n.workspace_title IS NOT NULL
$$;

-- A new role, or an end. The newest word on it replaces the older ones.
CREATE FUNCTION insideout._notice_member() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = insideout, pg_temp AS $$
DECLARE
  v_title text;
BEGIN
  DELETE FROM insideout.notices WHERE workspace_id = OLD.workspace_id AND user_id = OLD.user_id AND workspace_title IS NOT NULL;
  IF TG_OP = 'UPDATE' THEN
    SELECT title INTO v_title FROM insideout.workspaces WHERE id = OLD.workspace_id;
  ELSE
    -- Whoever goes knows the workspace's code, so it changes, however they go.
    -- A workspace that is being deleted is not found any more: its members
    -- have been told that.
    UPDATE insideout.workspaces SET code = replace(gen_random_uuid()::text, '-', '')
    WHERE id = OLD.workspace_id RETURNING title INTO v_title;
  END IF;
  IF v_title IS NOT NULL AND OLD.user_id <> insideout.current_user_id() THEN
    INSERT INTO insideout.notices (workspace_id, user_id, sender_id, kind, workspace_title)
    VALUES (CASE WHEN TG_OP = 'UPDATE' THEN OLD.workspace_id END, OLD.user_id, insideout.current_user_id(),
            CASE WHEN TG_OP = 'UPDATE' THEN 'made_' || NEW.role ELSE 'removed' END, v_title);
  END IF;
  RETURN NULL;
END
$$;
CREATE TRIGGER workspace_memberships_notice_role AFTER UPDATE OF role ON insideout.workspace_memberships
  FOR EACH ROW WHEN (NEW.role IS DISTINCT FROM OLD.role) EXECUTE FUNCTION insideout._notice_member();
CREATE TRIGGER workspace_memberships_notice_end AFTER DELETE ON insideout.workspace_memberships
  FOR EACH ROW EXECUTE FUNCTION insideout._notice_member();

-- A new owner; being made a manager on the way there is not said twice.
CREATE FUNCTION insideout._notice_workspace_given() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = insideout, pg_temp AS $$
BEGIN
  DELETE FROM insideout.notices WHERE workspace_id = NEW.id AND user_id = NEW.creator_id AND workspace_title IS NOT NULL;
  INSERT INTO insideout.notices (workspace_id, user_id, sender_id, kind, workspace_title)
  SELECT NEW.id, NEW.creator_id, insideout.current_user_id(), 'workspace_given', NEW.title
  WHERE NEW.creator_id <> insideout.current_user_id();
  RETURN NULL;
END
$$;
CREATE TRIGGER workspaces_notice_given AFTER UPDATE OF creator_id ON insideout.workspaces
  FOR EACH ROW WHEN (NEW.creator_id IS DISTINCT FROM OLD.creator_id) EXECUTE FUNCTION insideout._notice_workspace_given();

CREATE FUNCTION insideout._notice_workspace_deleted() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = insideout, pg_temp AS $$
BEGIN
  INSERT INTO insideout.notices (user_id, sender_id, kind, workspace_title)
  SELECT m.user_id, insideout.current_user_id(), 'workspace_deleted', OLD.title FROM insideout.workspace_memberships m
  WHERE m.workspace_id = OLD.id AND m.user_id <> insideout.current_user_id();
  RETURN OLD;
END
$$;
CREATE TRIGGER workspaces_notice_deleted BEFORE DELETE ON insideout.workspaces
  FOR EACH ROW EXECUTE FUNCTION insideout._notice_workspace_deleted();

REVOKE EXECUTE ON FUNCTION insideout._notice_sender(uuid), insideout._notice_member(), insideout._notice_workspace_given(),
  insideout._notice_workspace_deleted() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION insideout._notice_sender(uuid) TO insideout_app;
