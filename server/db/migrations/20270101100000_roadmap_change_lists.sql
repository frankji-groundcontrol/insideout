-- Change lists (docs/architecture/roadmap-tree.md, "Change lists"): what the
-- coach or an agent suggests changing in a plan. A list belongs to the person
-- it was made for: only they read it and decide on it, so it may name what
-- they alone can open.
CREATE TABLE insideout.roadmap_change_lists (
  id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  project_id uuid NOT NULL REFERENCES insideout.projects(id) ON DELETE CASCADE,
  user_id    uuid NOT NULL REFERENCES insideout.users(id) ON DELETE CASCADE,
  summary    text NOT NULL DEFAULT '',
  -- One object per change: what it does, why, its source, and once accepted
  -- what it made or replaced, for undo (store/roadmap_changes.go).
  changes    jsonb NOT NULL,
  -- The accepted tasks as the decision left them; undo refuses once they differ.
  after      jsonb NOT NULL DEFAULT '{}',
  created_at timestamptz NOT NULL DEFAULT now(),
  decided_at timestamptz,
  undone_at  timestamptz
);
CREATE INDEX roadmap_change_lists_project_idx ON insideout.roadmap_change_lists (project_id, user_id, created_at DESC);
CREATE INDEX roadmap_change_lists_user_idx ON insideout.roadmap_change_lists (user_id);

ALTER TABLE insideout.roadmap_change_lists ENABLE ROW LEVEL SECURITY;
ALTER TABLE insideout.roadmap_change_lists FORCE ROW LEVEL SECURITY;
-- The project is read under its own policy: someone who lost it lost the list.
CREATE POLICY change_lists_own ON insideout.roadmap_change_lists
  USING (user_id = insideout.current_user_id() AND EXISTS (SELECT 1 FROM insideout.projects p WHERE p.id = project_id))
  WITH CHECK (user_id = insideout.current_user_id() AND EXISTS (SELECT 1 FROM insideout.projects p WHERE p.id = project_id));
-- An account's erasure takes its lists along, in projects it has left too.
CREATE POLICY change_lists_erase ON insideout.roadmap_change_lists FOR DELETE
  USING (user_id = insideout.current_user_id());
GRANT SELECT, INSERT, DELETE, UPDATE (changes, after, decided_at, undone_at) ON insideout.roadmap_change_lists TO insideout_app;
