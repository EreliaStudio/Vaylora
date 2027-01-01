# Voxels, materials, shapes, collisions, tags

## Q5 — Two shapes per voxel

**Question:** Confirm `render.shape` is required and `collision.shape` is optional; both are
`shape` assets handled by the same editor/geometry kernel, but collision shapes require no
slots, UVs or materials.

**Recommendation:** Yes; collision mode in the shape editor uses simplified convex
polygons/CSG without slots/UVs/materials.

**Answer:** **DECIDED — Separate editors.** The render shape editor and a dedicated collision shape editor are separate tools; the collision editor uses a simplified geometric kernel and needs no slots, UVs or materials for collision shapes.

## Q6 — Import render shape into collision shape

**Question:** Should "Import from render shape" be an explicit **copy** (no runtime link) that
copies geometry into the collision shape, then the author simplifies it manually, with an
explicit re-import/replace possible?

**Recommendation:** Yes, copy only; visual edits never silently change physics.

**Answer:** **DECIDED — OK reco.** "Import from render shape" is an explicit one-shot copy (no runtime link); the author simplifies manually afterwards; explicit re-import/replace is possible. Visual edits never change physics silently.

## Q7 — Collision shape primitives

**Question:** Should collision shapes contain only render-like polygons/CSG, or also dedicated
simplified boxes/convex primitives?

**Recommendation:** Same shape kernel plus box/convex helpers in the editor (easy
simplification and greedy merging).

**Answer:** **DECIDED — OK reco.** Collision shapes support polygons/CSG plus dedicated box and convex helpers in the collision editor (for easy simplification and greedy merging).

## Q8 — Material-owned textures

**Question:** Every voxel/slot/render piece references a material id; each material owns its
texture (PNG) or flipbook sheet — no global pack atlas. Should a material optionally own a
small atlas, or only a single texture/sheet initially?

**Recommendation:** Single texture/standalone sheet first; optional per-material atlas later
if needed.

**Answer:** **DECIDED — Per-voxel atlas, shared when wanted.** Each voxel can have its own atlas, potentially shared with all or part of the other voxels. The mesher produces one mesh per atlas (instead of one chunk mesh mixing unrelated atlases). This replaces the earlier "single texture per material / no atlas" recommendation.

## Q9 — Per-slot materials

**Question:** Can a voxel define `default_material` plus `slot_materials` (e.g. wood handle /
animated flame)?

**Recommendation:** Yes.

**Answer:** **DECIDED — One material per voxel.** Multiple parts are expressed through slots/tiles of the voxel's atlas; there are no per-slot separate materials (`slot_materials` dropped). See Q9b for the torch/static+animated tile consequence.

## Q9b — Torch with one material per voxel (follow-up to Q8/Q9)

**Question:** With one material per voxel (Q9), how does a single torch voxel combine a static
handle and animated crossed flame quads? The material's atlas can define static tiles and
animated tiles; slots reference a tile, so the handle stays static and the flame animates in
the same mesh/material (one voxel, one material). Alternatives were a two-voxel torch or
whole-material animation.

**Recommendation:** Animated tiles in the atlas.

**Answer:** DECIDED — Animated tiles in the atlas. A voxel's material may define static tiles and animated tile groups in its atlas; slots reference a tile. The torch stays one voxel, one mesh and one material: the handle uses a static tile, the flame quads use animated tiles. Q11 narrows the animation model to flipbooks declared on voxel slots.

## Q10 — Cross-plane flame placement

**Question:** Where should flame cross planes live:
- inside `render.shape` itself (two crossed quads as render polygons),
- or as a separate voxel-level `render_parts` entry (`cross_planes`)?

**Recommendation:** Both capabilities exist, but the primary path is inside `render.shape` (or
a Studio helper adding the crossed quads to the render shape); `render_parts` stays an
optional helper. Confirm your preference.

**Answer:** **DECIDED — Render shape only.** Everything non-solid (crossed flame quads, grass, vines...) is authored in the render shape; there is no `render_parts` helper.

## Q11 — Animated frame types

**Question:** Which animation types are required at minimum — `flipbook` (rows×cols, fps,
loop, start frame, optional ping-pong) and `uv_scroll`? Is per-voxel phase (deterministic
staggered frames) needed?

**Recommendation:** `flipbook` + `uv_scroll`, with optional per-cell hash phase.

**Answer:** **DECIDED — Flipbook only, driven by the voxel slot.** No `uv_scroll` and no phase.
- The shape defines slots (UVs already present on the triangles).
- The voxel declares, for each slot: start tile, number of following frames, and duration (seconds or milliseconds).
- Frames must be consecutive in the atlas and the same size; multi-tile slots specify the tile offset/stride to jump per frame (e.g. skip 2 tiles per frame for larger voxels).
- The render shader substitutes frame UVs directly (no N meshes); per-triangle data carries the frame count and the offset/stride to apply per frame.

## Q11b — Per-cell phase

**Question:** With flipbook animation declared on the voxel slot, should there be a deterministic
per-cell phase (hash of position) to desynchronize neighbouring flames, or none for now?

**Answer:** DECIDED — No per-cell phase. All instances of a voxel animate in sync for now.

## Q12 — Scope of animated frames

**Question:** Should frame animation be carried only by materials (thus applying to shape
faces and cross-plane render geometry), or must a voxel also declare global/per-face "render
frames"?

