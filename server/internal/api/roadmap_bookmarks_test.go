package api

import (
	"context"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/google/uuid"

	"github.com/frankji-groundcontrol/insideout/server/internal/auth"
	"github.com/frankji-groundcontrol/insideout/server/internal/config"
)

func TestDevCORSPreflightAllowsPUT(t *testing.T) {
	srv := NewServer(nil, auth.NewTokenIssuer(routeTestSecret, time.Hour),
		&config.Config{DevPermissiveCORS: true},
		slog.New(slog.NewTextHandler(io.Discard, nil)), nil, nil)
	ts := httptest.NewServer(srv.Handler())
	defer ts.Close()

	req, err := http.NewRequest(http.MethodOptions, ts.URL+"/api/v1/roadmap/00000000-0000-0000-0000-000000000001/bookmark", nil)
	if err != nil {
		t.Fatalf("build request: %v", err)
	}
	req.Header.Set("Origin", "http://example.test:3000")
	req.Header.Set("Access-Control-Request-Method", "PUT")
	res, err := http.DefaultClient.Do(req)
	if err != nil {
		t.Fatalf("do request: %v", err)
	}
	defer res.Body.Close()
	if res.StatusCode != http.StatusNoContent {
		t.Fatalf("want 204, got %d", res.StatusCode)
	}
	allow := res.Header.Get("Access-Control-Allow-Methods")
	if !strings.Contains(allow, "PUT") {
		t.Fatalf("Access-Control-Allow-Methods missing PUT: %q", allow)
	}
}

func TestBookmarkHTTPRoundTripAndAuthz(t *testing.T) {
	w := newCoverageWorld(t)
	root, err := w.st.CreateRoadmapNode(context.Background(), w.owner.ID, w.project.ID, nil, "Root goal", "")
	if err != nil {
		t.Fatalf("create root node: %v", err)
	}
	if empty := strings.TrimSpace(w.must(t, w.member, "GET", "/api/v1/bookmarks", "", http.StatusOK)); empty != "[]" {
		t.Fatalf("initial bookmarks: want [], got %s", empty)
	}
	w.must(t, w.member, "PUT", "/api/v1/roadmap/not-a-uuid/bookmark", "", http.StatusBadRequest)
	w.must(t, w.member, "DELETE", "/api/v1/roadmap/not-a-uuid/bookmark", "", http.StatusBadRequest)
	w.must(t, w.member, "PUT", "/api/v1/roadmap/"+uuid.NewString()+"/bookmark", "", http.StatusNotFound)
	w.must(t, w.outsider, "PUT", "/api/v1/roadmap/"+root.ID.String()+"/bookmark", "", http.StatusNotFound)

	// Unauthenticated requests are rejected with 401.
	for _, tc := range []struct{ method, path string }{
		{"GET", "/api/v1/bookmarks"},
		{"PUT", "/api/v1/roadmap/" + root.ID.String() + "/bookmark"},
		{"DELETE", "/api/v1/roadmap/" + root.ID.String() + "/bookmark"},
	} {
		req := httptest.NewRequest(tc.method, tc.path, nil)
		rec := httptest.NewRecorder()
		w.h.ServeHTTP(rec, req)
		if rec.Code != http.StatusUnauthorized {
			t.Fatalf("%s %s unauth: want 401, got %d", tc.method, tc.path, rec.Code)
		}
	}

	w.must(t, w.member, "PUT", "/api/v1/roadmap/"+root.ID.String()+"/bookmark", "", http.StatusNoContent)
	items := decodeAs[[]bookmarkView](t, w.must(t, w.member, "GET", "/api/v1/bookmarks", "", http.StatusOK))
	if len(items) != 1 || items[0].Node.ID != root.ID.String() || items[0].ProjectID != w.project.ID.String() {
		t.Fatalf("unexpected bookmark list: %+v", items)
	}
	w.must(t, w.member, "DELETE", "/api/v1/roadmap/"+root.ID.String()+"/bookmark", "", http.StatusNoContent)
	if empty := strings.TrimSpace(w.must(t, w.member, "GET", "/api/v1/bookmarks", "", http.StatusOK)); empty != "[]" {
		t.Fatalf("bookmarks after delete: want [], got %s", empty)
	}
}
