# Vaylora Content Creator — Reference

All Vaylora content is authored inside the embedded Voxel Studio (run the project; F7 toggles
the Studio). Each Vaylora page is a `VayloraFormPage` (declarative fields + custom nested
editors) registered on the Studio by `VayloraCreator.install()`. Pages share the standard
document bar (**Ouvrir …**, new, duplicate, delete) and live validation badge. Every page
except **Espèces** is a single full-width form in the main view (fields, spinboxes, combo
boxes, lists and nested editors; no preview pane, no right inspector). Forms are organised
into collapsible **section cards** with a sticky page bar of section shortcuts and a « Tout
replier » toggle; simple fields use compact label-left rows, nested editors stay full width,
and field hints are shown through a `?` tooltip indicator instead of long inline paragraphs.
**Espèces** keeps the interactive Feat Board graph workspace and the right inspector node
mode.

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
| `list` | Array of objects | Cards with add/remove/move up/down; each card renders `item_fields` recursively (sub-biomes → wild encounters/prefabs, etc.). |
| `string_list` | Array of strings | Editable rows with add/remove (creature unlocked feat ids, etc.). |
| `content_ref_list` | Array of content ids | Rows with a content dropdown + remove; add button appends the first unused entry of `content`. Stale ids stay visible and are flagged by validation. |
| `team_picker` | Array of 9 `{creatures: [creature_id]}` | Encounter composer: one card per team tier (0…8 badges), up to 6 creature slots, add/remove/clear/copy team 1/copy team 1 to all/clear all. |
| `prefab_ref` | Prefab id string | Dropdown listing Studio prefabs from the prefab directory with a refresh button (and optional `+` create-prefab button); stale ids stay visible until fixed. |
| `feat_board` | Array of feat node objects (species `feat_nodes`) | Embedded PoE-style graph editor: species-mode summary/selector, node-mode inspector (name, 4-type combo, tier, prerequisites, unlock conditions, rewards), interactive graph in the species workspace (click opens node, drag moves, Shift+click links, add/delete/auto-layout). |
| `effects` | Array of effect objects | Dynamic effects list editor: add/remove effects, choose timing + effect type, then edit that type's values. Used by attacks and passives. |
| `auto_description` | Read-only computed text (stored `description` + `descriptions` kept in sync) | Non-editable wrapped box showing the natural description generated from the current effects list, with a `Langue` combo (Français / English) that switches the displayed translation. Manual `set_field_value("description", …)` is refused on attacks/passives. |
| `flipbook_texture` | Pack-relative PNG path string | Editable path input + icon-only PNG import button; importing copies the sheet to `textures/effects/<id>.png` and selects it (programmatic helper `import_flipbook_texture(source_path, field_key="texture")`). |

Programmatic API for tools/tests: inherited `get_selected_id()`, `select_entry(id)`,
`set_field_value(key, value)`, `_on_new()`, `_on_duplicate()`, `_on_delete()`, `refresh()`,
`refresh_preview()`, plus `get_selected_data()`, encounter helpers `team_add_member()`,
`team_remove_member()`, `team_clear()`, `team_copy()`, `team_fill_empty_from_first()` and
Feat Board helpers `select_feat_node()`, `open_feat_node()`, `close_feat_node()`,
`clear_feat_node_selection()`, `get_selected_feat_node_id()`, `feat_add_node()`,
`feat_remove_node()`, `feat_link_nodes()`, `feat_unlink_nodes()`, `feat_toggle_link()`,
`feat_set_positions()`, `feat_auto_layout()`.

## Runtime helpers

- `VayloraDefs.describe_effect(effect, locale)` / `describe_effects(effects, fallback_timing,
  locale)` (delegating to `VayloraI18n`) — build natural localized descriptions by grouping
  consecutive effects with the same timing into one sentence per group (`fr` default, `en`
  supported; `localized_descriptions()` returns `{fr, en}`). Proper pluralization, localized
  status/stat/damage labels and French decimal comma are handled; `[]` yields `"Aucun effet."`
  / `"No effects."`.
