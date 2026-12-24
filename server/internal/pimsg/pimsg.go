// Package pimsg reads the messages of the browser coach's agent
// (@earendil-works/pi-agent-core 1.11.0) as far as the server needs them. They
// come from the user's browser, so nothing in them is trusted.
package pimsg

import (
	"encoding/json"
	"errors"
	"strings"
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
	ToolCalls  []ToolCall // assistant only
	ToolCallID string     // toolResult only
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
	ID        string          `json:"id"`
	Name      string          `json:"name"`
	Arguments json.RawMessage `json:"arguments"`
}

// Parse reads one agent message. Content is a string or a list of blocks;
// thinking blocks are skipped and any other unknown block is refused.
func Parse(raw json.RawMessage) (Message, error) {
	var in struct {
		Role       string          `json:"role"`
		Content    json.RawMessage `json:"content"`
		ToolCallID string          `json:"toolCallId"`
		StopReason string          `json:"stopReason"`
		Added      []Tool          `json:"toolsAdded"`
		Removed    []Tool          `json:"toolsRemoved"`
		Sections   json.RawMessage `json:"sections"`
	}
	if err := json.Unmarshal(raw, &in); err != nil {
		return Message{}, ErrInvalid
	}
	m := Message{Role: in.Role, ToolCallID: in.ToolCallID,
		Unfinished: in.StopReason == "error" || in.StopReason == "aborted"}
	switch in.Role {
	case RoleUser, RoleAssistant:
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
		case b.Type == "toolCall" && in.Role == RoleAssistant && b.ID != "" && b.Name != "":
			m.ToolCalls = append(m.ToolCalls, ToolCall{ID: b.ID, Name: b.Name, Arguments: string(b.Arguments)})
		default:
			return Message{}, ErrInvalid
		}
	}
	m.Text = strings.Join(text, "\n")
	return m, nil
}

// ForStorage returns raw as it may be saved: a tool result keeps its place in
// the conversation and loses its output.
func ForStorage(raw json.RawMessage, m Message) (json.RawMessage, error) {
	if m.Role != RoleToolResult {
		return raw, nil
	}
	var fields map[string]json.RawMessage
	if err := json.Unmarshal(raw, &fields); err != nil {
		return nil, ErrInvalid
	}
	kept := map[string]any{"content": []map[string]string{{"type": "text", "text": notKept}}}
	for _, name := range []string{"role", "toolCallId", "toolName", "isError", "timestamp"} {
		if v, ok := fields[name]; ok {
			kept[name] = v
		}
	}
	return json.Marshal(kept)
}
