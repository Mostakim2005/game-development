# Arena Tag

Single-player third-person shooter vertical slice in **Godot 4.8** (GDScript). Clear an asphalt
paintball field, tag the runner, beat your time.

Started from a technical teardown of [chudshot.com](https://chudshot.com/) — see
`docs/REFERENCE_CHUDSHOT.md` for what that game does under the hood, and `docs/ENGINE_DECISION.md`
for why this repo is Godot instead of Unity, Unreal, Bevy or a browser engine.

## Status

Playable slice. Third-person over-the-shoulder camera with a hold-to-scope sight (RMB: zoom,
tight spread, slow move), travelling paintballs at 125 m/s with drop and distance falloff — no
hitscan — plus recoil climb, spread bloom while firing, a 20-round magazine and `R` reload.
Jumping has coyote time, a landing buffer, variable height and a landing dip. Movement sprint,
jump, AI runner with perception delay, burst fire with target leading, cover-aware steering and a
patrol/search sweep, loot drops on a tag, round timer, persisted best time, restart. The art is
**flat-shaded low-poly** — the field, shop, arcade deck, bunkers, trees, held marker and the masked
operative are all generated from faceted boxes, cylinders and spheres at load time, with no imported
meshes or textures (see `docs/ARCHITECTURE.md`).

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
| Click | Grab the mouse (starts play) |
| WASD | Move |
| Shift | Sprint |
| Space | Jump |
| Left mouse | Tag (travelling paintball) |
| Right mouse (hold) | Scope / aim down sights |
| R | Reload |
| Walk over a drop | Collect loot (weapon or medkit, heals) |
| Esc | Release mouse |
| Enter | Restart |

The cursor is never captured at boot: the first click grabs it, so alt-tabbing and probe runs cannot
trap the desktop pointer. The clock starts on your first movement, not on load.

### Audio

Every sound that ships in `audio/` is **synthesised from scratch** by `tools/gen_audio.py` (Python
stdlib, no samples): `tag_shot`, `tag_hit`, `hit_marker`, `enemy_down`, `footstep`, `player_hurt`.
The hit and tag-out cues are paint splats — a high-passed noise crack over a wet low body, a falling
tone and a thud — and the shot is a marker pop, not a firearm. Nothing is copied from another game,
so the repo is safe to publish and to ship.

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

# render real frames (scope, third-person, wide, close-up), needs a GPU
godot --path . --script res://tests/render_probe.gd
```

The smoke test boots the real main scene and asserts: both actors spawn, the player lands on the
floor, the enemy pathfinds toward the player and stays grounded, damage applies both ways, a fired
paintball travels and connects, firing spends one round, loot heals on pickup, reload refills the
magazine, and the enemy dies at zero health.

The render probe writes `.ci-logs/render_probe_scope.png` (through the scope),
`render_probe.png` (third-person), `render_probe_wide.png` (whole field) and
`render_probe_close.png` (the player figure, framed for judging the model). It also releases the
mouse so it cannot grab your cursor.

## Layout

```
project.godot          hand-maintained, reviewable text; input map lives in code
scenes/                main.tscn, player.tscn, enemy.tscn (hand-written, no editor round-trip)
scripts/               input_setup, lowpoly, arena, player, enemy, paintball, loot, hud, sound, main
audio/                 original synthesised wav cues
tools/                 gen_audio.py (regenerates audio/), import_local_audio.py (clip prep)
tests/                 smoke_test.gd, render_probe.gd, audio_sources.gd
docs/                  reference teardown, engine decision, architecture, decisions and traps
```

`scripts/lowpoly.gd` is the whole art kit: faceted box, cylinder and sphere generators, the
vertex-colour and paint materials, and the additive beam used by loot. `scripts/arena.gd` composes
the field out of it. `scripts/loot.gd` is the pickup: beam, ground ring, bob/spin, heal on touch.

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
3. Frame-time discipline over fidelity. Post-processing is budgeted, not stacked: SSAO and glow are
   tuned tight (see `docs/ARCHITECTURE.md :: Rendering`). Measure before adding more.
4. Verification claims need command output, not intentions.
