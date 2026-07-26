# whipunish

**macOS.** Directional whip gestures for [Cursor](https://cursor.com) Agent CLI sessions.

Cut overthinking without leaving the keyboard flow: a hard horizontal flick interrupts the agent with a clear intent.

| Flick | Mode | Effect |
|-------|------|--------|
| **← Left** | `SUMMARIZE` | Stop elaborating → short status → one atomic next step |
| **→ Right** | `DECIDE` | Stop planning → ask **one** sharp question |

Includes a short visual crack (slash + whip icon) and sound. Requires Cursor Agent CLI (`agent`).

## Demo

Left flick → **SUMMARIZE**. Right flick → **DECIDE**.

[![whipunish usage demo](demo/media/poster.jpg)](demo/media/usage.mp4)

[▶ Watch demo (mp4)](demo/media/usage.mp4)

## Requirements

- macOS
- Xcode Command Line Tools (`swiftc`)
- Python 3
- [Cursor Agent CLI](https://cursor.com/docs) on `PATH` as `agent`

## Install

```bash
git clone <repo-url> whipunish
cd whipunish
./install.sh
```

Install the Cursor rule into **each project** you use with whipunish:

```bash
mkdir -p your-project/.cursor/rules
cp templates/snap.mdc your-project/.cursor/rules/snap.mdc
```

## Usage

**One terminal** — start Agent (also starts the gesture watcher):

```bash
cd /path/to/your-project
/path/to/whipunish/scripts/run-agent.sh
```

Then flick anytime:

| Flick | Mode |
|-------|------|
| **← Left** | `SUMMARIZE` |
| **→ Right** | `DECIDE` |

Watcher keeps running until you Ctrl+C the agent. Diagonals are ignored; short cooldown between hits.

Or run the watcher alone (agent already up via `run-agent`):

```bash
/path/to/whipunish/scripts/snap.sh          # continuous (default)
/path/to/whipunish/scripts/snap.sh --once   # single flick then exit
```

```bash
./scripts/snap.sh --theater-only
./scripts/snap.sh --once --no-gesture --mode summarize
```

### Optional status line

In `~/.cursor/cli-config.json`:

```json
{
  "statusLine": {
    "type": "command",
    "command": "/absolute/path/to/whipunish/scripts/statusline.sh"
  }
}
```

## How it works

1. **Watcher** (`whipunish-gesture --watch`) listens for repeated left/right flicks.
2. **Theater** shows the slash + whip asset + `SUMMARIZE` / `DECIDE` label.
3. **Inject** sends `SNAP SUMMARIZE…` or `SNAP DECIDE…` into the live Agent session via a PTY bridge.
4. **Rule** (`templates/snap.mdc`) tells the model how to respond.

`run-agent.sh` starts the watcher automatically alongside the agent.

> Ideal long-term: a first-party Cursor “boundary interrupt”. Today’s inject stops generation and submits a SNAP message — useful, not perfect.

## Layout

```
whipunish/
  scripts/          # run-agent, snap, gesture, overlay, PTY bridge
  payloads/         # summarize.txt, decide.txt
  templates/        # snap.mdc for your repos
  assets/           # whip.png, crack.wav
  bin/              # built natives (install.sh)
  demo/             # optional playground & bait (not required for daily use)
```

## Sound credit

Default crack sample can be regenerated with `scripts/gen_crack.py`, or fetched from
[SV DATA — whip / lash SFX](https://www.youtube.com/watch?v=y2fsQ6-VyDc) via `scripts/fetch_whip_sound.sh`.

## License

MIT — see [LICENSE](LICENSE).
