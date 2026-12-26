-- Messages to one person (docs/architecture/alerts.md): urgent requests, which
-- greet them until read, and quiet ones for the bell.
CREATE TABLE insideout.notices (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  workspace_id uuid NOT NULL REFERENCES insideout.workspaces(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES insideout.users(id) ON DELETE CASCADE,
  sender_id uuid NOT NULL REFERENCES insideout.users(id) ON DELETE CASCADE,
  kind text NOT NULL CHECK (kind IN ('urgent', 'finished', 'assigned', 'returned', 'accepted', 'declined', 'access_asked', 'shared')),
  project_id uuid REFERENCES insideout.projects(id) ON DELETE CASCADE,
  prd_id uuid REFERENCES insideout.prds(id) ON DELETE CASCADE,
  node_id uuid REFERENCES insideout.roadmap_nodes(id) ON DELETE CASCADE,
  -- The reason; for accepted and declined, the suggested day.
  note text NOT NULL DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now(),
  read_at timestamptz,
  -- Closed: taken back, or what it asked for has happened. Shown nowhere.
  closed_at timestamptz,
  CHECK (num_nonnulls(project_id, prd_id, node_id) = 1)
);
CREATE INDEX ON insideout.notices (user_id, created_at DESC);
CREATE INDEX ON insideout.notices (sender_id, created_at DESC);
CREATE INDEX ON insideout.notices (workspace_id);
CREATE INDEX ON insideout.notices (project_id);
CREATE INDEX ON insideout.notices (prd_id);
CREATE INDEX ON insideout.notices (node_id);
CREATE UNIQUE INDEX notices_one_open_urgent ON insideout.notices (node_id, sender_id) WHERE kind = 'urgent' AND closed_at IS NULL;

-- When the person last read that tasks of theirs are late; it is back the next day.
ALTER TABLE insideout.users ADD COLUMN overdue_read_at timestamptz;
GRANT SELECT (overdue_read_at) ON insideout.users TO insideout_app;
CREATE FUNCTION insideout._read_overdue() RETURNS void
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp AS $$
  UPDATE insideout.users SET overdue_read_at = now() WHERE id = insideout.current_user_id()
$$;

-- The person in charge of a task: its owner, else the nearest one above, else
-- the project's.
CREATE FUNCTION insideout._node_charge(p_id uuid) RETURNS uuid
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp STABLE AS $$
  WITH RECURSIVE up AS (
    SELECT parent_id, owner_user_id, project_id FROM insideout.roadmap_nodes WHERE id = p_id
    UNION ALL
    SELECT a.parent_id, a.owner_user_id, a.project_id FROM up JOIN insideout.roadmap_nodes a ON a.id = up.parent_id
    WHERE up.owner_user_id IS NULL
  )
  SELECT COALESCE((SELECT owner_user_id FROM up WHERE owner_user_id IS NOT NULL),
                  (SELECT p.owner_id FROM insideout.projects p WHERE p.id = (SELECT project_id FROM up LIMIT 1)))
$$;

ALTER TABLE insideout.notices ENABLE ROW LEVEL SECURITY;
ALTER TABLE insideout.notices FORCE ROW LEVEL SECURITY;
CREATE POLICY notices_select ON insideout.notices FOR SELECT USING (
  (user_id = insideout.current_user_id() OR (sender_id = insideout.current_user_id() AND kind = 'urgent'))
  AND insideout._is_member(workspace_id, insideout.current_user_id()));
-- Only an urgent request is written by hand, to whoever is in charge.
CREATE POLICY notices_insert ON insideout.notices FOR INSERT WITH CHECK (
  kind = 'urgent' AND sender_id = insideout.current_user_id()
  AND insideout._page_level('task', node_id, insideout.current_user_id()) >= 1
  AND user_id = insideout._node_charge(node_id)
  AND workspace_id = insideout._project_workspace(insideout._node_project(node_id)));
CREATE POLICY notices_update ON insideout.notices FOR UPDATE USING (
  user_id = insideout.current_user_id() OR (sender_id = insideout.current_user_id() AND kind = 'urgent'));
CREATE POLICY notices_delete ON insideout.notices FOR DELETE USING (
  insideout.current_user_id() IN (user_id, sender_id));

-- What happens to a task tells whom it concerns, whichever way it is written.
CREATE FUNCTION insideout._notice_task() RETURNS trigger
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
    -- An open urgent request goes along to the new person in charge.
    -- shortcut: moving a task under another one, or a new project owner, does
    -- not; add it when requests get lost that way.
    WITH RECURSIVE below AS (
      SELECT NEW.id AS id
      UNION ALL
      SELECT c.id FROM below JOIN insideout.roadmap_nodes c ON c.parent_id = below.id
    )
    UPDATE insideout.notices n
    SET user_id = insideout._node_charge(n.node_id), read_at = NULL,
        closed_at = CASE WHEN insideout._node_charge(n.node_id) = n.sender_id THEN now() END
    WHERE n.kind = 'urgent' AND n.closed_at IS NULL AND n.node_id IN (SELECT id FROM below)
      AND insideout._node_charge(n.node_id) <> n.user_id;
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
CREATE TRIGGER roadmap_nodes_notice AFTER UPDATE OF status, owner_user_id, deadline_suggested ON insideout.roadmap_nodes
  FOR EACH ROW EXECUTE FUNCTION insideout._notice_task();

-- Asks whoever is in charge of a page to open it to the caller. It answers
-- nothing: a page that is not there must look like one that is closed.
CREATE FUNCTION insideout._ask_access(p_kind text, p_id uuid, p_note text) RETURNS void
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
  IF v_ws IS NULL OR NOT insideout._is_member(v_ws, v_me) OR insideout._page_level(p_kind, p_id, v_me) >= 1 THEN
    RETURN;
  END IF;
  -- Someone who left cannot answer; the workspace's owner can.
  IF v_to IS NULL OR NOT insideout._is_member(v_ws, v_to) THEN
    SELECT creator_id INTO v_to FROM insideout.workspaces WHERE id = v_ws;
  END IF;
  INSERT INTO insideout.notices (workspace_id, user_id, sender_id, kind, project_id, prd_id, node_id, note)
  SELECT v_ws, v_to, v_me, 'access_asked', CASE p_kind WHEN 'project' THEN p_id END, CASE p_kind WHEN 'prd' THEN p_id END,
         CASE p_kind WHEN 'task' THEN p_id END, p_note
  WHERE NOT EXISTS (
    SELECT 1 FROM insideout.notices WHERE sender_id = v_me AND kind = 'access_asked' AND read_at IS NULL AND closed_at IS NULL
      AND p_id IN (project_id, prd_id, node_id));
END
$$;

-- Opening the page answers the question and tells who asked.
CREATE FUNCTION insideout._notice_shared() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = insideout, pg_temp AS $$
BEGIN
  WITH closed AS (
    UPDATE insideout.notices SET closed_at = now()
    WHERE kind = 'access_asked' AND closed_at IS NULL AND sender_id = NEW.user_id
      AND COALESCE(NEW.project_id, NEW.prd_id, NEW.node_id) IN (project_id, prd_id, node_id)
    RETURNING id
  )
  INSERT INTO insideout.notices (workspace_id, user_id, sender_id, kind, project_id, prd_id, node_id)
  SELECT NEW.workspace_id, NEW.user_id, insideout.current_user_id(), 'shared', NEW.project_id, NEW.prd_id, NEW.node_id
  WHERE EXISTS (SELECT 1 FROM closed) AND insideout.current_user_id() <> NEW.user_id;
  RETURN NULL;
END
$$;
CREATE TRIGGER page_grants_notice AFTER INSERT OR UPDATE ON insideout.page_grants
  FOR EACH ROW EXECUTE FUNCTION insideout._notice_shared();

REVOKE UPDATE ON insideout.notices FROM insideout_app;
GRANT SELECT, INSERT, DELETE, UPDATE (read_at, closed_at) ON insideout.notices TO insideout_app;
REVOKE EXECUTE ON FUNCTION insideout._read_overdue(), insideout._node_charge(uuid), insideout._ask_access(text, uuid, text),
  insideout._notice_task(), insideout._notice_shared() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION insideout._read_overdue(), insideout._node_charge(uuid), insideout._ask_access(text, uuid, text) TO insideout_app;
