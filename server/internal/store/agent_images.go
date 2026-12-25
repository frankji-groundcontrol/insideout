package store

import (
	"context"
	"errors"
	"fmt"
	"strings"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

// maxImageBytes is how much all pictures of one person may take, sent or not.
const maxImageBytes = 50 << 20

// AgentImage is a picture in a coach chat, without its bytes.
type AgentImage struct {
	ID     uuid.UUID `json:"id"`
	Width  int       `json:"width"`
	Height int       `json:"height"`
}

// messageImages lists the pictures of a row of agent_messages, in the order the
// person put them in.
const messageImages = `(SELECT jsonb_agg(jsonb_build_object('id', i.id, 'width', i.width, 'height', i.height)
		ORDER BY strpos(agent_messages.payload->>'images', i.id::text))
	FROM insideout.agent_images i WHERE i.message_id = agent_messages.id)`

// Said is what the person or the coach said, naming the pictures sent with it:
// for notes and quotes, which cannot hold them.
func (m AgentMessage) Said() string {
	if len(m.Images) == 0 {
		return m.Content
	}
	return strings.TrimSpace(fmt.Sprintf("%s [%d picture(s)]", m.Content, len(m.Images)))
}

// InsertAgentImage stores a JPEG for a message that is not sent yet.
// ErrPictureQuota means the person's pictures would pass maxImageBytes.
func (s *Store) InsertAgentImage(ctx context.Context, actorID, conversationID uuid.UUID, jpeg []byte, width, height int) (*AgentImage, error) {
	img := &AgentImage{Width: width, Height: height}
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		// Held to the end, so two uploads cannot both take the last free space.
		if _, err := tx.Exec(ctx, `SELECT pg_advisory_xact_lock(hashtext($1))`, "agent_images:"+actorID.String()); err != nil {
			return err
		}
		var used int
		if err := tx.QueryRow(ctx, `
			SELECT COALESCE(sum(octet_length(i.data)), 0)
			FROM insideout.agent_images i JOIN insideout.agent_conversations c ON c.id = i.conversation_id
			WHERE c.user_id = $1`, actorID).Scan(&used); err != nil {
			return err
		}
		if used+len(jpeg) > maxImageBytes {
			return ErrPictureQuota
		}
		err := tx.QueryRow(ctx, `
			INSERT INTO insideout.agent_images (conversation_id, data, width, height)
			SELECT id, $3::bytea, $4::int, $5::int FROM insideout.agent_conversations WHERE id = $1 AND user_id = $2
			RETURNING id`, conversationID, actorID, jpeg, width, height).Scan(&img.ID)
		if errors.Is(err, pgx.ErrNoRows) {
			return ErrNotFound
		}
		return err
	})
	if err != nil {
		return nil, err
	}
	return img, nil
}

// GetAgentImages reads the bytes of those of ids that are in the actor's
// conversation; the others are missing from the result.
func (s *Store) GetAgentImages(ctx context.Context, actorID, conversationID uuid.UUID, ids []uuid.UUID) (map[uuid.UUID][]byte, error) {
	out := make(map[uuid.UUID][]byte, len(ids))
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		rows, err := tx.Query(ctx, `
			SELECT id, data FROM insideout.agent_images
			WHERE conversation_id = $1 AND id = ANY($2::uuid[])`, conversationID, ids)
		if err != nil {
			return err
		}
		defer rows.Close()
		for rows.Next() {
			var id uuid.UUID
			var data []byte
			if err := rows.Scan(&id, &data); err != nil {
				return err
			}
			out[id] = data
		}
		return rows.Err()
	})
	if err != nil {
		return nil, err
	}
	return out, nil
}

// attachImages ties uploaded pictures to the message they were sent with.
// ErrPictureGone means one is not in this conversation, expired, or was sent before.
func attachImages(ctx context.Context, tx pgx.Tx, conversationID, messageID uuid.UUID, ids []uuid.UUID) error {
	if len(ids) == 0 {
		return nil
	}
	tag, err := tx.Exec(ctx, `
		UPDATE insideout.agent_images SET message_id = $1
		WHERE conversation_id = $2 AND message_id IS NULL AND id = ANY($3::uuid[])`, messageID, conversationID, ids)
	if err == nil && tag.RowsAffected() != int64(len(ids)) {
		err = ErrPictureGone
	}
	return err
}
