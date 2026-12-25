package store

import (
	"context"
	"errors"
	"slices"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

// The PRD section a task comes from (docs/architecture/roadmap-tree.md, "PRD
// links"). Every read joins insideout.prds under the reader's own rights, so
// someone who may not open the PRD does not learn of the link.

// ErrPrdLink is a link to a PRD the actor cannot open, outside the task's
// workspace, or to no section.
var ErrPrdLink = errors.New("prd cannot be linked")

// PrdLink is a task's PRD section. Changed: a commit since the link was made,
// or last checked, changed that section's text.
type PrdLink struct {
	PrdID   uuid.UUID
	Title   string
	Section string
	Changed bool
}

// PrdLinkText is the section as committed (as written, for a PRD with no
// commit), and as it was when linked if that differs.
type PrdLinkText struct {
	PrdLink
	Text   string
	Before *string
	// Revision is the commit Text is from; nil when there is none.
	Revision *int
}

// PrdTask is a task linked to a PRD, for the PRD's own page.
type PrdTask struct {
	ID, ProjectID          uuid.UUID
	Title, Status, Section string
	ProjectName, OwnerName string
	Deadline               *time.Time
	Changed                bool
}

// prdLinkFrom joins a linked node n to its PRD p, to the sections of the
// latest commit (latest) and of the one it was linked at (seen).
const prdLinkFrom = `
	FROM insideout.roadmap_nodes n
	JOIN insideout.prds p ON p.id = n.prd_id
	LEFT JOIN LATERAL (
		SELECT min(c.revision) AS first, max(c.revision) AS last FROM insideout.prd_commits c WHERE c.prd_id = p.id) c ON true
	LEFT JOIN insideout.prd_revisions latest ON latest.prd_id = p.id AND latest.revision = c.last
	LEFT JOIN insideout.prd_revisions seen ON seen.prd_id = p.id AND seen.revision = COALESCE(n.prd_revision, c.first)`

const prdLinkChanged = `COALESCE(latest.sections->>n.prd_section, '') <> COALESCE(seen.sections->>n.prd_section, '')`

// attachPrdLinksTx sets the PRD link of each node that has one.
func attachPrdLinksTx(ctx context.Context, tx pgx.Tx, nodes []RoadmapNode) error {
	var linked []uuid.UUID
	at := map[uuid.UUID]int{}
	for i, n := range nodes {
		if n.PrdID != nil {
			linked, at[n.ID] = append(linked, n.ID), i
		}
	}
	if len(linked) == 0 {
		return nil
	}
	rows, err := tx.Query(ctx, `SELECT n.id, p.id, p.title, n.prd_section, `+prdLinkChanged+prdLinkFrom+` WHERE n.id = ANY($1)`, linked)
	if err != nil {
		return err
	}
	var id uuid.UUID
	var l PrdLink
	_, err = pgx.ForEachRow(rows, []any{&id, &l.PrdID, &l.Title, &l.Section, &l.Changed}, func() error {
		link := l
		nodes[at[id]].Prd = &link
		return nil
	})
	return err
}

// ReadNodePrd returns the PRD text behind a task. ErrNotFound when it has no
// link or the actor cannot open the PRD.
func (s *Store) ReadNodePrd(ctx context.Context, actorID, nodeID uuid.UUID) (*PrdLinkText, error) {
	var t PrdLinkText
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		err := tx.QueryRow(ctx, `
			SELECT p.id, p.title, n.prd_section, `+prdLinkChanged+`,
			       COALESCE(COALESCE(latest.sections, p.sections)->>n.prd_section, ''),
			       CASE WHEN `+prdLinkChanged+` THEN COALESCE(seen.sections->>n.prd_section, '') END, c.last`+
			prdLinkFrom+` WHERE n.id = $1`, nodeID,
		).Scan(&t.PrdID, &t.Title, &t.Section, &t.Changed, &t.Text, &t.Before, &t.Revision)
		if errors.Is(err, pgx.ErrNoRows) {
			return ErrNotFound
		}
		return err
	})
	if err != nil {
		return nil, err
	}
	return &t, nil
}

// ListPrdTasks returns the tasks linked to a PRD that the actor can open.
func (s *Store) ListPrdTasks(ctx context.Context, actorID, prdID uuid.UUID) ([]PrdTask, error) {
	var out []PrdTask
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		if err := requirePage(ctx, tx, PagePrd, prdID, actorID, AccessView); err != nil {
			return err
		}
		rows, err := tx.Query(ctx, `
			SELECT n.id, n.project_id, n.title, n.status, n.prd_section, pr.title, COALESCE(u.username, ''), n.deadline, `+prdLinkChanged+
			prdLinkFrom+`
			JOIN insideout.projects pr ON pr.id = n.project_id
			LEFT JOIN insideout.users u ON u.id = n.owner_user_id
			WHERE n.prd_id = $1
			ORDER BY pr.title, n.created_at, n.position`, prdID)
		if err != nil {
			return err
		}
		out, err = pgx.CollectRows(rows, func(row pgx.CollectableRow) (t PrdTask, err error) {
			err = row.Scan(&t.ID, &t.ProjectID, &t.Title, &t.Status, &t.Section, &t.ProjectName, &t.OwnerName, &t.Deadline, &t.Changed)
			return t, err
		})
		return err
	})
	return out, err
}

// linkPrdTx links a task to a PRD section, or, with an empty section, to none;
// a nil section leaves the link alone.
// Without prdID it keeps the PRD the task is linked to, else takes the one its
// project was built from. Linking again marks the section's current text seen.
func linkPrdTx(ctx context.Context, tx pgx.Tx, nodeID uuid.UUID, prdID *uuid.UUID, section *string) error {
	if section == nil {
		return nil
	}
	if *section == "" {
		_, err := tx.Exec(ctx, `UPDATE insideout.roadmap_nodes SET prd_id = NULL, prd_section = NULL, prd_revision = NULL WHERE id = $1`, nodeID)
		return err
	}
	if !slices.Contains(PrdSectionKeys, *section) {
		return ErrPrdLink
	}
	// The PRD is read under the actor's rights: one they cannot open links nothing.
	tag, err := tx.Exec(ctx, `
		UPDATE insideout.roadmap_nodes n
		SET prd_id = p.id, prd_section = $3,
		    prd_revision = (SELECT max(revision) FROM insideout.prd_commits WHERE prd_id = p.id)
		FROM insideout.prds p, insideout.projects pr
		WHERE n.id = $1 AND pr.id = n.project_id AND p.workspace_id = pr.workspace_id
		  AND p.id = COALESCE($2, n.prd_id,
		      (SELECT id FROM insideout.prds WHERE project_id = n.project_id ORDER BY created_at DESC LIMIT 1))`,
		nodeID, prdID, *section)
	if err == nil && tag.RowsAffected() == 0 {
		return ErrPrdLink
	}
	return err
}
