package api

import (
	"net/http"
	"strings"
	"testing"
)

func TestAgentStateRoutes(t *testing.T) {
	w := newRouteWorld(t)
	idea, err := w.st.CreateIdea(t.Context(), w.owner.ID, w.project.WorkspaceID, "idea", "")
	if err != nil {
		t.Fatal(err)
	}
	_, conv, err := w.st.ConvertIdea(t.Context(), w.owner.ID, idea.ID)
	if err != nil {
		t.Fatal(err)
	}
	path := "/api/v1/conversations/" + conv.ID.String() + "/state"

	code, body := w.call(w.owner, http.MethodGet, path, "")
	expect(t, "empty state", code, body, http.StatusOK)
	if strings.TrimSpace(body) != `{"messages":[],"files":{},"summary":"","summarySteps":0}` {
		t.Fatalf("empty state = %s", body)
	}
	save := `{"after":0,"messages":[{"role":"user","content":"hi"},
		{"role":"assistant","stopReason":"toolUse","content":[{"type":"toolCall","id":"c1","name":"bash","arguments":{}}]},
		{"role":"toolResult","toolCallId":"c1","content":[{"type":"text","text":"OTHER PRD TEXT"}]}],"files":{"notes.md":"mine"}}`
	code, body = w.call(w.owner, http.MethodPost, path, save)
	expect(t, "save", code, body, http.StatusNoContent)
	code, body = w.call(w.owner, http.MethodPost, path, save)
	expect(t, "the same save from a stale tab", code, body, http.StatusConflict)

	code, body = w.call(w.owner, http.MethodGet, path, "")
	expect(t, "restore", code, body, http.StatusOK)
	if got := decodeAs[agentStateView](t, body); len(got.Messages) != 3 || got.Files["notes.md"] != "mine" || strings.Contains(body, "OTHER PRD TEXT") {
		t.Fatalf("restored %s", body)
	}
	code, body = w.call(w.owner, http.MethodGet, strings.TrimSuffix(path, "state")+"messages", "")
	expect(t, "transcript", code, body, http.StatusOK)
	if got := decodeAs[[]messageView](t, body); len(got) != 1 || got[0].Content != "hi" {
		t.Fatalf("the transcript shows %s, want only the user's message", body)
	}

	for name, bad := range map[string]string{
		"path outside the workspace": `{"after":3,"files":{"../x":"y"}}`,
		"absolute path":              `{"after":3,"files":{"/etc/x":"y"}}`,
		"unknown role":               `{"after":3,"messages":[{"role":"system","content":"x"}]}`,
	} {
		code, body = w.call(w.owner, http.MethodPost, path, bad)
		expect(t, name, code, body, http.StatusBadRequest)
	}
	for _, method := range []string{http.MethodGet, http.MethodPost} {
		code, body = w.call(w.member, method, path, `{"after":3}`)
		expect(t, "a workspace member who does not own it", code, body, http.StatusNotFound)
	}
	code, body = w.call(w.member, http.MethodPost, strings.TrimSuffix(path, "state")+"api/stream", `{}`)
	expect(t, "streaming on someone else's conversation", code, body, http.StatusNotFound)
}
