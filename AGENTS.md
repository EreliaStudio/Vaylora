# Vaylora — Agent instructions

Read this file and `README.md` before changing the project. Code, comments, docs and commit
messages are written in **English**; the in-game Studio/creator UI strings and validation
messages are **French** (matching the Godot Voxel Framework Studio conventions).

## Architecture rules

- `addons/voxel_framework/` is the **generic** Godot Voxel Framework addon copied from
  `EreliaStudio/GodotVoxelFramework` (v0.52.2, commit `fcc64fe`). It must stay
  game-agnostic: never import Vaylora files or put Vaylora rules/content inside it.
  `scripts/test.sh` checks this.
- Vaylora is a consumer layer under `game/`:
  - custom content types are registered through `VoxelContentPack.register_content_type()`
    (folders: `abilities/`, `statuses/`, `species/`, `ai_profiles/`,
    `creatures/`, `encounters/`, `arenas/`, `towns/`, `biomes/`, `regions/` in the
    data-only pack at `user://pack`);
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
- **Stats and elements**: no elemental types exist. Creature/species stats are `hp`, `ap`,
  `mp`, `readiness_seconds`, `force` (physical offense), `puissance` (magical offense),
  `defense` (reduces physical damage), `resistance` (reduces magical damage), `esquive`
  (dodge), `precision` (accuracy/counter to dodge) and `crit_chance` stored as a 0–100
  percentage. Species/creature fields carry these stats and modifiers (`mod_force`,
  `mod_puissance`, `mod_defense`, `mod_resistance`, `mod_esquive`, `mod_precision`,
  `mod_crit_chance`, `mod_hp`, `mod_ap`, `mod_mp`, `mod_readiness_seconds`). Every attack
  (`ability`) also carries an integer `precision` (0–999, default 10) and boolean
  `max_precision` (default false, « Précision maximale (ne rate jamais) »). Hit resolution
  is deterministic via `attack_hits(attacker_precision, attack_precision, target_esquive,
  max_precision = false, target_guaranteed_evasion = false)`: a `guaranteed_evasion`
  target dodges every attack (including max precision), a `max_precision` attack otherwise
  always hits, and otherwise the attack hits iff `attacker_precision + attack_precision >
  target_esquive` (strict; equality is dodged). No RNG outside critical hits;
  buffs/debuffs on Esquive/Précision drive dodging and accuracy. Seed keeps species Esquive
  slightly below basic attack totals so a small Esquive investment dodges basic attacks
  while advanced attacks still hit; seeded `light_pulse` is max precision.
- **Translation keys (all displayed text)**: content definitions never store raw FR/EN
  display strings. Every user-facing text is a translation key: Vaylora content uses
  `name_key` / `description_key` for descriptive content and nested keys (`base_form_key`, `trainer_name_key`,
  `intro_title`/`intro_text_key`, `badge_name_key`, feat node / stratum / sub-biome
  `name_key`/`description_key` as applicable); built-in framework top-level `name` values and entity
  `description` are migrated to `content.<type>.<id>.name/.description` keys on install.
  Locale catalogs live in `<pack>/locales/<locale>.json` (`fr.json`, `en.json`, seeded from
  `res://game/locales/`) via generic `VoxelTranslations` (`pack.translations`): keys map to
  translated strings with std::format-style positional placeholders `{0}`, `{1}` (and
  `{{`/`}}` escapes). Every referenced key is auto-added empty to every locale file
  (`ensure_key(s)`, creator key-field commit, `pack.save()` in key mode). The creator only
  edits keys (`translation_key` field type, single « Clé du nom » / « Clé de description »
  inputs; status/passive descriptions are never manual), never translations; new/duplicated entries auto-generate
  `content.<type>.<id>.name/.description` keys. Browser/header/previews/menus/selectors resolve
  translations from the locale files with key fallback (`pack.content_display_name` for
  generic content). Built-in and schema pages auto-key new/duplicated entries in key mode
  (`make_content_display_key`), copy translations on duplicate and label their name field
  « Clé du nom ».
- **Automatic descriptions via catalog**: attacks and passive-kind entries store no
  description text or format templates/params. `VayloraI18n` / `VayloraDefs.render_description(data,
  locale, use_formula, stats, translations, status_labels)` assembles descriptions from
  effects + catalog keys (`effect.damage` = "inflige {0} dégâts {1}", `description.sentence`
  = "{0} : {1}.", `duration.turn*`, `timing.*`, `stat.*`, etc.) with positional parameters;
  `use_formula=true` shows formulas, `use_formula=false` computes values from caster stats.
  Status-kind and passive entries both render their description from effects + catalog
  keys (plus translated restriction flags when present).