- `VayloraDefs.team_for_badges(encounter, badges)` — clamps badges to 0…8 (8 = 9th team)
  and falls back to the nearest lower non-empty tier.
- `VayloraContent.wild_entries_for(biome, badges, time, weather)` — filters sub-biomes and
  wild encounter entries by badge range, time (`any|day|night`) and weather
  (`any|clear|rain|snow|storm|fog`).
- `VayloraContent.bush_prefabs_for(sub_biome, badges)` — returns wild-bush prefab entries
  with their badge-filtered bush encounter tables.
- `VayloraContent.locked_form_node_ids(nodes, unlocked_node_ids)` — applies the Feat Board
  form tier lock: unlocking a form node locks every other form node whose tier is <= its tier.
- `VayloraContent.sample_biome_level()` / `sample_biome_height()` /
  `sample_biome_level_grid()` — deterministic Perlin layer sampling quantized into
  `height_levels` tiers of `height_step` voxels (`base_height + level × height_step`);
  `biome_level_heights()` returns the Y tier list and `choose_level_transition()` returns
  `{kind: slope|stairs, voxel, rise}` for a level edge.
- `pack.build_content(type, id)` / `pack.build_snapshot(true)["custom"]` — normalized runtime
  data via `game/content/vaylora_builders.gd`:
  - `visual_effect`: `texture`, `columns`, `rows`, `frames`, `fps`, `duration_seconds`
    (`frames / fps`), `loop`, `scale`, `blend`, `billboard`.
  - `passive`: `cooldown`, normalized `effects` (each with `timing`), `visual_caster` and
    `visual_target` refs (optional, `""` = none), `description` (default French) and
    `descriptions` (`{fr, en}`), both regenerated from effects.
  - `ability`: normalized targeting (`range_shape`, `line_of_sight`, `area_shape`,
    `area_radius`), AP/cooldown, `effects` (each with `timing` and type values), the five
    optional visual slots (`visual_casting`, `visual_cast`, `visual_projectile`,
    `visual_target_hit`, `visual_target_instant`), `description` (default French) and
    `descriptions` (`{fr, en}`), both regenerated from effects.
  - `species`: resolved `feat_index` with normalized node `rewards`/`tier`, granted abilities.
  - `creature`: `effective_stats` (species base + modifiers + all unlocked feat stat rewards),
    `abilities` (base + ability rewards), `passives`, `forms`, `unlocked_feats` (rewards list
    per unlocked node), resolved species/AI names.
  - `encounter`: normalized 9 `teams`, `team_sizes`, `teams_for_badges` (9 resolved tiers).
  - `arena`: prefab summary (`prefab_ok`, path, block count, bounds min/max, markers).
  - `town`: resolved biome/arena names, prefab summary.
  - `biome`: normalized `strata`, `level_heights`, Perlin layers, stairs/slopes, road blocks,
    `sub_biomes` with prefab/bush resolution, counts and weights.
  - `region`: normalized reference lists and `start_town_name`.

## Content types and validation summary

Validators return French messages, shown live in the inspector and prefixed in
`pack.validate()`. Cross-type references are checked against the pack.

### Effect schema (attacks & passives)

