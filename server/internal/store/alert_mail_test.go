package store

import (
	"context"
	"os"
	"testing"
)

// An urgent request that lies unread goes out by email once, and never twice
// in an hour to the same person.
func TestUnreadUrgentRequestsAreMailedOnce(t *testing.T) {
	owner := os.Getenv("DATABASE_OWNER_URL") // the app may not change created_at
	if owner == "" {
		t.Skip("DATABASE_OWNER_URL not set")
	}
	w := newDelegateWorld(t)
	st, ctx := w.st, context.Background()
	audit, err := Open(ctx, owner)
	if err != nil {
		t.Fatal(err)
	}
	defer audit.Close()
	exec := func(sql string, args ...any) {
		t.Helper()
		if _, err := audit.Pool.Exec(ctx, sql, args...); err != nil {
			t.Fatal(err)
		}
	}
	take := func(when string, u *User, want int) *AlertMail {
		t.Helper()
		all, err := st.TakeAlertMail(ctx)
		if err != nil {
			t.Fatal(err)
		}
		var mine *AlertMail
		for i, m := range all {
			if m.UserID == u.ID {
				mine = &all[i]
			}
		}
		if got := mine != nil; got != (want > 0) || (got && mine.Urgent != want) {
			t.Fatalf("%s: %+v, want %d urgent", when, mine, want)
		}
		return mine
	}
	hourLater := func(u *User) {
		exec(`UPDATE insideout.users SET alert_mailed_at = now() - interval '61 minutes' WHERE id = $1`, u.ID)
	}
	n, err := st.AskUrgently(ctx, w.other.ID, w.card.ID, "The launch waits")
	if err != nil {
		t.Fatal(err)
	}
	take("just asked", w.member, 0)
	exec(`UPDATE insideout.notices SET created_at = now() - interval '11 minutes' WHERE id = $1`, n.ID)
	m := take("ten minutes unread", w.member, 1)
	if m.Email != w.member.Email {
		t.Fatalf("to %q, want %q", m.Email, w.member.Email)
	}
	hourLater(w.member)
	take("already mailed", w.member, 0)

	if err := st.AlertMailFailed(ctx, *m); err != nil {
		t.Fatal(err)
	}
	take("failed, tried again", w.member, 1)
	exec(`UPDATE insideout.notices SET mailed_to = NULL WHERE id = $1`, n.ID)
	take("within the hour", w.member, 0)

	hourLater(w.member)
	off, on := false, true
	if u, err := st.UpdateProfile(ctx, w.member.ID, w.member.Username, "", []string{}, nil, &off); err != nil || u.MailAlerts {
		t.Fatalf("switched off = %+v (%v)", u, err)
	}
	if u, err := st.UpdateProfile(ctx, w.member.ID, w.member.Username, "", []string{}, nil, nil); err != nil || u.MailAlerts {
		t.Fatalf("left alone = %+v (%v), want it still off", u, err)
	}
	take("switched off", w.member, 0)
	if _, err := st.UpdateProfile(ctx, w.member.ID, w.member.Username, "", []string{}, nil, &on); err != nil {
		t.Fatal(err)
	}
	if err := st.ReadNotice(ctx, w.member.ID, n.ID); err != nil {
		t.Fatal(err)
	}
	take("read", w.member, 0)
	exec(`UPDATE insideout.notices SET read_at = NULL WHERE id = $1`, n.ID)
	exec(`DELETE FROM insideout.workspace_memberships WHERE user_id = $1`, w.member.ID)
	take("left the workspace", w.member, 0)
}
