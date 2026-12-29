package store

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
)

func TestBookmarkNotifyModesAndRLSWrites(t *testing.T) {
	w := newDelegateWorld(t)
	st, ctx := w.st, context.Background()

	// Explicit mode='none' suppresses all subtree and node alerts.
	if err := st.AddBookmark(ctx, w.other.ID, w.payments.ID, "none"); err != nil {
		t.Fatalf("bookmark mode none: %v", err)
	}
	// Repeated bare PUT preserves existing 'none' mode.
	if err := st.AddBookmark(ctx, w.other.ID, w.payments.ID); err != nil {
		t.Fatalf("bare re-PUT: %v", err)
	}
	list, err := st.ListBookmarks(ctx, w.other.ID)
	if err != nil || len(list) != 1 || list[0].NotifyMode != "none" {
		t.Fatalf("expected preserved mode=none, got len=%d err=%v", len(list), err)
	}
	if _, err := st.UpdateRoadmapNode(ctx, w.member.ID, w.card.ID, RoadmapNodeFields{Status: sptr("in_progress")}); err != nil {
		t.Fatalf("edit card: %v", err)
	}
	assertNoFollowedUpdate(t, st, w.other.ID, w.card.ID)

	// Switch to 'node': alerts on payments itself, NOT on child card.
	if err := st.SetBookmarkNotifyMode(ctx, w.other.ID, w.payments.ID, "node"); err != nil {
		t.Fatalf("set mode node: %v", err)
	}
	if _, err := st.UpdateRoadmapNode(ctx, w.member.ID, w.card.ID, RoadmapNodeFields{Status: sptr("pending")}); err != nil {
		t.Fatalf("edit card again: %v", err)
	}
	assertNoFollowedUpdate(t, st, w.other.ID, w.card.ID)
	if _, err := st.UpdateRoadmapNode(ctx, w.owner.ID, w.payments.ID, RoadmapNodeFields{Status: sptr("in_progress")}); err != nil {
		t.Fatalf("edit payments: %v", err)
	}
	assertSingleFollowedUpdate(t, st, w.other.ID, w.payments.ID, "status:in_progress")

	// SetBookmarkNotifyMode never upserts a missing bookmark.
	if err := st.SetBookmarkNotifyMode(ctx, w.other.ID, w.shipping.ID, "subtree"); !errors.Is(err, ErrNotFound) {
		t.Fatalf("update missing bookmark: want ErrNotFound, got %v", err)
	}
	if err := st.SetBookmarkNotifyMode(ctx, w.other.ID, w.payments.ID, "bogus"); !errors.Is(err, ErrInvalidNotifyMode) {
		t.Fatalf("invalid mode: want ErrInvalidNotifyMode, got %v", err)
	}

	// App-role column-scoped UPDATE & RLS checks.
	if _, err := asApp(t, st, w.other.ID, "", `UPDATE insideout.roadmap_bookmarks SET node_id = node_id`); err == nil {
		t.Fatalf("expected immutable node_id UPDATE to be denied for insideout_app")
	} else {
		var pgErr *pgconn.PgError
		if !errors.As(err, &pgErr) || pgErr.Code != "42501" {
			t.Fatalf("expected SQLSTATE 42501 for immutable node_id UPDATE, got %v", err)
		}
	}
	if tag, err := asApp(t, st, w.member.ID, "", `UPDATE insideout.roadmap_bookmarks SET notify_mode = 'none' WHERE user_id = '`+w.other.ID.String()+`'`); err != nil || tag.RowsAffected() != 0 {
		t.Fatalf("peer UPDATE got tag=%v err=%v, want 0 rows nil err", tag.RowsAffected(), err)
	}
	if tag, err := asApp(t, st, uuid.Nil, "", `UPDATE insideout.roadmap_bookmarks SET notify_mode = 'none'`); err != nil || tag.RowsAffected() != 0 {
		t.Fatalf("actorless UPDATE got tag=%v err=%v, want 0 rows nil err", tag.RowsAffected(), err)
	}
	// Revoking access blocks notify_mode UPDATE while _remove_bookmark still deletes.
	if err := st.SetPageRestricted(ctx, w.owner.ID, PageTask, w.payments.ID, true); err != nil {
		t.Fatalf("restrict payments: %v", err)
	}
	if err := st.SetBookmarkNotifyMode(ctx, w.other.ID, w.payments.ID, "none"); !errors.Is(err, ErrNotFound) {
		t.Fatalf("revoked UPDATE: want ErrNotFound, got %v", err)
	}
	if err := st.RemoveBookmark(ctx, w.other.ID, w.payments.ID); err != nil {
		t.Fatalf("remove revoked: %v", err)
	}
}

