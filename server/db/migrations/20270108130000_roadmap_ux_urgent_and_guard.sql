-- Final reconciliation & subscription-identity guard fixes:
-- 1. Same-transaction pending -> done -> in_progress reopen restores any urgent
--    request closed by that intermediate completion (matching closed_at = now()
--    AND sender_id = deleted finished.user_id, preserving explicit withdrawals).
-- 2. Immutable per-insert subscription_id on roadmap_bookmarks stored as
--    viaSubscriptionId in notices.event_detail so queued concurrent DELETE +
--    re-PUT cannot reuse an earlier transaction timestamp to mute a replacement.

ALTER TABLE insideout.roadmap_bookmarks
  ADD COLUMN IF NOT EXISTS subscription_id uuid NOT NULL DEFAULT gen_random_uuid();

CREATE OR REPLACE FUNCTION insideout._merge_followed_detail(
  p_existing jsonb,
  p_op text,
  p_parent_id uuid,
  p_via_id uuid,
  p_delta jsonb,
  p_creator_id uuid DEFAULT NULL,
  p_via_sub_id uuid DEFAULT NULL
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
  IF p_via_sub_id IS NOT NULL THEN
    v_out := v_out || jsonb_build_object('viaSubscriptionId', p_via_sub_id::text);
  END IF;
  IF v_parent IS NOT NULL AND v_parent <> '' THEN
    v_out := v_out || jsonb_build_object('parentId', v_parent);
  END IF;
  IF v_creator IS NOT NULL AND v_creator <> '' THEN
    v_out := v_out || jsonb_build_object('creatorId', v_creator);
  END IF;
  RETURN v_out;
END
$$;

REVOKE EXECUTE ON FUNCTION insideout._merge_followed_detail(jsonb, text, uuid, uuid, jsonb, uuid, uuid) FROM PUBLIC, insideout_app;

DROP FUNCTION IF EXISTS insideout._merge_followed_detail(jsonb, text, uuid, uuid, jsonb, uuid);

CREATE OR REPLACE FUNCTION insideout._notice_followers() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = insideout, pg_temp AS $$
DECLARE
  v_me uuid := insideout.current_user_id();
  v_ws uuid := insideout._project_workspace(NEW.project_id);
  v_op text := 'update';
  v_note text;
  v_delta jsonb := '{}'::jsonb;
  v_parent_id uuid := NEW.parent_id;
  v_entering_done boolean := false;
  v_reopening boolean := false;
BEGIN
  IF v_me IS NULL OR v_ws IS NULL THEN
    RETURN NULL;
  END IF;

  IF TG_OP = 'INSERT' THEN
    v_op := 'insert';
    v_note := 'added';
  ELSE
    v_entering_done := NEW.status IN ('done', 'validated') AND OLD.status NOT IN ('done', 'validated');
    v_reopening := OLD.status IN ('done', 'validated') AND NEW.status NOT IN ('done', 'validated');

    IF v_reopening THEN
      -- Reconcile any same-transaction 'finished' notice superseded by reopen,
      -- AND restore ONLY urgent requests closed by that intermediate finish
      -- (explicit withdrawals never emit 'finished', so they remain closed).
      WITH undone AS (
        DELETE FROM insideout.notices
        WHERE node_id = NEW.id AND kind = 'finished' AND created_at = now()
        RETURNING user_id
      )
      UPDATE insideout.notices u
      SET closed_at = NULL
      FROM undone f
      WHERE u.node_id = NEW.id
        AND u.kind = 'urgent'
        AND u.closed_at = now()
        AND u.sender_id = f.user_id;
    END IF;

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
  -- unread followed_update row on this node, and recompute legacy `note`.
  WITH stripped AS (
    SELECT
      n.id,
      COALESCE(n.event_detail->'changes', '{}'::jsonb)
        - CASE WHEN v_entering_done AND EXISTS (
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
          ) THEN 'deadline' ELSE '' END AS next_changes
    FROM insideout.notices n
    WHERE n.node_id = NEW.id
      AND n.kind = 'followed_update'
      AND n.read_at IS NULL
      AND n.closed_at IS NULL
      AND n.event_detail IS NOT NULL
      AND (
        (v_entering_done AND EXISTS (SELECT 1 FROM insideout.notices d WHERE d.user_id = n.user_id AND d.node_id = NEW.id AND d.kind = 'finished' AND d.created_at = now()))
        OR EXISTS (SELECT 1 FROM insideout.notices d WHERE d.user_id = n.user_id AND d.node_id = NEW.id AND d.kind IN ('assigned', 'returned') AND d.created_at = now())
        OR EXISTS (SELECT 1 FROM insideout.notices d WHERE d.user_id = n.user_id AND d.node_id = NEW.id AND d.kind = 'accepted' AND d.created_at = now())
      )
  )
  UPDATE insideout.notices n
  SET event_detail = jsonb_set(n.event_detail, '{changes}', s.next_changes, true),
      note = CASE
        WHEN n.event_detail->>'op' = 'insert' THEN 'added'
        WHEN s.next_changes ? 'status' THEN 'status:' || COALESCE(s.next_changes->'status'->>'to', NEW.status)
        WHEN s.next_changes ? 'owner' THEN 'owner'
        WHEN s.next_changes ? 'deadline' THEN 'deadline'
        ELSE n.note
      END,
      event_rev = n.event_rev + 1
  FROM stripped s
  WHERE n.id = s.id;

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
      b.user_id, b.node_id AS via_node_id, b.subscription_id AS via_sub_id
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
      c.via_sub_id,
      CASE
        WHEN v_op = 'insert' THEN '{}'::jsonb
        ELSE (
          v_delta
          - CASE WHEN v_entering_done AND EXISTS (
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
      via_sub_id,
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
        event_detail = insideout._merge_followed_detail(n.event_detail, v_op, v_parent_id, e.via_node_id, e.user_delta, v_me, e.via_sub_id)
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
    insideout._merge_followed_detail(NULL, v_op, v_parent_id, e.via_node_id, e.user_delta, v_me, e.via_sub_id)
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
        v_me,
        NULLIF(EXCLUDED.event_detail->>'viaSubscriptionId', '')::uuid
      );

  RETURN NULL;
END
$$;

REVOKE EXECUTE ON FUNCTION insideout._notice_followers() FROM PUBLIC, insideout_app;
