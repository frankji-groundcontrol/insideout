package agent

import (
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/frankji-groundcontrol/insideout/server/internal/llm"
)

func TestWebRequest(t *testing.T) {
	for name, c := range map[string]struct {
		req webRequest
		ok  bool
	}{
		"a query":               {webRequest{Query: "EU withdrawal button"}, true},
		"a page":                {webRequest{URL: "https://a.example/x?y=1"}, true},
		"nothing":               {webRequest{Query: " "}, false},
		"a whole text":          {webRequest{Query: strings.Repeat("字", maxWebQuery+1)}, false},
		"both":                  {webRequest{Query: "x", URL: "https://a.example"}, false},
		"a file":                {webRequest{URL: "file:///etc/passwd"}, false},
		"an address with login": {webRequest{URL: "https://me:secret@a.example/"}, false},
	} {
		if got := c.req.valid(); got != c.ok {
			t.Errorf("%s: valid = %v, want %v", name, got, c.ok)
		}
	}
}

func TestHandleWeb_IsPartOfAnOpenMessageAndLimited(t *testing.T) {
	b := newBrowserWorld(t, func(_ string, _ func(string)) (llm.Turn, error) {
		return llm.Turn{ToolCall: &llm.ToolCallRequest{ID: "t1", Name: "bash", Arguments: "{}"}}, nil // keeps the message open
	})
	conv, err := b.st.GetConversationForOwner(t.Context(), b.conv, b.user)
	if err != nil {
		t.Fatal(err)
	}
	search := func() *httptest.ResponseRecorder {
		rec := httptest.NewRecorder()
		b.c.HandleWeb(rec, httptest.NewRequest(http.MethodPost, "/", strings.NewReader(`{"query":"x"}`)), conv)
		return rec
	}
	if rec := search(); rec.Code != http.StatusServiceUnavailable || !strings.Contains(rec.Body.String(), "web_off") {
		t.Fatalf("without a provider: %d %s", rec.Code, rec.Body)
	}
	down := httptest.NewServer(http.NotFoundHandler())
	defer down.Close()
	b.c.Web = llm.NewWebAt(down.URL, "k")
	if rec := search(); rec.Code != http.StatusConflict {
		t.Fatalf("before any message: %d %s", rec.Code, rec.Body)
	}
	b.post(piUser)
	for i := range maxWebCallsPerMessage {
		if rec := search(); rec.Code != http.StatusBadGateway {
			t.Fatalf("search %d: %d %s", i+1, rec.Code, rec.Body)
		}
	}
	if rec := search(); rec.Code != http.StatusTooManyRequests {
		t.Fatalf("one search too many: %d %s", rec.Code, rec.Body)
	}
}
