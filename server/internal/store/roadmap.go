package store

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"

	"github.com/frankji-groundcontrol/insideout/server/internal/roadmaptime"
)

// RoadmapNode is one node in a project's branched roadmap tree. A NULL
// ParentID marks a root; siblings share a ParentID and are developed in
// parallel, ordered by Position. See docs/plans/2026-07-22-idea-to-reality.md.
type RoadmapNode struct {
	ID          uuid.UUID
	ProjectID   uuid.UUID
	ParentID    *uuid.UUID
	Title       string
	Description string
	Status      string
	Position    int
	Deadline    *time.Time
	CreatedAt   time.Time
	UpdatedAt   time.Time
	// B3 attribution: who created the node and who last touched it. Nullable —
	// pre-migration rows and removed authors (ON DELETE SET NULL) leave these
	// nil, which the UI renders as "unknown".
	CreatedBy *uuid.UUID
	UpdatedBy *uuid.UUID
	// Acceptance is the sentence that says what done means for this node
	// ('' when unset). OwnerID/OwnerName: the one human owner of a Now
	// execution item (PRODUCT.md) — nullable, name resolved by ListRoadmap's
	// join like CreatorName.
	Acceptance string
	OwnerID    *uuid.UUID
	OwnerName  string
	// The validation milestone (FEAT-04): set only by the human confirm
	// in ValidateRoadmapNode, kept on reopen — the reason a finished node
	// counts as validated, and who said so.
	ValidationReason string
	ValidatedBy      *uuid.UUID
	ValidatedAt      *time.Time
	// CompletionReason is the person's word for a move to done that had no
	// linked evidence ('' when unset).
	CompletionReason string
	// Display names resolved by ListRoadmap's LEFT JOIN (never stored on the
	// row). Single-node reads leave them nil; the canvas re-lists after every
	// mutation, so it always sees the joined names.
	CreatorName *string
	EditorName  *string
	// CanWrite: the reading actor may write this node under
	// insideout._can_write_node, computed by every read and by the re-read
	// that ends every write (roadmap_views.go).
	CanWrite bool
	// ParentWritable: the reading actor has Edit on what this node hangs from
	// (its parent node, or its project for a root), matching requireNodeManager.
	ParentWritable bool
	// Rollup counts the leaves at or below the node (rv5-TREEB-08).
	Rollup roadmaptime.Rollup
	// DependsOn lists the nodes this one waits on, oldest link first; set by
	// every node view (roadmap_dependencies.go).
	DependsOn []uuid.UUID
	// Restricted: the node does not follow what it hangs from. Access is the
	// reading actor's level on it.
	Restricted bool
	Access     Access
	// HiddenWaits are the unfinished nodes this one waits on that the actor
	// cannot open: no title, only whom to ask.
	HiddenWaits []HiddenTask
	// Leaf: nothing hangs below it, tasks the actor cannot see included.
	Leaf bool
	// PrdID is the PRD the task is linked to; Prd is the link as the actor may
	// see it, nil when they cannot open that PRD.
	PrdID *uuid.UUID
	Prd   *PrdLink
	// Zone is the workspace's time zone, where the node's day ends. Agreement is
	// nil while nobody is on record for its date.
	Zone      string
	Agreement *DeadlineAgreement
}

// HiddenTask is a node the reader may know of but not open.
type HiddenTask struct {
	ID        uuid.UUID
	OwnerName string
	Deadline  *time.Time
}

// RoadmapNodeFields are the mutable fields of a node (status transitions and
// content edits). Structure changes go through MoveRoadmapNode. Each field is
// a pointer: nil means "leave untouched", a non-nil pointer (even to "") is a
// real write. Callers that mean "don't touch" must omit the field, not pass a
// present-but-empty pointer (D1).
type RoadmapNodeFields struct {
	Title       *string
	Description *string
	Status      *string
	// Deadline sets a deadline when non-nil; ClearDeadline removes one.
	// Absent both leave it untouched.
	Deadline      *time.Time
	ClearDeadline bool
	// DeadlineReason says why an agreed date moves (setDeadlineTx).
	DeadlineReason string
	// Acceptance: the sentence that says what done means. An empty value is
	// a real write (unset), matching the column default.
	Acceptance *string
	// OwnerID assigns the one human owner; ClearOwner removes one. An
	// assigned owner must be a member of the node's workspace.
	OwnerID    *uuid.UUID
	ClearOwner bool
	// Base holds the texts the edit started from. One that is not the stored text
	// any more refuses the write of its field with ErrNodeChanged.
	Base NodeTexts
	// CompletionReason records why a node is done without evidence. Nil leaves the column untouched.
	CompletionReason *string
	// PrdSection links the task to a section of PrdID (linkPrdTx); "" unlinks.
	PrdSection *string
	PrdID      *uuid.UUID
}

// NodeTexts are a node's texts as an editor last read them; nil is unknown.
type NodeTexts struct {
	Title       *string `json:"title"`
	Description *string `json:"description"`
	Acceptance  *string `json:"acceptance"`
}

