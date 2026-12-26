package api

import (
	"context"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/frankji-groundcontrol/insideout/server/internal/config"
	"github.com/google/uuid"
)

// post is one POST of as with key, on ctx.
func (w *routeWorld) post(ctx context.Context, as routeUser, key, path, body string) (int, string) {
	r := httptest.NewRequest(http.MethodPost, path, strings.NewReader(body)).WithContext(ctx)
	r.Header.Set("Authorization", "Bearer "+as.token)
	if key != "" {
		r.Header.Set(idempotencyHeader, key)
	}
	rec := httptest.NewRecorder()
	w.h.ServeHTTP(rec, r)
	return rec.Code, rec.Body.String()
}

// ideas counts as's ideas called title.
func (w *routeWorld) ideas(t *testing.T, as routeUser, title string) int {
	t.Helper()
	n := 0
	for _, i := range decodeAs[[]ideaView](t, w.must(t, as, "GET", w.ws()+"/ideas", "", http.StatusOK)) {
		if i.Title == title {
			n++
		}
	}
	return n
}

func TestAnswerOnce_ARepeatGetsTheFirstAnswer(t *testing.T) {
	w := newCoverageWorld(t)
	ctx := context.Background()
	path, body, key := w.ws()+"/ideas", `{"title":"once","content":"x"}`, uuid.NewString()

	status, first := w.post(ctx, w.owner, key, path, body)
	expect(t, "first", status, first, http.StatusCreated)
	status, again := w.post(ctx, w.owner, key, path, body)
	expect(t, "repeat", status, again, http.StatusCreated)
	if again != first {
		t.Errorf("repeat answered %s, want the first answer %s", again, first)
	}
	if n := w.ideas(t, w.owner, "once"); n != 1 {
		t.Fatalf("%d ideas after a repeat, want 1", n)
	}

	status, resp := w.post(ctx, w.owner, key, path, `{"title":"other","content":"x"}`)
	expect(t, "same key, other body", status, resp, http.StatusUnprocessableEntity)
	if !strings.Contains(resp, `"idempotency_key_reused"`) {
		t.Errorf("body %s, want the code idempotency_key_reused", resp)
	}

	// The key is the user's own; another key and no key are new requests.
	status, resp = w.post(ctx, w.member, key, path, body)
	expect(t, "the same key of someone else", status, resp, http.StatusCreated)
	if resp == first || w.ideas(t, w.member, "once") != 1 {
		t.Error("a key of one user answered another")
	}
	w.post(ctx, w.owner, uuid.NewString(), path, body)
	w.post(ctx, w.owner, "", path, body)
	if n := w.ideas(t, w.owner, "once"); n != 3 {
		t.Errorf("%d ideas after a new key and none, want 3", n)
	}

	status, resp = w.post(ctx, w.owner, strings.Repeat("k", maxKeyRunes+1), path, body)
	expect(t, "a key too long", status, resp, http.StatusBadRequest)
}

func TestAnswerOnce_TwoAtOnceMakeOne(t *testing.T) {
	w := newCoverageWorld(t)
	key := uuid.NewString()
	var wg sync.WaitGroup
	codes := make([]int, 6)
	for i := range codes {
		wg.Go(func() {
			codes[i], _ = w.post(context.Background(), w.owner, key, w.ws()+"/ideas", `{"title":"race","content":"x"}`)
		})
	}
	wg.Wait()
	created := 0
	for _, c := range codes {
		if c == http.StatusCreated {
			created++
		} else if c != http.StatusConflict {
			t.Errorf("status %d, want 201 or 409", c)
		}
	}
	if n := w.ideas(t, w.owner, "race"); n != 1 || created == 0 {
		t.Fatalf("%d ideas and %d successes, want 1 and at least 1", n, created)
	}
}

// A refusal is not kept: its reason may be gone at the next try.
func TestAnswerOnce_ARefusalIsTriedAgain(t *testing.T) {
	w := newCoverageWorld(t)
	ctx, key := context.Background(), uuid.NewString()
	path, body := w.ws()+"/ideas", `{"title":"later","content":"x"}`
	status, resp := w.post(ctx, w.outsider, key, path, body)
	if status < 400 {
		t.Fatalf("an outsider created an idea: %d %s", status, resp)
	}
	ws, err := w.st.GetWorkspaceForMember(ctx, w.project.WorkspaceID, w.owner.ID)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := w.st.JoinWorkspace(ctx, w.outsider.ID, ws.Code); err != nil {
		t.Fatal(err)
	}
	status, resp = w.post(ctx, w.outsider, key, path, body)
	expect(t, "after joining", status, resp, http.StatusCreated)
}

