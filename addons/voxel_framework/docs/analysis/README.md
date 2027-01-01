# Framework analysis — representing EreliaStudio worlds

These documents are **design analyses and proposals** (the voxel vertical slice was
implemented in 0.25.0; the other capabilities described here are not implemented yet). They cover
the generic capabilities the framework should eventually provide so EreliaStudio can build
arbitrary worlds (any art direction, atmosphere, entities, effects, audio and fluids) while
games keep their own rules, content and gameplay modules.

The framework stays game-agnostic: it provides data schemas, generic runtimes, services and
editor pages; concrete biomes, spells, monsters, projectiles, damage rules, etc. stay in the
game layer (`examples/`, Erelia, Vaylora, future projects).

## Documents

1. [Voxel visuals](voxel-visuals.md) — per-voxel atlases/materials (one material per voxel),
   flipbook tiles declared on voxel slots with a fixed base render shader, crossed/non-solid
   render geometry in the render shape, two independent shape editors (render + collision),
   realistic voxel lights (no Minecraft light propagation), greedy collision meshing, free
   voxel tags and callable raycast filtering, C++ mesher impact and authoring.
2. [Entities](entities.md) — generic entity runtime, visual catalogue vs game prototypes,
   native Godot extension (scripts/subclasses/hooks/signals), world objects, authoritative
   replication and persistence from V1, projectiles/props boundaries.
3. [Animation & audio](animation-audio.md) — Godot audio integration, sound catalogue and
   runtime kit, sound cues/events inside animations (sound + effect, open `type`), model-only
   sound bindings, model-independent articulation names so animations are reusable across
   models, ambience zones in V1.
4. [Visual effects & particles](visual-effects.md) — data-only VFX system, layer types derived
   from four concrete reference cases, native Godot nodes, shader registration by id (no
   shaders in addon except the fixed base render shaders), simple play-at-location API,
   studio preview, research spikes, fire-and-forget unreliable network trigger; effects are
   purely visual (no collision).
5. [Projectiles & effect triggering](projectiles-and-effect-triggering.md) — why the four
   projectile moments (cast windup, action, projectile, impact) are game-layer composition
   and how the generic effect/audio/entity APIs stay unaware of them.
6. [Fluids](fluids.md) — water **and lava** profile-driven fluids (distinct viscosity/flow
   speed): per-cell optional fluid metadata, server-side generic flow simulation service,
   fluid meshing/rendering, game-layer physics/hooks, saves/network, phases.

## Decisions recorded — scope questionnaire

The complete decision record is in [`questions/`](questions/README.md): Q1–Q49 plus follow-ups
Q9b, Q11b, Q19b, Q40b and Q41b, all answered.

Summary of decisions that shape the design:

- **Q1 Scope now = voxels only first.** Only the voxel vertical slice (materials/atlas,
  flipbook tiles, two shapes, greedy collision, tags/targeting, realistic lights) is approved
  for implementation now; entities, VFX and fluids come later with their own validated specs.
- **Q2/Q40/Q40b Shaders**: no shader presets in the addon; the addon ships exactly two fixed,
  non-modifiable base render shaders — one for voxels, one for characters (Q40b amended
  during the voxel spec; the character shader is built with the character/entity chantier).
  Custom effect shaders are registered by id from game code; packs store no shader code.
- **Q8/Q9/Q9b/Q11/Q11b/Q12 Voxel rendering**: per-voxel atlas, shared when wanted; mesher
  emits one mesh per atlas; one material per voxel; slots/tiles inside the atlas; flipbook
  only (no uv_scroll, no phase) declared on the voxel slot (start tile, frame count,
  duration, frame stride); UV substitution in the fixed base shader, no N meshes; no
  `render_parts` — all non-solid geometry lives in the render shape.
- **Q5/Q6/Q7/Q17/Q20 Shapes/collision**: render shape required; collision shape optional
  (absent = no collision mesh = traversable, no flag); **separate editors** with a simplified
  collision kernel (polygons/CSG + box/convex helpers) and a dedicated geometry-only file
  format; import render→collision is an explicit copy simplified manually.
- **Q15/Q16 Collision optimization**: greedy box merging + coplanar face merging, per-chunk
  cache, comparative tests vs naive; mixed `BoxShape3D`/`ConvexPolygonShape3D`/
  `ConcavePolygonShape3D` allowed; one static collision layer initially.
- **Q13/Q14 Lights**: `emission` and `light` separate; pooled `OmniLight3D`/`SpotLight3D`
  with budget, distance culling, deterministic flicker, default max 4–8 shadowed lights.
- **Q18/Q19/Q19b Tags/targeting**: free data-only tags, no reserved tags, helpers
  `get_voxel_tags`/`has_voxel_tag`; raycast filtering takes a GDScript **callable** returning
  true/false (no tag list).
- **Q21–Q27 Entities** (later): pure visual `entity` catalogue; native Godot extension
  (scripts/subclasses/hooks/signals, no custom component registry); optional visual;
  authoritative replication **and** persistence from V1; enriched prefab markers + data-only
  object placements; placed lights/effect emitters/sound sources are generic objects with
  framework-provided native pieces in one placement/streaming system.
