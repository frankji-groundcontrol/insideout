-- The answers people waited for (docs/architecture/alerts.md): "not now" to a
-- request for access, the note and the right word on a task handed over or
-- back, and a word to the workspace's managers when a PRD asks for review.
ALTER TABLE insideout.notices DROP CONSTRAINT notices_kind_check;
ALTER TABLE insideout.notices ADD CONSTRAINT notices_kind_check CHECK (kind IN (
  'urgent', 'finished', 'assigned', 'returned', 'accepted', 'declined', 'access_asked', 'access_refused', 'shared', 'review_asked'));

-- An owner change writes its history row in the same transaction, after the
-- trigger on the task has told the new person: the row knows the note, and
-- whether the task was handed back.
CREATE FUNCTION insideout._notice_assignment() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = insideout, pg_temp AS $$
BEGIN
  UPDATE insideout.notices
  SET note = NEW.note, kind = CASE WHEN NEW.kind = 'handback' THEN 'returned' ELSE kind END
  WHERE node_id = NEW.node_id AND sender_id = NEW.assigned_by AND kind IN ('assigned', 'returned')
    AND created_at = now() AND read_at IS NULL;
  RETURN NULL;
END
$$;
CREATE TRIGGER roadmap_node_assignments_notice AFTER INSERT ON insideout.roadmap_node_assignments
  FOR EACH ROW EXECUTE FUNCTION insideout._notice_assignment();

-- A request for access stays open until it is answered, or for a week: then
-- the person may ask again, and the new request takes the old one's place.
CREATE OR REPLACE FUNCTION insideout._ask_access(p_kind text, p_id uuid, p_note text) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = insideout, pg_temp AS $$
DECLARE
  v_me uuid := insideout.current_user_id();
  v_ws uuid;
  v_to uuid;
BEGIN
  IF p_kind = 'project' THEN
    SELECT workspace_id, owner_id INTO v_ws, v_to FROM insideout.projects WHERE id = p_id;
  ELSIF p_kind = 'prd' THEN
    SELECT workspace_id, author_id INTO v_ws, v_to FROM insideout.prds WHERE id = p_id;
  ELSE
    SELECT insideout._project_workspace(project_id), insideout._node_charge(id) INTO v_ws, v_to FROM insideout.roadmap_nodes WHERE id = p_id;
  END IF;
  IF v_ws IS NULL OR NOT insideout._is_member(v_ws, v_me) OR insideout._page_level(p_kind, p_id, v_me) >= 1
     OR p_id IN (SELECT insideout._asked_access()) THEN
    RETURN;
  END IF;
  -- Someone who left cannot answer; the workspace's owner can.
  IF v_to IS NULL OR NOT insideout._is_member(v_ws, v_to) THEN
    SELECT creator_id INTO v_to FROM insideout.workspaces WHERE id = v_ws;
  END IF;
  UPDATE insideout.notices SET closed_at = now()
  WHERE sender_id = v_me AND kind = 'access_asked' AND closed_at IS NULL AND p_id IN (project_id, prd_id, node_id);
  INSERT INTO insideout.notices (workspace_id, user_id, sender_id, kind, project_id, prd_id, node_id, note)
  VALUES (v_ws, v_to, v_me, 'access_asked', CASE p_kind WHEN 'project' THEN p_id END, CASE p_kind WHEN 'prd' THEN p_id END,
          CASE p_kind WHEN 'task' THEN p_id END, p_note);
END
$$;

-- The pages the caller has asked for and has no answer about. Only a member's
-- request is stored, so to anyone else this says nothing about any page.
CREATE FUNCTION insideout._asked_access() RETURNS SETOF uuid
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp STABLE AS $$
  SELECT COALESCE(node_id, prd_id, project_id) FROM insideout.notices
  WHERE sender_id = insideout.current_user_id() AND kind = 'access_asked' AND closed_at IS NULL
    AND created_at > now() - interval '7 days' AND insideout._is_member(workspace_id, insideout.current_user_id())
$$;

-- "Not now": closes a request for access made to the caller and tells whoever
-- made it. False when there is no such open request.
CREATE FUNCTION insideout._refuse_access(p_id uuid) RETURNS boolean
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp AS $$
  WITH closed AS (
    UPDATE insideout.notices SET closed_at = now()
    WHERE id = p_id AND kind = 'access_asked' AND closed_at IS NULL AND user_id = insideout.current_user_id()
      AND insideout._is_member(workspace_id, insideout.current_user_id())
    RETURNING workspace_id, user_id, sender_id, project_id, prd_id, node_id
  ), told AS (
    INSERT INTO insideout.notices (workspace_id, user_id, sender_id, kind, project_id, prd_id, node_id)
    SELECT workspace_id, sender_id, user_id, 'access_refused', project_id, prd_id, node_id FROM closed
  )
  SELECT EXISTS (SELECT 1 FROM closed)
$$;

-- A PRD that goes to review tells each manager who can open it; once one of
-- them has decided, it leaves everybody's bell.
CREATE FUNCTION insideout._notice_review() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = insideout, pg_temp AS $$
DECLARE
  v_me uuid := COALESCE(insideout.current_user_id(), NEW.author_id);
BEGIN
  UPDATE insideout.notices SET closed_at = now() WHERE prd_id = NEW.id AND kind = 'review_asked' AND closed_at IS NULL;
  IF NEW.status = 'reviewing' THEN
    INSERT INTO insideout.notices (workspace_id, user_id, sender_id, kind, prd_id)
    SELECT NEW.workspace_id, m.user_id, v_me, 'review_asked', NEW.id FROM insideout.workspace_memberships m
    WHERE m.workspace_id = NEW.workspace_id AND m.role = 'admin' AND m.user_id <> v_me
      AND insideout._page_level('prd', NEW.id, m.user_id) >= 1;
  END IF;
  RETURN NULL;
END
$$;
CREATE TRIGGER prds_notice AFTER UPDATE OF status ON insideout.prds
  FOR EACH ROW WHEN (NEW.status IS DISTINCT FROM OLD.status) EXECUTE FUNCTION insideout._notice_review();

REVOKE EXECUTE ON FUNCTION insideout._notice_assignment(), insideout._notice_review(), insideout._asked_access(),
  insideout._refuse_access(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION insideout._asked_access(), insideout._refuse_access(uuid) TO insideout_app;
