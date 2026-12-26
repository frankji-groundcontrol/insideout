package mcpserver

import (
	"encoding/json"
	"io"
	"net/http"
	"net/http/httptest"
	"reflect"
	"strings"
	"sync"
	"testing"
	"time"
)

// rv5-PARC-01, PARC-02, TREEX-04 and the MCP half of TREEB-01, TREEB-03,
// TREEB-04, TREEB-08: the task tree on MCP. roadmap_update carries owner and
// acceptance, and the node, mine, delegation, member and subtree tools each
// send the request the API serves.

// treeRequest is one request a tool made: "METHOD path?query" and its JSON body.
type treeRequest struct {
	target string
	body   map[string]any
}

func treeRecorder(t *testing.T) (*httptest.Server, func() []treeRequest) {
	t.Helper()
	var mu sync.Mutex
	var got []treeRequest
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		raw, _ := io.ReadAll(r.Body)
		var body map[string]any
		_ = json.Unmarshal(raw, &body)
		target := r.Method + " " + r.URL.Path
		if r.URL.RawQuery != "" {
			target += "?" + r.URL.RawQuery
		}
		mu.Lock()
		got = append(got, treeRequest{target, body})
		mu.Unlock()
		if r.Method == http.MethodGet && (r.URL.Path == "/projects/p1" || r.URL.Path == "/workspaces/ws1") {
			w.Write([]byte(`{"id":"x","title":"Old","description":"Old text","status":"active"}`))
			return
		}
		w.Write([]byte(`{"ok":true}`))
	}))
	t.Cleanup(srv.Close)
	return srv, func() []treeRequest {
		mu.Lock()
		defer mu.Unlock()
		out := got
		got = nil
		return out
	}
}

func TestRoadmapTreeToolsSendTheirRequests(t *testing.T) {
	api, requests := treeRecorder(t)
	for _, tc := range []struct {
		tool, args string
		want       treeRequest
	}{
		{"roadmap_update", `{"node_id":"n1","acceptance":"ships"}`,
			treeRequest{"PATCH /roadmap/n1", map[string]any{"acceptance": "ships"}}},
		// The CLI's rule (rv5-STRS-06, PARC-07, PARC-09): an absent or empty
		// argument leaves a field alone and the word clear clears it.
		{"roadmap_update", `{"node_id":"n1","acceptance":"clear","description":"clear"}`,
			treeRequest{"PATCH /roadmap/n1", map[string]any{"acceptance": "", "description": ""}}},
		{"roadmap_update", `{"node_id":"n1","deadline":"clear"}`,
			treeRequest{"PATCH /roadmap/n1", map[string]any{"deadline": ""}}},
		{"roadmap_update", `{"node_id":"n1","title":"T","deadline":"","acceptance":""}`,
			treeRequest{"PATCH /roadmap/n1", map[string]any{"title": "T"}}},
		{"roadmap_update", `{"node_id":"n1","title":"T"}`,
			treeRequest{"PATCH /roadmap/n1", map[string]any{"title": "T"}}},
		{"idea_update", `{"idea_id":"i1","title":"T","content":""}`, treeRequest{"PATCH /ideas/i1", map[string]any{"title": "T"}}},
		{"idea_update", `{"idea_id":"i1","title":"T","content":"clear"}`, treeRequest{"PATCH /ideas/i1", map[string]any{"title": "T", "content": ""}}},
		{"roadmap_node", `{"node_id":"n1"}`, treeRequest{"GET /roadmap/n1", nil}},
		{"roadmap_update", `{"node_id":"n1","prd_section":"goals","prd_id":"p1"}`,
			treeRequest{"PATCH /roadmap/n1", map[string]any{"prdSection": "goals", "prdId": "p1"}}},
		{"roadmap_prd", `{"node_id":"n1"}`, treeRequest{"GET /roadmap/n1/prd", nil}},
		{"alerts", `{}`, treeRequest{"GET /alerts", nil}},
		{"roadmap_urgent", `{"node_id":"n1","reason":"launch"}`, treeRequest{"POST /roadmap/n1/urgent", map[string]any{"reason": "launch"}}},
		{"deadlines", `{"due":"late","person":"me"}`, treeRequest{"GET /deadlines?person=me&due=late", nil}},
		{"roadmap_deadline_suggest", `{"node_id":"n1","date":"2026-12-30","note":"parts are late"}`,
			treeRequest{"POST /roadmap/n1/deadline", map[string]any{"action": "suggest", "date": "2026-12-30", "note": "parts are late"}}},
		{"prd_tasks", `{"prd_id":"p1"}`, treeRequest{"GET /prds/p1/tasks", nil}},
		{"roadmap_glance", `{"node_id":"n1"}`, treeRequest{"GET /roadmap/n1/glance", nil}},
		{"roadmap_mine", `{"workspace_id":"ws1"}`, treeRequest{"GET /workspaces/ws1/roadmap/mine", nil}},
		{"roadmap_mine", `{}`, treeRequest{"GET /roadmap/mine", nil}},
		{"roadmap_mine", `null`, treeRequest{"GET /roadmap/mine", nil}},
		{"roadmap_mine", `{"workspace_id":null}`, treeRequest{"GET /roadmap/mine", nil}},
		{"roadmap_assignments", `{"node_id":"n1"}`, treeRequest{"GET /roadmap/n1/assignments", nil}},
		{"roadmap_list", `{"project_id":"p1","root":"r1"}`, treeRequest{"GET /projects/p1/roadmap?root=r1", nil}},
		{"roadmap_list", `{"project_id":"p1"}`, treeRequest{"GET /projects/p1/roadmap", nil}},
		{"progress", `{"project_id":"p1","root":"r1"}`, treeRequest{"GET /projects/p1/roadmap/progress?root=r1", nil}},
		{"roadmap_check", `{"project_id":"p1","root":"r1"}`, treeRequest{"GET /projects/p1/check?root=r1", nil}},
		{"roadmap_propose", `{"project_id":"p1","summary":"S","changes":[{"action":"move","taskId":"n1","reason":"R","source":{"kind":"said"}}]}`,
			treeRequest{"POST /projects/p1/changes", map[string]any{"summary": "S", "changes": []any{map[string]any{"action": "move", "taskId": "n1", "reason": "R", "source": map[string]any{"kind": "said"}}}}}},
		{"workspace_members", `{"workspace_id":"w1"}`, treeRequest{"GET /workspaces/w1/members", nil}},
		{"roadmap_changes", `{"project_id":"p1"}`, treeRequest{"GET /projects/p1/changes", nil}},
		{"roadmap_steps", `{"project_id":"p1","root":"r1"}`, treeRequest{"GET /projects/p1/roadmap/steps?root=r1", nil}},
		{"roadmap_steps", `{"project_id":"p1"}`, treeRequest{"GET /projects/p1/roadmap/steps", nil}},
	} {
		res := drive(t, api.URL, []string{toolCall(1, tc.tool, tc.args)})
		got := requests()
		if res[1].Result.IsError {
			t.Errorf("%s %s failed: %+v", tc.tool, tc.args, res[1])
			continue
		}
		if !reflect.DeepEqual(got, []treeRequest{tc.want}) {
			t.Errorf("%s %s sent %v, want %v", tc.tool, tc.args, got, tc.want)
		}
	}
}

