# Vaylora Content Creator — Reference

All Vaylora content is authored inside the embedded Voxel Studio (run the project; F7 toggles
the Studio). `VayloraCreator.install()` registers the **Accueil** hub page
(`VayloraHubPage`) and every Vaylora content page (`VayloraFormPage`: declarative fields +
custom nested editors) plus the framework **Entités** page.

### Home hub and grouped navigation

Creator pages are grouped into categories displayed in the creator header as a compact
**grouped navigation bar** (no truncated horizontal tab strip): a single-page group is a
direct button, a multi-page group opens a radio-checked menu, and the active page title is
shown next to the groups unless it duplicates the active group title (e.g. Accueil).
Groups: **Accueil** (hub), **Visuels** (Voxel, Modèle, Entités + built-in 3D resources:
Matériaux, Forme, Collision, Partie, Animation), **Créatures** (Espèce, Créature, IA),
**Combat** (Attaques, Passifs & Statuts), **Monde** (Combats, Arènes, Villes, Biomes,
Régions). The Studio opens on the **Accueil** hub by default: category cards listing every
standard content/resource row with its validation warning badge, **Ouvrir** button and
**Nouveau** button (creates a new entry and opens the page); no entry counters or category
total badges. The top-left studio title/subtitle are configurable (`vaylora/studio_title`,
`vaylora/studio_subtitle` project settings, default `Vaylora — Studio` / `Pack de contenu ·
fichiers ouverts`); the prefab action is labelled **Nouveau prefab**. The hub deliberately
carries no subtitle/summary/onboarding copy (private authoring tool); when the pack is
invalid its validation errors are listed above the cards.
`VayloraCreator.open_home(studio)` opens the Studio on the hub even if a prefab tab was
active.

### Content browser and entry header

Every Vaylora content page shows a left **Contenus** panel (visible, collapsible with the
entry-header ☰ button): a search box filtering by display name or id, the entry list sorted
by display name (name, id, live valid ✓ / warning ⚠ badge, highlighted selection) and a
« + Nouveau » button. Above the workspace, the **entry header** shows the display name,
`ID : …`, compact validation badge, position (`3 / 10`), previous/next arrows and icon
buttons for new, duplicate and delete. Validation errors are also listed in a banner under
the header. Every page except **Espèces** is a single full-width form in the main view
(fields, spinboxes, combo boxes, lists and nested editors; no preview pane, no right
inspector). Forms are organised into collapsible **section cards** with a sticky page bar of
section shortcuts and a « Tout replier » toggle; simple fields use compact label-left rows,
nested editors stay full width, and field hints are shown through a `?` tooltip indicator
instead of long inline paragraphs. **Espèces** keeps the interactive Feat Board graph
workspace and the right inspector node mode. New and duplicate actions clear an active
search filter so the created entry is visible and selected.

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
| `effects` | Array of effect objects | Dynamic effects list editor: add/remove/reorder/duplicate effects, choose timing + effect type from the shared explicit action-labelled list, then edit that type's values. Damage/heal/shield show a calculation-source list (`sources`: Flat value or Ratio decimal value + Force/Puissance combo, no Ratios label, max 8) with a centered larger light-blue `Ajouter une source` primary button after the rows; damage offers `Physique`/`Magique` only; status/remove-status offer a status-kind dropdown + duration spin and tours/seconds unit combo. Used identically by attacks and Passifs & Statuts entries (the latter use `TRAIT_EFFECT_TIMING_CHOICES` and per-effect targets). A centered larger light-blue `Ajouter un effet` primary button sits after the effects list. |
| `auto_description` | Transient (not stored) | Non-editable wrapped box showing the formula description rendered from the current effects list + locale catalog keys, with a `Langue` combo (Français / English) that switches locale. Manual `set_field_value("description", …)` is refused. Shown for attacks and both Passif/Statut entries (statuses never store a manual description key). |
| `translation_key` | String (translation key) | Single `LineEdit` (placeholder `ex. content.ability.ember_spit.name`). On commit (focus lost / Enter) and on programmatic `set_field_value`, the key is stored and auto-added empty to every locale file (`locales/fr.json`, `en.json`). Labels are « Clé du nom » / « Clé de description »; the creator never edits translations. Keys are suggested automatically for new/duplicated entries (`content.<type>.<id>.name/.description`, nested species/biome keys). |
| `localized` | `{fr, en}` string dictionary | Legacy two-editor helper; no Vaylora seed page uses FR/EN text duplicates anymore (Passifs & Statuts and all Vaylora content use `translation_key`). |
| `flags` | `{flag_id: bool}` dictionary | One `CheckBox` per choice from `choices`, used for declarative restriction flags. |
| `trait_kind` | `kind` string (`passive`/`status`) with virtual `duration_unit`/`default_duration` keys | Composite **Type** row: `Passif` / `Statut` combo; when `Statut` is selected, **Durée : [spinbox] [Tours/Secondes]** appears on the same row. `Tours` accepts integers 1–20 (step 1, decimal input rounded), `Secondes` accepts decimals 0.1–999 (step 0.1). `Passif` hides the duration controls and stores `duration_unit: "infinite"`, `default_duration: 0`. |

