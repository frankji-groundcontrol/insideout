package api

import (
	"net/http"

	"github.com/frankji-groundcontrol/insideout/server/internal/httpx"
	"github.com/frankji-groundcontrol/insideout/server/internal/store"
	"github.com/google/uuid"
)

// planNodeView is a drafted roadmap tree the client can show and send back
// unchanged. Nothing here is a stored node.
type planNodeView struct {
	Title       string         `json:"title"`
	Description string         `json:"description,omitempty"`
	Section     string         `json:"section,omitempty"` // the PRD section it comes from
	Children    []planNodeView `json:"children,omitempty"`
}

func planNodeResponse(n store.RoadmapPlanNode) planNodeView {
	v := planNodeView{Title: n.Title, Description: n.Description, Section: n.Section}
	if len(n.Children) > 0 {
		v.Children = make([]planNodeView, len(n.Children))
		for i, c := range n.Children {
			v.Children[i] = planNodeResponse(c)
		}
	}
	return v
}

func planNodeFromView(v planNodeView) store.RoadmapPlanNode {
	n := store.RoadmapPlanNode{Title: v.Title, Description: v.Description, Section: v.Section}
	if len(v.Children) > 0 {
		n.Children = make([]store.RoadmapPlanNode, len(v.Children))
		for i, c := range v.Children {
			n.Children[i] = planNodeFromView(c)
		}
	}
	return n
}

// loadBuildablePrd loads the PRD a build reads and refuses one that is not
// approved (rv5-PARB-01): REST, CLI, MCP and web all meet the admin's review
// gate here. It writes nothing; only the confirm creates a project.
func (s *Server) loadBuildablePrd(w http.ResponseWriter, r *http.Request, userID, prdID uuid.UUID) (*store.Prd, bool) {
	prd, err := s.store.GetPrdForMember(r.Context(), prdID, userID)
	if err != nil {
		s.writeStoreError(w, "get prd", err, errMsgs{store.ErrNotFound: "prd not found"})
		return nil, false
	}
	if prd.Status != "approved" {
		httpx.WriteError(w, http.StatusConflict, "only an approved PRD can be built into a roadmap", "prd_not_approved", nil)
		return nil, false
	}
	return prd, true
}

const (
	prdBuildDenied    = "only the PRD's author or a workspace admin can build it"
	planReplaceDenied = "only the project owner or a workspace admin can change the roadmap"
)

// mayBuildPrd refuses, before a model is paid for, whoever the confirm would
// refuse: a first build is the author's or an admin's, a rebuild a plan writer's.
func (s *Server) mayBuildPrd(w http.ResponseWriter, r *http.Request, userID uuid.UUID, prd *store.Prd) bool {
	if prd.ProjectID != nil {
		project, err := s.store.GetProjectForMember(r.Context(), *prd.ProjectID, userID)
		if err != nil {
			s.writeStoreError(w, "get project for build", err, nil)
			return false
		}
		if !project.CanWritePlan {
			httpx.WriteError(w, http.StatusForbidden, planReplaceDenied, "", nil)
		}
		return project.CanWritePlan
	}
	if prd.AuthorID == userID {
		return true
	}
	ws, err := s.store.GetWorkspaceForMember(r.Context(), prd.WorkspaceID, userID)
	if err != nil {
		s.writeStoreError(w, "get workspace for build", err, nil)
		return false
	}
	if ws.MyRole != "admin" {
		httpx.WriteError(w, http.StatusForbidden, prdBuildDenied, "", nil)
	}
	return ws.MyRole == "admin"
}

// ensureBuildProject returns the project a confirmed build writes into,
// creating and linking it on the first build, which only the PRD's author or
// a workspace admin may do (rv5-FEAT-01).
func (s *Server) ensureBuildProject(w http.ResponseWriter, r *http.Request, userID, prdID uuid.UUID) (*store.Project, bool) {
	project, err := s.store.EnsureProjectForPrd(r.Context(), userID, prdID)
	if err != nil {
		s.writeStoreError(w, "ensure project for prd", err, errMsgs{store.ErrForbidden: prdBuildDenied})
		return nil, false
	}
	return project, true
}
