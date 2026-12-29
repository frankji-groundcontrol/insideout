package api

import (
	"bytes"
	"io"
	"net/http"

	"github.com/frankji-groundcontrol/insideout/server/internal/auth"
	"github.com/frankji-groundcontrol/insideout/server/internal/httpx"
)

// Agent token scope (rv4-FEAT-01, docs/architecture/agent-token-scope.md).
//
// PRODUCT.md reserves proposal decisions, Commit and the instance switches for
// a human. A token whose "scope" claim is "agent" is what insideout-mcp sends
// for its tools; requireAuth checks it against agentRoutePolicy and refuses
// every route that is not marked agent-allowed. The rule lives here, on the
// server, so curl and any other client meet the same wall as the MCP binary.

// agentAccess is how an agent-scope token meets a route.
type agentAccess int

const (
	// humanOnly is the zero value on purpose: a pattern with no entry, or no
	// pattern at all (a handler not served by the mux), is closed to an agent
	// token. A new route is refused to agents until someone opens it here.
	humanOnly agentAccess = iota
	// agentOK is a route behind an MCP tool an agent needs.
	agentOK
	// agentSubmit is the PRD status route: an agent may take a PRD to draft or
	// reviewing (the author's moves), never to approved or rejected (the
	// workspace admin's review gate). The request body decides. The handler
	// refuses an approved PRD (agentReadsPrd).
	agentSubmit
)

