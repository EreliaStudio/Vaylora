# Fluids — Minecraft-like water analysis

Status: **analysis / proposal — not implemented**.

## Decisions applied (scope questionnaire, supersedes conflicting text below)

- **Q43**: fluids come after voxels/entities/VFX; first stage = static water voxel without
  collision + animated tiles, then simulation.
- **Q44**: **water and lava** are both required from the first fluid releases, with distinct
  viscosity/flow speed (lava slower), driven by generic data-only profiles (no hardcoded
  fluid in the addon). Per-cell optional fluid metadata is kept; no waterlogging initially.
- **Q45**: generic simulation service in the framework (tick/queue/budget, profile-driven
  speed), gameplay hooks in games; source/flow 0–7, falling, drain, optional infinite
  sources, chunk-border propagation, slope preference if feasible.
- **Q46**: **no `physics_hints` in fluid profiles** — density/drag/buoyancy constants live in
  game controllers; the addon exposes fluid queries/events only; fluid voxels have no
  collision.
- **Q8/Q9b/Q11**: fluid rendering follows the decided voxel model — one material/atlas per
  voxel, flipbook tiles declared on slots (no `uv_scroll`, no shader presets in the addon).


## 1. Goals and scope

Goal: generic support for **fluids**, with water as the first and reference fluid, at a
Minecraft-like level:

- fluid cells with source/flowing levels, vertical falling and horizontal spreading;
- server-authoritative simulation with deterministic ticks and bounded cost;
- chunks/network/saves carry fluid state, late joiners see correct fluids;
- translucent animated rendering, surface heights, no solid collision, underwater look;
- game-layer hooks for swimming/buoyancy/damage/quenching/build rules, without baking
  gameplay rules into the addon;
- data-only fluid profiles and voxel definitions so EreliaStudio can author water/lava/other
  fluids and place them.

Non-goals initially: full CFD/realistic fluid simulation, arbitrary pressure systems,
waterlogging of arbitrary non-fluid voxels, buoyant rigid-body physics, client-side flow
prediction.

## 2. Current constraints in the codebase

- `Volume` holds only `ids` (`int32`) and `orientations` (`uint8`) per cell. There is no
  per-cell fluid metadata.
- `VoxelWorld` chunk network exchange (`export_chunk_volume` / `supply_chunk_volume`) and
  chunk hash cover ids + orientations only.
- `VoxelDefinition` has no `solid`/`fluid` flags. Collision is generated from **all** meshed
  geometry (`collision_from_arrays` combines opaque + translucent), so marking a voxel
  translucent does not make it non-solid. The voxel-visuals analysis proposes fully
  decoupled render/collision shapes (optional collision shape), so fluid voxels simply have
  no collision shape (no collision mesh).
- Mesher handles opaque/translucent faces with full-cube/slab/CSG shapes; no fluid-specific
  surface height merging (corner height interpolation between neighbors).
- Edits/journal entries are voxel cells (`cell`, `id`, `turns`, `flip`), applied/saved as
  voxel changes.
- Generation passes write ids/orientations; fluid source placement can be done by passes
  once fluid cells exist.
- Rendering has translucent material support; animated fluids would combine material shader
  presets (`voxel-visuals.md`) and environment/underwater hooks.

## 3. Data model options

### Option A — fluids as voxels with an extra per-cell fluid layer (recommended)

- Keep voxel cells as-is (a fluid block is a registered voxel type, e.g. `water`, with its
  shape/material/visual). Add optional per-cell **fluid metadata**:
  - `fluid_id` (or derive from voxel id mapping to a fluid type; one byte/levels array),
  - `level` (0–8: falling/source/flow levels), `falling` flag, maybe flow direction bits.
  - Could be a parallel `PackedByteArray` `fluids` per chunk (one byte per cell: encoded
    level+falling/type if one fluid per voxel; or separate arrays per fluid type later).
- Chunk volume export/network `supply_chunk_volume` extends with the fluid byte array
  (all-zero means no fluid; format version is bumped, no legacy chunk schema kept).
- Saves/journal include fluid edits when flow changes cells; or save fluid cells like voxel
  edits in the same journal cell record (`id` can be water level variant? better explicit
  fluid field).
- Mesher needs fluid-aware surface generation; collision excludes fluid cells / uses solid
  flag.

Pros: one cell model, same streaming/edits/generation pipeline, simple. Cons: multiple
fluids/waterlogging needs more bits later; per-cell metadata increases volume/network size
(1 byte/cell is modest).

### Option B — separate fluid volume layer per chunk

- Independent `Volume`/array for fluids (multiple fluids/levels, waterlogging possible).
- Cleaner separation but new streaming/network/save/generation APIs, duplicate chunk system;
  more work and memory.

### Option C — static fluid voxel first (no engine sim)

