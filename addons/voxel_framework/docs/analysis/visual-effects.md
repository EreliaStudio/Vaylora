# Visual effects & particles — generic data-only VFX system

Status: **analysis / proposal — not implemented**. The old `effect` type/runtime was removed
in 0.12.0; this document proposes a complete replacement.

## Decisions applied (scope questionnaire, supersedes conflicting text below)

- **Q35**: short research spikes first (native Godot, schema↔runtime on the concrete cases,
  Studio preview UX, anchors/network, budgets), then freeze format and build V1.
- **Q36**: wrap **native Godot nodes**; no custom C++ particle engine.
- **Q37**: do **not** freeze the layer list now — derive it from four concrete reference cases:
  1. cone of energy particles around a spell caster; 2. protective dome around a zone with a
  hexagonal scale pattern; 3. fireball leaving a mage, straight or curved; 4. pickaxe hit on
  rock: white slash strip + sparks on the rock.
- **Q38**: minimal API — **“play this effect at this location”** (and stop); trails = replaying
  the same effect at successive positions. **No child-effect rules** (`on_start`, `at_end`,
  `every_seconds`, `every_meters`, `on_event`) and no composition logic in the addon; §5.3 is
  superseded. Curves/params stay simple editor fields.
- **Q39**: V1 editor = layer list + inspector + 3D preview Play/Stop + scrubbable timeline;
  curves via simple fields; flipbook sheet via rows/cols/fps + preview. **Effects are purely
  visual: no collision, no hitbox, no damage.**
- **Q2/Q40/Q40b**: **no shader presets in the addon** (the built-in preset list in §6.2 is
  superseded); effect shaders are registered by id from game code; voxels and characters use
  the two fixed, non-modifiable base render shaders shipped in the addon (one for voxels,
  one for characters; Q40b amended during the voxel spec).
- **Q41/Q41b**: **fire-and-forget broadcast with no server state** (no replay for late
  joiners, no tracked stop); **unreliable by default**, caller may opt into reliable. §6.3 is
  superseded.
- **Q42**: zero projectile/moment logic in the addon; the four moments stay game-layer.
## 1. Goals and non-goals

### Goals

- EreliaStudio authors **reusable visual effects** as data-only assets (`effects/*.json` +
  PNG textures), with a Studio page, timeline and 3D preview.
- The framework provides a generic **runtime** to spawn, play, follow, stop and pool effects:
  particles, meshes/models, procedural/shader surfaces, lights, trails/ribbons, sound hooks.
- Effects are **explicitly played** by game code/scripts at a pose (and optionally attached
  to an anchor/node). Nothing is auto-attached to entities.
- One effect can compose several layers and child effects (small explosion, protection dome,
  flames behind a projectile, aura, sword swipe…).
- Replication is event-based and cheap: server/game says *what* to play, *where* and with
  *which parameters*; clients render locally (no per-particle synchronization).
- Addon stays game-agnostic: it knows layers/curves/particles/shaders; it never knows
  “fireball”, “sword”, “damage” or “cast windup”.

### Non-goals for V1

- Not an offline DCC/particle-editor clone; basic timeline + parameter editing + 3D preview,
  not full node graphs.
- No per-particle voxel collision, fluid interaction, physics bodies or gameplay damage.
- No skeletal vertex deformation; existing rigid models/animations are used as assets.
- No automatic gameplay semantics (hitboxes, damage, projectile motion): games own those.
- No full deterministic lockstep of particle simulation; effects are cosmetic. A seed is
  sent for approximate consistency where cheap, but gameplay never depends on particles.

## 2. Core concepts

- **Effect definition** — data-only asset in the pack (`effects/<id>.json`), validated and
  versioned (`format: 1`), previewable in Studio.
- **Layer** — one visual component of an effect with its own start time, duration, space,
  transform/curves and parameters.
- **Effect instance** — one running playback of a definition: unique instance id, seed,
  origin/anchor, play-time parameter overrides, runtime node tree, lifetime/pooling.
- **Anchor / follow target** — optional node/transform the instance or layer follows (entity
  root/hand/head, projectile, caster, fixed world transform). Anchors use semantic rig names
  (`animation-audio.md`).
- **Child rule** — data rule spawning another effect at a time/distance/event relative to a
  layer/instance.
- **Effect event** — generic replicated message telling clients to play/stop an effect.
- **Kit** — `VoxelEffectKit` node/service: definition registry/cache, materials/shaders,
  instance pool, budgets/culling, network play handler.

