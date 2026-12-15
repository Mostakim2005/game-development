# Engine Appendix B: TypeScript / Web (`Three.js`, `Babylon.js`, `Phaser 4`, `PixiJS`)

## 1. Universal Web Graphics Rules
* **API Strategy:** Target **WebGPU** with automatic **WebGL 2** fallback. In Three.js, import `WebGPURenderer` from `three/webgpu` and write custom shaders once in **TSL** (Three Shader Language) so they compile to both WGSL and GLSL.
* **Asset Compression:** Compress 3D models with **glTF + Draco/Meshopt** and textures with **KTX2 / Basis Universal** (GPU-compressed in VRAM). Never ship uncompressed 4K PNGs to browser VRAM.
* **Shader Pre-Warming:** Compile shaders during the loading screen (`await renderer.compileAsync(scene, camera)` in Three.js) to eliminate first-encounter hitches.
* **Zero Per-Frame JS Garbage:** Pre-allocate scratch `Vector3`, `Matrix4`, `Quaternion`, and `TypedArray` buffers outside `requestAnimationFrame` / tick loops to avoid V8 GC micro-stutters.
* **Clean HTML/CSS HUD (TypeScript + Neutralinojs):** Keep HUD/menus in a lightweight HTML/CSS overlay updated strictly via **events/signals** (never poll per frame). Virtualize large strategy/roster tables (keep only ~20-30 visible rows in the DOM), and animate floating damage numbers, menus, or map pins exclusively with GPU-composited `transform: translate3d()` and `opacity` — never animate `top`, `left`, `width`, or `height`.

## 2. Babylon.js Specifics
* Call `mesh.freezeWorldMatrix()`, `mesh.doNotSyncBoundingInfo = true`, and `material.freeze()` on all static geometry.
* Prefer **Thin Instances** (`mesh.thinInstanceSetBuffer`) over standard `InstancedMesh` for large repeated props/units.
* Enable WebGPU **Snapshot Rendering** for static passes where supported.
* Use `engine.setHardwareScalingLevel(1 / scale)` for dynamic resolution scaling (0.75x-1.0x) on Tier 0-1 iGPUs.
* Avoid `SSAO2` on Tier 0-1 (bake AO into textures/lightmaps instead); enable half-res SSAO only on Tier 1+ / Tier 2.

## 3. Three.js Specifics
* Batch repeated meshes with `InstancedMesh` or `BatchedMesh`; merge static geometry sharing a material via `BufferGeometryUtils.mergeGeometries`.
* Offload heavy particle systems (10k+ particles) to **WebGPU Compute Shaders** so simulation stays on the GPU.
* Set `renderer.setPixelRatio(Math.min(window.devicePixelRatio, tierCap))` (cap at `1.0` on Tier 0, `1.0-1.5` on Tier 1, `<= 2.0` on Tier 2) so 4K/HiDPI screens do not crush iGPU fill-rate.
* Explicitly dispose removed geometries, materials, and textures (`.dispose()`) to prevent WebGL/WebGPU VRAM leaks.

## 4. 2D Web Engines (`Phaser 4` / `PixiJS`)
* **Texture Atlases:** Pack sprites and tiles into shared texture atlases (<= 2048x2048 on Tier 0-1) so WebGL/WebGPU auto-batches draw calls.
* **Bake Static Layers:** Render static tilemaps/backgrounds into cached `RenderTexture` layers instead of re-submitting hundreds of tiles every frame.
* **Object Pools:** Reuse Phaser `Group` / Pixi `Container` pools for bullets, particles, and enemies instead of `new Sprite()` / `destroy()` mid-combat.
* **Avoid Overdraw & Filter Thrashing:** Minimize overlapping full-screen blend modes and per-sprite blur/glow filters; apply filters to a single downscaled layer or bake glow into sprites.