// ErrNodeChanged: somebody else changed the same text since the editor read it.
var ErrNodeChanged = fmt.Errorf("%w: this text was changed since it was read", ErrConflict)

const roadmapNodeColumns = `id, project_id, parent_id, title, description, status, position, deadline, created_at, updated_at, created_by, updated_by, acceptance, owner_user_id, validation_reason, validated_by, validated_at, completion_reason, restricted, prd_id`

// scanRoadmapNode reads the RETURNING row of a write: the bare columns. What
// a caller is shown comes from readNodeViewTx after the write.
func scanRoadmapNode(row pgx.Row) (*RoadmapNode, error) {
	var n RoadmapNode
	err := row.Scan(&n.ID, &n.ProjectID, &n.ParentID, &n.Title, &n.Description, &n.Status, &n.Position, &n.Deadline, &n.CreatedAt, &n.UpdatedAt, &n.CreatedBy, &n.UpdatedBy, &n.Acceptance, &n.OwnerID, &n.ValidationReason, &n.ValidatedBy, &n.ValidatedAt, &n.CompletionReason, &n.Restricted, &n.PrdID)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, ErrNotFound
	}
	return &n, err
}

// projectWorkspace resolves the workspace a project belongs to — the scope of
// every roadmap authorization check.
func projectWorkspace(ctx context.Context, tx pgx.Tx, projectID uuid.UUID) (uuid.UUID, error) {
	var wsID uuid.UUID
	err := tx.QueryRow(ctx, `SELECT workspace_id FROM insideout.projects WHERE id = $1`, projectID).Scan(&wsID)
	if errors.Is(err, pgx.ErrNoRows) {
		return wsID, ErrNotFound
	}
	return wsID, err
}

// nodeWorkspace resolves the workspace a node belongs to via its project.
func nodeWorkspace(ctx context.Context, tx pgx.Tx, nodeID uuid.UUID) (uuid.UUID, error) {
	var wsID uuid.UUID
	err := tx.QueryRow(ctx, `
		SELECT p.workspace_id FROM insideout.roadmap_nodes n
		JOIN insideout.projects p ON p.id = n.project_id
		WHERE n.id = $1`, nodeID).Scan(&wsID)
	if errors.Is(err, pgx.ErrNoRows) {
		return wsID, ErrNotFound
	}
	return wsID, err
}

// CreateRoadmapNode appends a node under parentID (nil = root) at the next
// sibling position, for a writer of what it goes under (requireWriterUnder).
func (s *Store) CreateRoadmapNode(ctx context.Context, actorID, projectID uuid.UUID, parentID *uuid.UUID, title, description string) (*RoadmapNode, error) {
	var n *RoadmapNode
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		created, err := createRoadmapNodeTx(ctx, tx, actorID, projectID, parentID, title, description)
		if err != nil {
			return err
		}
		n, err = readNodeViewTx(ctx, tx, actorID, created.ID)
		return err
	})
	if err != nil {
		return nil, err
	}
	s.noteRoadmapChange(n.ProjectID)
	return n, nil
}

// createRoadmapNodeTx is CreateRoadmapNode inside the caller's transaction
// (and RLS context), so a caller that creates several nodes — applying a
// proposal — can make them all land or none. The caller announces the change
// with noteRoadmapChange once its transaction has committed.
func createRoadmapNodeTx(ctx context.Context, tx pgx.Tx, actorID, projectID uuid.UUID, parentID *uuid.UUID, title, description string) (*RoadmapNode, error) {
	if parentID != nil {
		// The parent must live in the same project, else the tree could
		// silently span projects.
		var parentProject uuid.UUID
		err := tx.QueryRow(ctx, `SELECT project_id FROM insideout.roadmap_nodes WHERE id = $1`, *parentID).Scan(&parentProject)
		if errors.Is(err, pgx.ErrNoRows) {
			return nil, ErrNotFound
		}
		if err != nil {
			return nil, err
		}
		if parentProject != projectID {
			return nil, ErrConflict
		}
	}
	if err := requireWriterUnder(ctx, tx, projectID, parentID, actorID); err != nil {
		return nil, err
	}

	// Same per-project advisory lock as MoveRoadmapNode: serializes the
	// MAX(position)+1 read-modify-write so concurrent sibling creates
	// can't land on the same position.
	if _, err := tx.Exec(ctx, `SELECT pg_advisory_xact_lock(hashtext($1))`, projectID.String()); err != nil {
		return nil, err
	}

	// IS NOT DISTINCT FROM matches parent_id = $2 including NULL = NULL.
	return scanRoadmapNode(tx.QueryRow(ctx, `
		INSERT INTO insideout.roadmap_nodes (project_id, parent_id, title, description, position, created_by, updated_by)
		SELECT $1, $2, $3, $4,
		       COALESCE(MAX(position) + 1, 0), $5, $5
		FROM insideout.roadmap_nodes
		WHERE project_id = $1 AND parent_id IS NOT DISTINCT FROM $2
		RETURNING `+roadmapNodeColumns,
		projectID, parentID, title, description, actorID,
	))
}

