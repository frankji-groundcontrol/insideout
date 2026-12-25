-- Page access (docs/plans/2026-12-26-task-management.md, step 2).
--
-- A project, its PRD and each roadmap task are pages. A person's level on a
-- page is 0 none, 1 view, 2 edit, 3 manage. One rule gives it, and every read
-- policy below asks that rule, so no reader needs a check of its own.
--
--   * Workspace admins, the project owner, a PRD's author and whoever is in
--     charge of the task or of one above it: always 3.
--   * Anyone else: the highest grant that reaches the page. A page follows its
--     parent, and takes the parent's grants that reach below, until a page on
--     the way up is `restricted`.
--   * With nothing restricted on the way up, every member may view.
--
-- The level functions take the row's own columns, not only its id: a STABLE
-- function does not see the row the current statement writes, and INSERT ...
-- RETURNING is judged by the select policy.

ALTER TABLE insideout.projects ADD COLUMN restricted boolean NOT NULL DEFAULT false;
ALTER TABLE insideout.prds ADD COLUMN restricted boolean NOT NULL DEFAULT false;
ALTER TABLE insideout.roadmap_nodes ADD COLUMN restricted boolean NOT NULL DEFAULT false;

CREATE TABLE insideout.page_grants (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  workspace_id uuid NOT NULL REFERENCES insideout.workspaces(id) ON DELETE CASCADE,
  project_id uuid REFERENCES insideout.projects(id) ON DELETE CASCADE,
  prd_id uuid REFERENCES insideout.prds(id) ON DELETE CASCADE,
  node_id uuid REFERENCES insideout.roadmap_nodes(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES insideout.users(id) ON DELETE CASCADE,
  level smallint NOT NULL CHECK (level BETWEEN 1 AND 3),
  -- The pages below take it too; false is "this page only".
  below boolean NOT NULL DEFAULT true,
  created_by uuid REFERENCES insideout.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK (num_nonnulls(project_id, prd_id, node_id) = 1)
);
CREATE UNIQUE INDEX page_grants_project ON insideout.page_grants (project_id, user_id);
CREATE UNIQUE INDEX page_grants_prd ON insideout.page_grants (prd_id, user_id);
CREATE UNIQUE INDEX page_grants_node ON insideout.page_grants (node_id, user_id);
CREATE INDEX ON insideout.page_grants (workspace_id);
CREATE INDEX ON insideout.page_grants (user_id);
CREATE INDEX ON insideout.page_grants (created_by);

-- What a project passes to the pages that follow it, and to its owner always.
CREATE FUNCTION insideout._project_below(p_project_id uuid, p_user_id uuid) RETURNS int
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp STABLE AS $$
  SELECT GREATEST(
    CASE WHEN p.restricted THEN 0 ELSE 1 END,
    COALESCE((SELECT g.level FROM insideout.page_grants g
              WHERE g.project_id = p.id AND g.user_id = p_user_id AND g.below), 0))
  FROM insideout.projects p WHERE p.id = p_project_id
$$;

CREATE FUNCTION insideout._project_level(p_id uuid, p_workspace_id uuid, p_owner_id uuid, p_restricted boolean, p_user_id uuid) RETURNS int
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp STABLE AS $$
  SELECT CASE
    WHEN p_user_id IS NULL OR NOT insideout._is_member(p_workspace_id, p_user_id) THEN 0
    WHEN p_owner_id = p_user_id OR insideout._is_admin(p_workspace_id, p_user_id) THEN 3
    ELSE GREATEST(
      CASE WHEN p_restricted THEN 0 ELSE 1 END,
      COALESCE((SELECT g.level FROM insideout.page_grants g
                WHERE g.project_id = p_id AND g.user_id = p_user_id), 0))
  END
$$;

CREATE FUNCTION insideout._prd_level(p_id uuid, p_workspace_id uuid, p_project_id uuid, p_author_id uuid, p_restricted boolean, p_user_id uuid) RETURNS int
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp STABLE AS $$
  SELECT CASE
    WHEN p_user_id IS NULL OR NOT insideout._is_member(p_workspace_id, p_user_id) THEN 0
    WHEN p_author_id = p_user_id OR insideout._is_admin(p_workspace_id, p_user_id)
      OR EXISTS (SELECT 1 FROM insideout.projects p WHERE p.id = p_project_id AND p.owner_id = p_user_id) THEN 3
    ELSE GREATEST(
      CASE WHEN p_restricted THEN 0
           WHEN p_project_id IS NULL THEN 1
           ELSE COALESCE(insideout._project_below(p_project_id, p_user_id), 0) END,
      COALESCE((SELECT g.level FROM insideout.page_grants g
                WHERE g.prd_id = p_id AND g.user_id = p_user_id), 0))
  END
$$;

CREATE FUNCTION insideout._node_level(p_id uuid, p_parent_id uuid, p_project_id uuid, p_owner_id uuid, p_restricted boolean, p_user_id uuid) RETURNS int
LANGUAGE plpgsql SECURITY DEFINER SET search_path = insideout, pg_temp STABLE AS $$
DECLARE
  v_workspace uuid;
  v_project_owner uuid;
  v_level int;
  v_follows boolean := NOT p_restricted;
  v_at uuid := p_parent_id;
  v_up record;
BEGIN
  SELECT workspace_id, owner_id INTO v_workspace, v_project_owner FROM insideout.projects WHERE id = p_project_id;
  IF p_user_id IS NULL OR v_workspace IS NULL OR NOT insideout._is_member(v_workspace, p_user_id) THEN
    RETURN 0;
  END IF;
  IF p_owner_id = p_user_id OR v_project_owner = p_user_id OR insideout._is_admin(v_workspace, p_user_id) THEN
    RETURN 3;
  END IF;
  SELECT level INTO v_level FROM insideout.page_grants WHERE node_id = p_id AND user_id = p_user_id;
  v_level := COALESCE(v_level, 0);
  -- Up to the root whatever is restricted: the owner of a task above always
  -- keeps what is below it. The bound only stops a loop no writer can make.
  FOR i IN 1..1000 LOOP
    EXIT WHEN v_at IS NULL;
    SELECT n.parent_id, n.owner_user_id, n.restricted, g.level AS granted INTO v_up
    FROM insideout.roadmap_nodes n
    LEFT JOIN insideout.page_grants g ON g.node_id = n.id AND g.user_id = p_user_id AND g.below
    WHERE n.id = v_at;
    EXIT WHEN NOT FOUND;
    IF v_up.owner_user_id = p_user_id THEN
      RETURN 3;
    END IF;
    IF v_follows THEN
      v_level := GREATEST(v_level, COALESCE(v_up.granted, 0));
      v_follows := NOT v_up.restricted;
    END IF;
    v_at := v_up.parent_id;
  END LOOP;
  IF v_follows THEN
    v_level := GREATEST(v_level, insideout._project_below(p_project_id, p_user_id));
  END IF;
  RETURN v_level;
END
$$;

-- The level on a stored page. 0 when there is no such page.
CREATE FUNCTION insideout._page_level(p_kind text, p_id uuid, p_user_id uuid) RETURNS int
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp STABLE AS $$
  SELECT COALESCE(CASE p_kind
    WHEN 'project' THEN (SELECT insideout._project_level(id, workspace_id, owner_id, restricted, p_user_id) FROM insideout.projects WHERE id = p_id)
    WHEN 'prd' THEN (SELECT insideout._prd_level(id, workspace_id, project_id, author_id, restricted, p_user_id) FROM insideout.prds WHERE id = p_id)
    WHEN 'task' THEN (SELECT insideout._node_level(id, parent_id, project_id, owner_user_id, restricted, p_user_id) FROM insideout.roadmap_nodes WHERE id = p_id)
  END, 0)
$$;

-- Holding a task or PRD inside a project shows that the project exists (its
-- row; the store blanks everything but the name).
CREATE FUNCTION insideout._inside_project(p_project_id uuid, p_user_id uuid) RETURNS boolean
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp STABLE AS $$
  SELECT insideout._is_member(insideout._project_workspace(p_project_id), p_user_id) AND (
    EXISTS (SELECT 1 FROM insideout.roadmap_nodes WHERE project_id = p_project_id AND owner_user_id = p_user_id)
    OR EXISTS (SELECT 1 FROM insideout.prds WHERE project_id = p_project_id AND author_id = p_user_id)
    OR EXISTS (SELECT 1 FROM insideout.page_grants g
               LEFT JOIN insideout.roadmap_nodes n ON n.id = g.node_id
               LEFT JOIN insideout.prds d ON d.id = g.prd_id
               WHERE g.user_id = p_user_id AND p_project_id IN (n.project_id, d.project_id)))
$$;

-- The tree's write rule is now the same level (it was: plan writer, or owner
-- of the node or one above it).
CREATE OR REPLACE FUNCTION insideout._can_write_node(p_node_id uuid, p_user_id uuid) RETURNS boolean
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp STABLE AS $$
  SELECT insideout._page_level('task', p_node_id, p_user_id) >= 2
