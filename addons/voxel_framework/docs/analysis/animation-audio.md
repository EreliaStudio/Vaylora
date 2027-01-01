# Animation & audio — sound cues, reusable articulation rigs and audio services

Status: **analysis / proposal — not implemented**.

## Decisions applied (scope questionnaire, supersedes conflicting text below)

- **Q28**: articulations are mandatory with strict validation; naming vocabulary is free and
  only documented.
- **Q29**: clean break of the animation format (articulation tracks + events), no migration.
- **Q30**: runtime emits a signal; an optional framework binder plays the resolved sound; the
  game decides.
- **Q31**: sound cue → sound bindings live on the **model only** (entity override dropped).
- **Q32**: animation events must support sound **and visual echoes/effects**; keep `type` open
  and forward unknown types via a generic signal if cheap; only `sound` implemented natively
  at first.
- **Q33**: data-only sound definitions (OGG/WAV), named buses, variants/pitch/volume/
  polyphony/3D, pooled kit, server→client discrete events **and ambience/music zones ship in
  V1**; material sounds come later.
- **Q34**: no default audio content in the addon.


## 1. Audio in Godot vs audio in the framework

Godot already provides the playback/mixing primitives; the framework should **not**
reimplement an audio engine. Built-in pieces to build on:

- `AudioStreamPlayer` (non-positional 2D/global), `AudioStreamPlayer2D`,
  `AudioStreamPlayer3D` (attenuation, panning, max distance, doppler), `AudioListener3D`;
- `AudioServer` + `AudioBusLayout`/`AudioEffect*` (bus volumes, EQ, reverb, compressor, limiter);
- stream resources: WAV/OGG/MP3 (pack policy should allow OGG/WAV data-only assets);
- `AudioStreamRandomizer` / `AudioStreamPolyphonic` (random variants, polyphony);
- pitch scaling, looping, stream synchronized playback.

What the framework must add is the **data/authoring/runtime glue** shared by Erelia and
Vaylora:

1. audio files in the data-only pack and validation/hash/zip (currently pack policy is
   JSON + PNG; add OGG/WAV);
2. data-only **sound definitions** (id, files/variants, volume, pitch range, loop, bus,
   attenuation/max distance, priority/polyphony);
3. a **sound playback kit** with pooling, 2D/3D playback, follow node, one-shot/loop/fade,
   bus configuration;
4. **ambience/music zones** (via regions/objects) and **material sounds** hooks;
5. **sound cues inside animations** (named events, model-independent);
6. Studio pages/previews and tests.

Gameplay decides *when* and *why* sound plays (“hurt”, “attack”, “ambient cave”, “water
enter”); the framework executes and provides reusable asset definitions.

## 2. Sound catalogue

### 2.1 Proposed data type

New pack content type **`sound`** (`sounds/<id>.json`):

```json
{
  "id": "golem_hurt",
  "name": "Golem — blessé",
  "files": ["sounds/golem_hurt_01.ogg", "sounds/golem_hurt_02.ogg"],
  "bus": "SFX",
  "volume_db": -3.0,
  "pitch_range": [0.92, 1.08],
  "randomize": true,
  "loop": false,
  "polyphony": 4,
  "max_distance": 32.0,
  "attenuation": 1.5,
  "priority": 10
}
```

- `files`: variants randomly picked; mono files for 3D positional playback (Godot requirement
  for 3D panning); OGG recommended for music/ambience, WAV for short SFX.
- `bus`: named bus; runtime kit ensures expected buses exist (default layout: `Master`,
  `Music`, `Ambience`, `SFX`, `UI`, `Voice`).
- `volume_db`, `pitch_range`, `loop`, `polyphony`, `max_distance`, `attenuation`, `priority`
  are data; game can override volume/pitch per play call.
- **Asset storage**: `pack/sounds/*.ogg|wav`; the pack hash includes audio bytes; zip export
  includes them. Add validation (file exists, supported extension, non-empty) and a Studio
  **Sons** page with play/stop preview and waveform/duration info.

