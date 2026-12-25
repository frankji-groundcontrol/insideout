package store

import (
	"context"
	"errors"
	"fmt"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

// RoadmapPlanNode is a generated roadmap tree (from the AI planner or the
// template fallback) before it's persisted. Children branch in parallel.
type RoadmapPlanNode struct {
	Title       string
	Description string
	Section     string // the PRD section it comes from, a key of PrdSectionKeys, or ""
	Children    []RoadmapPlanNode
}

// ReplaceConflictError reports a tree-replace precondition failure: the live
// roadmap holds LiveCount nodes the caller did not confirm overwriting, or,
// with History set, nodes with evidence or done or validated that the caller
// did not force away (rv5-FEAT-03). It matches ErrConflict so handlers map it
// to 409 and can surface the counts.
type ReplaceConflictError struct {
	LiveCount, EvidenceCount, DoneCount, ValidatedCount int
	History                                             bool
}

func (e *ReplaceConflictError) Error() string        { return "roadmap replace not confirmed" }
func (e *ReplaceConflictError) Is(target error) bool { return target == ErrConflict }

// ReplaceOptions are what a replace's caller confirmed.
type ReplaceOptions struct {
	// ExpectedCount is the live node count the caller saw; a non-empty
	// roadmap is only replaced when it matches.
	ExpectedCount *int
	// Force discards nodes that have evidence or are done or validated.
	Force bool
	// EmptyOnly refuses any non-empty roadmap with ErrRoadmapNotEmpty: an
	// agent token builds only onto an empty roadmap (rv5-FEAT-02).
	EmptyOnly bool
	// PrdID is the PRD the tree was drafted from: what its sections link to.
	PrdID *uuid.UUID
}

// ErrRoadmapNotEmpty is an EmptyOnly replace that met a live roadmap.
var ErrRoadmapNotEmpty = errors.New("roadmap is not empty")

// ReplaceRoadmapTree atomically swaps a project's whole roadmap for the given
// tree — used by "build the MVP" generation. Returns the number of nodes
// written. It deletes every node, so it takes the rule every plan write takes:
// the project owner or a workspace admin (BUG-020). The expected count below is
// a staleness guard, not an authorisation.
//
// Guard: a non-empty roadmap is only replaced when ExpectedCount confirms the
// exact live count, and, while any node has evidence or is done or validated
// (the delete cascades through all of it), only with Force; else
// ReplaceConflictError. The checks run behind a per-project advisory lock so
// two concurrent builds can't both pass them then both delete (check-then-act
// TOCTOU). An empty roadmap needs no confirm.
func (s *Store) ReplaceRoadmapTree(ctx context.Context, actorID, projectID uuid.UUID, opts ReplaceOptions, root RoadmapPlanNode) (int, error) {
	count := 0
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		if err := requirePlanWriter(ctx, tx, projectID, actorID); err != nil {
			return err
		}

		// Serialize concurrent replacers of this project's tree for the rest of
		// the tx, so the count check + delete + insert below is atomic.
		if _, err := tx.Exec(ctx, `SELECT pg_advisory_xact_lock(hashtext($1))`, projectID.String()); err != nil {
			return err
		}

		c, err := checkReplaceAllowed(ctx, tx, projectID, opts)
		if err != nil {
			return err
		}

		if _, err := tx.Exec(ctx, `DELETE FROM insideout.roadmap_nodes WHERE project_id = $1`, projectID); err != nil {
			return err
		}
		// A forced rebuild discards history: the feed keeps a note of it.
		if c.EvidenceCount+c.DoneCount+c.ValidatedCount > 0 {
			if _, err := addProjectUpdateTx(ctx, tx, actorID, projectID, "note",
				fmt.Sprintf("Rebuilt the roadmap (%d nodes), discarding %s", c.LiveCount, discardedHistory(c)), nil); err != nil {
				return err
			}
		}

		if count, err = insertPlanNode(ctx, tx, actorID, projectID, nil, opts.PrdID, root); err != nil {
			return err
		}
		return seedFirstLeaf(ctx, tx, actorID, projectID)
	})
	if err != nil {
		return 0, err
	}
	s.noteRoadmapChange(projectID)
	return count, nil
}

// checkReplaceAllowed counts the live roadmap and refuses a replace the caller
// did not confirm: ErrRoadmapNotEmpty for an EmptyOnly replace, else a
// ReplaceConflictError. It runs behind the caller's per-project lock.
func checkReplaceAllowed(ctx context.Context, tx pgx.Tx, projectID uuid.UUID, opts ReplaceOptions) (*ReplaceConflictError, error) {
	var c ReplaceConflictError
	if err := tx.QueryRow(ctx, `
		SELECT count(*), count(*) FILTER (WHERE status = 'done'), count(*) FILTER (WHERE status = 'validated'),
			(SELECT count(*) FROM insideout.roadmap_evidence e
			 JOIN insideout.roadmap_nodes en ON en.id = e.node_id WHERE en.project_id = $1)
		FROM insideout.roadmap_nodes WHERE project_id = $1`, projectID,
	).Scan(&c.LiveCount, &c.DoneCount, &c.ValidatedCount, &c.EvidenceCount); err != nil {
		return nil, err
	}
	if opts.EmptyOnly && c.LiveCount > 0 {
		return nil, ErrRoadmapNotEmpty
	}
	if c.LiveCount > 0 && (opts.ExpectedCount == nil || *opts.ExpectedCount != c.LiveCount) {
		return nil, &c
	}
	if !opts.Force && c.EvidenceCount+c.DoneCount+c.ValidatedCount > 0 {
		c.History = true
		return nil, &c
	}
	return &c, nil
}