$$;

-- May add a task under a parent (NULL: a root of the project). The level the new
-- task would have, so an edit grant for "this page only" does not reach: its
-- holder could not see what they added.
CREATE FUNCTION insideout._can_write_under(p_project_id uuid, p_parent_id uuid, p_user_id uuid) RETURNS boolean
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp STABLE AS $$
  SELECT insideout._node_level(NULL, p_parent_id, p_project_id, NULL, false, p_user_id) >= 2
$$;

-- Nothing restricted from the page up: every member can see it.
CREATE FUNCTION insideout._page_open(p_kind text, p_id uuid) RETURNS boolean
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp STABLE AS $$
  WITH RECURSIVE up AS (
    SELECT id, parent_id, project_id, restricted FROM insideout.roadmap_nodes WHERE p_kind = 'task' AND id = p_id
    UNION
    SELECT n.id, n.parent_id, n.project_id, n.restricted FROM insideout.roadmap_nodes n JOIN up ON n.id = up.parent_id
  ), page AS (
    SELECT project_id, restricted FROM up
    UNION ALL SELECT project_id, restricted FROM insideout.prds WHERE p_kind = 'prd' AND id = p_id
    UNION ALL SELECT id, restricted FROM insideout.projects WHERE p_kind = 'project' AND id = p_id
  )
  SELECT COALESCE(bool_and(NOT page.restricted AND NOT COALESCE(p.restricted, false)), false)
  FROM page LEFT JOIN insideout.projects p ON p.id = page.project_id
