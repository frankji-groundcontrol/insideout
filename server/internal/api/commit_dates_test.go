package api

import (
	"context"
	"fmt"
	"net/http"
	"testing"
)

// A commit carries the day it was made, not only the day it was synced: a push
// delivery and a sync by hand both store it, and both reads answer it.
func TestSyncedCommitsCarryTheirOwnDate(t *testing.T) {
	f := newFakeGitHub(t)
	w := appServerWorld(t)
	node, err := w.st.CreateRoadmapNode(context.Background(), w.owner.ID, w.project.ID, nil, "Ship it", "")
	if err != nil {
		t.Fatalf("create node: %v", err)
	}
	name := uniqueRepo()
	f.addRepo(name, fakeRepo{shas: []string{"c1"}, guide: fmt.Sprintf("version: 1\nnodes:\n  %s:\n    branches: [main]\n", node.ID)})
	code, body := putRepo(t, w, name)
	expect(t, "link the repo", code, body, http.StatusOK)

	// dates reads committedAt of each row, newest first; "" where there is none.
	dates := func(rows []map[string]any) []string {
		out := []string{}
		for _, r := range rows {
			at, _ := r["committedAt"].(string)
			out = append(out, at)
		}
		return out
	}
	updates := func() []string {
		return dates(decodeAs[struct{ Updates []map[string]any }](t, w.must(t, w.owner, "GET", w.proj()+"/updates", "", http.StatusOK)).Updates)
	}
	w.must(t, w.owner, "POST", w.proj()+"/sync-github", "", http.StatusOK)
	if got := updates(); len(got) != 1 || got[0] != "2026-10-01T10:00:00Z" {
		t.Errorf("after a sync by hand: committedAt = %q, want the commit's date", got)
	}

	f.setCommits(name, "", "c2", "c1")
	push := func(sha, stamp string) {
		payload := fmt.Sprintf(`{"ref":"refs/heads/main","commits":[{"id":%q,"message":"m","timestamp":%q}],"repository":{"full_name":%q}}`, sha, stamp, name)
		rec := deliver(w.srv, "push", payload, hmacHeader(hookSecret, payload))
		expect(t, "push delivery", rec.Code, rec.Body.String(), http.StatusOK)
	}
	push("c2", "2026-10-02T01:30:00+08:00")
	if got := updates(); len(got) != 2 || got[0] == "" {
		t.Errorf("after a push: committedAt = %q, want a date on both", got)
	}
	push("c3", "not a date") // the row is kept, without a date
	got := dates(decodeAs[[]map[string]any](t, w.must(t, w.owner, "GET", nodePath(node.ID)+"/evidence", "", http.StatusOK)))
	if len(got) != 2 || got[0] != "" || got[1] != "2026-10-01T17:30:00Z" {
		t.Errorf("evidence: committedAt = %q, want none and then the push's own", got)
	}

	w.must(t, w.owner, "POST", w.proj()+"/updates", `{"kind":"note","content":"hi"}`, http.StatusCreated)
	if got := updates(); got[0] != "" {
		t.Errorf("a person's note has committedAt %q", got[0])
	}
}
