package agent

import (
	"testing"

	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

func TestCheckPrdFact(t *testing.T) {
	words := &store.PrdWords{
		Title:    "Shift swaps",
		Messages: []string{"I want an app where staff can swap shifts.", "Nurses on hospital wards, not all staff. No idea about the numbers.", "先写吧，我不知道预算"},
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
		"their words":                    {store.FactSaid, "For nurses on hospital wards, not all staff", "Nurses on hospital wards, not all staff", true},
		"text they wrote in the PRD":     {store.FactSaid, "Fewer uncovered shifts by summer", "Fewer uncovered shifts by summer", true},
		"words nobody said":              {store.FactSaid, "Doctors on night duty need it", "Doctors on night duty need it", false},
		"the coach's own draft":          {store.FactSaid, "The rota system may go down at night", "The rota system may go down at night", false},
		"a guess marked in the PRD":      {store.FactSaid, "Head nurses save an hour a day", "Head nurses save an hour a day", false},
		"a real quote, another claim":    {store.FactSaid, "The budget is 40,000 euros", "Nurses on hospital wards, not all staff", false},
		"a word lifted from a sentence":  {store.FactSaid, "Nurses", "Nurses", false},
		"they do not know":               {store.FactUnknown, "", "no idea", true},
		"they do not know, in Chinese":   {store.FactUnknown, "", "不知道", true},
		"unknown without their word":     {store.FactUnknown, "", "I am not sure", false},
		"unknown with nothing to show":   {store.FactUnknown, "", " ", false},
		"told to write":                  {store.FactGo, "", "先写吧", true},
		"not told to write":              {store.FactGo, "", "write it now", false},
		"the coach's choice of industry": {store.FactField, "health", "", true},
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
	}, sections)
	if len(got) != 2 || got[0].Section != "risks" || got[1].Issue != "vague" || got[1].Status != FindingOpen || got[1].ID == "mine" {
		t.Fatalf("kept %+v, want the two that hold, worst first", got)
	}
}
