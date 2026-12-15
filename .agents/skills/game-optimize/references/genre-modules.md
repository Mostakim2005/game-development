# Genre & Architecture Submodules (`M1`-`M5`)

Pick **1-2 modules** that match the game's genre and core loop. Do not force all modules onto one project.

| Module | Legend Reference | Best For | Primary Architectural Lever |
| --- | --- | --- | --- |
| **M1** | Valorant / DOOM Eternal | Competitive 3D shooters, arena fighters, high-FPS action | Strict CPU ms buckets, 95%+ baked lighting, clean silhouettes, tiered light falloff |
| **M2** | Warframe | Procedural dungeons, sci-fi corridors, co-op missions | Modular room tilesets, portal/room culling, shared trim-sheet palette |
| **M3** | GTA V Legacy / MGS V | Open-world 3D, driving/city, long draw-distance outdoor maps | Chunk streaming, low-poly reflection cubemaps, NPC caps, proxy terrain + fog |
| **M4** | Factorio / RimWorld | Factory sims, colony managers, RTS, grand strategy, heavy AI | Data-Oriented SoA arrays, active/sleeping chunk lists, single-batch instanced rendering |
| **M5** | Hades / Octopath / BotW | Isometric roguelikes, 2.5D RPGs, stylized open worlds | Pre-rendered 3D-to-2D sprites, HD-2D mixed planes, or flat cel-shading + fog LOD masks |
| **M6** | Foxhole / CS:GO / PUBG / Fortnite | Tactical shooters, ballistics, destructible cover, active ragdolls | 2-stage anatomical hitboxes, hybrid ballistics, 3-state cover, 8-10 bone ragdoll proxies |
| **M7** | Foxhole / RTS / Colony / RPG | Large-scale AI, crowds, logistics, strategy turn/save cores | Flow Fields, HPA*, Spatial Hash Grids, time-sliced perception, headless sim core |

---

## Module M1: Competitive / High-FPS Arena (Valorant / DOOM Eternal Pattern)
* **Goal:** Locked frame pacing (consistent ms per frame) and zero visual clutter.
* **Rules:**
  * Break CPU frame time into explicit millisecond ceilings (Animation, Physics, Visibility, AI/Replication, UI).
  * Bake 95%+ of map lighting; keep shader instruction counts minimal.
  * Prioritize crisp enemy silhouettes and readability over background geometric detail.
  * Keep textures sharp within the active VRAM pool while dynamically scaling shadow map resolution and fading distant dynamic lights to baked fallbacks.

## Module M2: Modular Corridor / Procedural Dungeon (Warframe Pattern)
* **Goal:** Fast traversal across large maps with tiny memory footprints.
* **Rules:**
  * Assemble levels from compact, reusable modular room tiles stitched at doorway portals.
  * Enforce **Portal / Room Culling** (only render and tick the current room + immediately adjacent visible rooms; unload/hide distant tiles).
  * Share a tight palette of modular trim-sheet materials across tiles; avoid real-time reflections.

## Module M3: Open-World / Long Draw-Distance 3D (GTA V Legacy / MGS V Pattern)
* **Goal:** Convincing scale without blowing VRAM, draw calls, or depth precision.
* **Rules:**
  * Stream geometry and textures in spatial chunks around the player.
  * **Reversed-Z Depth Buffer:** Prevents distant Z-fighting. *(Note: Godot 4 uses Reversed-Z by default; enable logarithmic depth or Reversed-Z explicitly in custom Three.js/Babylon.js cameras.)*
  * Render reflection probes/cubemaps using ultra-low-poly scenery-only proxy meshes (omit cars, NPCs, and clutter).
  * Cap active NPC/AI counts around the player; blend distant terrain into simple textured proxies + atmospheric distance fog.
  * Prefer minimalist shader math (material LUTs, partial depth pre-pass, half-res SSAO with early-out on bright pixels, 1/16th downscaled bloom).

