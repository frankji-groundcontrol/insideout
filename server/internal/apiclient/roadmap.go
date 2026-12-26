package apiclient

import (
	"encoding/json"
	"errors"
	"net/http"
)

// BuildFromPrd drafts a branched roadmap and writes nothing
// (POST /prds/{id}/build). ConfirmBuildFromPrd persists that tree;
// expectedCount <= 0 omits the replace hint.
func (c *Client) BuildFromPrd(prdID string) (json.RawMessage, error) {
	var out json.RawMessage
	if err := c.do(http.MethodPost, apiPath("prds", prdID, "build"), map[string]any{}, &out); err != nil {
		return nil, err
	}
	return out, nil
}

// member is the value under key when raw is an object that has it, as the draft
// calls answer, else raw itself: a confirm takes either.
func member(raw json.RawMessage, key string) json.RawMessage {
	var draft map[string]json.RawMessage
	if json.Unmarshal(raw, &draft) == nil && draft[key] != nil {
		return draft[key]
	}
	return raw
}

// ConfirmBuildFromPrd writes a previously drafted tree
// (POST /prds/{id}/build/confirm). force discards nodes that have evidence or
// are done or validated, which the server otherwise refuses with 409
// roadmap_replace_has_history.
func (c *Client) ConfirmBuildFromPrd(prdID string, tree json.RawMessage, expectedCount int, force bool) (json.RawMessage, error) {
	body := map[string]any{"tree": member(tree, "tree")}
	if expectedCount > 0 {
		body["expectedCount"] = expectedCount
	}
	if force {
		body["force"] = true
	}
	var out json.RawMessage
	if err := c.do(http.MethodPost, apiPath("prds", prdID, "build", "confirm"), body, &out); err != nil {
		return nil, err
	}
	return out, nil
}

// ExpandNode drafts subtasks for one node and writes nothing
// (POST /roadmap/{id}/expand).
func (c *Client) ExpandNode(nodeID string) (json.RawMessage, error) {
	var out json.RawMessage
	if err := c.do(http.MethodPost, apiPath("roadmap", nodeID, "expand"), map[string]any{}, &out); err != nil {
		return nil, err
	}
	return out, nil
}

// ConfirmExpandNode writes previously drafted subtasks
// (POST /roadmap/{id}/expand/confirm).
func (c *Client) ConfirmExpandNode(nodeID string, children json.RawMessage) (json.RawMessage, error) {
	var out json.RawMessage
	body := map[string]any{"children": member(children, "children")}
	if err := c.do(http.MethodPost, apiPath("roadmap", nodeID, "expand", "confirm"), body, &out); err != nil {
		return nil, err
	}
	return out, nil
}

// RoadmapProgress returns the Progress view
// (GET /projects/{id}/roadmap/progress); a root other than "" limits it to
// that node's subtree (?root=).
func (c *Client) RoadmapProgress(projectID, root string) (json.RawMessage, error) {
	return c.get(withRoot(apiPath("projects", projectID, "roadmap", "progress"), root))
}

// RoadmapCheck returns GET /projects/{id}/check: what needs attention in the
// plan, by rule; a root other than "" checks that branch.
func (c *Client) RoadmapCheck(projectID, root string) (json.RawMessage, error) {
	return c.get(withRoot(apiPath("projects", projectID, "check"), root))
}

// RoadmapList returns GET /projects/{id}/roadmap; a root other than "" lists
// that node and the nodes below it (?root=).
func (c *Client) RoadmapList(projectID, root string) (json.RawMessage, error) {
	return c.get(withRoot(apiPath("projects", projectID, "roadmap"), root))
}

// RoadmapSteps returns one level of the roadmap in dependency order
// (GET /projects/{id}/roadmap/steps); a root other than "" opens that node.
func (c *Client) RoadmapSteps(projectID, root string) (json.RawMessage, error) {
	return c.get(withRoot(apiPath("projects", projectID, "roadmap", "steps"), root))
}

func withRoot(path, root string) string {
	if root == "" {
		return path
	}
	return withQuery(path, "root", root)
}

// RoadmapAdd creates a node (POST /projects/{id}/roadmap); parentID may
// be empty for a root, or "root" is not accepted — pass nil for root.
func (c *Client) RoadmapAdd(projectID, title, description string, parentID *string) (json.RawMessage, error) {
	body := map[string]any{"title": title, "description": description}
	if parentID != nil {
		body["parentId"] = *parentID
	}
	var out json.RawMessage
	if err := c.do(http.MethodPost, apiPath("projects", projectID, "roadmap"), body, &out); err != nil {
		return nil, err
	}
	return out, nil
}