Vaylora fields also accept inline-row metadata processed after section cards are built:
`inline_with: <key>` moves a bool control (LoS checkbox) to the end of another field's
compact row; `inline_pair: <key>` merges two numeric fields into one
`Label : [min] - [max]` row (`range_min`/`range_max` as `Portée : [min] - [max]`);
`inline_extra: <key>` appends an extra control to a field row with its own label, and
`hidden_when: {field, value}` hides a field (or an inline extra control) while the referenced
option/kind equals the value (`Zone d'effet` + conditional `Taille`; Kind Passif/Statut hides
behaviour fields, the inactive description editor and empty sections).

Programmatic API for tools/tests: inherited `get_selected_id()`, `select_entry(id)`,
`set_field_value(key, value)`, `_on_new()`, `_on_duplicate()`, `_on_delete()`, `refresh()`,
`refresh_preview()`, plus `get_selected_data()`, encounter helpers `team_add_member()`,
`team_remove_member()`, `team_clear()`, `team_copy()`, `team_fill_empty_from_first()` and
Feat Board helpers `select_feat_node()`, `open_feat_node()`, `close_feat_node()`,
`clear_feat_node_selection()`, `get_selected_feat_node_id()`, `feat_add_node()`,
`feat_remove_node()`, `feat_link_nodes()`, `feat_unlink_nodes()`, `feat_toggle_link()`,
`feat_set_positions()`, `feat_auto_layout()`. Content-browser helpers/fields:
`_browser_search` (LineEdit; set `.text` then emit `text_changed` or call
`_on_browser_search_changed`), `_browser_visible_ids()`, `_browser_step(delta)`,
`_entry_rows` (id → `{button, name_label, badge}`), `_entry_title_label`,
`_entry_position_label`, `_validation_label` (compact header badge), `_error_banner`,
`_browser_panel`, `_entry_header`. Hub page: `VayloraHubPage` (`_body`, `_open_page`,
`_new_in_page`), `VayloraCreator.home_page_spec()`, `VayloraCreator.open_home(studio)`, page
specs carry `group`, `group_title` and `group_order`; the Studio exposes `get_page_groups()`.

## Runtime helpers

- `VoxelTranslations` / `pack.translations` — locale catalogs `<pack>/locales/<locale>.json`
  (`fr.json`, `en.json`, seeded via `seed_from_dir("res://game/locales")`): `ensure_key(s)`
  auto-adds missing keys empty, `resolve(key, locale)` falls back to the key,
  `format_key(key, locale, args)` / `format_template(template, args)` substitute positional
  `{0}`, `{1}` placeholders (std::format style, `{{`/`}}` escapes).
