// Package pimsg reads the messages of the browser coach's agent
// (@earendil-works/pi-agent-core 1.11.0) as far as the server needs them. They
// come from the user's browser, so nothing in them is trusted.
package pimsg

import (
	"encoding/json"
	"errors"
	"slices"
	"strings"

	"github.com/google/uuid"
)

// Message roles, as the agent spells them.
const (
	RoleSystem     = "system"
	RoleUser       = "user"
	RoleAssistant  = "assistant"
	RoleToolResult = "toolResult"
)

// ErrInvalid is a message this package does not understand.
var ErrInvalid = errors.New("pimsg: invalid agent message")

// notKept replaces tool output in a saved message. Tool output can hold the
// text of other PRDs, which is never stored (PRODUCT.md, the coach's sources).
const notKept = "[output not kept; run the command again if you need it]"

// maxImages is how many pictures one message may carry.
const maxImages = 4

// ToolCall is one tool the assistant asked for.
type ToolCall struct {
	ID        string
	Name      string
	Arguments string // JSON object
}

// Tool is a tool definition; Parameters is a JSON Schema.
type Tool struct {
	Name        string         `json:"name"`
	Description string         `json:"description"`
	Parameters  map[string]any `json:"parameters"`
}

// Message is the part of an agent message the server uses.
type Message struct {
	Role       string
	Text       string
	Thinking   string     // assistant only
	ToolCalls  []ToolCall // assistant only
	ToolCallID string     // toolResult only
	// Images are the ids of the pictures sent with a user message. The page
	// uploads them beforehand; the agent only passes the ids on.
	Images []uuid.UUID
	// Unfinished marks an assistant message cut off by an error or a stop.
	Unfinished bool
	// ToolsAdded and ToolsRemoved are set on a system message only: that is
	// where the agent declares its tools, beside the prompt in Text.
	ToolsAdded   []Tool
	ToolsRemoved []Tool
}

type block struct {
	Type      string          `json:"type"`
	Text      string          `json:"text"`
	Thinking  string          `json:"thinking"`
	ID        string          `json:"id"`
	Name      string          `json:"name"`
	Arguments json.RawMessage `json:"arguments"`
}

// Parse reads one agent message. Content is a string or a list of blocks;
// an unknown block is refused.
func Parse(raw json.RawMessage) (Message, error) {
	var in struct {
		Role       string          `json:"role"`
		Content    json.RawMessage `json:"content"`
		ToolCallID string          `json:"toolCallId"`
		StopReason string          `json:"stopReason"`
		Added      []Tool          `json:"toolsAdded"`
		Removed    []Tool          `json:"toolsRemoved"`
		Sections   json.RawMessage `json:"sections"`
		Images     json.RawMessage `json:"images"`
	}
	if err := json.Unmarshal(raw, &in); err != nil {
		return Message{}, ErrInvalid
	}
	m := Message{Role: in.Role, ToolCallID: in.ToolCallID,
		Unfinished: in.StopReason == "error" || in.StopReason == "aborted"}
	switch in.Role {
	case RoleUser:
		var err error
		if m.Images, err = parseImages(in.Images); err != nil {
			return Message{}, err
		}
	case RoleAssistant:
	case RoleSystem:
		if in.Sections != nil { // named prompt sections: our coach does not use them
			return Message{}, ErrInvalid
		}
		m.ToolsAdded, m.ToolsRemoved = in.Added, in.Removed
	case RoleToolResult:
		if in.ToolCallID == "" {
			return Message{}, ErrInvalid
		}
	default:
		return Message{}, ErrInvalid
	}
	if json.Unmarshal(in.Content, &m.Text) == nil {
		return m, nil
	}
	var blocks []block
	if err := json.Unmarshal(in.Content, &blocks); err != nil {
		return Message{}, ErrInvalid
	}
	var text []string
	for _, b := range blocks {
		switch {
		case b.Type == "text":
			text = append(text, b.Text)
		case b.Type == "thinking":
			m.Thinking += b.Thinking
		case b.Type == "toolCall" && in.Role == RoleAssistant && b.ID != "" && b.Name != "":
			m.ToolCalls = append(m.ToolCalls, ToolCall{ID: b.ID, Name: b.Name, Arguments: string(b.Arguments)})
		default:
			return Message{}, ErrInvalid
		}
	}
	m.Text = strings.Join(text, "\n")
	return m, nil
}

// parseImages reads the images of a user message: a few different ids, written
// the way the database writes them.
func parseImages(raw json.RawMessage) ([]uuid.UUID, error) {
	if raw == nil {
		return nil, nil
	}
	var in []struct {
		ID string `json:"id"`
	}
	if err := json.Unmarshal(raw, &in); err != nil || len(in) > maxImages {
		return nil, ErrInvalid
	}
	var ids []uuid.UUID
	for _, img := range in {
		id, err := uuid.Parse(img.ID)
		if err != nil || id.String() != img.ID || slices.Contains(ids, id) {
			return nil, ErrInvalid
		}
		ids = append(ids, id)
	}
	return ids, nil
}

// ForStorage returns raw as it may be saved: a tool result keeps its place in
// the conversation and loses its output, and the assistant's thinking, which
// may quote that output, goes with it.
func ForStorage(raw json.RawMessage, m Message) (json.RawMessage, error) {
	if m.Role != RoleToolResult && m.Thinking == "" {
		return raw, nil
	}
	var fields map[string]json.RawMessage
	if err := json.Unmarshal(raw, &fields); err != nil {
		return nil, ErrInvalid
	}
	if m.Role != RoleToolResult {
		var blocks []json.RawMessage
		if err := json.Unmarshal(fields["content"], &blocks); err != nil {
			return nil, ErrInvalid
		}
		blocks = slices.DeleteFunc(blocks, func(raw json.RawMessage) bool {
			var b block
			return json.Unmarshal(raw, &b) == nil && b.Type == "thinking"
		})
		content, err := json.Marshal(blocks)
		if err != nil {
			return nil, err
		}
		fields["content"] = content
		return json.Marshal(fields)
	}
	kept := map[string]any{"content": []map[string]string{{"type": "text", "text": notKept}}}
	for _, name := range []string{"role", "toolCallId", "toolName", "isError", "timestamp"} {
		if v, ok := fields[name]; ok {
			kept[name] = v
		}
	}
	return json.Marshal(kept)
}
