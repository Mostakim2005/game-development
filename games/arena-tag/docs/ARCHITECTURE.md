# Architecture

Single-player first-/third-person tactical shooter vertical slice in Godot 4.8, GDScript only.
One main scene, one suburban Community Center parking lot, one AI runner, an AK-74 variant with
450 m/s tracer bullets, and a round timer.

## Why the shape is flat

Everything is instantiated from `scripts/main.gd :: _ready` instead of a deep `.tscn` tree. That
keeps each system in exactly one file, so an agent can read the whole game without walking a scene
hierarchy, and it keeps the diff for any change local.

## Runtime tree

```
Main (Node3D)                      scripts/main.gd      environment, wiring, round clock, best time
├── WorldEnvironment                                    sky + clouds, fog, ACES, SSAO, glow
├── DirectionalLight3D (sun)                            shadows
├── DirectionalLight3D (fill)                           no shadows, lifts dark faces
├── Arena (Node3D)                 scripts/arena.gd     builds the field + colliders in _ready
│   ├── Field (MeshInstance3D)                          one merged vertex-coloured mesh
│   ├── OmniLight3D (shop lamp)                         warm interior light
│   ├── Label3D (PAINT SHACK)                           shop sign
│   └── @StaticBody3D × N                               plain box/cylinder colliders
├── HUD (CanvasLayer)              scripts/hud.gd       timer, best time, bars, ammo, scope, hit marker
├── Sound (Node)                   scripts/sound.gd     8-voice pool over 6 cues
├── Player (CharacterBody3D)       scripts/player.gd    third-person movement, scope, recoil, paintballs
│   └── Head/Spring/Camera         scenes/player.tscn   SpringArm3D (world layer only) over the shoulder
│   └── Rig                        built in code        low-poly figure, marker + scope, walk/jump/fall
└── Enemy (CharacterBody3D)        scripts/enemy.gd     perception, steering, burst fire, loot drop
    └── Rig                        built in code        low-poly operative, marker, walk/fall
Paintball (Node3D, transient)      scripts/paintball.gd swept-ray projectile, drop, falloff, headshots
```

## Rendering

The look is flat-shaded low-poly, all generated in `scripts/lowpoly.gd`:

- `box`, `cylinder`, `sphere` emit **faceted** primitives with one normal per face and no vertex
  sharing, so every form reads as a cut facet instead of a smooth surface.
- Static geometry merges: `arena.gd` appends every wall, bunker, shop board and tree crown into one
  vertex-coloured `ArrayMesh` with one material, so the whole field is ~1 draw call.
- Actor parts stay separate `MeshInstance3D`s because hit flashes need per-instance materials.
- Materials: `paint(color)` / `vertex_paint()` — roughness 0.62, metallic 0, a low rim so edges catch
  light. Vertex colour is sRGB.
- Primitive caches are keyed by size, so repeated bunkers and trees reuse one mesh. `LowPoly` is a
  `RefCounted` with static caches; they survive the level and reset with the process.

Lighting is an overcast-warm suburban daylight rig (warm sun + cool fill + pale sky ambient,
ACES tonemap, muted saturation). For Vega 7 iGPU performance, `project.godot` uses FXAA
(`screen_space_aa=1`, `msaa_3d=0`) and `main.gd :: _build_environment` disables real-time SSAO
and glow, relying instead on crisp directional shadows and baked dark ground contact-shadow slabs
under parked cars, dumpsters, and crates (`arena.gd`). The sky is a `ProceduralSkyMaterial` with
cloud cover from a runtime `NoiseTexture2D` and a gradient ramp.

**Trap:** every generated box face must list its corners in winding order. `lowpoly.gd :: append_box`
uses `[0,1,3,2]`, `[0,1,5,4]`, `[0,2,6,4]` and friends; the wrong order produces a twisted diagonal
face, which the lighting reads as a black shard. See `T-007`.

## Data flow

- `player.fired(origin, direction)` → `main._on_player_fired` → `enemy.ai_hears(origin)`. This is the
  only information the enemy gets from the player's gun. Sound is a position, not a tracking beacon.