## Module M4: Heavy Simulation / Strategy / Colony / Factory (Factorio / RimWorld Pattern)
* **Goal:** Thousands of active entities/mechanics within a single CPU budget.
* **Rules:**
  * Store entity state in flat **Data-Oriented Structure-of-Arrays (SoA)** (contiguous arrays of positions, HP, states) instead of heavyweight scene nodes per unit.
  * Maintain explicit **active vs. sleeping** entity/chunk lists; idle machines or distant units cost zero CPU per tick.
  * Avoid per-frame data copying, deep pointer chasing, and unpredictable branching in hot loops.
  * Render thousands of units via a single instanced mesh or sprite batch reading directly from the simulation buffer.

## Module M5: Stylized 2.5D / Isometric / HD-2D / Cel-Shaded (Hades / Octopath / BotW Pattern)
* **Goal:** Maximum visual artistry at minimal polygon and shader cost.
* **Choose one sub-pattern:**
  * **Pre-Rendered 3D-to-2D (Hades):** Model, rig, and animate complex characters in 3D, bake animations into GPU-compressed 2D sprite atlases, and composite over painted 2D arenas with lightweight 2D/normal-mapped lights.
  * **HD-2D (Octopath):** Pair crisp low-res pixel sprites with low-poly tilted 3D terrain planes, selective warm dynamic point lights, and subtle downscaled bloom.
  * **Stylized 3D (BotW):** Use flat cel/toon shading + painted gradient textures to hide low-poly meshes, and mask aggressive LOD swaps with stylized atmospheric distance fog.

## Module M6: Tactical & Mechanical Realism (*Foxhole* / *CS:GO* / *PUBG* / *Fortnite* Pattern)
* **Goal:** Deep anatomical, ballistic, and physics realism on stylized-tactical visuals without photorealistic shader overhead.
* **Rules:**
  * **Visual Ceiling:** Stylized-tactical clarity (clean silhouettes, Fresnel rim light, desaturated backgrounds, baked edge-wear). No photorealistic skin/hair shaders or heavy volumetric fog.
  * **Two-Stage Anatomical Hitboxes:** Never test bullets against animated triangle meshes. Test a single coarse outer capsule/AABB first; only on hit, test 8-12 simplified bone-attached capsules (head, neck, chest, stomach, limbs) for lethal/armor/crippling zones.
  * **Hybrid Ballistics:** Use instant **Hitscan** + fast tracer under `25-40m`. For long-range projectiles, simulate `(position, velocity)` with gravity/drag in a flat data array using **Segmented Raycast Stepping** (`old_pos` -> `new_pos`). Never spawn `RigidBody3D` nodes per bullet (wastes CPU and causes tunneling).
  * **Cheap Penetration & Destructible Cover:** Tag static colliders with `material_type` (`WOOD`, `THIN_METAL`, `CONCRETE`) and `thickness` for reverse-ray/offset wallbang attenuation. Swap destructible cover between 3 pre-made states (`Intact` -> `Damaged` -> `Rubble`) + pooled particles instead of real-time mesh slicing.
  * **Active Ragdoll Budget:** Keep characters on lightweight skeletal animation until tackle/grapple/death; activate `PhysicalBoneSimulator3D` only on the 1-2 actively colliding characters using a stripped 8-10 bone proxy chain. Freeze settled bodies into static meshes once velocity nears zero for `1.5-2s` and enforce a strict corpse cap (e.g., max 15).

## Module M7: Scalable AI, Crowds & Headless Simulation
* **Goal:** Eliminate $O(N^2)$ loops, pathfinding spikes, and main-thread save freezes across large unit counts.
* **Rules:**
  * **Flow Fields:** For > 30 units sharing an objective, compute one shared directional grid so each unit reads its movement vector in $O(1)$ instead of running individual A*.
  * **HPA\* (Hierarchical Pathfinding):** Divide large maps into macro-chunks/rooms; path between chunks first, then solve fine paths only inside the active chunk.
  * **Spatial Hash Grids:** Bucket entities into fixed-size spatial cells so explosions, melee sweeps, and logistics checks inspect only the 1-9 touching cells instead of all $N$ entities.
  * **Time-Sliced Perception + Early Reject:** Update bot awareness/LoS on a round-robin queue (3-5 bots/frame at 5-10 Hz). Reject targets with `distance_squared` + vision-cone `dot()` before issuing raycasts.
  * **Headless Simulation Core:** Keep RPG quests, rosters, economy, and diplomacy in pure data structures decoupled from scene trees; serialize JSON diffs on a background thread.
