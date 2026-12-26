package store

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"maps"
	"slices"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

// PrdSectionKeys are the 8 fixed PRD sections per
// docs/plans/2026-07-20-go-rewrite/03-agents.md §2. Order matters for
// rendering; validity of a section key is checked against this list.
var PrdSectionKeys = []string{
	"background", "users", "goals", "nonGoals",
	"stories", "requirements", "constraints", "risks",
}

func emptySections() map[string]string {
	m := make(map[string]string, len(PrdSectionKeys))
	for _, k := range PrdSectionKeys {
		m[k] = ""
	}
	return m
}

// MaxSectionRunes caps one PRD section's text at write, in characters like every
// other text cap (a byte count would refuse 3,333 CJK characters). UpdateSections
// is the only writer of prds.sections, so this one check binds the human PATCH,
// the coach's update_prd_section tool and any writer added later (rv4-FR-F85).
// The agent prompts clip a section at the same number (agent.maxPromptSectionRunes
// is this constant), so the clip only ever bites a row stored before the cap
// existed.
const MaxSectionRunes = 10_000

// SectionTooLongError is the refusal of a write whose text for one section is
// over MaxSectionRunes. It is an ErrValidation, so a caller that maps only the
// class still answers 400; the api and the coach tool read Section to say which.
type SectionTooLongError struct{ Section string }

func (e *SectionTooLongError) Error() string {
	return fmt.Sprintf("section %s is too long (max %d characters)", e.Section, MaxSectionRunes)
}

func (e *SectionTooLongError) Is(target error) bool { return target == ErrValidation }

type Prd struct {
	ID              uuid.UUID
	WorkspaceID     uuid.UUID
	IdeaID          *uuid.UUID
	ProjectID       *uuid.UUID
	AuthorID        uuid.UUID
	Title           string
	Sections        map[string]string
	Status          string
	CurrentRevision int
	CreatedAt       time.Time
	UpdatedAt       time.Time
	// Restricted: the PRD does not follow its project (or the workspace).
	Restricted bool
	// ReviewNote is why it was rejected; empty again once it goes back to review.
	ReviewNote string
	// Access is the reading actor's level; the calls that answer a PRD set it.
	Access Access
}

const prdColumns = `id, workspace_id, idea_id, project_id, author_id, title, sections, status, current_revision, created_at, updated_at, restricted, review_note`

func scanPrd(row pgx.Row) (*Prd, error) {
	var p Prd
	err := row.Scan(&p.ID, &p.WorkspaceID, &p.IdeaID, &p.ProjectID, &p.AuthorID, &p.Title, &p.Sections, &p.Status, &p.CurrentRevision, &p.CreatedAt, &p.UpdatedAt, &p.Restricted, &p.ReviewNote)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, ErrNotFound
	}
	return &p, err
}

// insertPrd is used both by ConvertIdea (idea.go) and could be reused for
// a future "start a PRD without an idea" path; it must be called with an
// open transaction.
//
// sections is marshaled to JSON explicitly, bound as a Go string (not
// []byte), with an explicit ::jsonb cast — this pattern applies
// everywhere a Go map/struct is written to a jsonb column. Two separate
// pgx quirks under the simple query protocol (used for pgbouncer
// transaction-pooling connections, see internal/store/pool.go) force
// this: (1) pgx has no default encoder for arbitrary map types at all,
// erroring "cannot find encode plan"; (2) even for a pre-marshaled
// []byte, pgx's default encoding is bytea (hex-escaped), and casting
// that hex text as ::jsonb fails — Postgres tries to parse the escaped
// hex string itself as JSON. Only a Go string gets embedded as a plain,
// unescaped text literal, which ::jsonb can actually parse.
func insertPrd(ctx context.Context, tx pgx.Tx, workspaceID uuid.UUID, ideaID *uuid.UUID, authorID uuid.UUID, title string) (*Prd, error) {
	sectionsJSON, err := json.Marshal(emptySections())
	if err != nil {
		return nil, err
	}
	row := tx.QueryRow(ctx, `
		INSERT INTO insideout.prds (workspace_id, idea_id, author_id, title, sections)
		VALUES ($1, $2, $3, $4, $5::jsonb)
		RETURNING `+prdColumns,
		workspaceID, ideaID, authorID, title, string(sectionsJSON),
	)
	return scanPrd(row)
}