- **Q28–Q34 Animations/audio** (later): mandatory articulation names (free vocabulary, strict
  validation); clean animation format break with events; runtime signal + optional binder;
  bindings stored on the **model only**; event types sound + effect with open `type`;
  ambience/music zones in V1; no default audio content in addon.
- **Q35–Q42 VFX** (later): research spikes first; native Godot nodes; layer types derived from
  4 concrete reference cases (caster cone energy, hex-scale protective dome, moving fireball,
  pickaxe slash + rock sparks); simple “play this effect here” API, trails = replaying the
  effect at successive positions, no child-effect rules; V1 Studio editor with layer list,
  inspector, preview Play/Stop, scrubbable timeline, simple curve fields; effects purely
  visual with zero collision; shaders registered by games for custom effects; fire-and-forget
  effect broadcast with no server state, unreliable by default; zero projectile/moment logic
  in addon.
- **Q43–Q46 Fluids** (later): after voxels/entities/VFX; static water first then simulation;
  water and lava required with distinct viscosity/flow speed driven by generic profiles;
  per-cell metadata, no waterlogging initially; generic simulation service in framework;
  physics constants (density/drag/buoyancy) stay game-side (no physics_hints in profile).
- **Q47 Out of scope now** (docs only): world descriptors, environment profiles, server mods,
  gameplay layer. **Pack data sync on player connection is in scope** (server supplies needed
  pack data if the player does not already have it).
- **Q48/Q49 Docs/process**: analyses stay in addon docs and are updated at each decision;
  detailed specs go in repository `docs/`; one approved chantier at a time: validated short
  spec → addon code → minimal example demo if useful → headless + Studio tests →
  docs/changelog/version → commit. Demo/test rewrite allowed (Q3); no speculative code.

## Current baseline (what already exists)

- Voxel world: CSG shapes, oriented voxels, single-atlas sprites/fallback colours,
  `translucent` flag, occlusion mesher with two surface buckets (opaque/translucent),
  streaming, edits/journal, saves.
- Data-only pack (`VoxelContentPack`): JSON + PNG, built-in shapes/voxels/parts/models/
  animations + custom content types, SHA-256 hash, zip export.
- Visuals: rigid parts/models/animations, pure `VoxelVisualEntity` catalogue (model, scale,
  role animations), Studio pages with previews.
- Prefabs: block grids + markers (`tag`, `text`, `position`, `anchor` placement).
- Generation: generic pass/column pipeline engine; concrete passes in games.
- Multiplayer: authoritative ENet server/client, external chunk stream, edit journal,
  server-authoritative players with prediction, multi-world.
- Saves: JSON slots, per-world config/spawn/journal/meta.
- Scripts: `VoxelScriptRunner` data-only timelines + replicated `voxel_script` payloads;
  concrete actions (forced moves, camera) in the example.
- UI/Studio: Slate & Cyan theme, creator pages, schema pages, prefab editor; Godot `Control`
  widgets used directly.

## Main gaps this analysis addresses

| Need | Current state | Decided direction |
| --- | --- | --- |
| Rich voxel look (glow, torches, atlases) | One `StandardMaterial3D` opaque + one translucent for the whole registry; single atlas | Material asset per voxel owning/pointing to an atlas (shared when wanted), one material per voxel, slots/tiles, emission, one mesh per atlas |
| Voxel collision decoupled from visuals | Collision derived from all rendered triangles | Two independent shape assets with **separate editors**: `render.shape` (slots/UVs, all non-solid geometry) + optional geometry-only `collision.shape`; absent = traversable; greedy box/face merging; mixed physics representation |
| Voxel targeting/interaction metadata | None | Free data-only `tags` + `get_voxel_tags`/`has_voxel_tag`; `raycast_voxel` callable filter; decoupled from collision |
| Realistic voxel lighting | Sun/ambient hardcoded; no light emission | Material `emission` (bloom) + voxel `light` profiles pooled into `OmniLight3D`/`SpotLight3D` with budget/culling/4–8 shadowed lights; Godot PBR/environment; no voxel light propagation |
| Animated voxel frames | None | Flipbook tiles declared per voxel slot (start tile, frame count, duration, stride) using consecutive same-size atlas tiles; substitution in the fixed base render shader; no uv_scroll/phase |
| Generic entities/world objects | Pure visual entities only; placed by game code | Pure visual entity catalogue + generic runtime (optional visual, transform, anchors, streaming, replication and persistence from V1); native Godot scripts/subclasses for gameplay |
| Open game features on entities | Subclass `VoxelVisualEntity` | Native Godot extension via scripts/subclasses/hooks/signals (no custom component registry) |
| Audio | None | Sound catalogue/kit/buses/3D fields + ambience/music zones (V1); animation sound events; model-only bindings; no default sounds |
| Sound slots in animations | Animations only transform tracks, node/slot names | Clean break: mandatory articulation-name tracks + events (`sound`, `effect`, open `type`) |
| Visual effects/particles | Removed/design notes | Spikes first, native Godot nodes, layers derived from 4 reference cases, simple play-at-location API, game-registered shaders, unr. fire-and-forget broadcast, purely visual |
| Projectile effects | Game-specific | Projectile and four moments 100% game-layer; reusable effect assets triggered by game code |
| Fluids | Translucent static voxels only | Water + lava profile-driven fluids: per-cell metadata, framework simulation service, separate fluid mesher, game-layer physics |
| World packaging/atmosphere | Environment hardcoded in example; single pack | Pack data sync on player connection approved; world descriptors, environment profiles, server mods, gameplay layer stay docs-only for now |