// UpdateRoadmapNode edits a node's content/status. The actor must be a writer
// of the node (requireNodeWriter); changing its owner takes a manager of the
// node (requireNodeManager), so a delegate re-delegates below the node they
// were handed, not that node. The assigned owner, when set, must be a member;
// status moves only through the legal transitions.
func (s *Store) UpdateRoadmapNode(ctx context.Context, actorID, nodeID uuid.UUID, f RoadmapNodeFields) (*RoadmapNode, error) {
	return s.writeNode(ctx, actorID, nodeID, func(tx pgx.Tx) error {
		return updateRoadmapNodeTx(ctx, tx, actorID, nodeID, f)
	})
}

// writeNode runs one write of a node, reads its view back and announces the
// change.
func (s *Store) writeNode(ctx context.Context, actorID, nodeID uuid.UUID, write func(tx pgx.Tx) error) (*RoadmapNode, error) {
	var n *RoadmapNode
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		if err := write(tx); err != nil {
			return err
		}
		var err error
		n, err = readNodeViewTx(ctx, tx, actorID, nodeID)
		return err
	})
	if err != nil {
		return nil, err
	}
	s.noteRoadmapChange(n.ProjectID)
	return n, nil
}

// updateRoadmapNodeTx is UpdateRoadmapNode inside the caller's transaction.
func updateRoadmapNodeTx(ctx context.Context, tx pgx.Tx, actorID, nodeID uuid.UUID, f RoadmapNodeFields) error {
	if err := requireNodeWriter(ctx, tx, nodeID, actorID); err != nil {
		return err
	}
	wsID, err := nodeWorkspace(ctx, tx, nodeID)
	if err != nil {
		return err
	}
	var current string
	var owner *uuid.UUID
	if err := tx.QueryRow(ctx, `SELECT status, owner_user_id FROM insideout.roadmap_nodes WHERE id = $1`, nodeID).Scan(&current, &owner); err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return ErrNotFound
		}
		return err
	}
	// The web's Edit form sends the owner it shows on every save: only a
	// real change is an owner change.
	if (f.ClearOwner && owner != nil) || (f.OwnerID != nil && (owner == nil || *owner != *f.OwnerID)) {
		if err := requireNodeManager(ctx, tx, nodeID, actorID); err != nil {
			return err
		}
		if err := requireNodeSharer(ctx, tx, nodeID, actorID); err != nil {
			return err
		}
		if err := keepSightTx(ctx, tx, actorID, nodeID, f.OwnerID); err != nil {
			return err
		}
	}
	if f.OwnerID != nil && *f.OwnerID != uuid.Nil {
		if _, err := requireMember(ctx, tx, wsID, *f.OwnerID); err != nil {
			return ErrOwnerNotMember
		}
	}
	if f.Status != nil && !statusTransitionAllowed(current, *f.Status) {
		return fmt.Errorf("%w: status %q cannot move to %q", ErrInvalidTransition, current, *f.Status)
	}
	if err := requireDoneEvidenceOrReason(ctx, tx, nodeID, current, &f); err != nil {
		return err
	}
	if err := claimStartedLeaf(ctx, tx, nodeID, actorID, current, owner, &f); err != nil {
		return err
	}

	row := tx.QueryRow(ctx, `
		UPDATE insideout.roadmap_nodes
		SET title = COALESCE($2, title),
		    description = COALESCE($3, description),
		    status = COALESCE($4, status),
		    acceptance = COALESCE($6, acceptance),
		    owner_user_id = CASE WHEN $7 THEN NULL ELSE COALESCE($8, owner_user_id) END,
		    completion_reason = COALESCE($9, completion_reason),
		    updated_by = $5
		WHERE id = $1
		  -- True unless a text that is written was based on another one.
		  AND COALESCE(title IN ($10, $2), true)
		  AND COALESCE(description IN ($11, $3), true)
		  AND COALESCE(acceptance IN ($12, $6), true)
		RETURNING `+roadmapNodeColumns,
		nodeID, f.Title, f.Description, f.Status, actorID, f.Acceptance, f.ClearOwner, f.OwnerID, f.CompletionReason,
		f.Base.Title, f.Base.Description, f.Base.Acceptance,
	)
	written, err := scanRoadmapNode(row)
	if errors.Is(err, ErrNotFound) && f.Base != (NodeTexts{}) {
		return ErrNodeChanged
	}
	if err != nil {
		return err
	}
	if err := errors.Join(setDeadlineTx(ctx, tx, actorID, nodeID, f), linkPrdTx(ctx, tx, nodeID, f.PrdID, f.PrdSection)); err != nil {
		return err
	}
	return recordNodeUpdateTx(ctx, tx, actorID, written, current, owner)
}