Every effect is `{timing, type, ...values}` with `timing` in `EFFECT_TIMING_CHOICES`:
`on_cast` (au lancement), `on_hit` (à l'impact), `on_attack_cast`, `on_attack_received`,
`on_turn_start`, `on_turn_end`, `on_spend_ap`, `on_spend_mp`, `on_damage_dealt`,
`on_damage_taken`, `on_heal_done`, `on_status_applied`, `on_enemy_ko`, `on_ally_damaged`,
`on_low_hp`, `on_capture_ready`.

| Effect `type` | Values / validation |
| --- | --- |
| `damage` | `power` 1–9999, `scaling_stat`, `damage_type` (physical/elemental/true), `crit_allowed`, `hits` 1–10. No hit chance: **attacks always hit**; legacy `accuracy` is ignored/stripped. |
| `heal` | `power` 1–9999, `scaling_stat`. |
| `status` | `status_id` non-empty, `duration` 1–20, `chance` 0–100. |
| `gauge` | `seconds` −30…30, `percent` −100…100 (not both zero). |
| `shield` | `power` 1–9999, `scaling_stat`, `duration` 1–20. |
| `buff` / `debuff` | `stat` in feat stats, `modifier` non-zero −999…999, `duration` 1–20, `chance` 0–100. |
| `push` / `pull` | `distance` 1–6. |
| `swap` | no value. |
| `cleanse` | `count` 1–10. |

Effects lists allow at most 16 entries; attacks and passives require at least one.

### Automatic descriptions (natural, localized FR/EN)

Attacks and passives have **no manual description field**. `VayloraI18n` iterates the ordered
`effects` list, groups consecutive effects sharing the same timing and writes one natural
sentence per group, e.g. `À l'impact : inflige 42 dégâts élémentaires basés sur l'Attaque,
puis applique Brûlure pendant 2 tours (80 % de chance).` (English: `On hit: deals 42
elemental damage based on Attack, then applies Burn for 2 turns (80% chance).`). It handles singular/plural wording, stat/damage/status labels per language,
French decimal comma, positive/negative gauge phrasing, buffs vs reductions, and concise
timing labels. The page shows a read-only `auto_description` card with a `Langue` selector
(Français / English) that refreshes live when effects/timings/values change; `description`
(default French) and `descriptions` (`{fr, en}`) are kept in sync and always regenerated by
the builder (manual legacy text is ignored).

### `visual_effect` — Effets visuels (flipbook)

Reusable **flipbook** visual effect definitions stored in `visual_effects/` and edited on the
**Effets visuels** page (full-width form): `name`, `description`, `texture` (required
pack-relative PNG path, e.g. `textures/effects/ember_spark.png`), `columns` and `rows`
(1–64), `frames` (1–1024, at most `columns × rows`), `fps` (0.1–120), `loop` (bool), `scale`
(0.05–20), `blend` (`additive|alpha|mix`) and `billboard` (bool, default `true`). Frames are
read row-major (left to right, top to bottom). There is no tint/colorization or
model/animation field: the PNG sheet itself carries the visuals. Validation checks the path
is pack-relative without `..`, that the PNG exists and is readable, and that its width/height
are divisible by `columns`/`rows`. Builder outputs `duration_seconds = frames / fps`. Attack
and passive visual slots hold optional ids of this type (non-empty ids must exist; empty
means no visual effect). The texture field has an icon-only **Importer** button that opens a
PNG file dialog and copies the sheet into the pack as `textures/effects/<id>.png`.

### `passive` — Passifs

A passive is a list of **application moment (timing) + effect** pairs. Fields: `name`,
`description` (automatic from effects, read-only in UI), `cooldown` (0–20), `effects` (>= 1),
plus two optional visual effect slots: `visual_caster` (on the creature carrying the passive)
and `visual_target` (on the passive target) — either an existing `visual_effect` id or empty
when no visual is needed. Each effect has its own `timing` and type/values per the effect
schema. Passives are referenced by Feat Board passive rewards (`rewards[].passive` must
exist). Each pair is edited in the page form as a timing combo + effect type combo +
type-specific values.

### `ability` — Attaques

The UI page/type labels are **Attaques**; internal id/folder stay `ability`/`abilities/`.
Fields: `name`, `description` (automatic from effects, read-only in UI), `element`,
`target_type`, `range_shape` (single/line/diagonal/circle/cone/cross), `range_min`/`range_max`
(0–12, min <= max), `line_of_sight` (LoS), `area_shape` (none/circle/line/diagonal/cone/cross),
`area_radius` (0–6; must be >= 1 when `area_shape != none`), `ap_cost` (0–10), `cooldown`
(0–20), `effects` (>= 1, ordered list) and five optional visual effect slots:
`visual_casting` (*pendant le casting* — on the caster while the attack is chosen but before
targets are picked), `visual_cast` (*lors du casting* — on the caster when targets are chosen
and the attack starts), `visual_projectile` (*sur le projectile* — launched between caster and
target(s)), `visual_target_hit` (*sur la cible — touché* — on the target at projectile impact)
and `visual_target_instant` (*sur la cible — instantané* — directly on the target without a
projectile). Each slot is an existing `visual_effect` id or empty. Legacy single-kind ability
fields are migrated to a legacy effects list by validators/builders. Range shape, LoS, area
shape/radius, effects and visual slots are edited directly in the full-width form (no preview,
no side inspector).

### `species` — Espèces

Fields: `name`, `description`, `base_form`, `element`, `role`, `rarity` (1–5),
`visual_entity` (visual entity ref, optional), `model` (optional legacy ref), `tint`,
`hp` (1–9999), `ap` (1–10), `mp` (0–20), `readiness_seconds` (0.5–999), `attack`,
`defense` (0–999), `crit_chance` (0–1), `base_ability` (required, existing attack),
`capture_conditions`, `feat_nodes` (Feat Board graph stored directly in the species).

- **capture_conditions**: non-empty list; every condition must be satisfied (AND). Each
  entry: `type` (`hp_below`, `hp_above`, `has_status`, `no_status`, `survived_turns`,
  `adjacent_enemies_max`, `adjacent_allies_min`, `damaged_by_element`, `used_ability`,
  `alone`), `value`, `description` (bestiary hint). Type-specific values are validated
  (percent 1–99, turns 1–20, counts 0–8, existing attack/element/status id).
- **feat_nodes (Feat Board graph + node mode)**: non-empty acyclic graph/tree embedded in
  the species; unique identifier ids (`[a-z0-9_]+`); fields `id`, `name`, `circle` (0–8),
  `kind` (`passive|ability|stat|form` — display label Passif/Capacité/Statistique/Nouvelle
  forme, used for graph color/glyph; legacy `evolution` maps to `form`), `tier` (1–8,
  meaningful for forms), `description`, `requires` (parent ids = links), `feat_conditions`
  (unlock conditions: `event`, `count` >= 1, `scope` cumulative/battle/turn/action, `target`
  single/multi/any, `optional`) and `rewards` (list). Optional `pos` `[x, y]` graph
  coordinates. A circle 0 root node is required; circle > 0 requires at least one
  prerequisite, one unlock condition and one reward; unknown/self prerequisites, cycles and
  invalid positions are rejected. Form nodes require circle >= 1 and tier 1–8.
  - **rewards** (<= 16, multiple allowed): each `{type, ...}` with `type` in
    `passive|ability|stat|form`:
    - `passive`: `passive` = existing passive id (unique per node);
    - `ability`: `ability` = existing attack id (unique per node);
    - `stat`: `stat` in feat stats + `modifier` non-zero −999…999 (one reward per stat);
    - `form`: `species` = existing species different from the current one (unique per node).
    Legacy `ability/stat/modifier/evolution_species` node fields are migrated to rewards for
    validation/building.
  - **Tier locking**: unlocking a form node of tier T locks all other form nodes with tier <=
    T (`VayloraContent.locked_form_node_ids`). A creature cannot unlock two form nodes of the
    same tier (mutually exclusive).
  - **Selection UI**: clicking a graph node (or choosing it in the Feat Board selector) opens
    the right inspector **node mode**: node selector, delete/back-to-species actions, name
    text input, 4-type combo box, tier, prerequisite dropdown rows, unlock-conditions list,
    rewards editor (add/remove/change reward type with type-specific controls), id/circle
    and description at the bottom. Blank click on the graph clears selection and returns to
    species mode; "Retour à l'espèce" does the same while keeping selection.
  - **Graph editor** (species center workspace): radial auto-layout (circle 0 center, outer rings
    ordered by parent angle; glyphs P/C/S/F and colors by kind); click opens node, drag moves
    (bakes `pos` for all nodes), Shift+click adds/removes a prerequisite (cycles refused),
    toolbar adds a node attached to the selection, deletes the selected node (children links
    stripped) and resets auto-layout. Adding a node defaults to a valid circle parent+1 stat
    feat with one HP +5 reward and one cumulative condition.

### `creature` — Créatures uniques

Fields: `name`, `description`, `species`, `ai_profile`, `role`
(`wild|trainer|champion|league|ace`), `feat_nodes` (string list of Feat Board node ids of
the species; duplicates/empty/unknown rejected; two form nodes of the same tier rejected),
`mod_hp`, `mod_attack`, `mod_defense` (−999…999), `mod_ap` (−5…5), `mod_mp` (−10…10),
`mod_readiness_seconds` (−10…10), `scale` (0.25–4.0), `tint`. The root circle 0 feat is
always active; every reward of an unlocked node is applied by the builder (stat bonuses,
attacks, passives, forms).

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

- **Effets visuels (11)**: ember_aura (boucle), ember_spark, ember_projectile (boucle),
  ember_impact, tide_aura (boucle), tide_projectile (boucle), tide_impact, leaf_spark,
  stone_spark, umbra_veil (boucle), radiant_spark — each points to a bundled 4×4 16-frame
  PNG flipbook sheet (`starter_pack/textures/effects/<id>.png`), with fps, loop, scale, blend
  and billboard settings.
- **Attaques (10)**: strike, ember_spit, bubble_jet, mend_aura, time_snare, haste_call,
  bulwark, cinder_lash (cone), root_snare, light_pulse (line) — timed effect lists
  (damage/status/push/heal/gauge/shield/etc.), varied range/area shapes, visual effect
  slots (instant, projectile + impact, caster casting/cast) and automatic descriptions.
- **Passifs (2)**: ember_instinct (on_damage_dealt → MP +1 buff; visual caster ember_spark,
  target none), tide_ward (on_ally_damaged → defense shield; caster none, target tide_impact)
  with automatic descriptions.
- **Species (4)**: flameling (root reward + 3 nodes incl. one form → solarion), solarion,
  tidepup (3 feats incl. passive), mosspod (2 feats).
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

- `tests/content_test.gd` — **136** assertions: registration/metadata, seed counts/validation,
  builders/helpers (attack effects/timing normalization, passive pairs, flipbook visual effect
  normalization/grid/frames/fps/duration + attack 5-slot/passive 2-slot refs, natural FR/EN
  automatic effect descriptions for every effect type, legacy accuracy stripped / always-hit
  attacks, Feat Board rewards/tier locks/cycles/positions, biome strata/Perlin/height/roads/
  bush prefabs, 5-voxel height sampling), save/reload/hash/zip, negative validation per type
  (including flipbook texture existence/grid divisibility/frame bounds and missing visual
  effect refs).
- `tests/creator_test.gd` — **310** assertions: Studio page registration, single full-width
  form layout without previews/inspector (except species graph workspace), collapsible section
  cards + section nav + toggle-all + compact rows + tooltip hints on every non-species page,
  attack targeting/LoS/area fields, effects editor add/remove/type/timing/value edits without
  any accuracy field, natural FR/EN automatic description live regeneration + language
  selector + manual-write refusal, 5 attack and 2 passive visual slots, flipbook visual
  effects page fields/texture import/grid/frames/fps validation/CRUD, passive
  timing+effect editing, Feat Board graph editor + node-mode inspector (name, 4-type combo,
  tier, conditions, rewards add/type change/remove, form tier locks, links/cycle refusal,
  positions/auto-layout), capture conditions, 9-team encounter composer and CRUD rules,
  creature feat references, AI rules ordering, arena prefab picker + direct prefab document
  creation, town connections, biome strata/Perlin sampling/stairs/slopes/roads and nested
  wild tables + prefab/bush lists, region reference lists, save/close lifecycle.
- `tools/validate.gd` — validates a fresh seeded pack and prints a JSON report (counts,
  prefabs, snapshot types, hash, errors).
- `tools/capture.gd` — captures reproducible Studio page screenshots into a new folder
  (windowed/Xvfb, e.g. `DISPLAY=:99`); options include `--page`, `--item`, `--feat-node`,
  `--reveal`, `--scroll-field`, `--scroll-inspector`, `--launcher`.
- `scripts/test.sh` — runs everything plus the addon-generic check and main scene smoke.
