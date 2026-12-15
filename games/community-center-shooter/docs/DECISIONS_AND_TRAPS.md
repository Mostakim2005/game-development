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

The arena and every actor are generated from code: `scripts/lowpoly.gd` (faceted boxes, cylinders,
spheres, flat-shaded paint materials) and `scripts/arena.gd` (level composition in `_ready`).
Consequences: zero asset pipeline, zero import settings, tiny repo, and every visual change is a code
review. Cost: the style is a deliberate flat-shaded low-poly look, not realism. Reversible — a level
can be replaced by a `.glb` import without touching game logic.

`BoxMesh` was replaced by a hand-built faceted box because a smooth cube has no facet breaks to read
at distance; the flat per-face normal is what makes a shape look cut rather than extruded. **Do not**
swap it back to `BoxMesh` for convenience — it changes the entire look.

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

Instead `tools/gen_audio.py` synthesises six cues with the Python standard library. `tag_hit` and
`enemy_down` are paint splats: a bright high-passed noise crack over a low-passed wet body, a falling
tone and a low thud, so the hit reads as a paintball impact rather than a firearm or a voice.

**Override path for user-supplied audio:** `scripts/sound.gd :: _load_cue` checks
`res://audio/local/<name>.<ogg|wav|mp3>` first, then the synthesised file. `audio/local/` is
gitignored, so a clip whose licence is unclear can be used locally without entering the repo. If a
file is ever committed, record its source and licence in `THIRD_PARTY_NOTICES.md`.

## D-006 — Low-poly style, one merged mesh

Chosen over realism, over pixel art, and over the earlier brick look. Faceted flat-shaded primitives
read instantly at distance, carry a saturated cartoon palette, and every surface is still a box or a
drum, so the whole level generates without an art pipeline. The cost that decides implementation is
draw calls, so:

- the field merges into **one** vertex-coloured `ArrayMesh` (fences, shop, deck, bunkers, trees,
  paint splats and all);
- primitive meshes and materials are cached by size/colour in `lowpoly.gd` static dictionaries;
- actors stay unbatched because hit flashes need per-instance materials.

Budget: ~2 draw calls for the world, a dozen for the operative, a dozen for the view-model. The sky is
one generated `NoiseTexture2D`, not a shipped image.

The layout follows the reference: an asphalt paintball field, plywood perimeter fence, a shop with a
counter and shelves, a raised arcade deck, inflatable bunkers and a tree line outside the fence. Loot
on death (a weapon and a medkit) is original to this project, not from the reference.

## D-007 — Click to play, never capture at boot

`player.gd :: _ready` used to call `Input.mouse_mode = MOUSE_MODE_CAPTURED`. That grabs the cursor
the moment any scene with a player is instantiated, including render probes, so a test run trapped
the desktop pointer in the window with no visible cursor. Capture now happens on the first click
(`player.gd :: _unhandled_input`, signals `captured` / `released`), and `main.gd` shows
"CLICK TO PLAY" until then. Probes additionally force the mouse visible.

## D-008 — Vega 7 performance preset, Community Center layout, AK-74 & FP/TP toggle

To match `chudshot.com`'s overcast suburban parking lot look while staying locked at 60+ FPS on a
Vega 7 iGPU:
- `project.godot` uses FXAA (`screen_space_aa=1`, `msaa_3d=0`) and `main.gd :: _build_environment`
  disables real-time SSAO and glow, replacing AO with baked low-poly contact-shadow slabs under
  parked cars, dumpsters, and crates (`arena.gd`).
- `player.gd` defaults to First-Person (`first_person = true`) with a gloved AK-74 viewmodel
  attached to `camera`, and toggles to Third-Person over-the-shoulder via `V` (`toggle_view`).
- `paintball.gd` supports `is_bullet = true` (450 m/s amber tracer streaks, 30-rd mag, 600 RPM,
  bullet-hole chips + spark bursts) while keeping the `paintball` group and `struck` signal contract.
- `sound.gd` adds a looping `ambient_street.wav` track with `[M]` SFX and `[B]` ambient toggles,
  preserving `audio/local/` drop-in overrides.

## D-009 — Bodycam realism, tactical movement, and human larper AI

- **Diegetic Bodycam HUD (`hud.gd`, `player.gd`):** No crosshair, no concrete player health bar,
  and no numeric ammo counter. Missing health drives a radial crimson vignette + wounded aim shake;
  emptying the 30-rd magazine jams with a metallic `dry_fire` click until the player presses `R`.
  End-of-round shows a centered modal with clickable **Try Again** and **Quit** buttons.
