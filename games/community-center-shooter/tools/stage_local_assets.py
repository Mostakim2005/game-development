#!/usr/bin/env python3
"""Idempotent local asset & audio staging script for Kirked (games/community-center-shooter).

Copies curated GLB models and Kenney OGG audio cues from `shared/assets/local/`
into gitignored `games/community-center-shooter/assets/local/` and `audio/local/`.
Never overwrites existing custom audio files in `audio/local/` unless `--force` is passed.
"""

from __future__ import annotations

import argparse
import shutil
import sys
from pathlib import Path

GAME_DIR = Path(__file__).resolve().parent.parent
REPO_ROOT = GAME_DIR.parent.parent
SHARED_LOCAL = REPO_ROOT / "shared" / "assets" / "local"
ASSETS_LOCAL = GAME_DIR / "assets" / "local"
AUDIO_LOCAL = GAME_DIR / "audio" / "local"


def find_first(root: Path, filename: str) -> Path | None:
    if not root.exists():
        return None
    for p in root.rglob(filename):
        if p.is_file():
            return p
    return None


def find_first_glob(root: Path, pattern: str) -> Path | None:
    if not root.exists():
        return None
    matches = sorted(p for p in root.rglob(pattern) if p.is_file())
    return matches[0] if matches else None


def copy_if_needed(src: Path | None, dst: Path, force: bool, label: str) -> str:
    if src is None or not src.exists():
        return f"MISS  {label} (source not found)"
    dst.parent.mkdir(parents=True, exist_ok=True)
    if dst.exists() and not force:
        return f"SKIP  {label} (already staged)"
    shutil.copy2(src, dst)
    return f"COPY  {label} <- {src.relative_to(REPO_ROOT)}"


def stage_audio_cue(src: Path | None, cue_stem: str, force: bool) -> str:
    """Never overwrite an existing user override (.wav/.ogg/.mp3) unless --force."""
    AUDIO_LOCAL.mkdir(parents=True, exist_ok=True)
    if not force:
        for ext in ("wav", "ogg", "mp3"):
            existing = AUDIO_LOCAL / f"{cue_stem}.{ext}"
            if existing.exists():
                return f"KEEP  audio/local/{existing.name} (existing override preserved)"
    if src is None or not src.exists():
        return f"MISS  audio/local/{cue_stem}.ogg (source not found)"
    dst = AUDIO_LOCAL / f"{cue_stem}{src.suffix.lower()}"
    shutil.copy2(src, dst)
    return f"COPY  audio/local/{dst.name} <- {src.relative_to(REPO_ROOT)}"


def main() -> int:
    parser = argparse.ArgumentParser(description="Stage local assets for Kirked.")
    parser.add_argument("--force", action="store_true", help="Overwrite already-staged files.")
    args = parser.parse_args()

    results: list[str] = []

    # 1. Animated 3D Weapons
    weapons_src = SHARED_LOCAL / "weapons-sketchfab"
    weapons_dst = ASSETS_LOCAL / "models" / "weapons"
    weapon_map = {
        "ak74.glb": "animated_aks-74u.glb",
        "ak47.glb": "akm_assault_rifle_-_animated.glb",
        "ak74m.glb": "low-poly_rpk-74m.glb",
        "shotgun.glb": "shotgun_remington_model_31_in_3_types_rigged.glb",
        "scar_h.glb": "scar-h_first-person_fps_animated.glb",
    }
    for dst_name, src_name in weapon_map.items():
        results.append(
            copy_if_needed(weapons_src / src_name, weapons_dst / dst_name, args.force, f"weapons/{dst_name}")
        )

    # 2. Rigged Ally Character
    ally_src = SHARED_LOCAL / "rigged-characters" / "Soldier.glb"
    if not ally_src.exists():
        ally_src = SHARED_LOCAL / "rigged-characters" / "Xbot.glb"
    results.append(
        copy_if_needed(ally_src, ASSETS_LOCAL / "models" / "ally.glb", args.force, "models/ally.glb")
    )

    # 3. Kenney Car Kit
    car_kit = SHARED_LOCAL / "kenney" / "car-kit"
    cars_dst = ASSETS_LOCAL / "models" / "cars"
    car_names = [
        "sedan.glb",
        "sedan-sports.glb",
        "suv.glb",
        "suv-luxury.glb",
        "delivery.glb",
        "police.glb",
        "taxi.glb",
        "hatchback-sports.glb",
        "ambulance.glb",
    ]
    for name in car_names:
        results.append(
            copy_if_needed(find_first(car_kit, name), cars_dst / name, args.force, f"cars/{name}")
        )

    # 4. Kenney Suburban & Commercial City Kits
    city_dst = ASSETS_LOCAL / "models" / "city"
    suburban_kit = SHARED_LOCAL / "kenney" / "city-kit-suburban"
    for letter in "abcdefgh":
        name = f"building-type-{letter}.glb"
        results.append(
            copy_if_needed(find_first(suburban_kit, name), city_dst / name, args.force, f"city/{name}")
        )
    commercial_kit = SHARED_LOCAL / "kenney" / "city-kit-commercial"
    for letter in "abcd":
        name = f"building-{letter}.glb"
        results.append(
            copy_if_needed(find_first(commercial_kit, name), city_dst / name, args.force, f"city/{name}")
        )

    # 5. Kenney Audio SFX (preserving existing user recordings in audio/local/)
    impact_dir = SHARED_LOCAL / "kenney" / "impact-sounds"
    ui_dir = SHARED_LOCAL / "kenney" / "interface-sounds"
    audio_map = [
        ("step", find_first(impact_dir, "footstep_concrete_000.ogg")),
        ("glass", find_first(impact_dir, "impactGlass_heavy_000.ogg")),
        ("metal", find_first_glob(impact_dir, "impactMetal_heavy_*.ogg") or find_first_glob(impact_dir, "impactPlate_heavy_*.ogg")),
        ("dry_fire", find_first(ui_dir, "click_001.ogg")),
        ("ui_click", find_first(ui_dir, "click_003.ogg")),
        ("marker", find_first(ui_dir, "back_001.ogg")),
    ]
    for cue, src in audio_map:
        results.append(stage_audio_cue(src, cue, args.force))

    for line in results:
        print(line)
    return 0


if __name__ == "__main__":
    sys.exit(main())