### 2.2 Runtime `VoxelSoundKit` / `VoxelAudio`

A small service node (or static helpers with a root node) that owns pools:

```gdscript
VoxelAudio.play_2d("ui_click")
VoxelAudio.play_at("golem_hurt", world_position)
VoxelAudio.play_attached("torch_crackle", node, offset_vec)
var handle := VoxelAudio.play_loop_3d("river_loop", position, params)
handle.fade_out(0.8)
```

- Pools `AudioStreamPlayer` / `AudioStreamPlayer3D` per bus/category, respects `polyphony`
  and steals lowest-priority voices when exceeded.
- `play_at` uses 3D player at world position; `play_attached` follows a node/transform;
  `play_2d` for UI/global cues.
- Handles for looping/ambient sounds: pause, stop, fade, volume/pitch updates.
- Deterministic pick of variant/pitch when a seed is provided (useful for consistent
  replicated events); otherwise random local choice is fine for cosmetic audio.
- No audio playback on dedicated/headless server unless game requests it; the server emits
  **sound events** to clients (see `projectiles-and-effect-triggering.md`) or clients derive
  ambient loops from world data.

### 2.3 Server-authoritative sound triggering

Two categories:

- **Automatic/local visual/ambient**: derived from world state (block material sounds,
  ambient zones, loops at emitters). Each client plays locally; no per-sound network packets.
- **Discrete gameplay sounds** (hit, explosion, spell cast): server/game emits a generic
  sound event `{sound_id, transform, params, seed}` to clients (or via effect/script event);
  clients play locally with `VoxelAudio.play_at`. Same philosophy as VFX: cosmetic,
  local playback, authoritative trigger.

### 2.4 Ambience/music zones and material sounds

- **Ambience zones** (world object/region): data `{sound_id, loop:true, fade, priority,
  condition}`; client zone manager picks the highest-priority active zone based on local
  player position, crossfades loops. Server doesn't need to run audio.
- **Material sounds**: a sound binding per material/voxel category (`step`, `break`,
  `place`, `fall`) consumed by game controllers/entities. Framework provides the data
  schema and lookup helper (`VoxelMaterialSounds.resolve(voxel_id, "break")`), game decides
  when to trigger.
- **Music**: playlists/states (optional, later) built on the same sound kit + bus; game
  chooses state transitions via zones/scripts/events.

## 3. Sound cues in animations

### 3.1 Why

Animations are currently transform tracks only. A “hurt” animation should also trigger a
hurt sound, an “attack” animation a swing sound, a “step” animation a footstep — without
hardcoding model-specific sound ids inside each animation or duplicating animations for
each creature. Animations should remain reusable across models, including their sound
semantics.

### 3.2 Proposed format: animation events (generic cues)

Extend animation JSON (format 2 or additive optional `events` array; format 1 animations
without `events` stay valid):

```json
{
  "id": "hurt",
  "name": "Blessure",
  "model": "",
  "duration": 0.5,
  "loop": false,
  "tracks": [ ... ],
  "events": [
    { "time": 0.05, "type": "sound", "cue": "hurt" },
    { "time": 0.30, "type": "sound", "cue": "footstep" }
  ]
}
```

- `cue` is a **semantic slot name** (`hurt`, `attack_swing`, `footstep`, `death`, `cast`,
  `impact`…), independent of model/entity.
- Optional `sound` id as fallback/default (`{"cue": "hurt", "sound": "generic_hurt"}`).
- Optional `params` (`volume_db`, `pitch`, `bus`) and `attach` (`root`/`head`/articulation
  name) for 3D position.
- Same event array can later carry `effect`/`footstep`/`hitbox` cues (`type: "effect"` with
  effect id + anchor) without changing animation architecture; initial scope = `sound`.
- Keep events sorted by time in validator; validate `type` enum, time within
  `[0, duration]`, cue non-empty.

