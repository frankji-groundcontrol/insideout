package api

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"time"

	"github.com/frankji-groundcontrol/insideout/server/internal/httpx"
	"github.com/frankji-groundcontrol/insideout/server/internal/presence"
	"github.com/frankji-groundcontrol/insideout/server/internal/store"
	"github.com/google/uuid"
)

// Real-time canvas presence: connecting to the stream registers the
// viewer (auth identity + a per-tab client id); every change pushes a
// full pruned snapshot; disconnect leaves. The snapshot endpoint feeds
// CLI/MCP the same truth.
func (s *Server) registerPresenceRoutes(mux *http.ServeMux) {
	mux.HandleFunc("GET /api/v1/projects/{pid}/presence", s.requireAuth(s.handlePresenceList))
	mux.HandleFunc("GET /api/v1/projects/{pid}/presence/stream", s.requireAuth(s.handlePresenceStream))
	mux.HandleFunc("POST /api/v1/projects/{pid}/cursor", s.requireAuth(s.handleCursor))
}

// mayMeet allows someone who can open the project to see who is in it. Holding
// one task inside is not enough.
func (s *Server) mayMeet(ctx context.Context, pid, userID uuid.UUID) error {
	p, err := s.store.GetProjectForMember(ctx, pid, userID)
	if err == nil && p.Access == store.AccessNone {
		return store.ErrNotFound
	}
	return err
}

// maxClientIDRunes caps the caller-chosen part of a presence key.
const maxClientIDRunes = 64

// presenceKey is the registry key of one viewer tab. The client id comes from
// the query string, so the key also carries the authenticated user: two
// members who send the same id are two sessions, and neither can overwrite or
// evict the other. No client id keeps the bare user id, which is what callers
// that predate the parameter get.
func presenceKey(userID uuid.UUID, client string) string {
	if client == "" {
		return userID.String()
	}
	if r := []rune(client); len(r) > maxClientIDRunes {
		client = string(r[:maxClientIDRunes])
	}
	return userID.String() + ":" + client
}

func (s *Server) handlePresenceList(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	pid, ok := pathUUID(w, r, "pid")
	if !ok {
		return
	}
	if err := s.mayMeet(r.Context(), pid, userID); err != nil {
		s.writeStoreError(w, "presence: get project", err, presenceProjectMsgs)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, s.presence.List(pid.String()))
}

// handleCursor moves this session's canvas cursor (ephemeral broadcast
// to presence stream subscribers).
func (s *Server) handleCursor(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	pid, ok := pathUUID(w, r, "pid")
	if !ok {
		return
	}
	if !s.cursors.allow(userID, s.now()) {
		w.Header().Set("Retry-After", "1")
		httpx.WriteError(w, http.StatusTooManyRequests, "too many cursor updates", "app_throttle", nil)
		return
	}
	if err := s.mayMeet(r.Context(), pid, userID); err != nil {
		s.writeStoreError(w, "presence: get project", err, presenceProjectMsgs)
		return
	}
	var req struct {
		X float64 `json:"x"`
		Y float64 `json:"y"`
	}
	if err := httpx.DecodeJSON(r, &req); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid request body", "", nil)
		return
	}
	name := s.presenceName(r, userID)
	s.presence.Cursor(pid.String(), presenceKey(userID, r.URL.Query().Get("client")), name, req.X, req.Y)
	w.WriteHeader(http.StatusNoContent)
}

func (s *Server) handlePresenceStream(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	pid, ok := pathUUID(w, r, "pid")
	if !ok {
		return
	}
	if err := s.mayMeet(r.Context(), pid, userID); err != nil {
		s.writeStoreError(w, "presence: get project", err, presenceProjectMsgs)
		return
	}
	release, ok := s.takeStreamSlot(w, userID, pid)
	if !ok {
		return
	}
	defer release()
	flusher, canFlush := w.(http.Flusher)
	if !canFlush {
		httpx.WriteError(w, http.StatusInternalServerError, "streaming unsupported", "", nil)
		return
	}
	w.Header().Set("Content-Type", "text/event-stream")
	w.Header().Set("Cache-Control", "no-cache")
	s.streamPresence(w, r, flusher, userID, pid)
}

// presenceName is the name a viewer shows under: their username, else the
// start of their id.
func (s *Server) presenceName(r *http.Request, userID uuid.UUID) string {
	if u, err := s.store.GetUserByID(r.Context(), userID); err == nil && u.Username != "" {
		return u.Username
	}
	return userID.String()[:8]
}

// streamPresence registers the viewer and pushes the project's presence
// snapshots and the other viewers' cursors until the request ends, the server
// shuts down, or a heartbeat finds the viewer no longer allowed.
func (s *Server) streamPresence(w http.ResponseWriter, r *http.Request, flusher http.Flusher, userID, pid uuid.UUID) {
	key := presenceKey(userID, r.URL.Query().Get("client"))
	name := s.presenceName(r, userID)
	updates, cancel := s.presence.Subscribe(pid.String())
	defer cancel()
	cursorCh, cancelCursors := s.presence.SubscribeCursors(pid.String())
	defer cancelCursors()
	writeSnapshot := func(entries []presence.Entry) {
		raw, _ := json.Marshal(entries)
		httpx.ArmWriteDeadline(w, httpx.SSEWriteTimeout)
		fmt.Fprintf(w, "event: presence\ndata: %s\n\n", raw)
		flusher.Flush()
	}

	// Registering is itself the first change: subscribers (including
	// this one) receive the snapshot with us in it.
	s.presence.Touch(pid.String(), key, userID.String(), name)
	writeSnapshot(s.presence.List(pid.String()))

	heartbeat := time.NewTicker(streamHeartbeat)
	defer heartbeat.Stop()
	for {
		select {
		case <-r.Context().Done():
			s.presence.Leave(pid.String(), key)
			return
		case <-s.streamsCtx.Done():
			s.presence.Leave(pid.String(), key)
			return
		case entries, okCh := <-updates:
			if !okCh {
				return
			}
			writeSnapshot(entries)
		case ev, okEv := <-cursorCh:
			if !okEv {
				return
			}
			if ev.SessionID == key {
				continue // the viewer's own pointer: the client already knows where it is
			}
			if raw, err := json.Marshal(ev); err == nil {
				httpx.ArmWriteDeadline(w, httpx.SSEWriteTimeout)
				fmt.Fprintf(w, "event: cursor\ndata: %s\n\n", raw)
				flusher.Flush()
			}
		case <-heartbeat.C:
			if !s.streamStillAllowed(r, userID, pid) || errors.Is(s.mayMeet(r.Context(), pid, userID), store.ErrNotFound) {
				s.presence.Leave(pid.String(), key)
				return
			}
			// The ping doubles as this session's heartbeat refresh.
			s.presence.Touch(pid.String(), key, userID.String(), name)
			httpx.ArmWriteDeadline(w, httpx.SSEWriteTimeout)
			fmt.Fprint(w, ": ping\n\n")
			flusher.Flush()
		}
	}
}

// presenceProjectMsgs is what the presence routes say when the project read
// before them fails.
var presenceProjectMsgs = errMsgs{
	store.ErrNotFound:  "project not found",
	store.ErrForbidden: "you must be a member of this workspace",
}
