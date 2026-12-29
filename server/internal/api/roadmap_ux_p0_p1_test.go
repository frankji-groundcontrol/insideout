package api

import (
	"encoding/json"
	"net/http"
	"strings"
	"testing"

	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

func TestBookmarksPatchAndAgentAlertsPrivacy(t *testing.T) {
	w := newTreeWorld(t)

	// Bare PUT defaults to subtree; PATCH updates notifyMode only on existing bookmark.
	w.must(t, w.owner, "PUT", "/api/v1/roadmap/"+w.payments.ID.String()+"/bookmark", "", http.StatusNoContent)
	w.must(t, w.owner, "PATCH", "/api/v1/roadmap/"+w.payments.ID.String()+"/bookmark", `{"notifyMode":"node"}`, http.StatusNoContent)
	w.must(t, w.owner, "PATCH", "/api/v1/roadmap/"+w.shipping.ID.String()+"/bookmark", `{"notifyMode":"none"}`, http.StatusNotFound)
	w.must(t, w.owner, "PATCH", "/api/v1/roadmap/"+w.payments.ID.String()+"/bookmark", `{"notifyMode":"bad"}`, http.StatusBadRequest)

	// Repeated bare PUT preserves 'node'.
	w.must(t, w.owner, "PUT", "/api/v1/roadmap/"+w.payments.ID.String()+"/bookmark", "", http.StatusNoContent)
	body := w.must(t, w.owner, "GET", "/api/v1/bookmarks", "", http.StatusOK)
	var bms []bookmarkView
	if err := json.Unmarshal([]byte(body), &bms); err != nil || len(bms) != 1 || bms[0].NotifyMode != "node" {
		t.Fatalf("expected 1 bookmark with notifyMode=node, got %s err=%v", body, err)
	}

	// Switch to subtree, trigger an update, verify human sees viaNodeId while agent token strips it.
	w.must(t, w.owner, "PATCH", "/api/v1/roadmap/"+w.payments.ID.String()+"/bookmark", `{"notifyMode":"subtree"}`, http.StatusNoContent)
	if _, err := w.st.UpdateRoadmapNode(t.Context(), w.member.ID, w.card.ID, store.RoadmapNodeFields{Status: ptr("in_progress")}); err != nil {
		t.Fatal(err)
	}
	humanAlerts := decodeAs[alertsView](t, w.must(t, w.owner, "GET", "/api/v1/alerts", "", http.StatusOK))
	var foundHuman *noticeView
	for i := range humanAlerts.Quiet {
		if humanAlerts.Quiet[i].Kind == "followed_update" {
			foundHuman = &humanAlerts.Quiet[i]
		}
	}
	if foundHuman == nil || foundHuman.EventDetail == nil || foundHuman.EventDetail.ViaNodeID == nil {
		t.Fatalf("human GET /alerts missing viaNodeId attribution: %+v", foundHuman)
	}

	agent := w.asAgent(t, w.owner)
	agentAlerts := decodeAs[alertsView](t, w.must(t, agent, "GET", "/api/v1/alerts", "", http.StatusOK))
	for _, q := range agentAlerts.Quiet {
		if q.Kind == "followed_update" && q.EventDetail != nil && (q.EventDetail.ViaNodeID != nil || q.EventDetail.ViaTitle != "") {
			t.Fatalf("agent GET /alerts leaked personal bookmark attribution: %+v", q.EventDetail)
		}
	}

	// Legacy unbounded /alerts/quiet/read returns 400 upgrade guidance.
	w.must(t, w.owner, "POST", "/api/v1/alerts/quiet/read", "", http.StatusBadRequest)

	// Scoped CAS batch read works for humans and is refused for agent tokens.
	payload := `{"kind":"followed_update","items":[{"id":"` + foundHuman.ID + `","eventRev":` + itoa(foundHuman.EventRev) + `}]}`
	w.must(t, agent, "POST", "/api/v1/alerts/read", payload, http.StatusForbidden)

	// Stale alert-originated PATCH bookmark (wrong eventRev) returns HTTP 409 notice_changed.
	stalePatch := `{"notifyMode":"none","noticeId":"` + foundHuman.ID + `","eventRev":` + itoa(foundHuman.EventRev+99) + `}`
	staleBody := w.must(t, w.owner, "PATCH", "/api/v1/roadmap/"+w.payments.ID.String()+"/bookmark", stalePatch, http.StatusConflict)
	if !json.Valid([]byte(staleBody)) || !strings.Contains(staleBody, "notice_changed") {
		t.Fatalf("expected 409 notice_changed, got %s", staleBody)
	}
	// Matching alert-originated PATCH bookmark succeeds (204), and repeating it
	// fails with 409 notice_changed because notify_mode is already 'none'.
	okPatch := `{"notifyMode":"none","noticeId":"` + foundHuman.ID + `","eventRev":` + itoa(foundHuman.EventRev) + `}`
	w.must(t, w.owner, "PATCH", "/api/v1/roadmap/"+w.payments.ID.String()+"/bookmark", okPatch, http.StatusNoContent)
	w.must(t, w.owner, "PATCH", "/api/v1/roadmap/"+w.payments.ID.String()+"/bookmark", okPatch, http.StatusConflict)

	// Explicit null/empty notifyMode on PUT returns 400.
	w.must(t, w.owner, "PUT", "/api/v1/roadmap/"+w.payments.ID.String()+"/bookmark", `{"notifyMode":null}`, http.StatusBadRequest)
	w.must(t, w.owner, "PUT", "/api/v1/roadmap/"+w.payments.ID.String()+"/bookmark", `{"notifyMode":""}`, http.StatusBadRequest)

	// SharePage with already-refused noticeId returns HTTP 409 notice_changed (not 500).
	if err := w.st.SetPageRestricted(t.Context(), w.owner.ID, store.PageTask, w.shipping.ID, true); err != nil {
		t.Fatal(err)
	}
	if err := w.st.AskAccess(t.Context(), w.member.ID, store.PageTask, w.shipping.ID, "please"); err != nil {
		t.Fatal(err)
	}
	ownerAlerts := decodeAs[alertsView](t, w.must(t, w.owner, "GET", "/api/v1/alerts", "", http.StatusOK))
	var askID string
	for _, q := range ownerAlerts.Quiet {
		if q.Kind == "access_asked" && q.Page.ID == w.shipping.ID.String() {
			askID = q.ID
		}
	}
	if askID == "" {
		t.Fatalf("expected open access_asked alert for shipping")
	}
	w.must(t, w.owner, "POST", "/api/v1/alerts/"+askID+"/refuse", "", http.StatusOK)
	refusedShare := `{"level":"view","below":true,"noticeId":"` + askID + `"}`
	shareBody := w.must(t, w.owner, "PUT", "/api/v1/roadmap/"+w.shipping.ID.String()+"/access/"+w.member.ID.String(), refusedShare, http.StatusConflict)
	if !strings.Contains(shareBody, "notice_changed") {
		t.Fatalf("expected 409 notice_changed sharing refused request, got %s", shareBody)
	}

	res := decodeAs[map[string]int](t, w.must(t, w.owner, "POST", "/api/v1/alerts/read", payload, http.StatusOK))
	if res["applied"] != 1 || res["skipped"] != 0 {
		t.Fatalf("expected applied=1 skipped=0, got %+v", res)
	}
}

func ptr(s string) *string { return &s }

func itoa(n int) string {
	b, _ := json.Marshal(n)
	return string(b)
}