// RoadmapPatch is the node edit the CLI and MCP both fill (PATCH /roadmap/{id})
// and the request body itself: nil leaves a field alone, a pointer to "" clears
// it (fill the clearable fields with PatchText). Deadline is a day, YYYY-MM-DD
// or RFC3339; OwnerID is
// a member's user id, which the server refuses to change for an agent token.
type RoadmapPatch struct {
	Title            *string `json:"title,omitempty"`
	Description      *string `json:"description,omitempty"`
	Status           *string `json:"status,omitempty"`
	Deadline         *string `json:"deadline,omitempty"`
	DeadlineReason   *string `json:"deadlineReason,omitempty"` // why an agreed date moves
	Acceptance       *string `json:"acceptance,omitempty"`
	OwnerID          *string `json:"ownerId,omitempty"`
	CompletionReason *string `json:"completionReason,omitempty"`
	PrdSection       *string `json:"prdSection,omitempty"`
	PrdID            *string `json:"prdId,omitempty"`
}

// RoadmapUpdate sends patch to PATCH /roadmap/{id}.
func (c *Client) RoadmapUpdate(nodeID string, patch RoadmapPatch) (json.RawMessage, error) {
	var out json.RawMessage
	if err := c.do(http.MethodPatch, apiPath("roadmap", nodeID), patch, &out); err != nil {
		return nil, err
	}
	return out, nil
}

// RoadmapMove re-parents and/or repositions a branch
// (POST /roadmap/{id}/move). nil parentID keeps the current parent; a pointer
// to "" makes the node a root (sent as an explicit null).
func (c *Client) RoadmapMove(nodeID string, parentID *string, position *int) (json.RawMessage, error) {
	body := map[string]any{}
	if parentID != nil && *parentID == "" {
		body["parentId"] = nil
	} else if parentID != nil {
		body["parentId"] = *parentID
	}
	if position != nil {
		body["position"] = *position
	}
	var out json.RawMessage
	if err := c.do(http.MethodPost, apiPath("roadmap", nodeID, "move"), body, &out); err != nil {
		return nil, err
	}
	return out, nil
}

// RoadmapDelete removes a node and its subtree (DELETE /roadmap/{id}); any
// response body is discarded. A subtree holding evidence or done or validated
// nodes is refused with a *DeleteHistoryError unless force is set.
func (c *Client) RoadmapDelete(nodeID string, force bool) error {
	path := apiPath("roadmap", nodeID)
	if force {
		path += "?force=true"
	}
	var discard json.RawMessage
	err := c.do(http.MethodDelete, path, nil, &discard)
	var se *StatusError
	if errors.As(err, &se) && se.Code == http.StatusConflict {
		h := &DeleteHistoryError{err: err}
		if json.Unmarshal(se.Body, h) == nil && h.Code == "roadmap_delete_has_history" {
			return h
		}
	}
	return err
}

// DeleteHistoryError is the 409 roadmap_delete_has_history: what a delete
// would erase. Re-sending with force deletes anyway.
type DeleteHistoryError struct {
	Code                                                string
	LiveCount, EvidenceCount, DoneCount, ValidatedCount int
	err                                                 error
}

func (e *DeleteHistoryError) Error() string { return e.err.Error() }
func (e *DeleteHistoryError) Unwrap() error { return e.err }

// SetRepo binds a GitHub repository to a project (PUT /projects/{id}/repo).
func (c *Client) SetRepo(projectID, repoURL string) (json.RawMessage, error) {
	var out json.RawMessage
	if err := c.do(http.MethodPut, apiPath("projects", projectID, "repo"), map[string]string{"repoUrl": repoURL}, &out); err != nil {
		return nil, err
	}
	return out, nil
}

// SyncGithub runs the pull-based GitHub evidence sync
// (POST /projects/{id}/sync-github).
func (c *Client) SyncGithub(projectID string) (json.RawMessage, error) {
	var out json.RawMessage
	if err := c.do(http.MethodPost, apiPath("projects", projectID, "sync-github"), map[string]any{}, &out); err != nil {
		return nil, err
	}
	return out, nil
}

// Guide returns the scaffolded insideout.yaml matching guide
// (GET /projects/{id}/guide, text/yaml) for the user to commit. It rides the
// shared raw GET, so a 401 is the same actionable ErrUnauthorized as everywhere
// (rv4-FR-F169).
func (c *Client) Guide(projectID string) ([]byte, error) {
	return c.getBytes(apiPath("projects", projectID, "guide"))
}

// ProjectPresence returns who is currently viewing a project
// (GET /projects/{id}/presence).
func (c *Client) ProjectPresence(projectID string) (json.RawMessage, error) {
	return c.get(apiPath("projects", projectID, "presence"))
}
