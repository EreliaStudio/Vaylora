# Vaylora — Agent instructions

Read this file and `README.md` before changing the project. Code, comments, docs and commit
messages are written in **English**; the in-game Studio/creator UI strings and validation
messages are **French** (matching the Godot Voxel Framework Studio conventions).

## Architecture rules

- `addons/voxel_framework/` is the **generic** Godot Voxel Framework addon copied from
  `EreliaStudio/GodotVoxelFramework` (v0.50.1, commit `8f834ec`). It must stay game-agnostic:
  never import Vaylora files or put Vaylora rules/content inside it. `scripts/test.sh` checks
  this.
- Vaylora is a consumer layer under `game/`:
  - custom content types are registered through `VoxelContentPack.register_content_type()`
    (folders: `abilities/`, `visual_effects/`, `passives/`, `species/`, `ai_profiles/`,
    `creatures/`, `encounters/`, `arenas/`, `towns/`, `biomes/`, `regions/` in the data-only
    pack at `user://pack`);
  - creator pages are registered through `VoxelStudio.register_content_page()` via
    `VayloraCreator.install()`; pages extend `VayloraFormPage` (itself extending the generic
    `VoxelCreatorSchemaPage`). Non-species pages use a single full-width form in the main
    view (no preview pane, no right inspector); species keeps its Feat Board graph workspace
    and node-mode inspector from `VayloraPreviews`.
- Pack content is **data-only JSON** (no code in packs) and goes through the normal pack
  save/load/hash/zip flow. Prefabs are Studio prefab JSON in `user://prefabs` (or
  `VayloraDefs.prefab_dir`); bundled seeds are in `game/seed_prefabs/`.
- Design reference: Vaylora GDD (single-player, finite interconnected regions, tile
  exploration/combat on the existing world tiles, readiness gauge, AP/MP, Feat Boards without
  XP, tactical capture conditions, no inventory, 8 champions in any order + League). The
  current milestone is the **content creator/authoring layer**; gameplay runtime comes next.

## Content semantics to preserve

- **9 teams per encounter** (wild, trainer, champion, League): index 0..8 = 0..7 badges and
  8+ badges. Champions and League require all 9 non-empty teams and `can_flee = false`;
  wild/trainer require team 1 and fall back to the nearest lower authored tier at runtime.
  Max 6 unique creatures per team, no duplicate unique creature id inside one team (duplicate
  species are allowed via distinct `creature` entries). `can_flee = true` is mandatory for
  wild encounters.
- **Species** capture conditions are all required (AND). The Feat Board lives inside the
  species (`feat_nodes`) as an acyclic tree/graph with `requires` links and optional `pos`:
  a circle 0 root node is required; circle > 0 nodes need at least one prerequisite, one
  unlock condition and at least one reward; cycles/unknown/self links are rejected.
  Node display `kind` is one of `passive`, `ability`, `stat`, `form` (Passif / Capacité /
  Statistique / Nouvelle forme; legacy `evolution` maps to `form`). Each node has a `rewards`
  list (multiple allowed): `{type:"passive", passive:<passive id>}`,
  `{type:"ability", ability:<attack id>}`, `{type:"stat", stat, modifier}` (unique stat) or
  `{type:"form", species:<species id>}`. Form nodes require circle >= 1 and a `tier` 1..8;
  unlocking a form node locks all other form nodes with tier <= (`locked_form_node_ids`).
  Selecting a graph node opens the right inspector node mode (name, 4-type combo, tier,
  prerequisites, unlock conditions, rewards). The species center workspace embeds the graph
  editor (select/drag/Shift+click link, add/delete/auto-layout).
- **Creature** is a unique individual (species + AI profile + unlocked feat node ids + stat
  modifiers); encounter teams reference creature ids. Builder merges all unlocked feat
  rewards (stats, attacks, passives, forms); two unlocked form nodes of the same tier are
  rejected as mutually exclusive.
- **Visual effects** (`visual_effect` / `visual_effects/`, page **Effets visuels**): reusable
  **flipbook** definitions `{name, description, texture, columns, rows, frames, fps, loop,
  scale, blend, billboard}` — PNG sprite sheet stored in the pack (`textures/effects/`),
  columns/rows 1–64, frames 1–1024 and ≤ columns×rows, fps 0.1–120, scale 0.05–20, blend
  `additive|alpha|mix`; the texture must exist and its dimensions must be divisible by the
  grid. No tint/colorization, model or animation fields. Builder exposes
  `duration_seconds = frames / fps`. Attacks expose five
  optional visual slots: `visual_casting` (caster, attack chosen but target not picked yet),
  `visual_cast` (caster, targets chosen and attack starts), `visual_projectile` (travelling
  between caster and targets), `visual_target_hit` (on target at projectile impact) and
  `visual_target_instant` (on target immediately, without projectile). Passives expose two
  optional visual slots: `visual_caster` and `visual_target` (empty string = no visual
  effect). Non-empty slots must reference an existing `visual_effect`; all slots are optional.