$$;

-- ---- What the store needs to know about tasks the reader cannot see. ------

-- The path above each task the caller sees: titles and owners, root first.
CREATE FUNCTION insideout._node_path(p_ids uuid[]) RETURNS TABLE (start uuid, id uuid, title text, owner_id uuid, depth int)
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp STABLE AS $$
  WITH RECURSIVE up AS (
    SELECT n.id AS start, n.parent_id AS id, 1 AS depth FROM insideout.roadmap_nodes n
    WHERE n.id = ANY(p_ids) AND n.parent_id IS NOT NULL
      AND insideout._page_level('task', n.id, insideout.current_user_id()) >= 1
    UNION ALL
    SELECT up.start, a.parent_id, up.depth + 1 FROM up JOIN insideout.roadmap_nodes a ON a.id = up.id
    WHERE a.parent_id IS NOT NULL
  )
  SELECT up.start, a.id, a.title, a.owner_user_id, up.depth FROM up JOIN insideout.roadmap_nodes a ON a.id = up.id
  ORDER BY up.start, up.depth DESC
$$;

-- The tasks at and below the given ones, hidden ones too, reduced to what a
-- total counts: no title.
CREATE FUNCTION insideout._rollup_nodes(p_ids uuid[]) RETURNS TABLE (id uuid, parent_id uuid, status text, deadline timestamptz)
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp STABLE AS $$
  WITH RECURSIVE d AS (
    SELECT n.id, n.parent_id, n.status, n.deadline FROM insideout.roadmap_nodes n WHERE n.id = ANY(p_ids)
    UNION
    SELECT n.id, n.parent_id, n.status, n.deadline FROM insideout.roadmap_nodes n JOIN d ON n.parent_id = d.id
  )
  SELECT * FROM d
$$;

CREATE FUNCTION insideout._has_children(p_id uuid) RETURNS boolean
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp STABLE AS $$
  SELECT EXISTS (SELECT 1 FROM insideout.roadmap_nodes WHERE parent_id = p_id)
$$;

