# Voxel visuals — materials, glow, torches, animated frames and render groups

Status: **voxel vertical slice implemented in 0.25.0** (this document remains the design
analysis/record; implementation spec: `docs/VOXEL_VERTICAL_SLICE.md`). This is a clean design: **no backward compatibility is required**;
existing packs, scenes and tests can be broken and rewritten. Scope decisions come from
[`questions/`](questions/README.md) (Q1–Q20, Q40b amended); the implementation spec is
`docs/VOXEL_VERTICAL_SLICE.md`.

## 1. State before the 0.25.0 voxel vertical slice (historical)

- `VoxelDefinition` carries: registry id, display name, `VoxelShape`, `slot_sprites`
  (`slot -> index in the pack atlas`), `fallback_color`, and a single `translucent` boolean.
- `VoxelRegistry` owns **one** atlas texture/grid and builds **two** `StandardMaterial3D`
  instances for the whole registry: one opaque (albedo atlas or vertex colour) and one
  translucent (alpha, cull disabled).
- The mesher (`voxel_mesher.cpp`) classifies each cell as opaque or translucent and writes
  vertices into `MeshArrays::vertices` or `MeshArrays::translucent_vertices`. A chunk gets at
  most two `MeshInstance3D` nodes (`Chunk`, `ChunkTranslucent`), each with a single
  `ArrayMesh` surface. Collision is built from all faces of both buckets (one shape serves
  both rendering and physics).
- No emission/glow, no per-voxel material or shader, no animated frame support, no non-solid
  render geometry outside the render shape, no voxel light emission.

This works for a single-atlas block game but cannot express per-voxel atlases/materials,
animated tiles, realistic emitters or independent collision shapes.

## 2. Decisions that drive this design

- **Scope now = voxel vertical slice only** (Q1). One material per voxel, per-voxel atlas
  shared when wanted, flipbook tiles declared on voxel slots, two shapes, greedy collision,
  tags/targeting, realistic lights.
- **One material per voxel** (Q9). No `slot_materials`; parts are slots/tiles inside the
  voxel's atlas. A voxel's material may define static tiles and animated tile groups in its
  atlas, so the torch stays one voxel, one mesh and one material (Q9b: static handle tile +
  animated flame tiles).
- **Atlas per voxel, shared when wanted** (Q8). Each voxel can have its own atlas, potentially
  shared with all or part of the other voxels. **The mesher produces one mesh per atlas**
  (per chunk), not one mesh mixing unrelated atlases.
- **Everything non-solid lives in the render shape** (Q10): crossed flame quads, grass,
  vines… are render polygons; there is no `render_parts` helper.
- **Flipbook only, driven by the voxel slot** (Q11/Q11b). No `uv_scroll`, no per-cell phase.
  The shape defines slots (UVs on triangles); the voxel declares for each slot: start tile,
  number of following frames, duration (seconds or ms), and for multi-tile slots the tile
  offset/stride per frame. Frames must be consecutive in the atlas and the same size. The
  fixed base render shader substitutes frame UVs directly (no N meshes).
- **Two shapes, two editors** (Q5/Q6/Q7/Q17/Q20): `render.shape` required, `collision.shape`
  optional (absent = no collision mesh = traversable, no flag). Separate render shape editor
  and collision shape editor (simplified kernel, dedicated geometry-only file format, box and
  convex helpers). Import render → collision is an explicit copy, simplified manually.
- **No shader in the addon except fixed base render shaders** (Q2/Q40/Q40b amended): the
  addon ships two fixed, non-modifiable base render shaders — one for voxels, one for
  characters. The voxel chantier ships only the voxel shader; the character shader comes
  with the character/entity chantier. Effect shaders are registered by id by games; no
  shader presets in the addon, no shader code in packs.
- **Emission and dynamic light are separate** (Q13), pooled with budget/shadows (Q14).
- **Tags are free-form** (Q18), **raycast filtering uses a callable** (Q19/Q19b).
- **Greedy collision merging** with mixed final physics representation is accepted (Q15),
  one static collision layer initially (Q16).

