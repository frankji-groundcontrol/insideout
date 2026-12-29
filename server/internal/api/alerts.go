package api

import (
	"errors"
	"math"
	"net/http"
	"strconv"
	"strings"
	"time"

	"github.com/google/uuid"

	"github.com/frankji-groundcontrol/insideout/server/internal/httpx"
	"github.com/frankji-groundcontrol/insideout/server/internal/roadmaptime"
	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

// What waits for one person (docs/architecture/alerts.md).

func (s *Server) registerAlertRoutes(mux *http.ServeMux) {
	mux.HandleFunc("GET /api/v1/alerts", s.requireAuth(s.handleListAlerts))
	mux.HandleFunc("POST /api/v1/alerts/read", s.requireAuth(s.handleReadAlertsBatch))
	mux.HandleFunc("POST /api/v1/alerts/{id}/read", s.requireAuth(s.handleReadAlert))
	mux.HandleFunc("POST /api/v1/alerts/{id}/refuse", s.requireAuth(s.handleRefuseAccess))
	mux.HandleFunc("POST /api/v1/roadmap/{nid}/urgent", s.requireAuth(s.handleAskUrgently))
	mux.HandleFunc("DELETE /api/v1/roadmap/{nid}/urgent", s.requireAuth(s.handleWithdrawUrgent))
	mux.HandleFunc("POST /api/v1/projects/{pid}/access/ask", s.requireAuth(s.handleAskAccess))
	mux.HandleFunc("POST /api/v1/prds/{pid}/access/ask", s.requireAuth(s.handleAskAccess))
	mux.HandleFunc("POST /api/v1/roadmap/{pid}/access/ask", s.requireAuth(s.handleAskAccess))
}

type noticeView struct {
	ID string `json:"id"`
	// Kind: urgent, finished, assigned, returned, accepted, declined,
	// access_asked, access_refused (its page has no title), shared,
	// review_asked, review_approved or review_rejected; about a workspace:
	// made_admin, made_member, workspace_given, removed or workspace_deleted.
	Kind   string `json:"kind"`
	FromID string `json:"fromId"`
	// From is "" when the account was deleted.
	From string `json:"from"`
	To   string `json:"to"`
	Note string `json:"note,omitempty"`
	// Page: of kind "workspace" for those, with the id "" when it is closed
	// to the reader or gone.
	Page        pageRefView           `json:"page"`
	ProjectID   *string               `json:"projectId,omitempty"`
	ProjectName string                `json:"projectName,omitempty"`
	CreatedAt   time.Time             `json:"createdAt"`
	Read        bool                  `json:"read"`
	EventRev    int                   `json:"eventRev"`
	EventDetail *store.FollowedDetail `json:"eventDetail,omitempty"`
}

func noticeResponse(n store.Notice, agent bool) noticeView {
	page := pageRefView{Kind: string(n.Page), ID: n.PageID.String(), Title: n.Title}
	if n.PageID == uuid.Nil {
		page.ID = ""
	}
	detail := n.EventDetail
	if agent && detail != nil {
		// Bookmarks are human-only; strip personal bookmark attribution for agent tokens.
		cp := *detail
		cp.ViaNodeID, cp.ViaTitle = nil, ""
		detail = &cp
	}
	return noticeView{ID: n.ID.String(), Kind: n.Kind, FromID: n.SenderID.String(), From: n.SenderName, To: n.ToName, Note: n.Note,
		Page: page, ProjectID: idString(n.ProjectID), ProjectName: n.ProjectName,
		CreatedAt: n.CreatedAt, Read: n.ReadAt != nil, EventRev: n.EventRev, EventDetail: detail}
}

type alertsView struct {
	// Urgent: requests to the caller, open until the task is finished.
	Urgent []noticeView `json:"urgent"`
	// Late: the caller's own late tasks. LateRead: marked as read today.
	Late     []deadlineView `json:"late"`
	LateRead bool           `json:"lateRead"`
	// Answers: dates that wait for the caller's word.
	Answers []deadlineView `json:"answers"`
	Quiet   []noticeView   `json:"quiet"`
	// HiddenFollowedUnread: unread followed_update rows beyond the 50-row cap.
	HiddenFollowedUnread int `json:"hiddenFollowedUnread"`
	// Sent: the caller's own open urgent requests.
	Sent []noticeView `json:"sent"`
	// Asked: ids of the closed pages the caller asked for, not answered yet.
	Asked []string `json:"asked"`
}

func (s *Server) handleListAlerts(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	agent := isAgentToken(r)
	snap, err := s.store.ListNoticesSnapshot(r.Context(), userID)
	if err != nil {
		s.writeStoreError(w, "list alerts", err, nil)
		return
	}
	notices, lateRead := snap.Notices, snap.OverdueRead
	asked, err := s.store.AskedAccess(r.Context(), userID)
	if err != nil {
		s.writeStoreError(w, "list alerts", err, nil)
		return
	}
	items, err := s.store.ListDeadlines(r.Context(), userID, store.DeadlineFilter{})
	if err != nil {
		s.writeStoreError(w, "list alerts", err, nil)
		return
	}
	out := alertsView{Urgent: []noticeView{}, Late: []deadlineView{}, LateRead: true, Answers: []deadlineView{}, Quiet: []noticeView{}, HiddenFollowedUnread: snap.HiddenFollowedUnread, Sent: []noticeView{}, Asked: []string{}}
	for _, id := range asked {
		out.Asked = append(out.Asked, id.String())
	}
	for _, n := range notices {
		switch {
		case n.Kind != "urgent":
			out.Quiet = append(out.Quiet, noticeResponse(n, agent))
		case n.UserID == userID:
			out.Urgent = append(out.Urgent, noticeResponse(n, agent))
		default:
			out.Sent = append(out.Sent, noticeResponse(n, agent))
		}
	}
	for _, it := range items {
		here := s.now().In(roadmaptime.Zone(it.Node.Zone))
		if d := daysLeft(it.Node, here); d != nil && *d < 0 && it.InCharge != nil && *it.InCharge == userID {
			out.Late = append(out.Late, deadlineResponse(it, here))
			if lateRead == nil || lateRead.In(here.Location()).Format(time.DateOnly) < here.Format(time.DateOnly) {
				out.LateRead = false
			}
		}
		if it.Node.Agreement != nil && it.Node.Agreement.Answer != "" {
			out.Answers = append(out.Answers, deadlineResponse(it, here))
		}
	}
	httpx.WriteJSON(w, http.StatusOK, out)
}

// handleReadAlertsBatch performs a bounded, revision-checked bulk mark-read
// scoped to "direct" or "followed_update" so unseen >50-capped rows, other
// kinds, and concurrently updated revisions are never wiped.
func (s *Server) handleReadAlertsBatch(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	var req struct {
		Kind  string `json:"kind"`
		Items []struct {
			ID       string `json:"id"`
			EventRev int    `json:"eventRev"`
		} `json:"items"`
	}
	if err := httpx.DecodeJSON(r, &req); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid request body", "", nil)
		return
	}
	if req.Kind != "direct" && req.Kind != "followed_update" {
		httpx.WriteError(w, http.StatusBadRequest, "kind must be direct or followed_update", "", nil)
		return
	}
	if len(req.Items) == 0 || len(req.Items) > 100 {
		httpx.WriteError(w, http.StatusBadRequest, "items must contain 1 to 100 alerts", "", nil)
		return
	}
	seen := make(map[uuid.UUID]struct{}, len(req.Items))
	batch := make([]store.NoticeReadItem, 0, len(req.Items))
	for _, it := range req.Items {
		id, err := uuid.Parse(it.ID)
		if err != nil || it.EventRev < 1 || it.EventRev > math.MaxInt32 {
			httpx.WriteError(w, http.StatusBadRequest, "each item requires a valid id and positive int32 eventRev", "", nil)
			return
		}
		if _, dup := seen[id]; dup {
			httpx.WriteError(w, http.StatusBadRequest, "duplicate alert id in items", "", nil)
			return
		}
		seen[id] = struct{}{}
		batch = append(batch, store.NoticeReadItem{ID: id, EventRev: it.EventRev})
	}
	applied, skipped, err := s.store.ReadNoticesScoped(r.Context(), userID, req.Kind, batch)
	if err != nil {
		s.writeStoreError(w, "read alerts batch", err, nil)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]int{"applied": applied, "skipped": skipped})
}

