package store

import (
	"context"
	"fmt"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

// Who can open a page (docs/architecture/page-access.md). Every call here
// takes Manage on the page.

// ErrGranteeNotMember: a page is shared only inside its workspace.
var ErrGranteeNotMember = fmt.Errorf("%w: a page is shared with members of its workspace", ErrValidation)

// PageAccess is a page's own rule and everyone it names.
type PageAccess struct {
	// Restricted: the page does not follow its parent. Open: every member of
	// the workspace can view it.
	Restricted, Open bool
	People           []PagePerson
}

// PagePerson is one person who can open a page: their level, and why. Reason
// is workspace_owner, workspace_manager, project_owner, author, in_charge or
// grant; the source is the page that reason lies on.
type PagePerson struct {
	UserID      uuid.UUID
	Name        string
	Level       Access
	Reason      string
	SourceKind  *string
	SourceID    *uuid.UUID
	SourceTitle *string
	// Own is the grant on this very page, the one that can be changed here.
	Own *PageGrant
}

// PageGrant is a level given to a person on a page. Below: on the pages that
// follow it too.
type PageGrant struct {
	Level Access
	Below bool
}

// pageTables maps a kind to its table and its page_grants column.
var pageTables = map[PageKind][2]string{
	PageProject: {"projects", "project_id"},
	PagePrd:     {"prds", "prd_id"},
	PageTask:    {"roadmap_nodes", "node_id"},
}

// ReadPageAccess lists who can open a page, one entry a person under their
// strongest reason, highest level first.
func (s *Store) ReadPageAccess(ctx context.Context, actorID uuid.UUID, kind PageKind, id uuid.UUID) (*PageAccess, error) {
	out := &PageAccess{People: []PagePerson{}}
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		if err := requirePage(ctx, tx, kind, id, actorID, AccessManage); err != nil {
			return err
		}
		if err := tx.QueryRow(ctx, `SELECT restricted, insideout._page_open($2, id) FROM insideout.`+pageTables[kind][0]+` WHERE id = $1`,
			id, kind).Scan(&out.Restricted, &out.Open); err != nil {
			return err
		}
		rows, err := tx.Query(ctx, `SELECT user_id, name, level, below, reason, source_kind, source_id, source_title
			FROM insideout._page_people($1, $2)`, kind, id)
		if err != nil {
			return err
		}
		at := map[uuid.UUID]int{}
		var p PagePerson
		var below bool
		_, err = pgx.ForEachRow(rows, []any{&p.UserID, &p.Name, &p.Level, &below, &p.Reason, &p.SourceKind, &p.SourceID, &p.SourceTitle}, func() error {
			i, seen := at[p.UserID]
			if !seen {
				i = len(out.People)
				at[p.UserID], out.People = i, append(out.People, p)
			}
			if p.Reason == "grant" && *p.SourceID == id {
				out.People[i].Own = &PageGrant{Level: p.Level, Below: below}
			}
			return nil
		})
		return err
	})
	if err != nil {
		return nil, err
	}
	return out, nil
}

// SetPageRestricted makes a page stop following its parent, or follow it
// again. The people the parent let in by name are named on the page first, so
// only "everyone in the workspace" falls away.
func (s *Store) SetPageRestricted(ctx context.Context, actorID uuid.UUID, kind PageKind, id uuid.UUID, restricted bool) error {
	return s.changePageAccess(ctx, actorID, kind, id, func(tx pgx.Tx, workspaceID uuid.UUID) error {
		table := pageTables[kind][0]
		if restricted {
			if err := nameFollowers(ctx, tx, actorID, workspaceID, kind, id); err != nil {
				return err
			}
		}
		_, err := tx.Exec(ctx, `UPDATE insideout.`+table+` SET restricted = $2 WHERE id = $1`, id, restricted)
		return err
	})
}