## 3. Material and atlas model

### 3.1 Material asset

Add a reusable data type **`material`** (`materials/<id>.json`) in the pack, editable in a
Studio **Materials** page. Each voxel references **exactly one** material id. Many voxels can
reference the same material, and several materials may share the same atlas asset if needed.

A material owns:

- an **atlas** (texture PNG + columns/rows tile grid; tiles are the grid cells, equally
  sized) and its filter/wrap settings;
- shading parameters: tint, roughness, metallic, alpha mode, cull mode, **emission**
  (visible glow/bloom);
- surface/translucency flags used by render groups (`alpha_mode`: opaque / alpha_scissor /
  alpha_blend).

Per Q11/Q12, tiles and flipbook animation are **not declared on the material**: the voxel
slot chooses its start tile, tile span and flipbook parameters (§3.2). No global pack atlas
special case. No shader id or params on the material: the voxel base render shader is fixed
in the addon (Q40b).

Sketch:

```json
{
  "id": "torch",
  "name": "Torch",
  "atlas": {
    "texture": "textures/materials/torch_atlas.png",
    "tile_size": 16,
    "columns": 4,
    "rows": 4
  },
  "tint": [1.0, 1.0, 1.0, 1.0],
  "roughness": 0.9,
  "metallic": 0.0,
  "alpha_mode": "alpha_scissor",
  "cull_mode": "disabled",
  "emission": { "color": [1.0, 0.65, 0.2, 1.0], "energy": 2.5 },
  "surface": "opaque"
}
```

(Exact field names/schema are fixed by the implementation spec; the above is illustrative.)

### 3.2 Tiles and flipbook animation

- The atlas is a grid of equally sized **tiles**. A shape slot's UVs and the voxel's slot
  configuration select tiles in that atlas.
- **Only `flipbook` exists** (Q11). Frames are consecutive tiles in the atlas with the same
  tile size; no `uv_scroll`, no pulse preset, no per-cell phase.
- **Animation is declared on the voxel slot, not in the shape and not on the material
  globally** (Q11/Q12):

  ```json
  {
    "id": "torch",
    "render": { "shape": "torch_render" },
    "material": "torch",
    "slots": {
      "post":  { "tile": 0 },
      "flame": {
        "tile": 4,
        "animation": {
          "frame_count": 8,
          "duration_ms": 700,
          "frame_stride": 1
        }
      }
    }
  }
  ```

  - `tile`: start tile index in the material atlas.
  - `animation.frame_count`: number of following frames after the start tile.
  - `animation.duration_ms`: total duration of the loop (seconds or milliseconds accepted
    by the schema, one canonical representation in runtime data).
  - `animation.frame_stride`: tiles to skip per frame for multi-tile slots (e.g. a 2×2-tile
    voxel uses stride 2 so each frame samples the next 2 consecutive tiles); default 1.
- **Shader-side substitution, no N meshes**: the fixed base render shader computes the
  current frame from time and replaces the tile UVs directly. Per-triangle vertex data
  carries the frame count and offset/stride to apply per frame; the shape UVs stay the base
  UVs. No CPU mesh rebuild per frame.
- **No phase**: all instances of the same voxel animate synchronously (Q11b).

### 3.3 Studio / authoring

- **Materials page**: CRUD, atlas texture picker + tile grid, tint/roughness/metalness,
  alpha/cull/emission, live 3D preview with a selectable preview environment so
  emission/bloom/roughness are judged realistically.
- **Voxel page**: pick the single material, map shape slots to tiles and flipbook parameters
  (start tile, frame count, duration, stride) with an animated slot preview, edit tags.
- **Shape pages**: separate render shape editor (slots/UVs) and collision shape editor
  (geometry-only kernel, box/convex helpers, import from render shape copy action).
- Packs stay data-only: JSON + PNG; shader code is never stored in packs.

## 4. Shapes, slots and collision

### 4.1 Render shape

- `render.shape` is required and holds **all** visual geometry of the cell: solid-looking
  faces and non-solid geometry alike (crossed flame quads, grass, vines, flowers…). There is
  no `render_parts` feature (Q10).