- **No application RNG**: `status`, `buff` and `debuff` effects have no `chance` field
  (removed from data/editor/validators/descriptions); they always apply and legacy `chance`
  keys are ignored by validators and stripped by builders. AI target policies expose no
  `random` choice. Critical hits keep `crit_chance` / `crit_allowed`; no other application
  RNG is allowed. `Esquive`/`Précision` stats feed the deterministic hit rule above.
- **Passifs & Statuts (unified content type)** `status` / `statuses/`: passives and statuses
  are the same content with a `kind` (`passive` | `status`) chosen by the **Type** combo after
  the name translation key on the single **Passifs & Statuts** page (no separate `passive` type,
  page or `passives/` folder). `kind = passive` means infinite duration (`duration_unit:
  "infinite"`, `default_duration: 0`), permanent, never dispensable, automatic effect-driven
  descriptions; `kind = status` means temporary duration (`duration_unit` `turns` 1–20 integer
  or `seconds` 0.1–999 decimal) with automatic effect-driven descriptions, stacking, max
  stacks, tick phase and `cleansable`; appearance is an optional icon only (no color). The Type row shows inline `Durée : [value] [Tours/Secondes]` only for
  statuses; `Tours` accepts integers only, `Secondes` accepts decimals. Behaviour fields are
  hidden for passives; appearance and `restrictions` flags (`prevents_move`,
  `prevents_action`, `guaranteed_evasion`) are shared. Unified effects use
  `TRAIT_EFFECT_TIMING_CHOICES` (incl. `on_apply`, `before_attack_received`, turn/damage/
  attack/heal/status/KO/ally/low-HP/capture timings), per-effect `target` (`self` default,
  `trigger_target`, `event_source`, `all_allies`, `all_enemies`) and may be empty; timed
  effects (`status`, `shield`, `buff`, `debuff`) carry their own `duration_unit`
  (`turns`/`seconds`). Validators enforce kind on references: status effects and capture
  `has_status` require `kind = status`; Feat Board passive rewards require `kind = passive`.
  Builders expose `kind`, `permanent`, normalized duration/mechanics/effects/restrictions;
  passives strip legacy `cooldown`. Seeded `phantom` (FR « Fantomatique », EN « Phantom »)
  carries `guaranteed_evasion: true` and no effects; seed holds 7 entries (5 statuses + 2
  passives).
- **Species** capture conditions are all required (AND); `damaged_by_element` is replaced by
  `damaged_by_damage_type` (`physical`/`magical`). The Feat Board lives inside the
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
- **Visual effects — work in progress**: there is currently NO active `visual_effect` content
  type, creator page or visual slot on attacks/passives. The earlier prototype (tint slots then
  flipbook sheets) was removed on purpose while the visual playback approach is designed.
  Legacy `visual_*` keys on attacks/passives and old `visual_effects/` files are ignored by
  validation and stripped by builders; do not re-add them until the visual-effects work is
  resumed deliberately.
- **Automatic descriptions via catalog**: attacks and passive-kind entries never store
  description text, formats or params. `VayloraI18n` renders descriptions from the ordered
  effects + locale catalog keys (`effect.damage` = "inflige {0} dégâts {1}",
  `description.sentence` = "{0} : {1}.", timing/stat/unit/target keys, ...) with positional
  std::format-style placeholders `{0}`, `{1}`. `VayloraDefs.render_description(data, locale,
  use_formula = true, stats = {}, translations = null, status_labels = {})` handles
  ability/passive (formula mode shows `(30 + 1 × Puissance)`, real mode computes
  `round(Σ flat + Σ(ratio × stat))`) for ability/passive/status entries; other content types
  resolve their `description_key`. `format_description`
  formats a catalog key with args. The auto-description card has a `Langue` selector
  (Français / English) and refreshes live from the effects. Status-kind entries resolve their
  automatic description. There is no per-effect accuracy field; legacy `accuracy` fields
  are ignored by validators and stripped by builders/descriptions. Attack hit/dodge uses the
  deterministic `precision`/`esquive` rule (no RNG).
