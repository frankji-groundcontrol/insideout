package store

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
)

// Bounds on what one conversation of the browser coach may keep. The 64 KiB
// per file is a CHECK on agent_files.
const (
	maxAgentSteps     = 2000
	maxAgentFiles     = 100
	maxAgentFileBytes = 1 << 20
)

// AgentStep is one saved message of the browser coach's agent. Role and Content
// are what the transcript shows; Payload is what the agent is restored from.
type AgentStep struct {
	Role    string
	Content string
	Payload json.RawMessage
}

// AgentState is what the browser coach starts from when a page opens.
type AgentState struct {
	Messages []json.RawMessage
	Files    map[string]string
}

// GetAgentState reads a conversation's saved agent messages, in order, and files.
func (s *Store) GetAgentState(ctx context.Context, actorID, conversationID uuid.UUID) (*AgentState, error) {
	st := &AgentState{Messages: []json.RawMessage{}, Files: map[string]string{}}
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		// One statement, so a save that lands in between cannot tear the pair.
		var messages, files []byte
		if err := tx.QueryRow(ctx, `
			SELECT COALESCE((SELECT jsonb_agg(payload ORDER BY step) FROM insideout.agent_messages
			                 WHERE conversation_id = $1 AND step IS NOT NULL), '[]'),
			       COALESCE((SELECT jsonb_object_agg(path, content) FROM insideout.agent_files
			                 WHERE conversation_id = $1), '{}')`, conversationID).Scan(&messages, &files); err != nil {
			return err
		}
		if err := json.Unmarshal(messages, &st.Messages); err != nil {
			return err
		}
		return json.Unmarshal(files, &st.Files)
	})
	if err != nil {
		return nil, err
	}
	return st, nil
}

// SaveAgentState appends steps after the first `after` saved ones and writes
// files (a nil content deletes), all or nothing. ErrConflict means another tab
// saved first; ErrValidation means a bound above was passed.
func (s *Store) SaveAgentState(ctx context.Context, actorID, conversationID uuid.UUID, after int, steps []AgentStep, files map[string]*string) error {
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		// The row lock makes the count below safe against a concurrent save.
		var saved int
		err := tx.QueryRow(ctx, `
			SELECT (SELECT count(*) FROM insideout.agent_messages m WHERE m.conversation_id = c.id AND m.step IS NOT NULL)
			FROM insideout.agent_conversations c
			WHERE c.id = $1 AND c.user_id = $2 FOR UPDATE`, conversationID, actorID).Scan(&saved)
		if errors.Is(err, pgx.ErrNoRows) {
			return ErrNotFound
		}
		if err != nil {
			return err
		}
		if saved != after {
			return ErrConflict
		}
		if saved+len(steps) > maxAgentSteps {
			return fmt.Errorf("%w: more than %d saved steps", ErrValidation, maxAgentSteps)
		}
		for i, m := range steps {
			// clock_timestamp, not the default now(): the transcript is ordered by
			// created_at, and now() is one value for the whole transaction.
			if _, err := tx.Exec(ctx, `
				INSERT INTO insideout.agent_messages (conversation_id, role, content, step, payload, created_at)
				VALUES ($1, $2, $3, $4, $5::jsonb, clock_timestamp())`,
				conversationID, m.Role, m.Content, after+i, jsonParam(m.Payload)); err != nil {
				return err
			}
		}
		return saveAgentFiles(ctx, tx, conversationID, files)
	})
	var pg *pgconn.PgError
	if errors.As(err, &pg) {
		switch pg.Code {
		case "23505": // the step was saved by a transaction this one did not see
			return ErrConflict
		case "23514", "22P05", "22021": // a CHECK, or a NUL character
			return fmt.Errorf("%w: %s", ErrValidation, pg.Message)
		}
	}
	return err
}

func saveAgentFiles(ctx context.Context, tx pgx.Tx, conversationID uuid.UUID, files map[string]*string) error {
	for path, content := range files {
		var err error
		if content == nil {
			_, err = tx.Exec(ctx, `DELETE FROM insideout.agent_files WHERE conversation_id = $1 AND path = $2`, conversationID, path)
		} else {
			_, err = tx.Exec(ctx, `
				INSERT INTO insideout.agent_files (conversation_id, path, content) VALUES ($1, $2, $3)
				ON CONFLICT (conversation_id, path) DO UPDATE SET content = EXCLUDED.content, updated_at = now()`,
				conversationID, path, *content)
		}
		if err != nil {
			return err
		}
	}
	var count, size int
	if err := tx.QueryRow(ctx, `
		SELECT count(*), COALESCE(sum(octet_length(content)), 0)
		FROM insideout.agent_files WHERE conversation_id = $1`, conversationID).Scan(&count, &size); err != nil {
		return err
	}
	if count > maxAgentFiles || size > maxAgentFileBytes {
		return fmt.Errorf("%w: at most %d files and %d bytes", ErrValidation, maxAgentFiles, maxAgentFileBytes)
	}
	return nil
}

// ContinueAIRun finds the message the browser coach is still answering, so a
// follow-up model call is charged to it and not as a new message. ErrNotFound
// means none is open; ErrConflict means it has used its maxCalls model calls.
func (s *Store) ContinueAIRun(ctx context.Context, actorID, conversationID uuid.UUID, maxCalls int) (uuid.UUID, error) {
	var runID uuid.UUID
	var calls int
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		return tx.QueryRow(ctx, `
			SELECT r.id, (SELECT count(*) FROM insideout.ai_run_events e WHERE e.run_id = r.id)
			FROM insideout.ai_runs r
			WHERE r.conversation_id = $1 AND r.user_id = $2 AND r.status = 'running'
			ORDER BY r.created_at DESC LIMIT 1`, conversationID, actorID).Scan(&runID, &calls)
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
