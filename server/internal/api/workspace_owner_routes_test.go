package api

import (
	"net/http"
	"testing"
)

// The workspace owner through the real router on real PostgreSQL.

// rvStoreDbAdminCount counts the admins in the workspace roster as caller sees it.
func rvStoreDbAdminCount(t *testing.T, w *routeWorld, caller routeUser) int {
	t.Helper()
	n := 0
	for _, m := range decodeAs[[]memberView](t, w.must(t, caller, "GET", w.ws()+"/members", "", http.StatusOK)) {
		if m.Role == "admin" {
			n++
		}
	}
	return n
}

// rv4-FR-F134, F141, F146: a workspace always has an admin, its owner. They can
// neither step down nor leave; the routes answer 409 and say why.
func TestWorkspaceOwnerHandsOverBeforeLeaving(t *testing.T) {
	w := newCoverageWorld(t)
	ownerPath := w.ws() + "/members/" + w.owner.ID.String()
	memberPath := w.ws() + "/members/" + w.member.ID.String()
	const why = "the workspace owner hands the workspace over first"
	w.expectErrors(t, []errCase{
		{"step down", w.owner, "PATCH", ownerPath, `{"role":"member"}`, http.StatusConflict, "workspace_owner", why},
		{"leave", w.owner, "DELETE", ownerPath, "", http.StatusConflict, "workspace_owner", why},
		{"take over", w.member, "POST", w.ws() + "/transfer", `{"userId":` + js(w.member.ID.String()) + `}`, http.StatusForbidden, "forbidden", "only the workspace owner can hand it over"},
		{"hand to an outsider", w.owner, "POST", w.ws() + "/transfer", `{"userId":` + js(w.outsider.ID.String()) + `}`, http.StatusNotFound, "not_found", "workspace or member not found"},
	})
	if n := rvStoreDbAdminCount(t, w, w.owner); n != 1 {
		t.Fatalf("%d admins after the refusals, want 1", n)
	}

	w.must(t, w.owner, "POST", w.ws()+"/transfer", `{"userId":`+js(w.member.ID.String())+`}`, http.StatusOK)
	for _, m := range decodeAs[[]memberView](t, w.must(t, w.owner, "GET", w.ws()+"/members", "", http.StatusOK)) {
		if m.IsOwner != (m.UserID == w.member.ID.String()) || (m.IsOwner && m.Role != "admin") {
			t.Errorf("after the hand-over %+v, want the member as the one owner and an admin", m)
		}
	}
	w.must(t, w.member, "DELETE", memberPath, "", http.StatusConflict)
	w.must(t, w.owner, "DELETE", ownerPath, "", http.StatusOK)
}
