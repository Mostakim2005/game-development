# Project Operating Instructions (`AGENTS.md`)
> **Scope:** Repo-specific facts only (inherits universal workflow from global `AGENTS.md` — never duplicate it here).

## 1. Run & Recover (Quickstart for Humans & Low-Quota Models)
* **Run Arena Tag (Godot 4.8):** `godot --path games/arena-tag` (editor: `godot -e --path games/arena-tag`)
* **Verify Arena Tag Headless:** `godot --headless --path games/arena-tag --script res://tests/smoke_test.gd`
* **List / Fetch Free Shared Asset Packs:** `python tools/fetch_assets.py --list` | `python tools/fetch_assets.py --fetch <pack-id>`
* **Validate Repo Hygiene & Anchors:** `python scripts/validate-repo.py`
* **If Broken:** Run `python scripts/validate-repo.py` first; check Section 6 traps below and `docs/DECISIONS_AND_TRAPS.md` before changing code.

## 2. Constitutional Principle — Reuse-First / Don't Reinvent the Wheel
Before writing code for any new game, remix, or major feature, **ALWAYS** run this 3-Step Pre-Flight:
1. **Consult the Engine Playbook:** Check `docs/modules/engine-guide.md` to match Dimension (2D / 2.5D / 3D / Text-UI) + Genre + AI-friendliness + Vega 7 1080p 60 FPS budget. Never force one engine to do everything.
2. **Search Before Building:** Search Google, GitHub, itch.io, Godot Asset Library, and npm for existing open-source games, starter kits, libraries, plugins, or real-world visual/technical references (e.g., real-life firearms, vehicles, physics kits) to reuse, fork, or adapt. Only build from scratch the parts that do not already exist.
3. **Check Shared & Free Assets First:** Check `shared/assets/` and `shared/assets/manifest.json` (`tools/fetch_assets.py`) plus Kenney, Quaternius, Mixamo, Poly Haven, and itch.io before creating custom art/audio. Keep raw rips or unclear-license references strictly inside gitignored `sandbox/` or `*/local-assets/`.

## 3. Repository Identity & Stack
* **Project Name:** Game Development
* **Verification Mode:** `[GitHub-First (Remote Configured)]` — Public repo at `https://github.com/Mostakim2005/game-development`
* **Target Hardware Profile:** Ryzen 5 5600GT, 16 GB RAM, Vega 7 iGPU (locked 1080p 60 FPS, <2 GB core local engine footprint)
* **Tier 1 Engines:** Godot 4.8 (`~\.local\bin\godot.exe`, GDScript) + TypeScript / HTML / CSS with Phaser 4 (2D), Three.js / Babylon.js (3D), and Neutralinojs for lightweight `.exe` packaging
* **Tier 2 Specialist Engines (On Demand):** LÖVE / Love2D (Lua), Raylib (C/Go/Python), Ebitengine (Go), Ren'Py (Python)
* **Shared Libraries & Local Ports:** `godot` registered in `ecosystem-registry.json`; no persistent local ports required.
* **Integrates With:** None

## 4. Verification & Build Commands
* **Structure, UTF-8 & Anchor Hygiene:** `python scripts/validate-repo.py`
* **Asset Manifest Check:** `python tools/fetch_assets.py --list`
* **Arena Tag Headless Smoke Test:** `godot --headless --path games/arena-tag --script res://tests/smoke_test.gd`
* **Arena Tag Visual Render Probe (GPU):** `godot --path games/arena-tag --script res://tests/render_probe.gd`
* **Doc Impact Check:** `python "%USERPROFILE%\.agent-framework\skills\repo-sync\scripts\doc_graph.py" impact --git-diff .`

## 5. Repository Layout
* `games/` — Original micro-games & vertical slices, each self-contained with its own engine and `game.json` (e.g., `games/arena-tag/`)
* `remixes/` — Tracked personalized/modified open-source games promoted from `sandbox/`, each requiring `PROVENANCE.md`
* `sandbox/` — Gitignored local-only try-out area for cloning third-party games and raw experiments
* `shared/assets/` — Universal engine-agnostic assets (`.glb`, `.png`, `.wav`, Tiled/LDtk, `data/*.json`), `manifest.json`, and gitignored `shared/assets/local/`
* `templates/` — `GAME_BRIEF.md` and `PROVENANCE.md` starter templates
* `tools/` — Workspace utilities (`fetch_assets.py`)
* `scripts/` — Agents Framework `validate-repo.py` and `report-ci-failure.py`
* `docs/` — `PRODUCT.md`, `ARCHITECTURE.md`, `DECISIONS_AND_TRAPS.md`, and `modules/engine-guide.md`

