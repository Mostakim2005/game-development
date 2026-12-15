# Engine & Game-Type Decision Playbook (`engine-guide.md`)

Executive synthesis of our multi-engine game development strategy, evaluated through the 6-lens framework (Intent vs. Execution, ROI & Friction, Exclusive vs. Composable, Build vs. Reuse, Pre-Mortem, Reversibility). Consult this guide **before** starting any new game or remix so we pick the right engine in 60 seconds without re-litigating trade-offs.

---

## 1. Hardware & AI-First Constraints (Non-Negotiable Baseline)

- **Target PC:** Ryzen 5 5600GT, 16 GB shared RAM, Vega 7 iGPU.
- **Bare-Minimum Optimization Floor:** Every game **must** run at **30–45 FPS bare minimum** on mixed/optimized Vega 7 settings (never below 30 FPS), with **1080p 60 FPS** as the standard target for 2D, 2.5D, and stylized/mid-poly 3D games (using 60 Hz physics, FSR 2 upscaling, `MultiMeshInstance3D` batching, and LOD culling).
- **Scalable Future dGPU Upgrade Path (6 GB / 8 GB VRAM):** Architect every 3D game with modular presets (`Low / Medium / High / Ultra (dGPU)`), 1K default textures that swap cleanly to 2K/4K, toggleable `SSAO / SSIL / SDFGI / Volumetric Fog / MSAA 4x`, and drop-in `.glb` character/weapon/vehicle slots so upgrading to a 6–8 GB VRAM dedicated GPU unlocks higher fidelity with zero code rewrite.
- **Disk & RAM Budget:** Keep the core local toolchain under **2 GB** so it runs comfortably alongside an IDE, AI agents, and browser tabs inside 16 GB RAM.
- **AI-Friendliness Rule:** AI coding agents excel with **plain-text scenes/code**, **strict compilers or headless CLI test loops**, and **small predictable APIs**. Engines with binary scenes/Blueprints or fragile GUID-heavy YAML slow AI down dramatically.
- **Modding & Reuse Architecture:** Separate logic from data (`data/*.json` for weapons, rosters, quests, ballistics) and keep core simulation rules headless so AI can run automated tests without opening a GUI.

---

## 2. 6-Lens Engine Tier Evaluation

### Tier 1 — Core Toolkit (~90% of Games, <2 GB Local Footprint)

| Engine / Stack | Size & Weight | AI-Friendliness | Resource / Library Richness | Best Role |
| :--- | :--- | :--- | :--- | :--- |
| **Godot 4.8 (GDScript)** | ~1.1 GB (editor + Windows export templates); light RAM | **Very High** — plain-text `.tscn`/`.tres`, clean Python-like GDScript, headless CLI (`--headless --script`), Godot MCP | **Large** — Godot Asset Library (`Terrain3D`, `Dialogic 2`, `LimboAI`, `Phantom Camera`, `StateChart`), built-in **Jolt 3D physics** & navigation | **Primary (~75% of games):** 2D, 2.5D, stylized/low-poly 3D, shooters, platformers, tactics, RPGs, 3D sports/vehicles, 1-click `.exe` |
| **TypeScript + HTML/CSS + Phaser 4 (2D) or Three.js / Babylon.js (3D)** | ~100–300 MB (Node/npm); ~15 MB Windows `.exe` via **Neutralinojs** (no heavy C++/Rust toolchain) | **Highest** — peak LLM accuracy, `tsc --noEmit` catches hallucinations, <1s hot-reload, headless Vitest | **Massive** — entire `npm` ecosystem (`Rapier` WASM physics, `Yuka` AI, `Colyseus` multiplayer, `React Three Fiber`, `D3/SVG`) | **Secondary (~15–20%):** UI-heavy grand strategy, management/spreadsheet sims, Day-1 web prototypes, browser-shareable demos |

### Tier 2 — Specialists (Install On Demand Per Game)

