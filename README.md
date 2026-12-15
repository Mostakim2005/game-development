# Game Development

AI-first, multi-engine game development monorepo built around a **Reuse-First** workflow: pick the right engine per game type, reuse existing open-source games, libraries, and free assets, and only build from scratch what does not already exist.

## Quickstart

```powershell
# Play Arena Tag (Godot 4.8 vertical slice)
godot --path games/community-center-shooter

# Run Arena Tag headless smoke test
godot --headless --path games/community-center-shooter --script res://tests/smoke_test.gd

# List / fetch free CC0 asset packs into gitignored shared/assets/local/
python tools/fetch_assets.py --list
python tools/fetch_assets.py --fetch kenney-ui-pack

# Run repo hygiene, UTF-8, JSON, and doc anchor validation
python scripts/validate-repo.py
```

## Repository Layout

| Path | Purpose |
| --- | --- |
| `games/` | Original micro-games & vertical slices (starts with `games/community-center-shooter/`) |
| `remixes/` | Tracked personalized open-source games promoted from `sandbox/` (each with `PROVENANCE.md`) |
| `sandbox/` | Gitignored local-only try-out area for cloning third-party games and raw experiments |
| `shared/assets/` | Universal engine-agnostic assets (`.glb`, `.png`, `.wav`, Tiled/LDtk, `.json`) + `manifest.json` |
| `templates/` | Starter `GAME_BRIEF.md` and `PROVENANCE.md` templates |
| `tools/` | Workspace utilities (`fetch_assets.py`) |
| `scripts/` | Agents Framework validators (`validate-repo.py`, `report-ci-failure.py`) |
| `docs/` | Canonical product intent, architecture, decisions/traps, and the living Engine Playbook |

## Key Docs

- `docs/PRODUCT.md` — Vision, hardware targets (Ryzen 5 5600GT / 16 GB RAM / Vega 7 iGPU), and active features
- `docs/ARCHITECTURE.md` — Multi-engine monorepo architecture, asset portability, and headless verification contract
- `docs/DECISIONS_AND_TRAPS.md` — Workspace-level architectural decisions and engineering traps
- `docs/modules/engine-guide.md` — **Living Engine & Game-Type Playbook** (Tier 1/2/3 engines, Dimension × Genre matrix, Remix rubric, and free asset directory)
- `AGENTS.md` — Repo-specific AI operating rules and mandatory Reuse-First 3-Step Pre-Flight