## 3. Definition format (provisional)

```json
{
  "format": 1,
  "id": "small_explosion",
  "name": "Petite explosion",
  "duration": 0.9,
  "loop": false,
  "budget": { "max_instances": 24, "max_particles": 240, "max_distance": 64.0 },
  "params": {
    "color": [1.0, 0.65, 0.25, 1.0],
    "scale": 1.0
  },
  "layers": [ ... ]
}
```

- `duration`: total playback time (computed from layers if omitted); `loop`: repeating
  ambient effects (aura, portal) vs one-shot.
- `params`: public tunables with defaults, overridable per `play()` call (color, scale,
  intensity, radius…), usable in layer parameter expressions/fields (simple value or
  curve reference; no scripting language in V1).
- `budget`: per-definition caps; global kit budget also enforced.
- Layers have a stable `id`, `type`, `start` (s), `duration` (s), `space` (`world` / `local`
  / `follow` / `anchor`), transform/curves, optional `layer` render settings, and type-specific
  fields.
- **Curves**: keyframes over normalized layer time 0..1 or absolute seconds:
  `[[t, value], ...]` with interpolation `linear`/`smooth`/`step` (value can be float, vec3,
  color; curves can be separate per channel). Used for scale, position, rotation, alpha,
  emission/energy, particle rate/size/color over life.
- **Materials** reference either:
  - **built-in shader presets** (by id + parameter dict) from the addon/game registry, or
  - data fields mapped to Godot `StandardMaterial3D`/`CanvasItem`/`ShaderMaterial`
    generated by the kit (additive/alpha blending, unshaded, billboard, cull, texture).
  - Custom shader presets are registered in code: packs never embed shader source.

## 4. Layer types

### 4.1 `particles`

Backed initially by Godot `GPUParticles3D` + `ParticleProcessMaterial` (and `CPUParticles3D`
fallback for very small counts/headless preview if needed).

Fields (conceptual groups):

- **Emission**: `amount` or `rate`, one-shot burst vs stream, `lifetime`, `lifetime_random`,
  `preprocess` (start mid-life for loops), `emission_shape`: `point`, `sphere`,
  `hemisphere`, `sphere_surface`/`shell`, `box`, `cone`, `ring`/`annulus`, later `mesh`
  surface; `emission_radius/extents/angle`, `inside` vs surface.
- **Initial motion**: `direction`, `spread`, `initial_velocity` min/max, `gravity`,
  `radial_accel`, `tangential_accel`, `linear_accel`, `damping`, `turbulence`/noise params.
- **Render**: billboard or mesh particles; `texture`/flipbook sheet (`rows`, `cols`,
  `frames`, `fps`, `loop`, `random_frame`), blending (`alpha`, `additive`, `mix`), `billboard`,
  `unshaded`, `pixel_size`, `scale_min/max`, `scale_curve`, `rotation_curve`, `color` +
  `color_curve`, `hue_variation`; optional soft particles/depth fade via shader preset.
- **Space**: `world` (particles stay behind as emitter moves — required for trails),
  `local` (follow emitter transform), `follow` (instance follows anchor).
- **Collision/forces (later)**: Godot particle collision nodes/attractors exposed as optional
  data (`floor_height`, spheres, boxes) — not required in V1.
- **Budget/culling**: `max_particles`, `visibility_aabb` auto-derived, distance culling.

### 4.2 `mesh` / `model`

- References existing `model` id (with optional `animation` id/role, playback speed),
  or a primitive (`quad`, `ring`, `sphere`, `hemisphere`, `cylinder`, `cone`, `capsule`,
  `arc`, `plane`) with geometry parameters.
- Transform/scale/rotation/visibility curves, material/shader override, emission pulse,
  color/alpha curves.
- Uses: projectile core, arrow/fireball model, rotating crystals, debris chunks, shield
  shell, slash arc, ground rune rings.

### 4.3 `surface` / procedural primitive (important for domes, rings, slashes)

A generic parametric mesh builder available in the kit so effects do not need external model
files for simple shapes:

- `quad` / `plane` (billboard or oriented), `ring` / `annulus` (inner/outer radius, arc
  angle, segments), `disc`, `arc`/`swipe` (annular sector with thickness/taper), `cylinder`,
  `cone`, `capsule`, `sphere`, `hemisphere`/`dome` (theta range, radial/height segments),
  `torus`/`helix` (later maybe).
- Geometry params + UV layout (arc length/planar/spherical); normals; two-sided material;
  optional soft intersection/fade shader.