- Polygons carry slots and UVs. Slots are just named regions; the voxel's single material
  provides the atlas, and the voxel's `slots` map chooses tiles/flipbook per slot.
- The render shape editor authors slots/UVs; the collision shape editor never sees them.

### 4.2 Collision shape

- `collision.shape` is optional. **Absent = no collision mesh = traversable** (vines, grass,
  flowers, flames, fluids, decorative props). No `"none"` id, no `solid`/`obstacle` flag
  (Q17).
- **Separate editor and simplified kernel** (Q5): the collision shape editor is distinct from
  the render shape editor and works on a simpler geometry kernel; it supports polygons/CSG
  plus dedicated **box** and **convex** helpers (Q7).
- **Dedicated collision file format** (Q20): geometry only, no slots, UVs or materials.
- **Import render → collision = explicit copy** (Q6): a Studio action “Import from render
  shape” copies geometry only into the collision shape; the author simplifies it manually
  (delete flame quads, replace with a box, etc.). No runtime link; visual edits never change
  physics silently; explicit re-import/replace is possible.
- `turns`/`flip` cell orientation applies to both shapes with the same convention. V1 shapes
  stay inside the unit cell.

### 4.3 Runtime chunk collision and greedy meshing

- The collision builder reads **only** collision shapes + cell orientations + positions; it
  never sees render geometry, meshes, slots, materials or decorative polygons.
- **Greedy merging** (Q15):
  - full-cube/box collider cells are merged into larger boxes per chunk (3D greedy box
    merging: rectangles per layer then vertical extrusion);
  - partial shapes (slopes, stairs, convex pieces) bake oriented polygons then greedily merge
    coplanar touching faces sharing the same plane/normal and **merge key**; skip internal
    contact faces; non-mergeable pieces fall back to convex/trimesh;
  - the merge key includes collision shape id + orientation + optional future collision
    layer/flags (one static layer initially, Q16);
  - merging is chunk-local (chunks stream independently);
  - physics representation per chunk: `StaticBody3D` with merged `BoxShape3D` /
    `ConvexPolygonShape3D` shapes or a compact `ConcavePolygonShape3D` built from greedy
    faces — mixed representation allowed (Q15), chosen per collider type after benchmarks;
  - deterministic output order for tests; collision cached/rebuilt per chunk on voxel
    id/orientation changes and chunk loads; render/material/texture changes never touch it;
  - tests compare greedy collision against naive per-cell collision (walkability, raycasts,
    slopes/stairs/corners, no holes/overlaps) and expose collider shape/triangle stats.
- `VoxelWorld.collision_enabled=false` still disables physics.

### 4.4 Voxel tags and targeting

- Voxel definitions carry generic data-only **tags** (`"tags": ["plant", "decorative"]`),
  stored in the registry snapshot, edited in Studio (tag chips on the Voxel page). No
  reserved tags and no implicit engine semantics; games own their conventions (Q18).
- **Helpers**: `get_voxel_tags(cell)` / `has_voxel_tag(cell, tag)` let game code drive
  gameplay (slow/climb, sounds, interactions, effect triggers…).
- **Targeting filter is a callable** (Q19/Q19b): `raycast_voxel` accepts a callable that
  returns `true`/`false` for a candidate voxel (e.g. accept only voxels carrying a tag the
  game cares about). No tag-list option in the raycast API. Exact callable arguments are
  fixed in the implementation spec.
- **Decoupled from collision**: a traversable vine can still be targeted by default; a solid
  block can be rejected by the game's callable. Targeting never changes physics.

### 4.5 Campfire example (replaced the initial torch demo in 0.25.1)

- **Material `campfire`**: 4×2 atlas (32 px tiles) with a wooden slab side tile, a charred
  ember top tile and four consecutive flame frames.
- **Render shape `campfire_render`**: wooden slab faces (slots `base_side`/`base_top`) + two
  crossed quads on top as render polygons with slot `fire`; one material `campfire`; full-tile
  UVs inset by one texel so nearest sampling never touches a neighbouring tile.