- `player.health_changed` / `enemy.health_changed` → `hud.set_player_health` / `hud.set_enemy_health`.
- `player.hit_confirmed(headshot)` → `main._on_hit_confirmed` → `hud.show_hit`. Fired when a
  paintball actually lands, not when the trigger is pulled.
- `player.ammo_changed` / `player.scoped_changed` → `hud.set_ammo` / `hud.set_scoped`.
- `player.died` / `enemy.died` → `main._on_player_died` / `main._on_enemy_died` → stop clock, show result.
- `enemy.died` also triggers `enemy.gd :: _drop_loot`, which spawns `loot.gd` areas into the arena.
  Loot is collected by body overlap, not by a pickup key: `loot.gd :: _on_body_entered` calls
  `player.heal(amount)` through duck typing, same as damage.
- Best time persists in `user://arena_tag_best.cfg` via `main.gd :: _load_best` / `:: _save_best`.
- Damage is delivered by duck typing: anything with a `take_damage(amount, position)` method can be
  shot. No damage-manager node, no signal bus.
- Audio is signal-driven and never called from gameplay code: `player.fired`, `player.tagged`,
  `player.hurt`, `player.stepped`, `enemy.fired`, `enemy.died` are all wired in `main.gd` to
  `sound.gd :: play`. Silence is a data problem, not a logic problem.

## Collision layers

| Layer | Bit | Used by |
| --- | --- | --- |
| 1 | 1 | Static world colliders |
| 2 | 2 | Player body |
| 3 | 4 | Enemy body |

Masks: player physics `5` (world + enemy), player hitscan `5` (world + enemy), enemy line of sight
`3` (world + player), enemy sight/probe rays `1` (world only).

Loot areas are on layer `0` with mask `2`: they detect the player body and are invisible to every
ray, so a pickup never blocks a shot or a line of sight.

Keep these three numbers consistent when adding anything that shoots or blocks.

## Simulation

- Physics runs at 120 Hz (`physics/common/physics_ticks_per_second` in `project.godot`), gravity 24.
  Higher tick rate matters for a hitscan shooter with a fast-moving target; it costs little at this
  scene complexity.
- Movement uses exponential smoothing, `lerp(a, b, 1 - exp(-k * delta))`, so acceleration is
  framerate independent. Do not replace it with `delta * constant`.
- The AI is not a state machine. `enemy.gd :: _perceive` updates seen time and memory,
  `:: _move` composes a desired velocity (advance, back off, strafe, or walk to memory), applies
  three-ray steering, then `:: _try_fire` fires only after `reaction_time` of continuous sight.

## Extension points

- New arena geometry: add calls in `arena.gd :: _shop` / `:: _deck` / `:: _bunkers` / `:: _props` /
  `:: _treeline`. `_slab`, `_drum` and `_sphere` are visual only; `_collider` and
  `_collider_cylinder` are what gameplay traces against. Keep parity between them.
- New low-poly part: `lowpoly.gd :: box` / `:: cylinder` / `:: sphere` for stand-alone meshes,
  `:: append_box` / `:: append_cylinder` / `:: append_sphere` to add into the merged field mesh.
- New enemy type: duplicate `enemy.tscn`, change exports. Nothing is hardcoded to one instance except
  `main.gd`'s spawn. The operative figure is built in `enemy.gd :: _build_figure`.
- New loot kind: add a branch in `loot.gd :: _build` and a drop entry in `enemy.gd :: _drop_loot`.
  Every kind heals for now; `heal_amount` is per-instance.
- New weapon look: `player.gd :: _build_viewmodel`. Recoil, muzzle flash and impact chips are driven
  by `_recoil` / `_flash` in `:: _process` and `:: _spawn_impact`.
- Navigation upgrade: replace `_steer` with `NavigationAgent3D` once the arena has concave geometry
  that three probes cannot solve. The perception code does not need to change.
- Weapon variety: `player.gd :: _shoot` is the whole weapon. Damage, spread, interval and range are
  exports.
