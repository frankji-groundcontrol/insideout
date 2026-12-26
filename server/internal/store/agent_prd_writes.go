package store

import (
	"context"
	"errors"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

// PrdWrite is one change the browser coach made to a section, as the chat shows it.
type PrdWrite struct {
	ID      uuid.UUID `json:"id"`
	Section string    `json:"section"`
	Undone  bool      `json:"undone"`
	Proof   []Proof   `json:"proof,omitempty"`
}

// Proof is what a plain line of the coach rests on.
type Proof struct {
	Line  string `json:"line"`
	Quote string `json:"quote"`
	From  string `json:"from"` // "you" is the person's own message; else "prd" or "page"
}

// DraftSection writes one section for the browser coach and records the change
// on the coach's last saved step. ErrConflict means the section no longer says
// `was`; ErrNotFound means the last saved step is not the coach's, so the person
// would never see the change. `proof` is kept for the person to look at.
// ErrPrdApproved: the change would end an approval, and endApproval does not say
// that the person knows.
func (s *Store) DraftSection(ctx context.Context, actorID, conversationID, prdID uuid.UUID, section, markdown, was string, proof []Proof, endApproval bool) (*Prd, error) {
	var prd *Prd
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		var err error
		prd, err = requirePrdEditor(ctx, tx, prdID, actorID)
		if err != nil {
			return err
		}
		if prd.Sections[section] != was {
			return ErrConflict
		}
		if markdown == was {
			return nil
		}
		if prd.Status == "approved" && !endApproval {
			return ErrPrdApproved
		}
		prd, err = updateSections(ctx, tx, actorID, prdID, nil, map[string]string{section: markdown}, &prd.UpdatedAt)
		if err != nil {
			return err
		}
		return recordPrdWrite(ctx, tx, conversationID, section, was, markdown, append([]Proof{}, proof...))
	})
	if err != nil {
		return nil, err
	}
	return prd, nil
}

// recordPrdWrite extends this turn's own change of the section when nobody
// touched the text in between, so one undo takes the whole turn back; otherwise
// it adds a record.
func recordPrdWrite(ctx context.Context, tx pgx.Tx, conversationID uuid.UUID, section, oldText, newText string, proof []Proof) error {
	var messageID uuid.UUID
	var role string
	err := tx.QueryRow(ctx, `
		SELECT id, role FROM insideout.agent_messages
		WHERE conversation_id = $1 AND step IS NOT NULL ORDER BY step DESC LIMIT 1`, conversationID).Scan(&messageID, &role)
	if errors.Is(err, pgx.ErrNoRows) || (err == nil && role != "assistant") {
		return ErrNotFound
	}
	if err != nil {
		return err
	}
	tag, err := tx.Exec(ctx, `
		UPDATE insideout.agent_prd_writes SET new_text = $4, proof = proof || $5
		WHERE id = (
			SELECT w.id FROM insideout.agent_prd_writes w
			JOIN insideout.agent_messages m ON m.id = w.message_id
			WHERE w.conversation_id = $1 AND w.section = $2 AND w.new_text = $3 AND NOT w.undone
			  AND m.step > COALESCE((SELECT max(u.step) FROM insideout.agent_messages u
			                         WHERE u.conversation_id = $1 AND u.role = 'user'), -1)
			ORDER BY w.created_at DESC LIMIT 1)`,
		conversationID, section, oldText, newText, proof)
	if err != nil || tag.RowsAffected() > 0 {
		return err
	}
	_, err = tx.Exec(ctx, `
		INSERT INTO insideout.agent_prd_writes (conversation_id, message_id, section, old_text, new_text, proof)
		VALUES ($1, $2, $3, $4, $5, $6)`, conversationID, messageID, section, oldText, newText, proof)
	return err
}

// UndoPrdWrite puts back the text a recorded change replaced. ErrSectionChanged
// means the section was edited since; a change already undone is left as it is.
func (s *Store) UndoPrdWrite(ctx context.Context, actorID, conversationID, writeID uuid.UUID) (*Prd, error) {
	var prd *Prd
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		var prdID uuid.UUID
		var section, oldText, newText string
		var undone bool
		err := tx.QueryRow(ctx, `
			SELECT c.prd_id, w.section, w.old_text, w.new_text, w.undone
			FROM insideout.agent_prd_writes w
			JOIN insideout.agent_conversations c ON c.id = w.conversation_id
			WHERE w.id = $1 AND c.id = $2 AND c.user_id = $3
			FOR UPDATE OF w`, writeID, conversationID, actorID).Scan(&prdID, &section, &oldText, &newText, &undone)
		if errors.Is(err, pgx.ErrNoRows) {
			return ErrNotFound
		}
		if err != nil {
			return err
		}
		prd, err = requirePrdEditor(ctx, tx, prdID, actorID)
		if err != nil || undone {
			return err
		}
		if prd.Sections[section] != newText {
			return ErrSectionChanged
		}
		// Not updateSections: text older than the section cap must come back too.
		prd, err = writeSections(ctx, tx, prdID, nil, map[string]string{section: oldText}, &prd.UpdatedAt)
		if err != nil {
			return err
		}
		_, err = tx.Exec(ctx, `UPDATE insideout.agent_prd_writes SET undone = true WHERE id = $1`, writeID)
		return err
	})
	if err != nil {
		return nil, err
	}
	return prd, nil
}