- **Voxel `campfire`**: `render.shape = campfire_render`, `material = campfire`,
  `slots.base_side.tile = 0`, `slots.base_top.tile = 5`, `slots.fire = {tile: 1,
  animation: {frame_count: 4, duration_ms: 700, frame_stride: 1}}`, light profile and
  `collision.shape = campfire_collision`. Physics never collides with the flames.
- **Collision shape `campfire_collision`**: slab box `[0.04,0,0.04]..[0.96,0.25,0.96]`
  created in the collision editor (or by importing `campfire_render` and keeping/replacing
  the slab box only).
- One mesh group per atlas; the flames are part of the same mesh/material as the slab, with
  shader-side tile substitution.

## 5. Glowing voxels and realistic lighting

No Minecraft-style light propagation (no skylight/blocklight flood fill, no per-cell light
levels, no remeshing on light changes). Lighting relies on Godot’s realistic rendering
(sun/ambient/PBR/shadows/glow) plus data-driven dynamic lights.

### 5.1 Emissive surfaces

- `emission` (color/energy) on the material — **separate from dynamic light** (Q13).
- Bloom/glow comes from the environment (`Environment.glow_enabled`, HDR/tonemap/exposure),
  configured by the game/preview — not a voxel property.
- Works on any voxel slot using that material: torches, glowing runes, lava, crystals.
- Emissive surfaces do not illuminate neighbours by themselves.

### 5.2 Realistic voxel light emitters

`light` on the **voxel definition** (separate from material emission):

```json
"light": {
  "type": "omni",                       // omni | spot
  "color": [1.0, 0.72, 0.35, 1.0],
  "energy": 1.6,
  "range": 9.0,
  "attenuation": 1.2,
  "offset": [0.5, 0.65, 0.5],
  "shadow": true,                       // limited by budget
  "flicker": { "amplitude": 0.08, "speed": 6.0 }
}
```

- A client-side `VoxelLightManager` watches loaded chunks/edits, collects luminous cells per
  profile, and maintains pooled Godot `OmniLight3D`/`SpotLight3D` instances.
- **Budget/culling**: global budget and distance culling from the camera; nearest/highest
  priority lights get shadows, default max **4–8 shadowed lights**, the rest unshadowed
  (Q14); far lights can fall back to emission-only.
- **Deterministic flicker**: cell hash/seed drives phase; no network traffic (all clients
  derive lights from voxel data + registry).
- No gameplay light queries; gameplay rules remain game-side.

### 5.3 Environment / realistic lighting note

Environment profiles (sky, sun/moon, ambient, fog, glow, SSAO/GI/tonemap) are outside the
approved voxel scope (Q47 docs-only) but the Studio preview provides a selectable preview
environment so material emission/roughness can be judged realistically.

## 6. Render groups & chunk mesh grouping

### 6.1 One mesh per atlas

Decision Q8: **the mesher produces one mesh per atlas**. Clean model (no legacy opaque /
translucent buckets):

1. Render group id = **atlas id** (material/atlas asset), resolved from the voxel's single
   material. A voxel has exactly one material, hence one group.
2. `ShapeDefinition`/`VoxelStyle`/`ShapePolygon` store slot names + slots map to tiles; the
   voxel's slot animation data is carried into per-triangle attributes for the base shader.
3. `MeshSpec` templates are keyed by `(shape, orientation, atlas, slot side)` as needed.
4. `MeshArrays` becomes a set of `SurfaceArrays` keyed by atlas/group id; the mesher writes
   each cell's faces into its atlas group. Occlusion uses the material's `translucent` /
   `occludes` flags.
5. `VoxelWorld::_apply_mesh` builds **one `ArrayMesh` with one surface per non-empty atlas**
   per chunk (one `MeshInstance3D` per chunk; split into extra nodes only if a group needs a
   different render layer/shadow setting), assigning the cached material per surface.
