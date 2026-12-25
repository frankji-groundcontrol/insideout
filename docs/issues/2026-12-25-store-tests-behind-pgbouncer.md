# Roadmap queries failed through a transaction pooler

**Status:** resolved 2026-12-25. It predated the browser coach.

## Symptom and cause

With `pgbouncer=true` in `DATABASE_URL`, 141 server tests failed, and so did the
queries behind them: most roadmap and commit calls. In that mode pgx has no server
to ask for parameter types and refuses a list of IDs or a map. pgx also sent the
word `pgbouncer` on as a setting, which PostgreSQL refuses.

The documented production setup is a session pooler without that flag, so it was
not affected.

## Fix

`nameParameterTypes` and one `delete` in `server/internal/store/pool.go`, with a
test in `pool_config_test.go`. The whole suite passes in that mode, and the store,
API and command tests pass through a real PgBouncer 1.26 in transaction mode,
except two that test session locks and the statement timeout.

## What an operator must know

PgBouncer refuses our 15-second query limit until it is told to ignore it; see
[environment](../usage/environment.md), "Transaction poolers".
