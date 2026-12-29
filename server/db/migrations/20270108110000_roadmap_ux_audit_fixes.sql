-- Post-implementation audit fixes for roadmap bookmarks and followed_update:
-- 1. Same-transaction direct-notice dedup strips superseded fields from
--    existing unread rows too, retires empty update rows, and only suppresses
--    deadline on 'accepted' (since 'declined' reports the proposed day only).
-- 2. Keep insert creator reference separately (creatorId uuid, never name)
--    so subsequent updates never credit a later editor for creating the node.
-- 3. Structural cycle-safe UNION helper _bookmark_structural_nodes(uuid[])
--    replaces per-path arrays for bookmark health and stale-attribution checks.

CREATE OR REPLACE FUNCTION insideout._merge_followed_detail(
  p_existing jsonb,
  p_op text,
  p_parent_id uuid,
  p_via_id uuid,
  p_delta jsonb,
  p_creator_id uuid DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql IMMUTABLE SET search_path = insideout, pg_temp AS $$
DECLARE
  v_op text := COALESCE(p_existing->>'op', p_op);
  v_parent text := COALESCE(p_existing->>'parentId', CASE WHEN p_op = 'insert' THEN p_parent_id::text END);
  v_creator text := COALESCE(p_existing->>'creatorId', CASE WHEN p_op = 'insert' AND p_creator_id IS NOT NULL THEN p_creator_id::text END);
  v_changes jsonb := COALESCE(p_existing->'changes', '{}'::jsonb);
  v_key text;
  v_in jsonb;
  v_old jsonb;
  v_from jsonb;
  v_to jsonb;
  v_out jsonb;
BEGIN
  IF p_op = 'insert' OR v_op = 'insert' THEN
    v_op := 'insert';
  ELSE
    v_op := 'update';
  END IF;

  IF p_delta IS NOT NULL AND jsonb_typeof(p_delta) = 'object' THEN
    FOR v_key, v_in IN SELECT key, value FROM jsonb_each(p_delta) LOOP
      v_old := v_changes->v_key;
      IF v_old IS NULL THEN
        v_from := v_in->'from';
      ELSE
        v_from := v_old->'from';
      END IF;
      v_to := v_in->'to';
      IF v_from = v_to THEN
        v_changes := v_changes - v_key;
      ELSE
        v_changes := jsonb_set(v_changes, ARRAY[v_key], jsonb_build_object('from', v_from, 'to', v_to), true);
      END IF;
    END LOOP;
  END IF;

  v_out := jsonb_build_object(
    'op', v_op,
    'viaNodeId', p_via_id::text,
    'changes', v_changes
  );
  IF v_parent IS NOT NULL AND v_parent <> '' THEN
    v_out := v_out || jsonb_build_object('parentId', v_parent);
  END IF;
  IF v_creator IS NOT NULL AND v_creator <> '' THEN
    v_out := v_out || jsonb_build_object('creatorId', v_creator);
  END IF;
  RETURN v_out;
END
$$;

REVOKE EXECUTE ON FUNCTION insideout._merge_followed_detail(jsonb, text, uuid, uuid, jsonb, uuid) FROM PUBLIC, insideout_app;

-- Drop superseded 5-arg overload so only the 6-arg version remains.
DROP FUNCTION IF EXISTS insideout._merge_followed_detail(jsonb, text, uuid, uuid, jsonb);

CREATE OR REPLACE FUNCTION insideout._notice_followers() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = insideout, pg_temp AS $$
DECLARE
  v_me uuid := insideout.current_user_id();
  v_ws uuid := insideout._project_workspace(NEW.project_id);
  v_op text := 'update';
  v_note text;
  v_delta jsonb := '{}'::jsonb;
  v_parent_id uuid := NEW.parent_id;
BEGIN
  IF v_me IS NULL OR v_ws IS NULL THEN
    RETURN NULL;
  END IF;

  IF TG_OP = 'INSERT' THEN
    v_op := 'insert';
    v_note := 'added';
  ELSE
    IF NEW.status IS DISTINCT FROM OLD.status THEN
      v_delta := v_delta || jsonb_build_object(
        'status', jsonb_build_object('from', to_jsonb(OLD.status), 'to', to_jsonb(NEW.status))
      );
      v_note := 'status:' || NEW.status;
    END IF;
    IF NEW.owner_user_id IS DISTINCT FROM OLD.owner_user_id THEN
      v_delta := v_delta || jsonb_build_object(
        'owner', jsonb_build_object(
          'from', CASE WHEN OLD.owner_user_id IS NULL THEN 'null'::jsonb ELSE to_jsonb(OLD.owner_user_id::text) END,
          'to', CASE WHEN NEW.owner_user_id IS NULL THEN 'null'::jsonb ELSE to_jsonb(NEW.owner_user_id::text) END
        )
      );
      IF v_note IS NULL THEN v_note := 'owner'; END IF;
    END IF;
    IF NEW.deadline IS DISTINCT FROM OLD.deadline THEN
      v_delta := v_delta || jsonb_build_object(
        'deadline', jsonb_build_object(
          'from', CASE WHEN OLD.deadline IS NULL THEN 'null'::jsonb ELSE to_jsonb(to_char(OLD.deadline AT TIME ZONE 'UTC', 'YYYY-MM-DD')) END,
          'to', CASE WHEN NEW.deadline IS NULL THEN 'null'::jsonb ELSE to_jsonb(to_char(NEW.deadline AT TIME ZONE 'UTC', 'YYYY-MM-DD')) END
        )
      );
      IF v_note IS NULL THEN v_note := 'deadline'; END IF;
    END IF;
    IF v_note IS NULL THEN
      RETURN NULL;
    END IF;
  END IF;

  -- Strip same-transaction direct-notice covered fields from any existing
  -- unread followed_update row on this node (e.g., pending->in_progress->done
  -- inside one transaction) and drop empty update-only rows.
  UPDATE insideout.notices n
  SET event_detail = jsonb_set(
        n.event_detail,
        '{changes}',
        COALESCE(n.event_detail->'changes', '{}'::jsonb)
          - CASE WHEN EXISTS (
              SELECT 1 FROM insideout.notices d
              WHERE d.user_id = n.user_id AND d.node_id = NEW.id
                AND d.kind = 'finished' AND d.created_at = now()
            ) THEN 'status' ELSE '' END
          - CASE WHEN EXISTS (
              SELECT 1 FROM insideout.notices d
              WHERE d.user_id = n.user_id AND d.node_id = NEW.id
                AND d.kind IN ('assigned', 'returned') AND d.created_at = now()
            ) THEN 'owner' ELSE '' END
          - CASE WHEN EXISTS (
              SELECT 1 FROM insideout.notices d
              WHERE d.user_id = n.user_id AND d.node_id = NEW.id
                AND d.kind = 'accepted' AND d.created_at = now()
            ) THEN 'deadline' ELSE '' END,
        true
      ),
      event_rev = n.event_rev + 1
  WHERE n.node_id = NEW.id
    AND n.kind = 'followed_update'
    AND n.read_at IS NULL
    AND n.closed_at IS NULL
    AND n.event_detail IS NOT NULL
    AND (
      EXISTS (SELECT 1 FROM insideout.notices d WHERE d.user_id = n.user_id AND d.node_id = NEW.id AND d.kind = 'finished' AND d.created_at = now())
      OR EXISTS (SELECT 1 FROM insideout.notices d WHERE d.user_id = n.user_id AND d.node_id = NEW.id AND d.kind IN ('assigned', 'returned') AND d.created_at = now())
      OR EXISTS (SELECT 1 FROM insideout.notices d WHERE d.user_id = n.user_id AND d.node_id = NEW.id AND d.kind = 'accepted' AND d.created_at = now())
    );

  DELETE FROM insideout.notices n
  WHERE n.node_id = NEW.id
    AND n.kind = 'followed_update'
    AND n.read_at IS NULL
    AND n.closed_at IS NULL
    AND n.event_detail->>'op' = 'update'
    AND COALESCE(n.event_detail->'changes', '{}'::jsonb) = '{}'::jsonb
    AND EXISTS (
      SELECT 1 FROM insideout.notices d
      WHERE d.user_id = n.user_id AND d.node_id = NEW.id
        AND d.kind IN ('finished', 'assigned', 'returned', 'accepted')
        AND d.created_at = now()
    );

  WITH RECURSIVE up AS (
    SELECT NEW.id AS id, NEW.parent_id, 0 AS depth, ARRAY[NEW.id] AS seen
    UNION ALL
    SELECT a.id, a.parent_id, up.depth + 1, up.seen || a.id
    FROM up
    JOIN insideout.roadmap_nodes a ON a.id = up.parent_id
    WHERE up.parent_id IS NOT NULL
      AND NOT (a.id = ANY(up.seen))
  ), candidates AS (
    SELECT DISTINCT ON (b.user_id)
      b.user_id, b.node_id AS via_node_id
    FROM up
    JOIN insideout.roadmap_bookmarks b ON b.node_id = up.id
    WHERE b.user_id <> v_me
      AND b.notify_mode <> 'none'
      AND (b.notify_mode = 'subtree' OR up.depth = 0)
      AND insideout._page_level('task', b.node_id, b.user_id) >= 1
      AND insideout._page_level('task', NEW.id, b.user_id) >= 1
    ORDER BY b.user_id, up.depth ASC, b.node_id ASC
  ), scoped AS (
    SELECT
      c.user_id,
      c.via_node_id,
      CASE
        WHEN v_op = 'insert' THEN '{}'::jsonb
        ELSE (
          v_delta
          - CASE WHEN EXISTS (
              SELECT 1 FROM insideout.notices d
              WHERE d.user_id = c.user_id AND d.node_id = NEW.id
                AND d.kind = 'finished' AND d.created_at = now()
            ) THEN 'status' ELSE '' END
          - CASE WHEN EXISTS (
              SELECT 1 FROM insideout.notices d
              WHERE d.user_id = c.user_id AND d.node_id = NEW.id
                AND d.kind IN ('assigned', 'returned') AND d.created_at = now()
            ) THEN 'owner' ELSE '' END
          - CASE WHEN EXISTS (
              SELECT 1 FROM insideout.notices d
              WHERE d.user_id = c.user_id AND d.node_id = NEW.id
                AND d.kind = 'accepted' AND d.created_at = now()
            ) THEN 'deadline' ELSE '' END
        )
      END AS user_delta
    FROM candidates c
  ), eligible AS (
    SELECT
      user_id,
      via_node_id,
      user_delta,
      CASE
        WHEN v_op = 'insert' THEN 'added'
        WHEN user_delta ? 'status' THEN 'status:' || NEW.status
        WHEN user_delta ? 'owner' THEN 'owner'
        WHEN user_delta ? 'deadline' THEN 'deadline'
        ELSE v_note
      END AS user_note
    FROM scoped
    WHERE v_op = 'insert' OR user_delta <> '{}'::jsonb
  ), updated AS (
    UPDATE insideout.notices n
    SET sender_id = v_me,
        note = e.user_note,
        created_at = now(),
        event_rev = n.event_rev + 1,
        event_detail = insideout._merge_followed_detail(n.event_detail, v_op, v_parent_id, e.via_node_id, e.user_delta, v_me)
    FROM eligible e
    WHERE n.user_id = e.user_id AND n.node_id = NEW.id
      AND n.kind = 'followed_update' AND n.read_at IS NULL AND n.closed_at IS NULL
    RETURNING n.user_id
  )
  INSERT INTO insideout.notices (workspace_id, user_id, sender_id, kind, node_id, note, event_detail)
  SELECT
    v_ws,
    e.user_id,
    v_me,
    'followed_update',
    NEW.id,
    e.user_note,
    insideout._merge_followed_detail(NULL, v_op, v_parent_id, e.via_node_id, e.user_delta, v_me)
  FROM eligible e
  WHERE NOT EXISTS (SELECT 1 FROM updated u WHERE u.user_id = e.user_id)
  ON CONFLICT (user_id, node_id)
    WHERE kind = 'followed_update' AND read_at IS NULL AND closed_at IS NULL
    DO UPDATE SET
      sender_id = EXCLUDED.sender_id,
      note = EXCLUDED.note,
      created_at = EXCLUDED.created_at,
      event_rev = insideout.notices.event_rev + 1,
      event_detail = insideout._merge_followed_detail(
        insideout.notices.event_detail,
        v_op,
        v_parent_id,
        (EXCLUDED.event_detail->>'viaNodeId')::uuid,
        COALESCE(EXCLUDED.event_detail->'changes', '{}'::jsonb),
        v_me
      );

  RETURN NULL;
END
$$;

REVOKE EXECUTE ON FUNCTION insideout._notice_followers() FROM PUBLIC, insideout_app;

-- Cycle-safe title-free structural membership using UNION (no growing arrays).
CREATE FUNCTION insideout._bookmark_structural_nodes(p_roots uuid[])
RETURNS TABLE (root uuid, id uuid)
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp STABLE AS $$
  WITH RECURSIVE sub AS (
    SELECT n.id AS root, n.id
    FROM insideout.roadmap_nodes n
    WHERE n.id = ANY(p_roots)
      AND insideout._page_level('task', n.id, insideout.current_user_id()) >= 1
    UNION
    SELECT sub.root, c.id
    FROM sub
    JOIN insideout.roadmap_nodes c ON c.parent_id = sub.id
  )
  SELECT root, id FROM sub
$$;

REVOKE EXECUTE ON FUNCTION insideout._bookmark_structural_nodes(uuid[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION insideout._bookmark_structural_nodes(uuid[]) TO insideout_app;

-- Replace _bookmark_subtree_stats to reuse UNION (no growing arrays).
CREATE OR REPLACE FUNCTION insideout._bookmark_subtree_stats(p_roots uuid[])
RETURNS TABLE (root uuid, id uuid, status text, deadline timestamptz, is_leaf boolean, zone text)
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp STABLE AS $$
  SELECT s.root, s.id, n.status, n.deadline,
         NOT EXISTS (SELECT 1 FROM insideout.roadmap_nodes ch WHERE ch.parent_id = s.id) AS is_leaf,
         COALESCE(w.time_zone, 'UTC') AS zone
  FROM insideout._bookmark_structural_nodes(p_roots) s
  JOIN insideout.roadmap_nodes n ON n.id = s.id
  JOIN insideout.projects p ON p.id = n.project_id
  JOIN insideout.workspaces w ON w.id = p.workspace_id
$$;

REVOKE EXECUTE ON FUNCTION insideout._bookmark_subtree_stats(uuid[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION insideout._bookmark_subtree_stats(uuid[]) TO insideout_app;
