package api

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"io"
	"net/http"
	"time"
	"unicode/utf8"

	"github.com/frankji-groundcontrol/insideout/server/internal/httpx"
	"github.com/google/uuid"
)

const (
	idempotencyHeader = "Idempotency-Key"
	maxKeyRunes       = 200
	// maxKeptBody is also the CHECK of kept_answers.body.
	maxKeptBody = 256 << 10
)

// neverKept lists the POST routes whose key is ignored besides deadlineExempt:
// the answer is a secret that nothing else stores in clear, or a model's work.
var neverKept = map[string]bool{
	"POST /api/v1/agent/token":            true,
	"POST /api/v1/admin/invitations":      true, // a second one replaces the first
	"POST /api/v1/conversations/{id}/web": true,
}

// answerOnce runs next once per Idempotency-Key of a user. A repeat of the same
// request gets the first answer again; while the first still runs it gets 409
// request_running, and another request under the same key 422. requireAuth calls
// it, so it covers every signed-in POST. Without the header nothing changes.
//
// The write and the storing of its answer are two transactions. When the process
// dies between them, or the storing fails, the key stays claimed without an
// answer, and after a minute (abandonedClaim) a repeat runs again. That can make
// the duplicate this is against. The other choice, refusing for good, would lose
// what the person wrote whenever the process died before the write, and a
// duplicate can be seen and deleted.
//
// Only a success is kept. A refusal wrote nothing, and its reason may be gone at
// the next try. A 5xx frees the key as well, though a handler that failed after
// its commit has written: rare, and the same choice as above.
func (s *Server) answerOnce(w http.ResponseWriter, r *http.Request, next http.HandlerFunc) {
	key := r.Header.Get(idempotencyHeader)
	if key == "" || r.Method != http.MethodPost || neverKept[r.Pattern] || deadlineExempt[r.Pattern] {
		next(w, r)
		return
	}
	if tooLong(key, maxKeyRunes) || !utf8.ValidString(key) {
		httpx.WriteError(w, http.StatusBadRequest, "Idempotency-Key is too long or unreadable", "idempotency_key_invalid", nil)
		return
	}
	body, err := io.ReadAll(r.Body)
	if err != nil {
		// Too big or cut off: the handler meets the same error and answers it.
		r.Body = io.NopCloser(io.MultiReader(bytes.NewReader(body), r.Body))
		next(w, r)
		return
	}
	r.Body = io.NopCloser(bytes.NewReader(body))
	sum := sha256.Sum256(append([]byte(r.URL.RequestURI()+"\n"), body...))
	hash := hex.EncodeToString(sum[:])

	userID, _ := UserID(r.Context())
	kept, err := s.store.ClaimKey(r.Context(), userID, key, hash)
	switch {
	case err != nil:
		s.writeStoreError(w, "claim idempotency key", err, nil)
	case kept == nil:
		s.answerFirst(w, r, next, userID, key)
	case kept.RequestHash != hash:
		httpx.WriteError(w, http.StatusUnprocessableEntity, "this Idempotency-Key belongs to another request", "idempotency_key_reused", nil)
	case kept.Status == 0:
		httpx.WriteError(w, http.StatusConflict, "the first request with this Idempotency-Key is still running; repeat it in a moment", "request_running", nil)
	case kept.Body == nil:
		httpx.WriteError(w, http.StatusConflict, "this was done already; read it again", "already_done", nil)
	default:
		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(kept.Status)
		_, _ = io.WriteString(w, *kept.Body)
	}
}

// answerFirst runs the request that claimed key and stores its answer before
// sending it. The request goes on when its caller hangs up: a cut connection is
// what the repeat comes after.
func (s *Server) answerFirst(w http.ResponseWriter, r *http.Request, next http.HandlerFunc, userID uuid.UUID, key string) {
	whole := context.WithoutCancel(r.Context())
	ctx, cancel := context.WithTimeout(whole, requestDeadline)
	defer cancel()
	held := &heldAnswer{ResponseWriter: w, status: http.StatusInternalServerError}
	defer func() { // deferred, so that a panic gives the key back too
		ctx, cancel := context.WithTimeout(whole, 5*time.Second)
		defer cancel()
		var err error
		if held.status >= http.StatusBadRequest {
			err = s.store.ReleaseKey(ctx, userID, key)
		} else {
			var body *string
			if held.body.Len() <= maxKeptBody {
				text := held.body.String()
				body = &text
			}
			err = s.store.KeepAnswer(ctx, userID, key, held.status, body)
		}
		if err != nil {
			s.log.Error("keep answer", "error", err, "path", r.URL.Path)
		}
		if held.wrote {
			w.WriteHeader(held.status)
			_, _ = w.Write(held.body.Bytes())
		}
	}()
	next(held, r.WithContext(ctx))
}

// heldAnswer keeps an answer back until it is stored.
type heldAnswer struct {
	http.ResponseWriter
	status int
	wrote  bool
	body   bytes.Buffer
}

func (h *heldAnswer) WriteHeader(status int) {
	if !h.wrote {
		h.status, h.wrote = status, true
	}
}

func (h *heldAnswer) Write(b []byte) (int, error) {
	h.WriteHeader(http.StatusOK)
	return h.body.Write(b)
}
