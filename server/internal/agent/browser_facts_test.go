package agent

import (
	"slices"
	"testing"

	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

func TestCheckPrdFact(t *testing.T) {
	words := &store.PrdWords{
		Title:    "Shift swaps",
		Messages: []string{"I want an app where staff can swap shifts.", "Nurses on hospital wards, not all staff. No idea about the numbers.", "先写吧，我不知道预算", "Yes, exactly", "好", "We lose 14 shifts a month... mostly at night."},
		Before:   []string{"", "Who is it for?", "", "Shall we say 8 of 10 swaps are settled within one hour?", "第一版先不做排班对接，可以吗？", ""},
		Sections: map[string]string{
			"goals": "Fewer uncovered shifts by summer.\n[ASSUMPTION] Head nurses save an hour a day.",
			"risks": "The rota system may go down at night.",
		},
		Coach: []string{"The rota system may go down at night."},
	}
	for name, c := range map[string]struct {
		kind, text, quote string
		ok                bool
	}{
		"their words":                     {store.FactSaid, "For nurses on hospital wards, not all staff", "Nurses on hospital wards, not all staff", true},
		"text they wrote in the PRD":      {store.FactSaid, "Fewer uncovered shifts by summer", "Fewer uncovered shifts by summer", true},
		"words nobody said":               {store.FactSaid, "Doctors on night duty need it", "Doctors on night duty need it", false},
		"the coach's own draft":           {store.FactSaid, "The rota system may go down at night", "The rota system may go down at night", false},
		"a guess marked in the PRD":       {store.FactSaid, "Head nurses save an hour a day", "Head nurses save an hour a day", false},
		"a real quote, another claim":     {store.FactSaid, "The budget is 40,000 euros", "Nurses on hospital wards, not all staff", false},
		"a word lifted from a sentence":   {store.FactSaid, "Nurses", "Nurses", false},
		"they do not know":                {store.FactUnknown, "", "no idea", true},
		"they do not know, in Chinese":    {store.FactUnknown, "", "不知道", true},
		"unknown without their word":      {store.FactUnknown, "", "I am not sure", false},
		"unknown with nothing to show":    {store.FactUnknown, "", " ", false},
		"told to write":                   {store.FactGo, "", "先写吧", true},
		"not told to write":               {store.FactGo, "", "write it now", false},
		"their number, changed":           {store.FactSaid, "They lose 19 shifts a month", "We lose 19 shifts a month", false},
		"two parts of what they said":     {store.FactSaid, "We lose 14 shifts a month, mostly at night", "We lose 14 shifts a month … at night", true},
		"a part they did not say":         {store.FactSaid, "We lose 14 shifts a month, mostly at noon", "We lose 14 shifts a month … at noon", false},
		"a yes to the coach's proposal":   {store.FactSaid, "8 of 10 swaps are settled within one hour", "Yes, exactly", true},
		"a yes to something else":         {store.FactSaid, "The budget is 40,000 euros", "Yes, exactly", false},
		"a yes in one character":          {store.FactSaid, "第一版不做排班对接", "好", true},
		"one character as the answer":     {store.FactGo, "", "好", true},
		"one character out of a sentence": {store.FactGo, "", "先", false},
		"the coach's choice of industry":  {store.FactField, "health", "", true},
	} {
		if err := CheckPrdFact(store.PrdFact{Kind: c.kind, Text: c.text, Quote: c.quote}, words); (err == nil) != c.ok {
			t.Errorf("%s: %v, want ok %v", name, err, c.ok)
		}
	}
}

func TestCheckReview(t *testing.T) {
	sections := map[string]string{"goals": "Make shifts **better** for nurses."}
	got := CheckReview([]store.ReviewFinding{
		{Section: "goals", Severity: "minor", Issue: "vague", Quote: "Make shifts better", Status: "kept", ID: "mine"},
		{Section: "risks", Severity: "blocking", Issue: "no risk named"},
		{Section: "goals", Severity: "major", Issue: "quotes text that is not there", Quote: "Double the revenue"},
		{Section: "budget", Severity: "major", Issue: "no such section"},
		{Section: "goals", Severity: "awful", Issue: "no such severity"},
		{Section: "goals", Severity: "major", Issue: " "},
	}, sections, nil)
	if len(got) != 2 || got[0].Section != "risks" || got[1].Issue != "vague" || got[1].Status != FindingOpen || got[1].ID == "mine" {
		t.Fatalf("kept %+v, want the two that hold, worst first", got)
	}
}

func TestCheckReview_LeavesAloneWhatThePersonKept(t *testing.T) {
	sections := map[string]string{"goals": "Make shifts better for nurses.", "risks": "None."}
	last := []store.ReviewFinding{
		{ID: "k", Section: "goals", Severity: "major", Quote: "Make shifts better", Issue: "vague", Status: FindingKept},
		{ID: "gone", Section: "goals", Severity: "major", Quote: "an older sentence", Issue: "x", Status: FindingKept},
		{ID: "o", Section: "risks", Severity: "major", Quote: "None.", Issue: "no risk", Status: FindingOpen},
	}
	got := CheckReview([]store.ReviewFinding{
		{Section: "goals", Severity: "major", Quote: "shifts better", Issue: "says it again"},
		{Section: "risks", Severity: "major", Quote: "None.", Issue: "still no risk"},
	}, sections, last)
	if len(got) != 2 || got[0].Issue != "still no risk" || got[1].ID != "k" || got[1].Status != FindingKept {
		t.Fatalf("got %+v, want the open point and the kept one behind it", got)
	}
}

func TestCheckProof_ShowsNothingAsTheirsThatIsNot(t *testing.T) {
	words := &store.PrdWords{Messages: []string{"Only the nurses on our wards."}}
	good := store.Proof{Line: "- Ward nurses", Quote: "nurses on our wards", From: "you"}
	page := store.Proof{Line: "- Ward nurses", Quote: "11 hours", From: "page"}
	got := CheckProof([]store.Proof{
		good,
		{Line: "- Ward nurses", Quote: "all doctors", From: "you"},
		{Line: "- Not in the text", Quote: "nurses on our wards", From: "you"},
		{Line: "- Ward nurses", Quote: "nurses on our wards", From: "elsewhere"},
		{Line: "- Ward nurses", Quote: " ", From: "prd"},
		page,
	}, "- Ward nurses\n- More", words)
	if !slices.Equal(got, []store.Proof{good, page}) {
		t.Fatalf("kept %+v", got)
	}
}
