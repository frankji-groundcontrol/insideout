package api

import (
	"context"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"os"
	"testing"
	"time"

	"github.com/frankji-groundcontrol/insideout/server/internal/auth"
	"github.com/frankji-groundcontrol/insideout/server/internal/config"
	"github.com/frankji-groundcontrol/insideout/server/internal/store"
	"github.com/google/uuid"
)

// FEAT-01 (review 3): the planner drafts in the language the coaching
// conversation chose. Build resolves it from the caller's own conversation
// on the PRD; expand walks node → project → PRD back to that conversation.
// A caller with no conversation builds in zh, the planner's long-standing only
// language; expand takes the language it is asked for first, and with no PRD
// behind the project the task's own (age5).

type roadmapLocaleFixture struct {
	st      *store.Store
	tokens  *auth.TokenIssuer
	token   string
	owner   *store.User
	member  *store.User
	wsID    uuid.UUID
	prdID   uuid.UUID
	nodeID  uuid.UUID
	memberT string
}

func newRoadmapLocaleFixture(t *testing.T, locale string) roadmapLocaleFixture {
	t.Helper()
	url := os.Getenv("DATABASE_URL")
	if url == "" {
		t.Skip("DATABASE_URL not set, skipping integration test")
	}
	ctx := context.Background()
	st, err := store.Open(ctx, url)
	if err != nil {
		t.Fatalf("open store: %v", err)
	}
	t.Cleanup(st.Close)

	user, err := st.CreateUser(ctx, "rm-locale-"+uuid.NewString()+"@test.local", "x", "rm-locale")
	if err != nil {
		t.Fatalf("create user: %v", err)
	}
	ws, err := st.CreateWorkspace(ctx, user.ID, "Roadmap locale WS", "")
	if err != nil {
		t.Fatalf("create workspace: %v", err)
	}
	member, err := st.CreateUser(ctx, "rm-member-"+uuid.NewString()+"@test.local", "x", "rm-member")
	if err != nil {
		t.Fatalf("create member: %v", err)
	}
	if _, err := st.JoinWorkspace(ctx, member.ID, ws.Code); err != nil {
		t.Fatalf("join workspace: %v", err)
	}
	prdID := approvedPrd(t, st, user.ID, ws.ID, locale)
	project, err := st.EnsureProjectForPrd(ctx, user.ID, prdID)
	if err != nil {
		t.Fatalf("ensure project: %v", err)
	}
	node, err := st.CreateRoadmapNode(ctx, user.ID, project.ID, nil, "Root", "")
	if err != nil {
		t.Fatalf("create node: %v", err)
	}

	tokens := auth.NewTokenIssuer("a-32-byte-or-longer-test-secret!", time.Hour)
	token, err := tokens.MintAccessToken(user.ID)
	if err != nil {
		t.Fatalf("mint token: %v", err)
	}
	memberT, err := tokens.MintAccessToken(member.ID)
	if err != nil {
		t.Fatalf("mint member token: %v", err)
	}
	return roadmapLocaleFixture{st: st, tokens: tokens, token: token, owner: user, member: member, wsID: ws.ID,
		prdID: prdID, nodeID: node.ID, memberT: memberT}
}

// approvedPrd is a PRD of owner's, converted in locale and approved, that no
// project was built from yet.
func approvedPrd(t *testing.T, st *store.Store, owner, wsID uuid.UUID, locale string) uuid.UUID {
	t.Helper()
	ctx := context.Background()
	idea, err := st.CreateIdea(ctx, owner, wsID, "Planned in a language", "content")
	if err != nil {
		t.Fatalf("create idea: %v", err)
	}
	prd, _, err := st.ConvertIdeaWithLocale(ctx, owner, idea.ID, locale)
	if err != nil {
		t.Fatalf("convert idea: %v", err)
	}
	for _, s := range []string{"reviewing", "approved"} {
		if _, err := st.UpdatePrdStatus(ctx, owner, prd.ID, s, nil); err != nil {
			t.Fatalf("status %s: %v", s, err)
		}
	}
	return prd.ID
}

// localePlanner records the locale each planner call received.
type localePlanner struct {
	plannedLocale  string
	expandedLocale string
}

func (p *localePlanner) PlanMVP(_ context.Context, locale, _ string, _ map[string]string) (*store.RoadmapPlanNode, error) {
	p.plannedLocale = locale
	return &store.RoadmapPlanNode{Title: "root"}, nil
}

func (p *localePlanner) ExpandNode(_ context.Context, locale, _, _, _ string) ([]store.RoadmapPlanNode, error) {
	p.expandedLocale = locale
	return []store.RoadmapPlanNode{{Title: "child"}}, nil
}

func (f roadmapLocaleFixture) serve(t *testing.T, planner RoadmapPlanner) *httptest.Server {
	t.Helper()
	srv := NewServer(f.st, f.tokens, &config.Config{}, slog.New(slog.NewTextHandler(io.Discard, nil)), nil, planner)
	ts := httptest.NewServer(srv.Handler())
	t.Cleanup(ts.Close)
	return ts
}

