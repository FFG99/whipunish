#!/usr/bin/env bash
# Build + run native overlay. Optional: --path flick.json
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BIN="$ROOT/bin/whipunish-overlay"
SRC="$ROOT/scripts/OverlayMain.swift"

mkdir -p "$ROOT/bin"

if [[ ! -x "$BIN" || "$SRC" -nt "$BIN" ]]; then
  echo "whipunish: building overlay…" >&2
  swiftc -O -o "$BIN" "$SRC"
fi

"$BIN" --image "$ROOT/assets/whip.png" "$@" &
pid=$!
(
  sleep 1.25
  if kill -0 "$pid" 2>/dev/null; then
    kill "$pid" 2>/dev/null || true
  fi
) &
wait "$pid" 2>/dev/null || true
