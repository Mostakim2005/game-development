#!/usr/bin/env python3
"""Fetch CC0 1K PBR textures and overcast sky HDRI from Poly Haven's public API.

Writes into gitignored games/arena-tag/assets/local/ (Python stdlib only).
Run from repo root or games/arena-tag:
    py games/arena-tag/tools/fetch_pbr_assets.py
"""

from __future__ import annotations

import json
import pathlib
import urllib.request

API = "https://api.polyhaven.com/files/{asset_id}"
HEADERS = {"User-Agent": "kirked-pbr-fetcher/1.0"}

TEXTURES = [
    ("asphalt_02", "asphalt"),
    ("concrete_floor_02", "concrete"),
    ("red_brick_03", "brick"),
]
HDRI_ASSET = ("kloofendal_48d_partly_cloudy_puresky", "overcast_sky.hdr")
MODELS = ["Barrel_01", "ammo_box", "WoodenTable_01", "SchoolChair_01"]


def fetch_json(url: str) -> dict:
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=30) as resp:
        return json.loads(resp.read().decode("utf-8"))


def download(url: str, dest: pathlib.Path) -> None:
    dest.parent.mkdir(parents=True, exist_ok=True)
    if dest.is_file() and dest.stat().st_size > 1024:
        print(f"[SKIP] {dest.name} already exists")
        return
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=60) as resp:
        dest.write_bytes(resp.read())
    print(f"[OK] {dest.name} ({dest.stat().st_size // 1024} KiB)")


def main() -> int:
    game_root = pathlib.Path(__file__).resolve().parent.parent
    local_root = game_root / "assets" / "local"
    tex_dir = local_root / "textures"
    hdri_dir = local_root / "hdri"

    for asset_id, prefix in TEXTURES:
        data = fetch_json(API.format(asset_id=asset_id))
        for map_key, suffix in [("Diffuse", "diff"), ("nor_gl", "nor"), ("Rough", "rough")]:
            entry = data.get(map_key, {}).get("1k", {})
            fmt = entry.get("jpg") or entry.get("png")
            if not fmt or "url" not in fmt:
                raise SystemExit(f"Missing 1k {map_key} for {asset_id}")
            download(fmt["url"], tex_dir / f"{prefix}_{suffix}.jpg")

    hdri_id, hdri_name = HDRI_ASSET
    hdata = fetch_json(API.format(asset_id=hdri_id))
    hfmt = hdata.get("hdri", {}).get("1k", {}).get("hdr")
    if not hfmt or "url" not in hfmt:
        raise SystemExit(f"Missing 1k hdr for {hdri_id}")
    download(hfmt["url"], hdri_dir / hdri_name)

    models_dir = local_root / "models"
    for model_id in MODELS:
        mdata = fetch_json(API.format(asset_id=model_id))
        g = mdata.get("gltf", {}).get("1k", {}).get("gltf")
        if not g or "url" not in g:
            print(f"[WARN] Skipping {model_id}: no 1k gltf entry")
            continue
        mdir = models_dir / model_id
        download(g["url"], mdir / f"{model_id}.gltf")
        for rel_path, info in g.get("include", {}).items():
            if isinstance(info, dict) and "url" in info:
                download(info["url"], mdir / rel_path)

    print("Done! Next: godot --headless --path games/arena-tag --import")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