- **Creator navigation & ergonomics**: the Studio opens on the **Accueil** hub
  (`VayloraHubPage`: compact category cards Visuels/Créatures/Combat/Monde with validation
  warnings, Ouvrir and Nouveau buttons; built-in 3D resources are standard rows too; no entry
  counters or category total badges; validation errors above the grid when invalid). No descriptive/subtitle/summary copy in the creator UI: it is a private tool for
  the author — keep labels, controls and tooltips only (no visible onboarding paragraphs). Page specs declare nav groups (`group`,
  `group_title`, `group_order`): Accueil (0), Visuels (40, framework built-ins + Entités),
  Créatures (50), Combat (60), Monde (70). The generic creator header renders single-page
  groups as direct buttons and multi-page groups as radio menus with the active page title
  (never a truncated tab strip). Every Vaylora content page has a visible, collapsible
  **Contenus** panel (search by name/id, sorted rows with valid ✓ / warning ⚠ badge) and an
  **entry header** (name, ID, validation badge, position, prev/next, new/duplicate/delete,
  list toggle) plus an error banner for invalid entries; the old document-bar popup is not
  used on Vaylora pages. New/duplicate clear the search filter. Non-species pages keep one
  full-width form made of collapsible section cards with a sticky section shortcut bar +
  « Tout replier », compact label-left rows, full-width cards for nested editors and
  tooltip-only field hints (`?`); **Espèces** keeps the Feat Board graph workspace and right
  inspector node mode. Keep new pages/fields consistent with this layout.
- **Attacks** (`ability`) are presented as **Attaques**: targeting fields `target_type`,
  `range_shape` (single/line/diagonal/circle/cone/cross), `range_min/max`, `line_of_sight`,
  `area_shape` (none/circle/line/diagonal/cone/cross) + `area_radius`, AP/cooldown, and an
  ordered `effects` list. There is no element field. **Passifs & Statuts** entries are lists
  of `timing + target + effect` pairs (no passive cooldown; legacy `cooldown` is ignored and
  stripped). Every effect carries `timing` from
  `EFFECT_TIMING_CHOICES` (turn start/end, spend AP/MP, attack cast/received, cast/hit,
  damage dealt/taken, heal, status, enemy KO, ally damaged, low HP, capture ready) and a type
  (`damage`, `heal`, `status`, `remove_status`, `gauge`, `shield`, `buff`, `debuff`, `push`,
  `pull`, `swap`) with explicit action labels shared by attacks and Passifs & Statuts
  (Infliger des dégâts, Appliquer un soin, Appliquer/Retirer un statut, Don/Malus de
  statistique, etc.). Damage/heal/shield use a calculation source list `sources`:
  `{type: "flat", value}` (integer 1–9999) and `{type: "ratio", value, stat}` (decimal
  coefficient 0–999 on `force|puissance`), max 8; legacy `power`/`ratios` (percent) are
  migrated on read and stripped by builders; formula = Σ flat + Σ(ratio × stat). Damage has
  `damage_type` `physical|magical`, `crit_allowed` and `hits` 1–10. Status/remove-status
  effects reference existing status-kind ids and carry a duration/unit. Buff/debuff `stat` and Feat stat rewards use `STAT_CHOICES` (hp, force,
  puissance, defense, resistance, esquive, precision, ap, mp, readiness_seconds,
  crit_chance). Passifs & Statuts effects
  also carry `target` (`self` default, `trigger_target`, `event_source`, `all_allies`,
  `all_enemies`), validated and normalized by builders, and descriptions mention non-self
  targets. Effects editor supports ↑/↓ reorder and duplicate (order is significant); the
  `Ajouter une source` and `Ajouter un effet` primary buttons are centered, larger and
  placed after their lists; the source list has no Ratios label, each row starts with a
  Flat/Ratio type combo and ratio rows show a decimal value spin then the stat combo. Feat Board passive rewards must reference an existing `kind = passive` definition.
  Legacy single-kind
  ability fields (and legacy `scaling_stat`/`attack` stats in old data) migrate automatically
  in validators/builders.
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
  (import, 160 content assertions, 395 creator assertions, starter validation, main smoke,
  addon generic check). Update tests and docs when behavior changes.
- Screenshots go in a **new versioned folder** under `docs/screenshots/` (e.g.
  `vaylora_creator_v12/`) and are never overwritten; use `tools/capture.gd` (options include
  `--page`, `--item`, `--search`, `--feat-node`, `--reveal`, `--scroll-field`,
  `--scroll-inspector`, `--launcher`, repeatable `--set-field key=value`).
- Commit messages in English; push to `origin/main` on `EreliaStudio/Vaylora`.
- If the generic addon must change, make the change in `GodotVoxelFramework` first (tests,
  docs/changelog/version, commit/push there), then copy the updated addon into Vaylora.
