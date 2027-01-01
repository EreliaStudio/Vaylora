# Entities — generic runtime, world objects and open game extensions

Status: **analysis / proposal — not implemented**.

## Decisions applied (scope questionnaire, supersedes conflicting text below)

- **Q21**: `entity` stays a **pure visual catalogue**; games define prototypes/rules.
- **Q22**: use **Godot's native extension model** — scripts/subclasses on `VoxelEntity` with
  virtual hooks and signals; **no custom component registry/factories** (the component
  sections below are superseded).
- **Q23**: the generic runtime owns plumbing only; **visual is optional**.
- **Q24**: **authoritative replication ships from entity V1** (reliable spawn/despawn,
  unreliable-ordered transform/state, no client authority, world/chunk interest, late-join
  snapshot) — not deferred.
- **Q25**: **persistence ships from entity V1** via per-world `world_state`; generated static
  entities stay unsaved.
- **Q26**: enriched prefab markers for logical points + data-only object placements.
- **Q27**: placed lights/effect emitters/sound sources are generic placed entity/objects with
  framework-provided native pieces in one unified placement/streaming system.


## 1. Current state

- `VoxelVisualKit` declares a data-only **`entity`** content type: model, scale, role →
  animation mapping, movement thresholds. It is deliberately **pure visual**: no stats, AI,
  loot or attached effects.
- `VoxelVisualEntity` builds a `VoxelModelInstance` from that definition, plays role
  animations and offers `_on_definition_applied` for subclasses.
- Instances are spawned manually by game code (demo: golem/statue showcase,
  `MiniRemotePlayerProxy` for players). There is no generic entity definition/instance
  manager, no world placement/streaming, no entity replication, no component model and no
  entity persistence.
- Prefabs can only contain block grids + ghost markers; world objects/props (models, lights,
  emitters, audio zones) are not data-only.
- Multiplayer replicates players (`player_state`), voxel chunks/edits, events and custom
  messages; there is no generic replicated actor/entity protocol.

## 2. What “entity” should mean in the framework

Four distinct concepts should be kept separate:

1. **Visual definition** (already exists): `entity` catalogue — shared model, scale,
   animations by role. Reusable by any game entity.
2. **Entity prototype / definition** (new): data describing what is spawned in a world:
   visual id, optional generic placement defaults, optional *game-defined* component data,
   tags, footprint, etc. Games can register their own content types (already possible) or
   reference prototypes via a generic `entity_definition`/world-object schema.
3. **Entity instance** (new runtime): one spawned object in a world with a unique id,
   transform, owning world, visual node, component list and authoritative state.
4. **Gameplay feature** (game layer): health, AI, inventory, projectile motion, interaction,
   loot, quest logic… implemented by game code as components/subclasses, never in the addon.

This avoids turning “visual entity” into a monster class while giving EreliaStudio a generic
way to place living/visual things in worlds.

## 3. Proposed runtime architecture

### 3.1 Generic layers

```text
Game content type (e.g. monster, torch, projectile, npc)   data-only JSON + game validator/page
        │ references visual id / components / params
        ▼
VoxelEntityDefinition (generic dict snapshot)               framework/data layer
        │ spawn / despawn / commands
        ▼
VoxelEntity (Node3D runtime instance)                       framework runtime
   ├─ VoxelVisualEntity (existing pure visual)              framework visual layer
   ├─ VoxelEntityComponent[]                                game-registered components
   ├─ transform / streaming / anchors / audio / effects     framework services
   └─ state sync + persistence hooks                        framework net/save layer
```

- `VoxelEntity` is a lightweight `Node3D` (or Node with child `Node3D` root) holding:
  - `instance_id` (server-assigned unique id, uint64/int),
  - `definition_id` + snapshot data (resolved visual definition + arbitrary data dict),
  - world id, transform (position/rotation/scale), optional anchor by world/chunk,
  - reference to `VoxelVisualEntity` if the definition has a visual,
  - component dictionary `{type_name: component}`.
- Components are optional nodes/plain objects; framework provides base class and lifecycle;
  games provide the actual behaviors.
- A `VoxelEntity` can be purely visual (decorative prop, statue) with no components; or
  completely non-visual (logic marker/trigger) with components.

### 3.2 Definitions: data-driven but open

Two complementary ways games define entities:

