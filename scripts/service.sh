#!/usr/bin/env bash
# service.sh — keep InsideOut running on this Mac: it starts when you sign in
# and again after a crash.
#
#   scripts/service.sh install     build the server and the web app, start both;
#                                  run it again to update to the code you have
#   scripts/service.sh status      is each running, and does it answer
#   scripts/service.sh uninstall   stop both and remove them (data and logs stay)
#
# The API is on 27180 and the web app on 27173, for this machine only. The
# server reads this folder's .env through dev.sh, so keep the folder where it is.
# It applies new migrations when it starts: back up first (scripts/backup-db.sh).
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
home="$HOME/Library/Application Support/insideout/service"
logs="$HOME/Library/Logs/insideout"
agents="$HOME/Library/LaunchAgents"
api=com.insideout.api web=com.insideout.web
domain="gui/$(id -u)"

answers() { curl -s -o /dev/null --max-time 3 "$1"; }

# plist LABEL ARG... — write the job; plutil escapes what XML would trip over.
plist() {
  local label=$1 file="$agents/$1.plist" i=0 arg
  shift
  plutil -create xml1 "$file"
  plutil -insert Label -string "$label" "$file"
  plutil -insert ProgramArguments -array "$file"
  for arg in "$@"; do plutil -insert "ProgramArguments.$i" -string "$arg" "$file"; i=$((i + 1)); done
  plutil -insert EnvironmentVariables -dictionary "$file"
  plutil -insert EnvironmentVariables.PATH -string "$PATH" "$file"
  plutil -insert EnvironmentVariables.INSIDEOUT_ADDR -string "127.0.0.1:27180" "$file"
  plutil -insert RunAtLoad -bool true "$file"
  plutil -insert KeepAlive -bool true "$file"
  plutil -insert ThrottleInterval -integer 10 "$file"
  plutil -insert StandardOutPath -string "$logs/$label.log" "$file"
  plutil -insert StandardErrorPath -string "$logs/$label.log" "$file"
}

stop() {
  launchctl bootout "$domain/$1" 2>/dev/null || return 0
  # bootout returns before the job has ended.
  for _ in $(seq 40); do launchctl print "$domain/$1" >/dev/null 2>&1 || return 0; sleep 1; done
}

free() {
  local pid
  pid=$(lsof -tiTCP:"$1" -sTCP:LISTEN || true)
  [ -z "$pid" ] || { echo "service.sh: port $1 is in use by process $pid ($(ps -o comm= -p "$pid")); stop it first" >&2; exit 1; }
}

install() {
  "$repo/scripts/env.sh" check server
  mkdir -p "$home" "$logs" "$agents"
  # Build everything first: a build that fails leaves the running app alone.
  (cd "$repo/server" && go build -o "$home/insideout.new" ./cmd/insideout)
  (cd "$repo/client" && flutter build web --release --no-web-resources-cdn --no-wasm-dry-run \
    --dart-define=API_BASE=http://127.0.0.1:27180/api/v1 --output "$home/web.new")
  stop "$api"; stop "$web"
  free 27180; free 27173
  mv -f "$home/insideout.new" "$home/insideout"
  rm -rf "$home/web"; mv "$home/web.new" "$home/web"
  cp "$repo/scripts/serve_web.py" "$home/serve_web.py"
  plist "$api" /bin/bash "$repo/scripts/dev.sh" -C server "$home/insideout"
  plist "$web" "$(command -v python3)" "$home/serve_web.py" "$home/web" 27173
  launchctl bootstrap "$domain" "$agents/$api.plist"
  launchctl bootstrap "$domain" "$agents/$web.plist"
  for _ in $(seq 40); do answers http://127.0.0.1:27180/healthz && answers http://127.0.0.1:27173/ && break; sleep 1; done
  status
}

status() {
  local bad=0
  answers http://127.0.0.1:27180/healthz && echo "api: http://127.0.0.1:27180 answers" || { echo "api: no answer; see $logs/$api.log"; bad=1; }
  answers http://127.0.0.1:27173/ && echo "web: http://127.0.0.1:27173 answers" || { echo "web: no answer; see $logs/$web.log"; bad=1; }
  for job in "$api" "$web"; do
    launchctl print "$domain/$job" >/dev/null 2>&1 && echo "$job starts when you sign in" || { echo "$job is not installed"; bad=1; }
  done
  return $bad
}

[ "$(uname)" = Darwin ] || { echo "service.sh: macOS only" >&2; exit 2; }
case "${1:-}" in
  install) install ;;
  status) status ;;
  uninstall)
    stop "$api"; stop "$web"
    rm -f "$agents/$api.plist" "$agents/$web.plist"
    rm -rf "$home"
    echo "removed; logs stay in $logs" ;;
  *) sed -n "2,12p" "$0" | sed 's/^# \{0,1\}//' >&2; exit 2 ;;
esac