- `VayloraTranslations.translate(pack, key, locale, args)` / `display(pack, data, fallback,
  locale)` resolve content keys; `ensure_key(s)` auto-add; `prepare_pack(pack)` enables key
  mode, seeds locales, migrates built-in names/descriptions to keys and ensures referenced
  keys. Auto keys: `content.<type>.<id>.name` / `.description`.
- `VoxelContentPack.content_display_name(data, fallback_id, locale)` resolves custom
  `name_key` and built-in `name` keys for menus, `content_ref`/`map` selectors, list card
  headers and previews. In key mode, built-in/schema pages auto-generate
  `content.<type>.<id>.name` (entities also `.description`) keys for new/duplicated entries
  and copy translations on duplicate (`make_content_display_key` / `ensure_display_name_key`);
  built-in name fields are labelled « Clé du nom ».
- `VayloraDefs.describe_effect(effect, locale, status_labels, translations)` /
  `describe_effects(effects, fallback_timing, locale, status_labels, translations)` /
  `localized_descriptions(...)` build natural descriptions from effects + catalog keys
  (formula mode). Proper pluralization, localized stat/damage labels, decimal multipliers
  (`(30 + 1 × Puissance)`, `(24 + 0,8 × Puissance + 0,3 × Force)`), authored status names and
  French decimal comma are handled; `[]` yields `"Aucun effet."` / `"No effects."`.
- `VayloraDefs.format_description(template_key, locale, args, translations)` formats a
  catalog key. `VayloraDefs.render_description(data, locale, use_formula = true, stats = {},
  translations = null, status_labels = {})` renders ability/passive descriptions from
  effects + catalog (formula or real values `round(base + Σ(ratio % × stat))`) and manual
  descriptions via `description_key`. No description text/formats/params are stored in
  content; the creator always shows formulas, runtime passes caster stats.
- `VayloraDefs.attack_hits(attacker_precision, attack_precision, target_esquive, max_precision = false, target_guaranteed_evasion = false)` — deterministic
  hit rule: returns false if the target has guaranteed evasion (Fantomatique), true if the
  attack has max precision, otherwise true iff `attacker_precision + attack_precision >
  target_esquive` (strict `>`; equality is dodged). No RNG outside critical hits;
  buffs/debuffs/passifs on Esquive/Précision shift dodge and accuracy. Seed baseline:
  Flamillon precision 6 + `strike` precision 10 = 16 vs Flamillon Esquive 10 (hits), +6
  Esquive dodges basic attacks, while advanced `cinder_lash` precision 26 still hits and
  `light_pulse` has `max_precision: true` (never misses, except against Fantomatique).
- `VayloraDefs.display_name(data, fallback, locale, translations)` resolves `name_key`
  through the locale catalog (key fallback; legacy `names`/`name` fallback) for browser/
  header/dropdown labels.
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
  - `ability`: `name_key`, `content_type: "ability"`, `precision` (attack accuracy stat) and
    `max_precision` (never-miss flag), normalized targeting (`range_shape`, `line_of_sight`,
    `area_shape`, `area_radius`), AP/cooldown, `effects` (each with `timing`, type values
    and normalized flat/ratio `sources`; no element key and no target). No localized description text or
    description_params are stored: descriptions render from effects + locale catalog via
    `VayloraDefs.render_description(..., pack.translations)`.
  - `status` (unified Passifs & Statuts): `kind` (`passive`/`status`), `permanent`
    (`true` for passives), `name_key`, no manual description key, `duration_unit`
    (`infinite` for passives, `turns`/`seconds` for statuses),
    `default_duration` (`0` for passives, int turns or float seconds for statuses),
    `stacking`, `max_stacks`, `tick_phase`, `cleansable` (always `false` for passives),
    `icon` only (no color), normalized `effects` (each with `timing`, `target` default `self`,
    timed-effect `duration_unit`; may be empty) and `restrictions` flags. Passive
    descriptions render from effects + catalog keys (legacy `cooldown` stripped);
    status-kind and passive entries render their description from effects + catalog keys.
  - `species`: `base_stats` with `force`, `puissance`, `defense`, `resistance`, `esquive`,
    `precision` and `crit_chance` (0–100, no element key), resolved `feat_index` with
    normalized node `rewards`/`tier`, granted abilities.
  - `creature`: `effective_stats` (species base + Force/Puissance/Défense/Résistance/
    Esquive/Précision/crit chance/HP/AP/MP/readiness modifiers + all unlocked feat stat
    rewards), `modifiers`,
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

