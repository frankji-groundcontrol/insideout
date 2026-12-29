-- Track per-alert event revisions so in-place followed_update collapses
-- never let a stale click acknowledge a newer unseen change, and clients
-- notice updated events in Alerts.mark.
ALTER TABLE insideout.notices
  ADD COLUMN event_rev int NOT NULL DEFAULT 1;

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

  DELETE FROM insideout.notices f
  WHERE f.node_id = NEW.id AND f.kind = 'followed_update'
    AND f.read_at IS NULL AND f.closed_at IS NULL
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
    SET sender_id = v_me, note = v_note, created_at = now(), event_rev = n.event_rev + 1
    FROM eligible e
    WHERE n.user_id = e.user_id AND n.node_id = NEW.id
      AND n.kind = 'followed_update' AND n.read_at IS NULL AND n.closed_at IS NULL
    RETURNING n.user_id
  )
  INSERT INTO insideout.notices (workspace_id, user_id, sender_id, kind, node_id, note)
  SELECT v_ws, e.user_id, v_me, 'followed_update', NEW.id, v_note
  FROM eligible e
  WHERE NOT EXISTS (SELECT 1 FROM updated u WHERE u.user_id = e.user_id)
  ON CONFLICT (user_id, node_id)
    WHERE kind = 'followed_update' AND read_at IS NULL AND closed_at IS NULL
    DO UPDATE SET sender_id = EXCLUDED.sender_id,
                  note = EXCLUDED.note,
                  created_at = EXCLUDED.created_at,
                  event_rev = insideout.notices.event_rev + 1;

  RETURN NULL;
END
$$;

REVOKE EXECUTE ON FUNCTION insideout._notice_followers() FROM PUBLIC, insideout_app;
