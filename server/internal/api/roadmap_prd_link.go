package api

import (
	"net/http"

	"github.com/google/uuid"

	"github.com/frankji-groundcontrol/insideout/server/internal/httpx"
	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

// The PRD section a task comes from (docs/architecture/roadmap-tree.md, "PRD
// links").

// prdLinkView is on a node only for a caller who can open the PRD.
type prdLinkView struct {
	PrdID   string `json:"prdId"`
	Title   string `json:"title"`
	Section string `json:"section"`
	// Changed: a commit after the link was made, or last checked, changed the
	// section's text.
	Changed bool `json:"changed"`
}

func prdLinkResponse(l *store.PrdLink) *prdLinkView {
	if l == nil {
		return nil
	}
	return &prdLinkView{PrdID: l.PrdID.String(), Title: l.Title, Section: l.Section, Changed: l.Changed}
}

type prdLinkTextView struct {
	prdLinkView
	// Text is the section as last committed, or as written when the PRD has no
	// commit; before is the text the task was linked at, when that differs.
	Text     string  `json:"text"`
	Before   *string `json:"before,omitempty"`
	Revision *int    `json:"revision,omitempty"`
}

// handleNodePrd answers the PRD text behind a task. A task with no link, and
// one whose PRD the caller cannot open, are both 404.
func (s *Server) handleNodePrd(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	nid, ok := pathUUID(w, r, "nid")
	if !ok {
		return
	}
	t, err := s.store.ReadNodePrd(r.Context(), userID, nid)
	if err != nil {
		s.writeStoreError(w, "read node prd", err, errMsgs{store.ErrNotFound: "no PRD you can open is linked to this node"})
		return
	}
	httpx.WriteJSON(w, http.StatusOK, prdLinkTextView{prdLinkView: *prdLinkResponse(&t.PrdLink), Text: t.Text, Before: t.Before, Revision: t.Revision})
}

type prdTaskView struct {
	ID          string  `json:"id"`
	ProjectID   string  `json:"projectId"`
	ProjectName string  `json:"projectName"`
	Title       string  `json:"title"`
	Status      string  `json:"status"`
	Section     string  `json:"section"`
	OwnerName   string  `json:"ownerName,omitempty"`
	Deadline    *string `json:"deadline,omitempty"`
	Changed     bool    `json:"changed"`
}

// handlePrdTasks lists the tasks linked to a PRD's sections that the caller
// can open.
func (s *Server) handlePrdTasks(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	id, ok := pathUUID(w, r, "id")
	if !ok {
		return
	}
	tasks, err := s.store.ListPrdTasks(r.Context(), userID, id)
	if err != nil {
		s.writeStoreError(w, "list prd tasks", err, errMsgs{store.ErrNotFound: "prd not found"})
		return
	}
	out := make([]prdTaskView, len(tasks))
	for i, t := range tasks {
		out[i] = prdTaskView{ID: t.ID.String(), ProjectID: t.ProjectID.String(), ProjectName: t.ProjectName, Title: t.Title,
			Status: t.Status, Section: t.Section, OwnerName: t.OwnerName, Deadline: rfc3339(t.Deadline), Changed: t.Changed}
	}
	httpx.WriteJSON(w, http.StatusOK, out)
}

// prdLinkFields reads the link of an update request, answering it (and false)
// when it is malformed. The store checks the PRD and the section.
func prdLinkFields(w http.ResponseWriter, req updateRoadmapNodeRequest, fields *store.RoadmapNodeFields) bool {
	fields.PrdSection = req.PrdSection
	if req.PrdID == nil {
		return true
	}
	id, err := uuid.Parse(*req.PrdID)
	if err != nil || req.PrdSection == nil {
		httpx.WriteError(w, http.StatusBadRequest, "prdId must be a PRD id, sent with prdSection", "", nil)
		return false
	}
	fields.PrdID = &id
	return true
}
