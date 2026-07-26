# Demo

Optional playground for trying whipunish without a real repo.  
**Daily use:** see the root [README](../README.md).

## Usage video

Put a short screen recording here:

```text
demo/media/usage.mp4
```

Suggested specs: **15–30s**, ~1280px wide, **&lt;15MB** (GitHub-friendly).  
Show: Agent spiraling → hard **left** flick (`SUMMARIZE`) or **right** (`DECIDE`) → overlay + agent reply.

Record with macOS Screenshot toolbar (`⌘⇧5`) → “Record selected portion”.

The root README embeds this file:

```html
<video src="demo/media/usage.mp4" controls width="720"></video>
```

After the first GitHub push you can also upload the clip to a release/issue and paste the CDN URL into the README for more reliable playback.

## Playground

`playground/spaghetti-ledger` — small messy Node billing toy.

```bash
# from whipunish root
./install.sh
cp templates/snap.mdc demo/playground/spaghetti-ledger/.cursor/rules/snap.mdc

WHIPUNISH_WORKSPACE="$PWD/demo/playground/spaghetti-ledger" ./scripts/run-agent.sh
```

Another terminal:

```bash
./scripts/snap.sh
```

Paste from `bait/overthink.md` first if you want a long spiral.

## Files

| Path | Purpose |
|------|---------|
| `media/usage.mp4` | Usage video (you add this) |
| `bait/overthink.md` | Human-only paste prompt |
| `playground/spaghetti-ledger/` | Disposable app |
| `SHOTLIST.md` | Recording checklist |
| `legacy/` | Old inject experiments |
