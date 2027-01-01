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
| `prefab_ref` | Prefab id string | Dropdown listing Studio prefabs from the prefab directory with a refresh button; stale ids stay visible until fixed. |

Programmatic API for tools/tests: inherited `get_selected_id()`, `select_entry(id)`,
`set_field_value(key, value)`, `_on_new()`, `_on_duplicate()`, `_on_delete()`, `refresh()`,
`refresh_preview()`, plus `get_selected_data()` and encounter helpers `team_add_member()`,
`team_remove_member()`, `team_clear()`, `team_copy()`, `team_fill_empty_from_first()`.

## Runtime helpers

- `VayloraDefs.team_for_badges(encounter, badges)` — clamps badges to 0…8 (8 = 9th team)
  and falls back to the nearest lower non-empty tier. Wild encounters that only author
  team 1 therefore resolve to it at any badge count.
- `VayloraContent.wild_entries_for(biome, badges, time, weather)` — filters sub-biomes and
  wild encounter entries by badge range, time (`any|day|night`) and weather
  (`any|clear|rain|snow|storm|fog`).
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

### `ability` — Capacités

Fields: `name`, `description`, `element`, `kind`, `target_type`, `ap_cost` (0–10),
`range_min`/`range_max` (0–12, min <= max), `line_of_sight`, `area_radius` (0–6), `power`
(0–999), `scaling_stat`, `gauge_seconds` (−30…30), `gauge_percent` (−100…100), `status_id`,
`status_duration` (1–20), `cooldown` (0–20), `push_distance` (0–6).

### `species` — Espèces

Fields: `name`, `description`, `base_form`, `element`, `role`, `rarity` (1–5),
`visual_entity` (visual entity ref, optional), `model` (optional legacy ref), `tint`,
`hp` (1–9999), `ap` (1–10), `mp` (0–20), `readiness_seconds` (0.5–999), `attack`,
`defense` (0–999), `crit_chance` (0–1), `base_ability` (required, existing ability),
`capture_conditions`, `feat_nodes`.

- **capture_conditions**: non-empty list; every condition must be satisfied (AND). Each
  entry: `type` (`hp_below`, `hp_above`, `has_status`, `no_status`, `survived_turns`,
  `adjacent_enemies_max`, `adjacent_allies_min`, `damaged_by_element`, `used_ability`,
  `alone`), `value`, `description` (bestiary hint). Type-specific values are validated
  (percent 1–99, turns 1–20, counts 0–8, existing ability/element/status id).
- **feat_nodes**: non-empty; unique identifier ids (`[a-z0-9_]+`); fields `id`, `name`,
  `circle` (0–8), `kind` (`ability|passive|stat|evolution`), `description`, `requires`
  (parent node ids), `ability`, `stat`, `modifier`, `evolution_species`, `feat_conditions`.
  At least one circle 0 node is required; circle > 0 requires at least one prerequisite and
  one feat condition; unknown/self prerequisites are rejected. Ability nodes require an
  ability outside circle 0 (circle 0 may leave it empty and use `base_ability`); passive
  nodes need a description; stat nodes need a valid stat and non-zero modifier; evolution
  nodes require circle >= 1 and another existing species. Each feat condition has `event`
  (damage_dealt, damage_taken, healing_done, status_applied, enemies_affected,
  turns_survived, battles_won, captures, ko_enemies), `count` >= 1, `scope`
  (cumulative/battle/turn/action), `target` (single/multi/any) and `optional`.

### `creature` — Créatures uniques

Fields: `name`, `description`, `species`, `ai_profile`, `role`
(`wild|trainer|champion|league|ace`), `feat_nodes` (string list of Feat Board node ids of
the species; duplicates/empty/unknown rejected), `mod_hp`, `mod_attack`, `mod_defense`
(−999…999), `mod_ap` (−5…5), `mod_mp` (−10…10), `mod_readiness_seconds` (−10…10),
`scale` (0.25–4.0), `tint`. The root circle 0 feat is always active; unlocked non-root feats
add their stat modifiers and abilities in the builder.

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
(required, default `entry`), `exterior_prefab` (optional, must exist if set).

### `town` — Villes