func TestFollowedDetailPrivacyMergeAndPartialDedup(t *testing.T) {
	w := newDelegateWorld(t)
	st, ctx := w.st, context.Background()
	ownerSt := rvStoreDbOwnerStore(t)

	if err := st.AddBookmark(ctx, w.owner.ID, w.root.ID, "subtree"); err != nil {
		t.Fatalf("bookmark root: %v", err)
	}
	if err := st.AddBookmark(ctx, w.owner.ID, w.payments.ID, "subtree"); err != nil {
		t.Fatalf("bookmark payments: %v", err)
	}

	// Shift deadline then status: BOTH changes survive in merged event_detail,
	// and viaNodeId picks nearest visible bookmark (payments, not root).
	dl := time.Date(2027, 1, 20, 0, 0, 0, 0, time.UTC)
	if _, err := st.UpdateRoadmapNode(ctx, w.member.ID, w.card.ID, RoadmapNodeFields{Deadline: &dl}); err != nil {
		t.Fatalf("set deadline: %v", err)
	}
	if _, err := st.UpdateRoadmapNode(ctx, w.member.ID, w.card.ID, RoadmapNodeFields{Status: sptr("in_progress")}); err != nil {
		t.Fatalf("set status: %v", err)
	}
	notices, _, err := st.ListNotices(ctx, w.owner.ID)
	if err != nil {
		t.Fatalf("list notices: %v", err)
	}
	var got *Notice
	for i := range notices {
		if notices[i].Kind == "followed_update" && notices[i].PageID == w.card.ID {
			got = &notices[i]
		}
	}
	if got == nil || got.EventDetail == nil {
		t.Fatalf("expected followed_update with EventDetail, got %+v", got)
	}
	if got.EventDetail.ViaNodeID == nil || *got.EventDetail.ViaNodeID != w.payments.ID.String() {
		t.Fatalf("expected nearest viaNodeId=%s, got %+v", w.payments.ID, got.EventDetail.ViaNodeID)
	}
	if _, ok := got.EventDetail.Changes["deadline"]; !ok {
		t.Fatalf("earlier deadline change lost during status collapse: %+v", got.EventDetail.Changes)
	}
	if stDiff, ok := got.EventDetail.Changes["status"]; !ok || stDiff.From == nil || *stDiff.From != "pending" || stDiff.To == nil || *stDiff.To != "in_progress" {
		t.Fatalf("unexpected status diff: %+v", stDiff)
	}

	// Raw DB event_detail must never persist snapshot titles or usernames.
	var raw string
	if err := ownerSt.Pool.QueryRow(ctx, `SELECT event_detail::text FROM insideout.notices WHERE id = $1`, got.ID).Scan(&raw); err != nil {
		t.Fatalf("read raw event_detail: %v", err)
	}
	var parsed map[string]any
	if err := json.Unmarshal([]byte(raw), &parsed); err != nil {
		t.Fatalf("parse raw json: %v", err)
	}
	for _, forbidden := range []string{"viaTitle", "parentTitle", "ownerName"} {
		if _, exists := parsed[forbidden]; exists {
			t.Fatalf("raw event_detail leaked snapshot key %q: %s", forbidden, raw)
		}
	}

	// CHECK constraint rejects event_detail on urgent rows (verify with a valid
	// control row first so RLS cannot mask a missing CHECK).
	if err := st.withUserContext(ctx, w.other.ID, func(tx pgx.Tx) error {
		_, err := tx.Exec(ctx, `
			INSERT INTO insideout.notices (workspace_id, user_id, sender_id, kind, node_id, note)
			VALUES ($1, $2, $3, 'urgent', $4, 'ok')`,
			w.project.WorkspaceID, w.member.ID, w.other.ID, w.payments.ID)
		return err
	}); err != nil {
		t.Fatalf("valid urgent control insert failed: %v", err)
	}
	err = st.withUserContext(ctx, w.other.ID, func(tx pgx.Tx) error {
		_, err := tx.Exec(ctx, `
			INSERT INTO insideout.notices (workspace_id, user_id, sender_id, kind, node_id, note, event_detail)
			VALUES ($1, $2, $3, 'urgent', $4, 'bad', '{}'::jsonb)`,
			w.project.WorkspaceID, w.member.ID, w.other.ID, w.payments.ID)
		return err
	})
	var pgErr *pgconn.PgError
	if !errors.As(err, &pgErr) || pgErr.Code != "23514" || pgErr.ConstraintName != "notices_event_detail_check" {
		t.Fatalf("expected SQLSTATE 23514 notices_event_detail_check, got %v", err)
	}

	// Reversing status keeps the row stable and drops status from changes while preserving deadline.
	if _, err := st.UpdateRoadmapNode(ctx, w.member.ID, w.card.ID, RoadmapNodeFields{Status: sptr("pending")}); err != nil {
		t.Fatalf("revert status: %v", err)
	}
	notices, _, err = st.ListNotices(ctx, w.owner.ID)
	if err != nil {
		t.Fatal(err)
	}
	got = nil
	for i := range notices {
		if notices[i].Kind == "followed_update" && notices[i].PageID == w.card.ID {
			got = &notices[i]
		}
	}
	if got == nil {
		t.Fatalf("expected row to stay after status reversal")
	}
	if _, hasStatus := got.EventDetail.Changes["status"]; hasStatus {
		t.Fatalf("expected reverted status key to drop from changes: %+v", got.EventDetail.Changes)
	}
	if _, hasDL := got.EventDetail.Changes["deadline"]; !hasDL {
		t.Fatalf("expected earlier deadline to remain after status reversal: %+v", got.EventDetail.Changes)
	}

	// Earlier claimStartedLeaf (when member started card) legitimately recorded
	// owner=<nil>->member. Delegating card to owner must suppress the NEW owner
	// diff (owner->w.owner) while keeping the earlier unseen deadline diff!
	if _, err := st.DelegateRoadmapNode(ctx, w.member.ID, w.card.ID, w.owner.ID, "take this"); err != nil {
		t.Fatalf("delegate card to owner: %v", err)
	}
	notices, _, err = st.ListNotices(ctx, w.owner.ID)
	if err != nil {
		t.Fatal(err)
	}
	var keptFollowed, sawAssigned bool
	for _, n := range notices {
		if n.Kind == "assigned" && n.PageID == w.card.ID {
			sawAssigned = true
		}
		if n.Kind == "followed_update" && n.PageID == w.card.ID {
			keptFollowed = true
			if n.Note != "deadline" {
				t.Fatalf("expected recomputed legacy note \"deadline\" after stripping superseded fields, got %q", n.Note)
			}
			var rawOwnerTo string
			if err := ownerSt.Pool.QueryRow(ctx, `SELECT COALESCE(event_detail->'changes'->'owner'->>'to', '') FROM insideout.notices WHERE id = $1`, n.ID).Scan(&rawOwnerTo); err != nil {
				t.Fatal(err)
			}
			if rawOwnerTo == w.owner.ID.String() {
				t.Fatalf("direct assigned notice failed to suppress delegate owner diff: rawOwnerTo=%s", rawOwnerTo)
			}
			if _, hasDL := n.EventDetail.Changes["deadline"]; !hasDL {
				t.Fatalf("direct assigned notice wiped earlier unseen deadline diff: %+v", n.EventDetail.Changes)
			}
		}
	}
	if !sawAssigned || !keptFollowed {
		t.Fatalf("want sawAssigned=true keptFollowed=true, got %v/%v", sawAssigned, keptFollowed)
	}

	// And delegating a brand-new untouched node emits direct 'assigned' with ZERO followed_update.
	if _, err := st.DelegateRoadmapNode(ctx, w.member.ID, w.refunds.ID, w.owner.ID, "please own"); err != nil {
		t.Fatalf("delegate refunds: %v", err)
	}
	assertNoFollowedUpdate(t, st, w.owner.ID, w.refunds.ID)
}

