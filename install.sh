#!/usr/bin/env bash
# Build native binaries and make scripts executable (macOS).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
mkdir -p "$ROOT/bin"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing: $1" >&2; exit 1; }; }
need swiftc
need python3
need afplay

echo "whipunish: compiling gesture + overlay…"
swiftc -O -o "$ROOT/bin/whipunish-gesture" "$ROOT/scripts/GestureMain.swift"
swiftc -O -o "$ROOT/bin/whipunish-overlay" "$ROOT/scripts/OverlayMain.swift"

chmod +x "$ROOT"/scripts/*.sh "$ROOT"/bin/*

if [[ ! -f "$ROOT/assets/crack.wav" ]]; then
  echo "whipunish: generating fallback crack.wav (optional: scripts/fetch_whip_sound.sh)"
  python3 "$ROOT/scripts/gen_crack.py"
fi

if [[ ! -f "$ROOT/assets/whip.png" ]]; then
  echo "whipunish: warning — assets/whip.png missing (overlay will run without icon)" >&2
fi

cat <<EOF
whipunish: ready

  1. Copy templates/snap.mdc → your-project/.cursor/rules/snap.mdc
  2. cd your-project && $ROOT/scripts/run-agent.sh
  3. In another terminal: $ROOT/scripts/snap.sh
       LEFT  = SUMMARIZE
       RIGHT = DECIDE

See README.md. Demo playground: demo/
EOF
