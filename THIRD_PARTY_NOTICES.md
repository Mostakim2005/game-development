# Third-Party Notices

This repository is a public multi-engine game development monorepo. Any third-party code, engine, library, or asset tracked in Git must be recorded below with its upstream license.

## Ships Inside the App

| Component / Asset | Source | License | Notes |
| --- | --- | --- | --- |
| Godot Engine 4.8 | https://godotengine.org/license | MIT | Runtime engine for `games/arena-tag/` and Godot-based micro-games |

*(All art in `games/arena-tag/` is procedurally generated in GDScript and all committed audio cues are synthesized by `games/arena-tag/tools/gen_audio.py`.)*

## Build / Test Only — Not Shipped

| Tool / Library | Source | License | Notes |
| --- | --- | --- | --- |
| Python 3 Standard Library | https://docs.python.org/3/license.html | PSF | Used by `scripts/validate-repo.py`, `scripts/report-ci-failure.py`, and `tools/fetch_assets.py` |

## Local-Only / Gitignored Provenance Policy

- `sandbox/`, `shared/assets/local/`, `**/local-assets/`, and `games/*/audio/local/` are gitignored.
- Downloaded third-party asset packs (e.g., via `tools/fetch_assets.py`), raw reference rips, and experimental third-party game clones stay local and are never distributed in this public repository.
- When promoting a modified open-source game from `sandbox/` to `remixes/<slug>/`, add a `PROVENANCE.md` (from `templates/PROVENANCE.md`) and record its upstream license in the tables above before committing.
