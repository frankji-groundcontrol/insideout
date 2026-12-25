-- A task can name the PRD section it comes from (docs/architecture/roadmap-tree.md,
-- "PRD links"). prd_revision is the PRD's latest commit when the link was made or
-- last checked: the task is behind once a later commit changes that section's text.
-- NULL: the PRD had no commit yet, so its first one is what was seen.
ALTER TABLE insideout.roadmap_nodes
  ADD COLUMN IF NOT EXISTS prd_id uuid REFERENCES insideout.prds(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS prd_section text
    CHECK (prd_section IN ('background', 'users', 'goals', 'nonGoals', 'stories', 'requirements', 'constraints', 'risks')),
  ADD COLUMN IF NOT EXISTS prd_revision int;
ALTER TABLE insideout.roadmap_nodes
  ADD CONSTRAINT roadmap_nodes_prd_link CHECK (prd_id IS NULL OR prd_section IS NOT NULL);
CREATE INDEX IF NOT EXISTS roadmap_nodes_prd_id_idx ON insideout.roadmap_nodes (prd_id);