### Effect schema (attacks, passives & statuses)

All displayed text is a translation key (`name_key`, `description_key`, ...); locale files
`<pack>/locales/<locale>.json` (`fr.json`, `en.json`, seeded from `res://game/locales/`)
contain the translated strings with std::format-style positional placeholders `{0}`, `{1}`
(e.g. `effect.damage`: `"inflige {0} dégâts {1}"`, `description.sentence`: `"{0} : {1}."`).
`VoxelTranslations` (`pack.translations`) auto-adds missing keys to every locale file;
`VayloraTranslations.translate(pack, key, locale, args)` resolves/formats them. Built-in
framework top-level names (voxels, materials, shapes, collision shapes, parts, models,
animations, entities) are migrated to `content.<type>.<id>.name` keys on install.

Every effect is `{timing, type, ...values}`. Attacks use `timing` in
`EFFECT_TIMING_CHOICES` (`on_cast`, `on_hit`, `on_attack_cast`, `on_attack_received`,
`on_turn_start`, `on_turn_end`, `on_spend_ap`, `on_spend_mp`, `on_damage_dealt`,
`on_damage_taken`, `on_heal_done`, `on_status_applied`, `on_enemy_ko`, `on_ally_damaged`,
`on_low_hp`, `on_capture_ready`). Passifs & Statuts entries use
`TRAIT_EFFECT_TIMING_CHOICES`, the union of those timings plus `on_apply` and
`before_attack_received`, and every effect carries a `target` (`self` default,
`trigger_target`, `event_source`, `all_allies`, `all_enemies`).

| Effect `type` | Values / validation |
| --- | --- |
| `damage` | `sources` list (max 8): `{type: "flat", value}` integer 1–9999 and/or `{type: "ratio", value, stat}` decimal 0–999 on `force`/`puissance`; `damage_type` (`physical`/`magical` only), `crit_allowed`, `hits` 1–10. Damage = Σ flat + Σ(ratio × stat); crit ×2 before mitigation by Défense (physical) or Résistance (magical). No per-effect hit chance; legacy `accuracy` is ignored/stripped. Attack hit resolution is deterministic: guaranteed evasion (Fantomatique) dodges everything, otherwise `max_precision` always hits, otherwise `attacker precision + attack precision > target esquive` (strict `>`, equality is dodged; see `VayloraDefs.attack_hits`). |
| `heal` | `sources` (same rules). |
| `status` / `remove_status` | `status_id` referencing an existing `kind = status` definition (passive-kind ids are rejected), `duration` + `duration_unit` (`turns` default: integer 1–20; `seconds`: number 0.1–999). Always applies (no `chance`; legacy `chance` is ignored/stripped). Labels: « Appliquer un statut » / « Retirer un statut ». |
| `gauge` | `seconds` −30…30, `percent` −100…100 (not both zero). |
| `shield` | `sources` (same rules), `duration` + `duration_unit` (turns or seconds, same rules as `status`). |
| `buff` / `debuff` | `stat` in `STAT_CHOICES` (hp, force, puissance, defense, resistance, esquive, precision, ap, mp, readiness_seconds, crit_chance), `modifier` non-zero −999…999, `duration` + `duration_unit` (turns or seconds, same rules as `status`). Always applies (no `chance`; legacy `chance` is ignored/stripped). |
| `push` / `pull` | `distance` 1–6. |
| `swap` | no value. |