// insertPlanNode writes n under parentID, then its children under it, each
// after its existing siblings, linked to their sections of prdID. It returns how many nodes it wrote.
func insertPlanNode(ctx context.Context, tx pgx.Tx, actorID, projectID uuid.UUID, parentID, prdID *uuid.UUID, n RoadmapPlanNode) (int, error) {
	var id uuid.UUID
	err := tx.QueryRow(ctx, `
		INSERT INTO insideout.roadmap_nodes (project_id, parent_id, title, description, position, created_by, updated_by)
		SELECT $1, $2, $3, $4, COALESCE(MAX(position) + 1, 0), $5, $5
		FROM insideout.roadmap_nodes
		WHERE project_id = $1 AND parent_id IS NOT DISTINCT FROM $2
		RETURNING id`,
		projectID, parentID, n.Title, n.Description, actorID,
	).Scan(&id)
	if err != nil {
		return 0, err
	}
	if prdID != nil && n.Section != "" {
		if err := linkPrdTx(ctx, tx, id, prdID, &n.Section); err != nil {
			return 0, err
		}
	}
	count := 1
	for _, c := range n.Children {
		written, err := insertPlanNode(ctx, tx, actorID, projectID, &id, prdID, c)
		if err != nil {
			return 0, err
		}
		count += written
	}
	return count, nil
}

// seedFirstLeaf sets the first leaf (depth first, by position) in_progress with a deadline, so a freshly
// built tree shows on Progress instead of filtering out entirely (every new
// node would otherwise be pending + undeadlined). The builder owns it: work in
// progress has one human owner (rv5-FEAT-05), on the record as a delegate row
// by the builder (no feed row), so hand-back and history agree.
func seedFirstLeaf(ctx context.Context, tx pgx.Tx, actorID, projectID uuid.UUID) error {
	_, err := tx.Exec(ctx, `
		WITH leaf AS (
			UPDATE insideout.roadmap_nodes leaf
			SET status = 'in_progress', deadline = (
				-- A week on from today there, kept as noon UTC like every due day.
				SELECT ((now() AT TIME ZONE w.time_zone)::date + 7 + time '12:00') AT TIME ZONE 'UTC'
				FROM insideout.projects p JOIN insideout.workspaces w ON w.id = p.workspace_id WHERE p.id = $1
			), deadline_by = $2, owner_user_id = $2
			WHERE leaf.id = (
				-- Depth first by position: one build shares one created_at.
				WITH RECURSIVE walk AS (
					SELECT n.id, ARRAY[n.position] AS path FROM insideout.roadmap_nodes n
					WHERE n.project_id = $1 AND n.parent_id IS NULL
					UNION ALL
					SELECT c.id, w.path || c.position FROM insideout.roadmap_nodes c
					JOIN walk w ON c.parent_id = w.id
				)
				SELECT w.id FROM walk w
				WHERE cardinality(w.path) > 1 AND NOT EXISTS (
					SELECT 1 FROM insideout.roadmap_nodes k WHERE k.parent_id = w.id)
				ORDER BY w.path
				LIMIT 1
			)
			RETURNING leaf.id
		)
		INSERT INTO insideout.roadmap_node_assignments (node_id, to_user_id, assigned_by, kind)
		SELECT id, $2, $2, 'delegate' FROM leaf`, projectID, actorID)
	return err
}

// expandFailAt, when > 0, makes ExpandRoadmapNode fail the Nth child insert
// (1-based). Test-only seam to exercise single-transaction rollback — the
// table has no title-length CHECK to trip, so this is the no-mocks failure
// route. Never set in prod.
var expandFailAt int

