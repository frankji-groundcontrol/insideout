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

// RoadmapPlanner is the subset of the agent planner the API layer needs,
// kept as an interface so api has no LLM dependency (mirrors the Coach seam).
// The locale ('en'/'zh') is the coaching conversation's stored language —
// the planner drafts its roadmap in it.
type RoadmapPlanner interface {
	PlanMVP(ctx context.Context, locale, prdTitle string, sections map[string]string) (*store.RoadmapPlanNode, error)
	ExpandNode(ctx context.Context, locale, projectTitle, nodeTitle, nodeDesc string) ([]store.RoadmapPlanNode, error)
}

// AIGate is the optional gate in front of an LLM call. The real coach
// implements it, so the roadmap planner draws on the same rate-limit, circuit
// breaker and permit budget as coach turns. Admit writes its own refusal and
// returns ok=false; otherwise the caller calls done once with the call's error.
// A Coach without it (a test double, none at all) leaves those calls ungated,
// which is why this is a separate interface and not part of Coach.
type AIGate interface {
	Admit(w http.ResponseWriter, r *http.Request, workspaceID, userID uuid.UUID, label string) (done func(error), ok bool)
}

// templateExpandDraft is the mark an ExpandNode error carries when the draft
// came from the planner's built-in template because the provider failed: the
// draft is served as usual, but Admit's done still hears the error so the
// circuit breaker counts the outage. Found structurally, like AIGate.
type templateExpandDraft interface {
	error
	TemplateDraft() []store.RoadmapPlanNode
}

// admitAI gates one planner call through the coach when it can.
func (s *Server) admitAI(w http.ResponseWriter, r *http.Request, workspaceID, userID uuid.UUID, label string) (done func(error), ok bool) {
	if g, gated := s.coach.(AIGate); gated {
		return g.Admit(w, r, workspaceID, userID, label)
	}
	return func(error) {}, true
}

// errPlannerUnwound is what done hears when a planner call never returned: a
// panic in the planner unwinds past the handler's flow, so only the deferred
// done runs and fails the run with it. It is a bug in our process, not a
// provider-health signal, so it never feeds the circuit breaker.
var errPlannerUnwound = errors.New("planner call did not return")

// conversationLocale is the language the caller coaches this PRD in: that of
// their chats (store.CoachLocale), or zh when it cannot be read.
func (s *Server) conversationLocale(ctx context.Context, userID, prdID uuid.UUID) string {
	locale, err := s.store.CoachLocale(ctx, userID, prdID)
	if err != nil {
		return store.LocaleZH
	}
	return locale
}

// requestLocale is the language a draft is asked for (?locale=, the app's), or
// what fallback finds when the request names none.
func requestLocale(r *http.Request, fallback func() string) string {
	if tag := r.URL.Query().Get("locale"); tag != "" {
		return store.NormalizeLocale(tag)
	}
	return fallback()
}

func (s *Server) registerRoadmapAIRoutes(mux *http.ServeMux) {
	mux.HandleFunc("POST /api/v1/prds/{pid}/build", s.requireAuth(s.handleBuildFromPrd))
	mux.HandleFunc("POST /api/v1/prds/{pid}/build/confirm", s.requireAuth(s.handleConfirmBuildFromPrd))
	mux.HandleFunc("POST /api/v1/roadmap/{nid}/expand", s.requireAuth(s.handleExpandNode))
	mux.HandleFunc("POST /api/v1/roadmap/{nid}/expand/confirm", s.requireAuth(s.handleConfirmExpandNode))
}

