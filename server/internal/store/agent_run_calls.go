package store

import (
	"context"
	"errors"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

// ContinueAIRun finds the message the browser coach is still answering, so a
// follow-up model call is charged to it and not as a new message. ErrNotFound
// means none is open; ErrConflict means it has used its maxCalls model calls.
func (s *Store) ContinueAIRun(ctx context.Context, actorID, conversationID uuid.UUID, maxCalls int) (uuid.UUID, error) {
	return s.spareAIRun(ctx, actorID, conversationID, "browser", maxCalls, true)
}

// SummaryAIRun finds the last message sent, open or not, for a model call that
// makes notes of the conversation. The errors are ContinueAIRun's, and the
// summary calls are counted apart from the message's own.
func (s *Store) SummaryAIRun(ctx context.Context, actorID, conversationID uuid.UUID, maxCalls int) (uuid.UUID, error) {
	return s.spareAIRun(ctx, actorID, conversationID, "summary", maxCalls, false)
}

// spareAIRun counts a run's events of one kind: "browser" and "browser_error_…".
func (s *Store) spareAIRun(ctx context.Context, actorID, conversationID uuid.UUID, kind string, maxCalls int, open bool) (uuid.UUID, error) {
	var runID uuid.UUID
	var calls int
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		return tx.QueryRow(ctx, `
			SELECT r.id, (SELECT count(*) FROM insideout.ai_run_events e WHERE e.run_id = r.id AND e.event_type LIKE $3 || '%')
			FROM insideout.ai_runs r
			WHERE r.conversation_id = $1 AND r.user_id = $2 AND (r.status = 'running' OR NOT $4)
			ORDER BY r.created_at DESC LIMIT 1`, conversationID, actorID, kind, open).Scan(&runID, &calls)
	})
	if errors.Is(err, pgx.ErrNoRows) {
		return uuid.Nil, ErrNotFound
	}
	if err != nil {
		return uuid.Nil, err
	}
	if calls >= maxCalls {
		return runID, ErrConflict
	}
	return runID, nil
}

// ReviewAIRun is SummaryAIRun for the calls of the PRD's reviewer.
func (s *Store) ReviewAIRun(ctx context.Context, actorID, conversationID uuid.UUID, maxCalls int) (uuid.UUID, error) {
	return s.spareAIRun(ctx, actorID, conversationID, "review", maxCalls, false)
}

// CheckAIRun is SummaryAIRun for the calls that compare a draft with what the person said.
func (s *Store) CheckAIRun(ctx context.Context, actorID, conversationID uuid.UUID, maxCalls int) (uuid.UUID, error) {
	return s.spareAIRun(ctx, actorID, conversationID, "check", maxCalls, false)
}

// WebAIRun is ContinueAIRun for the message's web searches.
func (s *Store) WebAIRun(ctx context.Context, actorID, conversationID uuid.UUID, maxCalls int) (uuid.UUID, error) {
	return s.spareAIRun(ctx, actorID, conversationID, "web", maxCalls, true)
}
