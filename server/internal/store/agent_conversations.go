package store

import (
	"context"
	"encoding/json"
	"errors"
	"strings"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

type AgentConversation struct {
	ID          uuid.UUID
	WorkspaceID uuid.UUID
	UserID      uuid.UUID
	PrdID       uuid.UUID // uuid.Nil on a chat about a project
	ProjectID   uuid.UUID // uuid.Nil on a chat about a PRD
	Stage       string
	Status      string
	// Locale is the language the coach speaks in this conversation ('en' /
	// 'zh'), chosen by the client at creation — the agent package selects
	// its prompts from it.
	Locale        string
	Meta          json.RawMessage
	CreatedAt     time.Time
	UpdatedAt     time.Time
	Title         string // the person's own name for it; "" without one
	FirstMessage  string // the first thing the person said; "" when nothing yet
	LastMessageAt time.Time
	Match         string // set by a search only: text around the word found
}

// chatSubject is what a chat is about: a PRD or a project's plan.
type chatSubject struct {
	column string // of agent_conversations
	id     uuid.UUID
}

func onPrd(id uuid.UUID) chatSubject     { return chatSubject{"prd_id", id} }
func onProject(id uuid.UUID) chatSubject { return chatSubject{"project_id", id} }

// The two locales a conversation can coach in (PRODUCT.md's first-class
// product languages); anything else a client sends canonicalizes to zh,
// the only language the prompts spoke before the column existed.
const (
	LocaleEN = "en"
	LocaleZH = "zh"
)

// NormalizeLocale canonicalizes a client locale tag ('en-US', 'zh-CN',
// 'en', ...) to the stored two-value form; empty and unrecognized tags
// stay zh, which is also the column default.
func NormalizeLocale(tag string) string {
	switch {
	case strings.HasPrefix(strings.ToLower(strings.TrimSpace(tag)), LocaleEN):
		return LocaleEN
	default:
		return LocaleZH
	}
}

// lastMessageAt is when a conversation was last used: its newest message, or its
// creation while it has none.
const lastMessageAt = `COALESCE((SELECT max(m.created_at) FROM insideout.agent_messages m
	WHERE m.conversation_id = agent_conversations.id), agent_conversations.created_at)`

const agentConversationColumns = `id, workspace_id, user_id, COALESCE(prd_id, '00000000-0000-0000-0000-000000000000'), COALESCE(project_id, '00000000-0000-0000-0000-000000000000'), stage, status, locale, meta, created_at, updated_at, title,
	COALESCE((SELECT m.content FROM insideout.agent_messages m
		WHERE m.conversation_id = agent_conversations.id AND m.role = 'user' AND m.content <> '' ORDER BY m.created_at LIMIT 1), ''), ` + lastMessageAt

func scanAgentConversation(row pgx.Row) (*AgentConversation, error) {
	var c AgentConversation
	err := row.Scan(&c.ID, &c.WorkspaceID, &c.UserID, &c.PrdID, &c.ProjectID, &c.Stage, &c.Status, &c.Locale, &c.Meta, &c.CreatedAt, &c.UpdatedAt,
		&c.Title, &c.FirstMessage, &c.LastMessageAt)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, ErrNotFound
	}
	return &c, err
}

// insertAgentConversation must be called with an open transaction — used
// by ConvertIdea (ideas.go) when an idea becomes a PRD. The locale is
// normalized to the stored two-value form; the callers pass what the
// client sent (possibly nothing).
func insertAgentConversation(ctx context.Context, tx pgx.Tx, workspaceID, userID uuid.UUID, on chatSubject, locale string) (*AgentConversation, error) {
	row := tx.QueryRow(ctx, `
		INSERT INTO insideout.agent_conversations (workspace_id, user_id, `+on.column+`, locale)
		VALUES ($1, $2, $3, $4)
		RETURNING `+agentConversationColumns,
		workspaceID, userID, on.id, NormalizeLocale(locale),
	)
	return scanAgentConversation(row)
}

