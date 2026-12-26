-- The coach also works on a project's plan (docs/architecture/prd-coach-agent.md,
-- "On the roadmap"): a chat is about one PRD or about one project.
ALTER TABLE insideout.agent_conversations
  ALTER COLUMN prd_id DROP NOT NULL,
  ADD COLUMN project_id uuid REFERENCES insideout.projects(id) ON DELETE CASCADE,
  ADD CONSTRAINT agent_conversations_one_subject CHECK (num_nonnulls(prd_id, project_id) = 1);
CREATE INDEX agent_conversations_project_idx ON insideout.agent_conversations (project_id);