func TestHiddenFollowedUnreadAndCASBatchRead(t *testing.T) {
	w := newDelegateWorld(t)
	st, ctx := w.st, context.Background()

	if err := st.AddBookmark(ctx, w.member.ID, w.payments.ID, "subtree"); err != nil {
		t.Fatalf("bookmark payments: %v", err)
	}
	for i := 0; i < 105; i++ {
		if _, err := st.CreateRoadmapNode(ctx, w.owner.ID, w.project.ID, &w.payments.ID, fmt.Sprintf("Item %d", i), ""); err != nil {
			t.Fatalf("create %d: %v", i, err)
		}
	}

	snap, err := st.ListNoticesSnapshot(ctx, w.member.ID)
	if err != nil {
		t.Fatalf("snapshot: %v", err)
	}
	if snap.HiddenFollowedUnread != 55 {
		t.Fatalf("want 55 hidden unread, got %d", snap.HiddenFollowedUnread)
	}
	items := make([]NoticeReadItem, 0, 50)
	for _, n := range snap.Notices {
		if n.Kind == "followed_update" {
			items = append(items, NoticeReadItem{ID: n.ID, EventRev: n.EventRev})
		}
	}
	if len(items) != 50 {
		t.Fatalf("want 50 returned followed_update rows, got %d", len(items))
	}
	// Stale rev is skipped cleanly while fresh ones apply.
	items[0].EventRev++
	applied, skipped, err := st.ReadNoticesScoped(ctx, w.member.ID, "followed_update", items)
	if err != nil || applied != 49 || skipped != 1 {
		t.Fatalf("want applied=49 skipped=1 err=nil, got applied=%d skipped=%d err=%v", applied, skipped, err)
	}
	snap2, err := st.ListNoticesSnapshot(ctx, w.member.ID)
	if err != nil {
		t.Fatal(err)
	}
	// 1 skipped + 55 previously hidden = 56 total unread; 50 returned -> 6 hidden.
	if snap2.HiddenFollowedUnread != 6 {
		t.Fatalf("want 6 hidden unread after 49 acks, got %d", snap2.HiddenFollowedUnread)
	}

	// Bookmark health counts unread once per viaNodeId and flags overdue leaves.
	past := time.Now().UTC().AddDate(0, 0, -3)
	if _, err := st.UpdateRoadmapNode(ctx, w.owner.ID, w.card.ID, RoadmapNodeFields{Deadline: &past}); err != nil {
		t.Fatalf("set past deadline: %v", err)
	}
	bms, err := st.ListBookmarks(ctx, w.member.ID)
	if err != nil || len(bms) != 1 {
		t.Fatalf("list bookmarks: len=%d err=%v", len(bms), err)
	}
	if bms[0].Late < 1 || bms[0].UnreadCount < 50 {
		t.Fatalf("expected late>=1 unread>=50, got late=%d unread=%d", bms[0].Late, bms[0].UnreadCount)
	}
}

