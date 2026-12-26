-- How many tasks each member of a workspace owns: what loses its owner when
-- they go. An admin, who may remove them, gets everybody's count, hidden tasks
-- included; anyone else gets their own.
CREATE FUNCTION insideout._member_task_counts(p_workspace_id uuid) RETURNS TABLE (user_id uuid, tasks integer)
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp STABLE AS $$
  SELECT n.owner_user_id, count(*)::integer
  FROM insideout.projects p JOIN insideout.roadmap_nodes n ON n.project_id = p.id
  WHERE p.workspace_id = p_workspace_id AND n.owner_user_id IS NOT NULL
    AND insideout._is_member(p_workspace_id, insideout.current_user_id())
    AND (n.owner_user_id = insideout.current_user_id()
         OR insideout._is_admin(p_workspace_id, insideout.current_user_id()))
  GROUP BY n.owner_user_id
$$;

REVOKE EXECUTE ON FUNCTION insideout._member_task_counts(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION insideout._member_task_counts(uuid) TO insideout_app;
