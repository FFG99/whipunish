#!/usr/bin/env bash
# Optional Cursor CLI status line — whipunish snap count + last mode.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
COUNT="$(cat "$ROOT/state/count" 2>/dev/null || echo 0)"
MODE="$(cat "$ROOT/state/last-mode" 2>/dev/null || true)"

cat >/dev/null || true

if [[ "$COUNT" -gt 0 ]]; then
  if [[ -n "$MODE" ]]; then
    printf 'whipunish %s×%s' "$(printf '%s' "$MODE" | tr '[:lower:]' '[:upper:]')" "$COUNT"
  else
    printf 'whipunish SNAP×%s' "$COUNT"
  fi
else
  printf 'whipunish L=sum R=dec'
fi