Effects lists allow at most 16 entries; attacks require at least one, Passifs & Statuts
entries may keep an empty list for pure marker/restriction entries (e.g. Enracinement or
Fantomatique). The effects editor renders icon/text buttons to move an effect up/down and
duplicate it (order drives resolution and the generated description). Passifs & Statuts
effects also carry `target` in `self|trigger_target|event_source|all_allies|all_enemies`
(default `self`, validated); attack effects ignore `target`. Legacy `accuracy` fields are
ignored/stripped; there is
no per-effect hit chance and `chance` on status/buff/debuff is ignored/stripped (no
application RNG — only critical hits remain random). Legacy single-kind ability fields
(`kind`, `power`, `scaling_stat`,
`damage_type: elemental/true`) migrate to the new shape in validators/builders (legacy `power` flat source + `ratios` percent converted to decimal ratio sources / `scaling_stat` 100% ratio, elemental/true → magical); legacy `cleanse` is not part of the effect list anymore (use `Retirer un statut`).

### Automatic descriptions (catalog keys + positional parameters)

Attacks and both Passif/Statut entries store **no description text, formats or params**. `VayloraI18n` iterates the ordered `effects` list, groups consecutive effects
sharing a timing and renders each phrase from catalog keys with std::format-style positional
placeholders: `effect.damage` (`"inflige {0} dégâts {1}"` / `"deals {0} {1} damage"`),
`description.sentence` (`"{0} : {1}."` / `"{0}: {1}."`), `description.join_last` (`"{0}, puis
{1}"`), `duration.turn(s)` / `duration.second(s)`, `timing.*`, `stat.*`, `effect.*`,
`target.*`. Formula rendering gives `À l'impact : inflige (30 + 1 × Puissance) dégâts
magiques, puis applique Brûlure pendant 2 tours.` (English: `On hit: deals (30 + 1 × Power)
magical damage, then applies Burn for 2 turns.`); real mode computes values from caster stats
(`inflige 54 dégâts magiques` with 24 Puissance). Non-self passive targets append
`target.trigger_target` etc.; `self` stays implicit. The page shows a transient read-only
`auto_description` card with a `Langue` selector; changing effects/timings/values refreshes
it live. Statuses render their description from effects + translated restriction flags when present.

### Visual effects — work in progress

Visual effects are **not part of the active content schema right now**. The `visual_effect`
type/page and the visual slots on attacks/passives were removed while we decide how effect
playback should work (flipbook sprites and their runtime). Legacy `visual_*` keys on old
attack/passive JSON are ignored by validators and stripped by builders; stray
`visual_effects/` folders in old packs are unregistered and ignored. The effects editor and
validators currently cover gameplay effects only.

### `status` — Passifs & Statuts (unified content type)

> All Vaylora content now stores translation keys only: `name_key` (single key, no `names`
> FR/EN duplicate), `description_key`, `base_form_key`, `trainer_name_key`, `intro_text_key`,
> `badge_name_key`, nested feat/stratum/sub-biome keys. Creator inputs are single key fields;
> translations live in `<pack>/locales/*.json` and are never edited in the creator.

Passives and statuses are the **same content** stored in `statuses/` and grouped in the
**Combat** navigation group on the single page **Passifs & Statuts**. A `kind` field chooses
`passive` (Passif) or `status` (Statut) via the **Type** row shown after the name key.

Common fields: `id` (auto), `kind` (`status` default, or `passive`), `name_key` (required),
optional `icon` (string) only (no color picker),
`effects` (ordered declarative effect list using `TRAIT_EFFECT_TIMING_CHOICES` with per-effect
targets; may be empty; timed effects carry their own `duration_unit`) and `restrictions`
(known boolean flags: `prevents_move`, `prevents_action`, `guaranteed_evasion` = « Esquive
garantie (esquive toutes les attaques) »).