- Time curves animate scale/rotation/UV offset/shader params (e.g. dome radius expansion,
  slash arc sweep/fade, energy rotation).
- This layer is what makes **protection domes**, **shockwaves**, **ground rings** and
  **sword arcs** authorable without custom code/models.

### 4.4 `trail` / ribbon

- Emits a ribbon mesh following one or two anchors (e.g. weapon base + tip) or a moving
  point over time.
- Fields: `anchors` (one/two anchor names relative to follow target; or world trail),
  `width` curve, `lifetime`/length, `segments`, `sample_rate`/distance, `texture`/flipbook,
  `shader` (fade/scroll/glow), `min_distance`, `max_points`, `space`.
- Uses: sword swing cut, projectile trail (option in addition to particle fire), beam/rope
  effects, motion trails.
- Needs anchors with per-frame world transforms from the entity/character rig (see
  `animation-audio.md`).

### 4.5 `light`

- `OmniLight3D`/`SpotLight3D` with color/energy/range/attenuation curves, optional
  shadows, flicker phase/seed; attach transform/anchor.
- Uses: muzzle flash, explosion flash, glowing rune pulse, projectile light, dome rim light.
- Counts against a global dynamic light budget; likely non-shadowed by default.

### 4.6 `sound`

- Event hook `{sound_id or cue, volume_db, pitch, attach anchor}` fired at `start` (or at
  curve times later) through `VoxelSoundKit`; data-only; no audio engine duplication.
- Uses: explosion boom, slash whoosh, charge hum, aura loop.

### 4.7 `decal` / `canvas_overlay` (later)

- Ground decals (scorch marks, runes, persistent rings) and full-screen overlays (hit flash,
  underwater tint) are useful but can wait; design runtime API so a layer can target a decal
  node or screen overlay later.

## 5. Playback model and composition

### 5.1 Static vs mobile effects

- **Static**: played at a fixed world/local transform, optional follow anchor (e.g. torch
  flame loops at a fixed point, aura follows character root).
- **Mobile**: instance/effect moves along a path or follows a node/projectile; layers can be
  in `world` space (trail stays behind) or `local` (wisp orbits moving core).
- Instance options at play time:
  ```gdscript
  kit.play("fireball_trail", Transform3D(), {
    "follow": projectile_node,
    "anchor": "root",
    "params": {"color": [1, 0.4, 0.1, 1]},
    "seed": 42,
    "time_scale": 1.0,
    "parent": world_or_effect_root
  })
  ```
- For fixed-world effects, game passes a `Transform3D`; for attached effects, a node +
  anchor name/transform; if the node disappears, instance can stop or finish world-space
  layers.

### 5.2 Curves and timing

- Each layer has its own `start`/`duration`; overall effect duration default max end.
- Curves evaluate at layer normalized time (or absolute time) with easing; deterministic
  and headless-testable (evaluate value at t).
- Pause/stop/fade-out handled by kit; looping effects fade in/out via curves/instance
  parameters.

### 5.3 Child effects / rule-based composition

> **Superseded by Q38**: no child-effect rules or composition logic in the addon. An effect
> asset is autonomous and the runtime only exposes “play this effect at this location” (and
> stop); trails are replaying the same effect at successive positions. The sketch below is
> kept as historical exploration only.

A child rule can live on the definition or layer:

```json
{
  "trigger": "at_end",             // on_start | at_end | every_seconds | every_meters | on_event
  "time": 0.6,                     // for at_end/on_start override
  "interval": 0.08,                // for every_seconds/meters
  "distance": 1.2,                 // for every_meters
  "effect": "explosion_spark_burst",
  "space": "world",                // world | parent_local | target
  "offset": [0, 0.2, 0],
  "random_offset": 0.3,
  "params": {"scale": 0.6},
  "max_children": 8,
  "max_depth": 3
}
```

- Runtime enforces per-instance/global budgets, max recursion depth, max children; prevents
  infinite spawning loops.
- Useful for fireworks (rocket trail → burst → secondary sparkles), impacts (burst + ring +
  delayed sparks), auras (periodic wisps), projectile trails spawning tiny embers.
- `on_event` allows game code/scripts to trigger a child from an explicit event if needed
  (still generic, game decides what event means).

### 5.4 Anchors and attachment

- Follow target can be:
  - world transform,
  - an entity/node (root),
  - an entity/node anchor by semantic articulation name (`hand_r`, `head`, `weapon_tip`),
  - optional two anchors for trails/beams (start/end).
