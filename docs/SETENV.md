# Setting up your environment

One rule: **exactly one file holds real values** — the gitignored root `.env`.
Everything else is a committed skeleton (`.env.example`), a generated copy, or
a code default. Nothing secret appears inline in a command, a doc, or a commit.

This is the operating manual — *what to type*. For the meaning, default and
consumer of every variable see [usage/environment.md](./usage/environment.md);
for the day-to-day dev workflow see
[usage/local-development.md](./usage/local-development.md).

`.env` stays the only file processes read. Its values have a second,
out-of-git home since 2026-10-05: the host key store under
[`hosts/`](../hosts/README.md) — one shared set of tracked YAML manifests
per functional module under `hosts/_manifests/keys/`, and one `keys/` folder
per host whose module subfolders hold the git-ignored `.secrets/*.key`
values, managed with
`python3 scripts/keys.py init|audit|fill` (never prints values). Every
mapped kind — credential or config companion — has a `.key` file; a
blank file means a catalog/compose default is in effect (never-absent
rule; `init` creates the empty placeholders). Rebuilding a
fresh `.env` still goes through `env.sh init`; paste from the `.key` files.
The six-part reference for that store (where / propagated / set / tested /
used / install guide, one standalone file per kind) starts at
[usage/keys/](./usage/keys/README.md).
The complete operator walkthrough is
[key-setup-tutorial.md](./usage/key-setup-tutorial.md), followed by its
[key-testing-tutorial.md](./usage/key-testing-tutorial.md).

## Layout

```
insideout/
├── .env                  # gitignored — the ONLY file you author values in
├── .env.example          # committed skeleton; ALSO the schema (see below)
├── scripts/
│   ├── env.sh            # owns the environment: init/edit/check/propagate/list/redact
│   ├── env-lib.sh        #   shared helpers (sourced)
│   ├── env-write.sh      #   the two verbs that write files (sourced)
│   ├── env_catalog.py    #   all catalog logic — testable without a terminal
│   ├── env_tui.py        #   the questions `env.sh edit` asks
│   └── dev.sh            # owns the processes; gates every launch on env.sh check
└── client/               # Flutter; no .env — API_BASE is a dart-define
```

There is no `server/.env` or `client/.env`, and that is deliberate: the Go
binary reads process environment through `os.Getenv`, and Flutter web bakes
`API_BASE` at build time. `./scripts/dev.sh -C server <cmd>` (or `-C client`)
exports the root `.env` into the process instead. `env.sh propagate` skips
both rather than inventing files.

## First-time setup

```bash
./scripts/env.sh init      # interactive: creates .env from the skeleton, prompts
                           # only for what needs a choice (DSN input is hidden,
                           # offers to generate the JWT secret), regenerates
                           # then validates
./scripts/env.sh check     # re-verify any time
./scripts/env.sh check server
```

`init` never overwrites a value you already filled in, so rerunning it is safe.
The manual equivalent, same result without prompts:

```bash
cp .env.example .env && chmod 600 .env   # then edit the two required values
openssl rand -hex 32                     # -> INSIDEOUT_JWT_SECRET
./scripts/env.sh check                   # names + status only; values never printed
```

Verify nothing sensitive is trackable:

```bash
git check-ignore .env
```

**Registration is invitation-only on a fresh database.** Migrations seed
`signup_mode = invitation_only`, so `register` returns 403 without an invite
code. On a shared or hosted server, bootstrap the first admin with
`insideout promote-admin <email>` (server subcommand, owner DSN), which
creates the account (password read from stdin) when the address has none, and
mint per-email invites. For a disposable local database, run the documented
`insideout seed` command first, promote `demo@insideout.local`, and sign in
through `insideout setup` before optionally opening signup. Restore
`invitation_only` afterward. Full detail:
[usage/cli-mcp-and-guidance.md](./usage/cli-mcp-and-guidance.md).

## The skeleton is the schema

`.env.example` does three jobs, so there is no second list to drift out of sync:

| It answers | By |
| --- | --- |
| Which variables exist, for whom? | one skeleton per component; the union is the catalog |
| Required or optional? | an **uncommented** assignment is required; a **commented** one is optional |
| Did you choose this value, or copy it? | compare the live value against the skeleton's |

Only two variables are uncommented, because only two make `config.Load` refuse
to boot: `DATABASE_URL` and `INSIDEOUT_JWT_SECRET`. Everything else has a
working code or compose default, so marking it required would make `check`
report a non-problem — and a checker that cries wolf gets ignored.

That convention is machine-read, so a violation is a bug rather than a typo.
Two are enforced by `scripts/tests/env/test_env_catalog.py`: the required set must equal
exactly those two names, and every declared variable must have a real consumer
(that second one exists because a `NAME` followed by `=` written inside an
explanatory *comment* parses as a declaration like any other — which is how a
phantom variable briefly entered these very skeletons).