func (f roadmapLocaleFixture) post(t *testing.T, ts *httptest.Server, token, path string) int {
	t.Helper()
	resp := doJSON(t, ts, token, http.MethodPost, path, "")
	defer resp.Body.Close()
	_, _ = io.ReadAll(resp.Body)
	return resp.StatusCode
}

func TestBuildAndExpand_FollowTheConversationsLocale(t *testing.T) {
	for _, tc := range []struct {
		locale string
	}{
		{store.LocaleEN},
		{store.LocaleZH},
	} {
		f := newRoadmapLocaleFixture(t, tc.locale)
		planner := &localePlanner{}
		ts := f.serve(t, planner)

		if status := f.post(t, ts, f.token, "/api/v1/prds/"+f.prdID.String()+"/build"); status != http.StatusOK {
			t.Fatalf("%s build: status %d", tc.locale, status)
		}
		if planner.plannedLocale != tc.locale {
			t.Fatalf("%s build planned in %q, want the conversation's locale", tc.locale, planner.plannedLocale)
		}

		if status := f.post(t, ts, f.token, "/api/v1/roadmap/"+f.nodeID.String()+"/expand"); status != http.StatusOK {
			t.Fatalf("%s expand: status %d", tc.locale, status)
		}
		if planner.expandedLocale != tc.locale {
			t.Fatalf("%s expand ran in %q, want the PRD's conversation locale", tc.locale, planner.expandedLocale)
		}
	}
}

// An admin who never coached this PRD has no conversation to inherit a locale
// from: the app's language decides, and zh stands in for a client that sends
// none.
func TestBuild_WithoutAConversationFollowsTheApp(t *testing.T) {
	f := newRoadmapLocaleFixture(t, store.LocaleEN)
	if err := f.st.UpdateMemberRole(context.Background(), f.owner.ID, f.wsID, f.member.ID, "admin"); err != nil {
		t.Fatalf("make the member an admin: %v", err)
	}
	planner := &localePlanner{}
	ts := f.serve(t, planner)

	for query, want := range map[string]string{"": store.LocaleZH, "?locale=en-US": store.LocaleEN, "?locale=zh-CN": store.LocaleZH} {
		if status := f.post(t, ts, f.memberT, "/api/v1/prds/"+f.prdID.String()+"/build"+query); status != http.StatusOK {
			t.Fatalf("build%s: status %d", query, status)
		}
		if planner.plannedLocale != want {
			t.Fatalf("build%s planned in %q, want %q", query, planner.plannedLocale, want)
		}
	}
}

// Whoever the confirm would refuse is refused before the planner runs, on a
// linked PRD and on one no project was built from yet.
func TestBuild_RefusesAReaderBeforePlanning(t *testing.T) {
	f := newRoadmapLocaleFixture(t, store.LocaleEN)
	planner := &localePlanner{}
	ts := f.serve(t, planner)
	fresh := approvedPrd(t, f.st, f.owner.ID, f.wsID, store.LocaleEN)
	for name, prd := range map[string]uuid.UUID{"linked": f.prdID, "unlinked": fresh} {
		if status := f.post(t, ts, f.memberT, "/api/v1/prds/"+prd.String()+"/build"); status != http.StatusForbidden {
			t.Errorf("%s PRD: a plain member's build = %d, want 403", name, status)
		}
	}
	if planner.plannedLocale != "" {
		t.Error("the planner ran for someone who cannot build")
	}
	if status := f.post(t, ts, f.token, "/api/v1/prds/"+fresh.String()+"/build"); status != http.StatusOK {
		t.Errorf("the author's build = %d, want 200", status)
	}
}

func TestExpand_LanguageAskedForThenTheTasksOwn(t *testing.T) {
	f := newRoadmapLocaleFixture(t, store.LocaleZH)
	planner := &localePlanner{}
	ts := f.serve(t, planner)
	expand := func(token string, node uuid.UUID, body, want string) {
		t.Helper()
		resp := doJSON(t, ts, token, http.MethodPost, "/api/v1/roadmap/"+node.String()+"/expand", body)
		defer resp.Body.Close()
		if resp.StatusCode != http.StatusOK || planner.expandedLocale != want {
			t.Fatalf("expand %s: status %d in %q, want %q", body, resp.StatusCode, planner.expandedLocale, want)
		}
	}
	expand(f.token, f.nodeID, `{"locale":"en-US"}`, store.LocaleEN)
	expand(f.token, f.nodeID, `{}`, store.LocaleZH)

	ctx := context.Background()
	prd, err := f.st.GetPrdForMember(ctx, f.prdID, f.member.ID)
	if err != nil {
		t.Fatalf("read prd: %v", err)
	}
	byHand, err := f.st.CreateProject(ctx, f.member.ID, prd.WorkspaceID, "Made by hand", "")
	if err != nil {
		t.Fatalf("create project: %v", err)
	}
	for title, want := range map[string]string{"Launch payments": store.LocaleEN, "上线支付": store.LocaleZH} {
		n, err := f.st.CreateRoadmapNode(ctx, f.member.ID, byHand.ID, nil, title, "")
		if err != nil {
			t.Fatalf("create node: %v", err)
		}
		expand(f.memberT, n.ID, `{}`, want)
	}
}
