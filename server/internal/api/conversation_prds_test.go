package api

import (
	"fmt"
	"net/http"
	"strings"
	"testing"

	"github.com/google/uuid"

	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

// The browser coach finds and reads other PRDs through its conversation, which
// records each read, and drafts only that conversation's PRD.
func TestConversationPrdRoutes(t *testing.T) {
	w := newRouteWorld(t)
	newPrd := func(title string) (prdID, base string) {
		idea, err := w.st.CreateIdea(t.Context(), w.owner.ID, w.project.WorkspaceID, title, "")
		if err != nil {
			t.Fatal(err)
		}
		prd, conv, err := w.st.ConvertIdea(t.Context(), w.owner.ID, idea.ID)
		if err != nil {
			t.Fatal(err)
		}
		return prd.ID.String(), "/api/v1/conversations/" + conv.ID.String()
	}
	open, base := newPrd("Open plan")
	old, _ := newPrd("Old plan")
	code, body := w.call(w.owner, http.MethodPatch, "/api/v1/prds/"+old, `{"sections":{"risks":"Sync conflicts killed it"}}`)
	expect(t, "fill the old PRD", code, body, http.StatusOK)

	code, body = w.call(w.owner, http.MethodGet, base+"/prds?q=CONFLICTS", "")
	expect(t, "find", code, body, http.StatusOK)
	if got := decodeAs[[]foundPrdView](t, body); len(got) != 1 || got[0].ID != old || strings.Contains(body, "killed it") {
		t.Fatalf("find = %s, want the old PRD without its text", body)
	}

	read := base + "/prds/" + old + "/read"
	code, body = w.call(w.owner, http.MethodPost, read, "")
	expect(t, "a read no reply would show", code, body, http.StatusNotFound)
	save := `{"after":0,"messages":[{"role":"user","content":"hi"},
		{"role":"assistant","content":[{"type":"toolCall","id":"c1","name":"bash","arguments":{}}]}]}`
	code, body = w.call(w.owner, http.MethodPost, base+"/state", save)
	expect(t, "save the reply", code, body, http.StatusNoContent)
	for range 2 {
		code, body = w.call(w.owner, http.MethodPost, read, "")
		expect(t, "read", code, body, http.StatusOK)
	}
	if !strings.Contains(body, "killed it") {
		t.Fatalf("read = %s", body)
	}
	code, body = w.call(w.owner, http.MethodGet, base+"/messages", "")
	expect(t, "transcript", code, body, http.StatusOK)
	if got := decodeAs[[]messageView](t, body); len(got) != 2 || len(got[1].Sources) != 1 || got[1].Sources[0].Title != "Old plan" {
		t.Fatalf("transcript = %s, want the read shown once under the reply", body)
	}
	code, body = w.call(w.owner, http.MethodPost, base+"/prds/"+open+"/read", "")
	expect(t, "the open PRD is not another one", code, body, http.StatusNotFound)
	code, body = w.call(w.member, http.MethodPost, read, "")
	expect(t, "someone else's conversation", code, body, http.StatusNotFound)

	draft := func(name, section, text, was string, want int) {
		t.Helper()
		code, body := w.call(w.owner, http.MethodPost, base+"/draft", fmt.Sprintf(`{"section":%q,"markdown":%q,"was":%q}`, section, text, was))
		expect(t, name, code, body, want)
	}
	draft("draft", "goals", "Ship it", "", http.StatusOK)
	draft("draft over text it never read", "goals", "Other", "", http.StatusConflict)
	draft("redraft", "goals", "Ship it twice", "Ship it", http.StatusOK)
	draft("unknown section", "nope", "x", "", http.StatusBadRequest)
	draft("too long", "users", strings.Repeat("x", 100_000), "", http.StatusBadRequest)
	code, body = w.call(w.owner, http.MethodGet, "/api/v1/prds/"+open, "")
	expect(t, "the open PRD", code, body, http.StatusOK)
	if got := decodeAs[prdView](t, body); got.Sections["goals"] != "Ship it twice" {
		t.Fatalf("goals = %q", got.Sections["goals"])
	}
}

func TestTranscriptShowsReadsUnderTheirReply(t *testing.T) {
	a, b := store.MessageSource{ID: uuid.New(), Title: "A"}, store.MessageSource{ID: uuid.New(), Title: "B"}
	got := transcript([]store.AgentMessage{
		{Role: "user", Content: "q1"},
		{Role: "assistant", Sources: []store.MessageSource{a}}, {Role: "tool"},
		{Role: "assistant", Sources: []store.MessageSource{a, b}}, {Role: "tool"},
		{Role: "assistant"}, {Role: "tool"},
		{Role: "assistant", Content: "a1"},
		{Role: "user", Content: "q2"},
		{Role: "assistant", Sources: []store.MessageSource{b}}, {Role: "tool"},
		{Role: "user", Content: "q3"},
	})
	var lines []string
	for _, v := range got {
		line := v.Role + ":" + v.Content
		for _, s := range v.Sources {
			line += "+" + s.Title
		}
		lines = append(lines, line)
	}
	if want := "user:q1 assistant:a1+A+B user:q2 assistant:+B user:q3"; strings.Join(lines, " ") != want {
		t.Fatalf("transcript = %v, want %s", lines, want)
	}
}
