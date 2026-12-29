package store

import (
	"context"
	"errors"
	"sync"
	"testing"

	"github.com/jackc/pgx/v5/pgconn"
)

func TestEraseUserAndGuardedBookmarkMuteNoDeadlock(t *testing.T) {
	w := newDelegateWorld(t)
	st, ctx := w.st, context.Background()

	// Create a sole-owner workspace with a project/node/bookmark for w.other
	// so EraseUser cascades through workspaces -> projects -> nodes -> bookmarks.
	ws, err := st.CreateWorkspace(ctx, w.other.ID, "Solo WS", "")
	if err != nil {
		t.Fatal(err)
	}
	proj, err := st.CreateProject(ctx, w.other.ID, ws.ID, "Solo Proj", "")
	if err != nil {
		t.Fatal(err)
	}
	node, err := st.CreateRoadmapNode(ctx, w.other.ID, proj.ID, nil, "Solo Node", "")
	if err != nil {
		t.Fatal(err)
	}
	if err := st.AddBookmark(ctx, w.other.ID, node.ID, "subtree"); err != nil {
		t.Fatal(err)
	}

	var wg sync.WaitGroup
	errs := make(chan error, 2)
	wg.Add(2)
	go func() {
		defer wg.Done()
		errs <- st.EraseUser(ctx, w.other.ID)
	}()
	go func() {
		defer wg.Done()
		errs <- st.SetBookmarkNotifyMode(ctx, w.other.ID, node.ID, "none")
	}()
	wg.Wait()
	close(errs)

	for err := range errs {
		var pgErr *pgconn.PgError
		if errors.As(err, &pgErr) && pgErr.Code == "40P01" {
			t.Fatalf("deadlock 40P01 detected between EraseUser and SetBookmarkNotifyMode: %v", err)
		}
	}
}