// handleReadAlert marks one message as read, or `late` (until tomorrow).
// Unbounded `quiet` bulk reads are refused in favor of POST /api/v1/alerts/read.
func (s *Server) handleReadAlert(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	var err error
	switch r.PathValue("id") {
	case "late":
		err = s.store.ReadOverdue(r.Context(), userID)
	case "quiet":
		httpx.WriteError(w, http.StatusBadRequest, "upgrade required: use POST /api/v1/alerts/read with explicit items and eventRev", "bulk_read_scoped", nil)
		return
	default:
		id, ok := pathUUID(w, r, "id")
		if !ok {
			return
		}
		if raw := r.URL.Query().Get("rev"); raw != "" {
			rev, parseErr := strconv.Atoi(raw)
			if parseErr != nil || rev < 1 || rev > math.MaxInt32 {
				httpx.WriteError(w, http.StatusBadRequest, "invalid rev", "", nil)
				return
			}
			err = s.store.ReadNotice(r.Context(), userID, id, rev)
		} else {
			err = s.store.ReadNotice(r.Context(), userID, id)
		}
	}
	if errors.Is(err, store.ErrNoticeChanged) {
		httpx.WriteError(w, http.StatusConflict, err.Error(), "notice_changed", nil)
		return
	}
	if err != nil {
		s.writeStoreError(w, "read alert", err, errMsgs{store.ErrNotFound: "alert not found"})
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]bool{"ok": true})
}