- Anchor transforms resolved each frame from rig/model or entity node; missing anchor falls
  back to root with a warning signal/config flag.
- This is how the same effect asset can play on different creatures/models.

## 6. Runtime architecture

### 6.1 `VoxelEffectKit` (addon runtime)

- Registry: effect definitions from pack snapshot (`snapshot["custom"]["effect"]` or
  built-in type), shader preset registry, material cache.
- Instance management:
  - `play(effect_id, transform = Transform3D(), options = {}) -> EffectHandle`
  - `play_attached(effect_id, target: Node3D, anchor: String = "", options = {})`
  - `play_networked(payload)` for replicated event.
  - handle API: `stop(fade = 0)`, `set_paused(bool)`, `is_finished()`, `finished` signal,
    `get_instance_id()`.
- Builds node tree lazily per definition (compiled template/factory), then instances with
  pooled nodes where feasible:
  - particles → `GPUParticles3D` (+ process material) with one-shot `emitting=true`,
    lifetime/duration management;
  - mesh/model → `MeshInstance3D` / `VoxelModelInstance`? (for effect model layer reuse
    `VoxelModelInstance`/snapshot cache);
  - surfaces → generated `ArrayMesh` + `ShaderMaterial`/`StandardMaterial3D`;
  - trails → `ImmediateMesh`/custom generated ribbon mesh updated per frame;
  - lights → `OmniLight3D`/`SpotLight3D`; sound → `VoxelSoundKit` calls.
- **Pooling and budgets**: recycle particle nodes/effect instances where possible; global
  caps (`max_active_instances`, `max_particles`, `max_lights`), distance culling from local
  camera/observer, skip/stop oldest low-priority instances when over budget; `EffectStats`
  for tests/debug (`active_instances`, `active_particles`, `pooled`, `dropped`).
- **Headless**: build/validate definitions and simulate timelines/events without GPU; tests
  assert layer scheduling, child rules, budgets, handle lifecycle and network payloads.
  Preview/build functions must not crash when rendering server is dummy.

### 6.2 Rendering with Godot native nodes

- Use Godot's rendering pipeline: GPU particles, shaders, lights, glow from Environment
  (enabled by environment profile/preview). Avoid custom C++ particle engine in V1; it
  would duplicate and lag behind engine features.
- Custom C++ only if later benchmarks/needs demand special voxel-aware particle collision or
  massive instancing; data/runtime API stays independent.
- Materials/shaders (decided Q2/Q40/Q40b):
  - **no built-in shader presets in the addon**; effect shaders (additive billboards,
    hex dome, fresnel, slash, dissolve...) are registered by id from game code
    (`VoxelEffectKit.register_shader_preset(id, builder)`), params in packs, no shader source
    in packs;
  - voxels and characters each use their own fixed, non-modifiable base render shader in
    the addon (voxel shader shipped in the voxel chantier, character shader in the
    character/entity chantier);
  - effects may later be homogenized onto the flipbook approach if possible.
- `VoxelModelInstance` reuse for model layers/textures; shared mesh/material caches.

### 6.3 Network replication

- Generic event kind `voxel_effect` (custom message via `VoxelServer.broadcast_message` /
  `VoxelClient.message_received`), payload:
  ```json
  {
    "phase": "play",
    "instance_id": 1234,
    "effect": "small_explosion",
    "transform": Transform3D(...),          // when world-space
    "follow_entity": 42, "anchor": "hand_r", // optional attachment
    "params": {"scale": 1.2},
    "seed": 98765,
    "duration": 0.9,
    "reliable": true
  }
  ```
- Server/game triggers discrete effects (`stop`/`play`), clients call
  `VoxelEffectKit.play_networked`. No particle state sync.
- **Decided Q41/Q41b (supersedes this paragraph)**: fire-and-forget broadcast, the server
  keeps no active-effect state (no replay for late joiners, no tracked stop); unreliable by
  default, caller may opt into reliable; seed allows similar variant choice across clients.
- Looping/ambient effects attached to static world objects/entities should be derived from
  the entity/object spawn state (client spawns them on load), not repeatedly broadcast;
  transient gameplay effects are broadcast.
- Server never builds rendering nodes (headless/none); it only emits events when game logic
  requests.
- Late joiners don't replay past transient effects; persistent loops come from state.
- Integration: `VoxelScriptRunner` actions can call effect trigger; a small helper/event
  payload builder can be shared by scripts and game code. Client prediction of own spells
  can play locally immediately; server event confirms or corrections are game-layer choices.