// GetPrdForMember returns the PRD only if viewerID is a member of its
// workspace.
func (s *Store) GetPrdForMember(ctx context.Context, prdID, viewerID uuid.UUID) (*Prd, error) {
	var prd *Prd
	err := s.withUserContext(ctx, viewerID, func(tx pgx.Tx) error {
		row := tx.QueryRow(ctx, `
			SELECT `+qualifyColumns("p", prdColumns)+`
			FROM insideout.prds p
			JOIN insideout.workspace_memberships m ON m.workspace_id = p.workspace_id AND m.user_id = $2
			WHERE p.id = $1`,
			prdID, viewerID,
		)
		var scanErr error
		if prd, scanErr = scanPrd(row); scanErr != nil {
			return scanErr
		}
		prd.Access, scanErr = pageLevel(ctx, tx, PagePrd, prdID, viewerID)
		return scanErr
	})
	if err != nil {
		return nil, err
	}
	return prd, nil
}

// UpdateSections takes Edit on the PRD. Only keys present in patch are
// changed; unknown keys are the caller's responsibility to validate
// against PrdSectionKeys before calling (kept here so store stays a
// thin, honest persistence layer).
//
// title is optional (nil leaves the stored title untouched via COALESCE).
// A section-only edit must never rewrite the title: resending a stale
// title on every section save is exactly how a concurrent title edit gets
// silently clobbered. Only a request that deliberately carries a title
// changes it.
//
// expectedUpdatedAt, when non-nil, is a compare-and-swap check against
// the PRD's current updated_at: if it doesn't match, ErrConflict is
// returned and nothing is written — this is how the coach's
// update_prd_section tool avoids silently clobbering a concurrent human
// edit (docs/plans/2026-07-21-prd-agent-harness/plan.md §5.4). Manual
// saves via the PATCH endpoint pass nil: no CAS, last-write-wins, which
// is what makes a human's direct edit always win over a stale coach
// write rather than the reverse.
//
// A section over MaxSectionRunes is refused whole with a *SectionTooLongError
// (an ErrValidation) before anything is written, whoever the caller is. Text
// identical to what the section already holds is exempt, so a row stored before
// the cap can still be saved around its long section.
func (s *Store) UpdateSections(ctx context.Context, actorID, prdID uuid.UUID, title *string, patch map[string]string, expectedUpdatedAt *time.Time) (*Prd, error) {
	var updated *Prd
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		var err error
		updated, err = updateSections(ctx, tx, actorID, prdID, title, patch, expectedUpdatedAt)
		return err
	})
	if err != nil {
		return nil, err
	}
	return updated, nil
}

// updateSections is UpdateSections inside an open transaction.
func updateSections(ctx context.Context, tx pgx.Tx, actorID, prdID uuid.UUID, title *string, patch map[string]string, expectedUpdatedAt *time.Time) (*Prd, error) {
	prd, err := requirePrdEditor(ctx, tx, prdID, actorID)
	if err != nil {
		return nil, err
	}
	if expectedUpdatedAt != nil && !prd.UpdatedAt.Equal(*expectedUpdatedAt) {
		return nil, ErrConflict
	}
	// Text the section already holds is not a write (rv4-FR-F127): the PRD page
	// sends every section back on each save, so a row stored before the cap (or
	// by the coach, before the cap bound it) stays savable around its long
	// section. Changing it to anything over the cap is refused like any write.
	// Sorted, so which section is named does not depend on map order.
	for _, k := range slices.Sorted(maps.Keys(patch)) {
		if v := patch[k]; v != prd.Sections[k] && utf8.RuneCountInString(v) > MaxSectionRunes {
			return nil, &SectionTooLongError{Section: k}
		}
	}

	return writeSections(ctx, tx, prdID, title, patch, expectedUpdatedAt)
}