func (s *Server) handleAskUrgently(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	nid, ok := pathUUID(w, r, "nid")
	if !ok || s.agentRootRefuses(w, r, &nid) {
		return
	}
	var req struct {
		Reason string `json:"reason"`
	}
	if err := httpx.DecodeJSON(r, &req); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid request body", "", nil)
		return
	}
	reason := strings.TrimSpace(req.Reason)
	if reason == "" || tooLong(reason, 500) {
		httpx.WriteError(w, http.StatusBadRequest, "say why it is urgent in reason (max 500 characters)", "", nil)
		return
	}
	n, err := s.store.AskUrgently(r.Context(), userID, nid, reason)
	if err != nil {
		s.writeStoreError(w, "ask urgently", err, errMsgs{store.ErrNotFound: "node not found"})
		return
	}
	httpx.WriteJSON(w, http.StatusCreated, noticeResponse(*n, isAgentToken(r)))
}

func (s *Server) handleWithdrawUrgent(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	nid, ok := pathUUID(w, r, "nid")
	if !ok {
		return
	}
	if err := s.store.WithdrawUrgent(r.Context(), userID, nid); err != nil {
		s.writeStoreError(w, "withdraw urgent request", err, errMsgs{store.ErrNotFound: "you have no open urgent request for this task"})
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]bool{"ok": true})
}

// handleRefuseAccess is "not now" to a request for access.
func (s *Server) handleRefuseAccess(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	id, ok := pathUUID(w, r, "id")
	if !ok {
		return
	}
	if err := s.store.RefuseAccess(r.Context(), userID, id); err != nil {
		s.writeStoreError(w, "refuse access", err, errMsgs{store.ErrNotFound: "alert not found"})
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]bool{"ok": true})
}

// handleAskAccess answers the same for a closed page and one that is not there.
func (s *Server) handleAskAccess(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	id, ok := pathUUID(w, r, "pid")
	if !ok {
		return
	}
	var req struct {
		Note string `json:"note"`
	}
	if err := httpx.DecodeJSON(r, &req); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid request body", "", nil)
		return
	}
	note := strings.TrimSpace(req.Note)
	if tooLong(note, 500) {
		httpx.WriteError(w, http.StatusBadRequest, "note is at most 500 characters", "", nil)
		return
	}
	if err := s.store.AskAccess(r.Context(), userID, pageKind(r), id, note); err != nil {
		s.writeStoreError(w, "ask for access", err, nil)
		return
	}
	httpx.WriteJSON(w, http.StatusAccepted, map[string]bool{"ok": true})
}
