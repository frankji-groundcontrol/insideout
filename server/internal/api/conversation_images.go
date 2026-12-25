package api

import (
	"bytes"
	"errors"
	"image/jpeg"
	"io"
	"net/http"
	"sync"

	"github.com/google/uuid"

	"github.com/frankji-groundcontrol/insideout/server/internal/httpx"
	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

const (
	maxPictureBytes = 1 << 20 // the CHECK on agent_images.data, and maxBodyBytes
	maxPictureSide  = 2048    // pixels; the browser sends at most 1600
	maxPictureScans = 64      // a progressive JPEG has about ten
)

var (
	errPictureTooBig     = errors.New("picture too big")
	errPictureUnreadable = errors.New("not a readable JPEG")
)

// The pictures of a coach chat. The page uploads one before the message it
// belongs to is sent, and fetches those of the transcript.
func (s *Server) registerConversationImageRoutes(mux *http.ServeMux) {
	mux.HandleFunc("POST /api/v1/conversations/{id}/images", s.requireAuth(s.handleAddImage))
	mux.HandleFunc("GET /api/v1/conversations/{id}/images/{imageId}", s.requireAuth(s.handleGetImage))
}

func (s *Server) handleAddImage(w http.ResponseWriter, r *http.Request) {
	conv := s.ownConversation(w, r)
	if conv == nil {
		return
	}
	raw, err := io.ReadAll(r.Body)
	var tooBig *http.MaxBytesError
	if err != nil && !errors.As(err, &tooBig) {
		httpx.WriteError(w, http.StatusBadRequest, "invalid request body", "", nil)
		return
	}
	var clean []byte
	var width, height int
	if err == nil {
		clean, width, height, err = cleanJPEG(raw)
	}
	switch {
	case errors.Is(err, errPictureUnreadable):
		httpx.WriteError(w, http.StatusUnsupportedMediaType, "this is not a JPEG picture", "picture_unreadable", nil)
		return
	case err != nil:
		httpx.WriteError(w, http.StatusRequestEntityTooLarge, "picture too big (max 1 MB and 2048 pixels a side)", "picture_too_big", nil)
		return
	}
	img, err := s.store.InsertAgentImage(r.Context(), conv.UserID, conv.ID, clean, width, height)
	if err != nil {
		s.writeStoreError(w, "add picture", err, errMsgs{store.ErrNotFound: "conversation not found"})
		return
	}
	httpx.WriteJSON(w, http.StatusCreated, img)
}

// decodingPicture lets one picture be opened at a time: a progressive one of the
// largest size takes about 50 MB while it is.
var decodingPicture sync.Mutex

// cleanJPEG writes the picture anew, so that nothing but its pixels is stored:
// no location, no camera data, nothing hidden in the file. The turn that camera
// data may ask for is lost too; the browser applies it before the upload.
func cleanJPEG(raw []byte) (clean []byte, width, height int, err error) {
	if http.DetectContentType(raw) != "image/jpeg" {
		return nil, 0, 0, errPictureUnreadable
	}
	size, err := jpeg.DecodeConfig(bytes.NewReader(raw))
	if err != nil || size.Width < 1 || size.Height < 1 {
		return nil, 0, 0, errPictureUnreadable
	}
	if size.Width > maxPictureSide || size.Height > maxPictureSide {
		return nil, 0, 0, errPictureTooBig
	}
	// Each scan costs a pass over the whole picture, and can be a few bytes long.
	if bytes.Count(raw, []byte{0xFF, 0xDA}) > maxPictureScans {
		return nil, 0, 0, errPictureUnreadable
	}
	decodingPicture.Lock()
	defer decodingPicture.Unlock()
	img, err := jpeg.Decode(bytes.NewReader(raw))
	if err != nil {
		return nil, 0, 0, errPictureUnreadable
	}
	var out bytes.Buffer
	if err := jpeg.Encode(&out, img, &jpeg.Options{Quality: 85}); err != nil {
		return nil, 0, 0, errPictureUnreadable
	}
	if out.Len() > maxPictureBytes {
		return nil, 0, 0, errPictureTooBig
	}
	return out.Bytes(), size.Width, size.Height, nil
}

func (s *Server) handleGetImage(w http.ResponseWriter, r *http.Request) {
	conv := s.ownConversation(w, r)
	if conv == nil {
		return
	}
	id, ok := pathUUID(w, r, "imageId")
	if !ok {
		return
	}
	data, err := s.store.GetAgentImages(r.Context(), conv.UserID, conv.ID, []uuid.UUID{id})
	if err == nil && data[id] == nil {
		err = store.ErrNotFound
	}
	if err != nil {
		s.writeStoreError(w, "get picture", err, errMsgs{store.ErrNotFound: "picture not found"})
		return
	}
	w.Header().Set("Content-Type", "image/jpeg")
	w.Header().Set("Cache-Control", "private, no-store")
	_, _ = w.Write(data[id])
}