6. Material/atlas cache keyed by material/atlas id in `VoxelRegistry`/`VoxelWorld`; rebuilt
   on `set_registry`/content reload.
7. Collision is built independently from `collision.shape` (§4.3), never from render
   surfaces/groups.
8. Stats expose `surfaces`, `atlases`, per-group triangles/materials so tests/tools can
   assert grouping.

### 6.2 Multiple materials sharing an atlas

**Resolved in the implementation spec**: render surfaces are keyed by material render
parameters (atlas + columns/rows + tint + roughness + metallic + alpha_mode + cull_mode +
emission). Materials sharing the same atlas **and identical parameters** merge into one
surface; materials with different parameters produce separate surfaces while the PNG texture
is still shared/loaded once. Each voxel still references exactly one material; the default
authoring path remains one material per atlas shared by many voxels.

### 6.3 Performance considerations

- Surfaces/draw calls scale with the number of **atlases** used in a chunk, not voxels.
- Template cache memory grows by `(shape, orientation, atlas/slot)` combinations used.
- Transparent groups need correct sorting/depth settings; keep them separate from opaque
  groups where needed.
- Crossed quads add 4 triangles per voxel to chunk meshes; cheap, no per-torch nodes. Use
  alpha-scissor/dither to limit overdraw.
- Existing occlusion tests are rewritten to the new multi-atlas-surface model (no legacy
  two-bucket assertions).

## 7. Animated voxel rendering (flipbook tiles)

Confirmed requirement: torches need animated flame quads, so flipbook tiles are a
first-class feature.

### 7.1 Scope

- Only **flipbook** (Q11): consecutive same-size tiles in the voxel's atlas. No `uv_scroll`,
  no phase, no per-cell stagger.
- Applies to any slot of the render shape, including non-solid crossed quads.
- Declared on the voxel slot (start tile, frame count, duration, frame stride); the shape
  owns slots/UVs; the material/atlas owns the tiles.
- Frame selection/UV replacement happens **in the fixed base render shader**; no CPU mesh
  rebuild per frame and no N-frame meshes.
- Geometry animation (moving flames, doors, gears) stays in models/props/effects; voxel
  flipbook only swaps tiles.

### 7.2 Implementation approach

1. **Per-triangle data**: shape UVs (base UVs) + frame count + frame offset/stride per frame
   (for multi-tile slots), fed to the base shader; timing comes from the slot animation
   (baked into per-triangle/vertex data or group uniforms as the spec decides).
2. **Shader**: the single fixed base render shader of the addon computes current frame from
   time and replaces the tile UVs directly; same shader handles emission, alpha modes and
   standard PBR-ish params. No user shader presets for voxels/characters.
3. **Validation/preview**: Studio validates consecutive tiles/same size/stride and previews
   the flipbook on the voxel sample. No sheet authoring tool initially.
4. **No phase** initially (all instances in sync).

### 7.3 Examples

- Campfire flame: crossed quads in `campfire_render` (slot `fire`, 4 frames / 700 ms),
  emission, light profile; wooden slab shares the material.
- Torch/lantern/portal: flipbook tiles on shape faces/slots.
- Water/lava later: static first, animated tiles later per fluid plans, no collision.

## 8. Approved voxel chantier (only scope approved now)

Q1: **voxels only first** — entities, VFX and fluids are scoped later and need their own
approved spec. Within the voxel chantier, the work covers:

- **Data/model break**: materials with per-voxel atlases (shared when wanted), one material
  per voxel, slots + slot flipbook params, emission vs light separation, tags; shapes carry
  slots/UVs and all non-solid geometry; optional geometry-only collision shapes with a
  separate editor/kernel and explicit render→collision copy import.
- **C++ mesher/renderer**: one mesh/surface per atlas, per-triangle flipbook attributes,
  fixed base shader, no legacy two-bucket/global-atlas paths; emission; occlusion updated.
- **Collision**: chunk collision built only from collision shapes, greedy box merging +
  coplanar face merging, mixed physics representation, per-chunk cache, comparative tests
  and stats.
