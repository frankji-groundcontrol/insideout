package agent

import (
	"context"
	"fmt"
	"strings"
	"unicode/utf8"

	"github.com/google/uuid"

	"github.com/frankji-groundcontrol/insideout/server/internal/agentcontext"
	"github.com/frankji-groundcontrol/insideout/server/internal/llm"
	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

// Sizes in characters. Tool calls of past turns are not replayed: the model
// needs what it concluded, and the PRD itself is in its instructions.
const (
	// shortcut: characters, not tokens, so Chinese history costs more; the
	// tightened retry catches a refusal. Count tokens if that becomes common.
	historyMax          = 120_000
	tightenedHistoryMax = 20_000 // after the model refused the full one (§5.2)
	wordsMax            = 20_000 // of the person's own older words, beside the notes
)

// history is what one turn replays.
type history struct {
	msgs    []llm.Message
	dropped int // messages in neither the notes nor msgs
	fresh   int // characters said since the notes were made
	sent    sentPictures
}

// loadHistory returns the newest messages that fit in limit, always the last
// one, and in place of the older ones the notes and the person's own words.
func (c *Coach) loadHistory(ctx context.Context, userID, conversationID uuid.UUID, limit int) (history, error) {
	h, err := c.store.GetChatHistory(ctx, userID, conversationID)
	if err != nil {
		return history{}, fmt.Errorf("%w: %w", ErrLoopInternal, err)
	}
	out := packHistory(h, limit)
	if err := c.showPictures(ctx, userID, conversationID, out.msgs, out.sent); err != nil {
		return history{}, fmt.Errorf("%w: %w", ErrLoopInternal, err)
	}
	return out, nil
}

func packHistory(h *store.ChatHistory, limit int) history {
	out := history{fresh: saidIn(h.Messages), sent: sentPictures{}}
	first, size := len(h.Messages), 0
	for first > 0 {
		size += utf8.RuneCountInString(h.Messages[first-1].Content)
		if size > limit && first < len(h.Messages) {
			break
		}
		first--
	}
	out.dropped = first
	words := h.Words
	for _, m := range h.Messages[:first] {
		if m.Role == string(llm.RoleUser) {
			words = append(words, m.Said())
		}
	}
	if h.Summary != "" || first > 0 {
		out.msgs = append(out.msgs, llm.Message{Role: llm.RoleUser, Content: olderNote(h.Summary, words)})
	}
	for _, m := range h.Messages[first:] {
		for _, img := range m.Images {
			out.sent[len(out.msgs)] = append(out.sent[len(out.msgs)], img.ID)
		}
		out.msgs = append(out.msgs, llm.Message{Role: llm.Role(m.Role), Content: m.Content})
	}
	return out
}

func saidIn(msgs []store.AgentMessage) (n int) {
	for _, m := range msgs {
		n += utf8.RuneCountInString(m.Content)
	}
	return n
}

// olderNote stands in for the messages that are not replayed.
func olderNote(summary string, words []string) string {
	var b strings.Builder
	b.WriteString("[Not typed by the person just now: this conversation is long, so its older messages are not shown to you.\n")
	if summary != "" {
		b.WriteString("Notes made of them:\n" + agentcontext.FenceData(summary) + "\n")
	}
	first, size := len(words), 0
	for first > 0 {
		if size += utf8.RuneCountInString(words[first-1]); size > wordsMax {
			break
		}
		first--
	}
	if first < len(words) {
		which := "What"
		if first > 0 {
			which = "The newest of what"
		}
		b.WriteString(which + " the person said in them, word for word, oldest first. It counts over the notes:\n")
		b.WriteString(agentcontext.FenceData("- "+strings.Join(words[first:], "\n- ")) + "\n")
	}
	b.WriteString("If something you need is missing here, ask the person instead of guessing. The newest messages follow.]")
	return b.String()
}
