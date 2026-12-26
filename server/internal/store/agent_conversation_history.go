package store

import (
	"context"
	"errors"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

// NewConversationForPrd starts another chat on the PRD. A current chat nobody
// wrote in yet is handed back instead, in the new locale.
func (s *Store) NewConversationForPrd(ctx context.Context, actorID, prdID uuid.UUID, locale string) (*AgentConversation, error) {
	return s.newConversation(ctx, actorID, onPrd(prdID), locale, func(tx pgx.Tx) (uuid.UUID, error) {
		prd, err := lockPrdConversations(ctx, tx, prdID, actorID)
		if err != nil {
			return uuid.Nil, err
		}
		return prd.WorkspaceID, nil
	})
}

// NewConversationForProject is the same on a project's plan, for anyone who can
// open the project: what the coach suggests lands under that person's rights.
func (s *Store) NewConversationForProject(ctx context.Context, actorID, projectID uuid.UUID, locale string) (*AgentConversation, error) {
	return s.newConversation(ctx, actorID, onProject(projectID), locale, func(tx pgx.Tx) (uuid.UUID, error) {
		wsID, err := projectWorkspace(ctx, tx, projectID)
		if err != nil {
			return wsID, err
		}
		return wsID, lockConversations(ctx, tx, onProject(projectID), actorID)
	})
}

// newConversation runs admit first, which checks the actor, holds the lock and
// answers the workspace.
func (s *Store) newConversation(ctx context.Context, actorID uuid.UUID, on chatSubject, locale string, admit func(tx pgx.Tx) (uuid.UUID, error)) (*AgentConversation, error) {
	var conv *AgentConversation
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		wsID, err := admit(tx)
		if err != nil {
			return err
		}
		current, err := latestConversation(ctx, tx, on, actorID)
		if err == nil {
			conv, err = scanAgentConversation(tx.QueryRow(ctx, `
				UPDATE insideout.agent_conversations SET locale = $2
				WHERE id = $1 AND status = 'active'
				  AND NOT EXISTS (SELECT 1 FROM insideout.agent_messages m WHERE m.conversation_id = $1)
				RETURNING `+agentConversationColumns, current.ID, NormalizeLocale(locale)))
		}
		if errors.Is(err, ErrNotFound) {
			conv, err = insertAgentConversation(ctx, tx, wsID, actorID, on, locale)
		}
		return err
	})
	if err != nil {
		return nil, err
	}
	return conv, nil
}

// RenameConversation sets the person's own name for a chat; "" goes back to the
// automatic one.
func (s *Store) RenameConversation(ctx context.Context, actorID, conversationID uuid.UUID, title string) (*AgentConversation, error) {
	var conv *AgentConversation
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		var err error
		conv, err = scanAgentConversation(tx.QueryRow(ctx, `
			UPDATE insideout.agent_conversations SET title = $3
			WHERE id = $1 AND user_id = $2
			RETURNING `+agentConversationColumns, conversationID, actorID, title))
		return err
	})
	if err != nil {
		return nil, err
	}
	return conv, nil
}

// DeleteConversation removes a chat with its messages, files and write records,
// and its text from ai_runs. The run rows stay: the daily limit counts them.
func (s *Store) DeleteConversation(ctx context.Context, actorID, conversationID uuid.UUID) error {
	return s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		// The lock comes first: a run that is just starting must reference this
		// row, so it is either blanked below or refused.
		var id uuid.UUID
		err := tx.QueryRow(ctx, `
			SELECT id FROM insideout.agent_conversations WHERE id = $1 AND user_id = $2 FOR UPDATE`,
			conversationID, actorID).Scan(&id)
		if errors.Is(err, pgx.ErrNoRows) {
			return ErrNotFound
		}
		if err != nil {
			return err
		}
		if _, err := tx.Exec(ctx, `
			UPDATE insideout.ai_runs
			SET prompt = '', response = NULL, error_message = NULL,
			    status = CASE WHEN status IN ('pending', 'running') THEN 'failed' ELSE status END
			WHERE conversation_id = $1`, id); err != nil {
			return err
		}
		_, err = tx.Exec(ctx, `DELETE FROM insideout.agent_conversations WHERE id = $1`, id)
		return err
	})
}

// CoachLocale is the language actorID coaches the PRD in: that of their current
// chat on it, else of their latest chat on any PRD, else zh.
func (s *Store) CoachLocale(ctx context.Context, actorID, prdID uuid.UUID) (string, error) {
	locale := LocaleZH
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		err := tx.QueryRow(ctx, `
			SELECT locale FROM insideout.agent_conversations
			WHERE user_id = $1
			ORDER BY (prd_id = $2) IS TRUE DESC, `+lastMessageAt+` DESC, created_at DESC
			LIMIT 1`, actorID, prdID).Scan(&locale)
		if errors.Is(err, pgx.ErrNoRows) {
			return nil
		}
		return err
	})
	return locale, err
}
