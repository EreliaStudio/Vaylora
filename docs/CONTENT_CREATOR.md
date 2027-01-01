# Vaylora Content Creator — Reference

All Vaylora content is authored inside the embedded Voxel Studio (run the project; F7 toggles
the Studio). Each Vaylora page is a `VayloraFormPage` (declarative fields + custom nested
editors) registered on the Studio by `VayloraCreator.install()`. Pages share the standard
document bar (**Ouvrir …**, new, duplicate, delete), live validation badge, and a center
preview panel.

Content lives in JSON files inside the data-only pack (`user://pack/<folder>/<id>.json`).
Saving in the Studio persists all registered custom folders, updates the pack content hash,
and includes them in zip export. Prefabs live in `user://prefabs/<id>.json` (see
`VayloraDefs.prefab_dir`).

## Page field types

Vaylora pages use the generic `VoxelCreatorSchemaPage` field types (`string`, `text`, `int`,
`float`, `bool`, `color`, `vec3`, `option`, `content_ref`, `map`) plus these Vaylora-layer
extensions in `game/creator/vaylora_form_page.gd`:

| Type | Stored value | UI |
| --- | --- | --- |
| `list` | Array of objects | Cards with add/remove/move up/down; each card renders `item_fields` recursively (lists can nest, e.g. Feat nodes → feat conditions, sub-biomes → wild encounters). |
| `string_list` | Array of strings | Editable rows with add/remove (used for creature unlocked feat node ids and prerequisite lists). |
| `content_ref_list` | Array of content ids | Rows with a content dropdown + remove; add button appends the first unused entry of `content`. Stale ids stay visible and are flagged by validation. |
| `team_picker` | Array of 9 `{creatures: [creature_id]}` | Encounter composer: one card per team tier (0…8 badges), up to 6 creature slots, add/remove/clear/copy team 1/copy team 1 to all/clear all. |
| `feat_board` | Array of feat node objects (species `feat_nodes`) | Embedded PoE-style graph editor: node selector + selected-node fields + prerequisite dropdowns in the inspector; interactive graph in the species preview (select, drag, Shift+click link, add/delete, auto-layout). |
| `prefab_ref` | Prefab id string | Dropdown listing Studio prefabs from the prefab directory with a refresh button; stale ids stay visible until fixed. |

Programmatic API for tools/tests: inherited `get_selected_id()`, `select_entry(id)`,
`set_field_value(key, value)`, `_on_new()`, `_on_duplicate()`, `_on_delete()`, `refresh()`,
`refresh_preview()`, plus `get_selected_data()`, encounter helpers `team_add_member()`,
`team_remove_member()`, `team_clear()`, `team_copy()`, `team_fill_empty_from_first()` and
Feat Board helpers `select_feat_node()`, `get_selected_feat_node_id()`, `feat_add_node()`,
`feat_remove_node()`, `feat_link_nodes()`, `feat_unlink_nodes()`, `feat_toggle_link()`,
`feat_set_positions()`, `feat_auto_layout()`.

## Runtime helpers

- `VayloraDefs.team_for_badges(encounter, badges)` — clamps badges to 0…8 (8 = 9th team)
  and falls back to the nearest lower non-empty tier. Wild encounters that only author
  team 1 therefore resolve to it at any badge count.
- `VayloraContent.wild_entries_for(biome, badges, time, weather)` — filters sub-biomes and
  wild encounter entries by badge range, time (`any|day|night`) and weather
  (`any|clear|rain|snow|storm|fog`).
- `VayloraContent.bush_prefabs_for(sub_biome, badges)` — returns wild-bush prefab entries
  with their badge-filtered bush encounter tables.
- `VayloraContent.sample_biome_level()` / `sample_biome_height()` /
  `sample_biome_level_grid()` — deterministic Perlin layer sampling quantized into
  `height_levels` tiers of `height_step` voxels (`base_height + level × height_step`);
  `biome_level_heights()` returns the Y tier list and `choose_level_transition()` returns
  `{kind: slope|stairs, voxel, rise}` for a level edge.
