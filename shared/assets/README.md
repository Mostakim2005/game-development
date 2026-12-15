# Shared Assets (`shared/assets/`)

Universal, engine-agnostic assets shared across all games and engines in this monorepo:

- **3D Models:** `.glb` / `.gltf` (drop straight into Godot, Three.js, Babylon.js, Raylib, Unity)
- **2D Art & UI:** `.png`, `.svg`
- **Audio:** `.wav`, `.ogg`
- **2D Maps:** Tiled (`.tmj` / `.tmx`), LDtk (`.ldtk`)
- **Game Data:** `.json` (weapon ballistics, unit rosters, dialogue, quests)

## Public-Safe Split

- **Tracked here:** Small CC0 / MIT / Apache / synthesized assets (logged in root `THIRD_PARTY_NOTICES.md`).
- **Gitignored (`shared/assets/local/`):** Large downloaded packs (fetched via `python tools/fetch_assets.py`) and any private/unclear-license reference clips.
