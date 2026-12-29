-- Hardening for roadmap bookmarks and follower alerts (audit findings P1 #3,
-- #4, P2 #8, #9, #10, #11, and least-privilege EXECUTE revocation).

-- Actor-bound removal that bypasses node visibility so a revoked bookmark is
-- really deleted instead of lingering dormant until access returns.
CREATE FUNCTION insideout._remove_bookmark(p_node_id uuid) RETURNS void
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp AS $$
  DELETE FROM insideout.roadmap_bookmarks
  WHERE user_id = insideout.current_user_id() AND node_id = p_node_id
$$;

-- Purge every bookmark owned by the acting user, including hidden nodes, for
-- account erasure.
CREATE FUNCTION insideout._purge_my_bookmarks() RETURNS void
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp AS $$
  DELETE FROM insideout.roadmap_bookmarks
  WHERE user_id = insideout.current_user_id()
$$;

-- Purge one member's bookmarks inside a workspace when they leave or are
-- removed, including hidden nodes.
CREATE FUNCTION insideout._clear_member_bookmarks(p_workspace uuid, p_user uuid) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = insideout, pg_temp AS $$
DECLARE
  v_me uuid := insideout.current_user_id();
BEGIN
  IF v_me IS NULL THEN
    RETURN;
  END IF;
  IF v_me <> p_user AND NOT EXISTS (
    SELECT 1 FROM insideout.workspace_memberships
    WHERE workspace_id = p_workspace AND user_id = v_me AND role = 'admin'
  ) THEN
    RAISE EXCEPTION 'forbidden' USING ERRCODE = '42501';
  END IF;
  DELETE FROM insideout.roadmap_bookmarks b
  USING insideout.roadmap_nodes n
  JOIN insideout.projects p ON p.id = n.project_id
  WHERE b.node_id = n.id AND b.user_id = p_user AND p.workspace_id = p_workspace;
END
$$;

-- Cycle-safe _node_path: depth changes on every step, so track visited ids.
CREATE OR REPLACE FUNCTION insideout._node_path(p_ids uuid[])
RETURNS TABLE (start uuid, id uuid, title text, owner_id uuid, depth int)
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp STABLE AS $$
  WITH RECURSIVE up AS (
    SELECT n.id AS start, n.parent_id AS id, 1 AS depth, ARRAY[n.id, n.parent_id] AS seen
    FROM insideout.roadmap_nodes n
    WHERE n.id = ANY(p_ids) AND n.parent_id IS NOT NULL
      AND insideout._page_level('task', n.id, insideout.current_user_id()) >= 1
    UNION ALL
    SELECT up.start, a.parent_id, up.depth + 1, up.seen || a.parent_id
    FROM up JOIN insideout.roadmap_nodes a ON a.id = up.id
    WHERE a.parent_id IS NOT NULL AND NOT (a.parent_id = ANY(up.seen))
  )
  SELECT up.start, a.id, a.title, a.owner_user_id, up.depth
  FROM up JOIN insideout.roadmap_nodes a ON a.id = up.id
  ORDER BY up.start, up.depth DESC
$$;

-- Hardened follower trigger:
--   1. UNION stops on pre-existing parent cycles.
--   2. Requires view access to both the bookmarked ancestor AND the changed node.
--   3. Deduplicates recipients before permission checks.
--   4. Clears stale unread followed_update rows for users who received a direct
--      notice on NEW.id earlier in the same transaction (multi-statement apply).
--   5. Updates an existing unread followed_update in place to preserve its UUID.
CREATE OR REPLACE FUNCTION insideout._notice_followers() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = insideout, pg_temp AS $$
DECLARE
  v_me uuid := insideout.current_user_id();
  v_ws uuid := insideout._project_workspace(NEW.project_id);
  v_note text;
BEGIN
  IF v_me IS NULL OR v_ws IS NULL THEN
    RETURN NULL;
  END IF;
  IF TG_OP = 'INSERT' THEN
    v_note := 'added';
  ELSIF NEW.status IS DISTINCT FROM OLD.status THEN
    v_note := 'status:' || NEW.status;
  ELSIF NEW.owner_user_id IS DISTINCT FROM OLD.owner_user_id THEN
    v_note := 'owner';
  ELSIF NEW.deadline IS DISTINCT FROM OLD.deadline THEN
    v_note := 'deadline';
  ELSE
    RETURN NULL;
  END IF;

  -- Multi-statement transactions (e.g. change list apply) may emit a direct
  -- notice after an earlier followed_update on the same node; drop the stale
  -- unread follower row so the user sees only the direct notice.
  DELETE FROM insideout.notices f
  WHERE f.node_id = NEW.id AND f.kind = 'followed_update' AND f.read_at IS NULL
    AND EXISTS (
      SELECT 1 FROM insideout.notices d
      WHERE d.user_id = f.user_id AND d.node_id = NEW.id
        AND d.kind <> 'followed_update' AND d.created_at = now()
    );

  WITH RECURSIVE up AS (
    SELECT NEW.id AS id, NEW.parent_id
    UNION
    SELECT a.id, a.parent_id FROM up JOIN insideout.roadmap_nodes a ON a.id = up.parent_id
  ), candidates AS (
    SELECT DISTINCT b.user_id
    FROM up
    JOIN insideout.roadmap_bookmarks b ON b.node_id = up.id
    WHERE b.user_id <> v_me
      AND insideout._page_level('task', b.node_id, b.user_id) >= 1
  ), eligible AS (
    SELECT c.user_id
    FROM candidates c
    WHERE insideout._page_level('task', NEW.id, c.user_id) >= 1
      AND NOT EXISTS (
        SELECT 1 FROM insideout.notices d
        WHERE d.user_id = c.user_id AND d.node_id = NEW.id
          AND d.kind <> 'followed_update' AND d.created_at = now()
      )
  ), updated AS (
    UPDATE insideout.notices n
    SET sender_id = v_me, note = v_note, created_at = now()
    FROM eligible e
    WHERE n.user_id = e.user_id AND n.node_id = NEW.id
      AND n.kind = 'followed_update' AND n.read_at IS NULL AND n.closed_at IS NULL
    RETURNING n.user_id
  )
  INSERT INTO insideout.notices (workspace_id, user_id, sender_id, kind, node_id, note)
  SELECT v_ws, e.user_id, v_me, 'followed_update', NEW.id, v_note
  FROM eligible e
  WHERE NOT EXISTS (SELECT 1 FROM updated u WHERE u.user_id = e.user_id);

  RETURN NULL;
END
$$;

REVOKE EXECUTE ON FUNCTION insideout._notice_followers() FROM PUBLIC, insideout_app;
REVOKE EXECUTE ON FUNCTION insideout._remove_bookmark(uuid), insideout._purge_my_bookmarks(), insideout._clear_member_bookmarks(uuid, uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION insideout._remove_bookmark(uuid), insideout._purge_my_bookmarks(), insideout._clear_member_bookmarks(uuid, uuid) TO insideout_app;
