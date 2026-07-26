#!/usr/bin/env bash
# Build + wait for one mouse flick → write JSON path.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BIN="$ROOT/bin/whipunish-gesture"
SRC="$ROOT/scripts/GestureMain.swift"

mkdir -p "$ROOT/bin"

if [[ ! -x "$BIN" || "$SRC" -nt "$BIN" ]]; then
  echo "whipunish: building gesture…" >&2
  swiftc -O -o "$BIN" "$SRC"
fi

exec "$BIN" "$@"
