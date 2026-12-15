# Step 0 Profiling, Stutter Checklist & Quality Tier Contract

## 1. Bottleneck Classification Matrix (Run Before Optimizing)
Never guess what is slow. Measure a representative heavy scene and classify the bottleneck:

| Symptom | Likely Bottleneck | Quick Confirmation Test | First Fixes |
| --- | --- | --- | --- |
| Lowering render scale (1.0x -> 0.5x) boosts FPS by > 35% | **GPU Fill-Rate / Bandwidth** (very common on UHD/Vega 7) | Drop resolution/render scale; watch GPU ms drop sharply | Cut alpha overdraw, disable MSAA/heavy post-FX, 1K compressed textures, render-scale slider |
| Lowering render scale boosts FPS by 10-35% | **GPU Shader / Geometry / Shadows** | Disable shadows or simplify fragment shader | Fewer shadow casters, lower shadow map res, LODs, simpler shaders |
| Lowering render scale barely changes FPS (< 10%) | **CPU-Bound** (draw calls, physics, scripts, AI) | Check draw call count + script/physics ms | GPU instancing/batching, sleep states, decouple sim rate (5-20 Hz), pool allocations |
| Average FPS meets target, but 1% low spikes > 50 ms | **Stutter / Hitching** | Watch frame-time graph for sharp spikes | Fix the 4 Stutter Killers below |

## 2. Per-Engine Profiler Recipes
* **Godot 4.8:**
  * Editor: **Debugger -> Monitors** (FPS, Process, Physics Process, Total Draw Calls, Video Mem) + **Visual Profiler** (GPU pass breakdown).
  * Headless / Automated: `godot --headless --path <game> --script res://tests/smoke_test.gd` and GPU probe `godot --path <game> --script res://tests/render_probe.gd`.
  * Runtime: Query `Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)` and `Performance.RENDER_VIDEO_MEM_USED`.
* **Web (`Three.js` / `Babylon.js` / `Phaser` / `PixiJS`):**
  * Three.js: Inspect `renderer.info.render.calls`, `renderer.info.render.triangles`, `renderer.info.memory.textures`.
  * Babylon.js: Open Inspector (`scene.debugLayer.show()`) -> Stats (Draw Calls, Active Meshes, Frame Time).
  * Browser: Chrome DevTools **Performance** tab (spot JS GC pauses & layout thrashing) + **Spector.js** for WebGL draw-call inspection.
* **LÖVE:** Query `love.graphics.getStats()` (`drawcalls`, `canvasswitches`, `texturememory`, `images`) and `collectgarbage("count")`.

## 3. The 4 Stutter Killers (1% Low Hygiene)
1. **Shader Compilation Stutter:** Pre-warm all gameplay materials/shaders during loading screens.
2. **GC / Allocation Spikes:** Eliminate per-frame `new` / `{}` / `Node` / physics-query allocations via object pools and scratch buffers.
3. **Synchronous Disk / Asset I/O:** Never load textures, scenes, or large audio synchronously mid-gameplay; preload or stream asynchronously.
4. **Physics Spiral-of-Death:** Clamp `dt` (e.g., max 0.05s) and cap max physics substeps per frame so a slow frame never triggers cascading catch-up ticks.

## 4. Audio & Event-Driven UI Discipline
* **Audio Concurrency & Culling:** Cap identical overlapping SFX to **3-4 concurrent voices** within a 50 ms window, cull spatial audio beyond audible range, and reuse a fixed pool of audio players.
* **Event-Driven UI:** Never update HP bars, ammo counters, or strategy tables inside `_process` / `requestAnimationFrame` — emit a signal/event only when the underlying value changes.

## 5. Quality Tier Settings Contract (`Low / Medium / High / Ultra`)
Every 3D/2.5D game should expose a clean settings hook mapping directly to the Hardware Scaling Matrix:
* **Low (Tier 0):** Render scale `0.75-0.85`, 1 directional sun (512px or blob shadow), 1K textures, SSAO off, bloom off, minimal particles.
* **Medium (Tier 1 - Vega 7 Default):** Render scale `0.85-1.0` (FSR2/Bilinear), 1024px-2048px shadows, directional lightmaps with specular, half-res SSAO, 1K textures.
* **High / Ultra (Tier 2 - 6-8 GB dGPU):** Render scale `1.0`, 2048px+ shadows, selective dynamic lights, contact shadows + multi-bounce AO, POM, full-res filmic bloom, 2K-4K textures.

## 6. Before / After Audit Report Template
When asked to optimize an existing game, record:
```markdown
- **Target Tier & Modules:** Tier [0/1/2] | Modules [M1-M5] | Engine [...]
- **Bottleneck Class:** [CPU / GPU Shader / Fill-Rate / Stutter]
- **Before:** FPS avg / 1% low | Frame ms | Draw Calls | VRAM MB
- **Changes Made:** (bullet list with file :: symbol anchors)
- **After:** FPS avg / 1% low | Frame ms | Draw Calls | VRAM MB
```
