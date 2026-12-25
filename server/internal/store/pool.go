// Package store holds the PostgreSQL connection pool and all pgx-based
// domain queries. No ORM, no code generator — plain SQL, hand-scanned.
package store

import (
	"context"
	"fmt"
	"strings"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgtype"
	"github.com/jackc/pgx/v5/pgxpool"
)

// qualifyColumns prefixes every comma-separated column in cols with
// alias. Several *Columns constants (projectColumns, ideaColumns,
// prdColumns) are safe to SELECT bare almost everywhere, but a few
// queries JOIN another table and need every column qualified to avoid
// "column reference is ambiguous" — `"SELECT p." + cols` only prefixes
// the first column, silently leaving the rest bare (found via a real
// integration-test failure once workspace_memberships was joined
// alongside a table sharing a column name).
func qualifyColumns(alias, cols string) string {
	parts := strings.Split(cols, ", ")
	for i, p := range parts {
		parts[i] = alias + "." + p
	}
	return strings.Join(parts, ", ")
}

type Store struct {
	Pool *pgxpool.Pool
	// migratePool is insideout_owner when DATABASE_OWNER_URL is set.
	// Nil means Migrate uses Pool (which must already be that owner).
	migratePool *pgxpool.Pool
	// onRoadmapChange, when set, fires after a roadmap node write commits.
	// The API uses it to push a progress snapshot to SSE subscribers.
	// Nil in tests and anywhere the live view is not wired.
	onRoadmapChange func(projectID uuid.UUID)
}

// OnRoadmapChange registers the hook fired after a committed roadmap
// node write. The API calls it once at startup.
func (s *Store) OnRoadmapChange(fn func(projectID uuid.UUID)) {
	s.onRoadmapChange = fn
}

func (s *Store) noteRoadmapChange(projectID uuid.UUID) {
	if s.onRoadmapChange != nil {
		s.onRoadmapChange(projectID)
	}
}

// Connections one replica may take from the shared pooler: appPoolMaxConns
// for requests plus migratePoolMaxConns for the migrate step (the lock holder,
// the migration worker and one spare), so replicas x 13 must fit the pooler's
// per-role limit (docs/usage/deployment.md). Either is overridden by pgx's own
// pool_max_conns in that DSN. Left at pgx's defaults: MaxConnLifetime 1h,
// MaxConnIdleTime 30m, HealthCheckPeriod 1m.
const (
	appPoolMaxConns     int32 = 10
	migratePoolMaxConns int32 = 3
)

// appStatementTimeout bounds every statement the request pool sends,
// server-side, so a hung or lock-waiting query (a failover, or one stuck
// transaction holding the circuit-breaker row) releases its handler
// goroutine and pool connection instead of pinning them past the 20s
// shutdown drain. 15s sits above the agent's 10s persist timeout and below
// that drain; a statement_timeout in the DSN overrides it, and the
// migrate/owner pool stays unbounded because DDL and index builds may
// legitimately run long.
const appStatementTimeout = 15 * time.Second

func Open(ctx context.Context, databaseURL string) (*Store, error) {
	cfg, err := poolConfig(databaseURL, appPoolMaxConns)
	if err != nil {
		return nil, err
	}
	boundStatements(cfg)
	p, err := connectPool(ctx, cfg)
	if err != nil {
		return nil, err
	}
	return &Store{Pool: p}, nil
}

// boundStatements arms the default statement timeout on an app pool
// config unless the operator already set one in the DSN (pgx parks
// unrecognized DSN parameters in RuntimeParams, so the check covers both).
func boundStatements(cfg *pgxpool.Config) {
	if _, ok := cfg.ConnConfig.RuntimeParams["statement_timeout"]; !ok {
		cfg.ConnConfig.RuntimeParams["statement_timeout"] = fmt.Sprintf("%d", appStatementTimeout.Milliseconds())
	}
}

