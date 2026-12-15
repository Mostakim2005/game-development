# Product Intent & Feature Map (`PRODUCT.md`)
Permanent source of truth for what this multi-engine game development monorepo must do and feel like.

## 1. Core Vision & User Experience Intent
* **What This Workspace Does:** Provides an AI-first, multi-engine game development lab for (1) trying out, modifying, and personalizing open-source indie games, and (2) building fast 1–2 week concept micro-games using the best-fit engine for each dimension and genre instead of forcing one engine to do everything.
* **Constitutional Principle (Reuse-First):** Always search for existing open-source games, starter kits, libraries, real-world visual/technical references, and free asset packs before writing custom code or art. Only build from scratch the parts that do not already exist.
* **Hardware & Performance Envelope:** Tuned for a **Ryzen 5 5600GT, 16 GB RAM, Vega 7 iGPU** — targeting locked **1080p 60 FPS**, under **2 GB** core local engine footprint, 100% free assets, JSON-driven modding, and standalone Windows `.exe` or web builds.

## 2. Active Features (Do Not Break)

### Arena Tag (Godot 4.8 Vertical Slice)
* **User Intention:** Playable first-/third-person tactical shooter slice in a suburban Community Center parking lot with destructible cars, AK-74 ballistics, diegetic bodycam HUD, visual-cone AI runner, and synthesized audio.
* **Visual / UI Behavior:** Flat-shaded low-poly 3D running at 60+ FPS on Vega 7; click-to-capture mouse, `V` FP/TP toggle, `Ctrl+WASD` combat roll, `R` reload.
* **Verified By:** `godot --headless --path games/community-center-shooter --script res://tests/smoke_test.gd`

### Manifest-Driven Free Asset Fetcher
* **User Intention:** Keep the public GitHub repo small and license-clean while making free CC0/MIT asset packs (Kenney, Quaternius, Poly Haven) one command away.
* **Visual / UI Behavior:** CLI lists and downloads packs into gitignored `shared/assets/local/`.
* **Verified By:** `tools/fetch_assets.py :: main` (`python tools/fetch_assets.py --list`)

### Repository Hygiene & Anchor Validator
* **User Intention:** Automatically catch UTF-8 BOMs, invalid JSON, broken `file :: symbol` doc anchors, and accidental commits of disposables or secrets locally and on GitHub Actions.
* **Visual / UI Behavior:** Zero-dependency Python CLI returning exit code 0 on clean repos.
* **Verified By:** `scripts/validate-repo.py :: main` (`python scripts/validate-repo.py`)

## 3. Planned Features & Wishlist

### Multi-Engine Micro-Game & Remix Pipeline
* **User Intention:** Prototype across Turn-Based Tactics, 2D Top-Down Shooters/Platformers, 3D Low-Poly Shooters, 3D Sports/Wrestling/Racing, Dialogue-Heavy RPGs/Story Adventures, Grand Strategy, and Management/Tycoon sims, plus promote personalized open-source remixes from `sandbox/` into `remixes/`.
