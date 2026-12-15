# Architecture

Single-player FPS vertical slice in Godot 4.8, GDScript only. One main scene, one arena, one AI
runner, one hitscan weapon, one round timer.

## Why the shape is flat

Everything is instantiated from `scripts/main.gd :: _ready` instead of a deep `.tscn` tree. That
keeps each system in exactly one file, so an agent can read the whole game without walking a scene
hierarchy, and it keeps the diff for any change local.

## Runtime tree

```
Main (Node3D)                      scripts/main.gd      environment, wiring, round clock
├── WorldEnvironment                                    sky, fog, ACES, SSAO, glow
├── DirectionalLight3D (sun)                            shadows
├── DirectionalLight3D (fill)                           no shadows, lifts dark faces
├── Arena (Node3D)                 scripts/arena.gd     builds bricks + colliders in _ready
│   ├── Bricks (MeshInstance3D)                         one merged vertex-coloured mesh
│   ├── Studs (MultiMeshInstance3D)                     every stud in one draw call
│   ├── Drums (MultiMeshInstance3D)                     pillar courses, batched per size
│   └── @StaticBody3D × N                               plain box/cylinder colliders
├── HUD (CanvasLayer)              scripts/hud.gd       timer, bars, messages, hint
├── Sound (Node)                   scripts/sound.gd     8-voice pool over 6 cues
├── Player (CharacterBody3D)       scripts/player.gd    movement, look, hitscan, view-model
│   └── Head/Camera → Viewmodel    built in code        brick blaster, muzzle flash
└── Enemy (CharacterBody3D)        scripts/enemy.gd     perception, steering, shooting
    └── Rig                        built in code        minifig limbs, blaster, walk/fall
```

## Rendering

The look is a brick/ABS plastic style, all generated in `scripts/brick.gd`:

- `box(size, radius)` emits a **chamfered box**; the rounded edge is what catches the specular
  highlight that reads as moulded plastic. Cheap, and it scales to any aspect.
- Static geometry merges: `merged(parts)` writes every wall course, crate and loose brick into one
  vertex-coloured `ArrayMesh` with one material, so the whole lot is ~1 draw call.
- Studs and pillar courses go into `MultiMeshInstance3D`s grouped by mesh, so thousands of studs cost
  one more draw call each. Loose bricks/pillars use per-instance colours.
- Actor parts stay separate `MeshInstance3D`s because hit flashes need per-instance materials.
- Materials: `plastic(color)` / `vertex_plastic()` — roughness 0.46, metallic 0, light clearcoat.
  Vertex colour is sRGB; static bricks keep their tint per vertex.

Lighting is a warm sun + cool fill + sky ambient, ACES tonemap, and SSAO tuned tight
(`radius 0.85`, `intensity 2.4`) because contact shading at brick scale is what sells the plastic.

## Data flow

- `player.fired(origin, direction)` → `main._on_player_fired` → `enemy.ai_hears(origin)`. This is the
  only information the enemy gets from the player's gun. Sound is a position, not a tracking beacon.
- `player.health_changed` / `enemy.health_changed` → `hud.set_player_health` / `hud.set_enemy_health`.
- `player.died` / `enemy.died` → `main._on_player_died` / `main._on_enemy_died` → stop clock, show result.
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

- New arena geometry: add calls in `arena.gd :: _cover` / `:: _props`. `_brick` is visual only;
  `_collider` and `_collider_cylinder` are what gameplay traces against. Keep parity between them.
- New brick detail: `arena.gd :: _stud_grid` for stud fields; `brick.gd :: drum_mesh` for round
  parts. Stud pitch is `Brick.STUD_PITCH` (0.4 m), sized against the 1.8 m minifig.
- New enemy type: duplicate `enemy.tscn`, change exports. Nothing is hardcoded to one instance except
  `main.gd`'s spawn. The minifig figure is built in `enemy.gd :: _build_figure`.
- New weapon look: `player.gd :: _build_viewmodel`. Recoil, muzzle flash and impact chips are driven
  by `_recoil` / `_flash` in `:: _process` and `:: _spawn_impact`.
- Navigation upgrade: replace `_steer` with `NavigationAgent3D` once the arena has concave geometry
  that three probes cannot solve. The perception code does not need to change.
- Weapon variety: `player.gd :: _shoot` is the whole weapon. Damage, spread, interval and range are
  exports.
