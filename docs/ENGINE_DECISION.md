# Engine decision: FPS/TPS built with heavy AI-agent assistance

Scope: a shooter that reads well but does not need AAA fidelity, developed mostly by AI coding
agents driving the repo, optimized hard, with strong in-game AI. Reference point is
`docs/REFERENCE_CHUDSHOT.md` — a hand-rolled browser game with zero engine.

Versions checked live on 2026-12-14: Godot **4.8**, Unity **6000.3**, Bevy **0.20**, three.js
**r187**. Unreal Engine is referred to as 5.x; confirm the current release before installing.

## 1. What actually drives the choice

1. **Agent-editability.** A coding agent can only reliably change what is text. Binary scenes,
   Blueprints, and GUID-linked prefabs are where agent workflows break. This is the criterion most
   people skip and the one that decides the project's velocity.
2. **A headless verify loop.** The agent needs `build → run → assert` without a GUI. Engines with a
   CLI and a scriptable test runner win, because the agent can close its own feedback loop.
3. **Shooter fundamentals out of the box.** Character controller, collision, raycasts for hitscan,
   navmesh, physics props, animation blending.
4. **Enemy AI tooling.** Navigation, perception, behavior trees or a utility system, crowd
   handling. Chud Shot shows a coarse grid plus utility scoring is enough — but the engine should
   give you the navigation layer for free.
5. **Performance headroom per unit of effort.** Occlusion culling, instancing, LOD, physics
   determinism, profilers.
6. **Distribution match.** Chud Shot ships as a URL. If "click a link and play" is a requirement,
   that eliminates some engines outright.

## 2. Candidates scored

Scores are 1–5, higher is better.

| | Ease for one dev | Perf headroom | Agent-editability | Built-in AI | Shooter fit | Browser play |
| --- | --- | --- | --- | --- | --- | --- |
| **Godot 4.8** | 5 | 4 | **5** | 4 | 4 | 3 |
| **Unity 6000.3** | 3 | 4 | 3 | **5** | **5** | 4 |
| **Unreal 5.x** | 2 | **5** | 2 | **5** | **5** | 1 |
| **Bevy 0.20** | 2 | 5 | **5** | 1 | 2 | 3 |
| **Babylon.js** | 3 | 3 | 4 | 2 | 3 | **5** |
| **three.js** | 2 | 3 | 4 | 1 | 2 | **5** |

## 3. Recommendation

**Godot 4.8, C# or GDScript, desktop-first with web as a later target.**

Why it wins on the criteria that matter here:

- **Text all the way down.** `project.godot`, `.tscn` scenes, `.tres` resources and `.gd` scripts are
  line-based text. An agent can read a scene, patch a node property, add a collision shape, and the
  diff is reviewable. No GUID database to corrupt, no binary Blueprint.
- **Real headless loop.** `godot --headless --quit --path .` boots the project and reports script
  errors; `--headless --export-release` produces builds; GUT or GdUnit4 run tests from the CLI. That
  is the feedback loop an agent needs to stop guessing.
- **Tiny, frictionless install.** ~130 MB, no account, no license server, no telemetry gate. CI can
  install it and export artifacts.
- **Jolt physics is built in** (4.4+), giving solid character movement, raycasts, and ragdoll-ready
  bodies without buying anything.
- **AI layer is already there.** `NavigationRegion3D` + `NavigationAgent3D` + `NavigationObstacle3D`
  covers pathing, and you reproduce Chud Shot's utility scorer in a few hundred lines of GDScript on
  top. LimboAI or Beehave add behavior trees if you want them; the built-in `ShapeCast3D` gives you
  perception cones and line-of-sight.
- **Optimization controls are exposed, not hidden.** Forward+ and Mobile renderers, occlusion
  culling baking, `MultiMeshInstance3D` for props, LOD, `VisibilityEnabler3D`, per-viewport scaling,
  and a real profiler. Plenty for a 100–200 draw call arena at 144 fps.
- **Netcode if it grows.** High-level `MultiplayerAPI` over ENet, or roll your own snapshot
  transport; no per-seat license.

Honest downsides:

- 3D asset ecosystem and animation tooling are weaker than Unreal's; you will lean on procedural and
  vertex-shader animation exactly like Chud Shot does.
- Rendering ceiling is below UE5. Irrelevant at this art budget.
- **Web export is not a drop-in.** A Godot 4 web build is tens of megabytes, and it needs either
  `Cross-Origin-Opener-Policy: same-origin` + `Cross-Origin-Embedder-Policy: require-corp` response
  headers or the PWA service-worker workaround in export settings. If "instant link, 1 MB page" is a
  hard requirement, this is the one place Godot loses.