// writeSections stores patch over the sections as they are now, not as the
// caller read them: another section saved in between stays. A change ends an
// approval in the same statement: nobody approved the new text.
func writeSections(ctx context.Context, tx pgx.Tx, prdID uuid.UUID, title *string, patch map[string]string, expectedUpdatedAt *time.Time) (*Prd, error) {
	if patch == nil {
		patch = map[string]string{} // nil would be JSON null
	}
	patchJSON, err := json.Marshal(patch)
	if err != nil {
		return nil, err
	}
	updated, err := scanPrd(tx.QueryRow(ctx, `
		UPDATE insideout.prds SET title = COALESCE($2, title), sections = sections || $3::jsonb,
			status = CASE WHEN status = 'approved' AND (COALESCE($2, title), sections || $3::jsonb) IS DISTINCT FROM (title, sections)
				THEN 'draft' ELSE status END
		WHERE id = $1 AND ($4::timestamptz IS NULL OR updated_at = $4)
		RETURNING `+prdColumns,
		prdID, title, string(patchJSON), expectedUpdatedAt,
	))
	if expectedUpdatedAt != nil && errors.Is(err, ErrNotFound) {
		return nil, ErrConflict // someone saved since the caller's read
	}
	if err != nil {
		return nil, err
	}
	err = tx.QueryRow(ctx, `SELECT insideout._page_level('prd', $1, insideout.current_user_id())`, prdID).Scan(&updated.Access)
	return updated, err
}

// requirePrdEditor returns the PRD row, not locked, if actorID has Edit on it;
// must run inside an open transaction.
func requirePrdEditor(ctx context.Context, tx pgx.Tx, prdID, actorID uuid.UUID) (*Prd, error) {
	prd, err := scanPrd(tx.QueryRow(ctx, `SELECT `+prdColumns+` FROM insideout.prds WHERE id = $1`, prdID))
	if err != nil {
		return nil, err
	}
	if prd.Access, err = pageLevel(ctx, tx, PagePrd, prdID, actorID); err != nil {
		return nil, err
	}
	if prd.Access < AccessEdit {
		return nil, ErrForbidden
	}
	return prd, nil
}

var prdTransitions = map[string][]string{
	"draft":     {"reviewing"},
	"reviewing": {"approved", "rejected", "draft"},
	"rejected":  {"draft"},
	"approved":  {"reviewing"},
}

// UpdateStatus enforces the PRD review lifecycle
// (draft->reviewing->approved/rejected, reviewing/rejected->draft,
// approved->reviewing) and its authorization split: the author submits,
// takes back and asks again; only a workspace admin approves or rejects
// (never the author acting alone).
// Either way the actor must still be a member (SEC-11).
//
// readAt, when non-nil, is the UpdatedAt of the PRD the actor decided about: a
// PRD changed since answers ErrPrdChanged. The CLI and MCP send none.
//
// reason, at most one, says why it is rejected. It stays on the PRD until the
// next request for review.
func (s *Store) UpdatePrdStatus(ctx context.Context, actorID, prdID uuid.UUID, newStatus string, readAt *time.Time, reason ...string) (*Prd, error) {
	var updated *Prd
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		row := tx.QueryRow(ctx, `SELECT `+prdColumns+` FROM insideout.prds WHERE id = $1`, prdID)
		prd, err := scanPrd(row)
		if err != nil {
			return err
		}

		allowed := false
		for _, next := range prdTransitions[prd.Status] {
			if next == newStatus {
				allowed = true
				break
			}
		}
		if !allowed {
			next := strings.Join(prdTransitions[prd.Status], " or ")
			if next == "" {
				next = "no other status"
			}
			return fmt.Errorf("%w: from %s you can go to %s", ErrInvalidTransition, prd.Status, next)
		}

		role, err := requireMember(ctx, tx, prd.WorkspaceID, actorID)
		if err != nil {
			return err
		}
		authorOnly := newStatus == "reviewing" || newStatus == "draft"
		if authorOnly {
			if prd.AuthorID != actorID {
				return ErrForbidden
			}
		} else if role != "admin" {
			return ErrForbidden
		}

		updatedRow := tx.QueryRow(ctx, `
			UPDATE insideout.prds SET status = $2,
				review_note = CASE $2 WHEN 'rejected' THEN $5 WHEN 'draft' THEN review_note ELSE '' END
			WHERE id = $1 AND status = $3 AND ($4::timestamptz IS NULL OR updated_at = $4)
			RETURNING `+prdColumns, prdID, newStatus, prd.Status, readAt, strings.Join(reason, ""),
		)
		var scanErr error
		if updated, scanErr = scanPrd(updatedRow); errors.Is(scanErr, ErrNotFound) && readAt != nil {
			return ErrPrdChanged
		} else if errors.Is(scanErr, ErrNotFound) {
			return ErrConflict // moved since the read: an approval of a PRD just taken back
		} else if scanErr != nil {
			return scanErr
		}
		updated.Access, scanErr = pageLevel(ctx, tx, PagePrd, prdID, actorID)
		return scanErr
	})
	if err != nil {
		return nil, err
	}
	return updated, nil
}
