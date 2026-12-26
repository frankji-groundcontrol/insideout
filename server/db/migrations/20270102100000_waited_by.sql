-- The mirror of _waits_on: the unfinished tasks that wait on each given task.
-- One the caller cannot open has no title, but its owner's name, so nobody
-- holds up a colleague without knowing it.
CREATE FUNCTION insideout._waited_by(p_ids uuid[]) RETURNS TABLE (node_id uuid, id uuid, title text, status text, restricted boolean, owner_name text, deadline timestamptz)
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp STABLE AS $$
  SELECT w.node_id, w.id, CASE WHEN w.seen THEN w.title ELSE '' END, w.status, NOT w.seen, w.owner_name, w.deadline
  FROM (
    SELECT d.depends_on_id AS node_id, t.id, t.title, t.status, t.deadline, d.created_at,
           COALESCE(u.username, '') AS owner_name,
           insideout._node_level(t.id, t.parent_id, t.project_id, t.owner_user_id, t.restricted, insideout.current_user_id()) >= 1 AS seen
    FROM insideout.roadmap_dependencies d
    JOIN insideout.roadmap_nodes t ON t.id = d.node_id
    LEFT JOIN insideout.users u ON u.id = t.owner_user_id
    WHERE d.depends_on_id = ANY(p_ids) AND t.status NOT IN ('done', 'validated')
      AND insideout._page_level('task', d.depends_on_id, insideout.current_user_id()) >= 1
  ) w
  ORDER BY w.node_id, w.created_at, w.id
$$;

REVOKE EXECUTE ON FUNCTION insideout._waited_by(uuid[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION insideout._waited_by(uuid[]) TO insideout_app;

-- The projects of the caller's workspaces. A list over all of them narrows to
-- these through the index first; the read policy alone would weigh every task
-- there is.
CREATE FUNCTION insideout._my_project_ids() RETURNS SETOF uuid
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp STABLE AS $$
  SELECT p.id FROM insideout.projects p
  JOIN insideout.workspace_memberships m ON m.workspace_id = p.workspace_id
  WHERE m.user_id = insideout.current_user_id()
$$;

REVOKE EXECUTE ON FUNCTION insideout._my_project_ids() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION insideout._my_project_ids() TO insideout_app;