// insertFirstUserMessage seeds a new conversation with the idea body the
// coach needs as context (PRODUCT.md: conversion "preserves the original
// title and body as coaching context"). It must be called with an open
// transaction, straight after insertAgentConversation, so the body stays
// the conversation's first message.
func insertFirstUserMessage(ctx context.Context, tx pgx.Tx, conversationID uuid.UUID, content string) error {
	_, err := tx.Exec(ctx, `
		INSERT INTO insideout.agent_messages (conversation_id, role, content)
		VALUES ($1, 'user', $2)`,
		conversationID, content,
	)
	return err
}

// GetConversationForOwner returns the conversation only if it belongs to
// userID — conversations are strictly owner-only (read and write), per
// docs/plans/2026-07-20-go-rewrite/01-database.md §5. userID doubles as
// the RLS actor (self-referential, same pattern as GetMembership).
func (s *Store) GetConversationForOwner(ctx context.Context, conversationID, userID uuid.UUID) (*AgentConversation, error) {
	var c *AgentConversation
	err := s.withUserContext(ctx, userID, func(tx pgx.Tx) error {
		row := tx.QueryRow(ctx, `
			SELECT `+agentConversationColumns+`
			FROM insideout.agent_conversations
			WHERE id = $1 AND user_id = $2`,
			conversationID, userID,
		)
		var scanErr error
		c, scanErr = scanAgentConversation(row)
		return scanErr
	})
	if err != nil {
		return nil, err
	}
	return c, nil
}

// GetLatestConversationForPrd finds the last used conversation for a
// PRD, owned by userID — lets the PRD workspace page resume coaching on
// revisit instead of only right after idea conversion.
func (s *Store) GetLatestConversationForPrd(ctx context.Context, prdID, userID uuid.UUID) (*AgentConversation, error) {
	var c *AgentConversation
	err := s.withUserContext(ctx, userID, func(tx pgx.Tx) error {
		var scanErr error
		c, scanErr = latestConversation(ctx, tx, onPrd(prdID), userID)
		return scanErr
	})
	if err != nil {
		return nil, err
	}
	return c, nil
}

// latestConversation must be called with an open transaction.
func latestConversation(ctx context.Context, tx pgx.Tx, on chatSubject, userID uuid.UUID) (*AgentConversation, error) {
	return scanAgentConversation(tx.QueryRow(ctx, `
		SELECT `+agentConversationColumns+`
		FROM insideout.agent_conversations
		WHERE `+on.column+` = $1 AND user_id = $2
		ORDER BY `+lastMessageAt+` DESC, created_at DESC
		LIMIT 1`,
		on.id, userID,
	))
}

// EnsureConversationForPrd returns actorID's own coach conversation on the PRD,
// starting one if they have none; created reports a new row. Conversations are
// owner-only and ConvertIdea makes just the converter's, so every other author
// or admin needs this to coach the PRD. The gate is the one UpdateSections
// applies to the sections the coach edits.
func (s *Store) EnsureConversationForPrd(ctx context.Context, actorID, prdID uuid.UUID, locale string) (*AgentConversation, bool, error) {
	var conv *AgentConversation
	created := false
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		prd, err := lockPrdConversations(ctx, tx, prdID, actorID)
		if err != nil {
			return err
		}
		conv, err = latestConversation(ctx, tx, onPrd(prdID), actorID)
		if !errors.Is(err, ErrNotFound) {
			return err
		}
		conv, err = insertAgentConversation(ctx, tx, prd.WorkspaceID, actorID, onPrd(prdID), locale)
		created = err == nil
		return err
	})
	if err != nil {
		return nil, false, err
	}
	return conv, created, nil
}

