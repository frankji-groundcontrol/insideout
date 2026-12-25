package store

import (
	"context"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

// ListConversationsForPrd returns actorID's own chats on the PRD, last used
// first. With words, only those holding every word in their name or in what was
// said, ignoring case; Match is then where the first word was last said.
func (s *Store) ListConversationsForPrd(ctx context.Context, actorID, prdID uuid.UUID, words []string) ([]AgentConversation, error) {
	return s.listConversations(ctx, actorID, onPrd(prdID), words)
}

// ListConversationsForProject is the same for the chats on a project's plan;
// ErrNotFound when the actor cannot open the project.
func (s *Store) ListConversationsForProject(ctx context.Context, actorID, projectID uuid.UUID, words []string) ([]AgentConversation, error) {
	if err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		_, err := projectWorkspace(ctx, tx, projectID)
		return err
	}); err != nil {
		return nil, err
	}
	return s.listConversations(ctx, actorID, onProject(projectID), words)
}

func (s *Store) listConversations(ctx context.Context, actorID uuid.UUID, on chatSubject, words []string) ([]AgentConversation, error) {
	if words == nil {
		words = []string{} // a nil slice binds as NULL
	}
	var out []AgentConversation
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		rows, err := tx.Query(ctx, `
			SELECT `+agentConversationColumns+`
			FROM insideout.agent_conversations
			WHERE `+on.column+` = $1 AND user_id = $2 AND NOT EXISTS (
				SELECT 1 FROM unnest($3::text[]) AS word
				WHERE strpos(lower(title), lower(word)) = 0 AND NOT EXISTS (
					SELECT 1 FROM insideout.agent_messages m
					WHERE m.conversation_id = agent_conversations.id AND m.role IN ('user', 'assistant')
					  AND strpos(lower(m.content), lower(word)) > 0))
			ORDER BY `+lastMessageAt+` DESC, created_at DESC`, on.id, actorID, words)
		if err != nil {
			return err
		}
		defer rows.Close()
		for rows.Next() {
			c, err := scanAgentConversation(rows)
			if err != nil {
				return err
			}
			out = append(out, *c)
		}
		if err := rows.Err(); err != nil || len(words) == 0 {
			return err
		}
		return addMatches(ctx, tx, out, words[0])
	})
	if err != nil {
		return nil, err
	}
	return out, nil
}

// addMatches sets Match to a line of text around word, from the newest message
// holding it.
func addMatches(ctx context.Context, tx pgx.Tx, chats []AgentConversation, word string) error {
	ids := make([]uuid.UUID, len(chats))
	at := make(map[uuid.UUID]int, len(chats))
	for i, c := range chats {
		ids[i], at[c.ID] = c.ID, i
	}
	rows, err := tx.Query(ctx, `
		SELECT DISTINCT ON (m.conversation_id) m.conversation_id,
			CASE WHEN p.at > 21 THEN '…' ELSE '' END || substr(l.line, greatest(p.at - 20, 1), 120)
		FROM insideout.agent_messages m
		CROSS JOIN LATERAL (SELECT btrim(regexp_replace(m.content, '\s+', ' ', 'g')) AS line) l
		CROSS JOIN LATERAL (SELECT strpos(lower(l.line), lower($2)) AS at) p
		WHERE m.conversation_id = ANY($1::uuid[]) AND m.role IN ('user', 'assistant') AND p.at > 0
		ORDER BY m.conversation_id, m.created_at DESC`, ids, word)
	if err != nil {
		return err
	}
	defer rows.Close()
	for rows.Next() {
		var id uuid.UUID
		var line string
		if err := rows.Scan(&id, &line); err != nil {
			return err
		}
		chats[at[id]].Match = line
	}
	return rows.Err()
}
