# Decisions and Traps (`DECISIONS_AND_TRAPS.md`)

Workspace-level architectural decisions and engineering traps for the **Game Development** monorepo. Game-specific decisions and traps live inside each game (for `Arena Tag`, see `games/community-center-shooter/docs/DECISIONS_AND_TRAPS.md`).

## Decisions

### D-001 — Role-Based Multi-Engine Monorepo (`games/`, `remixes/`, `sandbox/`, `shared/assets/`)
Chosen over engine-grouped folders (`engines/godot/`, `engines/web/`) and over keeping `Arena Tag` at the repo root. Grouping by role lets prototypes switch engines without moving across trees, avoids collisions between Godot's `scripts/` and Agents Framework's `scripts/validate-repo.py`, and gives all engines one shared universal asset pool.

### D-002 — Public GitHub-Backed Repo with Local-Only Hygiene Boundary
The repository is public on GitHub (`Mostakim2005/game-development`) so CI and heavy automation run on GitHub Actions. To prevent license/DMCA issues and repo bloat when experimenting with third-party games and real-world references, `sandbox/`, `shared/assets/local/`, `**/local-assets/`, and `games/*/audio/local/` are strictly gitignored. Only clean, license-verified remixes (with `PROVENANCE.md`) are promoted to `remixes/`.

### D-003 — Constitutional Reuse-First 3-Step Pre-Flight
Encoded in root `AGENTS.md`: before writing code for any new game or feature, AI agents must (1) consult `docs/modules/engine-guide.md`, (2) search Google, GitHub, itch.io, and engine libraries for existing open-source games, starter kits, libraries, or real-world references to reuse/adapt, and (3) check `shared/assets/` and `tools/fetch_assets.py` before creating custom art. Only build what does not already exist.

### D-004 — Tier 1 + Tier 2 Engine Lineup Under 2 GB Vega 7 Budget
Synthesized in `docs/modules/engine-guide.md`. Tier 1 Core (`Godot 4.8` + `TypeScript/HTML/CSS` with `Phaser 4 / Three.js / Babylon.js`) covers ~90% of target genres under 2 GB on a Ryzen 5 5600GT + 16 GB RAM + Vega 7 iGPU at 1080p 60 FPS. Tier 2 Specialists (`LÖVE`, `Raylib`, `Ebitengine`, `Ren'Py`) are installed on demand. Heavyweight engines (`Unity 6`, `Unreal 5`) are deferred unless a specific Asset Store kit saves weeks.

### D-005 — Manifest-Driven Asset Fetcher Over Git LFS
Instead of paying GitHub Free LFS storage/bandwidth caps for large `.glb`/`.png`/`.wav` packs, `shared/assets/manifest.json` + `tools/fetch_assets.py` downloads free CC0/MIT packs on demand into gitignored `shared/assets/local/`.

### D-006 — Generic Folder Slugs vs. Game Display Titles
Keep generic, reusable genre/template folder slugs under `games/` (e.g., `games/community-center-shooter/` for the tactical FPS template) while `project.godot`, `game.json`, and Desktop launchers carry the specific game title (e.g., **Kirked**). This avoids churning git history, docs, and symbol anchors whenever a game is renamed or reskinned.

### D-007 — Visual-Workaround Spectrum, 30–45 FPS Floor & 6–8 GB dGPU Upgrade Path
Target clean, readable anatomy and silhouettes across proven indie/AA visual workarounds (*Valorant / Fortnite / CS:GO / GTA SA-IV / PUBG / Foxhole* mid-poly stylized-PBR, or *BattleBit / Lego / PS1* blocky/retro where appropriate — see `docs/modules/engine-guide.md`) rather than heavy photorealism. Enforce a **30–45 FPS bare-minimum floor** on Vega 7 (60 FPS target via 60 Hz physics, FSR 2, `MultiMeshInstance3D` batching, and LOD culling) while keeping modular `Low / Medium / High / Ultra` presets, 1K->2K/4K texture swaps, and `.glb` drop-in slots ready for a future **6 GB / 8 GB VRAM dGPU**.

### D-008 — Cross-App Universal 3D / Animation / STEM Reuse
Non-game-specific 3D/animation engines (`threejs`, `babylonjs`, `aframe`, `phaser`) and CC0 PBR textures/HDRIs (`pbr-assets`) are stored in `%LOCALAPPDATA%\SharedLibraries\` and registered in `libraries.json` so Godot 4.8, web games, educational animation videos, and STEM/physics/chemistry/math/EE simulations share one offline asset pool. When custom 3D modeling or `.glb` modification is needed, AI can drive Blender headless via CLI (`blender --background --python ...`) once Blender is installed.

### D-009 — Pragmatic Hybrid Composition ("No Black-and-White — Cherry-Pick, Customize, Compose")
Never force binary either-or choices between engines, procedural code, or external assets. Freely cherry-pick, modify, and compose across **Godot 4.8 + TypeScript/HTML/CSS/JS (`Three.js`, `Babylon.js`, `Phaser`, `A-Frame`) + Blender 5.3.1 CLI (`blender --background --python`) + CC0 `.glb`/PBR packs** — whatever delivers the cleanest result within the Vega 7 30–45 FPS floor (60 FPS target) and 6–8 GB dGPU upgrade path (while preserving 1 runtime engine per game per T-003).

## Traps

### T-001 — `validate-repo.py` Resolves `file :: symbol` Anchors From Repo Root
`scripts/validate-repo.py` scans `docs/**/*.md` and root `AGENTS.md` for `` `path/to/file.ext :: symbol` `` anchors and checks `repo_root / path/to/file.ext`. Always use repo-root-relative paths in root docs (e.g., `games/community-center-shooter/scripts/main.gd :: _ready`), never bare game-local paths.

### T-002 — Never Commit `sandbox/` or `local-assets/` Contents
Even if a third-party game or reference asset is temporarily useful, never force-add (`git add -f`) files inside `sandbox/`, `shared/assets/local/`, or `**/local-assets/` into this public repo. Promote only license-clean keepers into `remixes/<slug>/` with `PROVENANCE.md` and `THIRD_PARTY_NOTICES.md` updated.

### T-003 — Do Not Mix Two Runtime Engines in One Game
Assets (`.glb`, `.png`, `.wav`, Tiled/LDtk) and data (`data/*.json`) mix freely across engines, but embedding two runtime engines inside one game doubles RAM and breaks physics/input. Keep each game to one runtime engine (HTML/CSS UI + Three.js/Phaser/Babylon.js share a single browser runtime and are the valid hybrid).


### Blind Code-First 3D Asset Wiring (`Rejected / Waived`)
Headless Godot smoke tests (`tests/smoke_test.gd`) pass even when third-party `.glb` weapon pivots/scales or un-retargeted Mixamo `.fbx` animations look broken in the 3D viewport.
* **Strict Rule:** **NEVER** assume headless test parity equals visual/gameplay quality for 3D rigged characters or weapons; always inspect live visuals (`render_probe.gd` or the Godot editor) before scaling scripted 3D asset integrations.
