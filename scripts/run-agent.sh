#!/usr/bin/env bash
# Start Cursor Agent + continuous whip watcher (macOS).
set -euo pipefail

HARNESS="$(cd "$(dirname "$0")/.." && pwd)"
STATE="$HARNESS/state"
mkdir -p "$STATE"
rm -f "$STATE/tmux.session"

WORKSPACE="${WHIPUNISH_WORKSPACE:-$PWD}"
WORKSPACE="$(cd "$WORKSPACE" && pwd)"

if [[ ! -d "$WORKSPACE" ]]; then
  echo "whipunish: workspace missing: $WORKSPACE" >&2
  exit 1
fi

if [[ "$WORKSPACE" == "$HARNESS" ]]; then
  DEMO_WS="$HARNESS/demo/playground/spaghetti-ledger"
  if [[ -d "$DEMO_WS" ]]; then
    echo "whipunish: launched from harness root — using demo playground" >&2
    WORKSPACE="$DEMO_WS"
  fi
fi

if [[ ! -f "$WORKSPACE/.cursor/rules/snap.mdc" && ! -f "$WORKSPACE/.cursor/rules/whipunish-snap.mdc" ]]; then
  echo "whipunish: tip — copy templates/snap.mdc into $WORKSPACE/.cursor/rules/" >&2
fi

printf '%s\n' "$WORKSPACE" > "$STATE/workspace"
export WHIPUNISH_WORKSPACE="$WORKSPACE"
export WHIPUNISH_HOME="$HARNESS"

# Start gesture watcher in background (repeat flicks).
WATCH_LOG="$STATE/watcher.log"
if [[ -f "$STATE/watcher.pid" ]] && kill -0 "$(tr -d '[:space:]' < "$STATE/watcher.pid")" 2>/dev/null; then
  echo "whipunish: watcher already running (pid $(cat "$STATE/watcher.pid"))" >&2
else
  nohup bash "$HARNESS/scripts/watch.sh" >"$WATCH_LOG" 2>&1 &
  echo $! > "$STATE/watcher.launcher.pid"
  sleep 0.3
  echo "whipunish: watcher started — LEFT=summarize  RIGHT=decide" >&2
  echo "         log: $WATCH_LOG" >&2
fi

cleanup() {
  if [[ -f "$STATE/watcher.pid" ]]; then
    WPID="$(tr -d '[:space:]' < "$STATE/watcher.pid")"
    kill "$WPID" 2>/dev/null || true
  fi
  if [[ -f "$STATE/watcher.launcher.pid" ]]; then
    kill "$(tr -d '[:space:]' < "$STATE/watcher.launcher.pid")" 2>/dev/null || true
  fi
  rm -f "$STATE/watcher.pid" "$STATE/watcher.launcher.pid"
}
trap cleanup EXIT INT TERM

echo "whipunish: workspace → $WORKSPACE" >&2
echo "         flick anytime; Ctrl+C stops generation, twice exits (+ watcher)" >&2

# Run bridge in foreground; trap cleans watcher.
python3 "$HARNESS/scripts/pty_bridge.py" "$@"
EXIT=$?
cleanup
trap - EXIT INT TERM
exit "$EXIT"