-- The unfinished tasks each given task waits on, oldest link first. One the
-- caller cannot see comes without its title, marked restricted, with who is in
-- charge of it and its date: enough to know whom to ask.
CREATE FUNCTION insideout._waits_on(p_ids uuid[]) RETURNS TABLE (node_id uuid, id uuid, title text, status text, restricted boolean, owner_name text, deadline timestamptz)
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp STABLE AS $$
  SELECT w.node_id, w.id, CASE WHEN w.seen THEN w.title ELSE '' END, w.status, NOT w.seen, w.owner_name, w.deadline
  FROM (
    SELECT d.node_id, t.id, t.title, t.status, t.deadline, d.created_at,
           COALESCE(u.username, '') AS owner_name,
           insideout._node_level(t.id, t.parent_id, t.project_id, t.owner_user_id, t.restricted, insideout.current_user_id()) >= 1 AS seen
    FROM insideout.roadmap_dependencies d
    JOIN insideout.roadmap_nodes t ON t.id = d.depends_on_id
    LEFT JOIN insideout.users u ON u.id = t.owner_user_id
    WHERE d.node_id = ANY(p_ids) AND t.status NOT IN ('done', 'validated')
      AND insideout._page_level('task', d.node_id, insideout.current_user_id()) >= 1
  ) w
  ORDER BY w.node_id, w.created_at, w.id
$$;

-- Why a link would be refused, over the whole graph: 'exists', 'in_tree' (one
-- lies above the other), 'cycle', or '' when it is fine.
CREATE FUNCTION insideout._dependency_problem(p_node_id uuid, p_depends_on_id uuid) RETURNS text
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp STABLE AS $$
  WITH RECURSIVE up1 AS (
    SELECT id, parent_id FROM insideout.roadmap_nodes WHERE id = p_node_id
    UNION
    SELECT n.id, n.parent_id FROM insideout.roadmap_nodes n JOIN up1 ON n.id = up1.parent_id
  ), up2 AS (
    SELECT id, parent_id FROM insideout.roadmap_nodes WHERE id = p_depends_on_id
    UNION
    SELECT n.id, n.parent_id FROM insideout.roadmap_nodes n JOIN up2 ON n.id = up2.parent_id
  ), reach AS (
    SELECT depends_on_id AS id FROM insideout.roadmap_dependencies WHERE node_id = p_depends_on_id
    UNION
    SELECT d.depends_on_id FROM insideout.roadmap_dependencies d JOIN reach r ON d.node_id = r.id
  )
  SELECT CASE
    WHEN EXISTS (SELECT 1 FROM insideout.roadmap_dependencies WHERE node_id = p_node_id AND depends_on_id = p_depends_on_id) THEN 'exists'
    WHEN EXISTS (SELECT 1 FROM up1 WHERE id = p_depends_on_id) OR EXISTS (SELECT 1 FROM up2 WHERE id = p_node_id) THEN 'in_tree'
    WHEN EXISTS (SELECT 1 FROM reach WHERE id = p_node_id) THEN 'cycle'
    ELSE '' END
$$;

-- p_node_id is p_above_id or lies below it, over the whole tree.
CREATE FUNCTION insideout._node_within(p_node_id uuid, p_above_id uuid) RETURNS boolean
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp STABLE AS $$
  WITH RECURSIVE up AS (
    SELECT id, parent_id FROM insideout.roadmap_nodes WHERE id = p_node_id
    UNION
    SELECT n.id, n.parent_id FROM insideout.roadmap_nodes n JOIN up ON n.id = up.parent_id
  )
  SELECT EXISTS (SELECT 1 FROM up WHERE id = p_above_id)
$$;

-- How many tasks at and below one the caller cannot see: a delete would take
-- them along unseen.
CREATE FUNCTION insideout._hidden_nodes(p_node_id uuid) RETURNS bigint
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp STABLE AS $$
  SELECT count(*) FROM insideout._rollup_nodes(ARRAY[p_node_id]) d
  WHERE insideout._page_level('task', d.id, insideout.current_user_id()) = 0
$$;

