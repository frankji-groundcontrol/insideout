// Package config parses and fail-fast validates environment configuration.
package config

import (
	"fmt"
	"net/url"
	"os"
	"strconv"
	"strings"
	"time"
)

type Config struct {
	Addr        string
	DatabaseURL string
	// DatabaseOwnerURL is insideout_owner (NOSUPERUSER) for DDL/migrate.
	// Empty means Migrate uses DatabaseURL, which must already be that owner.
	DatabaseOwnerURL string
	JWTSecret        string
	AccessTTL        time.Duration
	RefreshTTL       time.Duration
	AIBaseURL        string
	AIAuthToken      string
	AIModel          string
	// AISchema is "messages" (Anthropic Messages wire format at
	// {base}/messages) or "responses" (OpenAI Responses at {base}/responses).
	// The operator includes any /v1 prefix on AIBaseURL.
	AISchema string
	// AIImages is whether the coach's model can look at pictures
	// (modelSeesImages). False without an API key: the offline coach cannot.
	AIImages          bool
	DevPermissiveCORS bool
	// CORSOrigins is an exact Origin allow-list for Flutter web (and any
	// other browser client that is not same-origin). The token "localhost"
	// matches http(s) localhost / 127.0.0.1 with any port. Empty means no
	// allow-list CORS (Flutter web behind the nginx /api/ proxy is
	// same-origin and needs none).
	CORSOrigins []string
	// CookieSecure controls the Secure attribute on auth cookies. Defaults
	// to true; set INSIDEOUT_COOKIE_SECURE=0 for plain-http local dev
	// where the browser wouldn't otherwise store the cookie.
	// 控制认证 cookie 的 Secure 属性，默认 true；纯 HTTP 本地开发时设为
	// INSIDEOUT_COOKIE_SECURE=0，否则浏览器不会存储该 cookie。
	CookieSecure bool
	// GithubWebhookSecret verifies GitHub App deliveries (HMAC-SHA256,
	// X-Hub-Signature-256). Empty disables POST /api/v1/hooks/github.
	GithubWebhookSecret string
	// GithubAppID + GithubPrivateKey mint installation access tokens
	// (server-to-server; no user OAuth). The key is the app's .pem,
	// \n-escaped for env storage; GithubPrivateKeyFile (the _FILE
	// variant) wins when set.
	GithubAppID          string
	GithubPrivateKey     string
	GithubPrivateKeyFile string
	// MailAPIKey is the Resend API key for transactional email (magic
	// links, password reset). Empty → the mail sender runs in dev mode
	// and logs messages instead of delivering them.
	MailAPIKey string
	// MailFrom is the Resend-verified From address, e.g.
	// "InsideOut <noreply@example.com>".
	MailFrom string
	// MailDevBody opts in to logging the message body when the sender runs
	// in dev mode (no MailAPIKey). Off by default so magic-link tokens in
	// the body never land in logs.
	MailDevBody bool
	// PublicURL is the browser origin of the Flutter app, used to build
	// the links inside emailed magic/reset links. Defaults to the local
	// Flutter dev origin.
	PublicURL string
	// TrustedProxyHops is how many reverse proxies in front of the server
	// each append the address they saw to X-Forwarded-For (rv4-SEC-02). 0, the
	// default, trusts no header: the auth throttle and resend cooldown key on
	// the TCP peer, the one address a client cannot write. N > 0 keys on the
	// Nth entry from the right, the one the outermost trusted proxy appended.
	TrustedProxyHops int
}