- `VayloraBiomeHeightMap` — preview control sampling the biome height grid (5-voxel tiers,
  colored cells by level, bright edge lines on level transitions).
- `pack.build_content(type, id)` / `pack.build_snapshot(true)["custom"]` — normalized runtime
  data via `game/content/vaylora_builders.gd`:
  - `species`: resolved `feat_index`, root ability resolved to `base_ability`,
    `granted_abilities`, `base_stats`.
  - `creature`: `effective_stats` (species base + modifiers + unlocked feat stat nodes),
    `abilities` (base + unlocked ability nodes), `unlocked_feats`, resolved species/AI names.
  - `encounter`: normalized 9 `teams`, `team_sizes`, `teams_for_badges` (9 resolved tiers).
  - `arena`: prefab summary (`prefab_ok`, path, block count, bounds min/max, markers).
  - `town`: resolved biome/arena names, prefab summary.
  - `biome`: normalized `sub_biomes`, per-sub `total_wild_weight`, counts and total weight.
  - `region`: normalized reference lists and `start_town_name`.

## Content types and validation summary

Validators return French messages, shown live in the inspector and prefixed in
`pack.validate()`. Cross-type references are checked against the pack.

### `ability` — Attaques

The UI page/type labels are **Attaques** (`Attaque`/`Attaques`); the internal content id and
folder remain `ability`/`abilities/` for compatibility with earlier packs. Fields: `name`,
`description`, `element`, `kind` (damage/heal/status/gauge/buff/debuff/shield/push/pull/swap),
`target_type`, `damage_type` (physical/elemental/true), `pattern`
(single/line/cone/circle/cross), `ap_cost` (0–10), `range_min`/`range_max` (0–12, min <= max),
`line_of_sight`, `area_radius` (0–6), `power` (0–999), `scaling_stat`, `accuracy` (0–100),
`crit_allowed`, `hits` (1–10), `gauge_seconds` (−30…30), `gauge_percent` (−100…100),
`status_id`, `status_duration` (1–20), `status_chance` (0–100), `cooldown` (0–20),
`push_distance` (0–6). Missing new fields default to `elemental`, `single`, `accuracy = 100`,
`crit_allowed = true`, `hits = 1`, `status_chance = 100` so older definitions stay valid.
The preview shows damage type, pattern/radius, power/scaling/hits, accuracy/crit, gauge,
status chance, cooldown and push distance.

### `ai_profile` — IA

Fields: `name`, `description`, `archetype`, `target_policy`, `movement_policy`,
`preferred_range_min`/`preferred_range_max` (0–12, min <= max), `ap_reserve` (0–10),
`mp_reserve` (0–12), `aggression`/`caution` (0–1), `focus_fire`, `use_terrain`,
`avoid_end_turn_adjacent`, `readiness_behavior`, `capture_behavior`, `flee_hp_percent`
(0–100), `fallback_action`, `ability_rules` (<= 32 entries: `ability` existing ref,
`priority` 0–100, `condition` always/enemy_below_hp/ally_below_hp/target_has_status/
self_has_status/enemy_count_at_least/off_cooldown, `threshold` 0–100).

### `encounter` — Combats (wild / trainer / champion / League)

Fields: `name`, `description`, `kind` (`wild|trainer|champion|league_elite|league_champion`),
`trainer_name` (required except wild), `trainer_title`, `arena` (required for champion),
`town`, `badge_id` (required for champion; must match its arena badge), `intro_text`,
`can_flee` (true required for wild, false required for champion/League), `teams` (exactly 9
entries `{creatures: [creature_id, ...]}`; max 6; existing unique creature ids; no duplicate
creature id inside a team; team 1 non-empty; all 9 non-empty for champion and League kinds).

