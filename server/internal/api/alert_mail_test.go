package api

import (
	"net/http"
	"strings"
	"testing"

	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

func TestAlertMailSaysHowManyAndWhere(t *testing.T) {
	for _, c := range []struct {
		urgent, asked int
		want          string
	}{
		{1, 0, "1 urgent request waits for you in InsideOut"},
		{0, 1, "1 request for access waits for you in InsideOut"},
		{2, 3, "2 urgent requests and 3 requests for access wait for you in InsideOut"},
	} {
		subject, text, html := alertMailBody(store.AlertMail{Urgent: c.urgent, Asked: c.asked}, "https://x.test")
		if subject != c.want {
			t.Errorf("subject %q, want %q", subject, c.want)
		}
		for _, body := range []string{text, html} {
			if !strings.Contains(body, "https://x.test/alerts") || !strings.Contains(body, "https://x.test/profile") {
				t.Errorf("the links are missing: %q", body)
			}
		}
	}
}

func TestMailAlertsSwitch(t *testing.T) {
	w := newRouteWorld(t)
	patch := func(body string) userView {
		t.Helper()
		return decodeAs[userView](t, w.must(t, w.member, "PATCH", "/api/v1/me", body, http.StatusOK))
	}
	if !patch(`{"username":"M"}`).MailAlerts {
		t.Fatal("they are off before anyone switched them off")
	}
	if patch(`{"username":"M","mailAlerts":false}`).MailAlerts || patch(`{"username":"M"}`).MailAlerts {
		t.Fatal("they did not stay off")
	}
}
