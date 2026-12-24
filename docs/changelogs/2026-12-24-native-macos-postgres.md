# 2026-12-24 — Native macOS PostgreSQL setup, uncommon local ports, and the Flutter 3.44 lockfile restored

## What changed

- [Local development](../usage/local-development.md#database-setup) documents a
  third database setup: PostgreSQL 18 from Homebrew, with no containers. It
  reuses `docker/postgres-init/001-create-app-role.sh` unchanged.
- The app uses uncommon ports on a developer's machine: server 27180, web client
  27173. `scripts/dev.sh`, the server that `insideout setup --local` starts and
  compose's host ports (`SERVER_PORT`, `CLIENT_PORT`) all default to them, and so
  do `INSIDEOUT_PUBLIC_URL`, the client's fallback API address, the setup messages
  and the docs. Ports inside the containers, Railway, and the bare binary's
  listen default are unchanged.
- `client/pubspec.lock` resolves under the pinned Flutter 3.44 again. Commit
  `d85d0ff5` had moved it to Dart 3.13, so `flutter pub get --enforce-lockfile`
  failed under 3.44, and `client/Dockerfile` runs that same command. `intl`,
  `matcher`, `meta`, `test_api`, `vector_math` and `web` (1.1.2 to 1.1.1) move
  back. The cause is the one in the
  [toolchain drift lesson](../learning/2026-10-09-lockfile-diff-in-sdk-pins-is-toolchain-drift.md).

## Verification

On macOS (arm64), PostgreSQL 18.7, Go 1.26.11 and Flutter 3.44.8:

- `go build`, `go vet` and `go test ./...` against a separate migrated
  database: no failures.
- `flutter pub get --enforce-lockfile`, `flutter analyze --no-fatal-infos` and
  `flutter test`: pass.
- `migrate`, `seed`, then the demo login over the API and in the web client.

The client Docker image was not built.

## Operator action

- Railway: none.
- Compose self-hosts: the published ports are now 27180 and 27173. Point your
  reverse proxy at them, or set `SERVER_PORT` and `CLIENT_PORT`. Set
  `INSIDEOUT_PUBLIC_URL` to the origin your users open, if it is not set already.
- Development machines: change saved local API addresses (`INSIDEOUT_API`, MCP
  entries) to `http://127.0.0.1:27180/api/v1`.
