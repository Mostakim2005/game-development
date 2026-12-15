"""Prepare a user-supplied audio clip for Arena Tag.

Trims leading/trailing silence, folds it to mono 44.1 kHz, peak-normalises to -1 dBFS, and
writes it into the gitignored override directory under the cue name the game expects.

This does not decide whether you may use the clip. You supply it, you own that call.

Usage:
    python tools/import_local_audio.py <source-file> <cue> [--start SECONDS] [--end SECONDS]

Cues: shot, hit, marker, down, step, hurt

Requires ffmpeg on PATH (it is registered in the ecosystem toolchain list).
"""

from __future__ import annotations

import argparse
import re
import shutil
import subprocess
import tempfile
from pathlib import Path

CUES = {"shot", "hit", "marker", "down", "step", "hurt", "announce_start", "announce_win"}
OUT_DIR = Path("audio/local")

FFMPEG_CANDIDATES = [
    "ffmpeg",
    str(Path.home() / ".local" / "bin" / "ffmpeg.exe"),
    str(Path.home() / ".local" / "bin" / "ffmpeg"),
]

# -45 dBFS gate at both ends; short clips survive, room tone goes away.
TRIM = (
    "silenceremove=start_periods=1:start_threshold=-45dB,"
    "areverse,"
    "silenceremove=start_periods=1:start_threshold=-45dB,"
    "areverse"
)

MAX_VOLUME = re.compile(r"max_volume:\s*(-?\d+(?:\.\d+)?) dB")


def find_ffmpeg() -> str:
    for candidate in FFMPEG_CANDIDATES:
        found = shutil.which(candidate) or (candidate if Path(candidate).is_file() else None)
        if found:
            return found
    raise SystemExit("ffmpeg not found. Install it or add it to PATH.")


def run(command: list[str]) -> str:
    result = subprocess.run(command, capture_output=True, text=True)
    if result.returncode != 0:
        raise SystemExit(f"ffmpeg failed:\n{result.stderr[-1200:]}")
    return result.stderr


def main() -> None:
    parser = argparse.ArgumentParser(description="Prepare a clip for Arena Tag audio cues.")
    parser.add_argument("source", help="audio file to import (mp3, m4a, wav, ogg, anything ffmpeg reads)")
    parser.add_argument("cue", help=f"one of: {', '.join(sorted(CUES))}")
    parser.add_argument("--start", type=float, default=None, help="slice start in seconds")
    parser.add_argument("--end", type=float, default=None, help="slice end in seconds")
    args = parser.parse_args()

    source = Path(args.source)
    cue = args.cue.lower()
    if not source.is_file():
        raise SystemExit(f"source not found: {source}")
    if cue not in CUES:
        raise SystemExit(f"unknown cue '{cue}'. Choose from: {', '.join(sorted(CUES))}")
    if args.start is not None and args.end is not None and args.end <= args.start:
        raise SystemExit("--end must be greater than --start")

    ffmpeg = find_ffmpeg()
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    target = OUT_DIR / f"{cue}.wav"

    slice_args: list[str] = []
    if args.start is not None:
        slice_args += ["-ss", f"{args.start:.3f}"]
    if args.end is not None:
        duration = args.end - (args.start or 0.0)
        slice_args += ["-t", f"{duration:.3f}"]

    with tempfile.TemporaryDirectory() as temp:
        trimmed = Path(temp) / "trimmed.wav"
        run([
            ffmpeg, "-y", *slice_args, "-i", str(source),
            "-ac", "1", "-ar", "44100",
            "-af", TRIM,
            str(trimmed),
        ])

        report = run([ffmpeg, "-y", "-i", str(trimmed), "-af", "volumedetect", "-f", "null", "-"])
        match = MAX_VOLUME.search(report)
        peak = float(match.group(1)) if match else 0.0
        gain = -1.0 - peak

        run([
            ffmpeg, "-y", "-i", str(trimmed),
            "-af", f"volume={gain:.2f}dB",
            "-ac", "1", "-ar", "44100",
            str(target),
        ])

    size_kb = target.stat().st_size // 1024
    print(f"wrote {target} ({size_kb} KiB, peak now {peak + gain:.1f} dBFS)")
    print("next: godot --headless --path . --import")
    print("check: godot --headless --path . --script res://tests/audio_sources.gd")


if __name__ == "__main__":
    main()
