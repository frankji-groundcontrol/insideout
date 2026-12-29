package store

import (
	"context"
	"errors"
	"fmt"
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

func TestRoadmapBookmarksAndSubtreeAlerts(t *testing.T) {
	w := newDelegateWorld(t)
	st, ctx := w.st, context.Background()
	outsider := mkUser(t, st)

	// An outsider cannot bookmark a node they cannot view.
	if err := st.AddBookmark(ctx, outsider.ID, w.payments.ID); !errors.Is(err, ErrNotFound) {
		t.Fatalf("outsider bookmark: want ErrNotFound, got %v", err)
	}

	// Owner bookmarks root and Payments; other AND acting member bookmark Payments.
	for _, pair := range []struct {
		u, n uuid.UUID
	}{
		{w.owner.ID, w.root.ID},
		{w.owner.ID, w.payments.ID},
		{w.owner.ID, w.payments.ID}, // idempotent
		{w.other.ID, w.payments.ID},
		{w.member.ID, w.payments.ID}, // acting member for self-skip check
	} {
		if err := st.AddBookmark(ctx, pair.u, pair.n); err != nil {
			t.Fatalf("bookmark (%s, %s): %v", pair.u, pair.n, err)
		}
	}

	list, err := st.ListBookmarks(ctx, w.owner.ID)
	if err != nil {
		t.Fatalf("list bookmarks: %v", err)
	}
	if len(list) != 2 || list[0].Node.ID != w.payments.ID || list[1].Node.ID != w.root.ID {
		t.Fatalf("want newest first [payments, root], got %d", len(list))
	}

	// Member edits a leaf under Payments: owner (bookmarked both root and
	// Payments) gets 1 notice, other gets 1, and member (actor) gets 0.
	if _, err := st.UpdateRoadmapNode(ctx, w.member.ID, w.card.ID, RoadmapNodeFields{Status: sptr("in_progress")}); err != nil {
		t.Fatalf("member start card: %v", err)
	}
	firstID := assertSingleFollowedUpdate(t, st, w.owner.ID, w.card.ID, "status:in_progress")
	assertNoFollowedUpdate(t, st, w.member.ID, w.card.ID)

	// Second edit updates the unread notice IN PLACE (stable UUID) and bumps event_rev.
	firstRev := getFollowedRev(t, st, w.owner.ID, w.card.ID)
	if _, err := st.UpdateRoadmapNode(ctx, w.member.ID, w.card.ID, RoadmapNodeFields{Status: sptr("pending")}); err != nil {
		t.Fatalf("member reopen card: %v", err)
	}
	secondID := assertSingleFollowedUpdate(t, st, w.owner.ID, w.card.ID, "status:pending")
	secondRev := getFollowedRev(t, st, w.owner.ID, w.card.ID)
	if firstID != secondID {
		t.Fatalf("collapsed followed_update changed UUID: %s -> %s", firstID, secondID)
	}
	if secondRev <= firstRev {
		t.Fatalf("expected event_rev to increment: %d -> %d", firstRev, secondRev)
	}
	if err := st.ReadNotice(ctx, w.owner.ID, firstID, firstRev); !errors.Is(err, ErrNoticeChanged) {
		t.Fatalf("stale rev read: want ErrNoticeChanged, got %v", err)
	}
	if err := st.ReadNotice(ctx, w.owner.ID, secondID, secondRev); err != nil {
		t.Fatalf("current rev read: %v", err)
	}

	// Cross-user RemoveBookmark isolation: removing other's bookmark never touches owner's.
	if err := st.RemoveBookmark(ctx, w.other.ID, w.root.ID); err != nil {
		t.Fatalf("other remove root: %v", err)
	}
	if ownerAfter, err := st.ListBookmarks(ctx, w.owner.ID); err != nil || len(ownerAfter) != 2 {
		t.Fatalf("cross-user RemoveBookmark affected owner: len=%d err=%v", len(ownerAfter), err)
	}

	// Adding a child under Payments notifies followers with note "added".
	added, err := st.CreateRoadmapNode(ctx, w.member.ID, w.project.ID, &w.payments.ID, "Apple Pay", "")
	if err != nil {
		t.Fatalf("member add child: %v", err)
	}
	assertSingleFollowedUpdate(t, st, w.other.ID, added.ID, "added")

	// Restricting Payments hides the bookmark AND stops alerts through the hidden
	// ancestor even when a child is independently shared with `other`.
	if err := st.SetPageRestricted(ctx, w.owner.ID, PageTask, w.payments.ID, true); err != nil {
		t.Fatalf("restrict payments: %v", err)
	}
	if err := st.SharePage(ctx, w.owner.ID, PageTask, w.refunds.ID, w.other.ID, PageGrant{Level: AccessView}); err != nil {
		t.Fatalf("share refunds: %v", err)
	}
	if _, err := st.UpdateRoadmapNode(ctx, w.member.ID, w.refunds.ID, RoadmapNodeFields{Status: sptr("in_progress")}); err != nil {
		t.Fatalf("edit refunds: %v", err)
	}
	assertNoFollowedUpdate(t, st, w.other.ID, w.refunds.ID)

	// Unbookmark while restricted really deletes the row so restoring access
	// does NOT bring the bookmark back (P2 #9).
	if err := st.RemoveBookmark(ctx, w.other.ID, w.payments.ID); err != nil {
		t.Fatalf("remove revoked bookmark: %v", err)
	}
	if err := st.SetPageRestricted(ctx, w.owner.ID, PageTask, w.payments.ID, false); err != nil {
		t.Fatalf("unrestrict payments: %v", err)
	}
	otherList, err := st.ListBookmarks(ctx, w.other.ID)
	if err != nil {
		t.Fatalf("list other bookmarks after restore: %v", err)
	}
	if len(otherList) != 0 {
		t.Fatalf("revoked bookmark reappeared after restore: got %d", len(otherList))
	}

	// RemoveMember clears bookmarks in that workspace; EraseUser clears all.
	// Verify with the RLS-bypassing owner pool AND positive preconditions!
	ownerSt := rvStoreDbOwnerStore(t)
	if err := st.AddBookmark(ctx, w.other.ID, w.shipping.ID); err != nil {
		t.Fatalf("other bookmark shipping: %v", err)
	}
	if got := countRawBookmarks(t, ownerSt, w.other.ID); got != 1 {
		t.Fatalf("precondition: expected 1 bookmark for other before removal, got %d", got)
	}
	if err := st.RemoveMember(ctx, w.owner.ID, w.project.WorkspaceID, w.other.ID); err != nil {
		t.Fatalf("remove member: %v", err)
	}
	if got := countRawBookmarks(t, ownerSt, w.other.ID); got != 0 {
		t.Fatalf("removed member still has %d bookmarks", got)
	}
	if got := countRawBookmarks(t, ownerSt, w.member.ID); got != 1 {
		t.Fatalf("precondition: expected 1 bookmark for member before erasure, got %d", got)
	}
	if err := st.EraseUser(ctx, w.member.ID); err != nil {
		t.Fatalf("erase member: %v", err)
	}
	if got := countRawBookmarks(t, ownerSt, w.member.ID); got != 0 {
		t.Fatalf("erased user still has %d bookmarks", got)
	}
}

func TestUrgentAlertNotDisplacedByFollowedUpdates(t *testing.T) {
	w := newDelegateWorld(t)
	st, ctx := w.st, context.Background()
	if _, err := st.AskUrgently(ctx, w.other.ID, w.payments.ID, "ship blocker"); err != nil {
		t.Fatalf("ask urgently: %v", err)
	}
	// Also create a direct quiet notice (assigned) so we prove follower traffic
	// cannot bury direct quiet notices either.
	directTask, err := st.CreateRoadmapNode(ctx, w.owner.ID, w.project.ID, &w.shipping.ID, "Direct task", "")
	if err != nil {
		t.Fatalf("create direct task: %v", err)
	}
	if _, err := st.DelegateRoadmapNode(ctx, w.owner.ID, directTask.ID, w.member.ID, "please check"); err != nil {
		t.Fatalf("delegate direct task: %v", err)
	}
	if err := st.AddBookmark(ctx, w.member.ID, w.payments.ID); err != nil {
		t.Fatalf("bookmark payments: %v", err)
	}
	for i := 0; i < 105; i++ {
		if _, err := st.CreateRoadmapNode(ctx, w.owner.ID, w.project.ID, &w.payments.ID, fmt.Sprintf("Task %d", i), ""); err != nil {
			t.Fatalf("create task %d: %v", i, err)
		}
	}
	notices, _, err := st.ListNotices(ctx, w.member.ID)
	if err != nil {
		t.Fatalf("list notices: %v", err)
	}
	var sawUrgent, sawDirect bool
	for _, n := range notices {
		if n.Kind == "urgent" && n.PageID == w.payments.ID {
			sawUrgent = true
		}
		if n.Kind == "assigned" && n.PageID == directTask.ID {
			sawDirect = true
		}
	}
	if !sawUrgent || !sawDirect {
		t.Fatalf("direct notices displaced by 105 followed_update rows (urgent=%v, assigned=%v, total=%d)", sawUrgent, sawDirect, len(notices))
	}
}

func TestBookmarksAndFollowerTriggerHandleParentCycle(t *testing.T) {
	w := newDelegateWorld(t)
	st, ctx := w.st, context.Background()
	if err := st.AddBookmark(ctx, w.owner.ID, w.card.ID); err != nil {
		t.Fatalf("bookmark card: %v", err)
	}
	if err := st.withUserContext(ctx, w.owner.ID, func(tx pgx.Tx) error {
		_, err := tx.Exec(ctx, `UPDATE insideout.roadmap_nodes SET parent_id = $2 WHERE id = $1`, w.payments.ID, w.card.ID)
		return err
	}); err != nil {
		t.Fatalf("force cycle: %v", err)
	}
	cctx, cancel := context.WithTimeout(ctx, 10*time.Second)
	defer cancel()
	if _, err := st.ListBookmarks(cctx, w.owner.ID); err != nil {
		t.Fatalf("ListBookmarks with cycle failed: %v", err)
	}
	if _, err := st.UpdateRoadmapNode(cctx, w.owner.ID, w.card.ID, RoadmapNodeFields{Status: sptr("in_progress")}); err != nil {
		t.Fatalf("UpdateRoadmapNode with cycle failed: %v", err)
	}
}

func assertSingleFollowedUpdate(t *testing.T, st *Store, userID, nodeID uuid.UUID, wantNote string) uuid.UUID {
	t.Helper()
	notices, _, err := st.ListNotices(context.Background(), userID)
	if err != nil {
		t.Fatalf("list notices: %v", err)
	}
	var found *Notice
	count := 0
	for i := range notices {
		n := &notices[i]
		if n.Kind == "followed_update" && n.PageID == nodeID {
			count++
			found = n
		}
	}
	if count != 1 || found.Note != wantNote {
		got := ""
		if found != nil {
			got = found.Note
		}
		t.Fatalf("followed_update for (%s, %s): want 1 %q, got %d (%q)", userID, nodeID, wantNote, count, got)
	}
	return found.ID
}

func assertNoFollowedUpdate(t *testing.T, st *Store, userID, nodeID uuid.UUID) {
	t.Helper()
	notices, _, err := st.ListNotices(context.Background(), userID)
	if err != nil {
		t.Fatalf("list notices: %v", err)
	}
	for _, n := range notices {
		if n.Kind == "followed_update" && n.PageID == nodeID {
			t.Fatalf("expected no followed_update for (%s, %s), got %q", userID, nodeID, n.Note)
		}
	}
}

func TestConcurrentBookmarkAddWaitsForMemberRemoval(t *testing.T) {
	w := newDelegateWorld(t)
	st, ctx := w.st, context.Background()
	ownerSt := rvStoreDbOwnerStore(t)

	tx, err := st.Pool.Begin(ctx)
	if err != nil {
		t.Fatalf("begin cleanup tx: %v", err)
	}
	defer func() { _ = tx.Rollback(ctx) }()
	if _, err := tx.Exec(ctx, `SELECT set_config('app.user_id', $1, true)`, w.owner.ID.String()); err != nil {
		t.Fatalf("set owner actor: %v", err)
	}
	if err := lockUserBookmarksTx(ctx, tx, w.other.ID); err != nil {
		t.Fatalf("acquire bookmark lock: %v", err)
	}
	if _, err := tx.Exec(ctx, `SELECT insideout._clear_member_bookmarks($1, $2)`, w.project.WorkspaceID, w.other.ID); err != nil {
		t.Fatalf("clear bookmarks: %v", err)
	}
	if _, err := tx.Exec(ctx, `DELETE FROM insideout.workspace_memberships WHERE workspace_id = $1 AND user_id = $2`, w.project.WorkspaceID, w.other.ID); err != nil {
		t.Fatalf("delete membership: %v", err)
	}

	addDone := make(chan error, 1)
	go func() {
		addDone <- st.AddBookmark(ctx, w.other.ID, w.shipping.ID)
	}()

	// Give AddBookmark a moment to block on the per-user advisory lock.
	select {
	case err := <-addDone:
		t.Fatalf("AddBookmark did not wait for cleanup lock (returned %v)", err)
	case <-time.After(150 * time.Millisecond):
	}

	if err := tx.Commit(ctx); err != nil {
		t.Fatalf("commit cleanup tx: %v", err)
	}
	if err := <-addDone; !errors.Is(err, ErrNotFound) {
		t.Fatalf("concurrent AddBookmark after removal: want ErrNotFound, got %v", err)
	}
	if got := countRawBookmarks(t, ownerSt, w.other.ID); got != 0 {
		t.Fatalf("orphan bookmark survived concurrent removal: %d", got)
	}
}

func getFollowedRev(t *testing.T, st *Store, userID, nodeID uuid.UUID) int {
	t.Helper()
	notices, _, err := st.ListNotices(context.Background(), userID)
	if err != nil {
		t.Fatalf("list notices: %v", err)
	}
	for _, n := range notices {
		if n.Kind == "followed_update" && n.PageID == nodeID {
			return n.EventRev
		}
	}
	t.Fatalf("no followed_update found for (%s, %s)", userID, nodeID)
	return 0
}

func countRawBookmarks(t *testing.T, st *Store, userID uuid.UUID) int {
	t.Helper()
	var n int
	if err := st.Pool.QueryRow(context.Background(), `SELECT count(*) FROM insideout.roadmap_bookmarks WHERE user_id = $1`, userID).Scan(&n); err != nil {
		t.Fatalf("count bookmarks: %v", err)
	}
	return n
}