-- Everyone who can open a page by name, one row per reason, for whoever
-- manages it (no rows for anyone else). source is the page a grant or a charge
-- comes from.
CREATE FUNCTION insideout._page_people(p_kind text, p_id uuid)
RETURNS TABLE (user_id uuid, name text, level int, below boolean, reason text, source_kind text, source_id uuid, source_title text)
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp STABLE AS $$
  WITH RECURSIVE up AS (
    SELECT n.id, n.parent_id, n.project_id, n.owner_user_id, n.title, true AS follows, n.restricted, 0 AS depth
    FROM insideout.roadmap_nodes n WHERE p_kind = 'task' AND n.id = p_id
    UNION ALL
    SELECT n.id, n.parent_id, n.project_id, n.owner_user_id, n.title, up.follows AND NOT up.restricted, n.restricted, up.depth + 1
    FROM insideout.roadmap_nodes n JOIN up ON n.id = up.parent_id
  ), doc AS (
    SELECT * FROM insideout.prds WHERE p_kind = 'prd' AND id = p_id
  ), proj AS (
    SELECT p.id, p.title, p.owner_id, CASE p_kind
             WHEN 'task' THEN (SELECT bool_and(u.follows AND NOT u.restricted) FROM up u)
             WHEN 'prd' THEN (SELECT NOT doc.restricted FROM doc)
             ELSE true END AS follows
    FROM insideout.projects p
    WHERE p.id = COALESCE((SELECT up.project_id FROM up LIMIT 1), (SELECT doc.project_id FROM doc),
                          CASE WHEN p_kind = 'project' THEN p_id END)
  ), ws AS (
    SELECT w.id, w.creator_id FROM insideout.workspaces w
    WHERE w.id = COALESCE((SELECT doc.workspace_id FROM doc), insideout._project_workspace((SELECT proj.id FROM proj)))
  ), who AS (
    SELECT m.user_id, 3 AS level, true AS below, CASE WHEN m.user_id = ws.creator_id THEN 'workspace_owner' ELSE 'workspace_manager' END AS reason,
           NULL::text AS source_kind, NULL::uuid AS source_id, NULL::text AS source_title
    FROM insideout.workspace_memberships m JOIN ws ON ws.id = m.workspace_id WHERE m.role = 'admin'
    UNION ALL SELECT owner_id, 3, true, 'project_owner', 'project', id, title FROM proj WHERE owner_id IS NOT NULL
    UNION ALL SELECT author_id, 3, true, 'author', 'prd', id, title FROM doc
    UNION ALL SELECT owner_user_id, 3, true, 'in_charge', 'task', id, title FROM up WHERE owner_user_id IS NOT NULL
    UNION ALL SELECT g.user_id, g.level, g.below, 'grant', 'task', up.id, up.title
      FROM up JOIN insideout.page_grants g ON g.node_id = up.id WHERE up.depth = 0 OR (up.follows AND g.below)
    UNION ALL SELECT g.user_id, g.level, g.below, 'grant', 'prd', doc.id, doc.title
      FROM doc JOIN insideout.page_grants g ON g.prd_id = doc.id
    UNION ALL SELECT g.user_id, g.level, g.below, 'grant', 'project', proj.id, proj.title
      FROM proj JOIN insideout.page_grants g ON g.project_id = proj.id
      WHERE p_kind = 'project' OR (proj.follows AND g.below)
  )
  SELECT who.user_id, u.username, who.level, who.below, who.reason, who.source_kind, who.source_id, who.source_title
  FROM who JOIN insideout.users u ON u.id = who.user_id
  JOIN insideout.workspace_memberships m ON m.user_id = who.user_id AND m.workspace_id = (SELECT id FROM ws)
  WHERE insideout._page_level(p_kind, p_id, insideout.current_user_id()) = 3
  ORDER BY who.level DESC, u.username, who.user_id
$$;

-- ---- Only a manager of the page changes whether it follows its parent. -----

CREATE FUNCTION insideout._pin_page_rule() RETURNS trigger
LANGUAGE plpgsql SET search_path = insideout, pg_temp AS $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = current_user AND (rolbypassrls OR rolsuper)) THEN
    RETURN NEW;
  END IF;
  IF NEW.restricted IS DISTINCT FROM OLD.restricted
     AND insideout._page_level(TG_ARGV[0], OLD.id, insideout.current_user_id()) < 3 THEN
    RAISE EXCEPTION 'insideout.%: only someone who manages the page changes who can open it', TG_TABLE_NAME
      USING ERRCODE = 'insufficient_privilege';
  END IF;
  RETURN NEW;
END
$$;
CREATE TRIGGER projects_pin_page_rule BEFORE UPDATE OF restricted ON insideout.projects
  FOR EACH ROW EXECUTE FUNCTION insideout._pin_page_rule('project');
CREATE TRIGGER prds_pin_page_rule BEFORE UPDATE OF restricted ON insideout.prds
  FOR EACH ROW EXECUTE FUNCTION insideout._pin_page_rule('prd');
CREATE TRIGGER roadmap_nodes_pin_page_rule BEFORE UPDATE OF restricted ON insideout.roadmap_nodes
  FOR EACH ROW EXECUTE FUNCTION insideout._pin_page_rule('task');