- Water is just translucent non-solid voxels; flow implemented game-side or omitted.
- Insufficient for Minecraft-like water; only acceptable as V0 visual placeholder.

**Recommendation**: Option A; keep the fluid byte optional and design the encoding with room
for future type/multiple fluids. V1 may even use a separate `PackedByteArray fluid_levels`
(0 = no fluid, 1..8 levels, high bit falling; water id from voxel definition fluid mapping).

### Cell encoding sketch (V1)

- Voxel id identifies fluid block (`water`, later `lava`), voxel definition has
  `fluid: "water"` profile id. Alternatively encode fluid type in byte; choose one:
  - **id-based**: fluid voxel def links to fluid profile; byte stores
    `(falling ? 0x80 : 0) | level` (0..8). Air = 0. Simple; multiple fluids each own voxel id
    (source/flow uses same voxel id + level byte). Waterlogged non-water block not supported
    in V1.
  - **byte-based type+level** (future): enough bits for type/level/falling.
- Orientation byte on fluid cells unused (0) unless flowing direction used for visuals.

## 4. Fluid profiles (data-only)

New pack content type **`fluid`** (`fluids/<id>.json`) + Studio **Fluides** page:

```json
{
  "id": "water",
  "name": "Eau",
  "voxel": "water",
  "level": {
    "max_spread": 7,
    "flow_delay_ticks": 2,
    "fall_delay_ticks": 1,
    "downfall_reach": 1,
    "can_create_sources": true
  },
  "render": {
    "material": "water_surface",
    "surface_height_step": 0.125,
    "underwater_fog": {"color": [0.1, 0.3, 0.5, 1], "density": 0.08}
  },
  "audio": {"enter_sound": "water_splash", "ambient_loop": "water_flow"}
}
```

- **Simulation params** (`level`) define flow distance/timing/source rules.
- **Render** references the voxel material/atlas model (`voxel-visuals.md`) and surface
  height/underwater overlay defaults; tile animation uses the slot flipbook model (no
  `uv_scroll`, no shader presets in the addon).
- **No physics hints in the profile** (Q46): density/drag/buoyancy constants live in game
  controllers; the generic world exposes fluid queries and cell data only.
- **Audio** references sound definitions if audio system exists; game-layer chooses
  triggers.
- Studio preview: water cell block preview / basin demo, flow distance/tick fields,
  material/shader preview.

## 5. World API and storage

Proposed `VoxelWorld` extensions (names indicative):

```gdscript
func set_fluid(cell: Vector3i, voxel_id: int, level: int, falling: bool = false) -> bool
func clear_fluid(cell: Vector3i) -> bool
func get_fluid(cell: Vector3i) -> Dictionary   # {type/voxel id, level, falling, source?}
func is_fluid(cell: Vector3i) -> bool
func get_chunk_fluids(coord: Vector3i) -> PackedByteArray
func supply_chunk_volume(coord, ids, orientations, fluids = PackedByteArray())
func export_chunk_volume(coord) -> Dictionary   # includes fluids
```

- `Volume` gains optional `fluids` array parallel to ids.
- Edit pipeline:
  - fluid flow updates produce fluid cell changes; distinguish **simulation edits** from
    player edit journal? Minecraft-like persistence: fluid state after flow should survive
    save/load. Options:
    1. Journal fluid cell changes via a generic cell update (id + fluid meta) as part of the
       authoritative world journal; save/replay exact final fluid state. This can grow the
       journal in flowing water; snapshot/compaction on save can rewrite compact journal.
    2. Persist a chunk fluid diff/snapshot; regenerate initial fluid from generator then
       replay. Simpler: include fluid metadata in journal edits:
       `{"cell": [x,y,z], "id": 12, "turns":0, "flip":false, "fluid": {"level": 4, "falling": false}}`
       and treat fluid changes as journal entries (debounced/coalesced per cell per save).
  - Server `edits_applied`/broadcast protocol: add optional fluid changes to chunk_edits or
    a dedicated `fluid_edits` batch; clients apply to loaded chunks, buffer for unloaded
    chunks like voxel edits; hashes/revisions cover fluid bytes.
  - `get_chunk_info`/stats expose fluid cells/updates.
- Generation passes: `ctx.set_fluid` / helpers + prefab/generation support placing source
  fluid cells; initial active fluid schedules after chunks load.

## 6. Server-side simulation

Gameplay-authoritative fluid tick service (candidate for framework generic service or
game-layer on top of generic fluid cells; recommendation: framework core scheduler since
flow rules are world physics, not game rules):

### 6.1 Cellular automaton (Minecraft-like)

Per fluid type parameters from profile:

- **Cell states**: source (level 0/source flag), falling, flowing levels 1..max_spread
  (e.g. 1 strongest near source, 7 weakest; or distance from source).