- **Tactical movement (`player.gd`):** `C` crouch, `Z` prone, `Shift` sprint, `Shift+C` directional
  combat roll, and `Shift+A`/`Shift+D` lateral combat rolls, all dynamically adjusting capsule height,
  camera height/roll, and recoil/spread multipliers.
- **Human "wannabe tactical larper" enemy (`enemy.gd`):** Human low-poly model (cap, sunglasses,
  beard, casual sleeves, oversized tan plate carrier, cargo pants, AK rifle) emerging from the side
  of the Community Center into a denser 10-car lot, with amateur tactical mistakes (14-rd fumble
  reloads, panic spray on hit, occasional tacticool crouch-pause).

## D-010 — Destructible cars, Ctrl+WASD roll, visual-cone multi-side AI & vocal cues

- **Destructible vehicles (`destructible_car.gd`):** Every parked car has independent duck-typed
  `PartHitbox` colliders on layer 1: translucent glass windows (shatter + free collider so bullets
  and vision pass through the cabin), 4 tires (pop + deflate + drop/tilt car), and body panels
  (metal ping, progressive scorch, hood pop-off, lightweight low-poly smoke).
- **Controls (`player.gd`):** Combat roll moved to `Ctrl + WASD` so `Shift` is exclusively Sprint.
- **Visual-cone AI & multi-side spawns (`enemy.gd`, `main.gd`):** Enemy spawns randomly from left,
  right, or rear sides of the Community Center, patrols waypoints while visually scanning with a
  ~124° forward FOV cone (no omniscience at spawn), and only engages on visual sighting or gunshot.
- **Audio & Feedback (`gen_audio.py`, `hud.gd`):** Formant-synthesized vocal hit/death cues
  (`tag_hit`, `enemy_down`) plus `glass_break`, `tire_pop`, `metal_hit`; HUD flashes `"KIRKED HIM"`
  on wound and `"HE WAS KIRKED"` on kill.

## D-011 — All 3 AK variants, Bodycam lens shader & free-aim deadzone

- **AK Variants (`ak_variants.gd`, keys `1`/`2`/`3`):** Physically distinct Classic AK-74 (90° gas
  block, slotted 2-chamber brake, bakelite mag, palm-swell handguard, stock lightening cuts),
  Historical AK-47/AKM (45° gas block, slant brake, deeply curved steel mag, heavier 7.62mm damage),
  and Modern Tactical AK-74M (black polymer, railed handguard, foregrip, glowing red-dot optic),
  with optional `res://assets/models/weapons/<slug>.glb` drop-in overrides.
- **Bodycam Package (`shaders/bodycam.gdshader`, `player.gd`, `hud.gd`):** Single-pass Vega 7–safe
  fisheye/chromatic-aberration/grain/vignette lens shader (toggleable via `F`), live `● REC BODYCAM`
  timestamp overlay, and first-person free-aim deadzone + organic weapon lag.
- **Anatomical Low-Poly Upgrades (`lowpoly.gd`, `enemy.gd`, `destructible_car.gd`):** Added
  `LowPoly.tapered_cylinder` for anatomically tapered human limbs and gun barrels, plus front
  grilles and side mirrors on destructible cars.

## D-012 — Kirked Rebrand, Community Center Defense, Modes, Peek, Optics & PBR/FSR2 Stack

- **Display Title & Launcher:** Renamed display title to **Kirked** (`project.godot`, `game.json`)
  while keeping the generic `games/community-center-shooter/` folder slug; added Mortal Kombat–style announcer
  cues (`announce_start`, `announce_win` with `audio/local/` overrides and `sound.gd :: cue_length`).
- **Community Center Defense & Modes (`arena.gd`, `ally.gd`, `enemy.gd`, `main.gd`):** Opened a
  walkable interior Community Center lobby sheltering 3 friendly allies (`collision_layer = 8`,
  friendly-fire detection via `paintball.gd :: from_player`). Added **Kirk Once** (single enemy
  speedrun) and **Kirk Many Times** (staggered multi-enemy wave survival) plus selectable **AI Skill**
  (`Easy` / `Normal` / `Hard`).
- **Tactical Peek & Optics (`player.gd`, `ak_variants.gd`, `hud.gd`):** Added `Q`/`E` lateral peek
  with wall-clip raycast and angled weapon cant, plus `[O]` selectable sights (`IRON`, `RED DOT`,
  `HOLO`, `ACOG 2.5x`) with 3D mounted optics and per-optic ADS zoom/reticles.