### `arena` — Arènes

Fields: `name`, `description`, `town`, `biome`, `champion` (encounter ref that must be kind
`champion`), `badge_id`, `badge_name`, `theme_color`, `music`, `order_index` (0–999),
`interior_prefab` (required, must exist in the prefab directory), `interior_marker`
(required, default `entry`), `exterior_prefab` (optional, must exist if set). The interior
prefab picker has a `+` button (`CreatePrefab_interior_prefab`) that opens a new blank Studio
Prefab document named from the arena id, and a refresh button to re-list prefabs after
saving it; arenas without an existing interior prefab fail validation.

### `town` — Villes

Fields: `name`, `description`, `biome`, `arena`, `prefab` (optional, must exist if set),
`spawn_marker`, `heal`, `reserve`, `theme_color`, `music`, `order_index`, `connections`
(list of other existing town ids, no self/duplicates, <= 32).

### `biome` — Biomes + sous-biomes

Fields: `name`, `description`, `temperature` (−1…1), `humidity` (0…1), `weather` (clear,
rain, snow, storm, fog), `surface_voxel` (existing voxel), `grass_tint`, `tree_density`
(0–64), plus generation and sub-biome fields:

- **`strata`** (>= 1, max 32): ordered top→bottom geological layers `{name, voxel, thickness}`
  with existing voxel; thickness 0–256 and `thickness = 0` (infinite) allowed only on the
  last layer. Builder adds `infinite` flags and `strata_finite_depth`.
- **Height/Perlin**: `height_step` (1–16, default **5**), `base_height` (0–128, default 8),
  `height_levels` (1–12, default 4). **`perlin_layers`** (1–16): `{seed_offset`
  (−100000…100000), `frequency` (0.0001…1.0), `octaves` (1–8), `persistence` (0–1),
  `lacunarity` (1–4), `weight` (−10…10, non-zero), `offset` (−1…1)}. Builder resolves
  `level_heights` = `[base_height + level × height_step]` (starter: 8 / 13 / 18 / 23).
- **Level transitions**: `stairs_voxels` and `slope_voxels` (non-empty lists of existing
  voxels). `choose_level_transition()` picks slopes for gentle one-tier ramps (alternating)
  and stairs otherwise, with `rise = |delta| × height_step`.
- **Roads**: `road_width` (1–9, default 3) and `road_blocks` (>= 1): weighted list
  `{voxel, weight > 0}` with unique existing voxels; builder adds `total_road_weight`.
- **`sub_biomes`** (>= 1). Prefabs are **only allowed inside sub-biomes**; a root-level
  `prefabs` key is rejected.

Each sub-biome: `id` (unique identifier), `name`, `description`, `weight` (> 0),
`min_badges`/`max_badges` (0–8, min <= max), `encounter_rate` (0–100),
`surface_voxel` (optional existing voxel override), `wild_encounters` (>= 1), `prefabs`
(optional list ≤ 32).

Each wild encounter entry: `encounter` (existing encounter of kind `wild`, unique within
the sub-biome), `weight` (> 0), `min_badges`/`max_badges`, `time` (any/day/night), `weather`
(any/clear/rain/snow/storm/fog).

Each sub-biome **prefab entry**: `prefab` (existing prefab id), `weight` (placement weight
> 0), `has_wild_bushes` (bool), `bush_marker` (marker tag in the prefab, default `bush`),
`bush_wild_encounters` (list of `{encounter` existing `wild` encounter, `weight`, `min_badges`,
`max_badges}`; unique encounters). When `has_wild_bushes` is true, `bush_marker` must be
non-empty, the prefab must contain a marker with that tag, and the bush encounter table must
be non-empty; all bush encounters must be kind `wild`. Builder annotates each prefab with
`prefab_ok`, `bush_marker_found`, `total_bush_weight` and per-sub `total_prefab_weight` /
`bush_prefab_count`.

### `region` — Régions

