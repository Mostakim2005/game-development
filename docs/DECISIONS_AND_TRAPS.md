# Decisions and traps

Durable record of choices that were not obvious and of bugs that will bite again.

## D-001 — Engine: Godot 4.8, GDScript

Chosen over Unity, Unreal, Bevy and Babylon.js for this project's actual constraints: solo-scale
team, heavy AI-agent editing, no art pipeline, desktop first. Full comparison in
`docs/ENGINE_DECISION.md`.

GDScript over C# because it needs no .NET SDK, hot-reloads without a rebuild, and keeps the whole
project as text an agent can edit and diff. Revisit only if a system becomes compute-bound enough to
need C# or GDExtension.

## D-002 — No imported art; the look is procedural

The arena and every actor are generated from code: `scripts/brick.gd` (rounded boxes, studs, plastic
materials) and `scripts/arena.gd` (level composition in `_ready`). Consequences: zero asset pipeline,
zero import settings, tiny repo, and every visual change is a code review. Cost: the style is a
deliberate brick/ABS look, not realism. Reversible — a level can be replaced by a `.glb` import
without touching game logic.

`BoxMesh` was replaced by a hand-built chamfered box because a hard-edged cube has no highlight to
catch; the bevel is what reads as moulded plastic. **Do not** swap it back to `BoxMesh` for
convenience — it changes the entire look.

## D-003 — Utility steering instead of a navmesh

The enemy uses three probe rays and a desired-velocity composition, not `NavigationAgent3D`. Reason:
the arena is convex boxes and three probes solve it in ~30 lines with no bake step. **Upgrade
trigger:** the first time the enemy visibly wedges on a corner or a concave space, port to
`NavigationRegion3D` + `NavigationAgent3D`. Do not tune probe angles past that point.

## D-004 — Duck-typed damage

`take_damage(amount, position)` is called through `has_method`, not a shared base class or interface.
Keeps the two actors independent and makes destructible props trivial. **Risk:** a typo in a method
name fails silently. If damage sources grow past three, introduce a `Damageable` interface or a
`Hurtbox` area.

## D-005 — Audio is original, generated in-repo

The reference game ships two `.mp3` files as its entire sound design. Copying those into this repo
would put third-party recordings in git history and in anything built from it, so it was declined:
"publicly available" is not a redistribution licence, and a clipped excerpt is a derivative of the
original recording.

Instead `tools/gen_audio.py` synthesises six cues with the Python standard library. The two enemy
vocalisations use formant synthesis (glottal pulse train through parallel two-pole resonators for
F1/F2/F3) rather than plain tones, which is what makes them read as a voice instead of a beep.

**Override path for user-supplied audio:** `scripts/sound.gd :: _load_cue` checks
`res://audio/local/<name>.<ogg|wav|mp3>` first, then the synthesised file. `audio/local/` is
gitignored, so a clip whose licence is unclear can be used locally without entering the repo. If a
file is ever committed, record its source and licence in `THIRD_PARTY_NOTICES.md`.

## D-006 — Brick art style, batched hard

Chosen over realism and over a faceted "low-poly" look: bricks survive low budgets, read instantly at
distance, and every surface is a box, so the whole level can be generated without an art pipeline.
The cost that decides the implementation is draw calls, so:

- static bricks merge into **one** vertex-coloured `ArrayMesh`;
- every stud in the level is **one** `MultiMesh`;
- pillar courses are batched per (radius, height) into `MultiMesh`es.

Actors stay unbatched because hit flashes need per-instance materials. Budget: ~3-5 draw calls for
the world, a dozen for the minifig, a dozen for the view-model.

## D-007 — Click to play, never capture at boot

`player.gd :: _ready` used to call `Input.mouse_mode = MOUSE_MODE_CAPTURED`. That grabs the cursor
the moment any scene with a player is instantiated, including render probes, so a test run trapped
the desktop pointer in the window with no visible cursor. Capture now happens on the first click
(`player.gd :: _unhandled_input`, signals `captured` / `released`), and `main.gd` shows
"CLICK TO PLAY" until then. Probes additionally force the mouse visible.