## 6. Critical Trap Warnings (1-Line Pointers)
*(Full rationale lives in `docs/DECISIONS_AND_TRAPS.md` and `games/arena-tag/docs/DECISIONS_AND_TRAPS.md`.)*
* **Public Repo Hygiene:** Never commit `sandbox/`, `shared/assets/local/`, `**/local-assets/`, or `games/*/audio/local/` — keep unlicensed/raw reference rips local.
* **Repo-Root-Relative Anchors:** `scripts/validate-repo.py` resolves `file :: symbol` anchors in root `docs/` and `AGENTS.md` from the repo root (use `games/arena-tag/scripts/main.gd :: _ready`, not bare game-local paths).
* **1-Game-1-Runtime Rule:** Share universal assets (`.glb`, `.png`, `.wav`, `.json`) across engines, but never embed two game engines inside one runtime.

<!-- gitnexus:start -->
# GitNexus — Code Intelligence

This project is indexed by GitNexus as **Game Development** (24 symbols, 22 relationships, 0 execution flows).

> Index stale? Run `node .gitnexus/run.cjs analyze --index-only` from the project root — it auto-selects an available runner. No `.gitnexus/run.cjs` yet? Bootstrap with `npx`, `bunx`, or `pnpm dlx` — e.g. `bunx gitnexus@latest analyze` (npm 11 npx crash; #1939).

## Always Do

- **MUST run impact before editing.** Use `impact({target: "symbolName", direction: "upstream"})` or `node .gitnexus/run.cjs impact "symbolName" --direction upstream --repo .`; report callers, processes, and risk. Never substitute grep for graph analysis.
- **MUST analyze graph changes before committing.** Use `detect_changes({scope: "all"})` (MCP) or `node .gitnexus/run.cjs detect-changes --scope all --repo .` (CLI fallback). `partial: true` or `truncated: true` is not a clean check — a zero means unseen, not unaffected; re-run it. For regression review: `detect_changes({scope: "compare", base_ref: "main"})` or `node .gitnexus/run.cjs detect-changes --scope compare --base-ref "main" --repo .`.
- MUST warn on HIGH/CRITICAL `risk` pre-edit; never use `riskSharedAxes` to waive a HIGH/CRITICAL `risk` warning. Compare File/symbol: MCP File omits axes; Graph-RAG expands File.
- **MUST treat `risk: UNKNOWN` as unresolved, not as low.** An empty caller set is not evidence the symbol is unused — it can also mean the callers are not resolvable by the index (plain-object property access, dynamic dispatch, cross-language calls). `impact` pairs `UNKNOWN` with a `riskNote` saying so. Confirm with a text search before treating the symbol as safe to change or delete; do not proceed on the strength of a zero.
- **MUST use `query({search_query: "concept"})` for concepts/flows, `context({name: "symbolName"})` for a named symbol, or `impact` for blast radius, on read-only callers, dependencies, imports, or execution flow.** Graph first; text search only for empty/`UNKNOWN`/literals.
- For security review, `explain({target: "fileOrSymbol"})` lists taint findings (source→sink flows; needs `analyze --pdg`).

## Never Do

- NEVER edit a function, class, or method before MCP/CLI impact analysis.
- NEVER ignore HIGH or CRITICAL risk warnings from impact analysis, and never read `UNKNOWN` as an all-clear — it means the walk could not answer, which is the one verdict that requires confirming by other means.
- NEVER rename symbols with find-and-replace — use `rename` which understands the call graph.
- NEVER commit before MCP/CLI graph change analysis.

## Resources

| Resource | Use for |
| --- | --- |
| `gitnexus://repo/Game Development/context` | Codebase overview, check index freshness |
| `gitnexus://repo/Game Development/clusters` | All functional areas |
| `gitnexus://repo/Game Development/processes` | All execution flows |
| `gitnexus://repo/Game Development/process/{name}` | Step-by-step execution trace |

## CLI

| Task | Read this skill file |
| --- | --- |
| Understand architecture / "How does X work?" | `.claude/skills/gitnexus-exploring/SKILL.md` |
| Blast radius / "What breaks if I change X?" | `.claude/skills/gitnexus-impact-analysis/SKILL.md` |
| Trace bugs / "Why is X failing?" | `.claude/skills/gitnexus-debugging/SKILL.md` |
| Rename / extract / split / refactor | `.claude/skills/gitnexus-refactoring/SKILL.md` |
| Tools, resources, schema reference | `.claude/skills/gitnexus-guide/SKILL.md` |
| Index, status, clean, wiki CLI commands | `.claude/skills/gitnexus-cli/SKILL.md` |

<!-- gitnexus:end -->