### `set` versus `default`

A value byte-identical to the skeleton's came from the skeleton, not from a
person. That is surfaced as its own state — but **never** as an error, because
`15m` and `claude-sonnet-4-20250514` *are* the intended values. The things only
you can supply ship as `change_me…` / `your-remote-host`, so they surface as
placeholders and can never masquerade as a default.

```
✓ set          you chose this
= default      identical to .env.example — it came from the skeleton
! missing      required, nothing set
~ placeholder  still change_me… / your-remote-host
· unset        optional, running on a code default
```

A placeholder in one of the two **required** variables is a `check` **failure**,
so `dev.sh` will not launch. That matters because both skeleton values pass
`config.Load` — the DSN is non-empty and the secret is 33 characters — so a
bare `cp .env.example .env` would otherwise sail through the gate and fail
later with an opaque DNS error. In an optional variable a placeholder is only a
warning; nothing breaks.

## Step 1 — `DATABASE_URL` (required)

The one real decision. Pick exactly one of the two setups.

**(a) Remote instance** (dev default) — any PostgreSQL 18 host (older majors are untested). `DATABASE_URL`
is the runtime role `insideout_app`. Migrations use `DATABASE_OWNER_URL`
(`insideout_owner`, NOSUPERUSER — never a superuser for DEFINER objects):

```
DATABASE_URL=postgres://insideout_app:<password>@<db-host>:5432/insideout?sslmode=require
DATABASE_OWNER_URL=postgres://insideout_owner:<password>@<db-host>:5432/insideout?sslmode=require
```

**(b) Bundled compose postgres** (self-hosted default) — start it first with
`docker compose up -d postgres`. On a fresh data volume
[`docker/postgres-init/`](../docker/postgres-init) creates `insideout_owner`
and `insideout_app`. Host port `${POSTGRES_PORT:-5442}`. App password must
equal `POSTGRES_APP_PASSWORD`; owner password must equal
`POSTGRES_OWNER_PASSWORD`:

```
DATABASE_URL=postgres://insideout_app:<app password>@localhost:5442/insideout?sslmode=disable
DATABASE_OWNER_URL=postgres://insideout_owner:<owner password>@localhost:5442/insideout?sslmode=disable
```

**Transaction poolers:** if the URL contains the substring `pgbouncer=true`
(PgBouncer/Supavisor transaction mode, e.g. Supabase port 6543), keep it. The
server detects that substring and switches pgx to the simple query protocol
([`server/internal/store/pool.go`](../server/internal/store/pool.go)), because
server-side prepared statements do not survive transaction pooling.

**Multi-tenant caution:** `DATABASE_URL` may point at a shared instance —
migrations and the app stay inside the `insideout` schema and never touch other
tenants' objects ([why](./architecture/database-and-rls.md)).

Per-key detail (value source, tests, rotation, store paths):
[usage/keys/database/database-app-dsn.md](./usage/keys/database/database-app-dsn.md),
[usage/keys/database/database-owner-dsn.md](./usage/keys/database/database-owner-dsn.md),
[usage/keys/database/postgres-app-password.md](./usage/keys/database/postgres-app-password.md),
[usage/keys/database/postgres-owner-password.md](./usage/keys/database/postgres-owner-password.md).

## Step 2 — `INSIDEOUT_JWT_SECRET` (required)

HMAC signing secret for access/refresh JWTs, **minimum 32 characters**;
under that the server refuses to start. `openssl rand -hex 32` yields 64 hex
characters, well clear of the bar — or let `./scripts/env.sh init` generate and
store it for you. Generate a fresh value per environment; never reuse a dev
secret in production. Per-key detail:
[usage/keys/auth/jwt-secret.md](./usage/keys/auth/jwt-secret.md).

## Step 3 — AI provider (a choice, not a gap)

An empty `INSIDEOUT_LLM_API_KEY` **selects** the offline coach. The server logs
`INSIDEOUT_LLM_API_KEY not set — using offline template-reply coach` and runs a
template streamer that only echoes the member's last message (no stages, no
section fills, no tool calls), with no network and no cost. That is why the LLM
lines are commented in the skeleton. For real coaching, set `INSIDEOUT_LLM_API_KEY` (plus
`INSIDEOUT_LLM_BASE_URL` if your provider is not the default). Put any `/v1`
on the base URL yourself. `INSIDEOUT_LLM_MODEL` defaults to
`claude-sonnet-4-20250514`; `INSIDEOUT_LLM_SCHEMA` is `messages` or `responses`.
`INSIDEOUT_LLM_IMAGES` can stay unset; see
[usage/environment.md](./usage/environment.md) before setting it.
Per-key detail:
[usage/keys/llm/llm-api-key.md](./usage/keys/llm/llm-api-key.md),
[usage/keys/llm/llm-base-url.md](./usage/keys/llm/llm-base-url.md),
[usage/keys/llm/llm-model.md](./usage/keys/llm/llm-model.md),
[usage/keys/llm/llm-schema.md](./usage/keys/llm/llm-schema.md),
[usage/keys/llm/ai-max-concurrent.md](./usage/keys/llm/ai-max-concurrent.md),
[usage/keys/llm/ai-queue-wait.md](./usage/keys/llm/ai-queue-wait.md).

