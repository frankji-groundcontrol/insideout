package api

import (
	"net/http"
	"testing"
	"time"
)

func TestAlertsWaitForThePerson(t *testing.T) {
	w := newRouteWorld(t)
	late := w.roadmapNode(t, "Ship it")
	yesterday := time.Now().UTC().AddDate(0, 0, -1).Format(time.DateOnly)
	w.must(t, w.owner, "PATCH", "/api/v1/roadmap/"+late, `{"deadline":"`+yesterday+`"}`, http.StatusOK)
	alerts := func(as routeUser) alertsView {
		t.Helper()
		return decodeAs[alertsView](t, w.must(t, as, "GET", "/api/v1/alerts", "", http.StatusOK))
	}
	if a := alerts(w.owner); len(a.Late) != 1 || a.LateRead || len(a.Urgent) != 0 {
		t.Fatalf("owner = %+v, want one late task, unread", a)
	}
	if a := alerts(w.member); len(a.Late) != 0 || !a.LateRead {
		t.Fatalf("member = %+v, want nothing late", a)
	}
	w.must(t, w.owner, "POST", "/api/v1/alerts/late/read", "", http.StatusOK)
	if a := alerts(w.owner); len(a.Late) != 1 || !a.LateRead {
		t.Fatalf("read = %+v, want it read, still late", a)
	}

	urgent := "/api/v1/roadmap/" + late + "/urgent"
	w.must(t, w.member, "POST", urgent, `{"reason":"  "}`, http.StatusBadRequest)
	n := decodeAs[noticeView](t, w.must(t, w.member, "POST", urgent, `{"reason":"Customers wait"}`, http.StatusCreated))
	if a := alerts(w.owner); len(a.Urgent) != 1 || a.Urgent[0].Note != "Customers wait" || a.Urgent[0].Read || a.Urgent[0].Page.ID != late {
		t.Fatalf("urgent = %+v, want the request, unread", a.Urgent)
	}
	w.must(t, w.owner, "POST", "/api/v1/alerts/"+n.ID+"/read", "", http.StatusOK)
	if a := alerts(w.member); len(a.Sent) != 1 || !a.Sent[0].Read {
		t.Fatalf("sent = %+v, want it read", a.Sent)
	}
	w.must(t, w.member, "DELETE", urgent, "", http.StatusOK)
	w.must(t, w.member, "DELETE", urgent, "", http.StatusNotFound)
	w.must(t, w.member, "POST", "/api/v1/roadmap/"+late+"/access/ask", `{"note":""}`, http.StatusAccepted)
}
