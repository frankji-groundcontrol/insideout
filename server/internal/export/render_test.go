package export

import (
	"strings"
	"testing"

	"github.com/frankji-groundcontrol/insideout/server/internal/audienceview"
	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

func TestMarkdown_IncludesTitleAndAllSections(t *testing.T) {
	sections := map[string]string{"background": "Users lose track of updates."}
	md := ForLocale("").Markdown("My PRD", sections)

	if !strings.Contains(md, "# My PRD") {
		t.Fatalf("markdown missing title heading:\n%s", md)
	}
	if !strings.Contains(md, "Users lose track of updates.") {
		t.Fatalf("markdown missing background content:\n%s", md)
	}
	for _, key := range store.PrdSectionKeys {
		if !strings.Contains(md, english.labels[key]) {
			t.Fatalf("markdown missing heading for section %q:\n%s", key, md)
		}
	}
	if !strings.Contains(md, "not yet written") {
		t.Fatalf("markdown should mark empty sections as not yet written:\n%s", md)
	}
}

func TestPrintHTML_EscapesContent(t *testing.T) {
	sections := map[string]string{"background": "<script>alert(1)</script>"}
	html := ForLocale("").PrintHTML("Title", sections)

	if strings.Contains(html, "<script>alert(1)</script>") {
		t.Fatalf("PrintHTML must escape section content, got raw script tag:\n%s", html)
	}
	if !strings.Contains(html, "&lt;script&gt;") {
		t.Fatalf("PrintHTML should contain the escaped form:\n%s", html)
	}
}

func TestPrintRendersMarkdownWithoutFetchingRemoteContent(t *testing.T) {
	out := ForLocale("").PrintHTML("Demo", map[string]string{
		"goals":   "### Plan\n\n- **First**\n- Second\n\n`step`\n\n![caption](https://example.org/x)\n\n<script>bad()</script>",
		"users":   "inline <b>HTML</b> and [unsafe](javascript:bad)",
		"stories": "    code sample\n    second line",
	})
	for _, want := range []string{
		"<h3>Plan</h3>", "<li><strong>First</strong></li>", "<code>step</code>", "caption",
		"&lt;script&gt;bad()&lt;/script&gt;", "inline &lt;b&gt;HTML&lt;/b&gt;",
		"<pre><code>code sample\nsecond line",
	} {
		if !strings.Contains(out, want) {
			t.Errorf("missing %q in print export", want)
		}
	}
	if strings.Contains(out, "<img") || strings.Contains(out, "<script") || strings.Contains(out, "javascript:") {
		t.Fatal("print export should keep images and raw HTML inert")
	}
}

func TestMarkdownAudience_ProjectsOrderedSubset(t *testing.T) {
	proj := audienceview.Projection{
		Title:   "Decision view",
		Purpose: "For a boss.",
		Sections: []audienceview.SectionPick{
			{Key: "goals", Why: "the return"},
			{Key: "background", Why: "the why"},
		},
	}
	out := ForLocale("").MarkdownAudience("Widget", map[string]string{"goals": "G", "background": "B", "users": "U"}, proj)
	if !strings.Contains(out, "Widget — Decision view") {
		t.Errorf("title missing: %s", out)
	}
	if !strings.Contains(out, "Projected from the working version") {
		t.Errorf("projection disclosure missing")
	}
	if strings.Contains(out, "Target Users") {
		t.Errorf("non-projected section leaked: %s", out)
	}
	if strings.Index(out, "Goals") > strings.Index(out, "Background") {
		t.Errorf("projection order not respected: %s", out)
	}
	if !strings.Contains(out, "Why you read this: the return") {
		t.Errorf("why annotation missing")
	}
}

func TestMarkdownAudience_MissingSectionCarriesOpenQuestion(t *testing.T) {
	proj, _ := audienceview.Get("decision")
	out := ForLocale("").MarkdownAudience("X", map[string]string{}, proj)
	if !strings.Contains(out, "carried as an open question") {
		t.Errorf("blank section should carry an open question: %s", out)
	}
}
