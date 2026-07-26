#!/usr/bin/env bash
# whipunish snap (macOS)
#   Default: start continuous watcher (repeat flicks).
#   --once: capture a single flick then exit (old behavior).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPTS="$ROOT/scripts"

MODE_ONCE=0
PASSTHRU=()

usage() {
  cat <<'EOF'
Usage: snap.sh [options]

  Default starts a continuous watcher (Ctrl+C to stop):
    LEFT  → SUMMARIZE
    RIGHT → DECIDE

  --once                 One flick then exit
  --theater-only         Skip agent inject
  --inject-only          Skip theater/sound
  --no-sound
  --no-gesture           With --once: require --mode
  --mode summarize|decide
  --timeout SECS         Only for --once (default 6)
  --cooldown SECS        Watcher cooldown (default 1.4)
  --focus-paste          Legacy Accessibility paste
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --once) MODE_ONCE=1 ;;
    --theater-only|--inject-only|--no-sound|--no-gesture|--focus-paste)
      PASSTHRU+=("$1")
      ;;
    --mode|--timeout|--cooldown)
      PASSTHRU+=("$1")
      shift
      PASSTHRU+=("${1:?}")
      ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown flag: $1" >&2; usage; exit 2 ;;
  esac
  shift
done

chmod +x "$SCRIPTS"/watch.sh "$SCRIPTS"/fire.sh "$SCRIPTS"/gesture.sh 2>/dev/null || true

if [[ "$MODE_ONCE" -eq 1 ]]; then
  # One-shot path (kept for scripts / CI)
  exec bash "$SCRIPTS/snap-once.sh" ${PASSTHRU[@]+"${PASSTHRU[@]}"}
fi

# Continuous watcher is the product default
exec bash "$SCRIPTS/watch.sh" ${PASSTHRU[@]+"${PASSTHRU[@]}"}