func Load() (*Config, error) {
	c := &Config{
		Addr:                 listenAddr(),
		DatabaseURL:          os.Getenv("DATABASE_URL"),
		DatabaseOwnerURL:     os.Getenv("DATABASE_OWNER_URL"),
		JWTSecret:            os.Getenv("INSIDEOUT_JWT_SECRET"),
		AIBaseURL:            getenv("INSIDEOUT_LLM_BASE_URL", "https://api.anthropic.com/v1"),
		AIAuthToken:          os.Getenv("INSIDEOUT_LLM_API_KEY"),
		AIModel:              getenvFirst("claude-sonnet-4-20250514", "INSIDEOUT_LLM_MODEL", "INSIDE_LLM_MODEL"),
		AISchema:             getenvFirst("messages", "INSIDEOUT_LLM_SCHEMA", "INSIDE_LLM_SCHEMA"),
		GithubWebhookSecret:  os.Getenv("INSIDEOUT_GH_WEBHOOK_SECRET"),
		GithubAppID:          os.Getenv("INSIDEOUT_GH_APP_ID"),
		GithubPrivateKey:     os.Getenv("INSIDEOUT_GH_PRIVATE_KEY"),
		GithubPrivateKeyFile: os.Getenv("INSIDEOUT_GH_PRIVATE_KEY_FILE"),
		MailAPIKey:           os.Getenv("INSIDEOUT_MAIL_API_KEY"),
		MailFrom:             getenv("INSIDEOUT_MAIL_FROM", "InsideOut <onboarding@resend.dev>"),
		MailDevBody:          os.Getenv("INSIDEOUT_MAIL_DEV_BODY") == "1",
		PublicURL:            strings.TrimRight(getenv("INSIDEOUT_PUBLIC_URL", "http://localhost:27173"), "/"),
	}

	var err error
	if c.AccessTTL, err = parseDuration("INSIDEOUT_ACCESS_TTL", "15m"); err != nil {
		return nil, err
	}
	if c.RefreshTTL, err = parseDuration("INSIDEOUT_REFRESH_TTL", "720h"); err != nil {
		return nil, err
	}
	if c.TrustedProxyHops, err = parseHops("INSIDEOUT_TRUSTED_PROXY_HOPS"); err != nil {
		return nil, err
	}
	c.DevPermissiveCORS = os.Getenv("INSIDEOUT_DEV_CORS") == "1"
	c.CORSOrigins = splitCSV(os.Getenv("INSIDEOUT_CORS_ORIGINS"))
	c.CookieSecure = os.Getenv("INSIDEOUT_COOKIE_SECURE") != "0"

	if c.DatabaseURL == "" {
		return nil, fmt.Errorf("config: DATABASE_URL is required")
	}
	if c.JWTSecret == "" {
		return nil, fmt.Errorf("config: INSIDEOUT_JWT_SECRET is required")
	}
	if len(c.JWTSecret) < 32 {
		return nil, fmt.Errorf("config: INSIDEOUT_JWT_SECRET must be at least 32 characters")
	}
	if c.MailAPIKey != "" && os.Getenv("INSIDEOUT_PUBLIC_URL") == "" {
		return nil, fmt.Errorf("config: INSIDEOUT_PUBLIC_URL is required when INSIDEOUT_MAIL_API_KEY is set — emailed magic-link and reset links would otherwise point at the localhost default %q", c.PublicURL)
	}
	// The dev middleware reflects any Origin with credentials: a copied dev
	// .env must not boot it on a hosted deployment. LAN dev uses
	// INSIDEOUT_CORS_ORIGINS instead.
	if c.DevPermissiveCORS && !loopbackURL(c.PublicURL) {
		return nil, fmt.Errorf("config: INSIDEOUT_DEV_CORS=1 reflects any Origin with credentials, so it is only allowed with a localhost INSIDEOUT_PUBLIC_URL, got %q — list the browser origin in INSIDEOUT_CORS_ORIGINS instead", c.PublicURL)
	}
	switch c.AISchema {
	case "messages", "responses":
	default:
		return nil, fmt.Errorf("config: INSIDEOUT_LLM_SCHEMA must be messages or responses, got %q", c.AISchema)
	}

	sees, err := modelSeesImages(os.Getenv("INSIDEOUT_LLM_IMAGES"), c.AIModel)
	if err != nil {
		return nil, err
	}
	c.AIImages = sees && c.AIAuthToken != ""

	return c, nil
}

// modelSeesImages reads INSIDEOUT_LLM_IMAGES. Unset, it is on for the models
// known to see; a wrong "1" is not noticed at startup, since some text-only
// models answer as usual and just never get the picture.
func modelSeesImages(setting, model string) (bool, error) {
	switch setting {
	case "":
		return model == "deepseek-flash" || strings.HasPrefix(model, "claude-"), nil
	case "1":
		return true, nil
	case "0":
		return false, nil
	}
	return false, fmt.Errorf("config: INSIDEOUT_LLM_IMAGES must be 1, 0 or empty, got %q", setting)
}

// loopbackURL reports whether raw names this machine: localhost, 127.0.0.1
// or ::1. A value that does not parse to one of them is not local.
func loopbackURL(raw string) bool {
	u, err := url.Parse(raw)
	if err != nil {
		return false
	}
	switch strings.ToLower(u.Hostname()) {
	case "localhost", "127.0.0.1", "::1":
		return true
	}
	return false
}

func getenv(key, fallback string) string {
	return getenvFirst(fallback, key)
}

func getenvFirst(fallback string, keys ...string) string {
	for _, key := range keys {
		if v := os.Getenv(key); v != "" {
			return v
		}
	}
	return fallback
}

// listenAddr prefers INSIDEOUT_ADDR, then a platform PORT (Railway/Heroku),
// then :8080. PORT is digits only; a leading colon is accepted if present.
func listenAddr() string {
	if v := os.Getenv("INSIDEOUT_ADDR"); v != "" {
		return v
	}
	if p := os.Getenv("PORT"); p != "" {
		if p[0] == ':' {
			return p
		}
		return ":" + p
	}
	return ":8080"
}

func splitCSV(raw string) []string {
	if raw == "" {
		return nil
	}
	parts := strings.Split(raw, ",")
	out := make([]string, 0, len(parts))
	for _, p := range parts {
		if s := strings.TrimSpace(p); s != "" {
			out = append(out, s)
		}
	}
	return out
}

// parseHops reads a trusted-proxy count: unset is 0, anything but a
// non-negative integer fails startup (a typo must not silently trust, or
// silently distrust, a header the throttle keys on).
func parseHops(key string) (int, error) {
	raw := getenv(key, "0")
	n, err := strconv.Atoi(strings.TrimSpace(raw))
	if err != nil || n < 0 {
		return 0, fmt.Errorf("config: %s must be a non-negative integer (the number of trusted reverse proxies), got %q", key, raw)
	}
	return n, nil
}

func parseDuration(key, fallback string) (time.Duration, error) {
	raw := getenv(key, fallback)
	d, err := time.ParseDuration(raw)
	if err != nil {
		return 0, fmt.Errorf("config: invalid %s %q: %w", key, raw, err)
	}
	return d, nil
}
