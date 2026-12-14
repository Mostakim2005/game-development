# Arena Tag

Single-player FPS vertical slice in **Godot 4.8** (GDScript). Clear a walled parking lot, tag the
runner, beat your time.

Started from a technical teardown of [chudshot.com](https://chudshot.com/) — see
`docs/REFERENCE_CHUDSHOT.md` for what that game does under the hood, and `docs/ENGINE_DECISION.md`
for why this repo is Godot instead of Unity, Unreal, Bevy or a browser engine.

## Status

Playable slice. Movement, sprint, jump, hitscan tagging, tracer, AI runner with perception delay and
cover-aware steering, round timer, restart. Programmer art by design.

## Run

```powershell
godot --path .                 # play
godot -e --path .              # open in the editor
```

Godot 4.8 is installed at `~\\.local\\bin\\godot.exe` and on `PATH`; registered as `godot` in the
ecosystem registry. No other dependency, no .NET SDK.

### Controls

| Input | Action |
| --- | --- |
| WASD | Move |
| Shift | Sprint |
| Space | Jump |
| Left mouse | Tag (hitscan) |
| Esc | Release mouse |
| R | Restart |

The clock starts on your first movement, not on load.

### Audio

Every sound that ships in `audio/` is **synthesised from scratch** by `tools/gen_audio.py` (Python
stdlib, no samples): `tag_shot`, `tag_hit` (enemy yelp), `hit_marker`, `enemy_down` (death groan),
`footstep`, `player_hurt`. The two enemy vocalisations are formant synthesis — a glottal pulse train
through three resonators — not sine beeps. Nothing is copied from another game, so the repo is safe
to publish and to ship.

```powershell
python tools/gen_audio.py                  # regenerate all cues
godot --headless --path . --import         # pick up the new files
godot --headless --path . --script res://tests/audio_sources.gd   # what is actually loaded
```

**Using your own files instead:** drop them in `audio/local/` (gitignored) using the names in
`audio/local/README.md`, for example `audio/local/enemy-hit.mp3` and `audio/local/enemy-ow.mp3`.
They take priority over the synthesised set, and never enter the repo. Provenance and licence stay
your call; `THIRD_PARTY_NOTICES.md` is where to record one you do want committed.

To prepare a raw clip for the mix — trim silence, mono, 44.1 kHz, peak to −1 dBFS:

```powershell
python tools/import_local_audio.py "C:\path\to\clip.mp3" hit    # cues: shot hit marker down step hurt
godot --headless --path . --import
```

## Verify

```powershell
# gameplay assertions, no GPU, ~2 s, exit code 0/1
godot --headless --path . --script res://tests/smoke_test.gd

# render one real frame to .ci-logs/render_probe.png, needs a GPU
godot --path . --script res://tests/render_probe.gd
```

The smoke test boots the real main scene and asserts: both actors spawn, the player lands on the
floor, the enemy pathfinds toward the player and stays grounded, damage applies both ways, a hitscan
shot connects, and the enemy dies at zero health.

## Layout

```
project.godot          hand-maintained, reviewable text; input map lives in code
scenes/                main.tscn, player.tscn, enemy.tscn (hand-written, no editor round-trip)
scripts/               input_setup, arena, player, enemy, hud, sound, main
audio/                 original synthesised wav cues
tools/                 gen_audio.py (regenerates audio/)
tests/                 smoke_test.gd, render_probe.gd
docs/                  reference teardown, engine decision, architecture, decisions and traps
```

## Docs

| Doc | Purpose |
| --- | --- |
| `docs/REFERENCE_CHUDSHOT.md` | Renderer, geometry, AI and performance tricks of the reference game. |
| `docs/ENGINE_DECISION.md` | Engine comparison and the reasoning behind Godot. |
| `docs/ARCHITECTURE.md` | Runtime tree, data flow, collision layers, extension points. |
| `docs/DECISIONS_AND_TRAPS.md` | Durable decisions (D-00x) and traps that will bite again (T-00x). |

## Non-negotiables

1. Everything stays text: no binary scenes, no editor-only assets, no generated blobs.
2. `godot --headless --path . --script res://tests/smoke_test.gd` must pass before any commit that
   touches gameplay.
3. Frame-time discipline over fidelity. No real-time shadows/AO additions without a measured win.
4. Verification claims need command output, not intentions.
