package api

import (
	"errors"
	"net/http"

	"github.com/frankji-groundcontrol/insideout/server/internal/httpx"
	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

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