| Engine / Stack | Size & Weight | AI-Friendliness | Resource / Library Richness | When to Pick Over Tier 1 |
| :--- | :--- | :--- | :--- | :--- |
| **LÖVE / Love2D (Lua)** | ~10–15 MB; ~15–20 MB `.exe`; LuaJIT speed | **Very High** — tiny stable API, instant launch | **Medium-Large** (`awesome-love2d`: `bump.lua`, `STI` for Tiled, `hump`, `tiny-ecs`, built-in Box2D) | Pure-code 2D deckbuilders/roguelikes (*Balatro*-style shaders), precision 2D platformers |
| **Raylib (C / Go / Python)** | ~1–2 MB core; <3 MB `.exe` | **Very High** — 600+ flat, stable functions | **Medium** (`raygui`, `cimgui`, Box2D/JoltC, 215+ official examples) | Ultra-light retro/PS1 3D, voxel experiments, custom micro-engines with zero bloat |
| **Ebitengine (Go)** | ~13 MB; ~5–15 MB static `.exe` | **Very High** — pure Go, strict compiler, goroutines | **Small-Medium** (`ebitenui`, `donburi` ECS, `resolv`, `ldtkgo`, `tetra3d`) | Crisp pixel-art 2D RPGs, bullet hells, CPU-heavy grid/factory sims |
| **Ren'Py (Python)** | ~100 MB | **High** — plain-text dialogue scripts | **Large** (for VN/story tooling, saves, branching, audio) | Pure visual novels and branching story adventures with minimal action mechanics |

### Tier 3 — Heavyweight (Deferred / Avoid Locally)

- **Unity 6 (C#):** ~10–15 GB on disk + heavier RAM + GUID-heavy YAML scenes that AI can break. **Rule:** Skip locally unless a future deep commercial 3D Wrestling/Football sim specifically needs Unity Asset Store active-ragdoll/sports AI kits that save weeks.
- **Unreal Engine 5:** 100+ GB, heavy GPU requirements, binary Blueprints (unreadable/undiffable by AI), slow C++ compiles. **Rule:** Skip for this hardware and AI-driven micro-game workflow.

---

## 3. Dimension × Genre Decision Matrix

| Dimension / Genre | Best Engine | Backup | Library & Asset Richness | AI Workflow & Headless Verify | Vega 7 1080p 60 FPS Rule |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **2D Platformer / Metroidvania** | **Godot 4.8** | LÖVE / Phaser 4 | High (`CharacterBody2D`, `TileMapLayer`, `Phantom Camera`, Kenney/itch sprites) | Visual hitboxes + AI movement/level JSON; `godot --headless --script` | Compatibility (OpenGL 3) renderer |
| **2D Top-Down Shooter / Action** | **Godot 4.8** | LÖVE / Phaser 4 | High (`NavigationAgent2D`, GPU particles, sprite sheets) | AI weapon `data/*.json` + wave spawners; headless smoke test | Compatibility (OpenGL 3) |
| **2.5D / Isometric Tactics (Grid/Hex)** | **Godot 4.8** | TS + Phaser 4 | High (`AStarGrid2D`, hex `TileMapLayer`, `StateChart`) | Data-driven hybrid: AI writes combat math & bots; visual map layout | Compatibility or Mobile (Vulkan) |
| **3D Low-Poly / Retro Shooter (FPS/TPS)** | **Godot 4.8** | Three.js + Rapier / Babylon.js | High (Jolt Physics, `NavigationServer3D`, Quaternius `.glb`, PS1 shaders) | Flat code-built scenes + `smoke_test.gd` + `render_probe.gd` | FXAA, no real-time SSAO/glow, baked contact shadows |
| **3D Sports / Wrestling / Racing** | **Godot 4.8** *(micro-games)* | Unity 6 *(deep sim later)* | Medium-High (`VehicleBody3D`, Jolt ball physics, `PhysicalBoneSimulator3D`, Mixamo rigs) | Tune physics live in Inspector; AI codes rules, scoring & bots | Mobile (Vulkan), low-poly rigs |
| **3D Realistic Lighting (Tests)** | **Godot 4.8** *(Forward+)* | Babylon.js (WebGPU) | Medium-High (Poly Haven 1K/2K PBR + HDRIs) | Small test scenes only; profile frame time | Drop to 720p/900p or disable SDFGI/volumetric fog |
| **Dialogue-Heavy RPG / Story Adventure** | **Godot 4.8** *(action/2D/3D)* or **Ren'Py** *(pure VN)* | TS + HTML/CSS | Very High (`Dialogic 2` plugin, JSON `FileAccess` saves, Ren'Py) | Author quest/dialogue trees in JSON; AI tests save/load state machines | Compatibility (OpenGL 3) |
| **Grand Strategy / Kingdom Politics** | **TS + HTML/CSS + Phaser 4** | Godot 4.8 *(3D terrain)* | Massive (`TilemapGPULayer`, D3/SVG province maps, Zustand/Pinia) | Full AI autopilot: pure TS headless sim (`vitest`) + HTML/CSS menus | Effortless 60 FPS on Vega 7 |
| **Management / Tycoon / Colony Sim** | **Godot 4.8** *(animated pawns)* or **TS + HTML/CSS** *(menus)* | Ebitengine (Go) | High (`LimboAI`, `AStarGrid2D`, HTML tables/charts) | Separate economy tick sim from visuals; AI tests 100-day balance headlessly | Batch sprites / `MultiMeshInstance3D` |
| **Card / Deckbuilder / Roguelike** | **LÖVE** or **Godot 4.8** | TS + HTML/CSS | High (custom 2D shaders, JSON card decks) | Headless deck/combat math tests + JSON card definitions | Effortless 60 FPS |