-- Editors may now update a project's row; giving it away stays with admins.
CREATE FUNCTION insideout._pin_project_owner() RETURNS trigger
LANGUAGE plpgsql SET search_path = insideout, pg_temp AS $$
BEGIN
  IF NEW.owner_id IS DISTINCT FROM OLD.owner_id
     AND NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = current_user AND (rolbypassrls OR rolsuper))
     AND NOT insideout._is_admin(OLD.workspace_id, insideout.current_user_id()) THEN
    RAISE EXCEPTION 'insideout.projects: owner_id is changed by a workspace admin'
      USING ERRCODE = 'insufficient_privilege';
  END IF;
  RETURN NEW;
END
$$;
CREATE TRIGGER projects_pin_owner BEFORE UPDATE OF owner_id ON insideout.projects
  FOR EACH ROW EXECUTE FUNCTION insideout._pin_project_owner();

DO $$
DECLARE f regprocedure;
BEGIN
  FOR f IN SELECT p.oid::regprocedure FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'insideout' AND p.proname IN ('_project_below', '_project_level', '_prd_level', '_node_level',
      '_page_level', '_can_write_under', '_inside_project', '_page_open', '_node_path', '_rollup_nodes', '_has_children', '_waits_on',
      '_dependency_problem', '_node_within', '_hidden_nodes', '_page_people')
  LOOP
    EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC', f);
    EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO insideout_app', f);
  END LOOP;
END
$$;

-- ---- Policies. -------------------------------------------------------------

ALTER TABLE insideout.page_grants ENABLE ROW LEVEL SECURITY;
ALTER TABLE insideout.page_grants FORCE ROW LEVEL SECURITY;
CREATE FUNCTION insideout._may_manage_grant(p_workspace_id uuid, p_project_id uuid, p_prd_id uuid, p_node_id uuid, p_user_id uuid) RETURNS boolean
LANGUAGE sql SECURITY DEFINER SET search_path = insideout, pg_temp STABLE AS $$
  SELECT CASE
    WHEN p_project_id IS NOT NULL THEN insideout._project_workspace(p_project_id) = p_workspace_id
      AND insideout._page_level('project', p_project_id, p_user_id) = 3
    WHEN p_prd_id IS NOT NULL THEN insideout._prd_workspace(p_prd_id) = p_workspace_id
      AND insideout._page_level('prd', p_prd_id, p_user_id) = 3
    ELSE insideout._project_workspace(insideout._node_project(p_node_id)) = p_workspace_id
      AND insideout._page_level('task', p_node_id, p_user_id) = 3
  END
