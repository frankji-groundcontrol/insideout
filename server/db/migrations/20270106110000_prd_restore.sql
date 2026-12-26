-- Restoring a revision puts back its title too. Older revisions have none:
-- restoring one keeps the PRD's title. restore_of is the revision whose restore
-- wrote this one: the text that came back, or the text it replaced.
ALTER TABLE insideout.prd_revisions
  ADD COLUMN title text,
  ADD COLUMN restore_of int;

-- Whoever may edit the PRD may restore, and a restore writes revisions. A
-- snapshot on its own stays the author's.
CREATE POLICY prd_revisions_restore_insert ON insideout.prd_revisions
  FOR INSERT WITH CHECK (
    created_by = insideout.current_user_id()
    AND restore_of < revision
    AND insideout._page_level('prd', prd_revisions.prd_id, insideout.current_user_id()) >= 2
  );
