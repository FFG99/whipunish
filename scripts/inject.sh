#!/usr/bin/env bash
# Ask the PTY bridge to inject Esc + SNAP into the live agent.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
STATE="$ROOT/state"
PAYLOAD_FILE="${1:?payload file}"
PENDING="$STATE/pending-inject.txt"
BUSY="$STATE/inject.busy"
METHOD_FILE="$STATE/inject.method"
PID_FILE="$STATE/bridge.pid"

METHOD="$(cat "$METHOD_FILE" 2>/dev/null || echo missing)"
if [[ "$METHOD" != "pty" ]]; then
  cat >&2 <<EOF
whipunish: agent bridge not running (method=${METHOD}).
         In a Terminal tab:
           ${ROOT}/scripts/run-agent.sh
EOF
  exit 1
fi

if [[ -f "$PID_FILE" ]]; then
  BPID="$(tr -d '[:space:]' < "$PID_FILE")"
  if ! kill -0 "$BPID" 2>/dev/null; then
    echo "whipunish: bridge pid ${BPID} is dead — re-run ./scripts/run-agent.sh" >&2
    exit 1
  fi
fi

# Do NOT queue behind an in-flight SNAP — that Esc's the agent mid-reply.
if [[ -f "$BUSY" ]]; then
  echo "whipunish: bridge cooling — skip inject (theater only)" >&2
  exit 3
fi

PAYLOAD="$(grep -m1 -v '^[[:space:]]*$' "$PAYLOAD_FILE" | tr -d '\r')"
if [[ -z "$PAYLOAD" ]]; then
  echo "whipunish: empty payload" >&2
  exit 1
fi

TMP="$STATE/.pending-inject.tmp"
printf '%s\n' "$PAYLOAD" > "$TMP"
mv "$TMP" "$PENDING"

echo "whipunish: queued PTY inject" >&2

for _ in $(seq 1 30); do
  if [[ ! -f "$PENDING" ]]; then
    echo "whipunish: injected OK" >&2
    exit 0
  fi
  sleep 0.1
done

echo "whipunish: inject not consumed — is run-agent.sh still in the foreground?" >&2
exit 1
