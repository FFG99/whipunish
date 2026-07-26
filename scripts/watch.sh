#!/usr/bin/env bash
# Continuous flick watcher (macOS). LEFT=summarize RIGHT=decide.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
STATE="$ROOT/state"
BIN="$ROOT/bin/whipunish-gesture"
SRC="$ROOT/scripts/GestureMain.swift"
PATH_JSON="$STATE/last-path.json"
FIRE="$ROOT/scripts/fire.sh"
COOLDOWN=3.5

FIRE_FLAGS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --theater-only) FIRE_FLAGS+=(--theater-only) ;;
    --inject-only) FIRE_FLAGS+=(--inject-only) ;;
    --no-sound) FIRE_FLAGS+=(--no-sound) ;;
    --cooldown) shift; COOLDOWN="${1:?}" ;;
    --once|--no-gesture|--mode|--timeout|--focus-paste)
      echo "whipunish: flag '$1' is for snap.sh --once, not watch" >&2
      exit 2
      ;;
    -h|--help)
      cat <<'EOF'
Usage: watch.sh [--theater-only] [--inject-only] [--no-sound] [--cooldown SECS]
  Watches forever. LEFT=SUMMARIZE  RIGHT=DECIDE
EOF
      exit 0
      ;;
    *) echo "Unknown: $1" >&2; exit 2 ;;
  esac
  shift
done

mkdir -p "$STATE" "$ROOT/bin"
chmod +x "$FIRE"

if [[ ! -x "$BIN" || "$SRC" -nt "$BIN" ]]; then
  echo "whipunish: building gesture…" >&2
  swiftc -O -o "$BIN" "$SRC"
fi

ON_SNAP="$STATE/on-snap.sh"
{
  echo '#!/bin/bash'
  echo -n "exec \"$FIRE\""
  if [[ ${#FIRE_FLAGS[@]} -gt 0 ]]; then
    printf ' %q' "${FIRE_FLAGS[@]}"
  fi
  echo ' "$@"'
} > "$ON_SNAP"
chmod +x "$ON_SNAP"

echo "whipunish: watching — LEFT=summarize  RIGHT=decide  (Ctrl+C to stop)" >&2
echo "$$" > "$STATE/watcher.pid"

exec "$BIN" --watch --out "$PATH_JSON" --on-snap "$ON_SNAP" --cooldown "$COOLDOWN"
