package api

import (
	"net/http"
	"strconv"

	"github.com/frankji-groundcontrol/insideout/server/internal/httpx"
	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

// handleRestoreRevision answers the PRD with the text of an earlier revision.
func (s *Server) handleRestoreRevision(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	pid, ok := pathUUID(w, r, "id")
	if !ok {
		return
	}
	revision, err := strconv.ParseInt(r.PathValue("revision"), 10, 32)
	if err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid revision", "", nil)
		return
	}
	prd, err := s.store.GetPrdForMember(r.Context(), pid, userID)
	if err != nil {
		s.writeStoreError(w, "get prd to restore", err, errMsgs{store.ErrNotFound: "PRD not found"})
		return
	}
	// As for any edit. The write below refuses a PRD approved since this read.
	if isAgentToken(r) && prd.Status == "approved" {
		httpx.WriteError(w, http.StatusForbidden,
			"this PRD is approved: an agent token cannot change it, file a proposal (propose) instead", "prd_approved", nil)
		return
	}
	restored, err := s.store.RestoreRevision(r.Context(), userID, pid, int(revision), prd.UpdatedAt)
	if err != nil {
		s.writePrdWriteError(w, "restore revision", err, errMsgs{
			store.ErrNotFound:  "this PRD has no such revision",
			store.ErrForbidden: prdEditRequired,
			store.ErrConflict:  "this PRD was just changed — refresh and try again",
		})
		return
	}
	httpx.WriteJSON(w, http.StatusOK, prdResponse(*restored))
}
