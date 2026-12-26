package api

import (
	"context"
	"fmt"
	"strings"
	"time"

	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

// RunAlertMail tells people by email about urgent requests they have not seen
// in the app, once a minute until ctx ends. Without a mail key it does nothing.
func (s *Server) RunAlertMail(ctx context.Context) {
	if !s.mail.Enabled() {
		return
	}
	tick := time.NewTicker(time.Minute)
	defer tick.Stop()
	for {
		s.sendAlertMail(ctx)
		select {
		case <-tick.C:
		case <-ctx.Done():
			return
		}
	}
}

func (s *Server) sendAlertMail(ctx context.Context) {
	due, err := s.store.TakeAlertMail(ctx)
	if err != nil {
		if ctx.Err() == nil {
			s.log.Error("alert mail: take", "error", err)
		}
		return
	}
	for _, m := range due {
		subject, text, html := alertMailBody(m, s.cfg.PublicURL)
		if err := s.mail.Send(ctx, m.Email, subject, text, html); err != nil {
			s.log.Error("alert mail: send", "error", err)
			// Also when the server is shutting down: ctx may have ended.
			back, cancel := context.WithTimeout(context.WithoutCancel(ctx), 5*time.Second)
			if err := s.store.AlertMailFailed(back, m); err != nil {
				s.log.Error("alert mail: put back", "error", err)
			}
			cancel()
		}
	}
}

func alertMailBody(m store.AlertMail, base string) (subject, text, html string) {
	count := func(n int, what string) string {
		if n == 1 {
			return "1 " + what
		}
		return fmt.Sprintf("%d %ss", n, what)
	}
	var parts []string
	if m.Urgent > 0 {
		parts = append(parts, count(m.Urgent, "urgent request"))
	}
	if m.Asked > 0 {
		parts = append(parts, count(m.Asked, "request")+" for access")
	}
	what := strings.Join(parts, " and ")
	verb := "wait"
	if m.Urgent+m.Asked == 1 {
		verb = "waits"
	}
	subject = what + " " + verb + " for you in InsideOut"
	text = fmt.Sprintf("%s.\n\nRead them: %s/alerts\n\nYou get at most one such email an hour. Turn them off in your profile: %s/profile", subject, base, base)
	html = fmt.Sprintf(`<!doctype html>
<html><body style="font-family:system-ui,-apple-system,sans-serif;line-height:1.6;color:#1a1a1a;">
<h2 style="margin-bottom:4px;">%s</h2>
<p><a href="%s/alerts" style="display:inline-block;padding:12px 24px;background:#3B5BFF;color:#ffffff;text-decoration:none;">Read them</a></p>
<p style="color:#666666;font-size:13px;">You get at most one such email an hour. <a href="%s/profile">Turn them off in your profile</a>.</p>
</body></html>`, subject, base, base)
	return subject, text, html
}
