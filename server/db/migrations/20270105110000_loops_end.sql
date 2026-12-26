-- Walking the tree stops when tasks form a loop. The app makes none, but data
-- from elsewhere can hold one, and a write then ran until the statement
-- timeout. UNION drops a row it has seen; the rest of each function is as it was.

CREATE OR REPLACE FUNCTION insideout._urgent_follow(p_project uuid, p_root uuid) RETURNS void
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp AS $$
  WITH RECURSIVE below AS (
    SELECT id FROM insideout.roadmap_nodes
    WHERE project_id = p_project AND (id = p_root OR (p_root IS NULL AND parent_id IS NULL))
    UNION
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

CREATE OR REPLACE FUNCTION insideout._node_charge(p_id uuid) RETURNS uuid
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp STABLE AS $$
  WITH RECURSIVE up AS (
    SELECT parent_id, owner_user_id, project_id FROM insideout.roadmap_nodes WHERE id = p_id
    UNION
    SELECT a.parent_id, a.owner_user_id, a.project_id FROM up JOIN insideout.roadmap_nodes a ON a.id = up.parent_id
    WHERE up.owner_user_id IS NULL
  )
  SELECT COALESCE((SELECT owner_user_id FROM up WHERE owner_user_id IS NOT NULL),
                  (SELECT p.owner_id FROM insideout.projects p WHERE p.id = (SELECT project_id FROM up LIMIT 1)))
$$;

CREATE OR REPLACE FUNCTION insideout._deadline_sides(p_ids uuid[])
RETURNS TABLE (id uuid, in_charge uuid, in_charge_name text, in_charge_above boolean, caller_above boolean)
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp STABLE AS $$
  WITH RECURSIVE up AS (
    SELECT n.id AS start, n.parent_id, n.owner_user_id FROM insideout.roadmap_nodes n
    WHERE n.id = ANY(p_ids) AND insideout._page_level('task', n.id, insideout.current_user_id()) >= 1
    UNION
    SELECT up.start, a.parent_id, a.owner_user_id FROM up JOIN insideout.roadmap_nodes a ON a.id = up.parent_id
    WHERE up.owner_user_id IS NULL
  ), charge AS (
    SELECT n.id, n.parent_id, n.project_id, COALESCE(max(up.owner_user_id::text)::uuid, p.owner_id) AS in_charge
    FROM up JOIN insideout.roadmap_nodes n ON n.id = up.start JOIN insideout.projects p ON p.id = n.project_id
    GROUP BY n.id, p.owner_id
  )
  SELECT c.id, c.in_charge, COALESCE(u.username, ''),
         insideout._above_node(c.parent_id, c.project_id, c.in_charge),
         insideout._above_node(c.parent_id, c.project_id, insideout.current_user_id())
  FROM charge c LEFT JOIN insideout.users u ON u.id = c.in_charge
$$;
