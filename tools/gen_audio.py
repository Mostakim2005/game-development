"""Generate original placeholder SFX for Arena Tag, using only the Python standard library.

No samples, no downloads: every sound is synthesised here. The two enemy vocalisations use
formant synthesis — a glottal pulse train pushed through three resonators — which is the
cheapest way to get a voice-like "ugh" without a recording.

Run:  python tools/gen_audio.py
Then: godot --headless --path . --import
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


def resonator(samples: list[float], center: float, q: float) -> list[float]:
    """Two-pole bandpass (transposed direct form II), the formant filter."""
    w0 = 2.0 * math.pi * center / RATE
    alpha = math.sin(w0) / (2.0 * q)
    b0, b1, b2 = alpha, 0.0, -alpha
    a0, a1, a2 = 1.0 + alpha, -2.0 * math.cos(w0), 1.0 - alpha
    b0, b1, b2, a1, a2 = b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0

    z1 = 0.0
    z2 = 0.0
    out: list[float] = []
    for sample in samples:
        value = b0 * sample + z1
        z1 = b1 * sample - a1 * value + z2
        z2 = b2 * sample - a2 * value
        out.append(value)
    return out


def glottal_source(duration: float, f_start: float, f_end: float, jitter: float, seed: int) -> list[float]:
    rng = random.Random(seed)
    length = int(duration * RATE)
    out: list[float] = []
    phase = 0.0
    for index in range(length):
        t = index / length
        freq = (f_start + (f_end - f_start) * t) * (1.0 + rng.uniform(-jitter, jitter))
        phase += freq / RATE
        if phase >= 1.0:
            phase -= 1.0
        out.append(math.exp(-phase * 7.0))
    return out


def voice(
    duration: float,
    f_start: float,
    f_end: float,
    formants: list[tuple[float, float, float]],
    breath: float,
    seed: int,
    curve: float = 1.4,
) -> list[float]:
    """Glottal source -> parallel formant resonators -> breath noise -> amplitude envelope."""
    source = glottal_source(duration, f_start, f_end, 0.02, seed)
    mix = [0.0] * len(source)
    for center, q, gain in formants:
        band = resonator(source, center, q)
        for index, value in enumerate(band):
            mix[index] += value * gain

    if breath > 0.0:
        rng = random.Random(seed + 1)
        noise = lowpass([rng.uniform(-1.0, 1.0) for _ in source], 1500.0)
        for index, value in enumerate(noise):
            mix[index] += value * breath

    length = len(mix)
    out: list[float] = []
    for index, value in enumerate(mix):
        t = index / length
        attack = min(1.0, t * 70.0)
        decay = (1.0 - t) ** curve
        out.append(value * attack * decay)
    return lowpass(out, 7000.0)


def splat(
    duration: float,
    seed: int,
    tone_start: float,
    tone_end: float,
    decay: float,
    thump: float = 0.0,
) -> list[float]:
    """Paintball impact: bright crack over a wet filtered body and an optional low thud.

    The high band is the noise minus its own low-pass, which is a cheap one-pole high-pass
    and keeps the transient sharp without a filter of its own.
    """
    rng = random.Random(seed)
    length = int(duration * RATE)
    noise = [rng.uniform(-1.0, 1.0) for _ in range(length)]
    low = lowpass(noise, 700.0)
    bright = [value - dull for value, dull in zip(noise, low)]

    out: list[float] = []
    phase = 0.0
    thump_phase = 0.0
    for index in range(length):
        t = index / RATE
        freq = tone_end + (tone_start - tone_end) * math.exp(-t * 18.0)
        phase += 2.0 * math.pi * freq / RATE
        thump_phase += 2.0 * math.pi * 62.0 / RATE

        crack = bright[index] * math.exp(-t * 55.0)
        wet = low[index] * math.exp(-t * decay) * 1.7
        body = math.sin(phase) * math.exp(-t * decay) * 0.45
        thud = math.sin(thump_phase) * math.exp(-t * 16.0) * thump
        out.append(crack * 1.15 + wet + body + thud)
    return lowpass(out, 9500.0)


def enemy_hit() -> list[float]:
    """Paintball hit: fast wet splat with a short falling tone under it."""
    return splat(duration=0.25, seed=21, tone_start=380.0, tone_end=120.0, decay=24.0, thump=0.2)


def enemy_down() -> list[float]:
    """Tag-out: a heavier splat that sinks low and hangs for a moment."""
    return splat(duration=0.9, seed=31, tone_start=190.0, tone_end=52.0, decay=5.5, thump=0.55)


def tag_shot() -> list[float]:
    """Paintball marker: a short air pop, not a firearm crack."""
    random.seed(7)
    length = int(0.18 * RATE)
    out: list[float] = []
    phase_body = 0.0
    phase_thump = 0.0
    for index in range(length):
        t = index / RATE
        pop = random.uniform(-1.0, 1.0) * math.exp(-t * 115.0)

        phase_body += 2.0 * math.pi * (120.0 + 160.0 * math.exp(-t * 40.0)) / RATE
        body = math.sin(phase_body) * math.exp(-t * 34.0)

        phase_thump += 2.0 * math.pi * 72.0 / RATE
        thump = math.sin(phase_thump) * math.exp(-t * 20.0)

        out.append(pop * 0.95 + body * 0.55 + thump * 0.5)
    return lowpass(out, 7200.0)


def hit_marker() -> list[float]:
    """UI confirmation tick, deliberately not a voice."""
    length = int(0.09 * RATE)
    out: list[float] = []
    phase_high = 0.0
    phase_low = 0.0
    for index in range(length):
        t = index / RATE
        phase_high += 2.0 * math.pi * (2600.0 * math.exp(-t * 5.0)) / RATE
        phase_low += 2.0 * math.pi * (1750.0 * math.exp(-t * 3.0)) / RATE
        env = math.exp(-t * 48.0)
        out.append((math.sin(phase_low) * 0.7 + math.sin(phase_high) * 0.4) * env)
    return out


def footstep() -> list[float]:
    """Scuff: filtered noise click."""
    random.seed(3)
    length = int(0.09 * RATE)
    out = [
        random.uniform(-1.0, 1.0) * math.exp(-(index / RATE) * 72.0)
        for index in range(length)
    ]
    return lowpass(out, 950.0)


def player_hurt() -> list[float]:
    """Player damage: low body hit plus a short noise smear."""
    random.seed(11)
    length = int(0.3 * RATE)
    out: list[float] = []
    phase = 0.0
    for index in range(length):
        t = index / RATE
        phase += 2.0 * math.pi * (45.0 + 110.0 * math.exp(-t * 8.0)) / RATE
        body = math.sin(phase) * 0.7
        smear = random.uniform(-1.0, 1.0) * 0.25 * math.exp(-t * 18.0)
        out.append((body + smear) * math.exp(-t * 7.0))
    return lowpass(out, 1800.0)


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


def main() -> None:
    print("generating original sfx")
    write("tag_shot.wav", tag_shot())
    write("tag_hit.wav", enemy_hit())
    write("hit_marker.wav", hit_marker())
    write("enemy_down.wav", enemy_down())
    write("footstep.wav", footstep())
    write("player_hurt.wav", player_hurt())
    print("done")


if __name__ == "__main__":
    main()