// agentRoutePolicy classifies every authenticated route by its mux pattern.
// TestAgentRoutePolicyCoversEveryRoute fails when a registered route has no
// entry here, or an entry names no route, so adding a route is a decision.
var agentRoutePolicy = map[string]agentAccess{
	// The agent's own vocabulary: context, checkpoint, propose.
	"GET /api/v1/agent/context":     agentOK,
	"POST /api/v1/agent/checkpoint": agentOK,
	"POST /api/v1/agent/propose":    agentOK,
	// Decisions stay with the signed-in human. An agent proposes under the
	// user's id and a decision under the same id would be the author deciding
	// its own proposal, so the whole actor kind is refused.
	"POST /api/v1/agent/proposals/{uid}/decision": humanOnly,
	"POST /api/v1/prds/{id}/commit":               humanOnly,
	"POST /api/v1/agent/token":                    humanOnly, // an agent token never mints another

	// Reads and edits behind the MCP tools.
	"GET /api/v1/me":                        agentOK,
	"GET /api/v1/workspaces":                agentOK,
	"POST /api/v1/workspaces":               agentOK,
	"POST /api/v1/workspaces/join":          agentOK,
	"GET /api/v1/workspaces/{id}/projects":  agentOK,
	"GET /api/v1/workspaces/{id}/members":   agentOK, // without e-mail addresses
	"POST /api/v1/workspaces/{id}/projects": agentOK,
	"GET /api/v1/workspaces/{id}/ideas":     agentOK,
	"POST /api/v1/workspaces/{id}/ideas":    agentOK,
	"PATCH /api/v1/ideas/{iid}":             agentOK,
	"POST /api/v1/ideas/{iid}/convert":      agentOK,
	"GET /api/v1/workspaces/{id}/prds":      agentOK,
	"GET /api/v1/projects/{pid}/updates":    agentOK,
	// One project or workspace, read and edited, and the updates feed written
	// (rv5-PARB-04); handleUpdateProject refuses an agent an ownerId.
	"GET /api/v1/projects/{pid}":          agentOK,
	"PATCH /api/v1/projects/{pid}":        agentOK,
	"POST /api/v1/projects/{pid}/updates": agentOK,
	"PATCH /api/v1/updates/{uid}":         agentOK,
	"GET /api/v1/workspaces/{id}":         agentOK,
	"PATCH /api/v1/workspaces/{id}":       agentOK,
	"GET /api/v1/prds/{id}":               agentOK,
	"PATCH /api/v1/prds/{id}":             agentOK,
	"GET /api/v1/prds/{id}/view":          agentOK,
	"GET /api/v1/prds/{id}/readiness":     agentOK,
	"GET /api/v1/prds/{id}/export":        agentOK,
	"GET /api/v1/prds/{id}/commits":       agentOK,
	"GET /api/v1/prds/{id}/revisions":     agentOK,
	"POST /api/v1/prds/{id}/revisions":    agentOK,
	"POST /api/v1/prds/{id}/status":       agentSubmit,
	"POST /api/v1/prds/{id}/move":         agentOK,
	"GET /api/v1/projects/{pid}/roadmap":  agentOK,
	"GET /api/v1/roadmap/{nid}":           agentOK,
	"POST /api/v1/projects/{pid}/roadmap": agentOK,
	"PATCH /api/v1/roadmap/{nid}":         agentOK,
	"POST /api/v1/roadmap/{nid}/move":     agentOK,
	// A dependency is plan detail an agent keeps, held to its root.
	"POST /api/v1/roadmap/{nid}/dependencies":         agentOK,
	"DELETE /api/v1/roadmap/{nid}/dependencies/{did}": agentOK,
	"GET /api/v1/projects/{pid}/guide":                agentOK,
	"GET /api/v1/projects/{pid}/roadmap/progress":     agentOK,
	"GET /api/v1/projects/{pid}/check":                agentOK,
	"GET /api/v1/projects/{pid}/changes":              agentOK,
	"POST /api/v1/projects/{pid}/changes":             agentOK,
	"GET /api/v1/projects/{pid}/roadmap/steps":        agentOK,
	"GET /api/v1/roadmap/{nid}/evidence":              agentOK,
	"GET /api/v1/roadmap/{nid}/assignments":           agentOK,
	"GET /api/v1/workspaces/{id}/roadmap/mine":        agentOK,
	"GET /api/v1/roadmap/mine":                        agentOK,
	"GET /api/v1/roadmap/{nid}/glance":                agentOK,
	"GET /api/v1/roadmap/{nid}/prd":                   agentOK,
	"GET /api/v1/prds/{id}/tasks":                     agentOK,
	"GET /api/v1/deadlines":                           agentOK,
	"POST /api/v1/roadmap/{nid}/deadline":             agentOK, // it may suggest; agreeing is a person's word
	"GET /api/v1/alerts":                              agentOK,
	"POST /api/v1/alerts/read":                        humanOnly, // reading is the person's own act
	"POST /api/v1/alerts/{id}/read":                   humanOnly, // reading is the person's own act
	"POST /api/v1/alerts/{id}/refuse":                 humanOnly,
	"GET /api/v1/bookmarks":                           humanOnly, // personal shortcuts and alert subscriptions
	"PUT /api/v1/roadmap/{nid}/bookmark":              humanOnly,
	"PATCH /api/v1/roadmap/{nid}/bookmark":            humanOnly,
	"DELETE /api/v1/roadmap/{nid}/bookmark":           humanOnly,
	"POST /api/v1/roadmap/{nid}/urgent":               agentOK,
	"DELETE /api/v1/roadmap/{nid}/urgent":             humanOnly,
	"POST /api/v1/projects/{pid}/access/ask":          humanOnly,
	"POST /api/v1/prds/{pid}/access/ask":              humanOnly,
	"POST /api/v1/roadmap/{pid}/access/ask":           humanOnly,
	"POST /api/v1/prds/{pid}/build":                   agentOK,
	"POST /api/v1/prds/{pid}/build/confirm":           agentOK,
	"POST /api/v1/roadmap/{nid}/expand":               agentOK,
	"POST /api/v1/roadmap/{nid}/expand/confirm":       agentOK,
	"PUT /api/v1/projects/{pid}/repo":                 agentOK,
	"POST /api/v1/projects/{pid}/sync-github":         agentOK,
	"GET /api/v1/projects/{pid}/presence":             agentOK,

	// An edit like any other: handleRestoreRevision refuses an approved PRD.
	"POST /api/v1/prds/{id}/revisions/{revision}/restore": agentOK,

	// The instance: signup mode, invitations, the mail probe.
	"GET /api/v1/admin/settings":                 humanOnly,
	"PUT /api/v1/admin/settings":                 humanOnly,
	"GET /api/v1/admin/invitations":              humanOnly,
	"POST /api/v1/admin/invitations":             humanOnly,
	"POST /api/v1/admin/invitations/{id}/revoke": humanOnly,
	"POST /api/v1/admin/mail/probe":              humanOnly,

	// Every delete.
	"DELETE /api/v1/ideas/{iid}":                      humanOnly,
	"DELETE /api/v1/projects/{pid}":                   humanOnly,
	"DELETE /api/v1/prds/{id}":                        humanOnly,
	"GET /api/v1/prds/{id}/contents":                  humanOnly, // the question before that delete
	"DELETE /api/v1/roadmap/{nid}":                    humanOnly,
	"GET /api/v1/roadmap/{nid}/branch":                humanOnly, // asked before that delete
	"DELETE /api/v1/updates/{uid}":                    humanOnly,
	"DELETE /api/v1/workspaces/{id}":                  humanOnly,
	"DELETE /api/v1/workspaces/{id}/members/{userId}": humanOnly,
	"DELETE /api/v1/me":                               humanOnly,
	"DELETE /api/v1/conversations/{id}":               humanOnly,

	// No agent tool calls these: the coach conversation (the web client's),
	// edits to people and members, live streams, evidence entry.
	// The browser coach's worker holds an agent token (conversation_agent.go).
	"POST /api/v1/conversations/{id}/api/stream":            agentOK,
	"GET /api/v1/conversations/{id}/state":                  agentOK,
	"POST /api/v1/conversations/{id}/state":                 agentOK,
	"GET /api/v1/conversations/{id}/messages":               agentOK,
	"GET /api/v1/conversations/{id}/prds":                   agentOK,
	"POST /api/v1/conversations/{id}/prds/{prdId}/read":     agentOK,
	"POST /api/v1/conversations/{id}/draft":                 agentOK,
	"POST /api/v1/conversations/{id}/summary/api/stream":    agentOK,
	"POST /api/v1/conversations/{id}/check/api/stream":      agentOK,
	"POST /api/v1/conversations/{id}/summary":               agentOK,
	"POST /api/v1/conversations/{id}/web":                   agentOK,
	"GET /api/v1/prds/{id}/coaching":                        agentOK,
	"POST /api/v1/conversations/{id}/facts":                 agentOK,
	"POST /api/v1/conversations/{id}/review/api/stream":     agentOK,
	"POST /api/v1/conversations/{id}/review":                agentOK,
	"POST /api/v1/prds/{id}/findings/{fid}":                 humanOnly, // the person decides on each finding
	"GET /api/v1/prds/{id}/conversations":                   agentOK,
	"GET /api/v1/projects/{pid}/conversations":              agentOK,
	"POST /api/v1/projects/{pid}/conversations":             humanOnly,
	"GET /api/v1/conversations/{id}":                        humanOnly,
	"POST /api/v1/prds/{id}/conversations":                  humanOnly,
	"PATCH /api/v1/conversations/{id}":                      humanOnly,
	"POST /api/v1/conversations/{id}/writes/{writeId}/undo": humanOnly,
	"POST /api/v1/conversations/{id}/images":                humanOnly,
	"GET /api/v1/conversations/{id}/images/{imageId}":       humanOnly,
	"POST /api/v1/conversations/{id}/messages":              humanOnly,
	"POST /api/v1/conversations/{id}/stage":                 humanOnly,
	"POST /api/v1/conversations/{id}/stage/decline":         humanOnly,
	"GET /api/v1/prds/{id}/conversation":                    humanOnly,
	"POST /api/v1/prds/{id}/conversation":                   humanOnly,
	"GET /api/v1/ideas/{iid}":                               humanOnly,
	"PATCH /api/v1/me":                                      humanOnly,
	"PATCH /api/v1/workspaces/{id}/members/{userId}":        humanOnly,
	"GET /api/v1/projects/{pid}/presence/stream":            humanOnly,
	"GET /api/v1/projects/{pid}/roadmap/progress/stream":    humanOnly,
	"POST /api/v1/changes/{id}/decision":                    humanOnly,
	"POST /api/v1/changes/{id}/undo":                        humanOnly,
	"POST /api/v1/projects/{pid}/cursor":                    humanOnly,
	"POST /api/v1/roadmap/{nid}/evidence":                   humanOnly,
	"POST /api/v1/roadmap/{nid}/validate":                   humanOnly,
	// Ownership is write authority: a human decision (owner decision 4).
	"POST /api/v1/roadmap/{nid}/delegate": humanOnly,
	"POST /api/v1/roadmap/{nid}/handback": humanOnly,
	// So are who can open a page and whose workspace it is.
	"GET /api/v1/projects/{pid}/access":             humanOnly,
	"PATCH /api/v1/projects/{pid}/access":           humanOnly,
	"PUT /api/v1/projects/{pid}/access/{userId}":    humanOnly,
	"DELETE /api/v1/projects/{pid}/access/{userId}": humanOnly,
	"GET /api/v1/prds/{pid}/access":                 humanOnly,
	"PATCH /api/v1/prds/{pid}/access":               humanOnly,
	"PUT /api/v1/prds/{pid}/access/{userId}":        humanOnly,
	"DELETE /api/v1/prds/{pid}/access/{userId}":     humanOnly,
	"GET /api/v1/roadmap/{pid}/access":              humanOnly,
	"PATCH /api/v1/roadmap/{pid}/access":            humanOnly,
	"PUT /api/v1/roadmap/{pid}/access/{userId}":     humanOnly,
	"DELETE /api/v1/roadmap/{pid}/access/{userId}":  humanOnly,
	"POST /api/v1/workspaces/{id}/transfer":         humanOnly,
	"POST /api/v1/workspaces/{id}/code":             humanOnly,
}