$$;
REVOKE ALL ON FUNCTION insideout._may_manage_grant(uuid, uuid, uuid, uuid, uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION insideout._may_manage_grant(uuid, uuid, uuid, uuid, uuid) TO insideout_app;

CREATE POLICY page_grants_select ON insideout.page_grants FOR SELECT USING (
  user_id = insideout.current_user_id()
  OR insideout._may_manage_grant(workspace_id, project_id, prd_id, node_id, insideout.current_user_id()));
CREATE POLICY page_grants_insert ON insideout.page_grants FOR INSERT WITH CHECK (
  created_by = insideout.current_user_id()
  AND insideout._is_member(workspace_id, user_id)
  AND insideout._may_manage_grant(workspace_id, project_id, prd_id, node_id, insideout.current_user_id()));
CREATE POLICY page_grants_update ON insideout.page_grants FOR UPDATE USING (
  insideout._may_manage_grant(workspace_id, project_id, prd_id, node_id, insideout.current_user_id()));
-- Leaving the workspace takes one's own grants along.
CREATE POLICY page_grants_delete ON insideout.page_grants FOR DELETE USING (
  user_id = insideout.current_user_id()
  OR insideout._is_admin(workspace_id, insideout.current_user_id())
  OR insideout._may_manage_grant(workspace_id, project_id, prd_id, node_id, insideout.current_user_id()));

DROP POLICY projects_select ON insideout.projects;
CREATE POLICY projects_select ON insideout.projects FOR SELECT USING (
  insideout._project_level(projects.id, projects.workspace_id, projects.owner_id, projects.restricted, insideout.current_user_id()) >= 1
  OR insideout._inside_project(projects.id, insideout.current_user_id()));
DROP POLICY projects_update ON insideout.projects;
CREATE POLICY projects_update ON insideout.projects FOR UPDATE USING (
  insideout._project_level(projects.id, projects.workspace_id, projects.owner_id, projects.restricted, insideout.current_user_id()) >= 2);

DROP POLICY prds_select ON insideout.prds;
CREATE POLICY prds_select ON insideout.prds FOR SELECT USING (
  insideout._prd_level(prds.id, prds.workspace_id, prds.project_id, prds.author_id, prds.restricted, insideout.current_user_id()) >= 1);
DROP POLICY prds_update ON insideout.prds;
CREATE POLICY prds_update ON insideout.prds FOR UPDATE USING (
  insideout._prd_level(prds.id, prds.workspace_id, prds.project_id, prds.author_id, prds.restricted, insideout.current_user_id()) >= 2);

DROP POLICY prd_revisions_select ON insideout.prd_revisions;
CREATE POLICY prd_revisions_select ON insideout.prd_revisions FOR SELECT USING (
  insideout._page_level('prd', prd_revisions.prd_id, insideout.current_user_id()) >= 1);
DROP POLICY prd_commit_member_select ON insideout.prd_commits;
CREATE POLICY prd_commit_member_select ON insideout.prd_commits FOR SELECT USING (
  insideout._page_level('prd', prd_commits.prd_id, insideout.current_user_id()) >= 1);

DROP POLICY roadmap_nodes_select ON insideout.roadmap_nodes;
CREATE POLICY roadmap_nodes_select ON insideout.roadmap_nodes FOR SELECT USING (
  insideout._node_level(roadmap_nodes.id, roadmap_nodes.parent_id, roadmap_nodes.project_id, roadmap_nodes.owner_user_id,
                        roadmap_nodes.restricted, insideout.current_user_id()) >= 1);
DROP POLICY roadmap_nodes_insert ON insideout.roadmap_nodes;
CREATE POLICY roadmap_nodes_insert ON insideout.roadmap_nodes FOR INSERT WITH CHECK (
  created_by = insideout.current_user_id()
  AND insideout._can_write_under(project_id, parent_id, insideout.current_user_id())
  AND (parent_id IS NULL OR insideout._node_project(parent_id) = project_id));

DROP POLICY roadmap_dependencies_select ON insideout.roadmap_dependencies;
CREATE POLICY roadmap_dependencies_select ON insideout.roadmap_dependencies FOR SELECT USING (
  insideout._page_level('task', roadmap_dependencies.node_id, insideout.current_user_id()) >= 1);
DROP POLICY roadmap_node_assignments_select ON insideout.roadmap_node_assignments;
CREATE POLICY roadmap_node_assignments_select ON insideout.roadmap_node_assignments FOR SELECT USING (
  insideout._page_level('task', roadmap_node_assignments.node_id, insideout.current_user_id()) >= 1);
DROP POLICY evidence_member_select ON insideout.roadmap_evidence;
CREATE POLICY evidence_member_select ON insideout.roadmap_evidence FOR SELECT USING (
  insideout._page_level('task', roadmap_evidence.node_id, insideout.current_user_id()) >= 1);

-- A feed line about a task names it, so it goes to those who see the task. A
-- deleted task leaves the line without its task (ON DELETE SET NULL): whether
-- it was restricted is then unknown, so the line needs Edit. Proposals reach
-- their items and decisions through this policy too.
DROP POLICY project_updates_select ON insideout.project_updates;
CREATE POLICY project_updates_select ON insideout.project_updates FOR SELECT USING (
  CASE WHEN project_updates.node_id IS NOT NULL
    THEN insideout._page_level('task', project_updates.node_id, insideout.current_user_id()) >= 1
    ELSE insideout._page_level('project', project_updates.project_id, insideout.current_user_id())
         >= CASE WHEN project_updates.kind LIKE 'node\_%' THEN 2 ELSE 1 END
  END);
DROP POLICY project_updates_insert ON insideout.project_updates;
CREATE POLICY project_updates_insert ON insideout.project_updates FOR INSERT WITH CHECK (
  author_id = insideout.current_user_id()
  AND CASE WHEN node_id IS NOT NULL
    THEN insideout._node_project(node_id) = project_id
      AND insideout._page_level('task', node_id, insideout.current_user_id()) >= 1
    ELSE insideout._page_level('project', project_id, insideout.current_user_id()) >= 1
  END);
