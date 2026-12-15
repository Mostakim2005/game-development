#!/usr/bin/env python3
"""Transform local voice samples into Mortal Kombat (Shao Kahn / colosseum) announcer lines.

Uses Spotify's `pedalboard` studio DSP engine:
  1. Backs up original clips once into `audio/local/raw_backup/` so re-runs never double-process.
  2. Builds a 2-layer voice: deep pitch-shifted baritone main + low-passed sub-octave chest layer.
  3. Runs colosseum slapback delay, dark hall reverb (with 1.2s tail padding), broadcast compression,
     subtle arcade-cabinet grit distortion, presence EQ, and true-peak limiting.
  4. Writes 16-bit 44.1 kHz WAV back to `games/community-center-shooter/audio/local/` and optionally exports
     preview copies into `%USERPROFILE%/Downloads/`.

Usage:
    py games/community-center-shooter/tools/mk_announcer.py --export-downloads
    py games/community-center-shooter/tools/mk_announcer.py --semitones -4.0 --sub-mix 0.32 --reverb 0.30
"""

from __future__ import annotations

import argparse
import shutil
from pathlib import Path

import numpy as np
from pedalboard import (
    Compressor,
    Delay,
    Distortion,
    HighpassFilter,
    HighShelfFilter,
    Limiter,
    LowpassFilter,
    LowShelfFilter,
    PeakFilter,
    Pedalboard,
    PitchShift,
    Reverb,
)
from pedalboard.io import AudioFile

DEFAULT_CUES = ["announce_start", "announce_win"]
LOCAL_AUDIO_DIR = Path(__file__).resolve().parent.parent / "audio" / "local"
BACKUP_DIR = LOCAL_AUDIO_DIR / "raw_backup"
SAMPLE_RATE = 44100


def process_mk_voice(
    src_path: Path,
    dst_path: Path,
    semitones: float = -2.2,
    sub_semitones: float = -11.0,
    sub_mix: float = 0.16,
    reverb_wet: float = 0.17,
) -> tuple[float, float]:
    with AudioFile(str(src_path)) as f:
        audio = f.read(f.frames)
        sr = f.samplerate

    # Fold to mono float32, pad 1.2s of silence so the colosseum reverb tail rings out cleanly.
    if audio.shape[0] > 1:
        mono = np.mean(audio, axis=0, keepdims=True).astype(np.float32)
    else:
        mono = audio.astype(np.float32)

    pad_samples = int(sr * 1.2)
    padded = np.concatenate([mono, np.zeros((1, pad_samples), dtype=np.float32)], axis=1)

    pre_clean = Pedalboard([HighpassFilter(cutoff_frequency_hz=85.0)])
    cleaned = pre_clean(padded, sr)

    # Clarity-first baritone chain: compress and add subtle grit BEFORE reverb so consonants stay sharp.
    main_chain = Pedalboard([
        PitchShift(semitones=semitones),
        LowShelfFilter(cutoff_frequency_hz=110.0, gain_db=2.5),
        PeakFilter(cutoff_frequency_hz=300.0, gain_db=-3.5, q=1.2),
        PeakFilter(cutoff_frequency_hz=3200.0, gain_db=5.5, q=1.0),
        HighShelfFilter(cutoff_frequency_hz=7500.0, gain_db=3.0),
        Compressor(threshold_db=-16.0, ratio=3.8, attack_ms=4.0, release_ms=80.0),
        Distortion(drive_db=2.0),
    ])
    main_layer = main_chain(cleaned, sr)

    # Pure sub-bass chest layer strictly below speech frequencies (< 160 Hz).
    sub_chain = Pedalboard([
        PitchShift(semitones=sub_semitones),
        LowpassFilter(cutoff_frequency_hz=160.0),
    ])
    sub_layer = sub_chain(cleaned, sr)

    combined = (main_layer + sub_layer * sub_mix).astype(np.float32)
    stereo = np.vstack([combined, combined])

    # Dry-forward colosseum space so words punch out ahead of the arena echo.
    master_chain = Pedalboard([
        Delay(delay_seconds=0.045, feedback=0.10, mix=0.10),
        Reverb(room_size=0.68, damping=0.60, wet_level=reverb_wet, dry_level=0.95, width=0.85),
        Limiter(threshold_db=-0.8),
    ])
    processed = master_chain(stereo, sr)

    # Fold back to mono for consistent game playback and trim dead silence below -50 dBFS.
    out_mono = np.mean(processed, axis=0, keepdims=True).astype(np.float32)
    peak = float(np.max(np.abs(out_mono))) if out_mono.size else 0.0
    if peak > 0.0:
        target_peak = 10.0 ** (-0.8 / 20.0)
        out_mono = np.clip(out_mono * (target_peak / peak), -1.0, 1.0)

    thresh = 10.0 ** (-50.0 / 20.0)
    active = np.where(np.abs(out_mono[0]) > thresh)[0]
    if active.size > 0:
        end_idx = min(out_mono.shape[1], int(active[-1]) + int(sr * 0.15))
        start_idx = max(0, int(active[0]) - int(sr * 0.02))
        out_mono = out_mono[:, start_idx:end_idx]

    with AudioFile(str(dst_path), "w", sr, num_channels=1, quality=None) as out_f:
        out_f.write(out_mono)

    duration_s = out_mono.shape[1] / float(sr)
    peak_db = 20.0 * np.log10(max(1e-6, float(np.max(np.abs(out_mono)))))
    return duration_s, peak_db


def main() -> None:
    parser = argparse.ArgumentParser(description="Apply Mortal Kombat announcer DSP to local voice clips.")
    parser.add_argument("--cues", nargs="+", default=DEFAULT_CUES, help="Cue names under audio/local/")
    parser.add_argument("--semitones", type=float, default=-2.2, help="Main voice pitch shift in semitones")
    parser.add_argument("--sub-semitones", type=float, default=-11.0, help="Sub-octave layer pitch shift")
    parser.add_argument("--sub-mix", type=float, default=0.16, help="Sub-octave blend ratio (0.0-0.6)")
    parser.add_argument("--reverb", type=float, default=0.17, help="Colosseum reverb wet level (0.0-0.6)")
    parser.add_argument("--export-downloads", action="store_true", help="Copy processed previews to ~/Downloads")
    args = parser.parse_args()

    BACKUP_DIR.mkdir(parents=True, exist_ok=True)
    downloads_dir = Path.home() / "Downloads"

    for cue in args.cues:
        live_wav = LOCAL_AUDIO_DIR / f"{cue}.wav"
        backup_wav = BACKUP_DIR / f"{cue}.wav"
        if not backup_wav.is_file():
            if not live_wav.is_file():
                print(f"[SKIP] Missing {live_wav}")
                continue
            shutil.copy2(live_wav, backup_wav)
            print(f"[BACKUP] Saved original -> {backup_wav}")

        dur, peak_db = process_mk_voice(
            backup_wav,
            live_wav,
            semitones=args.semitones,
            sub_semitones=args.sub_semitones,
            sub_mix=args.sub_mix,
            reverb_wet=args.reverb,
        )
        print(f"[MK] {cue}.wav -> {dur:.2f}s, peak {peak_db:.1f} dBFS")

        if args.export_downloads and downloads_dir.is_dir():
            dl_target = downloads_dir / f"kirked_mk_{cue}.wav"
            shutil.copy2(live_wav, dl_target)
            print(f"[DOWNLOADS] Copied preview -> {dl_target}")


if __name__ == "__main__":
    main()
