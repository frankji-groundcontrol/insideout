package agent

import (
	"errors"
	"slices"
	"strings"
	"unicode/utf8"

	"github.com/google/uuid"

	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

// CheckPrdFact refuses what the person never said. The error tells the coach
// how to do better.
func CheckPrdFact(f store.PrdFact, words *store.PrdWords) error {
	switch f.Kind {
	case store.FactField:
		return nil // the coach's own choice; it names no fact
	case store.FactGo, store.FactUnknown:
		// Short answers count ("no idea"), so only the very words do.
		if quote := normalizeForMatch(f.Quote); utf8.RuneCountInString(quote) >= 2 && slices.ContainsFunc(words.Messages, func(m string) bool {
			return strings.Contains(normalizeForMatch(m), quote)
		}) {
			return nil
		}
		return errors.New("the person did not say that: quote their exact words, or ask them")
	}
	if !saidByPerson(f.Quote, words) {
		return errors.New("the quote is not in anything the person wrote: copy their exact words, or ask them")
	}
	if err := checkFactEvidence(f.Text, f.Quote, append(slices.Clone(words.Messages), words.Title)...); err != nil {
		return errors.New(strings.TrimPrefix(err.Error(), "agent: "))
	}
	return nil
}

// saidByPerson looks in their messages, then in the PRD, where text the coach
// wrote or marked as a guess proves nothing.
func saidByPerson(quote string, words *store.PrdWords) bool {
	if normalizeForMatch(quote) == "" {
		return false
	}
	said := func(text string) bool { return quoteIsGrounded(quote, text) }
	if slices.ContainsFunc(words.Messages, said) || said(words.Title) {
		return true
	}
	if slices.ContainsFunc(words.Coach, said) {
		return false
	}
	for _, text := range words.Sections {
		for line := range strings.Lines(text) {
			if said(line) && !strings.Contains(line, "ASSUMPTION") && !strings.Contains(line, "OPEN QUESTION") {
				return true
			}
		}
	}
	return false
}

// maxReviewFindings is what a person can work through; the next review finds the rest.
const maxReviewFindings = 5

var severityRank = []string{"blocking", "major", "minor"}

// CheckReview keeps the findings that hold: about a real section and, when they
// quote it, in words that stand there. The worst come first.
func CheckReview(findings []store.ReviewFinding, sections map[string]string) []store.ReviewFinding {
	kept := []store.ReviewFinding{}
	for _, f := range findings {
		if !isPrdSection(f.Section) || !slices.Contains(severityRank, f.Severity) || strings.TrimSpace(f.Issue) == "" ||
			len(f.Issue)+len(f.Suggestion)+len(f.Quote) > 6000 || (f.Quote != "" && !QuoteStands(f, sections)) {
			continue
		}
		f.ID, f.Status = uuid.NewString()[:8], FindingOpen
		kept = append(kept, f)
	}
	slices.SortStableFunc(kept, func(a, b store.ReviewFinding) int {
		return slices.Index(severityRank, a.Severity) - slices.Index(severityRank, b.Severity)
	})
	return kept[:min(len(kept), maxReviewFindings)]
}

// QuoteStands says whether the section still holds the words a finding quotes.
func QuoteStands(f store.ReviewFinding, sections map[string]string) bool {
	return strings.Contains(normalizeForMatch(sections[f.Section]), normalizeForMatch(f.Quote))
}
