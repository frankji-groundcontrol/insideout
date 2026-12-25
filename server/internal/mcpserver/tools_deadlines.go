package mcpserver

import (
	"github.com/mark3labs/mcp-go/mcp"

	"github.com/frankji-groundcontrol/insideout/server/internal/apiclient"
)

// addDeadlineTools registers due dates (docs/architecture/roadmap-tree.md,
// "Deadlines"). Agreeing to a date and accepting a suggested one are a
// person's word, which the server refuses an agent token.
func addDeadlineTools(ts toolSet) {
	ts.add("deadlines", "The unfinished tasks the user manages, over every workspace of theirs, earliest date first. Each has due (late, soon: today or tomorrow, week, later, none: no date), daysLeft, who is inCharge, and agreement: who gave the date, whether both sides agreed, the first agreed date, a suggested one, and answer when it waits for the user (agree, or decide on the suggested date)",
		[]mcp.ToolOption{strOpt("workspace_id", "only this workspace"), strOpt("project_id", "only this project"),
			strOpt("person", "only what this person is in charge of: a user id, or me"),
			strOpt("due", "late|soon|week|later|none")},
		func(c *apiclient.Client, req mcp.CallToolRequest) (string, error) {
			return call(c.Deadlines(apiclient.DeadlineQuery{Workspace: optStr(req, "workspace_id"), Project: optStr(req, "project_id"),
				Person: optStr(req, "person"), Due: optStr(req, "due")}))
		})
	ts.add("roadmap_deadline_suggest", "Suggest another date for a node, with the reason. The date in force stays until a person who manages what the node hangs from accepts; agreeing to a date is a person's word, so there is no tool for it",
		[]mcp.ToolOption{strReq("node_id", "node id"), strReq("date", "the suggested day, YYYY-MM-DD"), strReq("note", "why, in a sentence")},
		func(c *apiclient.Client, req mcp.CallToolRequest) (string, error) {
			return call(c.AnswerDeadline(reqStr(req, "node_id"), "suggest", reqStr(req, "date"), reqStr(req, "note")))
		})
}
