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
├── WorldEnvironment                                    sky, fog, tonemap
├── DirectionalLight3D                                  sun + shadows
├── Arena (Node3D)                 scripts/arena.gd     builds boxes in _ready
├── HUD (CanvasLayer)              scripts/hud.gd       timer, health bars, messages
├── Sound (Node)                   scripts/sound.gd     8-voice pool over 5 preloaded cues
├── Player (CharacterBody3D)       scripts/player.gd    movement, look, hitscan
│   └── Head/Camera → Gun
└── Enemy (CharacterBody3D)        scripts/enemy.gd     perception, steering, shooting
```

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
| 1 | 1 | Static world boxes |
| 1 | 2 | Player body |
| 1 | 4 | Enemy body |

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

- New arena geometry: add calls in `arena.gd :: _cover`. `_box` gives collision for free.
- New enemy type: duplicate `enemy.tscn`, change exports. Nothing is hardcoded to one instance except
  `main.gd`'s spawn.
- Navigation upgrade: replace `_steer` with `NavigationAgent3D` once the arena has concave geometry
  that three probes cannot solve. The perception code does not need to change.
- Weapon variety: `player.gd :: _shoot` is the whole weapon. Damage, spread, interval and range are
  exports.