Fields: `name`, `description`, `biome`, `arena`, `prefab` (optional, must exist if set),
`spawn_marker`, `heal`, `reserve`, `theme_color`, `music`, `order_index`, `connections`
(list of other existing town ids, no self/duplicates, <= 32).

### `biome` — Biomes + sous-biomes

Fields: `name`, `description`, `temperature` (−1…1), `humidity` (0…1), `weather` (clear,
rain, snow, storm, fog), `surface_voxel` (existing voxel), `grass_tint`, `tree_density`
(0–64), `sub_biomes` (>= 1).

Each sub-biome: `id` (unique identifier), `name`, `description`, `weight` (> 0),
`min_badges`/`max_badges` (0–8, min <= max), `encounter_rate` (0–100),
`surface_voxel` (optional existing voxel override), `wild_encounters` (>= 1).

Each wild encounter entry: `encounter` (existing encounter of kind `wild`, unique within
the sub-biome), `weight` (> 0), `min_badges`/`max_badges`, `time` (any/day/night), `weather`
(any/clear/rain/snow/storm/fog).

### `region` — Régions

Fields: `name`, `description`, `start_town` (existing town included in `towns`), `seed`,
`order_index` (0–999), `towns` (non-empty list of existing towns), `biomes`, `arenas`,
`neighbors` (existing regions, no self).

## Starter content seed

`game/content/vaylora_seed.gd` seeds a fresh pack only when every Vaylora type is empty:

- **Abilities (10)**: strike, ember_spit, bubble_jet, mend_aura, time_snare, haste_call,
  bulwark, cinder_lash, root_snare, light_pulse.
- **Species (4)**: flameling (3 non-root feats incl. evolution → solarion), solarion,
  tidepup (3 feats), mosspod (2 feats).
- **AI profiles (4)**: wild_instinct, aggressive_melee, defensive_support, controller.
- **Unique creatures (10)**: wild, trainer, champion and ace instances with feat nodes and
  modifiers.
- **Encounters (7)**: 3 wild, trainer_lyra, champion_ignis (9 teams, arena_ember_hall),
  league_elite_nyx, league_champion_vayra.
- **Arena (1)**: arena_ember_hall → interior prefab `arena_ember_hall_interior`.
- **Town (1)**: hearthvale → prefab `town_hearthvale_square`.
- **Biomes (2)**: verdant_meadow (2 sub-biomes, 5 wild entries), ashen_ridge (2 sub-biomes,
  4 wild entries).
- **Region (1)**: vaylora_heartlands (start town hearthvale).
- **Visual entities (3)**: flameling_visual, tidepup_visual, mosspod_visual (placeholder
  models from the starter pack).

## Prefabs shipped as seeds

- `game/seed_prefabs/arena_ember_hall_interior.json` — 11×9 stone/brick hall with dais,
  braziers and markers `entry`, `spawn`, `champion`, `exit`.
- `game/seed_prefabs/town_hearthvale_square.json` — 13×13 plaza with paths, well, houses
  and markers `spawn`, `heal`, `reserve`, `arena_gate`, `exit`.

`VayloraContent.ensure_seed_prefabs()` copies them to `VayloraDefs.prefab_dir` when missing.
To replace a seed prefab during development, delete the copy in `user://prefabs/` (the
importer only fills missing files so user-edited prefabs are preserved).

## Tests and tools

- `tests/content_test.gd` — **86** assertions: registration/metadata, seed counts/validation,
  builders/helpers, save/reload/hash/zip, negative validation per type.
- `tests/creator_test.gd` — **179** assertions: Studio page registration, all page previews,
  species nested Feat/capture editors, 9-team encounter composer and CRUD rules, creature
  feat references, AI rules ordering, arena prefab picker/map, town connections, biome nested
  wild tables, region reference lists, save/close lifecycle.
- `tools/validate.gd` — validates a fresh seeded pack and prints a JSON report (counts,
  prefabs, snapshot types, hash, errors).
- `tools/capture.gd` — captures reproducible Studio page screenshots into a new folder
  (windowed/Xvfb, e.g. `DISPLAY=:99`).
- `scripts/test.sh` — runs everything plus the addon-generic check and main scene smoke.