// poolConfig parses databaseURL and applies the pool settings. maxConns is the
// default size; a pool_max_conns in the DSN overrides it, so an operator can
// retune a deployment without a new environment variable.
func poolConfig(databaseURL string, maxConns int32) (*pgxpool.Config, error) {
	cfg, err := pgxpool.ParseConfig(databaseURL)
	if err != nil {
		return nil, fmt.Errorf("store: parse database url: %w", err)
	}
	if !strings.Contains(databaseURL, "pool_max_conns") {
		cfg.MaxConns = maxConns
	}
	// PgBouncer/Supavisor in transaction-pooling mode (the ?pgbouncer=true
	// connection string Supabase issues on port 6543) multiplexes many
	// clients over few backend connections, so server-side prepared
	// statements from pgx's default extended-protocol caching don't
	// survive across statements. Fall back to the simple protocol
	// whenever that mode is in play; a dedicated/session-mode Postgres
	// (bundled docker-compose postgres, or Supabase's session pooler on
	// port 5432) is unaffected either way.
	if strings.Contains(databaseURL, "pgbouncer=true") {
		cfg.ConnConfig.DefaultQueryExecMode = pgx.QueryExecModeSimpleProtocol
	}
	// pgx would send it on, and PostgreSQL and PgBouncer refuse what they do not know.
	delete(cfg.ConnConfig.RuntimeParams, "pgbouncer")
	cfg.AfterConnect = func(_ context.Context, conn *pgx.Conn) error {
		nameParameterTypes(conn.TypeMap())
		return nil
	}
	return cfg, nil
}

// nameParameterTypes tells pgx which PostgreSQL type these Go types are. The
// simple protocol has no server to ask and refuses a parameter it cannot name.
func nameParameterTypes(m *pgtype.Map) {
	m.RegisterDefaultPgType([]uuid.UUID{}, "_uuid")
	m.RegisterDefaultPgType(map[string]string{}, "jsonb")
}

func openPool(ctx context.Context, databaseURL string, maxConns int32) (*pgxpool.Pool, error) {
	cfg, err := poolConfig(databaseURL, maxConns)
	if err != nil {
		return nil, err
	}
	return connectPool(ctx, cfg)
}

func connectPool(ctx context.Context, cfg *pgxpool.Config) (*pgxpool.Pool, error) {
	pool, err := pgxpool.NewWithConfig(ctx, cfg)
	if err != nil {
		return nil, fmt.Errorf("store: open pool: %w", err)
	}
	if err := pool.Ping(ctx); err != nil {
		pool.Close()
		return nil, fmt.Errorf("store: ping: %w", err)
	}
	return pool, nil
}

// AttachMigratePool opens a second pool as insideout_owner for DDL.
func (s *Store) AttachMigratePool(ctx context.Context, ownerURL string) error {
	p, err := openPool(ctx, ownerURL, migratePoolMaxConns)
	if err != nil {
		return fmt.Errorf("store: migrate pool: %w", err)
	}
	s.migratePool = p
	return nil
}

func (s *Store) migrator() *pgxpool.Pool {
	if s.migratePool != nil {
		return s.migratePool
	}
	return s.Pool
}

func (s *Store) Close() {
	s.Pool.Close()
	if s.migratePool != nil {
		s.migratePool.Close()
	}
}

// withUserContext runs fn inside a transaction with app.user_id set to
// actorID for its duration, so the RLS policies in
// db/migrations/20260720150000_row_level_security.sql (readable via
// insideout.current_user_id()) can enforce the same rule the caller has
// already checked in Go — a DB-level backstop against app-layer bugs.
// Every store function touching an RLS-protected table must go through
// this, using the authenticated caller's id as actorID — except the two
// pre-auth users.go paths (GetUserByEmail, CreateUser), which run before
// any identity exists and are documented there.
func (s *Store) withUserContext(ctx context.Context, actorID uuid.UUID, fn func(tx pgx.Tx) error) error {
	tx, err := s.Pool.Begin(ctx)
	if err != nil {
		return err
	}
	defer tx.Rollback(ctx)

	if _, err := tx.Exec(ctx, `SELECT set_config('app.user_id', $1, true)`, actorID.String()); err != nil {
		return err
	}
	if err := fn(tx); err != nil {
		return err
	}
	return tx.Commit(ctx)
}
