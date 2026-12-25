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
	Images  []uuid.UUID // uploaded before, sent with this message
}

// AgentState is what the browser coach starts from when a page opens.
type AgentState struct {
	Messages []json.RawMessage
	Files    map[string]string
	Sources  map[int][]MessageSource // the other PRDs read, by message
	// Summary stands in for the first SummarySteps messages; "" and 0 without one.
	Summary      string
	SummarySteps int
}

// GetAgentState reads a conversation's saved agent messages, in order, with
// their sources, its files and its summary.
func (s *Store) GetAgentState(ctx context.Context, actorID, conversationID uuid.UUID) (*AgentState, error) {
	st := &AgentState{Messages: []json.RawMessage{}, Files: map[string]string{}}
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		// One statement, so a save that lands in between cannot tear the pair.
		var messages, files, sources []byte
		if err := tx.QueryRow(ctx, `
			SELECT COALESCE((SELECT jsonb_agg(payload ORDER BY step) FROM insideout.agent_messages
			                 WHERE conversation_id = $1 AND step IS NOT NULL), '[]'),
			       COALESCE((SELECT jsonb_object_agg(path, content) FROM insideout.agent_files
			                 WHERE conversation_id = $1), '{}'),
			       COALESCE((SELECT jsonb_object_agg(step, sources) FROM insideout.agent_messages
			                 WHERE conversation_id = $1 AND step IS NOT NULL AND sources IS NOT NULL), '{}'),
			       c.summary, c.summary_steps
			FROM insideout.agent_conversations c WHERE c.id = $1`, conversationID,
		).Scan(&messages, &files, &sources, &st.Summary, &st.SummarySteps); err != nil {
			return err
		}
		if err := json.Unmarshal(sources, &st.Sources); err != nil {
			return err
		}
		if err := json.Unmarshal(messages, &st.Messages); err != nil {
			return err
		}
		return json.Unmarshal(files, &st.Files)
	})
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, ErrNotFound
	}
	if err != nil {
		return nil, err
	}
	return st, nil
}

// SaveAgentSummary replaces the notes on the first `from` messages with notes on
// the first `steps`. ErrConflict means another summary was saved meanwhile, or
// that fewer messages are saved.
func (s *Store) SaveAgentSummary(ctx context.Context, actorID, conversationID uuid.UUID, from, steps int, summary string) error {
	return s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		tag, err := tx.Exec(ctx, `
			UPDATE insideout.agent_conversations SET summary = $3, summary_steps = $4
			WHERE id = $1 AND user_id = $2 AND summary_steps = $5
			  AND $4 <= (SELECT count(*) FROM insideout.agent_messages WHERE conversation_id = $1 AND step IS NOT NULL)`,
			conversationID, actorID, summary, steps, from)
		if err == nil && tag.RowsAffected() == 0 {
			err = ErrConflict
		}
		return err
	})
}

// SaveAgentState appends steps after the first `after` saved ones and writes
// files (a nil content deletes), all or nothing. ErrConflict means another tab
// saved first; ErrChatFull and ErrValidation mean a bound above was passed;
// ErrPictureGone means a picture named by a step cannot be sent.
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
		// An empty save asks whether there is room for a message.
		if saved+max(1, len(steps)) > maxAgentSteps {
			return ErrChatFull
		}
		for i, m := range steps {
			// clock_timestamp, not the default now(): the transcript is ordered by
			// created_at, and now() is one value for the whole transaction.
			var id uuid.UUID
			if err := tx.QueryRow(ctx, `
				INSERT INTO insideout.agent_messages (conversation_id, role, content, step, payload, created_at)
				VALUES ($1, $2, $3, $4, $5::jsonb, clock_timestamp())
				RETURNING id`,
				conversationID, m.Role, m.Content, after+i, jsonParam(m.Payload)).Scan(&id); err != nil {
				return err
			}
			if err := attachImages(ctx, tx, conversationID, id, m.Images); err != nil {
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