## Step 4 — Local-dev toggles

- `INSIDEOUT_COOKIE_SECURE=0` — set this when browsing over plain http, or the
  browser drops the auth cookies. Only the exact value `0` turns it off. See
  [cookie-secure](./usage/keys/app/cookie-secure.md).
- `INSIDEOUT_DEV_CORS=1` — usually unnecessary. Hosted Flutter is
  same-origin via nginx; local Flutter web needs
  `INSIDEOUT_CORS_ORIGINS=localhost`. Only the exact value `1` turns
  permissive CORS on. See [dev-cors](./usage/keys/app/dev-cors.md) and
  [cors-origins](./usage/keys/app/cors-origins.md).
- `INSIDEOUT_MAIL_API_KEY` — leave it empty for **mail dev mode**: the server
  delivers no email, it only logs sign-in links, sign-in codes and
  password-reset mails (`mail dev mode — not sent`), and the sign-in screens
  say so. `scripts/dev.sh` sets `INSIDEOUT_MAIL_DEV_BODY=1` for the server so
  the log line carries the link or code itself. Both rows are in the Go backend
  table of [usage/environment.md](./usage/environment.md#go-backend). Per-key
  detail for the body toggle:
  [usage/keys/mail/mail-dev-body.md](./usage/keys/mail/mail-dev-body.md).
- `INSIDEOUT_ADDR` and the two TTLs rarely need changing. If you do change
  them, follow [addr](./usage/keys/app/addr.md),
  [access-ttl](./usage/keys/app/access-ttl.md), and
  [refresh-ttl](./usage/keys/app/refresh-ttl.md), then run their live probes.

## Step 5 — Only if you run docker compose

Skip for bare `go run` / `dev.sh` use.

- `POSTGRES_APP_PASSWORD` / `POSTGRES_OWNER_PASSWORD` — for setup (b) only,
  and no longer strictly required: compose carries dev-only defaults so
  `docker compose config` also parses for remote-DSN setups that never start
  the bundled service. Whatever you set must match the password embedded in
  `DATABASE_URL` / `DATABASE_OWNER_URL`. The skeleton leaves both commented
  because a flat "required" would cry wolf for everyone on a remote DSN — a
  conditional requirement belongs in the checker, and `check` enforces it
  exactly when the bundled setup is in use. Override both in `.env` for any
  real deployment. See [postgres-app-password](./usage/keys/database/postgres-app-password.md)
  and [postgres-owner-password](./usage/keys/database/postgres-owner-password.md).
- `POSTGRES_SUPERUSER_PASSWORD` — bootstrap only; the app never connects with it.
  See [postgres-superuser-password](./usage/keys/compose/postgres-superuser-password.md).
- `SERVER_PORT` / `POSTGRES_PORT` / `CLIENT_PORT` — host-side mappings. Inside
  the containers the ports are fixed at `8080` / `5432`; Postgres binds to
  `127.0.0.1` on the host. See [server-port](./usage/keys/compose/server-port.md),
  [postgres-port](./usage/keys/compose/postgres-port.md), and
  [client-port](./usage/keys/compose/client-port.md).

Per-key detail:
[usage/keys/database/postgres-app-password.md](./usage/keys/database/postgres-app-password.md),
[usage/keys/database/postgres-owner-password.md](./usage/keys/database/postgres-owner-password.md).

## Seeing and setting everything

```bash
./scripts/env.sh edit          # a short menu: database, AI coach, email, …
./scripts/env.sh edit ai       # straight to one group
./scripts/env.sh edit model    # straight to settings whose name contains "model"
./scripts/env.sh edit --list   # every variable and its state, no terminal needed
```

Pick a group and it asks about each setting in turn, with a short explanation
and the current value. Enter keeps the value, `-` clears it, Ctrl-D goes back.
At a hidden prompt, Esc cancels. Every answer is saved at once, and the menu
then shows anything `env.sh check` objects to. For `INSIDEOUT_JWT_SECRET`,
type `g` to generate one.

Secrets are never printed and are typed as `*`, decided by the variable's
*name*. A secret pasted with more than one line is refused, so its other lines
cannot land in the next setting.

It writes only the root `.env`, creating it from `.env.example` if needed.
Restart the server to use a change. The prompts are tested in a real terminal
session by [`test_env_edit.py`](../scripts/tests/env/test_env_edit.py).

## Propagating to the components

```bash
./scripts/env.sh propagate       # skips server and client (no dotenv files)
```

`propagate` still exists so a future component that owns a `.env.example`
can be generated from the root. Today it prints `skip` for `server` and
`client` and writes nothing. The Go server and Flutter client both take
configuration from the process environment / dart-define, not a nested
dotenv.

## Prove it

All commands from the repo root. The `dev.sh` ones preflight
`./scripts/env.sh check <component>` and export `.env` first.

```bash
./scripts/env.sh check --db                                # + a pg_isready probe
python3 scripts/tests/env/test_env_catalog.py               # catalog: read path
python3 scripts/tests/env/test_env_writes.py                # catalog: write path
./scripts/dev.sh -C server go run ./cmd/insideout migrate   # apply migrations
./scripts/dev.sh -C server go run ./cmd/insideout           # boot: listens on :27180
./scripts/dev.sh -C server go test ./internal/store/... -run TestAuthz -v   # real-DB RLS proof
./server/scripts/smoke.sh                                   # five-surface live smoke
```

`check` proves a variable is *present*; only a real request proves it is
*usable*. Both are needed and neither substitutes — `smoke.sh` is the end-to-end
half.

Fail-fast errors from `config.Load` (the server refuses to start):

| Error | Fix |
|-------|-----|
| `config: DATABASE_URL is required` | Set `DATABASE_URL` (Step 1) and export it via `dev.sh`. |
| `config: INSIDEOUT_JWT_SECRET is required` | Set a non-empty secret (Step 2). |
| `config: INSIDEOUT_JWT_SECRET must be at least 32 characters` | Use a longer secret. |
| `config: invalid INSIDEOUT_ACCESS_TTL "xyz": …` | Use a valid Go duration (`15m`, `720h`) or unset it. Same shape for `INSIDEOUT_REFRESH_TTL`. |

One more refusal comes after the pool opens, not from `config.Load`: `serve`
exits 1 when the `DATABASE_URL` role has `BYPASSRLS` or is a superuser (it
would skip every row-level security policy). Use the `insideout_app` role
there and keep the privileged role in `DATABASE_OWNER_URL`.

See [usage/environment.md § Troubleshooting](./usage/environment.md#troubleshooting)
for the full list.

## Never print a secret

Every read-only mode is designed so its output is safe to paste into an issue:

- `list` — key **names** only
- `redact` — `KEY=<redacted>`
- `check` — a status per key: a secret as `set (N chars)`, a DSN with its
  userinfo blanked
- `edit` — masked by name, and `--list` renders the same masking

The rule is precisely *never print a **secret's** value*, and what counts as a
secret is decided by the variable's **name** (`KEY|SECRET|PASSWORD|TOKEN|…`,
plus `DATABASE_URL` and `INSIDEOUT_LLM_BASE_URL`, which embed or identify a
credential) — the decision has to be made before the value could reach a
widget, so it can never depend on inspecting the value. A name test therefore
always beats a content test: a real password that happens to contain the string
`change_me` is still masked.

Non-secret flags *are* echoed, deliberately: `warn: INSIDEOUT_DEV_CORS — 'yes'
— only exactly '1' enables it` is only actionable because it quotes what you
wrote. When a secret must be shown for orientation, a derived fact stands in
instead: its length, or the DSN with its password replaced. A DSN shape that
cannot be safely reduced — a libpq `host=… password=…` keyword string — is
masked whole rather than guessed at, and `check --db` strips the userinfo
before handing the DSN to `pg_isready`, because argv is not private.

## Hard don'ts

- **Never commit** `.env` (gitignored — check `git status --short` before
  every commit). Only the `.env.example` skeleton is tracked.
- **Never print values** in docs, chat, or issues. Use `env.sh redact`, and mask
  DSNs as `postgres://insideout_app:…@<db-host>:5432/insideout`.
- **Never put an inline `# …` comment after a value** in a skeleton — every
  consumer strips it, so the example value stops matching a live one and the
  set-vs-default signal breaks for that variable.
- Generate a fresh `INSIDEOUT_JWT_SECRET` per environment.
- On shared instances, stay inside the `insideout` schema.
- Keep `POSTGRES_SUPERUSER_PASSWORD` away from the app — it connects only as
  `insideout_app`.

## Related

- [usage/environment.md](./usage/environment.md) — the variable reference:
  meaning, default and consumer of every variable.
- [usage/local-development.md](./usage/local-development.md) — prereqs, running,
  testing.
- [Verifying a tty-only tool](./practices/2026-07-30-verifying-a-tty-only-tool.md)
  — how these guards were tested, and why green unit tests were not enough.
- [Database conventions](./architecture/database-and-rls.md) — `insideout_app`,
  RLS, the shared-instance rule.