// ExpandRoadmapNode inserts all proposed children under parentID in one
// transaction — either the whole AI expansion lands or none of it does.
// Children append after any existing siblings. It takes a writer of the parent
// (requireWriterUnder: a delegate breaks down inside their subtree), and each
// child goes in through createRoadmapNodeTx, behind the same per-project lock
// as a manual add.
func (s *Store) ExpandRoadmapNode(ctx context.Context, actorID, parentID uuid.UUID, children []RoadmapPlanNode) ([]RoadmapNode, error) {
	var out []RoadmapNode
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		var projectID uuid.UUID
		err := tx.QueryRow(ctx, `SELECT project_id FROM insideout.roadmap_nodes WHERE id = $1`, parentID).Scan(&projectID)
		if errors.Is(err, pgx.ErrNoRows) {
			return ErrNotFound
		}
		if err != nil {
			return err
		}
		// Up front, so an expansion with nothing to add is refused too.
		if err := requireWriterUnder(ctx, tx, projectID, &parentID, actorID); err != nil {
			return err
		}
		var ids []uuid.UUID

		for i, c := range children {
			if expandFailAt > 0 && i+1 == expandFailAt {
				return errors.New("expand: injected failure")
			}
			n, err := createRoadmapNodeTx(ctx, tx, actorID, projectID, &parentID, c.Title, c.Description)
			if err != nil {
				return err
			}
			ids = append(ids, n.ID)
		}
		out, err = readNodeViewsTx(ctx, tx, actorID, ids)
		return err
	})
	if err != nil {
		return nil, err
	}
	if len(out) > 0 {
		s.noteRoadmapChange(out[0].ProjectID)
	}
	return out, nil
}

// PrdIDForProject returns the PRD a project was built from (prds.project_id),
// or ErrNotFound for a project with no PRD — the expand path's bridge back
// to the coaching conversation whose locale governs the planner's language.
func (s *Store) PrdIDForProject(ctx context.Context, actorID, projectID uuid.UUID) (uuid.UUID, error) {
	var prdID uuid.UUID
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		err := tx.QueryRow(ctx, `SELECT id FROM insideout.prds WHERE project_id = $1 ORDER BY created_at DESC LIMIT 1`, projectID).Scan(&prdID)
		if errors.Is(err, pgx.ErrNoRows) {
			return ErrNotFound
		}
		return err
	})
	if err != nil {
		return uuid.Nil, err
	}
	return prdID, nil
}

// EnsureProjectForPrd returns the project a PRD builds into, creating and
// linking one (titled from the PRD) on first use. This is the PRD → reality
// bridge: an approved PRD becomes a project with a buildable roadmap. Only the
// build confirm calls it. Creating the project takes the CreatePrdCommit rule,
// the PRD's author or a workspace admin (rv5-FEAT-01); an existing link is
// returned to any member, and the roadmap write that follows checks its own rule.
func (s *Store) EnsureProjectForPrd(ctx context.Context, actorID, prdID uuid.UUID) (*Project, error) {
	var p *Project
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		// Serialize concurrent first-builds of this PRD for the rest of the tx
		// (mirror ReplaceRoadmapTree's advisory lock). Without it two
		// overlapping builds both read project_id NULL below and both insert a
		// project, leaving one orphaned under a divergent roadmap. The loser
		// blocks until the winner commits, then reads the committed link and
		// returns the existing project.
		if _, err := tx.Exec(ctx, `SELECT pg_advisory_xact_lock(hashtext($1))`, prdID.String()); err != nil {
			return err
		}

		var workspaceID uuid.UUID
		var linkedProject *uuid.UUID
		var title string
		var authorID uuid.UUID
		var restricted bool
		err := tx.QueryRow(ctx, `SELECT workspace_id, project_id, title, author_id, restricted FROM insideout.prds WHERE id = $1`, prdID).
			Scan(&workspaceID, &linkedProject, &title, &authorID, &restricted)
		if errors.Is(err, pgx.ErrNoRows) {
			return ErrNotFound
		}
		if err != nil {
			return err
		}
		role, err := requireMember(ctx, tx, workspaceID, actorID)
		if err != nil {
			return err
		}

		if linkedProject != nil {
			row := tx.QueryRow(ctx, `SELECT `+projectColumns+` FROM insideout.projects WHERE id = $1`, *linkedProject)
			var scanErr error
			p, scanErr = scanProject(row)
			return scanErr
		}
		if authorID != actorID && role != "admin" {
			return ErrForbidden
		}

		row := tx.QueryRow(ctx, `
			INSERT INTO insideout.projects (workspace_id, title, description, owner_id, created_by, restricted)
			VALUES ($1, $2, '', $3, $3, $4)
			RETURNING `+projectColumns,
			workspaceID, title, actorID, restricted,
		)
		proj, err := scanProject(row)
		if err != nil {
			return err
		}
		// A restricted PRD builds a restricted project for the same people.
		if restricted {
			if _, err := tx.Exec(ctx, `
				INSERT INTO insideout.page_grants (workspace_id, project_id, user_id, level, created_by)
				SELECT workspace_id, $2, user_id, level, $3 FROM insideout.page_grants WHERE prd_id = $1`,
				prdID, proj.ID, actorID); err != nil {
				return err
			}
		}
		tag, err := tx.Exec(ctx, `UPDATE insideout.prds SET project_id = $2 WHERE id = $1`, prdID, proj.ID)
		if err != nil {
			return err
		}
		// Row-level security answers a refused UPDATE with zero rows: roll the
		// project back rather than leave it unlinked.
		if tag.RowsAffected() != 1 {
			return ErrForbidden
		}
		p = proj
		return nil
	})
	if err != nil {
		return nil, err
	}
	return p, nil
}
