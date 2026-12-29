-- Track exact urgent notice IDs closed by intermediate same-transaction
-- completion independently of 'finished' delivery (so sender_id = v_me is not
-- lost), and reconcile restored urgent recipients to the node's current charge.

CREATE OR REPLACE FUNCTION insideout._notice_task() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = insideout, pg_temp AS $$
DECLARE
  v_me uuid := insideout.current_user_id();
  v_ws uuid := insideout._project_workspace(NEW.project_id);
  v_open boolean := NEW.status NOT IN ('done', 'validated');
  v_charge uuid;
  v_closed_ids uuid[];
  v_prev_ids text;
BEGIN
  IF NOT v_open AND OLD.status NOT IN ('done', 'validated') THEN
    WITH closed AS (
      UPDATE insideout.notices SET closed_at = now()
      WHERE node_id = NEW.id AND kind = 'urgent' AND closed_at IS NULL
      RETURNING id, sender_id
    )
    SELECT array_agg(id) INTO v_closed_ids FROM closed;

    IF v_closed_ids IS NOT NULL AND array_length(v_closed_ids, 1) > 0 THEN
      INSERT INTO insideout.notices (workspace_id, user_id, sender_id, kind, node_id)
      SELECT v_ws, n.sender_id, v_me, 'finished', NEW.id
      FROM insideout.notices n
      WHERE n.id = ANY(v_closed_ids) AND n.sender_id <> v_me;

      v_prev_ids := NULLIF(current_setting('app.closed_urgents', true), '');
      PERFORM set_config(
        'app.closed_urgents',
        concat_ws(',', v_prev_ids, array_to_string(v_closed_ids, ',')),
        true
      );
    END IF;
  END IF;

  IF NEW.owner_user_id IS DISTINCT FROM OLD.owner_user_id THEN
    v_charge := insideout._node_charge(NEW.id);
    DELETE FROM insideout.notices WHERE node_id = NEW.id AND kind IN ('assigned', 'returned') AND read_at IS NULL;
    IF v_open AND v_charge <> v_me THEN
      INSERT INTO insideout.notices (workspace_id, user_id, sender_id, kind, node_id)
      VALUES (v_ws, v_charge, v_me, CASE WHEN NEW.owner_user_id IS NULL THEN 'returned' ELSE 'assigned' END, NEW.id);
    END IF;
  END IF;
  IF (NEW.owner_user_id, NEW.parent_id) IS DISTINCT FROM (OLD.owner_user_id, OLD.parent_id) THEN
    PERFORM insideout._urgent_follow(NEW.project_id, NEW.id);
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

REVOKE EXECUTE ON FUNCTION insideout._notice_task() FROM PUBLIC, insideout_app;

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
  v_closed_raw text;
  v_closed_ids uuid[];
  v_restored_ids uuid[];
  v_remaining_ids uuid[];
  v_charge uuid;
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
      DELETE FROM insideout.notices
      WHERE node_id = NEW.id AND kind = 'finished' AND created_at = now();

      v_closed_raw := NULLIF(current_setting('app.closed_urgents', true), '');
      IF v_closed_raw IS NOT NULL THEN
        SELECT array_agg(DISTINCT x::uuid) INTO v_closed_ids
        FROM unnest(string_to_array(v_closed_raw, ',')) AS x
        WHERE x <> '';

        v_charge := insideout._node_charge(NEW.id);
        -- Restore urgent requests closed by the intermediate completion in this
        -- transaction, reconciling recipient to current charge (leaving closed
        -- if the requester is now the person in charge themselves).
        WITH matched AS (
          SELECT u.id
          FROM insideout.notices u
          WHERE u.id = ANY(v_closed_ids)
            AND u.node_id = NEW.id
            AND u.kind = 'urgent'
            AND u.closed_at = now()
        ), updated AS (
          UPDATE insideout.notices u
          SET closed_at = CASE WHEN v_charge = u.sender_id THEN now() ELSE NULL END,
              user_id = CASE WHEN v_charge IS NOT NULL AND v_charge <> u.sender_id THEN v_charge ELSE u.user_id END,
              read_at = CASE WHEN v_charge IS NOT NULL AND v_charge <> u.sender_id AND v_charge <> u.user_id THEN NULL ELSE u.read_at END
          FROM matched m
          WHERE u.id = m.id
          RETURNING u.id
        )
        SELECT array_agg(id) INTO v_restored_ids FROM updated;

        IF v_restored_ids IS NOT NULL THEN
          SELECT array_agg(id) INTO v_remaining_ids
          FROM unnest(v_closed_ids) AS id
          WHERE NOT (id = ANY(v_restored_ids));
          PERFORM set_config('app.closed_urgents', COALESCE(array_to_string(v_remaining_ids, ','), ''), true);
        END IF;
      END IF;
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