// answerOnce around a handler of the test, for what no route does on purpose.
func (w *routeWorld) once(ctx context.Context, key string, next http.HandlerFunc) *httptest.ResponseRecorder {
	r := httptest.NewRequest(http.MethodPost, "/x", strings.NewReader("{}"))
	r = r.WithContext(newUserHolderContext(ctx))
	setUserID(r.Context(), w.owner.ID)
	r.Header.Set(idempotencyHeader, key)
	rec := httptest.NewRecorder()
	defer func() { _ = recover() }()
	w.srv.answerOnce(rec, r, next)
	return rec
}

func TestAnswerOnce_HangingUpPanicAndSize(t *testing.T) {
	w := newCoverageWorld(t)
	created := func(rw http.ResponseWriter, _ *http.Request) { rw.WriteHeader(http.StatusCreated) }

	// The caller hangs up and presses again while the first still runs.
	key := uuid.NewString()
	ctx, hangUp := context.WithCancel(context.Background())
	rec := w.once(ctx, key, func(rw http.ResponseWriter, r *http.Request) {
		hangUp()
		if r.Context().Err() != nil {
			t.Error("the first request ended with its caller")
		}
		if _, ok := r.Context().Deadline(); !ok {
			t.Error("the first request has no deadline")
		}
		if early := w.once(context.Background(), key, created); early.Code != http.StatusConflict ||
			!strings.Contains(early.Body.String(), `"request_running"`) {
			t.Errorf("a repeat meanwhile: %d %s, want 409 request_running", early.Code, early.Body)
		}
		created(rw, r)
	})
	if rec.Code != http.StatusCreated {
		t.Fatalf("first: %d", rec.Code)
	}
	never := func(http.ResponseWriter, *http.Request) { t.Error("a repeat ran again") }
	if rec := w.once(context.Background(), key, never); rec.Code != http.StatusCreated {
		t.Errorf("repeat: %d, want 201", rec.Code)
	}

	key = uuid.NewString()
	w.once(context.Background(), key, func(http.ResponseWriter, *http.Request) { panic("boom") })
	if rec := w.once(context.Background(), key, created); rec.Code != http.StatusCreated {
		t.Errorf("after a panic: %d, want 201", rec.Code)
	}

	key = uuid.NewString()
	big := strings.Repeat("a", maxKeptBody+1)
	if rec := w.once(context.Background(), key, func(rw http.ResponseWriter, _ *http.Request) { _, _ = rw.Write([]byte(big)) }); rec.Body.Len() != len(big) {
		t.Errorf("a long first answer came with %d bytes, want %d", rec.Body.Len(), len(big))
	}
	if rec := w.once(context.Background(), key, never); !strings.Contains(rec.Body.String(), `"already_done"`) {
		t.Errorf("repeat of a long answer: %d %s, want already_done", rec.Code, rec.Body)
	}
}

func TestAnswerOnce_NeverKeptNamesRegisteredRoutes(t *testing.T) {
	registered := map[string]bool{}
	for _, route := range registeredRoutes(t) {
		registered[route] = true
	}
	for pattern := range neverKept {
		if !registered[pattern] {
			t.Errorf("neverKept lists %q, which no mux registers", pattern)
		}
	}
}

// A page of another origin may send the key.
func TestCORSAllowsTheIdempotencyKey(t *testing.T) {
	s := corsTestServer(&config.Config{CORSOrigins: []string{"https://app.example.com"}})
	for name, h := range map[string]http.Handler{"list": s.withAllowlistCORS(corsOKHandler), "dev": s.withDevCORS(corsOKHandler)} {
		r := httptest.NewRequest(http.MethodOptions, "/api/v1/workspaces", nil)
		r.Header.Set("Origin", "https://app.example.com")
		rec := httptest.NewRecorder()
		h.ServeHTTP(rec, r)
		if got := rec.Header().Get("Access-Control-Allow-Headers"); !strings.Contains(got, idempotencyHeader) {
			t.Errorf("%s: allowed headers %q lack %s", name, got, idempotencyHeader)
		}
	}
}

// The agent token is a secret: its answer is never stored.
func TestAnswerOnce_ATokenIsNotKept(t *testing.T) {
	w := newCoverageWorld(t)
	key := uuid.NewString()
	status, resp := w.post(context.Background(), w.owner, key, "/api/v1/agent/token", `{}`)
	expect(t, "token", status, resp, http.StatusOK)
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	if kept, err := w.st.ClaimKey(ctx, w.owner.ID, key, "h"); err != nil || kept != nil {
		t.Errorf("the token's key was claimed: %+v, %v", kept, err)
	}
}
