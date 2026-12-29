package store

import (
	"context"
	"errors"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"

	"github.com/frankji-groundcontrol/insideout/server/internal/roadmaptime"
)

// Messages to one person (docs/architecture/alerts.md). Triggers write the
// quiet ones; an urgent request is written here.

var (
	ErrUrgentOwn      = errors.New("you are in charge of this task yourself")
	ErrUrgentOpen     = errors.New("your urgent request for this task is still open")
	ErrUrgentFinished = errors.New("this task is finished")
	ErrUrgentLimit    = errors.New("five urgent requests a day is the limit")
	ErrNoticeChanged  = errors.New("this alert was updated meanwhile")
)

// UrgentPerDay is how many urgent requests one person sends in 24 hours,
// withdrawn ones included.
const UrgentPerDay = 5

// Notice is one open message, with the page it is about. Page is 'workspace'
// for one about the reader's place in a workspace, and PageID is nil when they
// are outside it now or it is gone. SenderName is empty for a deleted account.
type Notice struct {
	ID                 uuid.UUID
	Kind               string
	SenderID, UserID   uuid.UUID
	SenderName, ToName string
	Note               string
	Page               PageKind
	PageID             uuid.UUID
	Title              string
	ProjectID          *uuid.UUID // the task's
	ProjectName        string
	CreatedAt          time.Time
	ReadAt             *time.Time
	EventRev           int
	EventDetail        *FollowedDetail
	rawDetail          []byte
}

// NoticeReadItem is one explicit revision-checked notice acknowledgement.
type NoticeReadItem struct {
	ID       uuid.UUID
	EventRev int
}

// NoticeSnapshot is one authorized read of open alerts plus how many unread
// followed_update rows sit beyond the 50-row display cap.
type NoticeSnapshot struct {
	Notices              []Notice
	OverdueRead          *time.Time
	HiddenFollowedUnread int
}

// noticeQuery leaves out a message about a page the reader can no longer open,
// but for the answer "not now", which then has no title. Open urgent requests
// and direct quiet notices are always returned so followed_update traffic can
// never push them out; followed_update rows are capped at the newest 50.
// hidden_followed_unread is computed from the same visible snapshot before LIMIT.
const noticeQuery = `
	WITH visible AS (
		SELECT m.id, m.kind, m.sender_id, m.user_id, COALESCE(s.username, insideout._notice_sender(m.id), '') AS sender_name,
		       u.username AS to_name, m.note,
		       CASE WHEN m.workspace_title IS NOT NULL THEN 'workspace' WHEN m.node_id IS NOT NULL THEN 'task' WHEN m.prd_id IS NOT NULL THEN 'prd' ELSE 'project' END AS page_kind,
		       COALESCE(m.node_id, m.prd_id, m.project_id, m.workspace_id, '00000000-0000-0000-0000-000000000000') AS page_id,
		       COALESCE(n.title, d.title, p.title, m.workspace_title, '') AS title,
		       n.project_id, COALESCE(np.title, '') AS project_name,
		       m.created_at, m.read_at, m.event_rev, m.event_detail
		FROM insideout.notices m
		LEFT JOIN insideout.users s ON s.id = m.sender_id
		JOIN insideout.users u ON u.id = m.user_id
		LEFT JOIN insideout.roadmap_nodes n ON n.id = m.node_id
		LEFT JOIN insideout.projects np ON np.id = n.project_id
		LEFT JOIN insideout.prds d ON d.id = m.prd_id
		LEFT JOIN insideout.projects p ON p.id = m.project_id
		WHERE (m.user_id = $1 OR m.sender_id = $1) AND m.closed_at IS NULL
		  AND (m.workspace_title IS NOT NULL
		       OR s.id IS NOT NULL AND (m.kind = 'access_refused' OR COALESCE(n.title, d.title, p.title) IS NOT NULL))
		  AND ($2::uuid IS NULL OR m.id = $2)
	), direct AS (
		SELECT * FROM visible WHERE kind <> 'followed_update'
	), followed AS (
		SELECT * FROM visible WHERE kind = 'followed_update'
		ORDER BY read_at IS NOT NULL, created_at DESC, id
		LIMIT 50
	), hidden AS (
		SELECT GREATEST(
			(SELECT count(*) FROM visible WHERE kind = 'followed_update' AND read_at IS NULL)
			- (SELECT count(*) FROM followed WHERE read_at IS NULL),
			0
		)::int AS n
	)
	SELECT c.id, c.kind, c.sender_id, c.user_id, c.sender_name, c.to_name, c.note,
	       c.page_kind, c.page_id, c.title, c.project_id, c.project_name,
	       c.created_at, c.read_at, c.event_rev, c.event_detail, h.n
	FROM (
		SELECT * FROM direct
		UNION ALL
		SELECT * FROM followed
	) c CROSS JOIN hidden h
	ORDER BY c.read_at IS NOT NULL, c.created_at DESC, c.id`