### 6.4 Editor / Studio

New **Effets** page (data-only `effect` content type or pack-level built-in type):

- Left: list of effects, duplicate/delete/new/rename.
- Center: 3D preview `SubViewport` with environment toggle (dark/light/glow), orbit camera,
  timeline scrub/play/pause/loop, parameter sliders (from `params`), optional preview
  anchor/model (e.g. golem/capsule/weapon) to test follow/anchors.
- Right: layer stack (add/remove/reorder, enable), selected layer inspector grouped by
  Emission/Motion/Render/Transform/Curves/Child rules; reusable field widgets can use
  `VoxelCreatorSchemaPage` patterns or dedicated custom page.
- Special preview widgets:
  - flipbook sheet viewer (rows/cols/frame play/fps);
  - curve editor (2D canvas points/easing);
  - procedural surface preview (dome/ring/arc parameters);
  - shader preset parameter forms generated from preset descriptor.
- Validation: layer types/fields, texture/model/sound/shader references, durations,
  budget sanity, child recursion caps, finite numbers.
- Preview must run the **same runtime builder** as in-game to avoid two visual definitions.

## 7. Concrete example effects

The JSON snippets below are intentional sketches (field names may evolve) to make the
expected authoring power concrete.

### 7.1 Small explosion (one-shot impact)

Layers / timeline:

| Time | Layer | Behaviour |
| --- | --- | --- |
| 0.00–0.12 | billboard flash | additive camera-facing quad, quick scale up 0.4→1.2, alpha 1→0 |
| 0.00 | light | Omni flash energy 4→0, range 8→12 over 0.15 s, warm color |
| 0.00–0.35 | shockwave ring | ground-oriented `ring` primitive, radius 0.2→3.0, opacity 0.8→0 |
| 0.00–0.50 | sparks particles | 30 additive particles burst, cone/sphere upward, gravity, short lifetime, stretched/flipbook sparks |
| 0.00–0.85 | smoke particles | 12 soft alpha flipbook billboards, slow rise, grow, fade |
| 0.00 | child rule | at 0.12 spawn `explosion_embers` child at parent local with scale 0.5; at_end optional small ground scorch |
| 0.00 | sound hook | `explosion_small` via audio kit |

Sketch:

```json
{
  "format": 1, "id": "small_explosion", "duration": 0.9,
  "params": {"color": [1.0, 0.65, 0.25, 1.0], "scale": 1.0},
  "budget": {"max_instances": 24, "max_particles": 240, "max_distance": 64.0},
  "layers": [
    {
      "id": "flash", "type": "billboard", "start": 0.0, "duration": 0.12,
      "space": "world", "material": "additive_flash",
      "geometry": {"size": [1.8, 1.8], "billboard": "enabled"},
      "transform": {"local_position": [0.0, 0.5, 0.0]},
      "curves": {"scale": [[0.0, 0.4], [0.5, 1.2], [1.0, 1.4]], "alpha": [[0.0, 1.0], [1.0, 0.0]]}
    },
    {
      "id": "light", "type": "light", "start": 0.0, "duration": 0.18,
      "color": [1.0, 0.65, 0.3, 1.0], "transform": {"local_position": [0.0, 0.8, 0.0]},
      "curves": {"energy": [[0.0, 4.0], [1.0, 0.0]], "range": [[0.0, 8.0], [1.0, 12.0]]}
    },
    {
      "id": "shockwave", "type": "surface", "start": 0.0, "duration": 0.35,
      "geometry": {"primitive": "ring", "inner_radius": 0.18, "outer_radius": 0.35, "segments": 32, "plane": "ground"},
      "material": {"preset": "additive_ring", "color": [1.0, 0.75, 0.4, 1.0]},
      "curves": {"scale": [[0.0, 0.5], [1.0, 8.0]], "alpha": [[0.0, 0.85], [1.0, 0.0]]}
    },
    {
      "id": "sparks", "type": "particles", "start": 0.0, "duration": 0.12, "space": "world",
      "emitter": {"shape": "sphere", "radius": 0.15},
      "particles": {
        "amount": 30, "lifetime": 0.45, "lifetime_random": 0.35,
        "direction": [0.0, 1.0, 0.0], "spread": 75.0,
        "initial_velocity": [3.0, 9.0], "gravity": [0.0, -14.0, 0.0], "damping": 0.3,
        "scale": [0.06, 0.14], "blend": "additive",
        "texture": "textures/effects/spark.png", "color": [1.0, 0.75, 0.3, 1.0],
        "color_curve": [[0.0, [1, 1, 1, 1]], [1.0, [1, 0.4, 0.1, 0]]]
      }
    },
    {
      "id": "smoke", "type": "particles", "start": 0.0, "duration": 0.85, "space": "world",
      "emitter": {"shape": "sphere", "radius": 0.25},
      "particles": {
        "amount": 12, "lifetime": 0.8, "direction": [0.0, 1.0, 0.0], "spread": 35.0,
        "initial_velocity": [0.4, 1.4], "gravity": [0.0, 0.6, 0.0], "damping": 0.8,
        "scale": [0.35, 0.85], "blend": "alpha", "billboard": "enabled",
        "flipbook": {"texture": "textures/effects/smoke_sheet.png", "rows": 4, "cols": 4, "fps": 12, "loop": false},
        "color": [0.35, 0.34, 0.33, 0.6], "color_curve": [[0.0, [1, 1, 1, 0.5]], [1.0, [1, 1, 1, 0]]]
      }
    },
    {"id": "boom_sound", "type": "sound", "start": 0.0, "sound": "explosion_small"}
  ],
  "children": [
    {"trigger": "at_end", "time": 0.15, "effect": "explosion_embers", "space": "parent_local", "params": {"scale": 0.5}}
  ]
}
```

