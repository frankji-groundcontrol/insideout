package llm

import (
	"cmp"
	"encoding/base64"
)

// toResponsesInput renders msgs; noReasoning, when set, stands in for the
// reasoning of a tool call that has none.
func toResponsesInput(msgs []Message, noReasoning string) []map[string]any {
	out := make([]map[string]any, 0, len(msgs))
	for _, m := range msgs {
		switch m.Role {
		case RoleUser:
			out = append(out, map[string]any{"role": "user", "content": responsesUserContent(m)})
		case RoleAssistant:
			if m.ToolCall != nil {
				args := m.ToolCall.Arguments
				if args == "" {
					args = "{}"
				}
				if reasoning := cmp.Or(m.ToolCall.Reasoning, noReasoning); reasoning != "" {
					out = append(out, map[string]any{"type": "reasoning", "summary": []any{},
						"content": []map[string]string{{"type": "reasoning_text", "text": reasoning}}})
				}
				if m.Content != "" { // after the reasoning: before it, the provider misses it
					out = append(out, map[string]any{"role": "assistant", "content": m.Content})
				}
				out = append(out, map[string]any{
					"type": "function_call", "call_id": m.ToolCall.ID, "name": m.ToolCall.Name, "arguments": args,
				})
			} else {
				out = append(out, map[string]any{"role": "assistant", "content": m.Content})
			}
		case RoleTool:
			out = append(out, map[string]any{
				"type": "function_call_output", "call_id": m.ToolCallID, "output": m.Content,
			})
		}
	}
	return out
}

// responsesUserContent is the text alone, or the pictures and then the text.
func responsesUserContent(m Message) any {
	if len(m.Images) == 0 {
		return m.Content
	}
	var blocks []map[string]string
	for _, jpeg := range m.Images {
		blocks = append(blocks, map[string]string{"type": "input_image",
			"image_url": "data:image/jpeg;base64," + base64.StdEncoding.EncodeToString(jpeg)})
	}
	if m.Content != "" {
		blocks = append(blocks, map[string]string{"type": "input_text", "text": m.Content})
	}
	return blocks
}
