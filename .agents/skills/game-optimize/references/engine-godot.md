# Engine Appendix A: Godot 4.8 (GDScript / C#) & Blender CLI Asset Prep

## 1. Renderer Selection
* **Forward+:** Use for Tier 1-2 desktop 3D games that need full lighting scaling (contact shadows, multi-bounce AO, clustered decals).
* **Mobile:** Preferred default for strict Tier 0-1 iGPU 3D games when you do not need SDFGI, volumetric fog, or SSIL — runs on Vulkan/D3D12 with lower baseline overhead while keeping lightmaps, MSAA, and FSR scaling.
* **Compatibility (OpenGL 3):** Use for strict Tier 0 legacy iGPUs, 2.5D games, or Web exports.

## 2. Godot 4.8 Features to Leverage
* **Texture Streaming:** Enable texture streaming and tune the streaming memory budget (default 512 MB) on large 3D scenes to protect 1-2 GB iGPU VRAM caps.
* **Directional Lightmaps with Specular:** Bake static lighting with `LightmapGI` (`directional = true`) so baked surfaces retain specular highlights without real-time GI.
* **Tier 2 (Ultra) Upgrades Only:** Toggle Screen-Space Contact Shadows (per-light + project setting) and Multi-Bounce Ambient Occlusion on Tier 2 presets for grounded realism without Ray Tracing.
* **Allocation-Free Physics Queries:** Use Godot 4.8's allocation-free physics query APIs inside `_physics_process` to avoid per-frame GC/memory churn.
* **3D Resolution Scaling:** Configure `Viewport` scaling (`scaling_3d_mode` = `FSR2` or `Bilinear`, `scaling_3d_scale` = `0.75` to `1.0`) so 3D scales cleanly on Tier 0-1 while `CanvasLayer` UI stays razor-sharp at 100% native resolution.

## 3. Scene & Node Hygiene
* **Instancing:** Replace any repeated static or dynamic `MeshInstance3D` group (> 10 copies: foliage, props, cover, bullets) with `MultiMeshInstance3D`.
* **Occlusion & LOD:** Bake `OccluderInstance3D` for indoor/urban maps and enable automatic Mesh LOD generation on `.glb` imports.
* **Server-Level Bypass (Module M4 / Bullet Hell):** Use `RenderingServer` and `PhysicsServer3D`/`2D` directly instead of spawning thousands of `Node` objects.
* **Shadows:** Keep only 1 directional `DirectionalLight3D` casting shadows on Tier 0-1; set `cast_shadow = SHADOW_CASTING_SETTING_OFF` on small clutter, distant props, and grass.
* **Audio:** Stream BGM/ambience (`.ogg`/`.mp3`) instead of preloading huge `.wav` files; pool `AudioStreamPlayer3D` nodes and cap active simultaneous voices (max 3-4 identical SFX / 50 ms + distance culling).
* **HLOD & Compatibility Decals:** Group distant building/bunker blocks into 1-draw-call proxies using `visibility_range_begin` / `visibility_range_end` (beyond ~70-100m). Use **Decals** (supported in Compatibility/OpenGL 3 in Godot 4.8) for cheap blob shadows, bullet holes, and tire tracks on Tier 0.
* **Jolt Physics & Ragdolls:** Use Jolt Physics with `PhysicalBoneSimulator3D` on an 8-10 bone proxy chain only for 1-2 actively colliding/dying characters; freeze settled ragdolls after ~1.5-2s.

## 4. Godot 4.8 Script Hygiene & Escalation
* **Static Typing Everywhere:** Enable *Untyped Declaration* warnings; type variables and arrays (`var damage: float = 25.0`, `Array[Vector3]`) to skip runtime type lookups in hot loops.
* **Cache Node References:** Never call `get_node()` or `$Path` inside `_process` or `_physics_process` — cache once in `@onready` variables.
* **Bulk Cleanup vs. Pooling:** Godot 4.8 accelerates bulk node removal, but **Object Pooling** remains mandatory for rapid-fire bullets, particles, and frequent spawns.
* **Escalation Rule:** Keep ~95% of gameplay in clean typed GDScript, profile first, and move only proven hot inner loops (e.g., 5,000-unit Flow Field or economy solver) to C# or a small GDExtension.

## 5. Blender 5.3.1 CLI Asset Prep (`blender --background --python`)
Before importing `.glb` assets into Godot (or Web):
* Decimate high-poly meshes to target budgets and generate clean LOD tiers (`LOD0` / `LOD1` / `LOD2`).
* Bake high-poly detail into **1K normal/AO maps** (Tier 0-1) with optional **2K** variants (Tier 2).
* Join static modular pieces sharing the same trim-sheet material to minimize surface/draw-call counts.
* Strip unused UV channels, vertex colors, and hidden helper meshes before exporting `.glb`.