func noticesTx(ctx context.Context, tx pgx.Tx, actorID uuid.UUID, id *uuid.UUID) ([]Notice, int, error) {
	rows, err := tx.Query(ctx, noticeQuery, actorID, id)
	if err != nil {
		return nil, 0, err
	}
	var hidden int
	list, err := pgx.CollectRows(rows, func(row pgx.CollectableRow) (Notice, error) {
		var n Notice
		err := row.Scan(&n.ID, &n.Kind, &n.SenderID, &n.UserID, &n.SenderName, &n.ToName, &n.Note,
			&n.Page, &n.PageID, &n.Title, &n.ProjectID, &n.ProjectName, &n.CreatedAt, &n.ReadAt, &n.EventRev, &n.rawDetail, &hidden)
		return n, err
	})
	if err != nil {
		return nil, 0, err
	}
	if err := resolveNoticeDetailsTx(ctx, tx, list); err != nil {
		return nil, 0, err
	}
	return list, hidden, nil
}

// ListNoticesSnapshot returns the actor's open messages, unread first, plus
// overdue_read_at and the exact count of unread followed_update rows beyond
// the 50-row cap computed from the same authorized snapshot.
func (s *Store) ListNoticesSnapshot(ctx context.Context, actorID uuid.UUID) (NoticeSnapshot, error) {
	var snap NoticeSnapshot
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		if err := tx.QueryRow(ctx, `SELECT overdue_read_at FROM insideout.users WHERE id = $1`, actorID).Scan(&snap.OverdueRead); err != nil {
			return err
		}
		var err error
		snap.Notices, snap.HiddenFollowedUnread, err = noticesTx(ctx, tx, actorID, nil)
		return err
	})
	return snap, err
}

// ListNotices returns the actor's open messages, unread first, the urgent
// requests they sent among them, and when they last read that work is late.
func (s *Store) ListNotices(ctx context.Context, actorID uuid.UUID) (out []Notice, overdueRead *time.Time, err error) {
	snap, err := s.ListNoticesSnapshot(ctx, actorID)
	return snap.Notices, snap.OverdueRead, err
}

// ReadNotice marks one message to the actor as read. When expectedRev is given,
// an alert whose event_rev moved ahead returns ErrNoticeChanged instead of
// silently acknowledging an unseen update.
func (s *Store) ReadNotice(ctx context.Context, actorID, id uuid.UUID, expectedRev ...int) error {
	return s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		if len(expectedRev) == 0 {
			tag, err := tx.Exec(ctx, `UPDATE insideout.notices SET read_at = COALESCE(read_at, now()) WHERE id = $1 AND user_id = $2`, id, actorID)
			if err == nil && tag.RowsAffected() == 0 {
				return ErrNotFound
			}
			return err
		}
		tag, err := tx.Exec(ctx, `UPDATE insideout.notices SET read_at = COALESCE(read_at, now()) WHERE id = $1 AND user_id = $2 AND event_rev = $3`, id, actorID, expectedRev[0])
		if err != nil {
			return err
		}
		if tag.RowsAffected() == 0 {
			var exists bool
			if err := tx.QueryRow(ctx, `SELECT EXISTS (SELECT 1 FROM insideout.notices WHERE id = $1 AND user_id = $2 AND closed_at IS NULL)`, id, actorID).Scan(&exists); err != nil {
				return err
			}
			if exists {
				return ErrNoticeChanged
			}
			return ErrNotFound
		}
		return nil
	})
}

// ReadQuietNotices marks every message in the actor's bell as read; an urgent
// request is read one by one. Kept for internal store tests; HTTP uses
// ReadNoticesScoped for CAS-safe bounded acknowledgements.
func (s *Store) ReadQuietNotices(ctx context.Context, actorID uuid.UUID) error {
	return s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		_, err := tx.Exec(ctx, `UPDATE insideout.notices SET read_at = now() WHERE user_id = $1 AND kind <> 'urgent' AND read_at IS NULL`, actorID)
		return err
	})
}

// ReadNoticesScoped atomically marks only the specified open, visible, unread
// notices matching kind ("direct" or "followed_update") and event_rev.
// Direct excludes urgent and followed_update. Returns (applied, skipped).
func (s *Store) ReadNoticesScoped(ctx context.Context, actorID uuid.UUID, kind string, items []NoticeReadItem) (int, int, error) {
	if len(items) == 0 {
		return 0, 0, nil
	}
	ids := make([]uuid.UUID, len(items))
	revs := make([]int, len(items))
	for i, it := range items {
		ids[i], revs[i] = it.ID, it.EventRev
	}
	var applied int
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		kindCond := `m.kind = 'followed_update'`
		if kind == "direct" {
			kindCond = `m.kind NOT IN ('urgent', 'followed_update')`
		}
		tag, err := tx.Exec(ctx, `
			UPDATE insideout.notices m
			SET read_at = now()
			FROM unnest($2::uuid[], $3::int[]) AS t(id, rev)
			WHERE m.id = t.id
			  AND m.event_rev = t.rev
			  AND m.user_id = $1
			  AND m.closed_at IS NULL
			  AND m.read_at IS NULL
			  AND `+kindCond+`
			  AND (
			    m.workspace_title IS NOT NULL
			    OR (EXISTS (SELECT 1 FROM insideout.users s WHERE s.id = m.sender_id)
			        AND (m.kind = 'access_refused'
			             OR (m.node_id IS NOT NULL AND insideout._page_level('task', m.node_id, $1) >= 1)
			             OR (m.prd_id IS NOT NULL AND insideout._page_level('prd', m.prd_id, $1) >= 1)
			             OR (m.project_id IS NOT NULL AND (insideout._page_level('project', m.project_id, $1) >= 1 OR insideout._inside_project(m.project_id, $1)))))
			  )`, actorID, ids, revs)
		if err != nil {
			return err
		}
		applied = int(tag.RowsAffected())
		return nil
	})
	return applied, len(items) - applied, err
}