- **Custom content types** (already supported): game registers a `monster` type in
  `VoxelContentPack` referencing `entity` visual + its own fields (HP, speed, loot table…).
  Validators/builders/pages are already generic extension points.
- **Generic entity prototype format** (optional): framework schema for generic prototypes,
  e.g.:
  ```json
  {
    "format": 1,
    "id": "golem_guardian",
    "visual": "golem_sentinel",
    "transform": {"position": [0, 0, 0], "rotation": [0, 0, 0], "scale": 1.0},
    "tags": ["prop", "interactive"],
    "components": [
      {"type": "health", "params": {"max": 40}},
      {"type": "ai_sentinel", "params": {"radius": 8}}
    ]
  }
  ```
  `components[].type` is a **game-registered factory name**, not framework knowledge.
  Unknown component types are validation errors only if the game chooses to register a
  prototype validator; the addon itself never interprets rules.
- **Definition placement**: prototypes can be placed in worlds via prefabs/world-object
  layers (see §5), scripts, or game code. Server-only world placements can live in `mods/`,
  client-visible content definitions in the pack.

### 3.3 Open extension points for games

Recommended API surface (names indicative):

- `VoxelEntityKit.register_component(type_id, factory, options)` — game registers a
  component implementation; `factory(def_params, entity, is_server) -> component`.
- `VoxelEntityKit.register_definition_validator(content_type, validator)` or game content
  types handle their own validation.
- Component base class (`VoxelEntityComponent`):
  ```gdscript
  class_name MyHealthComponent extends VoxelEntityComponent
  func setup(params: Dictionary) -> void
  func on_spawn() -> void
  func server_tick(delta: float) -> void
  func client_tick(delta: float) -> void
  func serialize_state() -> Dictionary
  func apply_state(state: Dictionary) -> void
  func on_event(name: String, data: Variant) -> void
  func on_despawn() -> void
  ```
  Components can be server-only, client-only, or both; the framework calls the right hooks
  on the right side.
- **Replication**: components can mark replicated fields / request state sync:
  `entity.set_synced("health", value)` or return a compact state dictionary; framework batches
  dirty state to clients and calls `apply_state` on components. Gameplay RPCs/events can reuse
  `VoxelServer`/`VoxelClient` messages or entity events; validation hooks stay game-side.
- **Commands/actions**: `entity.send_event(...)` / server `entity_command`; scripts and
  game logic manipulate entities through the generic entity manager API; no direct coupling
  between addon and specific games.
- **Visual hooks**: `VoxelEntity` forwards animation roles/audio cues/effect anchors to its
  `VoxelVisualEntity`; games can replace the visual node (custom avatar/rig) by subclass or
  factory.

### 3.4 Anchors for effects, audio and attachments

Entities/world objects need well-known attachment points. Reuse the rig/articulation naming
from `animation-audio.md`:

- Model/entity exposes semantic anchors (`root`, `head`, `hand_r`, `weapon_tip`, `feet`,
  custom slots). Runtime resolves world transforms of anchors by articulation name; game or
  script plays an effect/sound at `entity.get_anchor_transform("hand_r")`.
- This keeps VFX/audio generic: they receive a transform/anchor, not an entity type or
  gameplay rule.

## 4. Streaming, ownership and lifecycle

- **Static vs dynamic**:
  - *Static* entities are deterministic world data placed by generator/prefab/mods; they can
    be recreated from world descriptor + chunk coords on load and need no save entry unless
    modified.
  - *Dynamic* entities are spawned at runtime (projectiles, summoned monsters, dropped items),
    need unique ids, replication and save/persistence if they survive reload.
- **Chunk/world streaming**: client entity manager can activate/sleep entities based on
  loaded chunks/observers (spawn visual when chunk/region loaded, keep authoritative entity
  record server-side). For static world props, instantiate client visuals as chunks/regions
  stream; server keeps logic active as needed.
- **Authority**: server owns spawn/despawn/transform/gameplay state. Client sends intent
  messages/events (already generic paths), server validates and replicates results. Client
  prediction for entities is a later optimization (likely only for player-owned projectiles
  or local cosmetics), not in V1.
- **Tick**: server has an entity tick loop (fixed rate, e.g. 20/30 Hz) driven by game
  components; framework provides scheduler/delta and dirty-state delta replication. Client
  interpolates remote transforms (similar to `MiniRemotePlayerProxy` interpolation); local
  visual effects are cosmetic.
