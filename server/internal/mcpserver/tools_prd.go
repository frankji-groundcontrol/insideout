package mcpserver

import (
	"encoding/json"
	"fmt"

	"github.com/mark3labs/mcp-go/mcp"

	"github.com/frankji-groundcontrol/insideout/server/internal/apiclient"
)

// addPrdTools registers reading, listing, editing, projecting and exporting a
// PRD. Commit stays a human's.
func addPrdTools(ts toolSet) {
	ts.add("prd", "Get one PRD", []mcp.ToolOption{strReq("prd_id", "PRD id")},
		func(c *apiclient.Client, req mcp.CallToolRequest) (string, error) {
			return call(c.Prd(reqStr(req, "prd_id")))
		})
	ts.add("prd_list", "List every PRD of a workspace, newest first: id, title, status, author, and the project it built (null until built)",
		[]mcp.ToolOption{strReq("workspace_id", "workspace id")},
		func(c *apiclient.Client, req mcp.CallToolRequest) (string, error) {
			return call(c.Prds(reqStr(req, "workspace_id")))
		})
	ts.add("prd_update", "Edit PRD sections/title directly (section keys: background, users, goals, nonGoals, stories, requirements, constraints, risks), unless it is approved: then use propose. Optional status transition applies after edits; approving and rejecting are a person's",
		[]mcp.ToolOption{strReq("prd_id", "PRD id"), strOpt("title", "new title"),
			strOpt("status", "new status, applied after the edits: draft goes to reviewing, reviewing to approved, rejected or back to draft, rejected back to draft, approved back to reviewing"), strOpt("sections_json", "JSON object of section key → text")},
		func(c *apiclient.Client, req mcp.CallToolRequest) (string, error) {
			sections := map[string]string{}
			if raw := optStr(req, "sections_json"); raw != "" {
				if err := json.Unmarshal([]byte(raw), &sections); err != nil {
					return "", fmt.Errorf("sections_json must be a JSON object: %w", err)
				}
			}
			title, status := apiclient.NonEmpty(optStr(req, "title")), optStr(req, "status")
			if title == nil && len(sections) == 0 && status == "" {
				return "", errNothingToChange
			}
			out, err := c.UpdatePrd(reqStr(req, "prd_id"), title, sections)
			if err != nil {
				return "", err
			}
			if status != "" {
				return call(c.SetPrdStatus(reqStr(req, "prd_id"), status))
			}
			return string(out), nil
		})
	ts.add("prd_move", "Move a PRD to another project of its workspace, or out of its project. Its author or a workspace admin may, with edit access to the target. Tasks keep their link to it",
		[]mcp.ToolOption{strReq("prd_id", "PRD id"), strReq("project_id", "the project it goes to, or none")},
		func(c *apiclient.Client, req mcp.CallToolRequest) (string, error) {
			return call(c.MovePrd(reqStr(req, "prd_id"), apiclient.NoProject(reqStr(req, "project_id"))))
		})
	locale := strOpt("locale", "Language for headings and guidance (en|zh, default en). The PRD text stays in its original language.")
	ts.add("view", "Audience projection of a PRD (decision|management|delivery|validation): ordered sections with whys, readiness gaps, latest commit",
		[]mcp.ToolOption{strReq("prd_id", "PRD id"), strOpt("audience", "decision|management|delivery|validation (default decision)"), locale},
		func(c *apiclient.Client, req mcp.CallToolRequest) (string, error) {
			aud := optStr(req, "audience")
			if aud == "" {
				aud = "decision"
			}
			return call(c.PrdView(reqStr(req, "prd_id"), aud, optStr(req, "locale")))
		})
	ts.add("prd_export", "Export a PRD as text (MCP has no filesystem). The file content is the text between the <prd_data> tags: markdown by default, or print HTML; an optional audience projects the sections first",
		[]mcp.ToolOption{strReq("prd_id", "PRD id"), strOpt("format", "markdown|print (default markdown)"),
			strOpt("audience", "decision|management|delivery|validation (markdown only)"), locale},
		func(c *apiclient.Client, req mcp.CallToolRequest) (string, error) {
			raw, err := c.PrdExport(reqStr(req, "prd_id"), optStr(req, "format"), optStr(req, "audience"), optStr(req, "locale"))
			return string(raw), err
		})
}

// addPrdHistoryTools registers a PRD's readiness, revision snapshots and
// committed versions.
func addPrdHistoryTools(ts toolSet) {
	ts.add("readiness", "Per-audience gap disclosure for 'form a version now': what is missing for each audience, why, and the suggested unresolved items to carry into a Commit",
		[]mcp.ToolOption{strReq("prd_id", "PRD id")},
		func(c *apiclient.Client, req mcp.CallToolRequest) (string, error) {
			return call(c.PrdReadiness(reqStr(req, "prd_id")))
		})
	ts.add("revisions", "List a PRD's revision snapshots",
		[]mcp.ToolOption{strReq("prd_id", "PRD id")},
		func(c *apiclient.Client, req mcp.CallToolRequest) (string, error) {
			return call(c.PrdRevisions(reqStr(req, "prd_id")))
		})
	ts.add("snapshot", "Record a revision snapshot of the working PRD (working version, not a Commit)",
		[]mcp.ToolOption{strReq("prd_id", "PRD id"), strOpt("note", "optional note")},
		func(c *apiclient.Client, req mcp.CallToolRequest) (string, error) {
			return call(c.SnapshotPrd(reqStr(req, "prd_id"), optStr(req, "note")))
		})
	ts.add("restore", "Make the title and sections of an earlier revision the PRD's text again. Recorded as a new revision; the text it replaces is kept in the history. Refused for an approved PRD: propose the change instead",
		[]mcp.ToolOption{strReq("prd_id", "PRD id"), mcp.WithNumber("revision", mcp.Required(), mcp.Description("revision number, from revisions"))},
		func(c *apiclient.Client, req mcp.CallToolRequest) (string, error) {
			revision, _ := req.GetArguments()["revision"].(float64)
			return call(c.RestorePrd(reqStr(req, "prd_id"), int(revision)))
		})
	ts.add("versions", "List a PRD's committed versions, newest first, with diffs",
		[]mcp.ToolOption{strReq("prd_id", "PRD id")},
		func(c *apiclient.Client, req mcp.CallToolRequest) (string, error) {
			return call(c.PrdVersions(reqStr(req, "prd_id")))
		})
}
