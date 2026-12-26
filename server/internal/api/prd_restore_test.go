package api

import (
	"fmt"
	"net/http"
	"strings"
	"testing"

	"github.com/google/uuid"
)

func TestRestoreBringsBackTheTextAndLosesNothing(t *testing.T) {
	w := newCoverageWorld(t)
	reader := w.newMember(t, "reader")
	id, _ := w.convertedPrd(t, w.member, "First title")
	path := "/api/v1/prds/" + id
	edit := func(body string) { w.must(t, w.member, "PATCH", path, body, http.StatusOK) }
	history := func() []revisionView {
		return decodeAs[[]revisionView](t, w.must(t, w.member, "GET", path+"/revisions", "", http.StatusOK))
	}
	edit(`{"sections":{"background":"first words"}}`)
	first := decodeAs[revisionView](t, w.must(t, w.member, "POST", path+"/revisions", "", http.StatusCreated))
	restore := fmt.Sprintf("%s/revisions/%d/restore", path, first.Revision)
	edit(`{"title":"Second title","sections":{"background":"second words","goals":"added later"}}`)

	w.must(t, reader, "POST", restore, "", http.StatusForbidden)
	w.must(t, w.outsider, "POST", restore, "", http.StatusNotFound)
	w.must(t, w.member, "POST", path+"/revisions/999/restore", "", http.StatusNotFound)
	w.must(t, w.member, "POST", path+"/revisions/x/restore", "", http.StatusBadRequest)
	if n := len(history()); n != 1 {
		t.Fatalf("%d revisions after refused restores, want 1", n)
	}

	// The admin is not the author: they may edit, so they may restore.
	got := decodeAs[prdView](t, w.must(t, w.owner, "POST", restore, "", http.StatusOK))
	if got.Title != "First title" || got.Sections["background"] != "first words" || got.Sections["goals"] != "" || got.CurrentRevision != first.Revision+2 {
		t.Fatalf("restored = %+v, want the first title and text, two revisions on", got)
	}
	if stored := decodeAs[prdView](t, w.must(t, w.owner, "GET", path, "", http.StatusOK)); stored.UpdatedAt != got.UpdatedAt || stored.Title != got.Title || stored.CurrentRevision != got.CurrentRevision {
		t.Fatalf("stored = %+v, answered %+v", stored, got)
	}
	list := history()
	if len(list) != 3 || *list[0].Note != fmt.Sprintf("Restored revision %d", first.Revision) || list[0].Sections["background"] != "first words" ||
		*list[1].Title != "Second title" || list[1].Sections["goals"] != "added later" {
		t.Fatalf("history = %+v, want the replaced text and then the restored one", list)
	}

	// The text is what the revision says: nothing to write.
	w.must(t, w.member, "POST", restore, "", http.StatusOK)
	if n := len(history()); n != 3 {
		t.Fatalf("%d revisions after restoring the same text, want 3", n)
	}
	// The text it replaces is in a revision now: only the new one is added.
	w.must(t, w.member, "POST", fmt.Sprintf("%s/revisions/%d/restore", path, first.Revision+1), "", http.StatusOK)
	if list = history(); len(list) != 4 || *list[0].Title != "Second title" {
		t.Fatalf("history = %+v, want one more, with the second title", list)
	}
}

// A restore is an edit: it leaves the PRD in the status an edit would.
func TestRestoreOfAnApprovedPrdFollowsTheRuleOfEdits(t *testing.T) {
	w := newCoverageWorld(t)
	approved := func() (path, restore string) {
		id := w.ownerPrd(t, false).String()
		path = "/api/v1/prds/" + id
		rev := decodeAs[revisionView](t, w.must(t, w.owner, "POST", path+"/revisions", "", http.StatusCreated))
		w.must(t, w.owner, "PATCH", path, `{"sections":{"goals":"`+uuid.NewString()+`"}}`, http.StatusOK)
		for _, s := range []string{"reviewing", "approved"} {
			w.must(t, w.owner, "POST", path+"/status", `{"status":"`+s+`"}`, http.StatusOK)
		}
		return path, fmt.Sprintf("%s/revisions/%d/restore", path, rev.Revision)
	}
	edited, _ := approved()
	want := decodeAs[prdView](t, w.must(t, w.owner, "PATCH", edited, `{"sections":{"goals":"changed"}}`, http.StatusOK))

	path, restore := approved()
	status, body := w.call(w.asAgent(t, w.owner), "POST", restore, "")
	if status != http.StatusForbidden || !strings.Contains(body, `"prd_approved"`) {
		t.Fatalf("an agent restores an approved PRD: status %d body %s", status, body)
	}
	if got := decodeAs[prdView](t, w.must(t, w.owner, "GET", path, "", http.StatusOK)); got.Status != "approved" || got.Sections["goals"] == "" {
		t.Fatalf("after the refused restore = %+v", got)
	}
	if got := decodeAs[prdView](t, w.must(t, w.owner, "POST", restore, "", http.StatusOK)); got.Status != want.Status {
		t.Fatalf("status = %s after a restore, %s after an edit", got.Status, want.Status)
	}
}