**Recommendation:** Everything through material profiles; a voxel can have multiple
slots/render pieces with different animated materials.

**Answer:** **DECIDED (resolved by Q11) — Declared per voxel slot.** The shape owns slots/UVs, the atlas/material owns tiles, and the voxel owns the animation parameters of each slot. No voxel-level global or per-face render frames.

## Q13 — Emission vs dynamic light

**Question:** Confirm `emission` (visible glow/bloom) and `light` (dynamic light illuminating
the world) are separate settings; a torch declares both, a glowing block can have emission
only.

**Recommendation:** Yes, separate.

**Answer:** **DECIDED — OK reco.** `emission` (material glow/bloom) and `light` (voxel dynamic light illuminating the world) are two separate settings: a torch declares both, a glowing block may have emission only.

## Q14 — Dynamic light budget and shadows

**Question:** Client pool of `OmniLight3D`/`SpotLight3D` derived from voxel/material `light`
definitions with color/energy/range/attenuation/offset/flicker/optional shadows, global
budget and distance culling. How many dynamic shadowed lights max by default?

**Recommendation:** Yes to the pooled system; a small budget (e.g. 4–8) of shadowed lights
for nearest/highest-priority lights, others unshadowed.

**Answer:** **DECIDED — OK reco.** Client pool of `OmniLight3D`/`SpotLight3D` derived from voxel `light` definitions (color, energy, range, attenuation, offset, flicker, optional shadows) with global budget and distance culling. Default max 4–8 shadowed lights reserved for nearest/highest-priority lights; the rest are unshadowed.

## Q15 — Greedy collision meshing

**Question:** Confirm greedy collision optimization:
- merge full-cube/box collider cells into larger boxes,
- greedily merge coplanar faces for partial shapes,
- cache/rebuild per chunk,
- comparative tests against naive per-cell collision.

Is a mixed final physics representation (`BoxShape3D` / `ConvexPolygonShape3D` /
`ConcavePolygonShape3D`, chosen per collider type) acceptable?

**Recommendation:** Yes to both.

**Answer:** **DECIDED — OK reco.** Greedy collision: merge cube/box collider cells into larger boxes, greedy coplanar face merging for partial shapes, per-chunk cache/rebuild, comparative tests vs naive per-cell collision. Mixed final physics representation (`BoxShape3D` / `ConvexPolygonShape3D` / `ConcavePolygonShape3D`) chosen per collider type is accepted.

## Q16 — Per-voxel collision layers/flags

**Question:** Do we need collision layers/flags (one-way, climbable, etc.) now, or is every
obstacle on the same static world layer initially?

**Recommendation:** One static layer initially; gameplay/targeting uses voxel tags. If
collision layers are added later, include them in the greedy merge key.

**Answer:** **DECIDED — OK reco.** One static collision layer initially; gameplay/targeting uses voxel tags. If collision layers are added later they join the greedy merge key.

## Q17 — Traversable voxels

**Question:** Confirm a voxel without `collision.shape` simply has **no collision mesh** and
is traversable; no separate `solid`/`obstacle` flag.

**Recommendation:** Yes; absence of collision shape is the whole rule.

**Answer:** **DECIDED — OK reco.** A voxel without `collision.shape` has no collision mesh at all and is traversable; no separate `solid`/`obstacle` flag.

## Q18 — Voxel tags

**Question:** Generic data-only `tags: [String]` on voxel definitions, editable in Studio,
with no implicit engine semantics. Keep all tags as game-defined conventions, or reserve a
few standard tags (e.g. `non_targetable`) in the addon?

**Recommendation:** No reserved tags; `get_voxel_tags` / `has_voxel_tag` helpers, conventions
owned by games/Studio docs.

**Answer:** **DECIDED — OK reco.** Data-only `tags: [String]` on voxel definitions, editable in Studio, no implicit engine semantics, no reserved tags in the addon; helpers `get_voxel_tags` / `has_voxel_tag`; conventions are owned by games and documented in Studio docs.

## Q19 — Targeting raycast filtering

**Question:** Should `raycast_voxel` accept an ignore-tag list only, or also a custom
predicate/callable variant in GDScript?

**Recommendation:** Ignore-tag list in the C++ raycast option + GDScript helper variant
accepting a callable filter when needed.

**Answer:** **DECIDED (superseded by Q19b) — Callable only.** The initial answer proposed a positive tag list (tags wanted; empty = accept all), but Q19b simplified it further: raycast filtering uses a single callable returning true/false per candidate voxel. No tag list in the raycast API.

## Q19b — Positive tag list semantics / callable simplification

**Question:** With a positive tag list (Q19), does a voxel match when it has at least one requested
tag (OR) or all requested tags (AND)? Should there also be a GDScript callable filter variant?

**Answer:** DECIDED — Callable only. The tag-list approach was abandoned as too many questions:
the raycast filter is simply a callable returning `true` or `false` for a candidate voxel.

## Q20 — Collision shape file format

**Question:** Must collision shapes be strictly stored without slots/UVs (dedicated collision
format), or may they reuse the render shape format while ignoring those fields?

**Recommendation:** Dedicated collision shape format with geometry only; import copies only
geometry.

**Answer:** **DECIDED — OK reco.** Dedicated collision shape file format with geometry only (no slots/UVs/materials); render→collision import copies only the geometry.
