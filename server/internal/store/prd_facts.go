package store

import (
	"context"
	"fmt"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

const maxFactsPerPrd = 200

// The kinds of PrdFact: the migration that made insideout.prd_facts says what
// each means.
const (
	FactSaid    = "said"
	FactUnknown = "unknown"
	FactGo      = "go"
	FactField   = "field"
)

// PrdFact is one thing the browser coach recorded about a PRD for one person.
type PrdFact struct {
	ID        uuid.UUID `json:"id"`
	Kind      string    `json:"kind"`
	Topic     string    `json:"topic"`
	Text      string    `json:"text"`
	Quote     string    `json:"quote"`
	CreatedAt time.Time `json:"createdAt"`
}

// PrdWords is what a quote about a PRD may come from.
type PrdWords struct {
	Messages []string // the person's own, from every chat they had about it
	Before   []string // what the coach had said just before each of them, "" at the start
	Title    string
	Sections map[string]string
	Coach    []string // text the browser coach put in the sections
}

// PrdWords reads them for one person.
func (s *Store) PrdWords(ctx context.Context, actorID, prdID uuid.UUID) (*PrdWords, error) {
	prd, err := s.GetPrdForMember(ctx, prdID, actorID)
	if err != nil {
		return nil, err
	}
	w := &PrdWords{Title: prd.Title, Sections: prd.Sections}
	err = s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		return tx.QueryRow(ctx, `
			SELECT COALESCE((SELECT array_agg(m.content ORDER BY m.created_at, m.id) FROM insideout.agent_messages m
			                 JOIN insideout.agent_conversations c ON c.id = m.conversation_id
			                 WHERE c.prd_id = $1 AND c.user_id = $2 AND m.role = 'user'), '{}'),
			       COALESCE((SELECT array_agg(COALESCE((
			                     SELECT b.content FROM insideout.agent_messages b
			                     WHERE b.conversation_id = m.conversation_id AND b.role = 'assistant' AND b.created_at < m.created_at AND b.content <> ''
			                     ORDER BY b.created_at DESC LIMIT 1), '') ORDER BY m.created_at, m.id) FROM insideout.agent_messages m
			                 JOIN insideout.agent_conversations c ON c.id = m.conversation_id
			                 WHERE c.prd_id = $1 AND c.user_id = $2 AND m.role = 'user'), '{}'),
			       COALESCE((SELECT array_agg(w.new_text) FROM insideout.agent_prd_writes w
			                 JOIN insideout.agent_conversations c ON c.id = w.conversation_id
			                 WHERE c.prd_id = $1), '{}')`, prdID, actorID).Scan(&w.Messages, &w.Before, &w.Coach)
	})
	return w, err
}

// AddPrdFact records a fact and removes what it settles: the fact it replaces,
// an earlier "unknown" on its topic, or an earlier choice of field.
func (s *Store) AddPrdFact(ctx context.Context, actorID, prdID, conversationID uuid.UUID, f PrdFact, replaces *uuid.UUID) error {
	return s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		if _, err := tx.Exec(ctx, `
			DELETE FROM insideout.prd_facts
			WHERE prd_id = $1 AND user_id = $2
			  AND (id = $3 OR (topic = $5 AND kind = 'unknown') OR ($4 IN ('field', 'go') AND kind = $4))`,
			prdID, actorID, replaces, f.Kind, f.Topic); err != nil {
			return err
		}
		tag, err := tx.Exec(ctx, `
			INSERT INTO insideout.prd_facts (prd_id, user_id, conversation_id, kind, topic, body, quote)
			SELECT $1, $2, $3, $4, $5, $6, $7
			WHERE (SELECT count(*) FROM insideout.prd_facts WHERE prd_id = $1 AND user_id = $2) < $8`,
			prdID, actorID, conversationID, f.Kind, f.Topic, f.Text, f.Quote, maxFactsPerPrd)
		if err == nil && tag.RowsAffected() == 0 {
			err = fmt.Errorf("%w: at most %d facts for one PRD", ErrValidation, maxFactsPerPrd)
		}
		return err
	})
}

// ListPrdFacts returns what the person told the coach about a PRD, oldest first.
func (s *Store) ListPrdFacts(ctx context.Context, actorID, prdID uuid.UUID) ([]PrdFact, error) {
	facts := []PrdFact{}
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		rows, err := tx.Query(ctx, `
			SELECT id, kind, topic, body, quote, created_at FROM insideout.prd_facts
			WHERE prd_id = $1 AND user_id = $2 ORDER BY created_at, id`, prdID, actorID)
		if err != nil {
			return err
		}
		facts, err = pgx.AppendRows(facts, rows, pgx.RowToStructByPos[PrdFact])
		return err
	})
	return facts, err
}
