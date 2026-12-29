-- Personal roadmap node bookmarks: shortcuts that also subscribe the user to
-- quiet bell updates across the bookmarked node's subtree.
-- Bookmarks never grant access: visibility and insert follow _page_level.
CREATE TABLE insideout.roadmap_bookmarks (
  user_id uuid NOT NULL REFERENCES insideout.users(id) ON DELETE CASCADE,
  node_id uuid NOT NULL REFERENCES insideout.roadmap_nodes(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, node_id)
);
CREATE INDEX ON insideout.roadmap_bookmarks (node_id);

ALTER TABLE insideout.roadmap_bookmarks ENABLE ROW LEVEL SECURITY;
ALTER TABLE insideout.roadmap_bookmarks FORCE ROW LEVEL SECURITY;
CREATE POLICY roadmap_bookmarks_select ON insideout.roadmap_bookmarks FOR SELECT USING (
  user_id = insideout.current_user_id()
  AND insideout._page_level('task', node_id, insideout.current_user_id()) >= 1);
CREATE POLICY roadmap_bookmarks_insert ON insideout.roadmap_bookmarks FOR INSERT WITH CHECK (
  user_id = insideout.current_user_id()
  AND insideout._page_level('task', node_id, insideout.current_user_id()) >= 1);
CREATE POLICY roadmap_bookmarks_delete ON insideout.roadmap_bookmarks FOR DELETE USING (
  user_id = insideout.current_user_id());

GRANT SELECT, INSERT, DELETE ON insideout.roadmap_bookmarks TO insideout_app;

-- Allow quiet subtree-update notices for followers of a node or its ancestors.
ALTER TABLE insideout.notices DROP CONSTRAINT notices_kind_check;
ALTER TABLE insideout.notices ADD CONSTRAINT notices_kind_check CHECK (kind IN (
  'urgent', 'finished', 'assigned', 'returned', 'accepted', 'declined',
  'access_asked', 'access_refused', 'shared', 'review_asked',
  'review_approved', 'review_rejected', 'made_admin', 'made_member',
  'workspace_given', 'removed', 'workspace_deleted', 'followed_update'));

-- Named alphabetically after roadmap_nodes_notice so direct notices created in
-- the same transaction already exist and prevent duplicate alerts.
CREATE FUNCTION insideout._notice_followers() RETURNS trigger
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

  -- Replace any unread followed_update for the same (user, node) so rapid edits
  -- collapse into the newest change instead of flooding the bell.
  WITH RECURSIVE up AS (
    SELECT NEW.id AS id, NEW.parent_id
    UNION ALL
    SELECT a.id, a.parent_id FROM up JOIN insideout.roadmap_nodes a ON a.id = up.parent_id
  ), followers AS (
    SELECT DISTINCT b.user_id
    FROM up
    JOIN insideout.roadmap_bookmarks b ON b.node_id = up.id
    WHERE b.user_id <> v_me
      AND insideout._page_level('task', NEW.id, b.user_id) >= 1
      AND NOT EXISTS (
        SELECT 1 FROM insideout.notices n
        WHERE n.user_id = b.user_id AND n.node_id = NEW.id
          AND n.kind <> 'followed_update' AND n.created_at = now()
      )
  ), cleared AS (
    DELETE FROM insideout.notices n
    USING followers f
    WHERE n.user_id = f.user_id AND n.node_id = NEW.id
      AND n.kind = 'followed_update' AND n.read_at IS NULL
  )
  INSERT INTO insideout.notices (workspace_id, user_id, sender_id, kind, node_id, note)
  SELECT v_ws, f.user_id, v_me, 'followed_update', NEW.id, v_note
  FROM followers f;
  RETURN NULL;
END
$$;

CREATE TRIGGER roadmap_nodes_notice_followers
  AFTER INSERT OR UPDATE OF status, owner_user_id, deadline ON insideout.roadmap_nodes
  FOR EACH ROW EXECUTE FUNCTION insideout._notice_followers();

REVOKE EXECUTE ON FUNCTION insideout._notice_followers() FROM PUBLIC;