### 7.2 Protection dome (shaped persistent field)

- **Shape**: `surface` layer `hemisphere`/`dome` (or full sphere for personal shield), radius
  ~4 m, 32×16 segments, two-sided, transparent, depth-write off; custom shader preset
  (`energy_dome`) combining fresnel rim, scrolling hex/cell pattern, ripple/pulse, alpha
  fade at top/bottom; optional second slightly larger shell for outer aura.
- **Surface particles**: `particles` emitted from `sphere_surface`/`shell` shape, sparse
  rising motes, additive.
- **Ground ring**: `ring` surface at base with rotating UV/glyph shader.
- **Light**: subtle cool `OmniLight3D` pulse at center or rim.
- **Curves / params**: `radius`, `color`, `opacity`, `pulse_speed`, `cast_time`; fade-in
  0.15 s, loop while active, fade-out on stop/break; if health/battery decreases, game
  passes `params.opacity`/color or triggers a break burst child.
- **Loop** = true, duration per instance (`hold_seconds`) or game-managed stop handle.
- **Anchored**: usually static world transform/ground position; personal shield follows entity
  root/anchor.
- **Geometry collision** is gameplay, not VFX: the visual dome does not stop projectiles
  by itself; game component checks collision and calls `stop()`/`break` effect.
- **Shader needs**: energy dome preset with params (hex scale, scroll, fresnel power, color,
  distortion strength); soft intersection with ground optional (depth fade) or ground ring
  hides seam.

```json
{
  "format": 1, "id": "protection_dome", "duration": 2.0, "loop": true,
  "params": {"color": [0.25, 0.65, 1.0, 1.0], "radius": 4.0, "opacity": 0.55},
  "layers": [
    {
      "id": "shell", "type": "surface", "start": 0.0, "duration": 2.0, "loop": true,
      "geometry": {"primitive": "hemisphere", "radius": 4.0, "segments": 40, "rings": 18},
      "material": {
        "preset": "energy_dome",
        "params": {"pattern": "hex", "pattern_scale": 5.0, "scroll_speed": [0.03, 0.08],
                   "fresnel_power": 2.5, "ripple_speed": 0.15, "opacity": 0.55, "double_sided": true}
      },
      "curves": {"alpha": [[0.0, 0.0], [0.08, 1.0], [0.92, 1.0], [1.0, 0.0]]}
    },
    {
      "id": "motes", "type": "particles", "start": 0.0, "duration": 2.0, "space": "world",
      "emitter": {"shape": "sphere_surface", "radius": 4.0, "hemisphere": true},
      "particles": {
        "amount": 70, "lifetime": 1.6, "direction": [0.0, 1.0, 0.0], "spread": 20.0,
        "initial_velocity": [0.2, 0.8], "gravity": [0.0, 0.15, 0.0],
        "scale": [0.03, 0.08], "blend": "additive", "color": [0.4, 0.8, 1.0, 1.0],
        "color_curve": [[0.0, [1, 1, 1, 0]], [0.2, [1, 1, 1, 1]], [1.0, [1, 1, 1, 0]]]
      }
    },
    {
      "id": "base_ring", "type": "surface", "start": 0.0, "duration": 2.0, "loop": true,
      "geometry": {"primitive": "ring", "inner_radius": 3.85, "outer_radius": 4.15, "plane": "ground"},
      "material": {"preset": "rune_ring", "params": {"scroll_speed": [0.05, 0.0], "color": [0.25, 0.65, 1.0, 1.0]}}
    },
    {"id": "hum", "type": "sound", "start": 0.0, "sound": "shield_hum_loop", "loop": true}
  ]
}
```