- **Update rules** (per fluid):
  - If cell below is empty or non-solid & can accept fluid → flow downward (falling state),
    preferentially; falling fluids spread at full strength when landing? (Minecraft: falling
    water spreads at level 1 when hitting floor).
  - Else spread horizontally to eligible neighbors (non-solid, not same/higher level fluid)
    with level+1 up to max_spread, preferring flow direction toward downhill nearest drop
    (optional directional slope search like Minecraft flows toward holes; can stage
    simpler uniform spread first, add slope preference later).
  - Source blocks stay unless removed/changed; optional infinite source rule (two adjacent
    sources + solid below → new source) config per fluid.
  - Blocked/removal: when support/neighbor removed or source removed, recompute affected
    cells; levels can recede/drain.
  - Fluid cannot occupy solid voxels; placing a solid voxel into fluid replaces/clears cell
    (game edit semantics) and wakes neighbors.
- **Scheduling**:
  - Queue of due cells `(coord, due_tick)` with level-delay; falling delay shorter.
  - Tick at fixed rate (e.g. 5 Hz / 200 ms, configurable); budget max cell updates per tick
    (e.g. 256) to avoid stalls; prioritize cells near observers/active chunks.
  - Only simulate cells in loaded/active chunks around observers plus pending border cells;
    store state for unloaded chunks; when chunk unloads, freeze queue entries; when reloads,
    resume/wake boundaries.
  - Chunk border propagation: neighbor chunk cells updated and schedule cross-border
    ticks; if neighbor chunk not loaded, mark dirty and process when loaded.
  - Deterministic ordering (sorted by tick/coord) for server consistency; no clients run
    simulation.
  - Edits wake relevant neighbors; source placement starts flow immediately/next tick.
- **Performance**:
  - Coalesce multiple updates into per-chunk remesh scheduling; only remesh affected
    chunks/neighbors once per tick; batch edit broadcasts.
  - Cache active fluid cells; sleep when no pending ticks; avoid scanning whole chunks.
  - Measure typical waterfall/river loads; budget per tick; optional simulation LOD radius.

### 6.2 Where simulation lives

- Framework generic fluid module can own cell metadata, rules/interfaces, update queue and
  meshing hooks; fluid profiles fields are data. Gameplay effects (damage, extinguishing,
  swimming, buckets, sponge, gates) are game-layer listeners/hooks on fluid events
  (`cell_changed`, `entity_entered`, `block_placed`) or queries.
- Alternatively V1 could implement flow in game layer on top of generic cell APIs to
  validate rules; once stable move generic scheduler into addon. Recommendation: design
  generic interface from start, keep concrete gameplay hooks in games.

## 7. Rendering / meshing

### 7.1 Geometry

- Fluids are **not solid**: fluid voxels have no collision shape (see `voxel-visuals.md`
  §4.3); chunk collision is built from collision shapes only, never from render geometry, so
  fluid meshes never collide. Greedy collision merging benefits solid banks only.
- Fluid surface shape:
  - **Simple V1**: fluid cells rendered as translucent blocks with level-based top height
    slabs/CSG-ish shape (`height = f(level)`), same face culling; not merged smoothly.
  - **Minecraft-like V2**: dedicated fluid mesher builds top surface heights per corner
    based on neighboring fluid levels (averaging corners), vertical side faces where
    exposed, no faces between two fluid cells, falling fluid columns; render in separate
    fluid surface/bucket (translucent) with correct sorting, depth write off/on configurable.
  - Mesher runs in chunk worker alongside voxel mesher; fluid changes trigger remesh
    scheduling; keep fluid meshing isolated `FluidMesher` class using same chunk volume +
    neighbors.
  - Optional waterlogged/flowing directions not needed V1.
- Collision/raycast:
  - world collisions skip fluids; player/entity physics queries fluid separately.
  - voxel raycast for block targeting may ignore or include fluids depending game; expose
    option.

### 7.2 Material & animation

- Use material profile/shader preset from `voxel-visuals.md`: translucent, fresnel, UV
  scroll/noise, tinted depth; maybe animated normals/flow direction via UV scroll; no need
  per-voxel texture frames.
- Underwater look: camera/player inside fluid → environment fog/tint overlay and/or
  post-process; generic environment region/overlay hook; game/example applies when local
  camera fluid query says inside water. `fluids` profile includes default fog/color;
  game can override.
- Surface faces at chunk borders must cull/merge correctly with neighbor fluid cells;
  neighbor volumes include fluid bytes.
- Water surface particles/bubbles/splash are effects triggered by game/fluid events, not
  core. Material sound hooks optional.

### 7.3 Performance/transparency

- Transparent fluid over transparent glass/multiple water layers sorting; avoid self
  overdraw via face culling and depth write config; limit water surface meshing updates.
