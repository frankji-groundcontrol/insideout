package api

import (
	"fmt"
	"net/http"
	"testing"
)

func TestPrdCoachingRoutes(t *testing.T) {
	w := newRouteWorld(t)
	idea, err := w.st.CreateIdea(t.Context(), w.owner.ID, w.project.WorkspaceID, "Shift swaps", "Nurses on hospital wards swap shifts in a chat group.")
	if err != nil {
		t.Fatal(err)
	}
	prd, conv, err := w.st.ConvertIdea(t.Context(), w.owner.ID, idea.ID)
	if err != nil {
		t.Fatal(err)
	}
	facts := "/api/v1/conversations/" + conv.ID.String() + "/facts"
	review := "/api/v1/conversations/" + conv.ID.String() + "/review"
	coaching := "/api/v1/prds/" + prd.ID.String() + "/coaching"
	add := func(name, body string, want int) coachingView {
		t.Helper()
		code, got := w.call(w.owner, http.MethodPost, facts, body)
		expect(t, name, code, got, want)
		if want != http.StatusOK {
			return coachingView{}
		}
		return decodeAs[coachingView](t, got)
	}

	add("no idea yet", `{"kind":"unknown","topic":"today","quote":"chat group"}`, http.StatusOK)
	got := add("a fact from the idea", `{"kind":"said","topic":"today","text":"They swap shifts in a chat group","quote":"swap shifts in a chat group"}`, http.StatusOK)
	if len(got.Facts) != 1 || got.Facts[0].Kind != "said" {
		t.Fatalf("a fact should settle its topic: %+v", got.Facts)
	}
	got = add("a correction", fmt.Sprintf(`{"kind":"said","topic":"today","text":"Nurses swap shifts in a chat group","quote":"Nurses on hospital wards swap shifts in a chat group","replaces":%q}`, got.Facts[0].ID), http.StatusOK)
	if len(got.Facts) != 1 {
		t.Fatalf("the corrected fact stayed: %+v", got.Facts)
	}
	for _, m := range [][2]string{{"assistant", "Shall we say 8 of 10 swaps are settled within one hour?"}, {"user", "Yes, exactly"}} {
		if _, err := w.st.InsertAgentMessage(t.Context(), w.owner.ID, conv.ID, m[0], m[1], nil, nil, nil); err != nil {
			t.Fatal(err)
		}
	}
	add("a yes to the coach's proposal", `{"kind":"said","topic":"goal","text":"8 of 10 swaps are settled within one hour","quote":"Yes, exactly"}`, http.StatusOK)
	add("words nobody said", `{"kind":"said","topic":"goal","text":"Half as many gaps","quote":"Half as many gaps by June"}`, http.StatusUnprocessableEntity)
	add("a bad topic", `{"kind":"said","topic":"a b","text":"x","quote":"x"}`, http.StatusBadRequest)

	code, body := w.call(w.owner, http.MethodPost, review, `{"findings":[]}`)
	expect(t, "findings without a review", code, body, http.StatusNotFound)
	if err := w.st.StartPrdReview(t.Context(), w.owner.ID, prd.ID, conv.ID, 1); err != nil {
		t.Fatal(err)
	}
	if _, err := w.st.UpdateSections(t.Context(), w.owner.ID, prd.ID, nil, map[string]string{"goals": "Make it better."}, nil); err != nil {
		t.Fatal(err)
	}
	code, body = w.call(w.owner, http.MethodPost, review, `{"findings":[
		{"section":"goals","severity":"major","quote":"Make it better.","issue":"no measure"},
		{"section":"risks","severity":"minor","issue":"no risk"},
		{"section":"goals","severity":"major","quote":"not there","issue":"invented"}]}`)
	expect(t, "findings", code, body, http.StatusOK)
	got = decodeAs[coachingView](t, body)
	if !got.Reviewed || len(got.Findings) != 2 {
		t.Fatalf("findings = %s", body)
	}
	answer := "/api/v1/prds/" + prd.ID.String() + "/findings/" + got.Findings[1].ID
	code, body = w.call(w.owner, http.MethodPost, answer, `{"status":"open"}`)
	expect(t, "an unknown answer", code, body, http.StatusBadRequest)
	code, body = w.call(w.owner, http.MethodPost, answer, `{"status":"kept"}`)
	expect(t, "keep it", code, body, http.StatusOK)
	if err := w.st.StartPrdReview(t.Context(), w.owner.ID, prd.ID, conv.ID, 2); err != nil {
		t.Fatal(err)
	}
	code, body = w.call(w.owner, http.MethodPost, review, `{"findings":[
		{"section":"goals","severity":"major","quote":"Make it better.","issue":"no measure"},
		{"section":"risks","severity":"minor","issue":"No risk."}]}`)
	expect(t, "the next review", code, body, http.StatusOK)
	if got = decodeAs[coachingView](t, body); len(got.Findings) != 1 || got.Findings[0].Section != "goals" {
		t.Fatalf("a kept point came back, or another was lost: %s", body)
	}
	if _, err := w.st.UpdateSections(t.Context(), w.owner.ID, prd.ID, nil, map[string]string{"goals": "Under 5 gaps a month."}, nil); err != nil {
		t.Fatal(err)
	}
	code, body = w.call(w.owner, http.MethodGet, coaching, "")
	expect(t, "coaching", code, body, http.StatusOK)
	if got = decodeAs[coachingView](t, body); len(got.Findings) != 0 {
		t.Fatalf("answered or outdated findings are still open: %s", body)
	}

	code, body = w.call(w.member, http.MethodGet, coaching, "")
	expect(t, "a colleague", code, body, http.StatusOK)
	if got = decodeAs[coachingView](t, body); len(got.Facts) != 0 || got.Reviewed {
		t.Fatalf("a colleague sees what the owner told the coach: %s", body)
	}
	code, body = w.call(w.member, http.MethodPost, facts, `{"kind":"field","topic":"field","text":"health"}`)
	expect(t, "a colleague adding to it", code, body, http.StatusNotFound)
	code, body = w.call(w.member, http.MethodPost, answer, `{"status":"kept"}`)
	expect(t, "a colleague answering it", code, body, http.StatusNotFound)
}