---

## 4. Remix Compatibility & Triage Rubric

When you find an interesting open-source game on GitHub or itch.io to try out and personalize:
1. **Clone into `sandbox/<slug>/` (gitignored)** and run it first before making any repo commitment.
2. **Triage by Engine:**
   - **Godot 4.x / HTML5 / TS / JS / LÖVE / Pygame / Ren'Py:** Modify **in-place** — AI reads and edits these cleanly.
   - **Godot 3.x:** Decide whether to keep on Godot 3 or run a quick Godot 4 port (worth it only for long-term keepers).
   - **Unity / Unreal / Compiled-Only:** Do **not** fight binary scenes or heavy SDKs locally; instead, extract/study the design, math, or CC0/MIT assets and re-implement the core loop cleanly in **Tier 1** (`Godot 4.8` or `TypeScript`).
3. **Promote Keepers:** Copy license-clean keepers to `remixes/<slug>/`, add `PROVENANCE.md` (from `templates/PROVENANCE.md`), and log upstream credits in `THIRD_PARTY_NOTICES.md`.

---

## 5. Universal Asset & Data Portability Guide

- **Mix Freely Across Engines:** `.glb`/`.gltf` (3D models), `.png`/`.svg` (2D art/UI), `.wav`/`.ogg` (audio), Tiled `.tmj`/LDtk `.ldtk` (2D maps), and `data/*.json` (stats/ballistics/quests).
- **Primary Free Asset Sources (100% Free / Public-Safe):**
  - **Kenney.nl** (`CC0`) — 2D/3D kits, UI packs, SFX (no attribution required).
  - **Quaternius** (`CC0`) — Stylized/low-poly 3D characters, weapons, vehicles, environments in `.glb`/`.gltf`.
  - **Poly Haven** (`CC0`) — 1K/2K PBR textures, HDRIs, and 3D props.
  - **Mixamo** (Free account) — Rigged 3D humanoids + walk/run/shoot/melee animations (`.fbx` -> `.glb` via Blender or web converter).
  - **itch.io (Free Assets)** — Pixel sprite sheets, PS1 low-poly packs, retro SFX (always check per-pack license before committing).

---

## 6. Visual-Workaround Spectrum (Clean Detail Over Raw Photorealism)

Indie and AA studios routinely achieve crisp, recognizable visuals at high FPS without AAA photorealism budgets. Pick the tier that fits the game and Vega 7's 30–45 FPS floor (60 FPS target):

| Visual Tier | Recognizable Examples | Core Craft & Performance Trick |
| :--- | :--- | :--- |
| **Blocky / Lego / Voxel** | *BattleBit Remastered*, *Teardown*, *Minecraft*, *Unturned* | Iconic blocky silhouettes + crisp flat/vertex colors + fast physics/destruction; effortless 60–120 FPS even with huge maps and dozens of actors. |
| **PS1 / Retro Crisp** | *Lethal Company*, *Ultrakill*, *Signalis*, *Dusk* | Low-poly meshes + sharp low-res textures + atmospheric fog/lighting; moody, distinctive, near-zero GPU load. |
| **Stylized Clean** | *Valorant*, *Fortnite*, *Firewatch*, *Deep Rock Galactic* | Clean readable human anatomy & bold silhouettes + hand-painted/smooth roughness contrast (no noisy high-frequency clutter); scales effortlessly to 6–8 GB dGPUs. |
| **Mid-Poly Realistic-ish** | *CS:GO*, *GTA San Andreas / GTA IV*, *PUBG*, *Foxhole* | Tapered/smooth mid-poly models + 1K triplanar PBR normal/roughness maps + overcast HDRI reflections + baked contact shadows; looks grounded while staying fast on Vega 7. |
| **2.5D / Isometric / HD-2D** | *Foxhole*, *Hades*, *Dave the Diver*, *Project Zomboid* | Fixed/angled camera hides distant geometry, allowing rich foreground detail, dynamic lighting, and large crowds at locked 60 FPS. |
