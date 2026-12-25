package store

import (
	"context"
	"strings"
	"testing"

	"github.com/google/uuid"
)

func TestChats_Search(t *testing.T) {
	for name, st := range bothPoolModes(t) {
		t.Run(name, func(t *testing.T) { testChatSearch(t, st) })
	}
}

func testChatSearch(t *testing.T, st *Store) {
	ctx := context.Background()
	u, first := mkConversation(t, st)
	say(t, st, u.ID, first.ID, strings.Repeat("filler ", 10)+"Offline\n\nmode for 老师的笔记 at 100%")
	second := newChat(t, st, u.ID, first.PrdID, "en")
	say(t, st, u.ID, second.ID, "Pricing for schools")
	if _, err := st.RenameConversation(ctx, u.ID, second.ID, "Money"); err != nil {
		t.Fatal(err)
	}
	if _, err := st.InsertAgentMessage(ctx, u.ID, second.ID, "tool", "hidden offline result", nil, nil, nil); err != nil {
		t.Fatal(err)
	}

	for _, c := range []struct {
		query string
		want  []uuid.UUID
		match string
	}{
		{"", []uuid.UUID{second.ID, first.ID}, ""},
		{"OFFLINE mode", []uuid.UUID{first.ID}, "…iller filler filler Offline mode for 老师的笔记 at 100%"},
		{"笔记", []uuid.UUID{first.ID}, ""},
		{"money schools", []uuid.UUID{second.ID}, ""}, // one word in the name, one in a message
		{"for", []uuid.UUID{second.ID, first.ID}, "Pricing for schools"},
		{"money offline", nil, ""},
		{"%", []uuid.UUID{first.ID}, ""}, // no wildcard
		{"_", nil, ""},
	} {
		got, err := st.ListConversationsForPrd(ctx, u.ID, first.PrdID, strings.Fields(c.query))
		if err != nil || len(got) != len(c.want) {
			t.Fatalf("%q: %+v, %v; want %v", c.query, got, err, c.want)
		}
		for i, id := range c.want {
			if got[i].ID != id {
				t.Errorf("%q: chat %d = %s, want %s", c.query, i, got[i].ID, id)
			}
		}
		if c.match != "" && got[0].Match != c.match {
			t.Errorf("%q: match = %q, want %q", c.query, got[0].Match, c.match)
		}
	}

	stranger, _ := mkConversation(t, st)
	if got, err := st.ListConversationsForPrd(ctx, stranger.ID, first.PrdID, []string{"offline"}); err != nil || len(got) != 0 {
		t.Fatalf("someone else finds %+v, %v", got, err)
	}
}