## T-001 — Mouse capture warp kicks the camera

On the first frame after `Input.mouse_mode = MOUSE_MODE_CAPTURED`, the OS delivers one huge
`InputEventMouseMotion.relative` and the view snaps. Fixed by `player.gd :: _skip_motion`, which
drops exactly one motion event after capture. If the camera ever snaps on focus regain, check that
flag first.

## T-002 — Round clock must not start on noise

The clock originally started on `Input.get_vector(...) != 0` and on `is_action_just_pressed("fire")`.
It started itself in a headless render probe, and would also start from a stray event. Now it starts
on horizontal `velocity`, which only becomes non-zero when the player actually moves
(`main.gd :: _tick_clock`). Do not reintroduce input polling for gameplay state.

## T-003 — Autoloads do not run under `--script`

Test and probe scripts are `SceneTree` subclasses run with `--script`, so the `Controls` autoload
never executes and `InputMap` is empty. Every harness must register the actions it needs itself, and
must not rely on autoload singletons. Gameplay code that assumes an autoload will fail only in
tests, which is the most expensive place to notice.

## T-004 — `.tscn` files are hand-written

There is no editor round-trip in this workflow. Keep an eye on:
`load_steps` (resource count + 1, a hint only), `ExtResource`/`SubResource` id strings, and
`position`/`rotation` as plain vector properties. `godot --headless --path . --import` revalidates
the whole project and is the cheapest way to catch a malformed scene.

## T-005 — Verification without a window

`godot --headless --path . --script res://tests/smoke_test.gd` asserts gameplay in ~2 seconds.
`godot --path . --script res://tests/render_probe.gd` renders three frames to
`.ci-logs/render_probe{,_wide,_close}.png` and needs a GPU/window. Use the first in CI, the second when
judging a visual change. `.ci-logs/` is gitignored.

## T-006 — Audio playbacks leak at headless exit

Starting `AudioStreamPlayer` playback under the headless/dummy driver leaves `AudioStreamWAV` and
`AudioStreamPlaybackWAV` objects alive at shutdown (8 ObjectDB leaks, 4 resources "still in use").
`stop_all()` does not help. `sound.gd` therefore skips playback entirely when
`DisplayServer.get_name() == "headless"`. If audio ever stops working in a windowed build, check that
flag first — it is the only reason `play()` returns early.

## T-007 — Godot front faces are clockwise

`SurfaceTool` emits clockwise triangles as front-facing. The brick quads were first written
counter-clockwise, so every face was culled and the render showed the hollow inside of the boxes
(dark, washed-out geometry that looked like a lighting bug). `brick.gd :: _append_face` now emits
`a-c-b / a-d-c`. If brick geometry ever looks inside-out again, check winding before touching
materials or lights.

## T-008 — Sky sun disc renders as a dark blob

With `ProceduralSkyMaterial.sun_angle_max = 6` and the sun light at energy 2.35, the sky drew a soft
**dark** disc roughly 6° across (up-left of the first-person view). It survived disabling glow and
SSAO, and was traced by setting `sun_angle_max = 0` (blob gone). The disc buys nothing here — the
sun is not in frame — so `main.gd :: _build_environment` sets it to 0. If a visible sun is ever
wanted, add it as a mesh or fix the disc under ACES rather than re-enabling this value.

## T-009 — Procedural meshes have no collision

Moving from `BoxMesh` to generated meshes silently removed collision: the player spawned and fell
through the world ("player is standing on the floor" failed in the smoke test). `arena.gd` therefore
adds a `StaticBody3D` + `BoxShape3D`/`CylinderShape3D` per *logical* object (`:: _collider`,
`:: _collider_cylinder`), not per brick. Keep the two lists in sync: a visual brick with no collider
is decoration, a collider with no brick is an invisible wall.
