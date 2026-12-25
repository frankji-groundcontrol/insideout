package api

import (
	"errors"
	"net/http"
	"strings"
	"time"

	"github.com/google/uuid"

	"github.com/frankji-groundcontrol/insideout/server/internal/httpx"
	"github.com/frankji-groundcontrol/insideout/server/internal/roadmaptime"
	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

func (s *Server) registerRoadmapRoutes(mux *http.ServeMux) {
	mux.HandleFunc("GET /api/v1/projects/{pid}/roadmap", s.requireAuth(s.handleListRoadmap))
	mux.HandleFunc("GET /api/v1/projects/{pid}/roadmap/steps", s.requireAuth(s.handleRoadmapSteps))
	mux.HandleFunc("GET /api/v1/roadmap/{nid}", s.requireAuth(s.handleReadRoadmapNode))
	mux.HandleFunc("GET /api/v1/roadmap/{nid}/glance", s.requireAuth(s.handleRoadmapGlance))
	mux.HandleFunc("GET /api/v1/roadmap/{nid}/prd", s.requireAuth(s.handleNodePrd))
	mux.HandleFunc("GET /api/v1/deadlines", s.requireAuth(s.handleListDeadlines))
	mux.HandleFunc("POST /api/v1/roadmap/{nid}/deadline", s.requireAuth(s.handleAnswerDeadline))
	mux.HandleFunc("GET /api/v1/prds/{id}/tasks", s.requireAuth(s.handlePrdTasks))
	mux.HandleFunc("GET /api/v1/workspaces/{id}/roadmap/mine", s.requireAuth(s.handleMyRoadmap))
	mux.HandleFunc("GET /api/v1/roadmap/mine", s.requireAuth(s.handleAllMyRoadmap))
	mux.HandleFunc("POST /api/v1/projects/{pid}/roadmap", s.requireAuth(s.handleCreateRoadmapNode))
	mux.HandleFunc("PATCH /api/v1/roadmap/{nid}", s.requireAuth(s.handleUpdateRoadmapNode))
	mux.HandleFunc("POST /api/v1/roadmap/{nid}/move", s.requireAuth(s.handleMoveRoadmapNode))
	mux.HandleFunc("DELETE /api/v1/roadmap/{nid}", s.requireAuth(s.handleDeleteRoadmapNode))
	mux.HandleFunc("GET /api/v1/projects/{pid}/guide", s.requireAuth(s.handleProjectGuide))
	mux.HandleFunc("GET /api/v1/projects/{pid}/roadmap/progress", s.requireAuth(s.handleRoadmapProgress))
	mux.HandleFunc("GET /api/v1/projects/{pid}/check", s.requireAuth(s.handleRoadmapCheck))
	mux.HandleFunc("GET /api/v1/projects/{pid}/roadmap/progress/stream", s.requireAuth(s.handleRoadmapProgressStream))
	mux.HandleFunc("GET /api/v1/roadmap/{nid}/evidence", s.requireAuth(s.handleListEvidence))
	mux.HandleFunc("POST /api/v1/roadmap/{nid}/evidence", s.requireAuth(s.handleAddObservation))
	mux.HandleFunc("POST /api/v1/roadmap/{nid}/validate", s.requireAuth(s.handleValidateNode))
}

type roadmapNodeView struct {
	ID          string  `json:"id"`
	ProjectID   string  `json:"projectId"`
	ParentID    *string `json:"parentId"`
	Title       string  `json:"title"`
	Description string  `json:"description"`
	Status      string  `json:"status"`
	Position    int     `json:"position"`
	Deadline    *string `json:"deadline,omitempty"`
	Pressure    string  `json:"pressure,omitempty"`
	// DaysLeft counts to the deadline's day in the workspace's time zone, for
	// unfinished work: 0 on the day, negative once it is over.
	DaysLeft  *int           `json:"daysLeft,omitempty"`
	Agreement *agreementView `json:"agreement,omitempty"`
	CreatedAt string         `json:"createdAt"`
	UpdatedAt string         `json:"updatedAt"`
	// What done means for this node, and the one human owner of a Now
	// execution item (empty/omitted when unset).
	Acceptance string  `json:"acceptance"`
	OwnerID    *string `json:"ownerId,omitempty"`
	OwnerName  string  `json:"ownerName,omitempty"`
	// The reason a validated node counts as validated ('' when unset) —
	// the human confirm's own words (FEAT-04).
	ValidationReason string `json:"validationReason"`
	// The one-sentence override used to mark the node done with no
	// linked evidence ('' when unset).
	CompletionReason string `json:"completionReason"`
	// B3 attribution (D10): display names, not ids — the card shows the last
	// editor's initial plus a "created by X · edited by Y" tooltip. Omitted when
	// unknown (pre-migration rows, or a removed author → ON DELETE SET NULL).
	CreatorName *string `json:"creatorName,omitempty"`
	EditorName  *string `json:"editorName,omitempty"`
	// CanWrite: the caller may write this node (insideout._can_write_node),
	// so a client shows write controls only where they would succeed.
	CanWrite bool `json:"canWrite"`
	// Rollup counts the leaves at or below the node (a leaf counts itself):
	// done includes validated, as in Progress (rv5-TREEB-08).
	Rollup nodeRollupView `json:"rollup"`
	// DependsOn: the ids of the nodes this one waits on, oldest link first;
	// always present, [] when none.
	DependsOn []string `json:"dependsOn"`
	// Access is the caller's level: view, edit or manage. Restricted: the node
	// does not follow what it hangs from.
	Access     string `json:"access"`
	Restricted bool   `json:"restricted"`
	// RestrictedWaits: the unfinished nodes in DependsOn that the caller cannot
	// open.
	RestrictedWaits []restrictedTaskView `json:"restrictedWaits,omitempty"`
	// Prd: the PRD section this node comes from, when the caller can open the PRD.
	Prd *prdLinkView `json:"prd,omitempty"`
}

// restrictedTaskView is a node the caller may know of but not open: whom to
// ask, and its date.
type restrictedTaskView struct {
	ID        string  `json:"id"`
	OwnerName string  `json:"ownerName,omitempty"`
	Deadline  *string `json:"deadline,omitempty"`
}

type nodeRollupView struct {
	Leaves    int `json:"leaves"`
	Done      int `json:"done"`
	Validated int `json:"validated"`
	// EarliestDeadline is the earliest deadline among the unfinished leaves.
	EarliestDeadline *string `json:"earliestDeadline"`
}

// roadmapNodeResponse takes the instant a deadline is measured against;
// handlers pass s.now() so the view never reads the wall clock (QUAL-05).
func roadmapNodeResponse(n store.RoadmapNode, now time.Time) roadmapNodeView {
	now = now.In(roadmaptime.Zone(n.Zone))
	v := roadmapNodeView{
		ID: n.ID.String(), ProjectID: n.ProjectID.String(), Title: n.Title,
		Description: n.Description, Status: n.Status, Position: n.Position,
		CreatedAt: n.CreatedAt.Format(timeLayout), UpdatedAt: n.UpdatedAt.Format(timeLayout),
	}
	if n.ParentID != nil {
		id := n.ParentID.String()
		v.ParentID = &id
	}
	if n.Deadline != nil {
		dl := n.Deadline.UTC().Format(time.RFC3339)
		v.Deadline = &dl
		v.Pressure = roadmaptime.NodePressure(n.Status, *n.Deadline, now)
	}
	v.DaysLeft, v.Agreement = daysLeft(n, now), agreementResponse(n.Agreement)
	v.CreatorName = n.CreatorName
	v.EditorName = n.EditorName
	v.Acceptance = n.Acceptance
	if n.OwnerID != nil {
		id := n.OwnerID.String()
		v.OwnerID = &id
	}
	v.OwnerName = n.OwnerName
	v.ValidationReason = n.ValidationReason
	v.CompletionReason = n.CompletionReason
	v.CanWrite = n.CanWrite
	v.DependsOn = uuidStrings(n.DependsOn)
	v.Access, v.Restricted = n.Access.String(), n.Restricted
	for _, h := range n.HiddenWaits {
		v.RestrictedWaits = append(v.RestrictedWaits, restrictedTaskView{ID: h.ID.String(), OwnerName: h.OwnerName, Deadline: rfc3339(h.Deadline)})
	}
	v.Prd = prdLinkResponse(n.Prd)
	v.Rollup = nodeRollupView{Leaves: n.Rollup.Leaves, Done: n.Rollup.Done, Validated: n.Rollup.Validated}
	if d := n.Rollup.EarliestDeadline; d != nil {
		s := d.UTC().Format(time.RFC3339)
		v.Rollup.EarliestDeadline = &s
	}
	return v
}

// nodeWriteDenied answers a node write refused by the tree's write rule.
const nodeWriteDenied = "you need Edit access to this node, or to what it hangs from, to do this"

// validRoadmapStatuses admits 'validated' so an already-validated node's
// fields stay editable, but the store refuses every transition INTO it —
// that move belongs to the confirm endpoint with its reason.
var validRoadmapStatuses = map[string]bool{"locked": true, "pending": true, "in_progress": true, "done": true, "validated": true}

type createRoadmapNodeRequest struct {
	ParentID    *string `json:"parentId"`
	Title       string  `json:"title"`
	Description string  `json:"description"`
}

func (s *Server) handleCreateRoadmapNode(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	pid, ok := pathUUID(w, r, "pid")
	if !ok {
		return
	}
	var req createRoadmapNodeRequest
	if err := httpx.DecodeJSON(r, &req); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid request body", "", nil)
		return
	}
	req.Title = strings.TrimSpace(req.Title)
	if req.Title == "" || tooLong(req.Title, 200) {
		httpx.WriteError(w, http.StatusBadRequest, "title is required (max 200 characters)", "", nil)
		return
	}
	parentID, ok := parseOptionalUUID(w, req.ParentID)
	if !ok {
		return
	}
	if s.agentRootRefuses(w, r, parentID) {
		return
	}

	n, err := s.store.CreateRoadmapNode(r.Context(), userID, pid, parentID, req.Title, req.Description)
	if err != nil {
		s.writeStoreError(w, "create roadmap node", err, errMsgs{
			store.ErrNotFound:  "project or parent node not found",
			store.ErrForbidden: nodeWriteDenied,
			store.ErrConflict:  "parent node belongs to a different project",
		})
		return
	}
	httpx.WriteJSON(w, http.StatusCreated, roadmapNodeResponse(*n, s.now()))
}