## 4. Runner-up: Babylon.js (or three.js) if web-first is non-negotiable

If the product promise is literally Chud Shot's: paste a link, play in two seconds, installable PWA,
no launcher — then a browser engine is the correct answer and Godot's download size becomes the
problem.

- **Babylon.js** is the stronger pick over three.js for a *game*: built-in Havok physics, the Recast
  navigation plugin (navmesh + crowd agents), a GUI layer, a scene inspector, and a Playground for
  fast iteration. Still a library, not an engine — you write the game loop, state machine, and
  spawn systems yourself.
- **three.js** is what Chud Shot effectively reimplemented by hand. Choose it only if you want that
  exact "own every line" ethos. You will rebuild physics, navigation, and animation.
- Both are trivially agent-editable (TypeScript, Vite, npm) and diff cleanly.

The real cost: you re-implement roughly what the reference project already wrote — input, weapon
feel, hit registration, round flow, save/leaderboard — before you get to anything new.

## 5. Why the others lost

- **Unity 6000.3** — best *commercial* shooter ecosystem, biggest asset store, C#, and the strongest
  AI story of the three big engines (`ML-Agents` for trained enemies, `Sentis` for on-device
  inference, NavMesh, FishNet/Photon for netcode). It loses on agent-editability: scenes and prefabs
  are YAML full of `fileID`/`GUID` references where a single wrong edit silently breaks a prefab
  link, and the editor wants to rewrite files when it opens them. Workable with discipline, but it
  costs the agent more guardrails. Also 10–30 GB and an account.
- **Unreal 5.x** — the correct answer for a *shipping commercial FPS*: replication, Gameplay Ability
  System, Behavior Trees / EQS / StateTree / AI Perception, Nanite and Lumen. It loses on every
  constraint stated here: 100 GB+, multi-minute C++ compiles, and Blueprints are binary assets that
  an agent cannot diff or patch. You would have to write the game in C++ to keep it agent-editable,
  which is the slowest of all these paths. It is overkill when graphics are explicitly not the goal.
- **Bevy 0.20** — genuinely the most agent-native option: pure Rust, ECS, no editor at all, every
  change is a code diff. Also the most work: navmesh, animation state machines, netcode, level
  authoring, and an editor for content are all yours to build or bolt on. Compile times hurt the
  iteration loop. Great for a systems-heavy prototype, wrong for shipping a shooter this year.

## 6. What matters more than the engine

Chud Shot's performance comes from decisions, not tooling. Carry these over regardless of choice:

1. **Bake what does not move.** Static sunlight shadow map and a contact-shadow blob map, generated
   once at load. No real-time AO, no dynamic shadow cascade for scenery.
2. **One procedural texture, sampled by world position.** Every material is a shader branch over a
   single noise tile. Zero texture memory, zero texture streaming.
3. **Directional air haze with a 5-sample march.** Cheap, and it is most of the perceived quality.
4. **Vertex-shader character animation.** Leg swing from stride phase, hips lowered by crouch, body
   lean by tilt. No skeletons until you truly need them.
5. **Clamp resolution before adding quality settings.** DPR cap plus a pixel budget tied to viewport
   size. Mobile and integrated GPUs survive.
6. **AI perception delay.** A 0.3 s reaction window makes cheap AI feel fair and deliberate. Tune
   that number before writing any more AI code.
7. **Utility scoring over a coarse grid, not a behavior tree, until proven otherwise.** Readable,
   tunable, and it diff-tests well.
8. **DOM/UI layer separate from the 3D view.** In Godot that is `Control` nodes over a
   `SubViewportContainer`; in the browser it is real DOM. Keeps text crisp and accessible.

## 7. Decision pending

Engine is not committed yet. Options on the table:

- **A. Godot 4.8** — desktop-first arena shooter, agent-friendly repo, web later. *(recommended)*
- **B. Babylon.js + TypeScript** — browser-first like the reference, instant link, no download.
- **C. Unity 6000.3** — if the asset-store and ML-Agents/Sentis path is wanted.
- **D. Bevy 0.20** — code-only, maximum control, maximum build-from-scratch.

Also undecided and it changes the architecture: **single-player only, or multiplayer?** Multiplayer
moves weight toward Unity/Unreal netcode or toward a dedicated authority server in the web stack.