- **Shutdown/world switch**: entities per `world_id`; switching worlds despawns/unloads
  visuals and switches server entity sets; saves capture per-world dynamic entity state.

## 5. World objects / prefab placement

To let EreliaStudio place entities and non-voxel props:

- **Prefab markers enriched** (see also `visual-effects.md`/`entities` roadmap):
  - `tag` remains the semantic key (game or framework contract); markers gain optional
    `rotation`, `scale`, `params` dictionary, stable marker id, maybe typed schema validation
    registered by game/framework.
  - `anchor` keeps its placement meaning; other tags (`npc`, `light`, `effect`, `spawn`)
    are metadata read by game/object spawner.
- **World object placement data**:
  - Generic object entries `{prototype_id / visual / components, transform, params}` in world
    descriptors/prefab layers or separate `objects` list.
  - Framework generic **object types** (no rules): visual model/entity prop, light,
    effect emitter, audio source/zone. Games add custom prototypes/components.
- **Nested prefabs / composition** later if needed; avoid overengineering before use cases.

## 6. Persistence

- `VoxelSaveStore` currently saves world config, journal edits, player and free `meta`.
- Propose an extensible `world_state` section (per `world_id`) with namespaced modules:
  ```json
  "entities": [ {"id": 17, "definition": "...", "transform": ..., "components_state": {...}} ],
  "modules": { "my_game": {...} }
  ```
  Framework serializes generic entity base fields and calls component `serialize_state()`;
  unknown modules are preserved untouched. Game modules persist their own business state.
- Static generated entities don't need saving; dynamic/player-altered ones do. Stable ids
  and world ids are required for client/server references.

## 7. Projectiles as a game-layer example

The framework must not know “projectiles” as a mechanic. A game implements them with the
generic pieces:

- Prototype `fireball` references visual model (animated/rigid or simple mesh) + game
  component `projectile` (owner, velocity, lifetime, collision) + visual effect anchors
  (`hand_r` charge, trail follow, impact).
- Server component moves the authoritative entity/projectile, checks voxel/entity collision
  (game rules), then triggers effects/audio through generic APIs at game-chosen moments.
- Clients see the replicated entity transform + effect events; the effect system only knows
  “play effect `small_explosion` at transform T”, not why/when. See
  `projectiles-and-effect-triggering.md`.

## 8. Proposed rollout

**Entity V0 — World object/visual placement**
- Generic object/entity placements (prefabs markers params or world object list), client
  visual spawning/streaming, `VoxelVisualEntity` reuse; no gameplay.

**Entity V1 — Authoritative entity instances**
- `VoxelEntity`, `VoxelEntityManager` server/client, spawn/despawn/transform replication,
  world/chunk interest, interpolation, late join snapshot, world switch; dynamic ids.
- Game content types + prototype validator; game code can spawn entities via server API;
  script runner actions can call entity manager.

**Entity V2 — Components & open features**
- `VoxelEntityKit` component registry/factory, lifecycle hooks, replicated state fields,
  server/client ticks, generic events; game components (AI, health, projectile, trigger,
  interactable, pickup…).
- Audio/effect/anchor helpers integrated (`play_sound`, `play_effect` at anchors).

**Entity V3 — Persistence & tooling**
- Save/restore dynamic entities per world; Studio pages/preview; prefab/world object
  authoring; visual test scenarios; optional client prediction.

## 9. Risks / open questions

- **Scope creep toward gameplay engine**: keep components generic plumbing only; no rule
  types in addon. Games must still own validation/policy.
- **Replication protocol design**: per-component dirty tracking vs whole entity state; number
  of entities; bandwidth budgets; reliable spawn/despawn + unreliable-ordered transform.
- **Static world props vs entities**: avoid spawning thousands of nodes for tiny decorations;
  consider chunk-baked props or instanced MultiMesh later.
- **Client visual spawning cost**: streaming static models needs pooling/instancing.
- **Persistence**: stable entity IDs across save/load and network references; how to
  reconcile static generated ids and saved dynamic ids.
- **Relationship with player**: keep player table as-is for now; later a player entity
  component could unify if useful, but don't break existing player replication.
- **Auth/trust**: server-side component factories only on authoritative server; client never
  spawns authoritative entities.
