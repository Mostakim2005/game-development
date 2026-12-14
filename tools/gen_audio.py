"""Generate original placeholder SFX for Arena Tag, using only the Python standard library.

No samples, no downloaded audio: every sound is synthesised here, so the output is
unambiguously ours and safe to commit. Replace any file in audio/ with a real recording
or a CC0 pack later; the filenames are the contract.

Run:  python tools/gen_audio.py
"""

from __future__ import annotations

import math
import os
import random
import struct
import wave

RATE = 44100
OUT_DIR = "audio"


def lowpass(samples: list[float], cutoff: float) -> list[float]:
    alpha = math.exp(-2.0 * math.pi * cutoff / RATE)
    out: list[float] = []
    y = 0.0
    for sample in samples:
        y = (1.0 - alpha) * sample + alpha * y
        out.append(y)
    return out


def write(name: str, samples: list[float]) -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    peak = max(1e-9, max(abs(s) for s in samples))
    gain = 0.92 / peak
    frames = bytearray()
    for sample in samples:
        value = max(-1.0, min(1.0, sample * gain))
        frames += struct.pack("<h", int(value * 32767))
    path = os.path.join(OUT_DIR, name)
    with wave.open(path, "wb") as handle:
        handle.setnchannels(1)
        handle.setsampwidth(2)
        handle.setframerate(RATE)
        handle.writeframes(bytes(frames))
    print(f"  {name:18s} {len(samples) / RATE:5.2f}s {len(frames) // 1024:4d} KiB")


def tag_shot() -> list[float]:
    """Pistol-ish tag: noise crack, pitched body, low thump. Short so rapid fire stays clean."""
    random.seed(7)
    length = int(0.24 * RATE)
    out: list[float] = []
    phase_body = 0.0
    phase_thump = 0.0
    for index in range(length):
        t = index / RATE
        noise = random.uniform(-1.0, 1.0)
        crack = noise * math.exp(-t * 95.0)

        body_freq = 55.0 + 95.0 * math.exp(-t * 28.0)
        phase_body += 2.0 * math.pi * body_freq / RATE
        body = math.sin(phase_body) * math.exp(-t * 24.0)

        phase_thump += 2.0 * math.pi * 58.0 / RATE
        thump = math.sin(phase_thump) * math.exp(-t * 15.0)

        out.append(crack * 0.8 + body * 0.65 + thump * 0.45)
    return lowpass(out, 6500.0)


def tag_hit() -> list[float]:
    """Confirm tone: two detuned partials with a fast decay. Reads as 'that connected'."""
    length = int(0.11 * RATE)
    out: list[float] = []
    phase_high = 0.0
    phase_low = 0.0
    for index in range(length):
        t = index / RATE
        phase_high += 2.0 * math.pi * (2150.0 * math.exp(-t * 5.0)) / RATE
        phase_low += 2.0 * math.pi * (1420.0 * math.exp(-t * 3.0)) / RATE
        env = math.exp(-t * 42.0)
        out.append((math.sin(phase_low) * 0.8 + math.sin(phase_high) * 0.35) * env)
    return out


def enemy_down() -> list[float]:
    """Deflating growl: falling stack of harmonics, slower decay."""
    length = int(0.72 * RATE)
    out: list[float] = []
    phase = 0.0
    for index in range(length):
        t = index / RATE
        freq = 55.0 + 180.0 * math.exp(-t * 2.2)
        phase += 2.0 * math.pi * freq / RATE
        tone = (
            math.sin(phase) * 0.6
            + math.sin(phase * 2.0) * 0.22
            + math.sin(phase * 3.0) * 0.1
        )
        env = math.exp(-t * 4.2) * min(1.0, t * 40.0)
        out.append(tone * env)
    return lowpass(out, 2400.0)


def footstep() -> list[float]:
    """Scuff: filtered noise click. Played quiet and slightly pitch-randomised."""
    random.seed(3)
    length = int(0.09 * RATE)
    out = [
        random.uniform(-1.0, 1.0) * math.exp(-(index / RATE) * 72.0)
        for index in range(length)
    ]
    return lowpass(out, 950.0)


def take_hit() -> list[float]:
    """Player damage: low body hit plus a short noise smear."""
    random.seed(11)
    length = int(0.3 * RATE)
    out: list[float] = []
    phase = 0.0
    for index in range(length):
        t = index / RATE
        freq = 45.0 + 110.0 * math.exp(-t * 8.0)
        phase += 2.0 * math.pi * freq / RATE
        body = math.sin(phase) * 0.7
        smear = random.uniform(-1.0, 1.0) * 0.25 * math.exp(-t * 18.0)
        out.append((body + smear) * math.exp(-t * 7.0))
    return lowpass(out, 1800.0)


def main() -> None:
    print("generating original sfx")
    write("tag_shot.wav", tag_shot())
    write("tag_hit.wav", tag_hit())
    write("enemy_down.wav", enemy_down())
    write("footstep.wav", footstep())
    write("player_hurt.wav", take_hit())
    print("done")


if __name__ == "__main__":
    main()
