package store

import (
	"context"
	"encoding/json"
	"errors"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

// ReviewFinding is one thing the reviewer found wrong or missing in a PRD.
type ReviewFinding struct {
	ID         string `json:"id"`
	Section    string `json:"section"`
	Severity   string `json:"severity"` // blocking | major | minor
	Quote      string `json:"quote,omitempty"`
	Issue      string `json:"issue"`
	Suggestion string `json:"suggestion,omitempty"`
	Status     string `json:"status"` // open | fixing | kept
}

// PrdReview is one finished review.
type PrdReview struct {
	ID        uuid.UUID       `json:"id"`
	Findings  []ReviewFinding `json:"findings"`
	CreatedAt time.Time       `json:"createdAt"`
}

// StartPrdReview opens a review, unless the person had perDay of them in the
// last day: then ErrConflict.
func (s *Store) StartPrdReview(ctx context.Context, actorID, prdID, conversationID uuid.UUID, perDay int) error {
	return s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		if _, err := tx.Exec(ctx, `SELECT pg_advisory_xact_lock(hashtextextended('review' || $1::text, 0))`, actorID.String()); err != nil {
			return err
		}
		tag, err := tx.Exec(ctx, `
			INSERT INTO insideout.prd_reviews (prd_id, user_id, conversation_id)
			SELECT $1, $2, $3
			WHERE (SELECT count(*) FROM insideout.prd_reviews
			       WHERE user_id = $2 AND created_at > now() - interval '1 day') < $4`, prdID, actorID, conversationID, perDay)
		if err == nil && tag.RowsAffected() == 0 {
			err = ErrConflict
		}
		return err
	})
}

// FinishPrdReview stores the findings of the review last opened in this chat.
// ErrNotFound means none is waiting for them.
func (s *Store) FinishPrdReview(ctx context.Context, actorID, conversationID uuid.UUID, findings []ReviewFinding) error {
	raw, err := json.Marshal(findings)
	if err != nil {
		return err
	}
	return s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		tag, err := tx.Exec(ctx, `
			UPDATE insideout.prd_reviews SET findings = $3::jsonb
			WHERE findings IS NULL AND id = (
				SELECT id FROM insideout.prd_reviews
				WHERE conversation_id = $1 AND user_id = $2 ORDER BY created_at DESC LIMIT 1)`,
			conversationID, actorID, jsonParam(raw))
		if err == nil && tag.RowsAffected() == 0 {
			err = ErrNotFound
		}
		return err
	})
}

const latestReview = `
	SELECT id, findings, created_at FROM insideout.prd_reviews
	WHERE prd_id = $1 AND user_id = $2 AND findings IS NOT NULL
	ORDER BY created_at DESC LIMIT 1`

// LatestPrdReview returns the person's last finished review of a PRD, or nil.
func (s *Store) LatestPrdReview(ctx context.Context, actorID, prdID uuid.UUID) (*PrdReview, error) {
	var r *PrdReview
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		var err error
		r, err = scanReview(tx.QueryRow(ctx, latestReview, prdID, actorID))
		return err
	})
	if errors.Is(err, ErrNotFound) {
		return nil, nil
	}
	return r, err
}

func scanReview(row pgx.Row) (*PrdReview, error) {
	r := &PrdReview{}
	var raw []byte
	err := row.Scan(&r.ID, &raw, &r.CreatedAt)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, ErrNotFound
	}
	if err != nil {
		return nil, err
	}
	return r, json.Unmarshal(raw, &r.Findings)
}

// AnswerPrdFinding records what the person decided about one finding of the
// last review: "fixing" or "kept".
func (s *Store) AnswerPrdFinding(ctx context.Context, actorID, prdID uuid.UUID, findingID, status string) error {
	return s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		r, err := scanReview(tx.QueryRow(ctx, latestReview+` FOR UPDATE`, prdID, actorID))
		if err != nil {
			return err
		}
		found := false
		for i := range r.Findings {
			if r.Findings[i].ID == findingID {
				r.Findings[i].Status, found = status, true
			}
		}
		if !found {
			return ErrNotFound
		}
		raw, err := json.Marshal(r.Findings)
		if err != nil {
			return err
		}
		_, err = tx.Exec(ctx, `UPDATE insideout.prd_reviews SET findings = $2::jsonb WHERE id = $1`, r.ID, jsonParam(raw))
		return err
	})
}