// lockPrdConversations checks that actorID may coach the PRD and holds a
// per-(PRD, user) advisory lock until the transaction ends. It closes the
// check-then-insert window: the table has no unique key on the pair, so
// concurrent starts would each add a row.
func lockPrdConversations(ctx context.Context, tx pgx.Tx, prdID, actorID uuid.UUID) (*Prd, error) {
	prd, err := requirePrdEditor(ctx, tx, prdID, actorID)
	if err != nil {
		return nil, err
	}
	return prd, lockConversations(ctx, tx, onPrd(prdID), actorID)
}

func lockConversations(ctx context.Context, tx pgx.Tx, on chatSubject, actorID uuid.UUID) error {
	_, err := tx.Exec(ctx, `SELECT pg_advisory_xact_lock(hashtext($1))`, on.column+"_conversation:"+on.id.String()+":"+actorID.String())
	return err
}

// MetaTransform rewrites conversation meta inside the confirmation
// transaction — the apply half of a pending-confirm pair (the agent package
// owns the actual transform; store stays free of agent imports).
type MetaTransform func(meta json.RawMessage) (json.RawMessage, error)

// ConfirmConversationStage writes a stage the coach already proposed. The
// proposal lives in meta, not in stage, so declining leaves the row as it
// was. A missing or different proposal is ErrNotFound. apply runs on the parked meta inside the same transaction, so the stage advance
// and everything it ratifies (the parked finding resolutions) commit
// together or not at all.
func (s *Store) ConfirmConversationStage(ctx context.Context, actorID, conversationID uuid.UUID, stage string, apply MetaTransform) error {
	return s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		var meta json.RawMessage
		err := tx.QueryRow(ctx, `
			SELECT meta FROM insideout.agent_conversations
			WHERE id = $1 AND user_id = $2 AND meta->>'pendingStage' = $3
			FOR UPDATE`,
			conversationID, actorID, stage,
		).Scan(&meta)
		if errors.Is(err, pgx.ErrNoRows) {
			return ErrNotFound
		}
		if err != nil {
			return err
		}
		meta, err = apply(meta)
		if err != nil {
			return err
		}
		tag, err := tx.Exec(ctx, `
			UPDATE insideout.agent_conversations
			SET stage = $3, meta = $4::jsonb
			WHERE id = $1 AND user_id = $2 AND meta->>'pendingStage' = $3`,
			conversationID, actorID, stage, jsonParam(meta),
		)
		if err != nil {
			return err
		}
		if tag.RowsAffected() == 0 {
			return ErrNotFound
		}
		return nil
	})
}

// DeclineConversationStage is the person's "not yet" to a stage the coach
// proposed (rv4-CLOSE-03): the proposal and the finding resolutions parked with
// it go together, and the stage and the findings stay as they were. A missing
// or different proposal is ErrNotFound, as for ConfirmConversationStage. The
// two keys are the agent package's (stage_confirm_apply.go consumes the same).
func (s *Store) DeclineConversationStage(ctx context.Context, actorID, conversationID uuid.UUID, stage string) error {
	return s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		tag, err := tx.Exec(ctx, `
			UPDATE insideout.agent_conversations
			SET meta = meta - 'pendingStage' - 'pendingFindingResolutions'
			WHERE id = $1 AND user_id = $2 AND meta->>'pendingStage' = $3`,
			conversationID, actorID, stage,
		)
		if err != nil {
			return err
		}
		if tag.RowsAffected() == 0 {
			return ErrNotFound
		}
		return nil
	})
}

func (s *Store) UpdateConversationMeta(ctx context.Context, actorID, conversationID uuid.UUID, meta json.RawMessage) error {
	return s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		_, err := tx.Exec(ctx, `UPDATE insideout.agent_conversations SET meta = $2::jsonb WHERE id = $1`, conversationID, jsonParam(meta))
		return err
	})
}

func (s *Store) CompleteConversation(ctx context.Context, actorID, conversationID uuid.UUID) error {
	return s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		_, err := tx.Exec(ctx, `UPDATE insideout.agent_conversations SET status = 'completed' WHERE id = $1`, conversationID)
		return err
	})
}