- **Automatic descriptions + languages**: attack and passive `description` is never
  hand-authored. `VayloraI18n` / `VayloraDefs.describe_effects` build natural localized
  sentences by grouping consecutive effects that share a timing (French and English:
  agreement, pluralization, status/stat/damage labels). Builders output `description`
  (default French) plus `descriptions: {fr, en}` and regenerate both; stored manual
  descriptions are ignored. The creator's read-only `auto_description` card has a `Langue`
  selector (Français / English) and refreshes live from the effects. **Attacks always hit**:
  damage effects have no accuracy/to-hit percentage; legacy `accuracy` fields are ignored by
  validators and stripped by builders/descriptions.
- **Page ergonomics**: non-species Vaylora pages use one full-width form made of collapsible
  section cards with a sticky page bar of section shortcuts + « Tout replier », compact
  label-left rows for simple fields, full-width cards for nested editors, icon document
  actions and tooltip-only field hints (`?`). Keep new pages/fields consistent with this
  layout and with the Modèle / Forme inspector style.
- **Attacks** (`ability`) are presented as **Attaques**: targeting fields `range_shape`
  (single/line/diagonal/circle/cone/cross), `range_min/max`, `line_of_sight`, `area_shape`
  (none/circle/line/diagonal/cone/cross) + `area_radius`, AP/cooldown, and an ordered
  `effects` list. **Passives** (`passive`) are a list of `timing + effect` pairs (cooldown +
  effects). Every effect carries `timing` from `EFFECT_TIMING_CHOICES` (turn start/end, spend
  AP/MP, attack cast/received, cast/hit, damage dealt/taken, heal, status, enemy KO, ally
  damaged, low HP, capture ready) and a type (`damage`, `heal`, `status`, `gauge`, `shield`,
  `buff`, `debuff`, `push`, `pull`, `swap`, `cleanse`) with type-specific values. Feat Board
  passive rewards must reference an existing `passive` definition. Legacy single-kind
  ability fields migrate automatically in validators/builders.
- **Biomes** define ordered `strata` (voxel + thickness, `0` only on the last layer), at least
  one Perlin height layer, 5-voxel-tall height tiers (`height_step`, `base_height`,
  `height_levels`) with stairs/slope voxel palettes for transitions, and weighted
  `road_blocks` + `road_width`. Prefabs are allowed **only on sub-biomes** (`prefabs` list):
  wild-bush prefabs need `has_wild_bushes = true`, an existing `bush_marker` tag in the prefab
  and a non-empty `bush_wild_encounters` table restricted to `wild` encounters.
- **Arena** requires an existing Studio interior prefab and entry marker; validation checks
  the prefab file exists and the prefab picker's `+` button opens a new prefab document.
  **Town** prefab is optional. **Biome** sub-biomes require at least one wild encounter entry
  and only accept encounters whose kind is `wild`.
- Builder output (`pack.build_content` / snapshot `custom`) must stay useful to the future
  runtime (resolved team tiers, merged creature stats + feat bonuses, prefab summary/bounds,
  normalized sub-biome weights).

## Workflow

- Godot 4.8: `/home/ubuntu/godot-bin/Godot_v4.8-stable_linux.x86_64`; Xvfb display `:99`
  (1400×900) for windowed screenshots/captures.
- Before commit: run `GODOT=/home/ubuntu/godot-bin/Godot_v4.8-stable_linux.x86_64 ./scripts/test.sh`
  (import, 136 content assertions, 310 creator assertions, starter validation, main smoke,
  addon generic check). Update tests and docs when behavior changes.
- Screenshots go in a **new versioned folder** under `docs/screenshots/` (e.g.
  `vaylora_creator_v08/`) and are never overwritten; use `tools/capture.gd`.
- Commit messages in English; push to `origin/main` on `EreliaStudio/Vaylora`.
- If the generic addon must change, make the change in `GodotVoxelFramework` first (tests,
  docs/changelog/version, commit/push there), then copy the updated addon into Vaylora.
