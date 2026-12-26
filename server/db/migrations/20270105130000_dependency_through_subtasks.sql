-- A task is finished only once the tasks below it are. So a task that is waited
-- on also waits, through its sub-tasks, on what they wait on: a link back to the
-- waiting task is a loop that nobody could finish.
CREATE OR REPLACE FUNCTION insideout._dependency_problem(p_node_id uuid, p_depends_on_id uuid) RETURNS text
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp STABLE AS $$
  WITH RECURSIVE up1 AS (
    SELECT id, parent_id FROM insideout.roadmap_nodes WHERE id = p_node_id
    UNION
    SELECT n.id, n.parent_id FROM insideout.roadmap_nodes n JOIN up1 ON n.id = up1.parent_id
  ), up2 AS (
    SELECT id, parent_id FROM insideout.roadmap_nodes WHERE id = p_depends_on_id
    UNION
    SELECT n.id, n.parent_id FROM insideout.roadmap_nodes n JOIN up2 ON n.id = up2.parent_id
  ), reach AS (
    SELECT p_depends_on_id AS id
    UNION
    SELECT s.id FROM reach r CROSS JOIN LATERAL (
      SELECT d.depends_on_id AS id FROM insideout.roadmap_dependencies d WHERE d.node_id = r.id
      UNION ALL
      SELECT n.id FROM insideout.roadmap_nodes n WHERE n.parent_id = r.id
    ) s
  )
  SELECT CASE
    WHEN EXISTS (SELECT 1 FROM insideout.roadmap_dependencies WHERE node_id = p_node_id AND depends_on_id = p_depends_on_id) THEN 'exists'
    WHEN EXISTS (SELECT 1 FROM up1 WHERE id = p_depends_on_id) OR EXISTS (SELECT 1 FROM up2 WHERE id = p_node_id) THEN 'in_tree'
    WHEN EXISTS (SELECT 1 FROM reach WHERE id = p_node_id) THEN 'cycle'
    ELSE '' END
$$;
REVOKE ALL ON FUNCTION insideout._dependency_problem(uuid, uuid) FROM PUBLIC;