## Cross-cutting design principles

1. **Data-only packs**: JSON + binary assets (PNG; later OGG/WAV) contain no scripts. Shader
   code lives in framework/game GDScript/C++ resources — for voxels/characters only the fixed
   addon base shader; effect shaders registered by id from games. Packs store parameter
   values/textures/ids only.
2. **Explicit runtime**: effects, sounds, lights and scripts are played/triggered by game
   code; nothing is auto-attached to entities or voxels except intrinsic voxel properties
   (emission, light, collision, fluid).
3. **Server authority where it matters**: voxels, fluids, entities, gameplay state, effect
   triggers are decided by the authoritative server; clients render and predict only what is
   safe (player movement, local cosmetics). Effect broadcasts are fire-and-forget and keep no
   server state.
4. **Generic engine + game semantics**: framework knows concepts (visual entity, material,
   effect instance, fluid cell, sound cue), never rules. Games plug behavior through Godot's
   native mechanisms (scripts/subclasses/hooks/signals), custom content types, pass callables
   and script actions — no custom component framework.
5. **Clean break allowed (no backward compatibility)**: no legacy atlas special cases, no
   node/slot animation fallback, no deprecated formats kept working; schemas are versioned
   and existing packs/demo content are rewritten when needed.
6. **Authoring first**: every new asset type gets pack validation, Studio page/fields, 2D/3D
   preview and tests; EreliaStudio should never need to hand-edit opaque IDs.

## Suggested implementation order

Per Q1 and Q49, **one approved chantier at a time**:

1. **Voxel chantier — implemented in 0.25.0** (spec: `docs/VOXEL_VERTICAL_SLICE.md`): per-voxel
   atlases/material, slots + flipbook tiles, one mesh per atlas, fixed base render shader,
   two separate shape editors (render + geometry-only collision), copy import render→
   collision, greedy collision meshing, emission + pooled realistic lights, tags + callable
   raycast filter, Studio pages/previews, campfire demo (torch replaced in 0.25.1) +
   rewritten tests.
2. **Pack data sync on player connection** (Q47) — spec to write; server supplies pack data
   the player does not already have.
3. **Entities** (when separately approved): visual catalogue + runtime, native Godot extension,
   replication + persistence from V1, placements/markers, placed objects.
4. **Animation/audio** (when approved): articulation rigs, clean animation format break with
   sound/effect events, audio catalogue/kit + ambience zones.
5. **VFX** (when approved): research spikes then V1 derived from the 4 reference cases, Studio
   preview, network fire-and-forget broadcast.
6. **Fluids** (when approved): static water voxel first, then generic water+lava profiles,
   per-cell metadata, flow simulation, fluid mesher, saves/network.
7. **Later docs-only**: world/environment descriptors, layered packs HTTP distribution, server
   mods, gameplay data layer.

## Resolved voxel spec points (implemented in 0.25.0)

- Shared atlas: surfaces are keyed by material render parameters (atlas + grid + params);
  equal params merge, different params split while the texture is shared.
- Flipbook layout: per-vertex `ARRAY_CUSTOM0 = (start_tile, frame_count, frame_stride,
  duration_seconds)`; fixed shader UV substitution; `tile_span` maps multi-tile slots; templates
  keyed per voxel shape/orientation/material group/slot config.
- Lights: `VoxelLightManager` defaults 32 active / 4 shadowed / 64 m culling, priority sort,
  deterministic cell-hash flicker.
- Greedy collision: `BoxShape3D` for merged full cubes by `(geometry hash, orientation)` +
  `ConcavePolygonShape3D` with skipped internal full faces and coplanar unit faces greedily
  merged; per-chunk geometry signature cache.
- Collision editor V1: base cube, add/subtract box, convex prism, face extrude/cut, explicit
  copy-import from render shape, undo/reset/delete, 3D preview, validation.
- Studio: Matériaux page, separate Collision page, Voxel page with material/slots/flipbook/
  tags/light, prefab icons from material atlas.
- Campfire example seeded by `examples/mini_minecraft/` (`MiniVoxelCampfire`, wooden slab +
  crossed flame flipbook quads), four campfires in `spawn_room`, glow environment +
  `VoxelLightManager`.
- Raycast filter callable: `filter.call(cell, voxel_id, tags) -> bool`.

## Remaining open spec points (future chantiers)

- Pack sync on connection details (delta/full, hashing, progress UI) when its spec is written.
- Character base shader and model material migration (second fixed base shader, Q40b amended).
- Entities, animation/audio, VFX layer list derived from the 4 reference cases during spikes.
- Fluids profiles/simulation when their chantier is approved.