func TestParentWritableAndAssignedInside(t *testing.T) {
	w := newDelegateWorld(t)
	st, ctx := w.st, context.Background()

	// Owner explicitly owns a deep node under unowned fallback root.
	deep, err := st.CreateRoadmapNode(ctx, w.owner.ID, w.project.ID, &w.payments.ID, "UI design", "")
	if err != nil {
		t.Fatal(err)
	}
	if _, err := st.UpdateRoadmapNode(ctx, w.owner.ID, deep.ID, RoadmapNodeFields{OwnerID: &w.owner.ID}); err != nil {
		t.Fatal(err)
	}
	// Also test delegate owns parent (payments) and opens child (card).
	cardView, err := st.ReadRoadmapNode(ctx, w.member.ID, w.card.ID)
	if err != nil {
		t.Fatal(err)
	}
	if !cardView.Node.ParentWritable {
		t.Fatalf("expected delegate owning payments to have ParentWritable=true on card")
	}
	payView, err := st.ReadRoadmapNode(ctx, w.member.ID, w.payments.ID)
	if err != nil {
		t.Fatal(err)
	}
	if payView.Node.ParentWritable {
		t.Fatalf("expected delegate on payments root to have ParentWritable=false")
	}

	roots, err := st.ListMyRoadmapRoots(ctx, w.owner.ID, w.project.WorkspaceID)
	if err != nil || len(roots) != 1 {
		t.Fatalf("expected 1 fallback root for owner, got %d err=%v", len(roots), err)
	}
	found := false
	for _, a := range roots[0].AssignedInside {
		if a.ID == deep.ID {
			found = true
		}
	}
	if !found {
		t.Fatalf("expected deep node %s in AssignedInside, got %+v", deep.ID, roots[0].AssignedInside)
	}
}

