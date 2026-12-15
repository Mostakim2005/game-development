---
name: game-optimize
description: >-
  Use before building any new game, rendering pipeline, level/asset system, or simulation loop, or
  when asked to optimize FPS, frame pacing, VRAM, or draw calls in Godot 4.8, Three.js, Babylon.js,
  Phaser, PixiJS, or Lua (LÖVE/Defold). Enforces floor-upward budgeting (Intel UHD -> Ryzen Vega 7
  -> 6-8 GB dGPU) with selectable genre modules and engine appendices. Do NOT use for security/code
  audits (use code-audit), UI polish (use uiux-audit), or Windows OS throttling (use
  windows-perf-net-triage).
---

# Scalable Game Optimization Framework (`game-optimize`)

Design from the **Low-End Floor upward** rather than downgrading an unoptimized Ultra build. Maximize mechanical depth and visual artistry per millisecond of frame time.

## 1. Hardware Scaling Matrix & Global Bans

| Tier | Hardware | Target | Budget | VRAM Cap | Draw Calls | Lighting & Textures |
| --- | --- | --- | --- | --- | --- | --- |
| **Tier 0 (Low)** | Intel 10th-Gen UHD iGPU | 900p-1080p @ 30 FPS | 33.3 ms | < 1.0 GB | < 300-500 | 100% baked lightmaps, 1 sun (blob/512px), no dynamic point shadows, 1K textures, half-res FX. |
| **Tier 1 (Med)** | Ryzen 5600GT Vega 7 (16 GB) | 1080p @ 30-45+ (60 target) | 16.6-33.3 ms | < 2.0 GB | < 800-1,000 | Directional baked lightmaps + specular, 1024-2048px cascades, half-res SSAO, 1K compressed textures. |
| **Tier 2 (Ultra)** | 6-8 GB dGPU (1660S / 2060 / 6600) | 1080p-1440p @ 60+ FPS | 16.6 ms | < 4.8 / 6.4 GB | < 2,000-2,500 | Hybrid baked + selective dynamic lights, contact shadows, multi-bounce AO, POM, full-res bloom, 2K-4K pool. |

* **iGPU Bandwidth Reality:** On UHD/Vega 7 (shared RAM), **pixel fill-rate and memory bandwidth** kill FPS faster than raw polycount. Default to **1K mipmapped GPU-compressed textures** on Tier 0-1; swap to 2K/4K on Tier 2.
* **Global Bans (Unless Requested):** Zero Ray Tracing, Motion Blur, Chromatic Aberration, Film Grain, or unculled real-time planar mirrors.

## 2. Step 0 — Measure & Classify First (Never Optimize Blind)

On existing games, classify the bottleneck first via `references/profiling-and-audit.md`:
1. **CPU-Bound** (lowering res barely helps) -> batch/instance, pool, sleep distant entities, decouple sim rate.
2. **GPU Shader / Geometry-Bound** (modest res gain) -> simplify shaders, enforce LODs, trim shadow casters.
3. **GPU Fill-Rate / Bandwidth-Bound** (huge res gain; common on Vega 7/UHD) -> cut overdraw, drop MSAA/heavy post-FX, 1K compressed textures + render scale.
4. **Stutter / 1% Low Bound** (good avg FPS, sharp spikes) -> fix shader compile, GC pauses, sync disk I/O, or physics spiral-of-death.

## 3. Universal 4-Pillar Rules ("Quality-Per-Millisecond")

* **Pillar A — Visual-ROI Lighting & Overdraw:**
  * Bake static lighting first (lightmaps/probes); reserve dynamic lights for heroes/projectiles and fade distant lights to baked fallbacks.
  * Limit shadow casters to 1 directional sun on Tier 0-1; disable shadows on small clutter, distant props, and grass.
  * Favor filmic tonemapping, half-res AO, normal/POM maps, and downscaled bloom over brute-force geometry.
  * Avoid stacked alpha-blended foliage/particles; `ALPHA_SCISSOR` disables Early-Z, so use tight-fitting opaque cutout geometry.
* **Pillar B — Geometry & Asset Reuse:**
  * Share 1-2 tiled trim sheets across modular walls/props; never author unique 4K textures for background props.
  * Instance/batch any repeated mesh or sprite (> 10 copies: trees, grass, debris, bullets, units).
  * Combine frustum culling, occlusion culling (indoor/urban), and 3-tier LODs (High -> Med -> Low/Impostor).
* **Pillar C — Smart Simulation, Audio & UI Hygiene:**
  * Decouple simulation (5-20 Hz AI/economy/distant logic) from smooth render interpolation.
  * Pool bullets, particles, enemies, audio players, and scratch vectors/tables to eliminate GC spikes.
  * Put distant or idle entities into zero-cost sleep lists until woken by an event or spatial trigger.
  * Stream long music/ambience (never preload huge WAVs); cap active 3D audio voices; avoid per-frame HUD/DOM layout rebuilds.
* **Pillar D — Memory, Compression & Frame Pacing:**
  * Use GPU-native compression (BC7/BPTC/S3TC desktop; KTX2/Basis web); never leave raw PNG/JPG in VRAM.
  * Pre-warm shaders/materials on loading screens to stop first-encounter hitches.
  * Expose an internal 3D render-scale slider (0.75x-1.0x) while keeping UI/HUD at crisp 100% native resolution.

## 4. Submodule Routing (Load On Demand)

Load **only** the 1-2 matching genre modules + 1 matching engine appendix (plus profiling when auditing):

| Submodule | File | Load When |
| --- | --- | --- |
| **Genre Modules (M1-M7)** | `references/genre-modules.md` | Pick 1-2: M1 Arena, M2 Corridor, M3 Open-World, M4 Heavy Sim, M5 Stylized 2.5D/HD-2D, M6 Tactical/Ballistics, M7 AI/Crowds. |
| **Asset & AI-3D Hygiene** | `references/asset-pipeline.md` | Importing Meshy/Tripo AI-3D, Mixamo rigs, ORM packing, Animation LOD/VAT, stylized-tactical visuals. |
| **Godot 4.8 + Blender** | `references/engine-godot.md` | Godot 4.8 projects or Blender CLI `.glb` LOD/decimation prep. |
| **Web (Three/Babylon/Phaser/Pixi)** | `references/engine-web.md` | TypeScript/HTML/WebGPU/WebGL 2 3D or 2D web games. |
| **Lua (LÖVE / Defold)** | `references/engine-lua.md` | LÖVE, Defold, or LuaJIT projects. |
| **Profiling & Audit** | `references/profiling-and-audit.md` | Step 0 bottleneck diagnosis, stutter checklist, Quality Tier contract, before/after report. |

## 5. Pre-Build & Pre-Commit Gate Checklist
1. [ ] Active tier budget and 1-2 genre modules (`M1`-`M7`) selected.
2. [ ] Repeated meshes/sprites (> 10 copies) instanced/batched; AI-3D decimated, Mixamo rigs pruned, ORM packed.
3. [ ] Per-frame allocations (nodes, tables, vectors, physics queries, audio) pooled or eliminated.
4. [ ] Distant/off-screen entities culled, LOD-swapped, or asleep.
5. [ ] Clean Quality Tier hook (`Low / Medium / High / Ultra` + render scale) exposed.
6. [ ] Zero banned post-processing (RT, motion blur, film grain, chromatic aberration) enabled by default.