- **Targeting/tags**: data-only tags, Studio tag editing, `get_voxel_tags` /
  `has_voxel_tag`, `raycast_voxel` callable filter.
- **Lights**: `light` profiles on voxels, pooled `OmniLight3D`/`SpotLight3D` manager with
  budget, distance culling, 4–8 shadowed lights max, deterministic flicker.
- **Studio**: materials page, voxel page updates (single material, slot tiles/flipbook,
  tags, light), render shape editor (slots/UVs) and collision shape editor (separate,
  simplified, box/convex helpers, import-from-render copy), previews.
- **Demo/tests**: campfire example in `examples/mini_minecraft/` (wooden slab + crossed
  animated flame quads + light; slab-only collision shape), rewritten demo packs/tests,
  headless + Studio tests, full suite green.

The detailed short implementation spec goes in the repository `docs/` and must be validated
before coding (Q49). Entities (replication + persistence from V1), VFX (spikes then 4
reference cases), fluids (water + lava profiles) are documented in their own analyses and
questionnaire answers but are **not** part of the current implementation scope.

## 9. Risks / remaining spec questions

- **Shared atlas with different render params**: define whether materials sharing an atlas
  must share shading params or how groups are keyed.
- **Flipbook vertex data budget**: packing frame count/stride/timing per triangle/vertex and
  caching templates; confirm attribute layout in the C++ mesh format.
- **Transparency sorting/overdraw** with crossed quads and translucent atlas groups.
- **Dynamic light budget/shadows** policy details (priority function, shadow update).
- **Greedy collision**: exact merged representation (`BoxShape3D`/convex pieces vs compact
  `ConcavePolygonShape3D`) per collider type after benchmarks; merge key details; validation
  of simplified collision shapes.
- **Collision shape editor kernel**: box/convex helpers, polygon/CSG subset supported V1.
- **Studio ergonomics**: collision import copy workflow, tile/animation picker UX.
- **Packs sync at connection** was approved in Q47 but concerns multiplayer/pack
  distribution, not the voxel renderer; its own spec is needed later.


## 10. Spec-locked refinements (draft `docs/VOXEL_VERTICAL_SLICE.md`)

These points were locked while drafting the short implementation spec (awaiting user
validation):

- **Render grouping by material** (§6.2 resolved above).
- **Two fixed base shaders** (Q40b amended): one voxel shader shipped and used in this
  chantier, one character shader deferred to the character/entity chantier.
- **Material vs slot**: material = atlas grid + render params; voxel slot = tile(s) +
  flipbook parameters.
- **Flipbook data**: `frame_count` is total frames including the start tile; duration
  accepted as `duration_ms` or seconds `duration`; optional `tile_span [w,h]`; default
  `frame_stride = tile_span.x`; frames validated inside the grid and non-overlapping; one
  per-vertex `ARRAY_CUSTOM0` RGBA float `(start_tile, frame_count, frame_stride,
  duration_seconds)` read by the fixed shader.
- **Light defaults**: `max_lights = 32`, `max_shadow_lights = 4`, `max_distance = 64.0`
  (configurable on `VoxelLightManager`).
- **Collision editor V1**: base cube, add/subtract box, convex prism, face extrude/cut,
  explicit import-copy from render shape, undo/reset/delete, 3D preview, validation;
  geometry-only collision files store final convex polygons.
- **Collision runtime V1**: greedy `BoxShape3D` for merged full-cube cells by
  `(collision shape id, orientation)` + greedy coplanar faces in `ConcavePolygonShape3D`
  for partial shapes; per-chunk signature cache; `ConvexPolygonShape3D` possible later only
  if benchmarks justify it.
- **Raycast callable**: `raycast_voxel(from, direction, max_distance, filter = Callable())`;
  filter called as `filter.call(cell, voxel_id, tags)` returning true to accept; false/non-
  true skips and continues.
- **Campfire demo**: seeded by the example layer (`examples/mini_minecraft/`), not the
  addon; material emission applies to all slots (slab included) per Q9b/Q13. Initial torch
  demo replaced by the campfire in 0.25.1.
