# Free-Asset, AI-3D & Stylized-Tactical Visual Hygiene

Free packs (Kenney, Quaternius) are usually lean, but raw AI-generated 3D meshes (Meshy, Tripo) and Mixamo rigs will destroy iGPU frame rates if dropped straight into a scene.

## 1. AI-3D Retopology & Decimation Gate (Meshy / Tripo)
Raw AI 3D meshes often ship with 30k-100k uneven triangles that break skinning and choke UHD/Vega 7 iGPUs. Before importing into Godot or Web, remesh/decimate (Meshy Remesh or Blender Decimate):
* **Props / Crates / Cover:** `200-1,000` triangles (triangle topology).
* **Tactical Characters / Weapons:** `1,500-4,500` triangles (quad topology at joints so limbs bend cleanly).
* **Detail Baking:** Bake high-poly dents, bolts, and surface detail onto a single **Normal Map** instead of keeping dense geometry.

## 2. Mixamo Skeleton Pruning & Animation Scaling
* **Bone Pruning:** Standard Mixamo humanoid rigs include ~65 bones (~30 just for fingers). Strip finger and toe bones down to **`18-22` core bones** for bots, crowds, and isometric units to cut GPU skinning cost dramatically with zero visible loss at gameplay distance.
* **Animation LOD (Throttling):** Update skeletal animations at `60 FPS` for close enemies, `20-30 FPS` for mid-range enemies, and `10-15 FPS` for distant enemies (beyond ~40m).
* **Vertex Animation Textures (VAT) for Crowds:** For 200-300+ homogeneous crowd/army units (RTS / *Foxhole*-style waves), bake walk/shoot loops into a VAT and render via one `MultiMeshInstance3D` / `InstancedMesh` draw call with zero CPU skinning. *(Scope caveat: keep skeletal rigs with pruned bones + animation LOD for hero/close tactical fighters that need aim/IK blending.)*

## 3. ORM Texture Channel Packing
* Pack **Ambient Occlusion (R)**, **Roughness (G)**, and **Metallic (B)** into a single **ORM** texture to cut texture memory and GPU texture reads by 66%.
* **Compression Caveat:** Compress ORM maps with **BC7 / BPTC** (desktop) or **KTX2 / UASTC** (web). Avoid lossy BC1/DXT1 on ORM maps, as 5-6-5 color endpoints can bleed across channels and create blocky metallic artifacts.

## 4. Stylized-Tactical Visual Tricks (*Valorant* / *Fortnite* / *Foxhole* Look on iGPUs)
* **Silhouette Readability:** Keep backgrounds slightly desaturated and lower-contrast while giving characters a cheap **Fresnel Rim Light** shader and crisp ground contact.
* **Fake Volumetric Smoke:** Avoid real volumetric fog on iGPUs. Build tactical smoke from 8-12 overlapping low-poly icospheres or camera-facing billboards with scrolling noise and **Soft Depth Fade** where smoke meets geometry.
* **Blob Shadow Decals:** Disable real-time shadow casting on distant bots, debris, and grass; project a tiny dark blob-shadow decal beneath feet/wheels (supported even in Godot 4.8 Compatibility renderer).
* **HLOD via Visibility Ranges:** Group blocks of 15-20 static buildings or bunker complexes into one merged low-poly proxy mesh and swap via `visibility_range_begin` / `visibility_range_end` beyond ~70-100m.
* **Baked Curvature & Edge Wear:** Bake subtle bright edge highlights and dark crevice dirt into the base **Albedo** texture of guns, vehicles, and crates so low-poly assets read crisply even with shadows disabled.
