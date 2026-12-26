package api

import (
	"net/http"
	"strings"
	"testing"

	"github.com/frankji-groundcontrol/insideout/server/internal/audienceview"
	"github.com/frankji-groundcontrol/insideout/server/internal/readiness"
)

func TestPrdReaderCannotWriteHistory(t *testing.T) {
	w := newCoverageWorld(t)
	reader := w.newMember(t, "reader")
	id, _ := w.convertedPrd(t, w.member, "Read-only history")
	base := "/api/v1/prds/" + id
	commit := `{"name":"Reader attempt","primaryAudience":"decision"}`
	w.expectErrors(t, []errCase{
		{"reader commit", reader, "POST", base + "/commit", commit, http.StatusForbidden, "forbidden", "only the PRD author (Driver) or a workspace admin can commit"},
		{"reader snapshot", reader, "POST", base + "/revisions", "{}", http.StatusForbidden, "forbidden", "only the author can snapshot a revision"},
		{"outsider commit", w.outsider, "POST", base + "/commit", commit, http.StatusNotFound, "not_found", "PRD not found"},
		{"outsider snapshot", w.outsider, "POST", base + "/revisions", "{}", http.StatusNotFound, "not_found", "PRD not found"},
	})
	for _, path := range []string{"/commits", "/revisions"} {
		if got := strings.TrimSpace(w.must(t, reader, "GET", base+path, "", http.StatusOK)); got != "[]" {
			t.Errorf("refused writes changed %s: %s", path, got)
		}
	}
	w.must(t, w.owner, "POST", base+"/commit", `{"name":"Admin version","primaryAudience":"decision"}`, http.StatusCreated)
	w.must(t, w.member, "POST", base+"/revisions", "{}", http.StatusCreated)
}

func TestProjectChatCannotWritePrdFactsDraftsOrReviews(t *testing.T) {
	w := newCoverageWorld(t)
	c := decodeAs[conversationView](t, w.must(t, w.member, "POST", w.proj()+"/conversations", "{}", http.StatusCreated))
	base := "/api/v1/conversations/" + c.ID
	for _, path := range []string{"/draft", "/facts", "/review", "/review/api/stream", "/messages"} {
		t.Run(path, func(t *testing.T) {
			body := "{}"
			if path == "/messages" {
				body = `{"content":"Update the PRD"}`
			}
			got := w.must(t, w.member, "POST", base+path, body, http.StatusNotFound)
			if !strings.Contains(got, "a PRD conversation is required") {
				t.Fatalf("unexpected refusal: %s", got)
			}
		})
	}
	// Plan chats can still search the workspace's PRDs.
	w.must(t, w.member, "GET", base+"/prds", "", http.StatusOK)
	w.must(t, w.member, "GET", base+"/messages", "", http.StatusOK)
	w.must(t, w.owner, "POST", base+"/draft", "{}", http.StatusNotFound)
}

func TestPrdReaderLanguageWithOpenQuestions(t *testing.T) {
	w := newCoverageWorld(t)
	id, _ := w.convertedPrd(t, w.member, "Open questions")
	base := "/api/v1/prds/" + id
	type response struct {
		Locale     string
		Projection audienceview.Projection
		Readiness  readiness.AudienceReadiness
	}
	get := func(query string) response {
		return decodeAs[response](t, w.must(t, w.member, "GET", base+"/view?audience=decision"+query, "", http.StatusOK))
	}
	before := get("")
	localized := get("&locale=zh")
	if before.Locale != "en-US" || localized.Locale != "zh-CN" {
		t.Fatal("view must identify the language of its generated text")
	}
	if len(localized.Readiness.Gaps) == 0 || len(localized.Readiness.Gaps) != len(before.Readiness.Gaps) {
		t.Fatal("translation should keep the same open questions")
	}
	for i, gap := range localized.Readiness.Gaps {
		if gap.Reason == "" || gap.Reason == before.Readiness.Gaps[i].Reason {
			t.Errorf("missing reason for %s", gap.Section)
		}
	}
	if !strings.Contains(strings.Join(localized.Readiness.CarryIntoCommit, ""), "待决问题") {
		t.Error("commit suggestions should be localized")
	}
	after := get("&locale=unsupported")
	if after.Projection.Title != "Decision view" || after.Projection.Sections[0] != before.Projection.Sections[0] {
		t.Error("Chinese requests must not change subsequent English responses")
	}
}

func TestPrdReaderLanguage(t *testing.T) {
	w, id, markers := exportWorld(t)
	base := "/api/v1/prds/" + id
	for _, a := range audienceview.Audiences() {
		view := decodeAs[struct{ Projection audienceview.Projection }](t,
			w.must(t, w.member, "GET", base+"/view?audience="+a+"&locale=zh-CN", "", http.StatusOK))
		md := w.must(t, w.member, "GET", base+"/export?format=markdown&audience="+a+"&locale=zh-CN", "", http.StatusOK)
		p := view.Projection
		en, _ := audienceview.Get(a)
		if p.Title == en.Title || p.Purpose == en.Purpose || !strings.Contains(md, p.Title) || !strings.Contains(md, p.Purpose) || len(p.Sections) != len(en.Sections) {
			t.Errorf("missing localized %s introduction", a)
		}
		for i, pick := range p.Sections {
			if pick.Key != en.Sections[i].Key || pick.Why == en.Sections[i].Why || pick.Why == "" ||
				!strings.Contains(md, pick.Why) || !strings.Contains(md, markers[pick.Key]) {
				t.Errorf("missing %s section or translation: %+v", a, pick)
			}
		}
	}
	for _, format := range []string{"markdown", "print"} {
		body := w.must(t, w.owner, "GET", base+"/export?locale=zh-CN&format="+format, "", http.StatusOK)
		if !strings.Contains(body, "背景与问题陈述") || !strings.Contains(body, markers["background"]) {
			t.Errorf("%s export should translate headings and preserve the original text", format)
		}
		if format == "print" && !strings.Contains(body, `<html lang="zh-CN">`) {
			t.Error("Chinese print export has the wrong language")
		}
	}
}