func TestAuditFixesSameTxDedupDeclinedCreatorAndStaleVia(t *testing.T) {
	w := newDelegateWorld(t)
	st, ctx := w.st, context.Background()

	// 1. Same-tx pending -> in_progress -> done strips intermediate status and
	//    retires the empty op='update' followed_update row for the recipient of 'finished'.
	if err := st.AddBookmark(ctx, w.owner.ID, w.payments.ID, "subtree"); err != nil {
		t.Fatal(err)
	}
	if _, err := st.AskUrgently(ctx, w.owner.ID, w.card.ID, "need this done"); err != nil {
		t.Fatalf("ask urgent: %v", err)
	}
	if err := st.withUserContext(ctx, w.member.ID, func(tx pgx.Tx) error {
		if _, err := tx.Exec(ctx, `UPDATE insideout.roadmap_nodes SET status = 'in_progress' WHERE id = $1`, w.card.ID); err != nil {
			return err
		}
		_, err := tx.Exec(ctx, `UPDATE insideout.roadmap_nodes SET status = 'done' WHERE id = $1`, w.card.ID)
		return err
	}); err != nil {
		t.Fatalf("same-tx finish: %v", err)
	}
	assertNoFollowedUpdate(t, st, w.owner.ID, w.card.ID)

	// 2. Member shifting deadline on owner-created item notifies owner with op='update'.
	item, err := st.CreateRoadmapNode(ctx, w.owner.ID, w.project.ID, &w.payments.ID, "Ship checklist", "")
	if err != nil {
		t.Fatal(err)
	}
	dl1 := time.Date(2027, 2, 10, 0, 0, 0, 0, time.UTC)
	if _, err := st.UpdateRoadmapNode(ctx, w.member.ID, item.ID, RoadmapNodeFields{Deadline: &dl1}); err != nil {
		t.Fatal(err)
	}
	notices, _, err := st.ListNotices(ctx, w.owner.ID)
	if err != nil {
		t.Fatal(err)
	}
	sawItemDL := false
	for _, n := range notices {
		if n.Kind == "followed_update" && n.PageID == item.ID && n.EventDetail != nil && n.EventDetail.Op == "update" {
			if dl := n.EventDetail.Changes["deadline"]; dl.To != nil && *dl.To == "2027-02-10" {
				sawItemDL = true
			}
		}
	}
	if !sawItemDL {
		t.Fatalf("expected deadline update notice for owner on member edit")
	}
	if err := st.AddBookmark(ctx, w.other.ID, w.payments.ID, "subtree"); err != nil {
		t.Fatal(err)
	}
	created, err := st.CreateRoadmapNode(ctx, w.owner.ID, w.project.ID, &w.payments.ID, "Tracked item", "")
	if err != nil {
		t.Fatal(err)
	}
	// Member subsequently edits status; CreatorName must stay w.owner's username.
	if _, err := st.UpdateRoadmapNode(ctx, w.member.ID, created.ID, RoadmapNodeFields{Status: sptr("in_progress")}); err != nil {
		t.Fatal(err)
	}
	notices, _, err = st.ListNotices(ctx, w.other.ID)
	if err != nil {
		t.Fatal(err)
	}
	var trackedNotice *Notice
	for i := range notices {
		if notices[i].Kind == "followed_update" && notices[i].PageID == created.ID {
			trackedNotice = &notices[i]
		}
	}
	if trackedNotice == nil || trackedNotice.EventDetail == nil || trackedNotice.EventDetail.CreatorName != w.owner.Username {
		t.Fatalf("expected CreatorName=%q, got %+v", w.owner.Username, trackedNotice)
	}
	if trackedNotice.EventDetail.ViaNodeID == nil || *trackedNotice.EventDetail.ViaNodeID != w.payments.ID.String() {
		t.Fatalf("expected valid viaNodeId=%s, got %+v", w.payments.ID, trackedNotice.EventDetail.ViaNodeID)
	}

	// 3. Remove and recreate bookmark: old notice must NOT attribute to the new
	//    bookmark (created_at > notice.created_at) and unreadCount must stay 0.
	if err := st.RemoveBookmark(ctx, w.other.ID, w.payments.ID); err != nil {
		t.Fatal(err)
	}
	if err := st.AddBookmark(ctx, w.other.ID, w.payments.ID, "subtree"); err != nil {
		t.Fatal(err)
	}
	notices, _, err = st.ListNotices(ctx, w.other.ID)
	if err != nil {
		t.Fatal(err)
	}
	for _, n := range notices {
		if n.Kind == "followed_update" && n.PageID == created.ID && n.EventDetail != nil && n.EventDetail.ViaNodeID != nil {
			t.Fatalf("recreated bookmark should not claim older notice: %+v", n.EventDetail)
		}
	}
	bms, err := st.ListBookmarks(ctx, w.other.ID)
	if err != nil || len(bms) != 1 || bms[0].UnreadCount != 0 {
		t.Fatalf("expected unreadCount=0 after remove/recreate, got %+v err=%v", bms, err)
	}

	// 4. Declined notice emitted in same tx as deadline shift keeps deadline diff.
	if err := st.AddBookmark(ctx, w.member.ID, w.refunds.ID, "subtree"); err != nil {
		t.Fatal(err)
	}
	ownerSt := rvStoreDbOwnerStore(t)
	tx, err := ownerSt.Pool.Begin(ctx)
	if err != nil {
		t.Fatal(err)
	}
	defer tx.Rollback(ctx)
	if _, err := tx.Exec(ctx, `SELECT set_config('app.user_id', $1, true)`, w.owner.ID.String()); err != nil {
		t.Fatal(err)
	}
	if _, err := tx.Exec(ctx, `INSERT INTO insideout.notices (workspace_id, user_id, sender_id, kind, node_id, note) VALUES ($1, $2, $3, 'declined', $4, '2027-02-20')`, w.project.WorkspaceID, w.member.ID, w.owner.ID, w.refunds.ID); err != nil {
		t.Fatal(err)
	}
	if _, err := tx.Exec(ctx, `UPDATE insideout.roadmap_nodes SET deadline = '2027-04-01T00:00:00Z' WHERE id = $1`, w.refunds.ID); err != nil {
		t.Fatal(err)
	}
	if err := tx.Commit(ctx); err != nil {
		t.Fatal(err)
	}
	notices, _, err = st.ListNotices(ctx, w.member.ID)
	if err != nil {
		t.Fatal(err)
	}
	sawDL := false
	for _, n := range notices {
		if n.Kind == "followed_update" && n.PageID == w.refunds.ID && n.EventDetail != nil {
			if _, ok := n.EventDetail.Changes["deadline"]; ok {
				sawDL = true
			}
		}
	}
	if !sawDL {
		t.Fatalf("expected declined in same tx NOT to suppress actual deadline shift")
	}

	// 5. assignedInside finds assigned leaf under unowned root -> unowned group.
	unownedRoot, err := st.CreateRoadmapNode(ctx, w.owner.ID, w.project.ID, nil, "Unowned Root", "")
	if err != nil {
		t.Fatal(err)
	}
	unownedGroup, err := st.CreateRoadmapNode(ctx, w.owner.ID, w.project.ID, &unownedRoot.ID, "Unowned Group", "")
	if err != nil {
		t.Fatal(err)
	}
	assignedLeaf, err := st.CreateRoadmapNode(ctx, w.owner.ID, w.project.ID, &unownedGroup.ID, "Assigned Leaf", "")
	if err != nil {
		t.Fatal(err)
	}
	if _, err := st.UpdateRoadmapNode(ctx, w.owner.ID, assignedLeaf.ID, RoadmapNodeFields{OwnerID: &w.owner.ID}); err != nil {
		t.Fatal(err)
	}
	roots, err := st.ListMyRoadmapRoots(ctx, w.owner.ID, w.project.WorkspaceID)
	if err != nil {
		t.Fatal(err)
	}
	foundLeaf := false
	for _, r := range roots {
		if r.Node.ID == unownedRoot.ID {
			for _, a := range r.AssignedInside {
				if a.ID == assignedLeaf.ID {
					foundLeaf = true
				}
			}
		}
	}
	if !foundLeaf {
		t.Fatalf("expected assigned leaf %s under unowned root->group in AssignedInside, got %+v", assignedLeaf.ID, roots)
	}

	// 6. SharePage with noticeID returns ErrNoticeChanged after RefuseAccess.
	//    refunds is under payments (in charge: w.member), so access_asked goes to w.member.
	if err := st.SetPageRestricted(ctx, w.owner.ID, PageTask, w.refunds.ID, true); err != nil {
		t.Fatal(err)
	}
	if err := st.AskAccess(ctx, w.other.ID, PageTask, w.refunds.ID, "please"); err != nil {
		t.Fatal(err)
	}
	memberNotices, _, err := st.ListNotices(ctx, w.member.ID)
	if err != nil {
		t.Fatal(err)
	}
	var askID uuid.UUID
	for _, n := range memberNotices {
		if n.Kind == "access_asked" && n.PageID == w.refunds.ID {
			askID = n.ID
		}
	}
	if askID == uuid.Nil {
		t.Fatalf("expected open access_asked notice for refunds to member")
	}
	if err := st.RefuseAccess(ctx, w.member.ID, askID); err != nil {
		t.Fatal(err)
	}
	if err := st.SharePage(ctx, w.member.ID, PageTask, w.refunds.ID, w.other.ID, PageGrant{Level: AccessView, Below: true}, askID); !errors.Is(err, ErrNoticeChanged) {
		t.Fatalf("expected ErrNoticeChanged sharing refused notice, got %v", err)
	}
}

