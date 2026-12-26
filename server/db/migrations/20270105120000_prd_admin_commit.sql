-- A commit freezes one revision. The author can already take snapshots.
-- An admin can insert only the revision attached to their own commit,
-- which the store inserts first in the same transaction.
CREATE POLICY prd_revisions_admin_commit_insert ON insideout.prd_revisions
  FOR INSERT WITH CHECK (
    created_by = insideout.current_user_id()
    AND insideout._is_admin(insideout._prd_workspace(prd_revisions.prd_id), insideout.current_user_id())
    AND EXISTS (
      SELECT 1 FROM insideout.prd_commits c
      WHERE c.prd_id = prd_revisions.prd_id
        AND c.revision = prd_revisions.revision
        AND c.committed_by = insideout.current_user_id()
    )
  );
