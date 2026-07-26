#!/usr/bin/env bash
# One-shot snap: wait for a single flick (or --no-gesture --mode), fire, exit.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
STATE="$ROOT/state"
SCRIPTS="$ROOT/scripts"
PATH_JSON="$STATE/last-path.json"

THEATER=1
INJECT=1
SOUND=1
FOCUS_PASTE=0
GESTURE=1
GESTURE_TIMEOUT=6
MODE=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --theater-only) INJECT=0 ;;
    --inject-only) THEATER=0 ;;
    --no-sound) SOUND=0 ;;
    --no-gesture) GESTURE=0 ;;
    --mode) shift; MODE="${1:?}" ;;
    --timeout) shift; GESTURE_TIMEOUT="${1:?}" ;;
    --cooldown) shift ;; # ignored in once mode
    --focus-paste) FOCUS_PASTE=1 ;;
    *) echo "Unknown: $1" >&2; exit 2 ;;
  esac
  shift
done

FIRE_FLAGS=()
[[ "$INJECT" -eq 0 ]] && FIRE_FLAGS+=(--theater-only)
[[ "$THEATER" -eq 0 ]] && FIRE_FLAGS+=(--inject-only)
[[ "$SOUND" -eq 0 ]] && FIRE_FLAGS+=(--no-sound)
[[ "$FOCUS_PASTE" -eq 1 ]] && FIRE_FLAGS+=(--focus-paste)

if [[ "$GESTURE" -eq 1 ]]; then
  if ! bash "$SCRIPTS/gesture.sh" --out "$PATH_JSON" --timeout "$GESTURE_TIMEOUT"; then
    echo "whipunish: no flick captured" >&2
    exit 1
  fi
  if [[ ${#FIRE_FLAGS[@]} -gt 0 ]]; then
    exec bash "$SCRIPTS/fire.sh" --path "$PATH_JSON" "${FIRE_FLAGS[@]}"
  else
    exec bash "$SCRIPTS/fire.sh" --path "$PATH_JSON"
  fi
fi

if [[ "$MODE" != "summarize" && "$MODE" != "decide" ]]; then
  echo "whipunish: --no-gesture requires --mode summarize|decide" >&2
  exit 2
fi
if [[ ${#FIRE_FLAGS[@]} -gt 0 ]]; then
  exec bash "$SCRIPTS/fire.sh" --mode "$MODE" "${FIRE_FLAGS[@]}"
else
  exec bash "$SCRIPTS/fire.sh" --mode "$MODE"
fi