// nameFollowers names on the page itself the people its parent lets in by name.
func nameFollowers(ctx context.Context, tx pgx.Tx, actorID, workspaceID uuid.UUID, kind PageKind, id uuid.UUID) error {
	column := pageTables[kind][1]
	_, err := tx.Exec(ctx, `
		INSERT INTO insideout.page_grants (workspace_id, `+column+`, user_id, level, created_by)
		SELECT $1, $2, user_id, max(level), $3 FROM insideout._page_people($4, $2)
		WHERE reason = 'grant' AND source_id <> $2 GROUP BY user_id
		ON CONFLICT (`+column+`, user_id) DO UPDATE
		SET level = GREATEST(page_grants.level, EXCLUDED.level), below = page_grants.below OR EXCLUDED.level > page_grants.level`,
		workspaceID, id, actorID, kind)
	return err
}

// SharePage gives userID a level on the page, in place of the one they had
// from it. When noticeID is given, the grant only succeeds if that
// access_asked notice to actorID is still open (locked FOR UPDATE so a
// concurrent refusal cannot race ahead and get silently overridden).
func (s *Store) SharePage(ctx context.Context, actorID uuid.UUID, kind PageKind, id, userID uuid.UUID, g PageGrant, noticeID ...uuid.UUID) error {
	if g.Level < AccessView || g.Level > AccessManage {
		return ErrValidation
	}
	return s.changePageAccess(ctx, actorID, kind, id, func(tx pgx.Tx, workspaceID uuid.UUID) error {
		if _, err := requireMember(ctx, tx, workspaceID, userID); err != nil {
			return ErrGranteeNotMember
		}
		column := pageTables[kind][1]
		if len(noticeID) > 0 && noticeID[0] != uuid.Nil {
			var openID uuid.UUID
			err := tx.QueryRow(ctx, `
				SELECT id FROM insideout.notices
				WHERE id = $1 AND kind = 'access_asked' AND closed_at IS NULL
				  AND user_id = $2 AND sender_id = $3 AND `+column+` = $4
				FOR UPDATE`, noticeID[0], actorID, userID, id).Scan(&openID)
			if err != nil {
				if err == pgx.ErrNoRows {
					return ErrNoticeChanged
				}
				return err
			}
		}
		_, err := tx.Exec(ctx, `
			INSERT INTO insideout.page_grants (workspace_id, `+column+`, user_id, level, below, created_by)
			VALUES ($1, $2, $3, $4, $5, $6)
			ON CONFLICT (`+column+`, user_id) DO UPDATE SET level = EXCLUDED.level, below = EXCLUDED.below`,
			workspaceID, id, userID, int(g.Level), g.Below, actorID)
		return err
	})
}

// UnsharePage takes back what the page itself gives userID; what a parent or a
// role gives them stays. ErrNotFound when it gives them nothing.
func (s *Store) UnsharePage(ctx context.Context, actorID uuid.UUID, kind PageKind, id, userID uuid.UUID) error {
	return s.changePageAccess(ctx, actorID, kind, id, func(tx pgx.Tx, _ uuid.UUID) error {
		tag, err := tx.Exec(ctx, `DELETE FROM insideout.page_grants WHERE `+pageTables[kind][1]+` = $1 AND user_id = $2`, id, userID)
		if err == nil && tag.RowsAffected() == 0 {
			return ErrNotFound
		}
		return err
	})
}

// changePageAccess runs a change for a manager of the page, then tells open
// roadmap views of the project to read again: what they may show has changed.
func (s *Store) changePageAccess(ctx context.Context, actorID uuid.UUID, kind PageKind, id uuid.UUID, change func(pgx.Tx, uuid.UUID) error) error {
	var projectID *uuid.UUID
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		if err := requirePage(ctx, tx, kind, id, actorID, AccessManage); err != nil {
			return err
		}
		read := map[PageKind]string{
			PageProject: `SELECT workspace_id, id FROM insideout.projects WHERE id = $1`,
			PagePrd:     `SELECT workspace_id, NULL::uuid FROM insideout.prds WHERE id = $1`,
			PageTask:    `SELECT insideout._project_workspace(project_id), project_id FROM insideout.roadmap_nodes WHERE id = $1`,
		}
		var workspaceID uuid.UUID
		if err := tx.QueryRow(ctx, read[kind], id).Scan(&workspaceID, &projectID); err != nil {
			return err
		}
		return change(tx, workspaceID)
	})
	if err == nil && projectID != nil {
		s.noteRoadmapChange(*projectID)
	}
	return err
}