### 7.3 Projectile flame trail (follow/mobile)

- Triggered by the game when the projectile entity spawns; follows projectile root/last
  segment anchor; particles emitted in **world space** so the flame trail stays in the
  projectile’s wake; slight local flicker light at projectile; optional `trail` ribbon for a
  cleaner cut/fire ribbon behind.
- Layers:
  - `flames`: world-space particles, rate high (e.g. 60/s) or `every_meters: 0.15` child
    spawns mini flame puffs; additive/alpha flipbook fire sheet, short lifetime 0.25–0.45 s,
    grow/fade; upward drift/gravity negative, damping.
  - `smoke`: world particles slower/longer, alpha, grey, later start.
  - `core_glow`/`light`: small emissive billboard/model + OmniLight at projectile position
    (local/follow), slight flicker.
  - `trail`: optional ribbon between previous/current projectile position with additive
    fire texture, 0.2 s lifetime.
- Seed fixed per projectile instance; projectile itself is game entity; stopping/removing
  entity stops effect handle (follow target freed → auto-stop).
- For “cast windup / action / projectile / impact” composition, see
  `projectiles-and-effect-triggering.md`.

### 7.4 Dragon Ball-style aura (attached looping character effect)

- Triggered by game when charging/transforming; attached to character root/feet; looped
  with params `intensity`/`color`/`phase`.
- Layers:
  - **aura shell / rim**: `surface` capsule/sphere around character body with fresnel/rim
    energy shader, pulsing scale, additive; or later `model_overlay` layer to tweak character
    materials with emission/rim shader (optional future).
  - **rising energy particles**: emitter around feet/capsule surface, local-ish upward jets
    in world space; additive elongated particles/flipbook streaks rising 1.5–2.5 m; wind
    sway/turbulence; rate scales with `intensity`.
  - **orbiting wisps**: 4–8 small mesh/billboard particles orbiting character (orbital
    motion/rules or child effects on a ring path); could be authored as `surface` ring
    particles or child rules; high-tier aura adds ground crack/rock lift later.
  - **ground ring**: `ring` surface at feet rotating/pulsing, additive.
  - **light**: OmniLight at body center following character, energy/color pulse; count
    budget.
  - **sound**: charge hum loop following entity.
- Params: `intensity` drives particle `rate`, light energy, shell opacity, scale; game
  updates handle params over time or stops/fades.
- Anchors: root (feet), body/head; follow entity transform.

### 7.5 Sword slash / cut effect (trail or authored arc)

Two authoring options, both generic:

1. **Anchor-driven trail** (recommended when weapon motion matters):
   - Game triggers effect window `slash_right_heavy` at swing start, attached to character
     entity; effect layer `trail` uses two anchors `weapon_base` and `weapon_tip` (or single
     `weapon_tip` with width) sampled over ~0.18 s; additive ribbon with tapered width,
     fast UV scroll, white/blue/red color params, alpha fade.
   - Optional sparks/slash particles from trail, light flash near blade, secondary arc at
     impact point (`impact_spark`) when game detects hit; `whoosh` sound cue.
   - Requires semantic anchors on the rig (`weapon_base`/`weapon_tip` or `hand_r`).
2. **Authored arc primitive** (simple/fixed swing):
   - `surface` layer `arc` (annular sector: inner/outer radius, start/end angle, thickness,
     segments/taper) sweeping in front of the character with `slash_arc` shader (UV scroll,
     edge glow/fade, noise), curves rotating/sweeping, alpha fade over 0.25 s.
   - Game triggers it with character transform/anchor and params (`angle`, `radius`,
     `color`), plus impact sparks/sound where appropriate.

The effect knows nothing about “sword” or hit timing; gameplay/animation cues choose when and
where to play it, and hit detection is game logic.

## 8. Research & prototyping plan

Because effects are the least familiar area and the highest creative ceiling, start with
bounded spikes before locking the format:

### Spike 1 — Godot native capabilities inventory (1–2 days)

Build throwaway Godot 4.8 scenes testing:

- `GPUParticles3D` + `ParticleProcessMaterial`: emission shapes, turbulence, curves,
  sub-emission possibilities, trails, collision/attractors, flipbook sheets, local vs global
  coordinates, one-shot bursts, performance with 100–1000 particles.
- `CPUParticles3D` fallback/headless behavior; `MeshInstance3D`/`MultiMesh` for many
  billboards if needed.
- `RibbonTrailMesh`/`ImmediateMesh` ribbon feasibility, screen-facing ribbons, sword arc.
- ShaderMaterial presets: flipbook, UV scroll, additive, soft depth fade, fresnel shell,
  hex/ripple dome, dissolve; verify glow requires `Environment.glow_enabled`.
- Output: notes + minimal prototype scenes/screenshots; decision on native-node mapping.

### Spike 2 — Data schema ↔ runtime prototype (2–3 days)

- Implement a throwaway JSON→nodes builder for 3 layer types (particles, surface/shader,
  light) and 5 example effects from §7; measure visual result and authoring ergonomics.
- Validate whether curves/params syntax is expressive enough; check flipbook UV behavior,
  overdraw/transparency sorting, scale units, local vs world emission.
- Decide whether a `VoxelModelInstance` layer should reuse snapshot cache (yes likely).

### Spike 3 — Studio preview UX + timeline (2–3 days)

- Prototype the Effets page: layer list, inspector, 3D preview with dark/light background,
  play/scrub timeline, anchor preview model, flipbook preview.
- Output: field/widget list, page layout, what needs custom widgets (curve editor, sheet
  preview).

### Spike 4 — Network/event + anchor integration (1–2 days)

- Prototype generic `voxel_effect` payload broadcast with a real host/client:
  one-shot explosion + followed projectile trail + aura loop; measure packet frequency
  (only play/stop/params updates, no per-particle data), late join behavior.
- Verify anchor transforms from entity/rig model and trail sampling.

### Spike 5 — Budgets/performance (1–2 days)

- Stress 50–200 concurrent effects, 5k–20k particles, many dynamic lights; measure frame
  time on target hardware; define pooling/culling/budget defaults and LOD strategy (billboard
  LOD, lower particle counts at distance).

Deliverables: `docs/research/effects-*` notes, prototype scene(s) not merged into production,
finalized V1 schema/API and implementation backlog.

## 9. Implementation phases (after spikes)

**VFX V1 — Core runtime + Studio**
- Content type `effect` + validation + loader; `VoxelEffectKit` runtime for `particles`,
  `billboard`, `surface` primitives, `mesh` (existing models), `light`, `sound` (if audio kit
  ready); curves/params/timeline; pooling/budgets/culling; Studio Effets page with preview;
  basic shader presets; generic `voxel_effect` network event; tests headless + example
  effects in mini_minecraft (explosion + dome + projectile trail).

**VFX V2 — Composition & advanced layers**
- Child rules (on_start/at_end/interval/distance/event, budgets/depth), trails/ribbons,
  anchor attachments, model overlay/emissive shader, flipbook preview editor, more presets,
  parameter updates on live handles, sound/audio integration enrichment.

**VFX V3 — Polish/scale**
- Decals/overlays, collision/forces where needed, LOD/instancing/pool tuning, performance
  telemetry, world/entity persistent loops, integration with environment/weather (rain/snow
  emitters, atmospheric particles).

## 10. Open questions / decisions needed

1. **Native Godot vs custom engine**: confirm native-node wrapper is enough after Spike 1.
2. **Schema complexity**: how much of Godot’s process material to expose directly vs curated
   presets (curated fields avoid huge UI; advanced/custom params escape hatch?).
3. **Parameter expressions**: simple params only vs limited math/curve references between
   params/layers.
4. **Shader policy**: preset list owned by framework vs game-registered shaders; how Studio
   discovers custom presets in code.
5. **Surface primitives**: which primitives in V1 (quad/ring/sphere/hemisphere/capsule/arc);
   UV conventions; normals/two-sided/soft intersection.
6. **Network**: reliable play/stop events vs optional unreliable; instance id clearing;
   interest/visibility filtering for far effects.
7. **Authoring scope**: flipbook editor/curve editor effort now vs later; who creates PNG
   sheets (EreliaStudio external art pipeline?).
8. **Headless/dedicated server**: no effect rendering; ensure server APIs never instantiate
   GPU nodes.
