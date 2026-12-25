-- Ideas are private to their author until shared (owner decision, 2026-12-26).
-- A workspace admin could read, edit and drop a member's idea by its id.
DROP POLICY ideas_select ON insideout.ideas;
CREATE POLICY ideas_select ON insideout.ideas FOR SELECT USING (
  ideas.author_id = insideout.current_user_id() AND insideout._is_member(ideas.workspace_id, insideout.current_user_id()));
DROP POLICY ideas_update ON insideout.ideas;
CREATE POLICY ideas_update ON insideout.ideas FOR UPDATE USING (
  ideas.author_id = insideout.current_user_id() AND insideout._is_member(ideas.workspace_id, insideout.current_user_id()));
