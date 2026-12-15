#!/usr/bin/env python3
"""Manifest-driven free asset pack fetcher (Python stdlib only).

Reads shared/assets/manifest.json and downloads CC0/MIT asset packs on demand
into gitignored shared/assets/local/ so the public GitHub repo stays small.
"""

import argparse
import json
import pathlib
import sys
import urllib.request
import zipfile


def repo_root() -> pathlib.Path:
    return pathlib.Path(__file__).resolve().parent.parent


def load_manifest(root: pathlib.Path) -> dict:
    manifest_path = root / "shared" / "assets" / "manifest.json"
    if not manifest_path.is_file():
        raise FileNotFoundError(f"Manifest not found: {manifest_path}")
    return json.loads(manifest_path.read_text(encoding="utf-8"))


def list_packs(manifest: dict) -> int:
    packs = manifest.get("packs", [])
    print(f"Available asset packs ({len(packs)}):")
    for pack in packs:
        status = "auto-fetch" if pack.get("url") else "manual-browse"
        formats = ", ".join(pack.get("formats", []))
        print(f"  - {pack['id']} [{pack.get('license', 'unknown')}] ({status}) [{formats}]")
        print(f"    {pack.get('name', '')} -> {pack.get('homepage', '')}")
    return 0


def fetch_pack(root: pathlib.Path, manifest: dict, pack_id: str) -> int:
    packs = {p["id"]: p for p in manifest.get("packs", [])}
    if pack_id not in packs:
        print(f"[ERROR] Unknown pack id: {pack_id}", file=sys.stderr)
        return 1
    pack = packs[pack_id]
    url = pack.get("url", "").strip()
    if not url:
        print(f"[INFO] '{pack_id}' is a browse-only catalog entry. Visit: {pack.get('homepage', '')}")
        return 0

    dest_base = root / manifest.get("destination", "shared/assets/local")
    dest_dir = dest_base / pack_id
    dest_dir.mkdir(parents=True, exist_ok=True)
    archive_path = dest_dir / f"{pack_id}.zip"

    print(f"Downloading {pack_id} from {url} ...")
    req = urllib.request.Request(url, headers={"User-Agent": "game-development-asset-fetcher/1.0"})
    with urllib.request.urlopen(req, timeout=60) as resp:
        archive_path.write_bytes(resp.read())

    if zipfile.is_zipfile(archive_path):
        with zipfile.ZipFile(archive_path, "r") as zf:
            zf.extractall(dest_dir)
        archive_path.unlink(missing_ok=True)
        print(f"[OK] Extracted '{pack_id}' into {dest_dir}")
    else:
        print(f"[OK] Saved '{pack_id}' to {archive_path}")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Fetch free game asset packs from shared/assets/manifest.json")
    parser.add_argument("--list", action="store_true", help="List available asset packs in manifest.json")
    parser.add_argument("--fetch", metavar="PACK_ID", help="Download and extract a pack into shared/assets/local/")
    args = parser.parse_args()

    root = repo_root()
    manifest = load_manifest(root)

    if args.list or not args.fetch:
        return list_packs(manifest)
    return fetch_pack(root, manifest, args.fetch)


if __name__ == "__main__":
    raise SystemExit(main())