- Use one fluid surface material group; combine water bodies in chunk mesh surfaces.

## 8. Physics & gameplay hooks (game layer)

Framework exposes generic queries/events; games decide rules:

- `world.get_fluid(cell)` / `get_fluid_at_position(Vector3)`; `is_fluid`; `get_fluid_type`.
- Game player controller can query fluid at feet/body to apply swimming, reduced gravity,
  drag, buoyancy, horizontal flow push, jump-out, underwater camera. `physics_hints` data
  can be read or ignored.
- Game entity components/projectiles can query fluid, trigger splash effects/sounds,
  extinguish fire, etc.
- Block placement/removal game rules; placing solid into fluid clears/replaces fluid cell
  via world API/edit; removing solid lets neighbors flow.
- Water/lava interactions, damage, infinite sources, buckets, sponge, boats, fishing are
  game/mod features; framework only provides hooks/fluid cell updates/events.

## 9. Network & saves

- **Chunk sync**: chunk payload includes fluid level bytes; hash covers fluid bytes; late
  joiners stream exact fluid state.
- **Updates**: flow changes batched per server tick (like `chunk_edits` or a dedicated
  `fluid_updates` message); clients apply to loaded chunks/buffer unloaded; no client
  simulation (optional local visual smoothing of surface height between updates later).
- **Journal/save**:
  - Extend edit record with optional fluid field; world journal records authoritative fluid
    cell changes so save/reload restores water state; coalesce per cell to limit growth.
  - `VoxelSaveStore` world config/journal schema bumped for fluid data; saves/packs are
    rewritten as needed (no compatibility layer for old saves); replay on chunk load.
  - Generated initial water sources deterministic from generator; only changes need journal
    (or initial generation provides baseline). Static source placement in generator/prefab
    can be deterministic; flowing results saved as edits/compact fluid snapshot.
- **Multi-world**: fluid queues per world on server; observer-driven active simulation;
  world switching separate state.
- **Dedicated server**: simulation runs headless without rendering; clients receive fluid
  bytes/updates and mesh locally (with material/shaders from pack).

## 10. Editor / authoring

- Studio **Fluides** page: profile fields/validation/preview; voxel page selects fluid
  profile on fluid voxel; prefab/generator palette can place fluid source cells (render
  preview as translucent block/water icon).
- Prefab editor: placing water blocks saves voxel id (source level default); fluid metadata
  not stored in prefabs (always source, deterministic), flow computed at runtime.
- Generation pass API: `ctx.set_fluid_local/world` or placing fluid voxel id via normal
  voxel APIs auto-initializes source; explicit levels for springs/waterfalls possible.
- Pack hash/zip include fluid definitions; materials/shaders reused.

## 11. Proposed phases

**Fluid V0 — Static fluid voxels**
- Voxel solid/collision flag and non-solid translucent fluid voxel; material/shader for
  water; fluid query API returning static fluid cells; collision skip; scene can show
  water pools without flow. (May overlap with `voxel-visuals` material work.)

**Fluid V1 — Fluid metadata + server flow**
- Fluid content type/profile; Volume optional fluid byte array; chunk network/save/journal
  extension; server tick scheduler + basic Minecraft-like spread/fall/drain + source rules;
  edit wake; batch updates to clients; tests deterministic flow scenarios.
- Fluid mesher with level heights (basic merged surface); translucent material/shader;
  collision skip fluid; underwater environment hook.

**Fluid V2 — Polish & interactions**
- Slope-preferring flow/infinite source rules, budget prioritization, bigger waterfalls;
  smooth corner surface/flowing direction, underwater fog/audio hook integration; fluid
  events/hints for game controllers; Studio fluid page preview; example swimming in
  mini_minecraft? (game layer).
- Additional fluids (lava) profiles, interactions game-side; optional waterlogging later.

## 12. Risks / open questions

- **Metadata storage**: id-based single fluid + byte levels vs separate fluid layer/multiple
  fluids; V1 recommendation id-based with byte array, design encoding extensible.
- **Collision/raycast semantics**: which systems skip fluids; how player/physics query
  fluids without blocking movement.
- **Save/journal growth**: large rivers/waterfalls produce many fluid edits; compaction/dirty
  snapshot policy; how to save deterministic generated fluid baseline vs edits.
- **Simulation cost**: many source blocks/waterfalls; per-tick budget/queue ordering;
  chunk load/unload boundary correctness.
- **Rendering fidelity vs complexity**: simple level slabs vs neighbor-smoothed surface;
  transparency sorting/depth write; fluid render performance.
- **Fluid tick ownership**: generic framework service (recommended long-term) vs game-layer
  on top of cell API first.
- **Waterlogging/multiple fluids**: defer unless EreliaStudio worlds need it; byte encoding
  should leave room.