type updateRoadmapNodeRequest struct {
	Title       *string `json:"title"`
	Description *string `json:"description"`
	Status      *string `json:"status"`
	// Deadline: a day (YYYY-MM-DD or RFC3339) sets it, "" clears it, absent
	// leaves it. DeadlineReason says why an agreed one moves.
	Deadline       *string `json:"deadline"`
	DeadlineReason *string `json:"deadlineReason"`
	// Acceptance: the sentence that says what done means. Empty string is a
	// real write (unset); absent leaves it.
	Acceptance *string `json:"acceptance"`
	// OwnerID: a workspace member's user id. "" clears the owner; absent
	// leaves it.
	OwnerID *string `json:"ownerId"`
	// CompletionReason: one sentence, required when status moves
	// in_progress → done and the node has no evidence. Absent leaves it.
	CompletionReason *string `json:"completionReason"`
	// PrdSection links the node to a section of prdId, by default the PRD it is
	// linked to or its project was built from; "" unlinks. Sending the section
	// again marks its current text as checked.
	PrdSection *string `json:"prdSection"`
	PrdID      *string `json:"prdId"`
}

func (s *Server) handleUpdateRoadmapNode(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	nid, ok := pathUUID(w, r, "nid")
	if !ok || s.agentRootRefuses(w, r, &nid) {
		return
	}
	var req updateRoadmapNodeRequest
	if err := httpx.DecodeJSON(r, &req); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid request body", "", nil)
		return
	}
	// Partial update: at least one field must be present. Only present fields
	// are validated and written; absent fields are left untouched (D1/D9).
	if req == (updateRoadmapNodeRequest{}) {
		httpx.WriteError(w, http.StatusBadRequest, "at least one of title, description, status, deadline, acceptance, ownerId, completionReason, or prdSection is required", "", nil)
		return
	}
	if req.Title != nil {
		*req.Title = strings.TrimSpace(*req.Title)
		if *req.Title == "" || tooLong(*req.Title, 200) {
			httpx.WriteError(w, http.StatusBadRequest, "title is required (max 200 characters)", "", nil)
			return
		}
	}
	if req.Status != nil && !validRoadmapStatuses[*req.Status] {
		httpx.WriteError(w, http.StatusBadRequest, "invalid status", "", nil)
		return
	}
	fields, ok := roadmapNodeFields(w, r, req)
	if !ok {
		return
	}
	n, err := s.store.UpdateRoadmapNode(r.Context(), userID, nid, fields)
	if err != nil {
		s.writeStoreError(w, "update roadmap node", err, errMsgs{
			store.ErrNotFound:   "node not found",
			store.ErrForbidden:  nodeWriteDenied + ", and an assigned owner must be a member",
			store.ErrValidation: "moving in_progress to done needs linked evidence or a one-sentence completion reason",
		})
		return
	}
	httpx.WriteJSON(w, http.StatusOK, roadmapNodeResponse(*n, s.now()))
}