// What a tool cannot do is an error that sends nothing: an argument it does not
// have, and an edit with nothing to change. It used to answer as if saved.
func TestToolsRefuseWhatTheyWouldDrop(t *testing.T) {
	api, requests := treeRecorder(t)
	for _, tc := range [][3]string{
		{"prd_update", `{"prd_id":"p1","content":"lost"}`, "content"},
		{"prd_update", `{"prd_id":"p1","title":"T","content":"lost"}`, "content"},
		{"prd_update", `{"prd_id":"p1"}`, "nothing to change"},
		{"prd_update", `{"prd_id":"p1","sections_json":"{}"}`, "nothing to change"},
		{"roadmap_move", `{"node_id":"n1"}`, "nothing to change"},
		{"roadmap_update", `{"node_id":"n1","title":"T","owner_id":"u2","completion_reason":"why"}`, "owner_id"},
	} {
		res := drive(t, api.URL, []string{toolCall(1, tc[0], tc[1])})[1].Result
		if got := requests(); !res.IsError || !strings.Contains(res.Content[0].Text, tc[2]) || len(got) != 0 {
			t.Errorf("%s %s = %+v and sent %v, want an error naming %q and no request", tc[0], tc[1], res, got, tc[2])
		}
	}
}

// Every MCP call runs on an agent-scope token, and the server refuses that token
// an owner change and a completion reason, so roadmap_update does not offer
// either argument; its description says what to do instead.
func TestRoadmapUpdateOffersNoHumanOnlyArgument(t *testing.T) {
	pinConfigHome(t)
	for _, tool := range listTools(t, Build(exampleAPI)) {
		if tool.Name != "roadmap_update" {
			continue
		}
		for _, human := range []string{"owner_id", "completion_reason"} {
			if _, ok := tool.InputSchema.Properties[human]; ok {
				t.Errorf("roadmap_update offers %s, which an agent token can never set", human)
			}
		}
		if !strings.Contains(tool.Description, "propose") || tool.InputSchema.Properties["acceptance"].Description == "" {
			t.Errorf("roadmap_update description = %q, want propose named for an owner change; acceptance must be described", tool.Description)
		}
		return
	}
	t.Fatal("roadmap_update is not registered")
}

// INSIDEOUT_AGENT_ROOT confines the agent token the MCP mints to one subtree:
// the exchange asks for that root node.
func TestAgentRootRidesTheTokenExchange(t *testing.T) {
	pinConfigHome(t)
	t.Setenv("INSIDEOUT_TOKEN", humanJWT())
	t.Setenv("INSIDEOUT_AGENT_ROOT", "r1")
	var mint map[string]any
	grant := agentGrant("root", time.Now(), 15*time.Minute)
	api, _ := routedAPI(t, func(w http.ResponseWriter, r *http.Request, _ int) bool {
		if r.URL.Path != "/agent/token" {
			return false
		}
		raw, _ := io.ReadAll(r.Body)
		_ = json.Unmarshal(raw, &mint)
		w.Write([]byte(grant.body()))
		return true
	})
	if r := callTool(t, Build(api.URL), 1, "whoami", `{}`); r.Result.IsError {
		t.Fatalf("whoami: %+v", r)
	}
	if mint["rootNodeId"] != "r1" {
		t.Errorf("POST /agent/token body = %v, want rootNodeId r1", mint)
	}
}
