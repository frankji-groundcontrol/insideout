package main

import (
	"strings"
	"testing"
)

// Asking for help is no mistake: every verb answers --help on stdout with exit
// 0, before any server config, and says which ids it wants.
func TestEveryVerbAnswersHelp(t *testing.T) {
	for _, v := range cliVerbs {
		res := runCLI(t, nil, "", v.name, "--help")
		if res.code != 0 || res.stderr != "" || !strings.Contains(res.stdout, v.summary) {
			t.Errorf("insideout %s --help: exit %d, stderr %q, stdout %q", v.name, res.code, res.stderr, res.stdout)
		}
	}
	for line, want := range map[string]string{
		"roadmap --help":                 "usage: insideout roadmap <list|",
		"roadmap decide --help":          "usage: " + treeUsage["decide"],
		"prd update --help":              "[--status S] <id>",
		"prd update --title T p1 --help": "[--status S] <id>",
		"login --help":                   "<email>",
		"login --code me@example.com -h": "<email>",
		"prds --help":                    "<workspace-id>",
		"projects --help":                "usage: insideout projects <workspace-id>",
		"idea update --help":             "-content",
		"checkpoint p1 --help":           "usage: insideout checkpoint",
		"signup-mode --help":             "invitation_only|open|closed",
		"evidence add --help":            "--detail D",
		"repo set --help":                "usage: insideout repo set",
	} {
		if res := runCLI(t, nil, "", strings.Fields(line)...); res.code != 0 || !strings.Contains(res.stdout, want) {
			t.Errorf("insideout %s: exit %d, want 0 and %q in\n%s", line, res.code, want, res.output())
		}
	}
	if res := runCLI(t, nil, "", "bogus", "--help"); res.code != 2 {
		t.Errorf("an unknown verb with --help: exit %d, want 2", res.code)
	}
}

// Text a verb would not store is refused, never dropped with exit 0.
func TestWriteVerbsRefuseWhatTheyWouldThrowAway(t *testing.T) {
	requests := treeAPI(t)
	for _, line := range [][]string{
		{"prd", "update", "--content", "lost text", "p1"},
		{"prd", "update", "--desc", "lost text", "p1"},
		{"prd", "update", "p1"},
		{"projects", "create", "--title", "T", "--content", "lost", "ws1"},
		{"evidence", "--title", "lost", "n1"},
	} {
		if _, code := runClientCommand(line); code != 2 {
			t.Errorf("insideout %v: exit %d, want 2", line, code)
		}
	}
	if got := requests(); len(got) != 0 {
		t.Errorf("a refused command still sent %v", got)
	}
}

// What build and expand print can be handed to the matching confirm as it is.
func TestConfirmTakesTheDraftAsPrinted(t *testing.T) {
	requests := treeAPI(t)
	for _, tc := range []struct {
		line []string
		key  string
	}{
		{[]string{"build-confirm", "-tree", `{"tree":{"title":"MVP"}}`, "p1"}, "tree"},
		{[]string{"build-confirm", "-tree", `{"title":"MVP"}`, "p1"}, "tree"},
		{[]string{"expand-confirm", "-children", `{"children":[{"title":"A"}]}`, "n1"}, "children"},
		{[]string{"expand-confirm", "-children", `[{"title":"A"}]`, "n1"}, "children"},
	} {
		var code int
		captureStdout(t, func() { _, code = runClientCommand(tc.line) })
		got := requests()
		if code != 0 || len(got) != 1 {
			t.Fatalf("insideout %v: exit %d, sent %v", tc.line, code, got)
		}
		inner := got[0].body[tc.key]
		if list, ok := inner.([]any); ok && len(list) == 1 {
			inner = list[0]
		}
		if node, ok := inner.(map[string]any); !ok || node["title"] == nil {
			t.Errorf("insideout %v sent %v, want the draft under %q once", tc.line, got[0].body, tc.key)
		}
	}
}
