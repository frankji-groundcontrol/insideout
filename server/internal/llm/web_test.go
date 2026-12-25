package llm

import (
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"testing"
)

func TestWeb(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		var body map[string]any
		_ = json.NewDecoder(r.Body).Decode(&body)
		switch {
		case r.Header.Get("Authorization") != "Bearer k":
			w.WriteHeader(http.StatusUnauthorized)
		case r.URL.Path == "/search" && body["query"] == "busy":
			w.WriteHeader(http.StatusTooManyRequests)
		case r.URL.Path == "/search":
			_, _ = w.Write([]byte(`{"results":[{"title":"T","url":"https://a.example/x","site_name":null,"date":"2026-05-11","summary":"S"}]}`))
		case body["url"] == "https://a.example/x":
			_, _ = w.Write([]byte(`{"title":"T","content":"# Text"}`))
		default:
			w.WriteHeader(http.StatusForbidden)
		}
	}))
	defer srv.Close()
	web := NewWebAt(srv.URL, "k")
	found, err := web.Search(t.Context(), "rules")
	if err != nil || len(found) != 1 || found[0].URL != "https://a.example/x" || found[0].Summary != "S" || found[0].Site != nil {
		t.Fatalf("search: %+v %v", found, err)
	}
	if page, err := web.Read(t.Context(), "https://a.example/x"); err != nil || page.Content != "# Text" {
		t.Fatalf("read: %+v %v", page, err)
	}
	if _, err := web.Read(t.Context(), "http://127.0.0.1/"); !errors.Is(err, ErrPageUnreadable) {
		t.Fatalf("a refused page: %v", err)
	}
	if _, err := web.Search(t.Context(), "busy"); !errors.Is(err, ErrProviderRateLimited) {
		t.Fatalf("a busy service: %v", err)
	}
	if _, err := NewWebAt(srv.URL, "wrong").Search(t.Context(), "rules"); !errors.Is(err, ErrProviderConfig) {
		t.Fatalf("a wrong key: %v", err)
	}
}

func TestNewWeb_OnlyWhereTheProviderHasIt(t *testing.T) {
	for base, want := range map[string]bool{
		"https://api.deepseek.com":              true,
		"https://api.deepseek.com/anthropic/v1": true,
		"https://api.anthropic.com/v1":          false,
		"https://api.deepseek.com.evil.test":    false,
		"http://api.deepseek.com":               false,
		"":                                      false,
	} {
		if got := NewWeb(base, "k") != nil; got != want {
			t.Errorf("NewWeb(%q) = %v, want %v", base, got, want)
		}
	}
}