// handleBuildFromPrd drafts a branched roadmap from an approved PRD. It writes
// nothing, not even the project (rv5-FEAT-01): projectId is in the answer only
// when the PRD is already linked. The caller confirms with
// handleConfirmBuildFromPrd.
func (s *Server) handleBuildFromPrd(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	prdID, ok := pathUUID(w, r, "pid")
	if !ok {
		return
	}
	if s.planner == nil {
		httpx.WriteError(w, http.StatusServiceUnavailable, "roadmap planner is not configured", "", nil)
		return
	}

	prd, ok := s.loadBuildablePrd(w, r, userID, prdID)
	if !ok || !s.mayBuildPrd(w, r, userID, prd) {
		return
	}

	done, ok := s.admitAI(w, r, prd.WorkspaceID, userID, "roadmap:plan-mvp")
	if !ok {
		return
	}
	// The deferred done is the only one that runs when the planner panics
	// (done is idempotent): the permit comes back and the run fails with
	// errPlannerUnwound instead of staying "running".
	planErr := errPlannerUnwound
	defer func() { done(planErr) }()
	locale := requestLocale(r, func() string { return s.conversationLocale(r.Context(), userID, prdID) })
	tree, err := s.planner.PlanMVP(r.Context(), locale, prd.Title, prd.Sections)
	planErr = err
	if err != nil {
		s.log.Error("plan mvp", "error", err)
		httpx.WriteError(w, http.StatusInternalServerError, "internal error", "", nil)
		return
	}

	out := map[string]any{"tree": planNodeResponse(*tree)}
	if prd.ProjectID != nil {
		out["projectId"] = prd.ProjectID.String()
	}
	httpx.WriteJSON(w, http.StatusOK, out)
}

type confirmBuildRequest struct {
	ExpectedCount *int `json:"expectedCount"`
	// Force discards nodes with evidence or done or validated (rv5-FEAT-03).
	Force bool         `json:"force"`
	Tree  planNodeView `json:"tree"`
}

// handleConfirmBuildFromPrd writes a tree the caller already drafted.
func (s *Server) handleConfirmBuildFromPrd(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	prdID, ok := pathUUID(w, r, "pid")
	if !ok {
		return
	}
	// Replacing the whole tree is outside any one subtree.
	if RootOf(r.Context()) != nil {
		writeAgentScopeDenied(w)
		return
	}

	var req confirmBuildRequest
	if err := httpx.DecodeJSON(r, &req); err != nil && !errors.Is(err, io.EOF) {
		httpx.WriteError(w, http.StatusBadRequest, "invalid request body", "", nil)
		return
	}
	if req.Tree.Title == "" {
		httpx.WriteError(w, http.StatusBadRequest, "a drafted tree is required", "", nil)
		return
	}

	if _, ok := s.loadBuildablePrd(w, r, userID, prdID); !ok {
		return
	}
	project, ok := s.ensureBuildProject(w, r, userID, prdID)
	if !ok {
		return
	}

	// An agent token may build onto an empty roadmap but never replace a live
	// one, whatever it confirms (rv5-FEAT-02); the store checks under its lock.
	opts := store.ReplaceOptions{ExpectedCount: req.ExpectedCount, Force: req.Force, EmptyOnly: isAgentToken(r), PrdID: &prdID}
	count, err := s.store.ReplaceRoadmapTree(r.Context(), userID, project.ID, opts, planNodeFromView(req.Tree))
	if errors.Is(err, store.ErrRoadmapNotEmpty) {
		writeAgentScopeDenied(w)
		return
	}
	var rc *store.ReplaceConflictError
	if errors.As(err, &rc) && rc.History {
		httpx.WriteError(w, http.StatusConflict, "the roadmap has evidence or finished nodes a rebuild would erase; confirm with force", "roadmap_replace_has_history", map[string]interface{}{
			"liveCount": rc.LiveCount, "evidenceCount": rc.EvidenceCount, "doneCount": rc.DoneCount, "validatedCount": rc.ValidatedCount})
		return
	}
	if rc != nil {
		httpx.WriteError(w, http.StatusConflict, "roadmap has existing nodes; confirm replacement", "replace_conflict", map[string]interface{}{"liveCount": rc.LiveCount, "evidenceCount": rc.EvidenceCount})
		return
	}
	if err != nil {
		s.writeStoreError(w, "replace roadmap tree", err, errMsgs{
			store.ErrForbidden: planReplaceDenied,
		})
		return
	}

	httpx.WriteJSON(w, http.StatusCreated, map[string]any{"projectId": project.ID.String(), "nodeCount": count})
}

type expandRequest struct {
	// Locale is the language to draft in ('en-US', 'zh-CN', ...); a caller that
	// leaves it out gets the language of the PRD's chat, else the task's own.
	Locale string `json:"locale"`
}

type expandDraftView struct {
	Title       string `json:"title"`
	Description string `json:"description,omitempty"`
}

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
