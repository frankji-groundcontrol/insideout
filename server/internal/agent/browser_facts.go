package agent

import (
	"errors"
	"regexp"
	"slices"
	"strings"
	"unicode/utf8"

	"github.com/google/uuid"

	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

// agrees matches an answer that takes up what the coach has just proposed. Keep
// it like AGREES in client/coach_agent/src/harness.js.
var agrees = regexp.MustCompile(`(?i)^\s*((yes|yep|yeah|sure|ok(ay)?|exactly|correct|agreed|sounds good|perfect)\b|(right|good|fine)([,.!]|\s*$)|(好|可以|同意|对|行|是|没错|嗯)[的啊呀吧了]*([\s，。,.!！、；]|$))|\b(go|happy) with (it|that)\b|我同意`)

// CheckPrdFact refuses what the person never said. The error tells the coach
// how to do better.
func CheckPrdFact(f store.PrdFact, words *store.PrdWords) error {
	quote := normalizeForMatch(f.Quote)
	switch f.Kind {
	case store.FactField:
		return nil // the coach's own choice; it names no fact
	case store.FactGo, store.FactUnknown:
		// Short answers count ("no idea"), so only the very words do; a single
		// character only as the whole answer ("好").
		if quote != "" && slices.ContainsFunc(words.Messages, func(m string) bool {
			m = normalizeForMatch(m)
			return m == quote || utf8.RuneCountInString(quote) >= 2 && strings.Contains(m, quote)
		}) {
			return nil
		}
		return errors.New("the person did not say that: quote their exact words, or ask them")
	}
	proposal := agreedTo(f.Quote, words)
	if proposal != "" && textSupport(normalizeForMatch(f.Text), quote+normalizeForMatch(proposal)) >= minAgreedSupport {
		return nil
	}
	if !saidByPerson(f.Quote, words) {
		return errors.New("the quote is not in anything the person wrote: copy their exact words, or ask them")
	}
	if err := checkFactEvidence(f.Text, f.Quote, append(slices.Clone(words.Messages), words.Title)...); err != nil {
		if proposal != "" {
			return errors.New("they only agreed to what you had proposed: state the fact in the words of your proposal, or ask them")
		}
		return errors.New(strings.TrimPrefix(err.Error(), "agent: "))
	}
	return nil
}

// minAgreedSupport is how much of a fact must stand in the proposal the person
// said yes to. shortcut: a chosen value, between minTextSupport and
// minLongTextSupport; measure it if the coach has to ask twice.
const minAgreedSupport = 0.5

// agreedTo returns what the coach had said before the last answer that holds
// the quote and agrees, or "".
func agreedTo(quote string, words *store.PrdWords) string {
	for i := len(words.Messages) - 1; i >= 0; i-- {
		if i < len(words.Before) && agrees.MatchString(words.Messages[i]) && quoteStandsIn(quote, words.Messages[i]) {
			return words.Before[i]
		}
	}
	return ""
}

// quoteStandsIn wants the very words, less case, spaces and punctuation: a
// changed number is another fact. Parts joined by "..." or on lines of their
// own count one by one.
func quoteStandsIn(quote, text string) bool {
	text = normalizeForMatch(text)
	found := false
	for _, part := range quoteParts.Split(quote, -1) {
		part = normalizeForMatch(part)
		if part == "" {
			continue
		}
		if !strings.Contains(text, part) {
			return false
		}
		found = true
	}
	return found
}

var quoteParts = regexp.MustCompile(`\.\.\.|…|\n`)

// marked matches a line of the PRD that is no statement of the person's.
var marked = regexp.MustCompile(`(?i)ASSUMPTION|OPEN QUESTION|\bPROPOSED\b|假设|待确认|待定|建议[:：]`)

// saidByPerson looks in their messages, then in the PRD, where text the coach
// wrote or marked as a guess proves nothing.
func saidByPerson(quote string, words *store.PrdWords) bool {
	said := func(text string) bool { return quoteStandsIn(quote, text) }
	if slices.ContainsFunc(words.Messages, said) || said(words.Title) {
		return true
	}
	if slices.ContainsFunc(words.Coach, said) {
		return false
	}
	for _, text := range words.Sections {
		for line := range strings.Lines(text) {
			if said(line) && !marked.MatchString(line) {
				return true
			}
		}
	}
	return false
}

// maxProof bounds what one draft may carry along.
const maxProof = 100

// CheckProof keeps the proof that holds: its line stands in the text, and what
// is said to be the person's stands in one of their messages. The page shows it
// as their own words, so the browser is not taken at its word.
func CheckProof(proof []store.Proof, markdown string, words *store.PrdWords) []store.Proof {
	kept := []store.Proof{}
	for _, p := range proof {
		own := func(m string) bool { return quoteStandsIn(p.Quote, m) }
		if len(kept) == maxProof || len(p.Line)+len(p.Quote) > 8000 || strings.TrimSpace(p.Quote) == "" || !strings.Contains(markdown, p.Line) ||
			(p.From != "prd" && p.From != "page" && (p.From != "you" || !slices.ContainsFunc(words.Messages, own))) {
			continue
		}
		kept = append(kept, p)
	}
	return kept
}

// FindingKept is a finding the person answered with "keep the text".
const FindingKept = "kept"

// maxReviewFindings is what a person can work through; the next review finds the rest.
const maxReviewFindings = 5

var severityRank = []string{"blocking", "major", "minor"}

// CheckReview keeps the findings that hold: about a real section and, when they
// quote it, in words that stand there. The worst come first. What the person has
// answered with "keep" in the last review is not brought up again, and stays on
// record behind them.
func CheckReview(findings []store.ReviewFinding, sections map[string]string, last []store.ReviewFinding) []store.ReviewFinding {
	settled := []store.ReviewFinding{}
	for _, f := range last {
		if f.Status == FindingKept && QuoteStands(f, sections) {
			settled = append(settled, f)
		}
	}
	kept := []store.ReviewFinding{}
	for _, f := range findings {
		if !isPrdSection(f.Section) || !slices.Contains(severityRank, f.Severity) || strings.TrimSpace(f.Issue) == "" ||
			len(f.Issue)+len(f.Suggestion)+len(f.Quote) > 6000 || (f.Quote != "" && !QuoteStands(f, sections)) ||
			slices.ContainsFunc(settled, func(old store.ReviewFinding) bool { return samePoint(f, old) }) {
			continue
		}
		f.ID, f.Status = uuid.NewString()[:8], FindingOpen
		kept = append(kept, f)
	}
	slices.SortStableFunc(kept, func(a, b store.ReviewFinding) int {
		return slices.Index(severityRank, a.Severity) - slices.Index(severityRank, b.Severity)
	})
	return append(kept[:min(len(kept), maxReviewFindings)], settled...)
}

// samePoint compares what two findings quote. shortcut: two that quote nothing
// are the same only word for word, so a missing thing the person accepted can
// come back in other words; compare by meaning if people complain.
func samePoint(a, b store.ReviewFinding) bool {
	qa, qb := normalizeForMatch(a.Quote), normalizeForMatch(b.Quote)
	if a.Section != b.Section {
		return false
	}
	if qa == "" || qb == "" {
		return qa == qb && normalizeForMatch(a.Issue) == normalizeForMatch(b.Issue)
	}
	return strings.Contains(qa, qb) || strings.Contains(qb, qa)
}

// QuoteStands says whether the section still holds the words a finding quotes.
func QuoteStands(f store.ReviewFinding, sections map[string]string) bool {
	return strings.Contains(normalizeForMatch(sections[f.Section]), normalizeForMatch(f.Quote))
}
