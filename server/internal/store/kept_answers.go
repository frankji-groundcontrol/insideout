package store

import (
	"context"
	"errors"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

// KeptAnswer is what the first request with a key was answered. Status is 0
// while that request still runs, and Body nil when it was too long to keep.
type KeptAnswer struct {
	RequestHash string
	Status      int
	Body        *string
}

const (
	// keptAnswerRetention is how long a repeat still gets the first answer.
	keptAnswerRetention = 24 * time.Hour
	// abandonedClaim is after how long a claim without an answer belongs to a
	// process that died: well past the 25 s any request may run.
	abandonedClaim = time.Minute
)

// ClaimKey takes key for the caller's request and returns nil, or returns what
// an earlier request with the same key left. Of two at once only one gets nil.
func (s *Store) ClaimKey(ctx context.Context, actorID uuid.UUID, key, requestHash string) (*KeptAnswer, error) {
	var kept *KeptAnswer
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		tag, err := tx.Exec(ctx, `
			INSERT INTO insideout.kept_answers AS k (user_id, key, request_hash)
			VALUES ($1, $2, $3)
			ON CONFLICT (user_id, key) DO UPDATE
			SET request_hash = EXCLUDED.request_hash, status = NULL, body = NULL, created_at = now()
			WHERE k.created_at < now() - make_interval(secs => $4)
			   OR (k.status IS NULL AND k.request_hash = EXCLUDED.request_hash
			       AND k.created_at < now() - make_interval(secs => $5))`,
			actorID, key, requestHash, keptAnswerRetention.Seconds(), abandonedClaim.Seconds())
		if err != nil || tag.RowsAffected() == 1 {
			return err
		}
		kept = &KeptAnswer{RequestHash: requestHash}
		err = tx.QueryRow(ctx, `
			SELECT request_hash, COALESCE(status, 0), body FROM insideout.kept_answers
			WHERE user_id = $1 AND key = $2`, actorID, key,
		).Scan(&kept.RequestHash, &kept.Status, &kept.Body)
		if errors.Is(err, pgx.ErrNoRows) {
			return nil // given back this very moment: as good as still running
		}
		return err
	})
	if err != nil {
		return nil, err
	}
	return kept, nil
}

// KeepAnswer stores what the request that claimed key was answered.
func (s *Store) KeepAnswer(ctx context.Context, actorID uuid.UUID, key string, status int, body *string) error {
	return s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		_, err := tx.Exec(ctx, `
			UPDATE insideout.kept_answers SET status = $3, body = $4
			WHERE user_id = $1 AND key = $2`, actorID, key, status, body)
		return err
	})
}

// ReleaseKey gives key back after a request that wrote nothing.
func (s *Store) ReleaseKey(ctx context.Context, actorID uuid.UUID, key string) error {
	return s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		_, err := tx.Exec(ctx, `DELETE FROM insideout.kept_answers WHERE user_id = $1 AND key = $2`, actorID, key)
		return err
	})
}