func TestSameTxDoneThenReopenReconcilesFinished(t *testing.T) {
	w := newDelegateWorld(t)
	st, ctx := w.st, context.Background()

	// Both a following urgent requester (w.owner) and a NON-following urgent
	// requester (w.other) ask urgently on w.card.
	if err := st.AddBookmark(ctx, w.owner.ID, w.payments.ID, "subtree"); err != nil {
		t.Fatal(err)
	}
	if _, err := st.AskUrgently(ctx, w.owner.ID, w.card.ID, "ship it"); err != nil {
		t.Fatalf("owner ask urgent: %v", err)
	}
	if _, err := st.AskUrgently(ctx, w.other.ID, w.card.ID, "also waiting"); err != nil {
		t.Fatalf("other ask urgent: %v", err)
	}
	// pending -> done (closes urgent + emits 'finished') -> in_progress (reopens)
	// inside one tx: superseded 'finished' is deleted, urgent requests closed by
	// that intermediate finish are restored open, and follower sees reopen.
	if err := st.withUserContext(ctx, w.member.ID, func(tx pgx.Tx) error {
		if _, err := tx.Exec(ctx, `UPDATE insideout.roadmap_nodes SET status = 'done' WHERE id = $1`, w.card.ID); err != nil {
			return err
		}
		_, err := tx.Exec(ctx, `UPDATE insideout.roadmap_nodes SET status = 'in_progress' WHERE id = $1`, w.card.ID)
		return err
	}); err != nil {
		t.Fatalf("same-tx done->reopen: %v", err)
	}

	// Verify w.other (non-follower) still has open urgent on BOTH sides and zero finished notices.
	otherNotices, _, err := st.ListNotices(ctx, w.other.ID)
	if err != nil {
		t.Fatal(err)
	}
	otherOpenUrgent := false
	for _, n := range otherNotices {
		if n.Kind == "finished" && n.PageID == w.card.ID {
			t.Fatalf("non-follower saw superseded finished notice: %+v", n)
		}
		if n.Kind == "urgent" && n.PageID == w.card.ID && n.SenderID == w.other.ID {
			otherOpenUrgent = true
		}
	}
	if !otherOpenUrgent {
		t.Fatalf("non-follower lost open urgent request on sender side: %+v", otherNotices)
	}
	memberNotices, _, err := st.ListNotices(ctx, w.member.ID)
	if err != nil {
		t.Fatal(err)
	}
	memberOpenFromOther := false
	for _, n := range memberNotices {
		if n.Kind == "urgent" && n.PageID == w.card.ID && n.SenderID == w.other.ID {
			memberOpenFromOther = true
		}
	}
	if !memberOpenFromOther {
		t.Fatalf("assignee lost open urgent request from non-follower: %+v", memberNotices)
	}

	notices, _, err := st.ListNotices(ctx, w.owner.ID)
	if err != nil {
		t.Fatal(err)
	}
	sawReopen := false
	for _, n := range notices {
		if n.Kind == "finished" && n.PageID == w.card.ID {
			t.Fatalf("superseded same-tx finished notice should be removed: %+v", n)
		}
		if n.Kind == "followed_update" && n.PageID == w.card.ID && n.Note == "status:in_progress" {
			sawReopen = true
		}
	}
	if !sawReopen {
		t.Fatalf("expected reopen followed_update (status:in_progress), got %+v", notices)
	}

	// A later REAL completion closes the restored urgent and yields EXACTLY ONE finished notice.
	if _, err := st.UpdateRoadmapNode(ctx, w.member.ID, w.card.ID, RoadmapNodeFields{Status: sptr("done"), CompletionReason: sptr("shipped")}); err != nil {
		t.Fatalf("final real done: %v", err)
	}
	otherAfter, _, err := st.ListNotices(ctx, w.other.ID)
	if err != nil {
		t.Fatal(err)
	}
	finishedCount := 0
	for _, n := range otherAfter {
		if n.Kind == "finished" && n.PageID == w.card.ID {
			finishedCount++
		}
	}
	if finishedCount != 1 {
		t.Fatalf("expected exactly 1 finished notice for non-follower on real completion, got %d", finishedCount)
	}
}

