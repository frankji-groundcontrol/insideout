package apiclient

import (
	"net/http"

	"encoding/json"
)

// The CRUD completion verbs — projections of existing API routes that
// had no CLI/MCP tool (docs/plans/2026-08-25-agent-crud-tool-surface.md):
// the idea inbox lifecycle, PRD section authoring, reading GitHub
// evidence, and workspace/project bootstrapping. Reads return raw JSON
// so surfaces cannot drift from the API's truth.

// Ideas lists the caller's own ideas in a workspace, full content included
// (ideas are private to their author).
func (c *Client) Ideas(workspaceID string) (json.RawMessage, error) {
	return c.getRaw(apiPath("workspaces", workspaceID, "ideas"))
}

// UpdateIdea rewrites an idea's title (required by the API on update) and,
// when content is non-nil, its body; nil sends no content key so the body
// is kept.
func (c *Client) UpdateIdea(id, title string, content *string) (json.RawMessage, error) {
	body := map[string]string{"title": title}
	if content != nil {
		body["content"] = *content
	}
	return c.requestJSON(http.MethodPatch, apiPath("ideas", id), body)
}

// DeleteIdea drops an idea — a soft delete: the row is kept for audit, but
// Ideas no longer returns it.
func (c *Client) DeleteIdea(id string) error {
	var discard json.RawMessage
	return c.do(http.MethodDelete, apiPath("ideas", id), nil, &discard)
}

// UpdatePrd patches a PRD's title (nil = unchanged) and/or sections;
// a nil/empty sections map sends no sections key.
func (c *Client) UpdatePrd(id string, title *string, sections map[string]string) (json.RawMessage, error) {
	body := map[string]any{}
	if title != nil {
		body["title"] = *title
	}
	if len(sections) > 0 {
		body["sections"] = sections
	}
	return c.requestJSON(http.MethodPatch, apiPath("prds", id), body)
}

// SetPrdStatus transitions a PRD's status. reason, at most one, says why it is
// rejected.
func (c *Client) SetPrdStatus(id, status string, reason ...string) (json.RawMessage, error) {
	body := map[string]string{"status": status}
	if len(reason) > 0 && reason[0] != "" {
		body["reason"] = reason[0]
	}
	return c.requestJSON(http.MethodPost, apiPath("prds", id, "status"), body)
}

// NoProject reads where a PRD goes: "none" is no project.
func NoProject(v string) string {
	if v == "none" {
		return ""
	}
	return v
}

// MovePrd puts a PRD into a project of its workspace; "" takes it out of its
// project.
func (c *Client) MovePrd(id, projectID string) (json.RawMessage, error) {
	return c.requestJSON(http.MethodPost, apiPath("prds", id, "move"), map[string]string{"projectId": projectID})
}

// DeletePrd deletes a PRD with its chats, revisions and commits.
func (c *Client) DeletePrd(id string) error {
	var discard json.RawMessage
	return c.do(http.MethodDelete, apiPath("prds", id), nil, &discard)
}

// NodeEvidence returns the GitHub evidence attached to a roadmap node —
// the read half of the bind → sync → checkpoint loop.
func (c *Client) NodeEvidence(nodeID string) (json.RawMessage, error) {
	return c.getRaw(apiPath("roadmap", nodeID, "evidence"))
}

// CreateWorkspace bootstraps a workspace (creator becomes owner).
func (c *Client) CreateWorkspace(title, description string) (json.RawMessage, error) {
	return c.postRaw("/workspaces", map[string]string{"title": title, "description": description})
}

// JoinWorkspace adds the current user to a workspace by its join code
// (POST /workspaces/join); the answer is the workspace summary.
func (c *Client) JoinWorkspace(code string) (json.RawMessage, error) {
	return c.postRaw("/workspaces/join", map[string]string{"code": code})
}

// CreateProject bootstraps a project inside a workspace.
func (c *Client) CreateProject(workspaceID, title, description string) (json.RawMessage, error) {
	return c.postRaw(apiPath("workspaces", workspaceID, "projects"), map[string]string{
		"title": title, "description": description,
	})
}
