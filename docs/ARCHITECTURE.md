# Architecture (`ARCHITECTURE.md`)

Workspace-level architecture for the **Game Development** multi-engine monorepo. Individual game internals live inside each game's own `docs/` folder (for example, `games/community-center-shooter/docs/ARCHITECTURE.md`).

## 1. Role-Based Monorepo Layout

Folders are organized by **project role**, not by engine, so prototypes can graduate between engines without moving across trees and every engine shares one universal asset pool:

```text
Game Development/
├── games/                  # Original micro-games & vertical slices (each self-contained + game.json)
│   └── community-center-shooter/          # Godot 4.8 3D tactical shooter vertical slice
├── remixes/                # Tracked personalized open-source games promoted from sandbox/ (+ PROVENANCE.md)
├── sandbox/                # Gitignored local-only try-out area for third-party games & raw experiments
├── shared/
│   └── assets/             # Universal engine-agnostic assets (.glb, .png, .wav, Tiled/LDtk, .json)
│       ├── manifest.json   # Catalog of free CC0/MIT packs for tools/fetch_assets.py
│       └── local/          # Gitignored downloaded packs & private/raw reference assets
├── templates/              # Starter GAME_BRIEF.md and PROVENANCE.md
├── tools/                  # Workspace utilities (tools/fetch_assets.py)
├── scripts/                # Agents Framework CI validators (validate-repo.py, report-ci-failure.py)
└── docs/                   # Workspace PRODUCT.md, ARCHITECTURE.md, DECISIONS_AND_TRAPS.md, modules/engine-guide.md
```

## 2. 1-Game-1-Runtime & Universal Asset Portability

- **1 Game = 1 Runtime Engine:** Never embed two game engines inside one runtime (e.g., Godot inside Phaser or Unity inside Godot). Each folder under `games/<slug>/` or `remixes/<slug>/` declares its single runtime engine in `game.json` or `README.md`.
- **Portable Asset & Data Layer:** Assets and game data are engine-agnostic and reusable across the entire monorepo:
  - **3D Models:** `.glb` / `.gltf` (works natively in Godot 4.8, Three.js, Babylon.js, Raylib, Unity).
  - **2D Art & Audio:** `.png`, `.svg`, `.wav`, `.ogg`.
  - **2D Maps:** Tiled (`.tmj` / `.tmx`) and LDtk (`.ldtk`).
  - **Game Data & Modding:** Plain external `data/*.json` files (real-world weapon ballistics, unit stats, rosters, quests, dialogue) decoupled from rendering code.

## 3. Headless Verification Contract

Because AI agents drive development, every tracked game should expose a fast, headless CLI verification command recorded in its `game.json`:
- **Godot 4.8:** `godot --headless --path games/<slug> --script res://tests/smoke_test.gd` (e.g., `games/community-center-shooter/scripts/main.gd :: _ready` exercised by `games/community-center-shooter/tests/smoke_test.gd`).
- **TypeScript (Phaser 4 / Three.js / Babylon.js):** `npx tsc --noEmit` + headless simulation unit tests (`npx vitest run`).
- **Workspace Hygiene:** `scripts/validate-repo.py :: main` and `tools/fetch_assets.py :: main` run on every push/PR in `.github/workflows/ci.yml`.

## 4. Public-Safe Hygiene Boundary

Because this is a **public GitHub repository** (`Mostakim2005/game-development`), tracked vs. local-only boundaries are strictly enforced by `.gitignore`:
- **Tracked:** Original code, CC0/MIT/Apache/synthesized assets, and promoted open-source remixes with `PROVENANCE.md` + `THIRD_PARTY_NOTICES.md` entries.
- **Gitignored (Local-Only):** `sandbox/`, `shared/assets/local/`, `**/local-assets/`, and `games/*/audio/local/` — safe for trying out third-party games, raw reference rips, and large downloaded packs without bloating Git or risking license issues.
