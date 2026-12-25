package api

import (
	"fmt"
	"net/http"
	"strings"
	"testing"

	"github.com/google/uuid"

	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

// chatWorld is a route world whose owner has one chat on one PRD.
type chatWorld struct {
	*routeWorld
	prd, conv string // paths
	convID    uuid.UUID
}

func newChatWorld(t *testing.T) *chatWorld {
	t.Helper()
	w := newRouteWorld(t)
	idea, err := w.st.CreateIdea(t.Context(), w.owner.ID, w.project.WorkspaceID, "idea", "")
	if err != nil {
		t.Fatal(err)
	}
	prd, conv, err := w.st.ConvertIdea(t.Context(), w.owner.ID, idea.ID)
	if err != nil {
		t.Fatal(err)
	}
	return &chatWorld{w, "/api/v1/prds/" + prd.ID.String(), "/api/v1/conversations/" + conv.ID.String(), conv.ID}
}

// must sends one request as the owner and returns the body of the wanted answer.
func (w *chatWorld) must(t *testing.T, what string, want int, method, path, body string) string {
	t.Helper()
	code, got := w.call(w.owner, method, path, body)
	expect(t, what, code, got, want)
	return got
}

const coachReply = `{"role":"assistant","content":[{"type":"text","text":"Done"}]}`

func TestChatRoutes_ListNewRenameDelete(t *testing.T) {
	w := newChatWorld(t)
	long := "  Plan\n\tthe " + strings.Repeat("目", 100)
	w.must(t, "first message", http.StatusNoContent, http.MethodPost, w.conv+"/state",
		fmt.Sprintf(`{"after":0,"messages":[{"role":"user","content":%q},{"role":"user","content":"later"}]}`, long))
	auto := "Plan the " + strings.Repeat("目", 71)

	fresh := decodeAs[conversationView](t, w.must(t, "new", http.StatusCreated, http.MethodPost, w.prd+"/conversations", `{"locale":"en"}`))
	if fresh.Title != "" || fresh.Locale != "en" || fresh.LastMessageAt == "" {
		t.Fatalf("new chat = %+v", fresh)
	}
	list := decodeAs[[]conversationView](t, w.must(t, "list", http.StatusOK, http.MethodGet, w.prd+"/conversations", ""))
	if len(list) != 2 || list[0].ID != fresh.ID || list[1].Title != auto {
		t.Fatalf("list = %+v, want the new chat first and the title %q", list, auto)
	}

	rename := func(title string) conversationView {
		t.Helper()
		return decodeAs[conversationView](t, w.must(t, "rename", http.StatusOK, http.MethodPatch, w.conv, fmt.Sprintf(`{"title":%q}`, title)))
	}
	name := strings.Repeat("名", 120)
	if got := rename(" " + name + " "); got.Title != name {
		t.Fatalf("renamed to %q", got.Title)
	}
	w.must(t, "121 characters", http.StatusBadRequest, http.MethodPatch, w.conv, `{"title":"`+name+`x"}`)
	w.must(t, "a NUL", http.StatusBadRequest, http.MethodPatch, w.conv, `{"title":"a\u0000b"}`)
	if got := rename("  "); got.Title != auto {
		t.Fatalf("cleared name = %q, want the automatic title", got.Title)
	}

	w.must(t, "delete", http.StatusNoContent, http.MethodDelete, w.conv, "")
	w.must(t, "deleted chat", http.StatusNotFound, http.MethodGet, w.conv, "")
	current := decodeAs[conversationView](t, w.must(t, "current", http.StatusOK, http.MethodGet, w.prd+"/conversation", ""))
	if current.ID != fresh.ID {
		t.Fatalf("current = %+v", current)
	}
}

func TestChatRoutes_WhoMay(t *testing.T) {
	w := newChatWorld(t)
	w.must(t, "save", http.StatusNoContent, http.MethodPost, w.conv+"/state", `{"after":0,"messages":[`+coachReply+`]}`)
	w.must(t, "draft", http.StatusOK, http.MethodPost, w.conv+"/draft", `{"section":"goals","markdown":"coach","was":""}`)
	undo := w.conv + "/writes/" + chatChanges(t, w)[0].ID.String() + "/undo"

	for _, r := range []struct {
		who                routeUser
		method, path, body string
		want               int
	}{
		{w.member, http.MethodPost, w.prd + "/conversations", `{}`, http.StatusForbidden},
		{w.outsider, http.MethodPost, w.prd + "/conversations", `{}`, http.StatusNotFound},
		{w.outsider, http.MethodGet, w.prd + "/conversations", "", http.StatusNotFound},
		{w.member, http.MethodPatch, w.conv, `{"title":"x"}`, http.StatusNotFound},
		{w.member, http.MethodDelete, w.conv, "", http.StatusNotFound},
		{w.member, http.MethodPost, undo, "", http.StatusNotFound},
	} {
		code, body := w.call(r.who, r.method, r.path, r.body)
		expect(t, r.who.Username+" "+r.method+" "+r.path, code, body, r.want)
	}
	code, body := w.call(w.member, http.MethodGet, w.prd+"/conversations", "")
	expect(t, "member lists", code, body, http.StatusOK)
	if strings.TrimSpace(body) != "[]" {
		t.Fatalf("a member sees someone else's chats: %s", body)
	}

	agent := routeUser{w.owner.User, agentTokenFor(t, w.owner.ID)}
	code, body = w.call(agent, http.MethodGet, w.prd+"/conversations", "")
	expect(t, "agent token lists", code, body, http.StatusOK)
	for _, r := range [][3]string{
		{http.MethodPost, w.prd + "/conversations", `{}`},
		{http.MethodPatch, w.conv, `{"title":"x"}`},
		{http.MethodDelete, w.conv, ""},
		{http.MethodPost, undo, ""},
	} {
		if code, body := w.call(agent, r[0], r[1], r[2]); !scopeRefused(code, body) {
			t.Errorf("agent token on %s %s: %d %s, want the scope refusal", r[0], r[1], code, body)
		}
	}
}

func chatChanges(t *testing.T, w *chatWorld) []store.PrdWrite {
	t.Helper()
	var out []store.PrdWrite
	for _, m := range decodeAs[[]messageView](t, w.must(t, "transcript", http.StatusOK, http.MethodGet, w.conv+"/messages", "")) {
		out = append(out, m.Changes...)
	}
	if len(out) != 1 {
		t.Fatalf("changes = %+v, want one", out)
	}
	return out
}

func TestUndoRoute(t *testing.T) {
	w := newChatWorld(t)
	w.must(t, "save", http.StatusNoContent, http.MethodPost, w.conv+"/state", `{"after":0,"messages":[`+coachReply+`]}`)
	w.must(t, "draft", http.StatusOK, http.MethodPost, w.conv+"/draft", `{"section":"goals","markdown":"coach","was":""}`)
	undo := w.conv + "/writes/" + chatChanges(t, w)[0].ID.String() + "/undo"

	w.must(t, "edit", http.StatusOK, http.MethodPatch, w.prd, `{"sections":{"goals":"mine"}}`)
	if body := w.must(t, "undo after an edit", http.StatusConflict, http.MethodPost, undo, ""); !strings.Contains(body, `"section_changed"`) {
		t.Fatalf("refusal = %s", body)
	}
	w.must(t, "back", http.StatusOK, http.MethodPatch, w.prd, `{"sections":{"goals":"coach"}}`)
	for range 2 {
		got := decodeAs[prdView](t, w.must(t, "undo", http.StatusOK, http.MethodPost, undo, ""))
		if got.Sections["goals"] != "" {
			t.Fatalf("goals after undo = %q", got.Sections["goals"])
		}
	}
	if !chatChanges(t, w)[0].Undone {
		t.Fatal("the transcript does not show the change as undone")
	}
}

func TestFinishedChat_GoesOnInTheBrowserOnly(t *testing.T) {
	w := newChatWorld(t)
	if err := w.st.CompleteConversation(t.Context(), w.owner.ID, w.convID); err != nil {
		t.Fatal(err)
	}
	w.srv.coach = stubCoach{}
	w.must(t, "browser stream", http.StatusOK, http.MethodPost, w.conv+"/api/stream", `{}`)
	if body := w.must(t, "phone send", http.StatusConflict, http.MethodPost, w.conv+"/messages", `{"content":"hi"}`); !strings.Contains(body, `"conversation_ended"`) {
		t.Fatalf("refusal = %s", body)
	}
}

func TestFullChat_AnswersConversationFull(t *testing.T) {
	w := newChatWorld(t)
	batch := strings.TrimSuffix(strings.Repeat(`{"role":"user","content":"x"},`, 2000), ",")
	w.must(t, "fill", http.StatusNoContent, http.MethodPost, w.conv+"/state", `{"after":0,"messages":[`+batch+`]}`)
	if body := w.must(t, "empty save", http.StatusBadRequest, http.MethodPost, w.conv+"/state", `{"after":2000,"messages":[],"files":{}}`); !strings.Contains(body, `"conversation_full"`) {
		t.Fatalf("refusal = %s", body)
	}
}

func TestUnfinishedReply_ReadsBackAsInterrupted(t *testing.T) {
	w := newChatWorld(t)
	stopped := `{"role":"assistant","stopReason":"aborted","content":[{"type":"text","text":"half"}]}`
	silent := `{"role":"assistant","stopReason":"error","content":[{"type":"text","text":""}]}`
	w.must(t, "save", http.StatusNoContent, http.MethodPost, w.conv+"/state", `{"after":0,"messages":[`+stopped+`,`+silent+`]}`)
	got := decodeAs[[]messageView](t, w.must(t, "transcript", http.StatusOK, http.MethodGet, w.conv+"/messages", ""))
	if len(got) != 1 || got[0].Content != "half\n\n[interrupted]" {
		t.Fatalf("transcript = %+v", got)
	}
	if state := w.must(t, "state", http.StatusOK, http.MethodGet, w.conv+"/state", ""); !strings.Contains(state, `"half"`) || strings.Contains(state, "[interrupted]") {
		t.Fatalf("the agent's own message changed: %s", state)
	}
}

func TestTranscriptShowsChangesUnderTheirReply(t *testing.T) {
	a, b, c := store.PrdWrite{Section: "a"}, store.PrdWrite{Section: "b"}, store.PrdWrite{Section: "c"}
	got := transcript([]store.AgentMessage{
		{Role: "user", Content: "q1"},
		{Role: "assistant", Changes: []store.PrdWrite{a}}, {Role: "tool"},
		{Role: "assistant", Content: "a1", Changes: []store.PrdWrite{b}},
		{Role: "user", Content: "q2"},
		{Role: "assistant", Changes: []store.PrdWrite{c}}, {Role: "tool"},
	})
	var lines []string
	for _, v := range got {
		line := v.Role + ":" + v.Content
		for _, ch := range v.Changes {
			line += "+" + ch.Section
		}
		lines = append(lines, line)
	}
	if want := "user:q1 assistant:a1+a+b user:q2 assistant:+c"; strings.Join(lines, " ") != want {
		t.Fatalf("transcript = %v, want %s", lines, want)
	}
}
