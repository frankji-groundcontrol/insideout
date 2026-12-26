package api

import (
	"context"
	"errors"
	"io"
	"net/http"
	"strings"
	"unicode"

	"github.com/frankji-groundcontrol/insideout/server/internal/httpx"
	"github.com/frankji-groundcontrol/insideout/server/internal/store"
	"github.com/google/uuid"
)

// handleExpandNode drafts subtasks for one roadmap node. It does not write
// them; the caller confirms with handleConfirmExpandNode.
func (s *Server) handleExpandNode(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	nid, ok := pathUUID(w, r, "nid")
	if !ok || s.agentRootRefuses(w, r, &nid) {
		return
	}
	if s.planner == nil {
		httpx.WriteError(w, http.StatusServiceUnavailable, "roadmap planner is not configured", "", nil)
		return
	}

	var req expandRequest
	if err := httpx.DecodeJSON(r, &req); err != nil && !errors.Is(err, io.EOF) {
		httpx.WriteError(w, http.StatusBadRequest, "invalid request body", "", nil)
		return
	}

	node, err := s.store.GetRoadmapNode(r.Context(), userID, nid)
	if err != nil {
		s.writeStoreError(w, "get roadmap node", err, errMsgs{store.ErrNotFound: "node not found"})
		return
	}
	// Refuse before the planner runs: a draft the caller could never confirm
	// would only spend a model call (rv5-TREEX-07).
	if !node.CanWrite {
		httpx.WriteError(w, http.StatusForbidden, nodeWriteDenied, "", nil)
		return
	}

	project, err := s.store.GetProjectForMember(r.Context(), node.ProjectID, userID)
	if err != nil {
		s.writeStoreError(w, "get project for expand", err, nil)
		return
	}

	done, ok := s.admitAI(w, r, project.WorkspaceID, userID, "roadmap:expand")
	if !ok {
		return
	}
	// Same deferred-done shape as the build handler: a panicking planner
	// still releases the permit and fails the run.
	expandErr := errPlannerUnwound
	defer func() { done(expandErr) }()
	locale := s.expandLocale(r.Context(), userID, req.Locale, node)
	children, err := s.planner.ExpandNode(r.Context(), locale, project.Title, node.Title, node.Description)
	expandErr = err
	// A fallback-served expand answers with the planner's built-in template
	// but still reports the provider error: done must count the failure for
	// the breaker, and the HTTP answer stays the template.
	var fromTemplate templateExpandDraft
	if errors.As(err, &fromTemplate) {
		children = fromTemplate.TemplateDraft()
	}
	if err != nil && fromTemplate == nil {
		s.log.Error("expand node", "error", err)
		httpx.WriteError(w, http.StatusInternalServerError, "internal error", "", nil)
		return
	}

	views := make([]expandDraftView, len(children))
	for i, c := range children {
		views[i] = expandDraftView{Title: c.Title, Description: c.Description}
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"children": views})
}

// expandLocale is the language to break the node down in: the one asked for,
// else the language the PRD behind its project was coached in, else the
// language the task itself is written in.
func (s *Server) expandLocale(ctx context.Context, userID uuid.UUID, asked string, node *store.RoadmapNode) string {
	if asked != "" {
		return store.NormalizeLocale(asked)
	}
	if prdID, err := s.store.PrdIDForProject(ctx, userID, node.ProjectID); err == nil {
		return s.conversationLocale(ctx, userID, prdID)
	}
	if strings.ContainsFunc(node.Title+node.Description, func(r rune) bool { return unicode.Is(unicode.Han, r) }) {
		return store.LocaleZH
	}
	return store.LocaleEN
}

type confirmExpandRequest struct {
	Children []expandDraftView `json:"children"`
}

// handleConfirmExpandNode writes subtasks the caller already drafted.
func (s *Server) handleConfirmExpandNode(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	nid, ok := pathUUID(w, r, "nid")
	if !ok || s.agentRootRefuses(w, r, &nid) {
		return
	}

	var req confirmExpandRequest
	if err := httpx.DecodeJSON(r, &req); err != nil && !errors.Is(err, io.EOF) {
		httpx.WriteError(w, http.StatusBadRequest, "invalid request body", "", nil)
		return
	}
	if len(req.Children) == 0 {
		httpx.WriteError(w, http.StatusBadRequest, "drafted subtasks are required", "", nil)
		return
	}
	// The planner's own bounds (40 subtasks, 200-character titles), so no honest
	// draft is refused, and the 2000 the other free-text fields carry. Counted in
	// characters, like every cap (COMP-01).
	const maxChildren, maxTitle, maxDescription = 40, 200, 2000
	if len(req.Children) > maxChildren {
		httpx.WriteError(w, http.StatusBadRequest, "too many drafted subtasks (max 40)", "", nil)
		return
	}

	children := make([]store.RoadmapPlanNode, len(req.Children))
	for i, c := range req.Children {
		if c.Title == "" {
			httpx.WriteError(w, http.StatusBadRequest, "each drafted subtask needs a title", "", nil)
			return
		}
		if tooLong(c.Title, maxTitle) {
			httpx.WriteError(w, http.StatusBadRequest, "a drafted subtask title is too long (max 200 characters)", "", nil)
			return
		}
		if tooLong(c.Description, maxDescription) {
			httpx.WriteError(w, http.StatusBadRequest, "a drafted subtask description is too long (max 2000 characters)", "", nil)
			return
		}
		children[i] = store.RoadmapPlanNode{Title: c.Title, Description: c.Description}
	}

	created, err := s.store.ExpandRoadmapNode(r.Context(), userID, nid, children)
	if err != nil {
		s.writeStoreError(w, "expand roadmap node", err, errMsgs{
			store.ErrNotFound:  "node not found",
			store.ErrForbidden: nodeWriteDenied,
		})
		return
	}
	now := s.now()
	views := make([]roadmapNodeView, len(created))
	for i, n := range created {
		views[i] = roadmapNodeResponse(n, now)
	}
	httpx.WriteJSON(w, http.StatusCreated, views)
}