// ReadOverdue marks today's word on late work as read.
func (s *Store) ReadOverdue(ctx context.Context, actorID uuid.UUID) error {
	return s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		_, err := tx.Exec(ctx, `SELECT insideout._read_overdue()`)
		return err
	})
}

// AskUrgently puts a task before the person in charge of it, for anyone who
// can see it: one open request per task, UrgentPerDay a day.
func (s *Store) AskUrgently(ctx context.Context, actorID, nodeID uuid.UUID, reason string) (*Notice, error) {
	var out *Notice
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		if err := requirePage(ctx, tx, PageTask, nodeID, actorID, AccessView); err != nil {
			return err
		}
		// One at a time per sender, so two at once do not both pass the limit.
		if _, err := tx.Exec(ctx, `SELECT pg_advisory_xact_lock(hashtextextended('urgent ' || $1, 0))`, actorID.String()); err != nil {
			return err
		}
		var to *uuid.UUID
		var status string
		var open bool
		var today int
		if err := tx.QueryRow(ctx, `
			SELECT insideout._node_charge(n.id), n.status,
			       EXISTS (SELECT 1 FROM insideout.notices WHERE node_id = n.id AND sender_id = $2 AND kind = 'urgent' AND closed_at IS NULL),
			       (SELECT count(*) FROM insideout.notices WHERE sender_id = $2 AND kind = 'urgent' AND created_at > now() - interval '1 day')
			FROM insideout.roadmap_nodes n WHERE n.id = $1`, nodeID, actorID).Scan(&to, &status, &open, &today); err != nil {
			return err
		}
		switch {
		case roadmaptime.Finished(status):
			return ErrUrgentFinished
		case to == nil || *to == actorID:
			return ErrUrgentOwn
		case open:
			return ErrUrgentOpen
		case today >= UrgentPerDay:
			return ErrUrgentLimit
		}
		var id uuid.UUID
		if err := tx.QueryRow(ctx, `
			INSERT INTO insideout.notices (workspace_id, user_id, sender_id, kind, node_id, note)
			SELECT insideout._project_workspace(project_id), $2, $3, 'urgent', id, $4 FROM insideout.roadmap_nodes WHERE id = $1
			RETURNING id`, nodeID, to, actorID, reason).Scan(&id); err != nil {
			return err
		}
		sent, _, err := noticesTx(ctx, tx, actorID, &id)
		if err != nil {
			return err
		}
		if len(sent) != 1 {
			return ErrNotFound
		}
		out = &sent[0]
		return nil
	})
	return out, err
}

// WithdrawUrgent takes the actor's open urgent request for a task back.
func (s *Store) WithdrawUrgent(ctx context.Context, actorID, nodeID uuid.UUID) error {
	return s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		tag, err := tx.Exec(ctx, `UPDATE insideout.notices SET closed_at = now()
			WHERE node_id = $1 AND sender_id = $2 AND kind = 'urgent' AND closed_at IS NULL`, nodeID, actorID)
		if err == nil && tag.RowsAffected() == 0 {
			return ErrNotFound
		}
		return err
	})
}

// AskAccess asks whoever is in charge of a page to open it to the actor. It
// succeeds whether or not the page is there, so it gives nothing away.
func (s *Store) AskAccess(ctx context.Context, actorID uuid.UUID, kind PageKind, id uuid.UUID, note string) error {
	return s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		_, err := tx.Exec(ctx, `SELECT insideout._ask_access($1, $2, $3)`, string(kind), id, note)
		return err
	})
}

// AskedAccess returns the pages the actor asked for and has no answer about.
func (s *Store) AskedAccess(ctx context.Context, actorID uuid.UUID) (out []uuid.UUID, err error) {
	err = s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		rows, err := tx.Query(ctx, `SELECT insideout._asked_access()`)
		if err != nil {
			return err
		}
		out, err = pgx.CollectRows(rows, pgx.RowTo[uuid.UUID])
		return err
	})
	return out, err
}

// RefuseAccess answers a request for access made to the actor with "not now".
func (s *Store) RefuseAccess(ctx context.Context, actorID, id uuid.UUID) error {
	return s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		var done bool
		if err := tx.QueryRow(ctx, `SELECT insideout._refuse_access($1)`, id).Scan(&done); err != nil {
			return err
		}
		if !done {
			return ErrNotFound
		}
		return nil
	})
}
