# Game Development

Working repository for a browser-first or desktop FPS/TPS shooter project, starting from a
technical teardown of [chudshot.com](https://chudshot.com/) as the reference point.

## Status

- Repository: initialized locally on `main`, no remote configured.
- Engine: **not yet chosen** — see `docs/ENGINE_DECISION.md`.
- Code: none yet. This repo currently holds analysis only.

## Docs

| Doc | Purpose |
| --- | --- |
| `docs/REFERENCE_CHUDSHOT.md` | What Chud Shot actually is under the hood: renderer, geometry, AI, performance tricks. |
| `docs/ENGINE_DECISION.md` | Engine comparison for an FPS/TPS built with heavy AI-agent assistance, plus the recommendation. |

## Constraints carried into every decision

1. Small art budget — no character sculpting pipeline, no mocap, no AAA asset store dependency.
2. Frame-time discipline matters more than visual fidelity.
3. Everything must be editable by an AI coding agent: text-based scene/asset formats, CLI build and
   test loop, no binary blobs that only a GUI editor can touch.
4. Shooter fundamentals: hitscan/projectile tagging, line-of-sight AI, stable aim feel, netcode if
   multiplayer is ever on the table.