- **Kind `status` (Statut)** — temporary, finite duration:
  - `duration_unit` `turns` (default) or `seconds`; `default_duration` integer 1–20 turns
    or number 0.1–999 seconds. The Type row shows inline `Durée : [value] [Tours/Secondes]`;
    `Tours` only stores integers (decimal input is rounded), `Secondes` accepts decimals
    (step 0.1) and switching unit converts/rounds the value.
  - Description is automatically rendered from effects + catalog keys (formula or real
    stats), exactly like passives (no manual description field).
  - Status-only behaviour fields: `stacking` (`refresh`/`stack`/`independent`), `max_stacks`
    (1–10), `tick_phase` (`turn_start`/`turn_end`), `cleansable` (bool). The Comportement
    section is visible only for statuses.
- **Kind `passive` (Passif)** — permanent, infinite duration:
  - `duration_unit: "infinite"`, `default_duration: 0`; always active in every combat and
    never dispensable (`cleansable` builder value `false`; legacy `cooldown` and duration/
    behaviour data are ignored by validators and normalized/stripped by builders).
  - Description is automatically rendered from effects + catalog keys (formula or real
    stats); the Comportement section is hidden.
- **References**: status effects (`status_id`) and species capture `has_status`/`no_status`
  conditions require an existing `kind = status` entry (passive-kind ids are rejected);
  Feat Board passive rewards (`rewards[].passive`) require an existing `kind = passive` entry.
  Entry header tag shows `Passif` or `Statut`.
- Seed: 7 entries — statuses `burn`, `guard`, `rooted`, `phantom` (Fantomatique,
  `guaranteed_evasion`), `chilled` and passives `ember_instinct`, `tide_ward`.

### `ability` — Attaques

The UI page/type labels are **Attaques**; internal id/folder stay `ability`/`abilities/`.
Fields: `name`, `description` (automatic from effects, read-only in UI), `target_type`,
`precision` (attack accuracy 0–999, default 10, Général section), `max_precision`
(never-miss checkbox in Général, default false), `range_shape`
(single/line/diagonal/circle/cone/cross), `range_min`/`range_max`
(0–12, min <= max), `line_of_sight` (LoS), `area_shape` (none/circle/line/diagonal/cone/cross),
`area_radius` (0–6; must be >= 1 when `area_shape != none`), `ap_cost` (0–10), `cooldown`
(0–20) and `effects` (>= 1, ordered list; reorder with ↑/↓, duplicate). Hit resolution is
deterministic (`VayloraDefs.attack_hits`): a target with a `guaranteed_evasion` status
(Fantomatique) dodges every attack including `max_precision`, a `max_precision` attack
otherwise always hits, and otherwise `attacker precision (creature stat) + attack precision
> target esquive` (strict, equality is dodged); there is no per-effect accuracy
field (legacy accuracy fields are ignored/stripped) and no application chance on
status/buff/debuff (legacy chance ignored/stripped). There is no element field. Damage/heal/shield effects use `sources` (flat + decimal ratio × Force/Puissance), damage uses
`physical`/`magical` and status effects pick an existing status definition from a dropdown.
Legacy single-kind ability fields migrate to the effects list by validators/builders. Range
shape, LoS, area shape/radius and effects are edited directly in the full-width form (no
preview, no side inspector): the LoS checkbox ends the **Type de portée** row, range bounds
share one **Portée : [min] - [max]** row, and **Zone d'effet** shares its row with a
**Taille** spin box that appears only when an area shape is selected.

### `species` — Espèce

Fields: `name`, `description`, `base_form`,
`visual_entity` (visual entity ref, optional), `model` (optional legacy ref), `tint`,
`hp` (1–9999), `ap` (1–10), `mp` (0–20), `readiness_seconds` (0.5–999), `force`,
`puissance`, `defense`, `resistance`, `esquive`, `precision` (0–999), `crit_chance`
(0–100 %), `base_ability`
(required, existing attack), `capture_conditions`, `feat_nodes` (Feat Board graph stored
directly in the species). There is no element field.

