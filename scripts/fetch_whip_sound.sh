#!/usr/bin/env bash
# Fetch whip crack SFX from the reference YouTube clip and trim assets/crack.wav
# Source: https://www.youtube.com/watch?v=y2fsQ6-VyDc (SV DATA)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RAW="$ROOT/assets/raw"
OUT="$ROOT/assets/crack.wav"
URL="https://www.youtube.com/watch?v=y2fsQ6-VyDc"

export PATH="/Users/apanyushev/Library/Python/3.9/bin:/opt/homebrew/bin:$PATH"
mkdir -p "$RAW"

if ! command -v yt-dlp >/dev/null || ! command -v ffmpeg >/dev/null; then
  echo "Need yt-dlp and ffmpeg on PATH" >&2
  exit 1
fi

cd "$RAW"
if [[ ! -f whip_src.mp4 && ! -f whip_full.wav ]]; then
  yt-dlp --extractor-args "youtube:player_client=android,web" -f "bestaudio/best" -o "whip_src.%(ext)s" "$URL"
fi
if [[ ! -f whip_full.wav ]]; then
  SRC=$(ls whip_src.* | head -1)
  ffmpeg -y -i "$SRC" -vn -ac 1 -ar 44100 whip_full.wav
fi

# Sharpest crack in the reference video (~12.78s) — short punch, not a muddy whoosh
ffmpeg -y -i whip_full.wav -ss 12.68 -t 0.34 \
  -af "highpass=f=180,acompressor=threshold=-20dB:ratio=6:attack=3:release=40,loudnorm=I=-12:TP=-1.0:LRA=6,aformat=sample_rates=44100" \
  "$OUT"
echo "wrote $OUT"
echo "preview: afplay \"$OUT\""
