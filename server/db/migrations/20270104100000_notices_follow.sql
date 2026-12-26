-- An open urgent request goes along with its task to whoever is in charge now:
-- when the task or one above it changes hands or moves, and when the project
-- gets a new owner (docs/architecture/alerts.md).
CREATE FUNCTION insideout._urgent_follow(p_project uuid, p_root uuid) RETURNS void
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp AS $$
  WITH RECURSIVE below AS (
    SELECT id FROM insideout.roadmap_nodes
    WHERE project_id = p_project AND (id = p_root OR (p_root IS NULL AND parent_id IS NULL))
    UNION ALL
    SELECT c.id FROM below JOIN insideout.roadmap_nodes c ON c.parent_id = below.id
  ), moved AS (
    SELECT n.id, insideout._node_charge(n.node_id) AS charge
    FROM insideout.notices n JOIN below ON below.id = n.node_id
    WHERE n.kind = 'urgent' AND n.closed_at IS NULL
  )
  UPDATE insideout.notices n
  SET user_id = m.charge, read_at = NULL, closed_at = CASE WHEN m.charge = n.sender_id THEN now() END
  FROM moved m WHERE n.id = m.id AND m.charge <> n.user_id
$$;

CREATE OR REPLACE FUNCTION insideout._notice_task() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = insideout, pg_temp AS $$
DECLARE
  v_me uuid := insideout.current_user_id();
  v_ws uuid := insideout._project_workspace(NEW.project_id);
  v_open boolean := NEW.status NOT IN ('done', 'validated');
  v_charge uuid;
BEGIN
  IF NOT v_open AND OLD.status NOT IN ('done', 'validated') THEN
    WITH closed AS (
      UPDATE insideout.notices SET closed_at = now()
      WHERE node_id = NEW.id AND kind = 'urgent' AND closed_at IS NULL RETURNING sender_id
    )
    INSERT INTO insideout.notices (workspace_id, user_id, sender_id, kind, node_id)
    SELECT v_ws, sender_id, v_me, 'finished', NEW.id FROM closed WHERE sender_id <> v_me;
  END IF;

  IF NEW.owner_user_id IS DISTINCT FROM OLD.owner_user_id THEN
    v_charge := insideout._node_charge(NEW.id);
    DELETE FROM insideout.notices WHERE node_id = NEW.id AND kind IN ('assigned', 'returned') AND read_at IS NULL;
    IF v_open AND v_charge <> v_me THEN
      INSERT INTO insideout.notices (workspace_id, user_id, sender_id, kind, node_id)
      VALUES (v_ws, v_charge, v_me, CASE WHEN NEW.owner_user_id IS NULL THEN 'returned' ELSE 'assigned' END, NEW.id);
    END IF;
  END IF;
  IF (NEW.owner_user_id, NEW.parent_id) IS DISTINCT FROM (OLD.owner_user_id, OLD.parent_id) THEN
    PERFORM insideout._urgent_follow(NEW.project_id, NEW.id);
  END IF;

  IF v_open AND OLD.deadline_suggested IS NOT NULL AND NEW.deadline_suggested IS NULL AND OLD.deadline_suggested_by <> v_me THEN
    INSERT INTO insideout.notices (workspace_id, user_id, sender_id, kind, node_id, note)
    VALUES (v_ws, OLD.deadline_suggested_by, v_me,
            CASE WHEN NEW.deadline = OLD.deadline_suggested THEN 'accepted' ELSE 'declined' END,
            NEW.id, to_char(OLD.deadline_suggested AT TIME ZONE 'UTC', 'YYYY-MM-DD'));
  END IF;
  RETURN NULL;
END
$$;
DROP TRIGGER roadmap_nodes_notice ON insideout.roadmap_nodes;
CREATE TRIGGER roadmap_nodes_notice AFTER UPDATE OF status, owner_user_id, parent_id, deadline_suggested ON insideout.roadmap_nodes
  FOR EACH ROW EXECUTE FUNCTION insideout._notice_task();

CREATE FUNCTION insideout._notice_project() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = insideout, pg_temp AS $$
BEGIN
  PERFORM insideout._urgent_follow(NEW.id, NULL);
  RETURN NULL;
END
$$;
CREATE TRIGGER projects_notice AFTER UPDATE OF owner_id ON insideout.projects
  FOR EACH ROW WHEN (NEW.owner_id IS DISTINCT FROM OLD.owner_id) EXECUTE FUNCTION insideout._notice_project();

REVOKE EXECUTE ON FUNCTION insideout._urgent_follow(uuid, uuid), insideout._notice_project() FROM PUBLIC;
