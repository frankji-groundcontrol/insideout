package llm

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"time"
)

// ErrPageUnreadable: the page is gone, blocked or has no text. Not a fault of
// the provider.
var ErrPageUnreadable = errors.New("agent: page unreadable")

const (
	webResults   = 6
	maxWebAnswer = 8 << 20
)

// Web searches the web and reads pages through the model provider's own
// service: this server never opens an address that somebody else chose.
type Web struct {
	base   string // up to and including /tools
	key    string
	client *http.Client
}

// WebResult is one page a search found.
type WebResult struct {
	Title   string  `json:"title"`
	URL     string  `json:"url"`
	Site    *string `json:"site_name"`
	Date    *string `json:"date"`
	Summary string  `json:"summary"`
}

// WebPage is one page as Markdown.
type WebPage struct {
	Title   string `json:"title"`
	Content string `json:"content"`
}

// NewWeb returns nil when the model's provider has no such service: only
// DeepSeek's is known (https://api-docs.deepseek.com/guides/search/).
func NewWeb(llmBaseURL, apiKey string) *Web {
	u, err := url.Parse(llmBaseURL)
	if err != nil || u.Scheme != "https" || u.Hostname() != "api.deepseek.com" || apiKey == "" {
		return nil
	}
	return NewWebAt("https://api.deepseek.com/v1/tools", apiKey)
}

// NewWebAt talks to the service at base, which tests stand in for.
func NewWebAt(base, key string) *Web {
	return &Web{base: base, key: key, client: &http.Client{Timeout: 22 * time.Second}} // under the request deadline (api/request_deadline.go)
}

// Search returns the best pages for a query, each with a summary of what it
// says about it.
func (w *Web) Search(ctx context.Context, query string) ([]WebResult, error) {
	var out struct {
		Results []WebResult `json:"results"`
	}
	err := w.post(ctx, "/search", map[string]any{"query": query, "count": webResults}, &out)
	return out.Results, err
}

// Read returns the text of one page.
func (w *Web) Read(ctx context.Context, address string) (*WebPage, error) {
	page := &WebPage{}
	return page, w.post(ctx, "/fetch", map[string]any{"url": address}, page)
}

func (w *Web) post(ctx context.Context, path string, body, out any) error {
	raw, err := json.Marshal(body)
	if err != nil {
		return err
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, w.base+path, bytes.NewReader(raw))
	if err != nil {
		return err
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Authorization", "Bearer "+w.key)
	resp, err := w.client.Do(req)
	if err != nil {
		if ctx.Err() != nil {
			return ctx.Err()
		}
		return fmt.Errorf("%w: web service: %s", ErrProviderTransient, err)
	}
	defer resp.Body.Close()
	if path == "/fetch" && (resp.StatusCode == http.StatusForbidden || resp.StatusCode == http.StatusNotFound) {
		return ErrPageUnreadable
	}
	if resp.StatusCode != http.StatusOK {
		return providerHTTPError("web service", resp)
	}
	if err := json.NewDecoder(io.LimitReader(resp.Body, maxWebAnswer)).Decode(out); err != nil {
		return fmt.Errorf("%w: web service: %s", ErrProviderTransient, err)
	}
	return nil
}
