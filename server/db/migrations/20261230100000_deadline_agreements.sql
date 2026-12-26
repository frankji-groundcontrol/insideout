-- Deadlines are agreed between two sides (docs/architecture/roadmap-tree.md,
-- "Deadlines"): the person in charge of a task, and whoever can change what it
-- hangs from. A date is a calendar day in the workspace's time zone.
ALTER TABLE insideout.workspaces
  ADD COLUMN IF NOT EXISTS time_zone text NOT NULL DEFAULT 'UTC' CHECK (time_zone <> '');

-- deadline_agreed_by is the person in charge the agreement binds: once someone
-- else is in charge, the date is no longer agreed. Dates from before have no
-- deadline_by, so nobody is asked about them.
ALTER TABLE insideout.roadmap_nodes
  ADD COLUMN IF NOT EXISTS deadline_by uuid REFERENCES insideout.users(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS deadline_agreed_by uuid REFERENCES insideout.users(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS first_deadline timestamptz,
  ADD COLUMN IF NOT EXISTS deadline_suggested timestamptz,
  ADD COLUMN IF NOT EXISTS deadline_suggested_by uuid REFERENCES insideout.users(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS deadline_note text NOT NULL DEFAULT '';
CREATE INDEX IF NOT EXISTS roadmap_nodes_deadline_by_idx ON insideout.roadmap_nodes (deadline_by);
CREATE INDEX IF NOT EXISTS roadmap_nodes_deadline_agreed_by_idx ON insideout.roadmap_nodes (deadline_agreed_by);
CREATE INDEX IF NOT EXISTS roadmap_nodes_deadline_suggested_by_idx ON insideout.roadmap_nodes (deadline_suggested_by);

ALTER TABLE insideout.project_updates DROP CONSTRAINT project_updates_kind_check;
ALTER TABLE insideout.project_updates ADD CONSTRAINT project_updates_kind_check
  CHECK (kind IN ('progress', 'blocker', 'note', 'agent_checkpoint', 'agent_proposal',
                  'node_delegated', 'node_handed_back', 'node_done', 'node_deadline'));

-- May change what a task hangs from: the side "above" it.
CREATE FUNCTION insideout._above_node(p_parent_id uuid, p_project_id uuid, p_user_id uuid) RETURNS boolean
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp STABLE AS $$
  SELECT CASE WHEN p_parent_id IS NULL THEN insideout._page_level('project', p_project_id, p_user_id)
              ELSE insideout._page_level('task', p_parent_id, p_user_id) END >= 2
$$;

-- The two sides of each given task the caller sees: the person in charge (its
-- owner, else the nearest one above it, else the project's), whether that
-- person is above it as well, and whether the caller is.
CREATE FUNCTION insideout._deadline_sides(p_ids uuid[])
RETURNS TABLE (id uuid, in_charge uuid, in_charge_name text, in_charge_above boolean, caller_above boolean)
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp STABLE AS $$
  WITH RECURSIVE up AS (
    SELECT n.id AS start, n.parent_id, n.owner_user_id FROM insideout.roadmap_nodes n
    WHERE n.id = ANY(p_ids) AND insideout._page_level('task', n.id, insideout.current_user_id()) >= 1
    UNION ALL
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

REVOKE EXECUTE ON FUNCTION insideout._above_node(uuid, uuid, uuid), insideout._deadline_sides(uuid[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION insideout._above_node(uuid, uuid, uuid), insideout._deadline_sides(uuid[]) TO insideout_app;
