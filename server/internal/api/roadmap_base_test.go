package api

import (
	"net/http"
	"testing"
)

// Two people edit one task (R4.3, 2026-12-26): the later save says what its
// text was based on, and does not take the other's place unseen.
func TestALaterSaveDoesNotEraseAColleaguesText(t *testing.T) {
	w := newTreeWorld(t)
	at := nodePath(w.shipping.ID)
	patch := func(body string, want int) string {
		t.Helper()
		return string(w.must(t, w.owner, "PATCH", at, body, want))
	}
	patch(`{"description":"Old","acceptance":"Old"}`, http.StatusOK)
	patch(`{"description":"Mia","base":{"description":"Old"}}`, http.StatusOK)

	refused := decodeAs[struct {
		Code string `json:"code"`
	}](t, w.must(t, w.owner, "PATCH", at, `{"description":"Olive","acceptance":"Olive","base":{"description":"Old","acceptance":"Old"}}`, http.StatusConflict))
	if refused.Code != "node_changed" {
		t.Errorf("code = %q", refused.Code)
	}
	if n := w.node(t, w.owner, w.shipping.ID); n.Description != "Mia" || n.Acceptance != "Old" {
		t.Errorf("a refused save wrote %q, %q", n.Description, n.Acceptance)
	}
	// Another field, the same words, or no base (the CLI and MCP) all go through.
	patch(`{"acceptance":"Olive","base":{"description":"Old","acceptance":"Old"}}`, http.StatusOK)
	patch(`{"description":"Mia","base":{"description":"Old"}}`, http.StatusOK)
	patch(`{"description":"Agent"}`, http.StatusOK)
	if n := w.node(t, w.owner, w.shipping.ID); n.Description != "Agent" || n.Acceptance != "Olive" {
		t.Errorf("stored %q, %q", n.Description, n.Acceptance)
	}
}
