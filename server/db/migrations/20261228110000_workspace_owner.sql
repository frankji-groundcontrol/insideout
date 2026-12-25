-- The workspace owner (docs/plans/2026-12-26-task-management.md, step 2) is
-- workspaces.creator_id: always an admin member, never demoted or removed by
-- someone else, and handed over by themself.

-- A creator who left or was demoted under the old rules: the admin who has
-- been there longest takes the workspace over. One without any admin keeps its
-- creator; nothing here can name a better one.
UPDATE insideout.workspaces w SET creator_id = a.user_id
FROM (
  SELECT DISTINCT ON (workspace_id) workspace_id, user_id FROM insideout.workspace_memberships
  WHERE role = 'admin' ORDER BY workspace_id, created_at, user_id
) a
WHERE a.workspace_id = w.id AND NOT EXISTS (
  SELECT 1 FROM insideout.workspace_memberships m
  WHERE m.workspace_id = w.id AND m.user_id = w.creator_id AND m.role = 'admin');

CREATE FUNCTION insideout._is_workspace_owner(p_workspace_id uuid, p_user_id uuid) RETURNS boolean
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp STABLE AS $$
  SELECT EXISTS (SELECT 1 FROM insideout.workspaces WHERE id = p_workspace_id AND creator_id = p_user_id)
$$;

-- Gives the workspace to another member, who becomes an admin; the old owner
-- stays one. false when the caller is not the owner or the other no member.
CREATE FUNCTION insideout.transfer_workspace(p_workspace_id uuid, p_to uuid) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path = insideout, pg_temp AS $$
BEGIN
  IF NOT insideout._is_workspace_owner(p_workspace_id, insideout.current_user_id()) THEN
    RETURN false;
  END IF;
  UPDATE insideout.workspace_memberships SET role = 'admin' WHERE workspace_id = p_workspace_id AND user_id = p_to;
  IF NOT FOUND THEN
    RETURN false;
  END IF;
  UPDATE insideout.workspaces SET creator_id = p_to WHERE id = p_workspace_id;
  RETURN true;
END
$$;

-- An erased owner's workspace goes to the longest-standing admin, else member
-- (20261020140000): that member is now made an admin too.
CREATE OR REPLACE FUNCTION insideout.reassign_workspace_creator(p_workspace_id uuid, p_from uuid) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path = insideout, pg_temp AS $$
DECLARE
  v_to uuid;
BEGIN
  IF insideout.current_user_id() IS DISTINCT FROM p_from OR NOT insideout._is_workspace_owner(p_workspace_id, p_from) THEN
    RAISE EXCEPTION 'reassign_workspace_creator: actor is not the creator being replaced'
      USING ERRCODE = 'insufficient_privilege';
  END IF;
  SELECT m.user_id INTO v_to FROM insideout.workspace_memberships m
  WHERE m.workspace_id = p_workspace_id AND m.user_id <> p_from
  ORDER BY (m.role = 'admin') DESC, m.created_at ASC, m.user_id ASC LIMIT 1;
  RETURN v_to IS NOT NULL AND insideout.transfer_workspace(p_workspace_id, v_to);
END
$$;

REVOKE ALL ON FUNCTION insideout._is_workspace_owner(uuid, uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION insideout.transfer_workspace(uuid, uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION insideout._is_workspace_owner(uuid, uuid) TO insideout_app;
GRANT EXECUTE ON FUNCTION insideout.transfer_workspace(uuid, uuid) TO insideout_app;

DROP POLICY workspace_memberships_update ON insideout.workspace_memberships;
CREATE POLICY workspace_memberships_update ON insideout.workspace_memberships FOR UPDATE USING (
  insideout._is_admin(workspace_memberships.workspace_id, insideout.current_user_id())
  AND NOT insideout._is_workspace_owner(workspace_memberships.workspace_id, workspace_memberships.user_id));
DROP POLICY workspace_memberships_delete ON insideout.workspace_memberships;
CREATE POLICY workspace_memberships_delete ON insideout.workspace_memberships FOR DELETE USING (
  (workspace_memberships.user_id = insideout.current_user_id()
   OR insideout._is_admin(workspace_memberships.workspace_id, insideout.current_user_id()))
  AND NOT insideout._is_workspace_owner(workspace_memberships.workspace_id, workspace_memberships.user_id));
