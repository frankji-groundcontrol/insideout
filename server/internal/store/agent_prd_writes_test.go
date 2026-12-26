package store

import (
	"context"
	"encoding/json"
	"errors"
	"strings"
	"testing"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

func coachStep(text string) []AgentStep {
	return []AgentStep{{Role: "assistant", Content: text, Payload: json.RawMessage(`{"role":"assistant","content":"x"}`)}}
}

// draftWorld is a chat whose coach drafts the goals section.
type draftWorld struct {
	t     *testing.T
	st    *Store
	u     *User
	conv  *AgentConversation
	saved int
}

func newDraftWorld(t *testing.T) *draftWorld {
	st := newTestStore(t)
	u, conv := mkConversation(t, st)
	return &draftWorld{t: t, st: st, u: u, conv: conv}
}

func (d *draftWorld) save(step []AgentStep) {
	d.t.Helper()
	if err := d.st.SaveAgentState(d.t.Context(), d.u.ID, d.conv.ID, d.saved, step, nil); err != nil {
		d.t.Fatal(err)
	}
	d.saved += len(step)
}

func (d *draftWorld) draft(text, was string) error {
	_, err := d.st.DraftSection(d.t.Context(), d.u.ID, d.conv.ID, d.conv.PrdID, "goals", text, was, nil, false)
	return err
}

func (d *draftWorld) mustDraft(text, was string) {
	d.t.Helper()
	if err := d.draft(text, was); err != nil {
		d.t.Fatalf("draft %q over %q: %v", text, was, err)
	}
}

func (d *draftWorld) edit(text string) {
	d.t.Helper()
	if _, err := d.st.UpdateSections(d.t.Context(), d.u.ID, d.conv.PrdID, nil, map[string]string{"goals": text}, nil); err != nil {
		d.t.Fatal(err)
	}
}

func (d *draftWorld) undo(id uuid.UUID) error {
	_, err := d.st.UndoPrdWrite(d.t.Context(), d.u.ID, d.conv.ID, id)
	return err
}

func (d *draftWorld) wantGoals(want string) {
	d.t.Helper()
	prd, err := d.st.GetPrdForMember(d.t.Context(), d.conv.PrdID, d.u.ID)
	if err != nil || prd.Sections["goals"] != want {
		d.t.Fatalf("goals = %q, %v; want %q", prd.Sections["goals"], err, want)
	}
}

// writes are the chat's changes in transcript order.
func (d *draftWorld) writes(want int) []PrdWrite {
	d.t.Helper()
	msgs, err := d.st.ListAgentMessages(d.t.Context(), d.u.ID, d.conv.ID)
	if err != nil {
		d.t.Fatal(err)
	}
	var out []PrdWrite
	for _, m := range msgs {
		out = append(out, m.Changes...)
	}
	if len(out) != want {
		d.t.Fatalf("recorded changes = %+v, want %d", out, want)
	}
	return out
}

func TestPrdWrites_UndoRestoresTheExactOldText(t *testing.T) {
	d := newDraftWorld(t)
	old := "  mine\n\n- 目标 'x'\t"
	d.edit(old)
	d.save(steps("please"))
	d.save(coachStep("ok"))
	d.mustDraft("coach", old)
	w := d.writes(1)[0]
	if w.Section != "goals" || w.Undone {
		t.Fatalf("write = %+v", w)
	}
	if err := d.undo(w.ID); err != nil {
		t.Fatal(err)
	}
	d.wantGoals(old)
	if !d.writes(1)[0].Undone {
		t.Fatal("the change is not marked undone")
	}
	d.edit("typed since")
	if err := d.undo(w.ID); err != nil {
		t.Fatalf("a second undo: %v", err)
	}
	d.wantGoals("typed since")
}

func TestPrdWrites_UndoKeepsALaterEdit(t *testing.T) {
	d := newDraftWorld(t)
	d.save(coachStep("ok"))
	d.mustDraft("coach", "")
	d.edit("coach, corrected")
	if err := d.undo(d.writes(1)[0].ID); !errors.Is(err, ErrSectionChanged) {
		t.Fatalf("undo after an edit = %v, want ErrSectionChanged", err)
	}
	d.wantGoals("coach, corrected")
	if d.writes(1)[0].Undone {
		t.Fatal("a refused undo marked the change undone")
	}
}

func TestPrdWrites_OneChangePerTurnUnlessThePersonStepsIn(t *testing.T) {
	d := newDraftWorld(t)
	d.edit("before")
	d.save(steps("go"))
	d.save(coachStep("one"))
	d.mustDraft("a", "before")
	d.save(coachStep("two"))
	d.mustDraft("b", "a")
	first := d.writes(1)[0]

	d.edit("b, edited") // the person steps in: the next draft is a change of its own
	d.mustDraft("c", "b, edited")
	d.writes(2)
	if err := d.undo(d.writes(2)[1].ID); err != nil {
		t.Fatal(err)
	}
	d.wantGoals("b, edited")
	d.edit("b")

	d.save(steps("again")) // a new turn
	d.save(coachStep("three"))
	d.mustDraft("d", "b")
	third := d.writes(3)[2]
	if err := d.undo(third.ID); err != nil {
		t.Fatal(err)
	}
	d.mustDraft("e", "b") // an undone change is not extended
	if err := d.undo(d.writes(4)[3].ID); err != nil {
		t.Fatal(err)
	}
	if err := d.undo(first.ID); err != nil {
		t.Fatal(err)
	}
	d.wantGoals("before")
}

func TestPrdWrites_RefusedOrIdenticalDraftsChangeNothing(t *testing.T) {
	d := newDraftWorld(t)
	d.edit("mine")
	if err := d.draft("coach", "mine"); !errors.Is(err, ErrNotFound) {
		t.Fatalf("a draft with no saved step = %v, want ErrNotFound", err)
	}
	d.save(steps("only the person spoke"))
	if err := d.draft("coach", "mine"); !errors.Is(err, ErrNotFound) {
		t.Fatalf("a draft right after the person's step = %v, want ErrNotFound", err)
	}
	d.save(coachStep("ok"))
	if err := d.draft("coach", "old"); !errors.Is(err, ErrConflict) {
		t.Fatalf("a stale draft = %v, want ErrConflict", err)
	}
	d.mustDraft("mine", "mine")
	d.wantGoals("mine")
	d.writes(0)
}

func TestPrdWrites_UndoIsTheOwnersAndNeedsTheRightToEdit(t *testing.T) {
	st := newTestStore(t)
	ctx := context.Background()
	author, authorConv := mkConversation(t, st)
	admin := mkUser(t, st)
	ws, err := st.GetWorkspaceForMember(ctx, authorConv.WorkspaceID, author.ID)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := st.JoinWorkspace(ctx, admin.ID, ws.Code); err != nil {
		t.Fatal(err)
	}
	setRole := func(role string) {
		t.Helper()
		if err := st.UpdateMemberRole(ctx, author.ID, ws.ID, admin.ID, role); err != nil {
			t.Fatal(err)
		}
	}
	setRole("admin")
	d := &draftWorld{t: t, st: st, u: admin, conv: newChat(t, st, admin.ID, authorConv.PrdID, "en")}
	d.save(coachStep("ok"))
	d.mustDraft("coach", "")
	write := d.writes(1)[0].ID

	for name, try := range map[string]func() error{
		"the PRD's author, who does not own the chat": func() error {
			_, err := st.UndoPrdWrite(ctx, author.ID, d.conv.ID, write)
			return err
		},
		"the author, through their own chat": func() error {
			_, err := st.UndoPrdWrite(ctx, author.ID, authorConv.ID, write)
			return err
		},
		"an unknown change": func() error { return d.undo(uuid.New()) },
	} {
		if err := try(); !errors.Is(err, ErrNotFound) {
			t.Errorf("%s: %v, want ErrNotFound", name, err)
		}
	}
	setRole("member")
	if err := d.undo(write); !errors.Is(err, ErrForbidden) {
		t.Errorf("undo after losing the right to edit = %v, want ErrForbidden", err)
	}
	d.wantGoals("coach")

	// The table's own policy, without the store's owner check in front of it.
	err = st.withUserContext(ctx, author.ID, func(tx pgx.Tx) error {
		_, err := tx.Exec(ctx, `
			INSERT INTO insideout.agent_prd_writes (conversation_id, message_id, section, old_text, new_text)
			VALUES ($1, gen_random_uuid(), 'goals', '', '')`, d.conv.ID)
		return err
	})
	if !denied(err) {
		t.Errorf("another user records a change: %v, want row-level security to refuse", err)
	}
}

// A section stored before the cap may be longer than any save accepts.
func TestPrdWrites_UndoBringsBackTextOverTheCap(t *testing.T) {
	d := newDraftWorld(t)
	old := strings.Repeat("长", MaxSectionRunes+1)
	err := d.st.withUserContext(t.Context(), d.u.ID, func(tx pgx.Tx) error {
		_, err := tx.Exec(t.Context(), `
			UPDATE insideout.prds SET sections = sections || jsonb_build_object('goals', $2::text) WHERE id = $1`, d.conv.PrdID, old)
		return err
	})
	if err != nil {
		t.Fatal(err)
	}
	d.save(coachStep("ok"))
	d.mustDraft("short", old)
	if err := d.undo(d.writes(1)[0].ID); err != nil {
		t.Fatal(err)
	}
	d.wantGoals(old)
}
