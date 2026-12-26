package mcpserver

import (
	"encoding/json"

	"github.com/mark3labs/mcp-go/mcp"

	"github.com/frankji-groundcontrol/insideout/server/internal/apiclient"
)

// addChangeTools registers change lists (docs/architecture/roadmap-tree.md,
// "Change lists"). Accepting one and undoing it are a person's: no tool here.
func addChangeTools(ts toolSet) {
	text := func(what string) map[string]any { return map[string]any{"type": "string", "description": what} }
	change := map[string]any{
		"type": "object",
		"properties": map[string]any{
			"action":      map[string]any{"type": "string", "enum": []string{"add", "edit", "move", "wait", "unwait", "remove"}, "description": "wait: taskId waits on onId; unwait drops that; remove deletes a task that has no sub-tasks, evidence or finished work"},
			"ref":         text("add only: a short name later changes in the list use for this new task"),
			"taskId":      text("the task to change: its id, or the ref of one added earlier in the list"),
			"parentId":    text("add, move: what it goes under (an id or a ref); leave out for the top of the plan"),
			"onId":        text("wait, unwait: the task it waits on (an id or a ref)"),
			"title":       text("at most 200 characters"),
			"description": text("what the task is"),
			"acceptance":  text("the sentence that says what done means"),
			"deadline":    text("YYYY-MM-DD; empty clears it"),
			"ownerId":     text("the person in charge, a user id from workspace_members; empty for nobody"),
			"status":      map[string]any{"type": "string", "enum": []string{"pending", "in_progress", "done"}, "description": "edit only; for done, the reason says how it was finished"},
			"prdSection":  text("the PRD section it comes from: background, users, goals, nonGoals, stories, requirements, constraints or risks"),
			"prdId":       text("with prdSection, when it is not the PRD the project was built from"),
			"reason":      text("why, in a sentence the person can judge"),
			"source": map[string]any{
				"type": "object", "description": "what the change rests on; one the server cannot find is refused",
				"properties": map[string]any{
					"kind":    map[string]any{"type": "string", "enum": []string{"prd", "task", "said"}},
					"prdId":   text("prd: the PRD, when it is not the one the project was built from"),
					"section": text("prd: the section quoted"),
					"taskId":  text("task: the task it follows from"),
					"quote":   text("prd: words copied from that section; said: the person's own words"),
				},
				"required": []string{"kind"},
			},
		},
		"required": []string{"action", "reason", "source"},
	}
	ts.add("roadmap_propose", "Hand in a list of changes to a project's plan for the user to accept one by one, instead of making them yourself. Nothing changes until they do. The list is refused, with every problem named, when a change has no source, or is one the user could not make",
		[]mcp.ToolOption{strReq("project_id", "project id"), strOpt("summary", "what the list is for, in a sentence"),
			mcp.WithArray("changes", mcp.Required(), mcp.Description("1 to 40 changes, made in this order"), mcp.Items(change))},
		func(c *apiclient.Client, req mcp.CallToolRequest) (string, error) {
			raw, err := json.Marshal(req.GetArguments()["changes"])
			if err != nil {
				return "", err
			}
			return call(c.ProposeChanges(reqStr(req, "project_id"), optStr(req, "summary"), raw))
		})
	ts.add("workspace_members", "Who is in a workspace, with the user ids that put someone in charge of a task",
		[]mcp.ToolOption{strReq("workspace_id", "workspace id")},
		func(c *apiclient.Client, req mcp.CallToolRequest) (string, error) {
			return call(c.Members(reqStr(req, "workspace_id")))
		})
	ts.add("roadmap_changes", "The user's change lists for a project, newest first, with what they accepted. state is open, accepted, rejected or undone",
		[]mcp.ToolOption{strReq("project_id", "project id")},
		func(c *apiclient.Client, req mcp.CallToolRequest) (string, error) {
			return call(c.RoadmapChanges(reqStr(req, "project_id")))
		})
}