func TestSameTxUrgentRestoreActorAndReassign(t *testing.T) {
	w := newDelegateWorld(t)
	st, ctx := w.st, context.Background()

	// Variant 1: requester IS the actor (w.owner asks w.member urgently, then
	// w.owner completes and reopens in one tx — no 'finished' emitted, yet the
	// urgent MUST stay open and notify on later true finish).
	if _, err := st.AskUrgently(ctx, w.owner.ID, w.card.ID, "owner asking"); err != nil {
		t.Fatalf("owner ask: %v", err)
	}
	if err := st.withUserContext(ctx, w.owner.ID, func(tx pgx.Tx) error {
		if _, err := tx.Exec(ctx, `UPDATE insideout.roadmap_nodes SET status = 'done' WHERE id = $1`, w.card.ID); err != nil {
			return err
		}
		_, err := tx.Exec(ctx, `UPDATE insideout.roadmap_nodes SET status = 'in_progress' WHERE id = $1`, w.card.ID)
		return err
	}); err != nil {
		t.Fatalf("owner done->reopen: %v", err)
	}
	ownerNotices, _, err := st.ListNotices(ctx, w.owner.ID)
	if err != nil {
		t.Fatal(err)
	}
	ownerUrgentOpen := false
	for _, n := range ownerNotices {
		if n.Kind == "urgent" && n.PageID == w.card.ID && n.SenderID == w.owner.ID {
			ownerUrgentOpen = true
		}
	}
	if !ownerUrgentOpen {
		t.Fatalf("requester=actor lost open urgent request after same-tx done->reopen: %+v", ownerNotices)
	}

	// Variant 2: separate requester (w.other) asks w.member; manager (w.owner)
	// completes then reopens AND reassigns to w.other? No, reassign to a 3rd
	// member (w.owner) so restored urgent targets w.owner (the new charge!).
	leaf, err := st.CreateRoadmapNode(ctx, w.owner.ID, w.project.ID, &w.payments.ID, "Reassign target", "")
	if err != nil {
		t.Fatal(err)
	}
	if _, err := st.AskUrgently(ctx, w.other.ID, leaf.ID, "need reassigned leaf"); err != nil {
		t.Fatalf("other ask leaf: %v", err)
	}
	// Explicit withdrawal on a sibling node stays closed across done->reopen.
	withdrawn, err := st.CreateRoadmapNode(ctx, w.owner.ID, w.project.ID, &w.payments.ID, "Withdrawn target", "")
	if err != nil {
		t.Fatal(err)
	}
	if _, err := st.AskUrgently(ctx, w.other.ID, withdrawn.ID, "changed mind"); err != nil {
		t.Fatal(err)
	}
	if err := st.WithdrawUrgent(ctx, w.other.ID, withdrawn.ID); err != nil {
		t.Fatal(err)
	}

	if err := st.withUserContext(ctx, w.owner.ID, func(tx pgx.Tx) error {
		if _, err := tx.Exec(ctx, `UPDATE insideout.roadmap_nodes SET status = 'done' WHERE id = $1`, leaf.ID); err != nil {
			return err
		}
		if _, err := tx.Exec(ctx, `UPDATE insideout.roadmap_nodes SET status = 'in_progress', owner_user_id = $2 WHERE id = $1`, leaf.ID, w.owner.ID); err != nil {
			return err
		}
		if _, err := tx.Exec(ctx, `UPDATE insideout.roadmap_nodes SET status = 'done' WHERE id = $1`, withdrawn.ID); err != nil {
			return err
		}
		_, err := tx.Exec(ctx, `UPDATE insideout.roadmap_nodes SET status = 'in_progress' WHERE id = $1`, withdrawn.ID)
		return err
	}); err != nil {
		t.Fatalf("reassign done->reopen: %v", err)
	}
	reassignedNotices, _, err := st.ListNotices(ctx, w.owner.ID)
	if err != nil {
		t.Fatal(err)
	}
	sawAtNewCharge := false
	for _, n := range reassignedNotices {
		if n.Kind == "urgent" && n.PageID == leaf.ID && n.UserID == w.owner.ID && n.SenderID == w.other.ID {
			sawAtNewCharge = true
		}
	}
	if !sawAtNewCharge {
		t.Fatalf("restored urgent did not follow reassignment to new charge w.owner: %+v", reassignedNotices)
	}
	otherAfter, _, err := st.ListNotices(ctx, w.other.ID)
	if err != nil {
		t.Fatal(err)
	}
	for _, n := range otherAfter {
		if n.Kind == "urgent" && n.PageID == withdrawn.ID {
			t.Fatalf("explicitly withdrawn urgent was resurrected: %+v", n)
		}
	}
}