### 3.3 Runtime semantics

- `VoxelModelInstance` evaluates events during playback:
  - emits generic signal `animation_event(kind, event, context)` and convenience
    `animation_sound_cue(cue, event)`; `VoxelVisualEntity` forwards/re-emits.
  - Events fire once when playback time passes their time in forward playback; restarting
    the animation resets the event cursor; looping repeats; changing animation clears
    pending events; `seek()` should by default not replay skipped events (option
    `fire_skipped` for explicit restarts).
  - Animation speed scales event timing.
- **Decided Q31**: bindings live on the **model only**; the entity visual definition does
  not carry or override bindings. `sound_bindings` on `entity` JSON mentioned below is
  superseded.
- **Framework does not own gameplay audio mapping**; it can provide optional binding:
  - `sound_bindings: {hurt: "golem_hurt", footstep: "golem_step"}` on the model, entity
    visual definition, or game/manifest;
  - resolution order recommended:
    1. game/entity-instance override for this cue,
    2. entity visual definition (`sound_bindings` in `entity` JSON),
    3. model definition binding,
    4. event-level `sound` fallback id,
    5. cue name itself as sound id if it exists in catalog.
  - If a `VoxelSoundKit`/audio listener is bound to the entity, it can auto-play resolved
    sounds at the specified anchor; if no audio library is present (headless/tests), the
    signal still fires.
- This lets one `hurt` animation with cue `hurt` be used by golem, soldier, robot: each
  entity visual maps `hurt` to its own sound id; the animation asset is shared.
- Sound slots/cues are authored in Studio animation page (timeline markers), with preview
  playback and cue field editing.

## 4. Model-independent articulation/rig names

### 4.1 Problem today

Animation tracks reference model-specific identifiers:

- `rotation` targets `(parent node name, slot name)` — the joint between parent node and a
  slot of the parent's part;
- `translation`/`scale` target node names.

Renaming nodes, swapping parts or using another model makes the animation invalid. For
reusable animations (walk, hurt, attack) across golem/humanoid/etc., animations must target
**semantic articulation names**, not concrete node/slot names.

### 4.2 Proposed rig model

Introduce **articulation names** as the public rig contract:

- Each model node declares an `articulation` string (mandatory for models used with
  animations/anchors), e.g.:
  ```json
  {"name": "body", "part_id": "body", "parent": -1, "articulation": "root", ...},
  {"name": "head_node", "part_id": "head", "parent": 0, "slot": "head", "articulation": "head"},
  {"name": "arm_l_node", "part_id": "arm", "parent": 0, "slot": "arm_l", "articulation": "arm_l"}
  ```
- Model-level (or rig) declaration:
  ```json
  "rig": {
    "articulations": {
      "root": {"node": "body"},
      "head": {"node": "head_node"},
      "arm_l": {"node": "arm_l_node"}
    }
  }
  ```
  Either node property or rig map can be canonical; recommend supporting node
  `articulation` as primary and deriving the map (optionally explicit `rig` for tooling and
  validation). There is **no node-name fallback**: a model without articulation names has
  no animation/anchor contract until it is annotated/rewritten.
- **Animation track format**:
  ```json
  {"target": "rotation", "articulation": "arm_l", "keys": [...]},
  {"target": "translation", "articulation": "root", "keys": [...]},
  {"target": "scale", "articulation": "head", "keys": [...]}
  ```
  For `rotation`, the articulation resolves to the joint/origin transform where that
  articulation attaches (the child node’s joint relative to parent). For root articulation,
  rotation applies to the root node/transform; translation/scale apply to the articulation’s
  own node transform (relative to its base pose).
- **Meaning of base pose**: articulation transforms are offsets from the model’s rest
  transforms (existing `VoxelModelInstance` resets base pose then applies animation). The
  same clip can play on models with different proportions/rest poses.
