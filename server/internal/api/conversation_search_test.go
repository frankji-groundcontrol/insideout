package api

import (
	"net/http"
	"net/url"
	"strings"
	"testing"
)

func TestChatRoutes_Search(t *testing.T) {
	w := newChatWorld(t)
	w.must(t, "save", http.StatusNoContent, http.MethodPost, w.conv+"/state", `{"after":0,"messages":[`+coachReply+`]}`)
	w.must(t, "rename", http.StatusOK, http.MethodPatch, w.conv, `{"title":"Launch plan"}`)
	find := func(q string, want int) string {
		t.Helper()
		return w.must(t, "search "+q[:min(len(q), 20)], want, http.MethodGet, w.prd+"/conversations?q="+url.QueryEscape(q), "")
	}
	if got := decodeAs[[]conversationView](t, find(" launch ", http.StatusOK)); len(got) != 1 || got[0].Title != "Launch plan" {
		t.Fatalf("found %+v", got)
	}
	if got := find("nowhere-to-be-found", http.StatusOK); strings.TrimSpace(got) != "[]" {
		t.Fatalf("found %s", got)
	}
	find(strings.Repeat("x", 201), http.StatusBadRequest)
	find("a\x00b", http.StatusBadRequest)
	find("\xff", http.StatusBadRequest)
}
