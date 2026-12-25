package store

import (
	"context"
	"errors"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

// ChatHistory is what the server coach replays of a conversation.
type ChatHistory struct {
	Summary string     // notes on everything up to Until; "" without any
	Until   *time.Time // nil without notes
	Words   []string   // what the person said up to Until, oldest first
	// Messages is the rest, oldest first: user turns and assistant replies that
	// have text or pictures. Tool results and rows that only carry a tool call are left out.
	Messages []AgentMessage
}

// GetChatHistory reads the history of a conversation the actor owns.
func (s *Store) GetChatHistory(ctx context.Context, actorID, conversationID uuid.UUID) (*ChatHistory, error) {
	h := &ChatHistory{}
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		if err := tx.QueryRow(ctx, `
			SELECT chat_summary, chat_summary_until FROM insideout.agent_conversations WHERE id = $1`,
			conversationID).Scan(&h.Summary, &h.Until); err != nil {
			return err
		}
		rows, err := tx.Query(ctx, `
			SELECT id, role, content, created_at, sources, `+messageImages+`
			FROM insideout.agent_messages
			WHERE conversation_id = $1 AND (content <> '' OR EXISTS (SELECT 1 FROM insideout.agent_images i WHERE i.message_id = agent_messages.id))
			  AND (role = 'user' OR (role = 'assistant' AND ($2::timestamptz IS NULL OR created_at > $2)))
			ORDER BY created_at`, conversationID, h.Until)
		if err != nil {
			return err
		}
		defer rows.Close()
		for rows.Next() {
			m := AgentMessage{ConversationID: conversationID}
			if err := rows.Scan(&m.ID, &m.Role, &m.Content, &m.CreatedAt, &m.Sources, &m.Images); err != nil {
				return err
			}
			if h.Until != nil && !m.CreatedAt.After(*h.Until) {
				h.Words = append(h.Words, m.Said())
			} else {
				h.Messages = append(h.Messages, m)
			}
		}
		return rows.Err()
	})
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, ErrNotFound
	}
	if err != nil {
		return nil, err
	}
	return h, nil
}

// SaveChatSummary replaces the notes made up to `from` with notes up to `until`.
// ErrConflict means others were saved meanwhile.
func (s *Store) SaveChatSummary(ctx context.Context, actorID, conversationID uuid.UUID, from *time.Time, until time.Time, summary string) error {
	return s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		tag, err := tx.Exec(ctx, `
			UPDATE insideout.agent_conversations SET chat_summary = $3, chat_summary_until = $4
			WHERE id = $1 AND user_id = $2 AND chat_summary_until IS NOT DISTINCT FROM $5::timestamptz`,
			conversationID, actorID, summary, until, from)
		if err == nil && tag.RowsAffected() == 0 {
			err = ErrConflict
		}
		return err
	})
}