- **Rig validation**: an animation declares `required_articulations` (derived from tracks).
  When assigning/playing on a model/entity:
  - missing required articulation → validation error in Studio/world validation; playback
    emits `missing_articulation(name)` and skips that track (strict validators should prevent
    shipping invalid combos).
  - extra articulations on model are ignored.
  - `animation.model` becomes optional/preview hint, not a hard binding (or remains a
    suggested preview model); entity role mapping references animations by id.
- **Anchors for effects/audio**: the same articulation names are used as attachment anchors
  (`entity.get_anchor_transform("hand_r")`, `head`, `weapon_tip`). This unifies animation,
  audio and VFX attachment semantics.
- **Part slots vs articulations**: part slots remain geometric attachment points
  (used to assemble model nodes). Articulation is the animation/attachment contract layered
  on top; a node attached via part slot can declare its articulation name. Optionally model
  creation UI can auto-suggest articulation names from node/slot names.

### 4.3 Standard rig vocabulary vs game-defined

- Framework should not force one skeleton, but can document a **suggested vocabulary**
  (`root`, `pelvis`, `spine`, `head`, `arm_l`, `forearm_l`, `hand_l`, `arm_r`, `leg_l`,
  `leg_r`, `weapon`, `tail`, `wing_l`...) in docs/templates; games/EreliaStudio can extend
  arbitrary names.
- Studio model page displays articulation map and missing/duplicate names validation.
- Studio animation page can select/drag articulation names from the preview model rig,
  and a “compatibility” preview on another model sharing those names.

### 4.4 Clean break (no backward compatibility)

- **No legacy node/slot fallback tracks**: animation tracks reference articulation names
  only. Existing animations/models (including the demo pack) are rewritten/migrated.
- Pack/animation format can bump cleanly; validation rejects tracks without
  `articulation` and model nodes without articulation names when an animation/anchor needs
  them.
- Studio may provide an **offline migration helper** (match old node/slot names to new
  articulation names) for authoring convenience, but runtime does not carry legacy paths.
- Duplicate articulation names in a model are validation errors.

## 5. Proposed rollout

**Audio A1 — Pack assets + sound catalogue + kit**
- Allow OGG/WAV files in pack hash/zip/validation; `sound` content type + Studio page
  preview; `VoxelSoundKit`/`VoxelAudio` with bus layout and pools; tests headless
  (definitions, resolution, pool limits; actual audio stream playback optional/headless
  safe).

**Audio A2 — Zones & material sounds**
- Ambience/music zone data + client zone manager; material sound hooks; server sound event
  helper (`server.broadcast_message("voxel_sound", ...)` or shared effect event payload).

**Animation R1 — Event/cue tracks**
- Animation `events` validation/runtime signals; Studio timeline markers; sound binding
  resolution chain; example cue in demo animations maybe optional.

**Animation R2 — Articulation rigs**
- Model `articulation` property / rig map; animation tracks by articulation only; validation
  and runtime resolution in `VoxelModelInstance`; rewrite/migrate demo models & animations;
  Studio model/animation UI; rig validation tests; anchor lookup.

**Later**
- Animation `effect`/`hitbox` events (reusing event track), blending/layers, skeletal
  vertex deformation (out of current rigid design), localization of cue names.

## 6. Open questions

- Should sound bindings live on `entity` visual definitions, on models, or both? (Proposed:
  both, entity overrides model.)
- Are animation audio cues resolved client-side only (cosmetic) or should server decide
  specific sound ids for gameplay feedback? (Proposed: game emits discrete sound events;
  cues on local animations resolve locally; server can also emit explicit sound event.)
- Do we need multiple articulation variants/aliases (e.g. `arm_l` vs `left_arm`) or strict
  names? (Proposed strict names + documented vocabulary; no alias magic initially.)
- Root motion (translation applied by animation moving the entity) vs in-place animation:
  current animation translation is additive joint transform; decide whether to add root
  motion extraction later.
- Audio budget/polyphony policy and 3D vs 2D defaults.
