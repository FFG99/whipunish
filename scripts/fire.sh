#!/usr/bin/env bash
# Fire one snap from an already-captured path JSON (or --mode without path).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
STATE="$ROOT/state"
ASSETS="$ROOT/assets"
SCRIPTS="$ROOT/scripts"

THEATER=1
INJECT=1
SOUND=1
FOCUS_PASTE=0
MODE=""
PATH_JSON=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --path) shift; PATH_JSON="${1:?}" ;;
    --mode) shift; MODE="${1:?}" ;;
    --theater-only) INJECT=0 ;;
    --inject-only) THEATER=0 ;;
    --no-sound) SOUND=0 ;;
    --focus-paste) FOCUS_PASTE=1 ;;
    -h|--help)
      echo "Usage: fire.sh --path flick.json | --mode summarize|decide [options]"
      exit 0
      ;;
    *) echo "Unknown: $1" >&2; exit 2 ;;
  esac
  shift
done

mkdir -p "$STATE" "$ASSETS"

if [[ ! -f "$ASSETS/crack.wav" ]]; then
  python3 "$SCRIPTS/gen_crack.py" 2>/dev/null || true
fi

if [[ -n "$PATH_JSON" && -f "$PATH_JSON" ]]; then
  # Watcher already writes to state/last-path.json — don't cp onto itself (set -e).
  DEST="$STATE/last-path.json"
  if [[ ! "$PATH_JSON" -ef "$DEST" ]]; then
    cp "$PATH_JSON" "$DEST"
  fi
  if [[ -z "$MODE" ]]; then
    MODE="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("mode",""))' "$PATH_JSON")"
  fi
fi

if [[ "$MODE" != "summarize" && "$MODE" != "decide" ]]; then
  echo "whipunish: fire needs summarize|decide (got '${MODE:-empty}')" >&2
  exit 1
fi

COUNT=$(( $(cat "$STATE/count" 2>/dev/null || echo 0) + 1 ))
echo "$COUNT" > "$STATE/count"
printf '%s\tsnap\t%s\t%s\n' "$(date -u +"%Y-%m-%dT%H:%M:%SZ")" "$COUNT" "$MODE" >> "$STATE/history.log"
echo "$MODE" > "$STATE/last-mode"

PAYLOAD_SRC="$ROOT/payloads/${MODE}.txt"
LAST="$ROOT/payloads/.last-snap.txt"
sed "s/{{COUNT}}/${COUNT}/g" "$PAYLOAD_SRC" | tr -d '\r\n' > "$LAST"
printf '\n' >> "$LAST"

MODE_UP="$(printf '%s' "$MODE" | tr '[:lower:]' '[:upper:]')"
echo "whipunish ${MODE_UP} ×${COUNT}" >&2

OVERLAY_ARGS=(--mode "$MODE")
if [[ -n "$PATH_JSON" && -f "$PATH_JSON" ]]; then
  OVERLAY_ARGS+=(--path "$PATH_JSON")
fi

if [[ "$INJECT" -eq 1 ]]; then
  if [[ "$FOCUS_PASTE" -eq 1 ]]; then
    osascript "$SCRIPTS/interrupt.applescript" "$LAST" || true
  else
    METHOD="$(cat "$STATE/inject.method" 2>/dev/null || echo missing)"
    if [[ "$METHOD" != "pty" ]]; then
      echo "whipunish: no agent bridge — theater only this hit" >&2
      INJECT=0
    elif [[ -f "$STATE/inject.busy" ]]; then
      echo "whipunish: previous SNAP still settling — theater only" >&2
      INJECT=0
    else
      set +e
      bash "$SCRIPTS/inject.sh" "$LAST"
      IRC=$?
      set -e
      if [[ "$IRC" -eq 3 ]]; then
        echo "whipunish: previous SNAP still settling — theater only" >&2
      elif [[ "$IRC" -ne 0 ]]; then
        echo "whipunish: inject failed" >&2
      fi
    fi
  fi
fi

if [[ "$THEATER" -eq 1 ]]; then
  if [[ "$SOUND" -eq 1 ]]; then
    afplay "$ASSETS/crack.wav" >/dev/null 2>&1 &
  fi
  bash "$SCRIPTS/overlay.sh" "${OVERLAY_ARGS[@]}" || echo "whipunish: overlay skipped" >&2
fi

wait 2>/dev/null || true
echo "$MODE $COUNT"