// roadmapNodeFields turns a validated update request into the store's fields,
// answering the request itself (and false) when a field is refused.
func roadmapNodeFields(w http.ResponseWriter, r *http.Request, req updateRoadmapNodeRequest) (store.RoadmapNodeFields, bool) {
	fields := store.RoadmapNodeFields{Title: req.Title, Description: req.Description, Status: req.Status, Acceptance: req.Acceptance}
	if req.Acceptance != nil {
		*req.Acceptance = strings.TrimSpace(*req.Acceptance)
		fields.Acceptance = req.Acceptance
	}
	if req.CompletionReason != nil {
		trimmed := strings.TrimSpace(*req.CompletionReason)
		// The override stands in for evidence: the human's word only (rv5-FEAT-02).
		if trimmed != "" && isAgentToken(r) {
			writeAgentScopeDenied(w)
			return fields, false
		}
		fields.CompletionReason = &trimmed
	}
	if req.OwnerID != nil {
		// Ownership grants write rights over the subtree: a human decision.
		// An agent files a proposal instead (owner decision 4, 2026-11-21).
		if isAgentToken(r) {
			writeAgentScopeDenied(w)
			return fields, false
		}
		if *req.OwnerID == "" {
			fields.ClearOwner = true
		} else {
			oid, err := uuid.Parse(*req.OwnerID)
			if err != nil {
				httpx.WriteError(w, http.StatusBadRequest, "ownerId must be a user id (or \"\" to clear)", "", nil)
				return fields, false
			}
			fields.OwnerID = &oid
		}
	}
	if req.Deadline != nil {
		if *req.Deadline == "" {
			fields.ClearDeadline = true
		} else {
			dl, ok := parseDay(*req.Deadline)
			if !ok {
				httpx.WriteError(w, http.StatusBadRequest, "deadline must be YYYY-MM-DD or RFC3339 (or \"\" to clear)", "", nil)
				return fields, false
			}
			fields.Deadline = &dl
		}
	}
	if req.DeadlineReason != nil {
		fields.DeadlineReason = strings.TrimSpace(*req.DeadlineReason)
		if tooLong(fields.DeadlineReason, 500) {
			httpx.WriteError(w, http.StatusBadRequest, "deadlineReason is at most 500 characters", "", nil)
			return fields, false
		}
	}
	ok := prdLinkFields(w, req, &fields)
	return fields, ok
}

func (s *Server) handleDeleteRoadmapNode(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	nid, ok := pathUUID(w, r, "nid")
	if !ok {
		return
	}
	// The subtree cascades: evidence and finished work go only with force.
	err := s.store.DeleteRoadmapNode(r.Context(), userID, nid, r.URL.Query().Get("force") == "true")
	var rc *store.ReplaceConflictError
	if errors.As(err, &rc) {
		httpx.WriteError(w, http.StatusConflict, "this branch has evidence or finished nodes a delete would erase; confirm with force", "roadmap_delete_has_history", map[string]interface{}{
			"liveCount": rc.LiveCount, "evidenceCount": rc.EvidenceCount, "doneCount": rc.DoneCount, "validatedCount": rc.ValidatedCount})
		return
	}
	if err != nil {
		s.writeStoreError(w, "delete roadmap node", err, errMsgs{
			store.ErrNotFound:  "node not found",
			store.ErrForbidden: nodeWriteDenied,
		})
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]bool{"ok": true})
}
