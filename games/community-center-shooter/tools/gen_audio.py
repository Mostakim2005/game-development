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
    """Vocal pain grunt ('ugh!') synthesized via formant resonators (Chud Shot style)."""
    return voice(
        duration=0.28,
        f_start=175.0,
        f_end=115.0,
        formants=[(620.0, 4.5, 1.0), (1250.0, 5.5, 0.7), (2500.0, 7.0, 0.35)],
        breath=0.22,
        seed=21,
        curve=1.35,
    )


def enemy_down() -> list[float]:
    """Longer falling vocal death groan ('oww—uhh') synthesized via formant resonators."""
    return voice(
        duration=0.85,
        f_start=210.0,
        f_end=78.0,
        formants=[(540.0, 4.0, 1.1), (1050.0, 5.0, 0.75), (2300.0, 7.0, 0.3)],
        breath=0.28,
        seed=31,
        curve=1.2,
    )


def glass_break() -> list[float]:
    """Car window shatter: bright crystalline tinkles over a sharp burst."""
    rng = random.Random(51)
    length = int(0.42 * RATE)
    raw = [rng.uniform(-1.0, 1.0) for _ in range(length)]
    low = lowpass(raw, 2200.0)
    bright = [a - b for a, b in zip(raw, low)]
    tinkles = [
        (rng.uniform(0.01, 0.24), rng.uniform(3200.0, 6800.0), rng.uniform(0.18, 0.4))
        for _ in range(9)
    ]
    out: list[float] = []
    for index in range(length):
        t = index / RATE
        burst = bright[index] * math.exp(-t * 24.0) * 1.15
        ring = 0.0
        for start, freq, amp in tinkles:
            if t >= start:
                dt = t - start
                ring += math.sin(2.0 * math.pi * freq * dt) * math.exp(-dt * 42.0) * amp
        out.append(burst + ring)
    return lowpass(out, 12000.0)


def tire_pop() -> list[float]:
    """Popped tire: sharp rubber bang followed by a brief air hiss."""
    rng = random.Random(63)
    length = int(0.38 * RATE)
    raw = [rng.uniform(-1.0, 1.0) for _ in range(length)]
    low = lowpass(raw, 650.0)
    high = [a - b for a, b in zip(raw, low)]
    out: list[float] = []
    for index in range(length):
        t = index / RATE
        bang = (low[index] * 1.4 + high[index] * 0.7) * math.exp(-t * 55.0)
        hiss = high[index] * math.exp(-t * 8.5) * 0.42 * min(1.0, t * 40.0)
        out.append(bang + hiss)
    return lowpass(out, 9500.0)


def metal_hit() -> list[float]:
    """Metallic car-body ricochet ping."""
    rng = random.Random(77)
    length = int(0.18 * RATE)
    out: list[float] = []
    for index in range(length):
        t = index / RATE
        ping = (
            math.sin(2.0 * math.pi * 1480.0 * t) * 0.55
            + math.sin(2.0 * math.pi * 2340.0 * t) * 0.35
            + rng.uniform(-1.0, 1.0) * 0.65 * math.exp(-t * 65.0)
        ) * math.exp(-t * 28.0)
        out.append(ping)
    return lowpass(out, 10000.0)


def tag_shot() -> list[float]:
    """AK-74 5.45mm rifle crack: sharp supersonic transient, bolt clack, and punchy low body."""
    rng = random.Random(7)
    length = int(0.24 * RATE)
    raw = [rng.uniform(-1.0, 1.0) for _ in range(length)]
    low_noise = lowpass(raw, 900.0)
    high_noise = [a - b for a, b in zip(raw, low_noise)]

    out: list[float] = []
    phase_body = 0.0
    phase_thump = 0.0
    for index in range(length):
        t = index / RATE
        crack = high_noise[index] * math.exp(-t * 48.0) * 1.45
        blast = low_noise[index] * math.exp(-t * 24.0) * 1.15
        bolt = high_noise[index] * math.exp(-((t - 0.045) * 95.0) ** 2) * 0.35

        phase_body += 2.0 * math.pi * (165.0 + 240.0 * math.exp(-t * 55.0)) / RATE
        body = math.sin(phase_body) * math.exp(-t * 38.0) * 0.65

        phase_thump += 2.0 * math.pi * 68.0 / RATE
        thump = math.sin(phase_thump) * math.exp(-t * 22.0) * 0.55

        out.append(crack + blast + bolt + body + thump)
    return lowpass(out, 11500.0)


def ambient_street() -> list[float]:
    """Subtle 4-second looping suburban street breeze and distant hum."""
    rng = random.Random(42)
    duration = 4.0
    length = int(duration * RATE)
    raw = [rng.uniform(-1.0, 1.0) for _ in range(length)]
    breeze = lowpass(raw, 340.0)
    air = lowpass(raw, 1400.0)

    out: list[float] = []
    for index in range(length):
        t = index / RATE
        # Slow periodic modulation so the loop wraps cleanly.
        swell = 0.75 + 0.25 * math.sin(2.0 * math.pi * t / duration)
        hum = math.sin(2.0 * math.pi * 55.0 * t) * 0.08 + math.sin(2.0 * math.pi * 110.0 * t) * 0.03
        out.append((breeze[index] * 0.85 * swell + air[index] * 0.12 + hum) * 0.45)

    # Crossfade the last 0.25 s into the start for a click-free loop.
    fade = int(0.25 * RATE)
    for i in range(fade):
        w = i / fade
        out[i] = out[i] * w + out[length - fade + i] * (1.0 - w)
    return out[:-fade]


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


def dry_fire() -> list[float]:
    """Crisp metallic AK hammer click / jam rattle when firing on an empty mag."""
    rng = random.Random(19)
    length = int(0.085 * RATE)
    raw = [rng.uniform(-1.0, 1.0) for _ in range(length)]
    low = lowpass(raw, 1100.0)
    high = [a - b for a, b in zip(raw, low)]
    out: list[float] = []
    phase = 0.0
    for index in range(length):
        t = index / RATE
        phase += 2.0 * math.pi * 2400.0 / RATE
        click = high[index] * math.exp(-t * 140.0) * 1.4
        ping = math.sin(phase) * math.exp(-t * 95.0) * 0.45
        clack = low[index] * math.exp(-((t - 0.025) * 110.0) ** 2) * 0.5
        out.append(click + ping + clack)
    return lowpass(out, 9500.0)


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
    write("ambient_street.wav", ambient_street())
    write("dry_fire.wav", dry_fire())
    write("glass_break.wav", glass_break())
    write("tire_pop.wav", tire_pop())
    write("metal_hit.wav", metal_hit())
    print("done")


if __name__ == "__main__":
    main()