- **Settings, PBR & Low-CPU Stack (`settings_manager.gd`, `tools/fetch_pbr_assets.py`):** Added
  `[Tab]` Settings (Resolution `720p/900p/1080p`, Windowed/Fullscreen, FPS Cap `30/60/90/120`,
  Graphics `Low/Medium/High`, `FSR 2`), 60 Hz physics, `MultiMeshInstance3D` bollard batching,
  LOD distance culling, and CC0 Poly Haven 1K PBR textures, overcast HDRI, and `.gltf` props in
  gitignored `assets/local/`.

## D-013 — Local Asset Staging, 5-Weapon Loadout, Kenney World, Tactical AI & GoldGdt Movement

- **Repeatable Local Staging (`tools/stage_local_assets.py`):** Copies curated `.glb` weapons,
  `ally.glb`, Kenney `car-kit` vehicles, Kenney suburban/commercial buildings, and Kenney audio
  `.ogg` cues from `shared/assets/local/` into gitignored `assets/local/` and `audio/local/`
  without ever overwriting existing user audio overrides. All scripts keep procedural fallbacks so
  clean CI clones pass `smoke_test.gd`.
- **5-Weapon Loadout & Suppressor (`ak_variants.gd`, `player.gd`, `input_setup.gd`):** Added
  `4` (Remington 31 12ga multi-pellet shotgun), `5` (SCAR-H 7.62 NATO), `[X]` toggleable
  suppressor (quieter shot, 18 m vs 45 m enemy hearing radius, 15% less recoil), and auto-normalized
  `.glb` weapon loading with `AnimationPlayer` triggers.
- **Vega 7 Draw-Call Cut & World Dressing (`destructible_car.gd`, `arena.gd`, `ally.gd`):** Swapped
  12 procedural 30-part cars for Kenney `.glb` shells while keeping independent glass/tire/body
  `PartHitbox` colliders, added rigged `ally.glb` + Kenney suburban/commercial skyline (no shadow
  cost, 120 m visibility range), and capped smoke puffs.
- **Tactical AI & GoldGdt Movement (`enemy.gd`, `player.gd`, `arena.gd`):** Added `NavigationRegion3D`
  + `NavigationAgent3D` (guarded out of headless mode) blended with 3-ray steering, explicit
  `AIState` (`PATROL`, `ADVANCE`, `FLANK`, `ENGAGE`, `TAKE_COVER`, `BREACH`, `RELOAD`), Mixamo
  state-driven animations, Source/CS ground friction + counter-strafe accuracy, and 3P death pull-back.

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

## T-007 — Godot front faces are clockwise, and box corners must follow the face

`SurfaceTool` emits clockwise triangles as front-facing. Faces were first written counter-clockwise,
so every face was culled and the render showed the hollow inside of the boxes. `lowpoly.gd :: _tri`
and `:: _quad` now flip winding by testing the normal against the shape centre, which removes that
class of bug for generated primitives.

The face **corner order** is a separate trap. `lowpoly.gd :: append_box` lists each quad's four
corners; listing them out of sequence (e.g. `[0,3,2,1]` on `-Z`) still produces four corners, so
nothing errors — it produces two triangles that cross the face diagonally and fold through the box.
In the render that reads as **black triangular shards** across flat surfaces, easy to misdiagnose as
shadow acne. If flat surfaces ever go black again, dump the mesh and check that each face's corners
form a rectangle in order before touching lights or materials.

## T-008 — Sky sun disc renders as a dark blob

With `ProceduralSkyMaterial.sun_angle_max = 6` the sky drew a soft **dark** disc roughly 6° across,
visible up-left of the first-person view. It survived disabling glow and SSAO, and was traced by
setting `sun_angle_max = 0` (blob gone). The disc buys nothing here, so `main.gd :: _build_environment`
keeps it at 0. If a visible sun is ever wanted, add it as a mesh or fix the disc under ACES rather
than re-enabling this value.

Cloud cover has a related trap: `ProceduralSkyMaterial.sky_cover` multiplies in a texture mask, and a
plain `NoiseTexture2D` is opaque everywhere, so the first attempt covered the whole sky in white haze.
The fix is a `Gradient` colour ramp on the noise with alpha 0 below ~0.56, which turns the noise into
puffs.

## T-009 — Procedural meshes have no collision

Moving from `BoxMesh` to generated meshes silently removed collision: the player spawned and fell
through the world ("player is standing on the floor" failed in the smoke test). `arena.gd` therefore
adds a `StaticBody3D` + `BoxShape3D`/`CylinderShape3D` per *logical* object (`:: _collider`,
`:: _collider_cylinder`), not per surface. Keep the two lists in sync: a visual box with no collider
is decoration, a collider with no surface is an invisible wall.
