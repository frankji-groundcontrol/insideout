# 2026-12-24 — `env.sh edit` asks questions instead of showing a full-screen list

**Scope:** `scripts/env_tui.py`, `scripts/env.sh`, comments in `.env.example`,
their tests and docs. No server or client code.

## Why

The owner found `./scripts/env.sh edit` very hard to use. It was a flat list of
every variable, `/` did not search, help was cut to one line, and rows moved
after each save.

## What changed

- A short menu of seven groups. Picking one asks its settings in order, with
  help, the current value and an immediate save.
- `env.sh edit ai` or `env.sh edit model` goes straight to a group or setting.
- Hidden prompts show `*`. A multi-line paste into one is refused, and a value
  longer than 1024 bytes is kept whole on macOS.
- `g` generates `INSIDEOUT_JWT_SECRET`. A missing `.env` starts from
  `.env.example`.
- `env.sh check` now fails on an `INSIDEOUT_LLM_SCHEMA` the server would refuse,
  and warns when the AI base URL lacks `http(s)://`.
- `.env.example` explains the four AI settings and `DATABASE_URL` in one line each.
- `edit --list` is unchanged. The curses screen and its "propagate?" question,
  which did nothing today, are gone.

## Verification

`scripts/tests/env/test_env_edit.py` drives the real command on a pty against a
throwaway file, on macOS with Python 3.14 and 3.9. It is wired into CI, which is
disabled in this repository today, so it has not run on Linux.
