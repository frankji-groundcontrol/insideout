package agent

import (
	"fmt"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/frankji-groundcontrol/insideout/server/internal/llm"
	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

func TestReviewStream_HasItsOwnDailyLimit(t *testing.T) {
	b := newBrowserWorld(t, func(_ string, onDelta func(string)) (llm.Turn, error) {
		onDelta("Fine.")
		return llm.Turn{Text: "Fine."}, nil
	})
	conv, err := b.st.GetConversationForOwner(t.Context(), b.conv, b.user)
	if err != nil {
		t.Fatal(err)
	}
	review := func() *httptest.ResponseRecorder {
		rec := httptest.NewRecorder()
		body := fmt.Sprintf(`{"context":{"messages":[%s,%s]}}`, piSystem, piUser)
		b.c.HandleReviewStream(rec, httptest.NewRequest(http.MethodPost, "/", strings.NewReader(body)), conv)
		return rec
	}
	if rec := review(); rec.Code != http.StatusConflict {
		t.Fatalf("a review before any message: %d %s", rec.Code, rec.Body)
	}
	for i := range maxReviewsPerDay {
		b.post(piUser)
		if _, last := piEvents(t, review()); last["reason"] != "stop" {
			t.Fatalf("review %d ended with %v", i+1, last)
		}
	}
	if rec := review(); rec.Code != http.StatusTooManyRequests || !strings.Contains(rec.Body.String(), "review_limit") {
		t.Fatalf("one review too many: %d %s", rec.Code, rec.Body)
	}
	if n := b.messagesCharged(t); n != maxReviewsPerDay {
		t.Fatalf("%d messages charged, want only the %d sent", n, maxReviewsPerDay)
	}

	finish := func() error {
		return b.st.FinishPrdReview(t.Context(), b.user, b.conv, []store.ReviewFinding{})
	}
	if err := finish(); err != nil {
		t.Fatal(err)
	}
	if err := finish(); err == nil {
		t.Fatal("a finished review was overwritten")
	}
}
