#!/usr/bin/env python3
"""Fallback synthetic whip crack — prefer ./scripts/fetch_whip_sound.sh (YouTube SFX)."""

from __future__ import annotations

import math
import random
import struct
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets" / "crack.wav"
RATE = 44100
DUR = 0.42
RNG = random.Random(7)


def whoosh(t: float) -> float:
    if t > 0.20:
        return 0.0
    env = math.sin((t / 0.20) * math.pi) ** 1.2
    n = RNG.uniform(-1, 1)
    tone = math.sin(2 * math.pi * (180 + t * 900) * t)
    return env * (n * 0.35 + tone * 0.2)


def crack(t: float) -> float:
    center = 0.195
    dt = t - center
    if dt < -0.004 or dt > 0.08:
        return 0.0
    spike = math.exp(-((dt) / 0.00055) ** 2)
    tail = max(0.0, math.exp(-dt * 55.0)) * RNG.uniform(-1, 1) if dt > 0 else 0.0
    hiss = math.sin(2 * math.pi * 6200 * t) * math.exp(-abs(dt) * 90) * 0.4
    return spike * 1.15 + tail * 0.55 + hiss


def sample(t: float) -> float:
    return max(-1.0, min(1.0, whoosh(t) * 0.55 + crack(t)))


def main() -> None:
    OUT.parent.mkdir(parents=True, exist_ok=True)
    n = int(RATE * DUR)
    with wave.open(str(OUT), "w") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        frames = bytearray()
        for i in range(n):
            frames += struct.pack("<h", int(sample(i / RATE) * 30000))
        w.writeframes(frames)
    print(f"wrote fallback {OUT} — run scripts/fetch_whip_sound.sh for the real SFX")


if __name__ == "__main__":
    main()
