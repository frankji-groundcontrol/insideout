package main

import (
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/frankji-groundcontrol/insideout/server/internal/apiclient"
	"github.com/frankji-groundcontrol/insideout/server/internal/mcpserver"
)

// The CLI, its file output, and a real MCP caller must agree on the locale
// without translating the user's content or changing the default for later calls.
func (w *contractWorld) readerLanguage(t *testing.T, id string) {
	t.Cleanup(apiclient.ForgetAgentToken)
	s := mcpserver.Build(w.base)
	t.Run("CLI", func(t *testing.T) {
		view := cliOut(t, "view", "--locale", "zh", id)
		print := cliOut(t, "export", "--locale", "zh-CN", "--format", "print", id)
		if !strings.Contains(view, "决策视图") || !strings.Contains(print, `<html lang="zh-CN">`) || !strings.Contains(print, "Why now") {
			t.Error("CLI view and print should localize labels and preserve the original section")
		}
		path := filepath.Join(t.TempDir(), "audience.md")
		cliOut(t, "view", "--export", path, "--locale", "zh", id)
		data, err := os.ReadFile(path)
		if err != nil || !strings.Contains(string(data), "决策视图") || !strings.Contains(string(data), "Why now") {
			t.Errorf("missing localized audience Markdown in the saved file, read error %v", err)
		}
	})
	t.Run("MCP", func(t *testing.T) {
		for _, tool := range []string{"view", "prd_export"} {
			args := kv{"prd_id": id, "audience": "decision"}
			if !strings.Contains(toolData(t, s, tool, args), "Decision view") {
				t.Errorf("%s should still default to English", tool)
			}
			args["locale"] = "zh"
			if !strings.Contains(toolData(t, s, tool, args), "决策视图") {
				t.Errorf("%s ignored the requested reader language", tool)
			}
		}
	})
}
