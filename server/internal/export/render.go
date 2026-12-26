// Package export renders a PRD's sections to markdown or print-ready HTML
// on demand — no job model, no object storage (D8 in
// docs/plans/2026-07-20-go-rewrite/README.md), unlike the old edge
// function's synchronous-but-job-shaped export.
package export

import (
	"fmt"
	"html"
	"strings"

	"github.com/frankji-groundcontrol/insideout/server/internal/audienceview"
	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

// Indentation and trailing spaces carry meaning in Markdown.
func sectionText(text string) string {
	if strings.TrimSpace(text) == "" {
		return ""
	}
	return strings.Trim(text, "\r\n")
}

func (r Renderer) Markdown(title string, sections map[string]string) string {
	var b strings.Builder
	fmt.Fprintf(&b, "# %s\n\n", title)
	for _, key := range store.PrdSectionKeys {
		content := sectionText(sections[key])
		fmt.Fprintf(&b, "## %s\n\n", r.labels[key])
		if content == "" {
			fmt.Fprintf(&b, "_%s_\n\n", r.empty)
			continue
		}
		fmt.Fprintf(&b, "%s\n\n", content)
	}
	return strings.TrimRight(b.String(), "\n") + "\n"
}

// PrintHTML renders each section independently so an unfinished Markdown
// construct cannot swallow the next heading.
func (r Renderer) PrintHTML(title string, sections map[string]string) string {
	var body strings.Builder
	fmt.Fprintf(&body, "<h1>%s</h1>\n", html.EscapeString(title))
	for _, key := range store.PrdSectionKeys {
		fmt.Fprintf(&body, "<h2>%s</h2>\n", html.EscapeString(r.labels[key]))
		content := sectionText(sections[key])
		if content == "" {
			fmt.Fprintf(&body, "<p><em>%s</em></p>\n", r.empty)
			continue
		}
		_ = printMarkdown.Convert([]byte(content), &body)
	}

	return fmt.Sprintf(`<!DOCTYPE html>
<html lang="%s">
<head>
<meta charset="utf-8">
<title>%s</title>
<style>
  body { font-family: -apple-system, "Noto Sans SC", sans-serif; max-width: 800px; margin: 2rem auto; padding: 0 1rem; line-height: 1.6; overflow-wrap: anywhere; }
  pre { white-space: pre-wrap; }
  table { border-collapse: collapse; width: 100%%; }
  td, th { border: 1px solid #bbb; padding: 0.3rem; }
  h1, h2, h3, h4 { break-after: avoid; }
  h1 { font-size: 1.75rem; }
  h2 { font-size: 1.25rem; margin-top: 2rem; border-bottom: 1px solid #ddd; padding-bottom: 0.25rem; }
  @media print { body { margin: 0; max-width: none; } }
</style>
</head>
<body>
%s</body>
</html>
`, r.lang, html.EscapeString(title), body.String())
}

// MarkdownAudience renders an audience projection (PRODUCT.md "One
// PRD core, multiple audience views"): only that audience's sections,
// in its reading order, each heading annotated with why the audience
// reads it. A projection of the working version — never a separately
// maintained document.
func (r Renderer) MarkdownAudience(title string, sections map[string]string, proj audienceview.Projection) string {
	var b strings.Builder
	fmt.Fprintf(&b, "# %s — %s\n\n", title, proj.Title)
	fmt.Fprintf(&b, "> %s\n>\n> _%s_\n\n", proj.Purpose, r.projected)
	for _, pick := range proj.Sections {
		content := sectionText(sections[pick.Key])
		fmt.Fprintf(&b, "## %s\n\n> %s%s\n\n", r.labels[pick.Key], r.why, pick.Why)
		if content == "" {
			fmt.Fprintf(&b, "_%s_\n\n", r.carried)
			continue
		}
		fmt.Fprintf(&b, "%s\n\n", content)
	}
	return strings.TrimRight(b.String(), "\n") + "\n"
}
