# Reference teardown: Chud Shot (chudshot.com)

First-person paintball game, single timed round, global leaderboard. This document records what the
shipped site actually does, read from the live HTML and JavaScript, because the interesting part is
how much game exists on almost no budget.

## 1. What it is

- Genre: first-person shooting gallery / hide-and-seek. One AI enemy (the Chud), one arena, a
  stopwatch, a leaderboard.
- Scope: one level, one enemy, one weapon, one win condition. Roughly a few thousand lines of
  hand-written JavaScript.
- Distribution: static files on a CDN, installable as a PWA, works offline after first load.
- No engine. No bundler. No framework. No build step.

## 2. Page shell

`index.html` loads twelve plain `<script>` tags in dependency order (`pwa.js`, `sharing.js`,
`enemy.js`, `arena.js`, `player.js`, `marker.js`, `render.js`, `audio.js`, `leaderboard.js`,
`motion.js`, `chud-ai.js`, `round-core.js`, `game.js`) plus two `.mp3` files. That is the whole
project. Analytics is Google Tag Manager plus the Cloudflare beacon, both async and non-blocking.

HUD and menus are plain DOM, not canvas: `#hud`, `#overlay`, `#leaderboard`, `<meter>` for health,
`aria-live` regions for hit feedback, `role="timer"`. The 3D canvas only draws the world, so text
stays crisp and screen-reader accessible for free.

## 3. Renderer (`render.js`)

A single custom renderer with two backends behind one `draw(camera, items, heldItem, actorShadow)`
entry point.

**Primary: WebGL 1**, one program for the entire game.

- Vertex format: `p` (vec3 position), `c` (vec3 vertex color), `surface` (vec4 = normal xyz +
  material id). Scenery batches expand to a 40-byte stride with normals and material baked per
  vertex; dynamic models use the tight 24-byte stride.
- All lighting is computed in the fragment shader from the interpolated normal. Material id is a
  float that selects a shading branch: `0` unlit, `1` rough ground with grain, `2` wet/reflective
  asphalt, `3` glass, `4` concrete, `5` sky dome, `6` foliage with alpha discard via `leafGap`,
  `>6.5` shop interior with a faked parallax room.
- Character animation is procedural in the vertex shader. `stride` swings legs by `p.y`,
  `crouch` lowers hips and folds legs, `tilt` leans the body. There are no skeletons, no animation
  clips, no skinned meshes.
- Upgrade path: if the WebGL context fails, the same geometry is rasterized on the CPU into an
  `ImageData` with a per-pixel `Float32Array` depth buffer and scanline-complete triangles. Slower,
  but the game still runs.

**Baked lighting, computed once at startup:**

- `bakeSunlight`: 1024² orthographic depth-only render from the sun direction into a framebuffer,
  depth packed into RG channels (`floor(d)/255`, `fract(d)`), sampled with manual 4-tap bilinear
  filtering and an acne bias that scales with surface angle. Only static scenery is baked.
- `bakeContacts`: 512² luminance map of soft elliptical blobs under objects, painted in plan view
  and sampled by `world.xz`. This is what makes props read as grounded without real-time AO.

**Atmosphere:**

- Sky is a gradient plus procedural clouds sampled from the same noise tile, drifting with
  `cloudDrift`, plus a warm halo around the sun vector.
- Air haze is per-pixel and directional: `airLight` marches five samples toward the eye so roofs and
  trees interrupt the glow behind them, and light scatters more when you look toward the sun. This
  is the single biggest "expensive-looking" trick in the project.
- One mipmapped 128² RGBA noise tile generates every surface detail: grit, broad variation, fine
  flecks, and the cloud masks. Textures in the project: **one**, generated at runtime.

## 4. Geometry and art budget

- Flat-shaded, vertex-colored triangles. No UVs on models, no per-object textures, no normal maps.
- The arena is authored as arrays and transformed at load, with `finishes` ranges tagging material
  ids per triangle run.
- Total art shipped: two `.mp3` files, a title `.webp`, icons, one lobby `.png`. No model, texture,
  or animation files at all.

Takeaway: the visual identity comes from color, fog, sun direction, and baked contact shadows — not
from assets. That is exactly the tradeoff a small team should make.

## 5. Enemy AI (`chud-ai.js`)

Explicitly not a black box. It is a readable utility system over a navigation grid:

- **Nav grid**: 0.4 m cells over the arena bounds, filtered by walkable floor height and solid
  obstacle extents, linked in 8 directions with diagonal corner checks and a special rule for
  stepping on and off the arcade deck.
- **Pathfinding**: BFS from the enemy's current cell fills `parents`/`steps`, so any target is one
  parent-chain walk away. No A* heap, no navmesh, no runtime cost worth measuring.
- **Perception**: visibility test every 80 ms with a facing-cone prefilter and a raycast against
  world cover; line of sight is height-aware and accounts for crouching.
- **Reaction time**: the AI cannot fire until it has seen the player for 0.32 s. That single delay
  is most of the "fair fight" feeling.
- **Memory**: remembers last seen position, quantizes gunshot sounds to 4 m cells so repeated shots
  from one spot do not re-alert it, and forgets after a timeout.
- **Decisions**: a small utility table (`follow` / `search` / `investigate` / `evade`) with scores
  nudged by commitment bias and by per-action usage counts, then random selection among near-ties.
  Candidates are scored on travel distance, lateral offset from the player's line, exposure to the
  player's sightline, and cover — with early exit once a candidate cannot be beaten.
- **Evade**: picks a hiding cell 1.5–10 m away, crouches while hidden (`crouch` drives the vertex
  shader), holds position for a cooldown, then re-engages.

This is the most portable idea in the whole project: a grid + utility scorer + perception delay
gives readable, tunable, cheap AI that feels deliberate. It also maps directly onto `NavigationAgent3D`
in Godot, `NavMeshAgent` in Unity, or a custom flow field in a web engine.

## 6. Supporting systems

- **Round logic** (`round-core.js`): countdown, hit registration, health meter, stopwatch, hit-time
  history, best-time persistence.
- **Leaderboard** (`leaderboard.js`): nickname submission with validation, ranking display, server
  round trip.
- **PWA** (`pwa.js`): manifest, install prompt dialog, offline cache.
- **Sharing** (`sharing.js`): Web Share API with clipboard and mailto fallbacks.
- **Accessibility**: focusable canvas, ARIA labels on the world, live-region hit announcements, audio
  toggles with `aria-keyshortcuts="M"` / `"B"`, no color-only state.
- **Perf guards** (`render.js`): device pixel ratio clamped to 1.5 and further capped by a pixel
  budget derived from canvas size, so a high-DPI phone does not melt.

## 7. What to copy, what to leave

**Copy:**

1. Baked static shadows + baked contact blobs instead of real-time AO.
2. One procedural noise texture feeding every material.
3. Directional air haze with a short march — cheap, huge perceived quality.
4. Vertex-shader procedural animation for characters.
5. Perception delay and utility-scored AI over a coarse nav grid.
6. DOM for HUD and menus; canvas for the world only.
7. Aggressive pixel-budget clamping before adding any quality setting.

**Leave:**

1. Hand-rolled renderer as a first project. It works here because the arena is one level of static
   flat-shaded boxes; a real shooter with muzzle flashes, decals, tracers, and multiple maps will
   fight you on this.
2. Canvas2D fallback path — maintenance cost is not worth it today.
3. One-program material-ID branching — fine at seven materials, unmaintainable at fifty.
4. No physics engine. Movement is custom. Correct for this game, painful once ragdolls, grenades,
   and stacked props appear.
