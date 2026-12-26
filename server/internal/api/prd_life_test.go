package api

import (
	"net/http"
	"strings"
	"testing"

	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

// prdContents is the count behind the delete question.
type prdContents struct{ Chats, Revisions, Commits, Tasks int }

func TestAPrdIsCountedMovedAndDeletedOverHTTP(t *testing.T) {
	w := newCoverageWorld(t)
	id, _ := w.convertedPrd(t, w.member, "Parser")
	path := "/api/v1/prds/" + id
	to := `{"projectId":` + js(w.project.ID.String()) + `}`

	w.must(t, w.member, "POST", path+"/move", to, http.StatusForbidden) // the author only reads that project
	if got := decodeAs[prdView](t, w.must(t, w.owner, "POST", path+"/move", to, http.StatusOK)); got.ProjectID == nil || *got.ProjectID != w.project.ID.String() {
		t.Errorf("moved = %+v, want it in the project", got)
	}
	w.must(t, w.owner, "POST", path+"/move", `{"projectId":"elsewhere"}`, http.StatusBadRequest)
	if got := decodeAs[prdView](t, w.must(t, w.member, "POST", path+"/move", `{"projectId":null}`, http.StatusOK)); got.ProjectID != nil {
		t.Errorf("moved out = %+v, want no project", got)
	}

	other := w.newMember(t, "other")
	w.must(t, other, "GET", path+"/contents", "", http.StatusForbidden)
	w.must(t, other, "DELETE", path, "", http.StatusForbidden)
	w.must(t, w.outsider, "DELETE", path, "", http.StatusNotFound)
	if got := decodeAs[prdContents](t, w.must(t, w.owner, "GET", path+"/contents", "", http.StatusOK)); got != (prdContents{Chats: 1}) {
		t.Errorf("contents = %+v, want the member's chat", got)
	}
	requireRefused := func(method, path string) {
		t.Helper()
		status, body := w.call(w.asAgent(t, w.owner), method, path, "")
		requireScopeRefusal(t, "agent "+method, status, body)
	}
	requireRefused("DELETE", path)
	w.must(t, w.member, "DELETE", path, "", http.StatusNoContent)
	w.must(t, w.member, "GET", path, "", http.StatusNotFound)
}

func TestARejectionTakesAReason(t *testing.T) {
	w := newCoverageWorld(t)
	id, _ := w.convertedPrd(t, w.member, "Parser")
	path := "/api/v1/prds/" + id
	set := func(as routeUser, payload string, want int) string {
		t.Helper()
		return w.must(t, as, "POST", path+"/status", payload, want)
	}
	set(w.member, `{"status":"reviewing","reason":"please"}`, http.StatusBadRequest)
	set(w.member, `{"status":"reviewing"}`, http.StatusOK)
	set(w.owner, `{"status":"rejected","reason":"`+strings.Repeat("字", 501)+`"}`, http.StatusBadRequest)
	set(w.owner, `{"status":"rejected","reason":" No numbers. "}`, http.StatusOK)
	if got := decodeAs[prdView](t, w.must(t, w.member, "GET", path, "", http.StatusOK)); got.ReviewNote != "No numbers." {
		t.Errorf("review note = %q, want the reason", got.ReviewNote)
	}
}

// An agent token leaves an approved PRD alone and is told to propose; what is
// not approved it still writes.
func TestAnAgentTokenLeavesAnApprovedPrdAlone(t *testing.T) {
	w := newCoverageWorld(t)
	id, _ := w.convertedPrd(t, w.owner, "Parser")
	path := "/api/v1/prds/" + id
	agent := w.asAgent(t, w.owner)
	w.must(t, agent, "PATCH", path, `{"sections":{"goals":"Ship"}}`, http.StatusOK)
	w.must(t, agent, "POST", path+"/status", `{"status":"reviewing"}`, http.StatusOK)
	w.must(t, w.owner, "POST", path+"/status", `{"status":"approved"}`, http.StatusOK)

	for sub, call := range map[string][2]string{
		"":        {"PATCH", `{"sections":{"goals":"Ship more"}}`},
		"/status": {"POST", `{"status":"reviewing"}`},
	} {
		body := w.must(t, agent, call[0], path+sub, call[1], http.StatusForbidden)
		if !strings.Contains(body, `"prd_approved"`) || !strings.Contains(body, "propos") {
			t.Errorf("agent %s %s answered %s, want prd_approved and the way to propose", call[0], sub, body)
		}
	}
	got := decodeAs[prdView](t, w.must(t, w.owner, "GET", path, "", http.StatusOK))
	if got.Status != "approved" || got.Sections["goals"] != "Ship" {
		t.Errorf("after the refusals = %+v, want it approved and unchanged", got)
	}
	got = decodeAs[prdView](t, w.must(t, w.owner, "PATCH", path, `{"sections":{"goals":"Ship more"}}`, http.StatusOK))
	if got.Status != "draft" {
		t.Errorf("a person's change leaves it %s, want draft", got.Status)
	}
}

// The coach's worker holds an agent token but writes on its person's word: into
// an approved PRD only when it says they agreed.
func TestTheCoachEndsAnApprovalOnlyWhenAgreed(t *testing.T) {
	w := newCoverageWorld(t)
	id, conv := w.convertedPrd(t, w.owner, "Parser")
	status := "/api/v1/prds/" + id + "/status"
	w.must(t, w.owner, "POST", status, `{"status":"reviewing"}`, http.StatusOK)
	w.must(t, w.owner, "POST", status, `{"status":"approved"}`, http.StatusOK)
	agent := w.asAgent(t, w.owner)
	w.must(t, agent, "POST", "/api/v1/conversations/"+conv+"/state",
		`{"after":0,"messages":[{"role":"user","content":"write it"},{"role":"assistant","content":[{"type":"text","text":"ok"}]}],"files":{}}`, http.StatusNoContent)
	draft := "/api/v1/conversations/" + conv + "/draft"
	if body := w.must(t, agent, "POST", draft, `{"section":"goals","markdown":"Ship","was":""}`, http.StatusConflict); !strings.Contains(body, `"prd_approved"`) {
		t.Errorf("draft into an approved PRD answered %s, want prd_approved", body)
	}
	got := decodeAs[prdView](t, w.must(t, agent, "POST", draft, `{"section":"goals","markdown":"Ship","was":"","endApproval":true}`, http.StatusOK))
	if got.Status != "draft" || got.Sections["goals"] != "Ship" {
		t.Errorf("agreed draft = %+v, want it written and back in draft", got)
	}
}

func TestPrdLocaleFollowsTheText(t *testing.T) {
	for text, want := range map[string]string{
		"":                             "",
		" 42 — ":                       "",
		"Teachers get notices on time": "en",
		"老师每天按时收到通知":                   "zh",
		"用 Slack 和 Google Calendar 提醒老师":                      "zh",
		"Teachers write 你好 on the board every single morning": "en",
	} {
		if got := prdLocale(map[string]string{"goals": text, "risks": ""}); got != want {
			t.Errorf("prdLocale(%q) = %q, want %q", text, got, want)
		}
	}
}

// The roadmap is drafted in the language of the PRD's text, whatever language
// the app is in.
func TestBuildFollowsThePrdsText(t *testing.T) {
	f := newRoadmapLocaleFixture(t, store.LocaleEN)
	ctx := t.Context()
	if _, err := f.st.UpdateSections(ctx, f.owner.ID, f.prdID, nil, map[string]string{"goals": "老师每天按时收到通知"}, nil); err != nil {
		t.Fatal(err)
	}
	for _, to := range []string{"reviewing", "approved"} {
		if _, err := f.st.UpdatePrdStatus(ctx, f.owner.ID, f.prdID, to, nil); err != nil {
			t.Fatal(err)
		}
	}
	planner := &localePlanner{}
	ts := f.serve(t, planner)
	if status := f.post(t, ts, f.token, "/api/v1/prds/"+f.prdID.String()+"/build?locale=en-US"); status != http.StatusOK || planner.plannedLocale != store.LocaleZH {
		t.Errorf("build = %d in %q, want 200 in zh", status, planner.plannedLocale)
	}
}
