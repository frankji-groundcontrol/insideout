package store

import (
	"context"
	"encoding/json"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

// MessageSource is another PRD the coach read for a reply, with the title it
// had then.
type MessageSource struct {
	ID    uuid.UUID `json:"id"`
	Title string    `json:"title"`
}

// AddReplySource records src, once however often it is read, on the step the
// browser coach saved last. ErrNotFound means that step is not the coach's: a
// read must belong to a reply, or the person would never see it.
func (s *Store) AddReplySource(ctx context.Context, actorID, conversationID uuid.UUID, src MessageSource) error {
	b, err := json.Marshal([]MessageSource{src})
	if err != nil {
		return err
	}
	return s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		tag, err := tx.Exec(ctx, `
			UPDATE insideout.agent_messages
			SET sources = CASE WHEN sources @> $2::jsonb THEN sources
			                   ELSE COALESCE(sources, '[]'::jsonb) || $2::jsonb END
			WHERE role = 'assistant' AND id = (
				SELECT id FROM insideout.agent_messages
				WHERE conversation_id = $1 AND step IS NOT NULL ORDER BY step DESC LIMIT 1)`,
			conversationID, string(b))
		if err != nil {
			return err
		}
		if tag.RowsAffected() == 0 {
			return ErrNotFound
		}
		return nil
	})
}
