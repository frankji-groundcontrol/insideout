package apiclient

import (
	"encoding/json"
	"net/http"
)

// The task tree (docs/architecture/roadmap-tree.md): one node with its
// breadcrumb, the caller's own nodes, delegation and its history, the
// workspace members a node can be handed to, and the nodes one waits on.

// RoadmapNode reads one node with its ancestors and project
// (GET /roadmap/{id}).
func (c *Client) RoadmapNode(nodeID string) (json.RawMessage, error) {
	return c.get(apiPath("roadmap", nodeID))
}

// RoadmapGlance reads one node as its person in charge sees it: who is in
// charge and the node's now, waitsOn and blocking (GET /roadmap/{id}/glance).
func (c *Client) RoadmapGlance(nodeID string) (json.RawMessage, error) {
	return c.get(apiPath("roadmap", nodeID, "glance"))
}

// RoadmapPrd reads the PRD text behind a node (GET /roadmap/{id}/prd).
func (c *Client) RoadmapPrd(nodeID string) (json.RawMessage, error) {
	return c.get(apiPath("roadmap", nodeID, "prd"))
}

// PrdTasks lists the tasks linked to a PRD (GET /prds/{id}/tasks).
func (c *Client) PrdTasks(prdID string) (json.RawMessage, error) {
	return c.get(apiPath("prds", prdID, "tasks"))
}

// RoadmapMine lists the topmost nodes the caller is in charge of in a
// workspace (GET /workspaces/{id}/roadmap/mine), or in every workspace of
// theirs when workspaceID is "" (GET /roadmap/mine).
func (c *Client) RoadmapMine(workspaceID string) (json.RawMessage, error) {
	if workspaceID == "" {
		return c.get(apiPath("roadmap", "mine"))
	}
	return c.get(apiPath("workspaces", workspaceID, "roadmap", "mine"))
}

// RoadmapDelegate hands a node to a workspace member
// (POST /roadmap/{id}/delegate); note may be "".
func (c *Client) RoadmapDelegate(nodeID, toUserID, note string) (json.RawMessage, error) {
	body := map[string]any{"toUserId": toUserID}
	if note != "" {
		body["note"] = note
	}
	return c.requestJSON(http.MethodPost, apiPath("roadmap", nodeID, "delegate"), body)
}

// RoadmapHandBack returns a node the caller owns to whoever delegated it
// (POST /roadmap/{id}/handback); note may be "".
func (c *Client) RoadmapHandBack(nodeID, note string) (json.RawMessage, error) {
	body := map[string]any{}
	if note != "" {
		body["note"] = note
	}
	return c.requestJSON(http.MethodPost, apiPath("roadmap", nodeID, "handback"), body)
}

// RoadmapAssignments lists who held a node, newest first
// (GET /roadmap/{id}/assignments).
func (c *Client) RoadmapAssignments(nodeID string) (json.RawMessage, error) {
	return c.get(apiPath("roadmap", nodeID, "assignments"))
}

// Members lists a workspace's members with their user ids
// (GET /workspaces/{id}/members).
func (c *Client) Members(workspaceID string) (json.RawMessage, error) {
	return c.get(apiPath("workspaces", workspaceID, "members"))
}

// AddRoadmapDependency makes a node wait on another node of its project
// (POST /roadmap/{id}/dependencies) and returns the node's view; an existing
// link is no change.
func (c *Client) AddRoadmapDependency(nodeID, dependsOnID string) (json.RawMessage, error) {
	return c.requestJSON(http.MethodPost, apiPath("roadmap", nodeID, "dependencies"), map[string]any{"dependsOnId": dependsOnID})
}

// RemoveRoadmapDependency drops the link
// (DELETE /roadmap/{id}/dependencies/{dependsOnId}).
func (c *Client) RemoveRoadmapDependency(nodeID, dependsOnID string) error {
	var discard json.RawMessage
	return c.do(http.MethodDelete, apiPath("roadmap", nodeID, "dependencies", dependsOnID), nil, &discard)
}

