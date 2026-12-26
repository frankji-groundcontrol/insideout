package roadmaptime

import (
	"encoding/json"
	"os"
	"slices"
	"testing"
	"time"
)

// testdata/now_cases.json holds what Progress puts under Now, Needs deadline
// and Next. The web's Bands reads the same file
// (client/test/features/project/roadmap_now_fixture_test.dart), so the two
// views cannot drift apart. days counts from today to the deadline.
func TestNowMatchesTheSharedFixture(t *testing.T) {
	raw, err := os.ReadFile("testdata/now_cases.json")
	if err != nil {
		t.Fatal(err)
	}
	var file struct {
		Cases []struct {
			Name  string `json:"name"`
			Nodes []struct {
				ID       string `json:"id"`
				ParentID string `json:"parentId"`
				Status   string `json:"status"`
				Days     *int   `json:"days"`
			} `json:"nodes"`
			Now           []string `json:"now"`
			NeedsDeadline []string `json:"needsDeadline"`
			Next          []string `json:"next"`
		} `json:"cases"`
	}
	if err := json.Unmarshal(raw, &file); err != nil {
		t.Fatal(err)
	}
	today := time.Date(2026, 12, 26, 12, 0, 0, 0, time.UTC)
	for _, c := range file.Cases {
		parents := map[string]bool{}
		for _, n := range c.Nodes {
			parents[n.ParentID] = true
		}
		var nodes []Node
		for _, n := range c.Nodes {
			node := Node{ID: n.ID, Status: n.Status, Leaf: !parents[n.ID]}
			if n.Days != nil {
				node.Deadline = ptr(today.AddDate(0, 0, *n.Days))
			}
			nodes = append(nodes, node)
		}
		p := Assemble(nodes, today)
		for band, both := range map[string][2][]string{
			"now":           {itemIDs(p.Now), c.Now},
			"needsDeadline": {itemIDs(p.NeedsDeadline), c.NeedsDeadline},
			"next":          {itemIDs(p.Next), c.Next},
		} {
			if !slices.Equal(both[0], both[1]) {
				t.Errorf("%s: %s = %v, want %v", c.Name, band, both[0], both[1])
			}
		}
	}
}

func itemIDs(items []ProgressItem) []string {
	out := []string{}
	for _, it := range items {
		out = append(out, it.ID)
	}
	return out
}