- **capture_conditions**: non-empty list; every condition must be satisfied (AND). Each
  entry: `type` (`hp_below`, `hp_above`, `has_status`, `no_status`, `survived_turns`,
  `adjacent_enemies_max`, `adjacent_allies_min`, `damaged_by_damage_type`, `used_ability`,
  `alone`), `value`, `description` (bestiary hint). Type-specific values are validated
  (percent 1–99, turns 1–20, counts 0–8, existing attack id, existing status id,
  `physical`/`magical` damage type). `damaged_by_element` is rejected as unknown.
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
    - `passive`: `passive` = existing `kind = passive` Passifs & Statuts id (unique per node);
    - `ability`: `ability` = existing attack id (unique per node);
    - `stat`: `stat` in `STAT_CHOICES` (hp, force, puissance, defense, resistance, esquive,
      precision, ap, mp, readiness_seconds, crit_chance) + `modifier` non-zero −999…999
      (one reward per stat);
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

### `creature` — Créature

Fields: `name`, `description`, `species`, `ai_profile`, `role`
(`wild|trainer|champion|league|ace`), `feat_nodes` (string list of Feat Board node ids of
the species; duplicates/empty/unknown rejected; two form nodes of the same tier rejected),
`mod_hp`, `mod_force`, `mod_puissance`, `mod_defense`, `mod_resistance`, `mod_esquive`,
`mod_precision` (−999…999), `mod_crit_chance` (−100…100), `mod_ap` (−5…5), `mod_mp` (−10…10),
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

- **Passifs & Statuts (7)**: 5 statuses — burn (magical damage tick at turn end), guard,
  rooted (`prevents_move`), phantom (Fantomatique, `guaranteed_evasion`, no effects),
  chilled (readiness gauge slow at turn start) with name keys, automatic FR/EN
  descriptions, turns durations, stacking, tick phases and declarative effects — plus 2
  permanent passives (`kind = passive`, infinite duration, automatic FR/EN descriptions):
  `ember_instinct`
  (on_damage_dealt, target self → MP +1 buff for 1 turn) and `tide_ward` (on_ally_damaged,
  target trigger_target → Force-ratio shield for 1 turn).
- **Attaques (10)**: strike, ember_spit, bubble_jet, mend_aura, time_snare, haste_call,
  bulwark, cinder_lash (cone), root_snare, light_pulse (line) — timed effect lists
  (damage/status/push/heal/gauge/shield/etc.), physical/magical damage, single and multiple
  flat/ratio calculation sources (bubble_jet scales on Puissance + Force), varied range/area shapes and
  automatic FR/EN decimal-multiplier formula descriptions; no application chance and no
  element. Attack precision runs from 10 (`strike`) to 26 (`cinder_lash`): basic attacks
  are dodgeable with a small Esquive investment, advanced ones keep hitting, and
  `light_pulse` has `max_precision: true` (never misses except against Fantomatique).
- **Species (4)**: flameling (root reward + 3 nodes incl. one form → solarion), solarion
  (magical damage capture condition), tidepup (3 feats incl. passive), mosspod (2 feats) with
  Force/Puissance/Défense/Résistance stats, Esquive 10/12/9/4 and Précision 6/8/5/2,
  percent crit chance.
- **AI profiles (4)**: wild_instinct, aggressive_melee, defensive_support, controller
  (deterministic target policies; no `random` choice).
- **Unique creatures (10)**: wild, trainer, champion and ace instances with feat nodes and
  Force/crit modifiers.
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