// DeadlineQuery narrows Deadlines; an empty field does not. Person is a user id
// or "me", Due one of late, soon, week, later, none.
type DeadlineQuery struct{ Workspace, Project, Person, Due string }

// Deadlines lists the unfinished tasks the caller manages, the earliest date
// first (GET /deadlines).
func (c *Client) Deadlines(q DeadlineQuery) (json.RawMessage, error) {
	var kv []string
	for _, p := range [][2]string{{"workspace", q.Workspace}, {"project", q.Project}, {"person", q.Person}, {"due", q.Due}} {
		if p[1] != "" {
			kv = append(kv, p[0], p[1])
		}
	}
	return c.get(withQuery(apiPath("deadlines"), kv...))
}

// AnswerDeadline takes one step on a node's date (POST /roadmap/{id}/deadline):
// agree, accept or decline names the day answered, suggest another with why.
func (c *Client) AnswerDeadline(nodeID, action, date, note string) (json.RawMessage, error) {
	return c.requestJSON(http.MethodPost, apiPath("roadmap", nodeID, "deadline"), map[string]any{"action": action, "date": date, "note": note})
}

// Alerts lists what waits for the caller: urgent requests, their late tasks,
// dates to answer and the bell's quiet messages (GET /alerts).
func (c *Client) Alerts() (json.RawMessage, error) {
	return c.get(apiPath("alerts"))
}

// ReadAlert marks one alert as read; `late` stands for the late tasks (until
// tomorrow) (POST /alerts/{id}/read). When expectedRev > 0, passes ?rev=<n>
// so stale updates return 409 notice_changed. Bulk reads use POST /alerts/read.
func (c *Client) ReadAlert(id string, expectedRev ...int) (json.RawMessage, error) {
	path := apiPath("alerts", id, "read")
	if len(expectedRev) > 0 && expectedRev[0] > 0 {
		path = withQuery(path, "rev", fmtInt(expectedRev[0]))
	}
	return c.requestJSON(http.MethodPost, path, nil)
}

func fmtInt(n int) string {
	b, _ := json.Marshal(n)
	return string(b)
}

// AskUrgently puts a node before the person in charge of it, with the reason
// (POST /roadmap/{id}/urgent).
func (c *Client) AskUrgently(nodeID, reason string) (json.RawMessage, error) {
	return c.requestJSON(http.MethodPost, apiPath("roadmap", nodeID, "urgent"), map[string]any{"reason": reason})
}

// WithdrawUrgent takes the caller's urgent request back
// (DELETE /roadmap/{id}/urgent).
func (c *Client) WithdrawUrgent(nodeID string) error {
	var discard json.RawMessage
	return c.do(http.MethodDelete, apiPath("roadmap", nodeID, "urgent"), nil, &discard)
}

// ProposeChanges hands in a list of roadmap changes for the caller to decide on
// (POST /projects/{id}/changes); changes is a JSON array as the API reads it.
func (c *Client) ProposeChanges(projectID, summary string, changes json.RawMessage) (json.RawMessage, error) {
	return c.requestJSON(http.MethodPost, apiPath("projects", projectID, "changes"), map[string]any{"summary": summary, "changes": changes})
}

// RoadmapChanges lists the caller's own change lists for a project, newest first.
func (c *Client) RoadmapChanges(projectID string) (json.RawMessage, error) {
	return c.get(apiPath("projects", projectID, "changes"))
}

// DecideChanges makes the accepted changes of a list, by place from 0; none
// turns the list down.
func (c *Client) DecideChanges(listID string, accept []int) (json.RawMessage, error) {
	return c.requestJSON(http.MethodPost, apiPath("changes", listID, "decision"), map[string]any{"accept": accept})
}

// UndoChanges takes an accepted list back.
func (c *Client) UndoChanges(listID string) (json.RawMessage, error) {
	return c.requestJSON(http.MethodPost, apiPath("changes", listID, "undo"), nil)
}
