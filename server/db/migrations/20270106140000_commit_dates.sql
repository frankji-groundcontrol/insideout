-- When a synced commit was made, beside when it was synced (created_at).
-- Null for every row that is no commit, and for those synced before.
ALTER TABLE insideout.roadmap_evidence ADD COLUMN IF NOT EXISTS committed_at timestamptz;
ALTER TABLE insideout.project_updates ADD COLUMN IF NOT EXISTS committed_at timestamptz;