- `tests/content_test.gd` — **160** assertions: registration/metadata, translation catalogs/locale files/auto-added keys, key-based content, seed counts/validation
  (incl. 7 unified Passifs & Statuts entries), builders/helpers (attack precision stat, max
  precision, phantom guaranteed evasion and deterministic hit rule including strict equality
  and precedence, attack effects/timing normalization with physical/magical types,
  turns/seconds duration units on statuses and timed effects, unified passive builder with
  `kind = passive`, infinite duration, `permanent: true`, legacy cooldown stripping, status
  builder with `duration_unit`, per-effect targets and `before_attack_received`, natural FR/EN
  automatic effect descriptions with decimal-multiplier formulas for every effect type incl.
  flat/ratio sources and custom status labels, description format templates/params and real rendering
  from caster stats for damage/heal/shield, legacy chance/accuracy fields ignored/stripped,
  no random AI target policy, Esquive/Précision stats and buff labels, legacy
  accuracy/scaling/kind migration and visual WIP keys
  ignored/stripped, Feat Board rewards/tier locks/cycles/positions, biome strata/Perlin/
  height/roads/bush prefabs, 5-voxel height sampling), save/reload/hash/zip, negative
  validation per type (incl. passive targets, status schema, status cross-references and
  `damaged_by_damage_type`).
- `tests/creator_test.gd` — **395** assertions: Studio page registration (hub first), hub by
  default, grouped navigation (Accueil / Visuels / Créatures / Combat / Monde, direct buttons
  and menus, active highlight + page title), hub category rows (no subtitles/summaries or
  entry counters) / Ouvrir and Nouveau actions, visible content browser (search filter, empty result, filtered count,
  highlighted selection, validation badges), entry header (name, id, badge, position,
  prev/next, toggle list, new/duplicate/delete, filter reset on create, error banner),
  single full-width form layout without previews/inspector (except species graph workspace),
  collapsible section cards + section nav + toggle-all + compact rows + tooltip hints on
  every non-species page, attack targeting/LoS/area fields (inline LoS checkbox after the
  range-shape combo, paired Portée min/max row, conditional Taille on the Zone d'effet row),
  effects editor add/remove/type/
  timing/value edits with physical/magical type selector, flat/ratio calculation-source add/edit/remove
  (centered larger light-blue `Ajouter une source` primary button after the source list), turns/seconds
  duration unit combo, centered larger light-blue `Ajouter un effet` primary button after the
  effects list and status dropdown, no accuracy/element/visual slot, effect reorder (↑/↓) and duplicate
  with description order refresh, natural FR/EN automatic description live regeneration +
  stored format templates/params (decimal multipliers, no chance) + formula-only display +
  language selector + manual-write refusal, no chance control on status/buff effects,
  attack precision field/default/edit, max precision checkbox, phantom guaranteed-evasion
  flag, Passifs & Statuts page (FR/EN localized names, Type row Passif/Statut with inline
  Durée spin + Tours/Secondes combo, Passif infinite duration/header tag/hidden duration and
  behaviour, Statut turns integers vs seconds decimals, switching round-trips, manual
  descriptions for statuses, automatic descriptions for passives, per-effect target and
  unified timings incl. `before_attack_received`, restriction flags, CRUD), species/creature
  Esquive/Précision stats and
  modifiers, Feat Board graph editor + node-mode inspector
  (name, 4-type combo, tier, conditions, rewards add/type change/remove, form tier locks,
  links/cycle refusal, positions/auto-layout), new species/creature stat fields and capture
  conditions, 9-team encounter composer and CRUD rules, creature feat references, AI rules
  ordering, arena prefab picker + direct prefab document creation, town connections, biome
  strata/Perlin sampling/stairs/slopes/roads and nested wild tables + prefab/bush lists,
  region reference lists, save/close lifecycle.
- `tools/validate.gd` — validates a fresh seeded pack and prints a JSON report (counts,
  prefabs, snapshot types, hash, errors).
- `tools/capture.gd` — captures reproducible Studio page screenshots into a new folder
  (windowed/Xvfb, e.g. `DISPLAY=:99`); options include `--page`, `--item`, `--feat-node`,
  `--reveal`, `--scroll-field`, `--scroll-inspector`, `--search`, `--launcher` and the
  repeatable `--set-field key=value` (applies fields before capture and saves the temp pack).
- `scripts/test.sh` — runs everything plus the addon-generic check and main scene smoke.