Fields: `name`, `description`, `start_town` (existing town included in `towns`), `seed`,
`order_index` (0–999), `towns` (non-empty list of existing towns), `biomes`, `arenas`,
`neighbors` (existing regions, no self).

## Starter content seed

`game/content/vaylora_seed.gd` seeds a fresh pack only when every Vaylora type is empty:

- **Attaques (10)**: strike, ember_spit, bubble_jet, mend_aura, time_snare, haste_call,
  bulwark, cinder_lash (cone), root_snare, light_pulse (line).
- **Species (4)**: flameling (3 non-root feats incl. evolution → solarion), solarion,
  tidepup (3 feats), mosspod (2 feats).
- **AI profiles (4)**: wild_instinct, aggressive_melee, defensive_support, controller.
- **Unique creatures (10)**: wild, trainer, champion and ace instances with feat nodes and
  modifiers.
- **Encounters (7)**: 3 wild, trainer_lyra, champion_ignis (9 teams, arena_ember_hall),
  league_elite_nyx, league_champion_vayra.
- **Arena (1)**: arena_ember_hall → interior prefab `arena_ember_hall_interior`.
- **Town (1)**: hearthvale → prefab `town_hearthvale_square`.
- **Biomes (2)**: verdant_meadow (2 sub-biomes, 5 wild entries, wild-bush prefab lists,
  strata, 2 Perlin layers, 4×5-voxel tiers, stairs/slopes, roads) and ashen_ridge (2
  sub-biomes, 4 wild entries, 5×5-voxel tiers, strata, 2 Perlin layers, stairs/slopes, roads).
- **Region (1)**: vaylora_heartlands (start town hearthvale).
- **Visual entities (3)**: flameling_visual, tidepup_visual, mosspod_visual (placeholder
  models from the starter pack).

## Prefabs shipped as seeds

- `game/seed_prefabs/arena_ember_hall_interior.json` — 11×9 stone/brick hall with dais,
  braziers and markers `entry`, `spawn`, `champion`, `exit`.
- `game/seed_prefabs/town_hearthvale_square.json` — 13×13 plaza with paths, well, houses
  and markers `spawn`, `heal`, `reserve`, `arena_gate`, `exit`.
- `game/seed_prefabs/wild_bush_thicket.json` — 3×3 leaf bush with wood trunk and two `bush`
  markers for wild encounters (used by Verdant sub-biome prefab lists).

`VayloraContent.ensure_seed_prefabs()` copies them to `VayloraDefs.prefab_dir` when missing.
To replace a seed prefab during development, delete the copy in `user://prefabs/` (the
importer only fills missing files so user-edited prefabs are preserved).

## Tests and tools

- `tests/content_test.gd` — **102** assertions: registration/metadata, seed counts/validation,
  builders/helpers (attack normalization, Feat Board cycles/positions, biome strata/Perlin/
  height/roads/bush prefabs, 5-voxel height sampling), save/reload/hash/zip, negative
  validation per type.
- `tests/creator_test.gd` — **214** assertions: Studio page registration, all page previews,
  attack fields editing, Feat Board graph editor (toolbar add/delete, inspector selector,
  links/cycle refusal, positions/auto-layout, prerequisite rows), capture conditions, 9-team
  encounter composer and CRUD rules, creature feat references, AI rules ordering, arena
  prefab picker/map + direct prefab document creation, town connections, biome strata/
  Perlin height map/stairs/slopes/roads and nested wild tables + prefab/bush lists, region
  reference lists, save/close lifecycle.
- `tools/validate.gd` — validates a fresh seeded pack and prints a JSON report (counts,
  prefabs, snapshot types, hash, errors).
- `tools/capture.gd` — captures reproducible Studio page screenshots into a new folder
  (windowed/Xvfb, e.g. `DISPLAY=:99`).
- `scripts/test.sh` — runs everything plus the addon-generic check and main scene smoke.