// agentMayCall reports whether an agent-scope token may call the route the mux
// matched. It only ever widens from the closed default through an explicit entry.
func agentMayCall(r *http.Request) bool {
	switch agentRoutePolicy[r.Pattern] {
	case agentOK:
		return true
	case agentSubmit:
		return submitsForReview(r)
	}
	return false
}

// submitsForReview reports whether the request moves a PRD to draft or
// reviewing. It decodes the body with the handler's own request type and
// decoder, so the two can never read the same bytes as different statuses, and
// puts the bytes back for the handler. The body is already capped (withMaxBody);
// one that cannot be read whole, or understood, is not a submission.
func submitsForReview(r *http.Request) bool {
	if r.Body == nil {
		return false
	}
	body, err := io.ReadAll(r.Body)
	r.Body = io.NopCloser(bytes.NewReader(body))
	if err != nil {
		return false
	}
	var req updateStatusRequest
	if httpx.DecodeJSON(&http.Request{Body: io.NopCloser(bytes.NewReader(body))}, &req) != nil {
		return false
	}
	return req.Status == "draft" || req.Status == "reviewing"
}

// isAgentToken reports whether the request rides an agent-scope token, for the
// handlers that refuse an agent part of an agent-allowed route (rv5-FEAT-02).
func isAgentToken(r *http.Request) bool { return ScopeOf(r.Context()) == auth.ScopeAgent }

// writeAgentScopeDenied answers an agent token on a route that needs the
// human's own session.
func writeAgentScopeDenied(w http.ResponseWriter) {
	httpx.WriteError(w, http.StatusForbidden,
		"this needs your own signed-in session; an agent token cannot do it", "agent_scope_denied", nil)
}
