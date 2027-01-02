# Vaylora — Agent instructions

Read this file and `README.md` before changing the project. Code, comments, docs and commit
messages are written in **English**; the in-game Studio/creator UI strings and validation
messages are **French** (matching the Godot Voxel Framework Studio conventions).

## Architecture rules

- `addons/voxel_framework/` is the **generic** Godot Voxel Framework addon copied from
  `EreliaStudio/GodotVoxelFramework` (v0.51.0, commit `7bad3cf`). It must stay
  game-agnostic: never import Vaylora files or put Vaylora rules/content inside it.
  `scripts/test.sh` checks this.
- Vaylora is a consumer layer under `game/`:
  - custom content types are registered through `VoxelContentPack.register_content_type()`
    (folders: `abilities/`, `passives/`, `statuses/`, `species/`, `ai_profiles/`,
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
- **No application RNG**: `status`, `buff` and `debuff` effects have no `chance` field
  (removed from data/editor/validators/descriptions); they always apply and legacy `chance`
  keys are ignored by validators and stripped by builders. AI target policies expose no
  `random` choice. Critical hits keep `crit_chance` / `crit_allowed`; no other application
  RNG is allowed. `Esquive`/`Précision` stats feed the deterministic hit rule above.
- **Statuses vs passives**: statuses (`status` / `statuses/`) are temporary and
  dispellable (`cleansable`); passives (`passive` / `passives/`) are **permanent** (always
  active in every combat, cannot be removed except special cases, no cooldown/duration on
  the passive itself; builders expose `permanent: true` and strip legacy `cooldown`; the
  Passifs header shows a `Permanent` tag). A passive's triggered effects keep their own
  duration when timed.
- **Statuses** (`status` / `statuses/`) are editable temporary content: `names`/`descriptions`
  `{fr, en}`, `duration_unit` `turns` (default) or `seconds`, `default_duration` (integer
  1–20 turns or number 0.1–999 seconds), `stacking` refresh/stack/independent, `max_stacks`
  1–10, `tick_phase` turn_start/turn_end, `cleansable`, optional color/icon, declarative
  `effects` (status timings `STATUS_EFFECT_TIMING_CHOICES` incl. `on_apply` and
  `before_attack_received`) and `restrictions` flags (`prevents_move`, `prevents_action`,
  `guaranteed_evasion`). Timed effects (`status`, `shield`, `buff`, `debuff`) carry their own
  `duration_unit` (`turns`/`seconds`). Seeded `phantom` (FR « Fantomatique », EN « Phantom »)
  carries `guaranteed_evasion: true` and no effects; status effects and capture `has_status`
  conditions require existing status ids.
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
- **Automatic descriptions + languages**: attack and passive `description` is never
  hand-authored. `VayloraI18n` / `VayloraDefs.description_data` build localized format
  templates (`description_formats: {fr, en}` with `{key}` placeholders) plus value
  descriptors (`description_params`): `scaled` params keep `base`/`ratios`/`damage_type` +
  localized formula text, `fixed` params keep raw value + localized text. Formula-rendered
  `description` / `descriptions: {fr, en}` are kept in sync and are what the creator displays
  (creator shows formulas only; no caster selector). `VayloraDefs.render_description(data,
  locale, use_formula = false, stats)` computes real values (`base + Σ(ratio × stat)`) from
  caster stats for the future runtime; `format_description` is the primitive. Stored manual
  descriptions are ignored. The auto-description card has a `Langue` selector (Français /
  English) and refreshes live from the effects. Scaled formulas display decimal multipliers
  (`(30 + 1 × Puissance)`, `(24 + 0,8 × Puissance + 0,3 × Force)`; locale decimal comma/dot)
  instead of percentages. There is no per-effect accuracy field; legacy `accuracy` fields
  are ignored by validators and stripped by builders/descriptions. Attack hit/dodge uses
  the deterministic `precision`/`esquive` rule (no RNG).
- **Creator navigation & ergonomics**: the Studio opens on the **Accueil** hub
  (`VayloraHubPage`: compact category cards Combat/Créatures/Monde/Visuels with entry counts,
  validation warnings, Ouvrir and `+` new buttons; validation errors above the grid when
  invalid). No descriptive/subtitle/summary copy in the creator UI: it is a private tool for
  the author — keep labels, controls and tooltips only (no visible onboarding paragraphs). Page specs declare nav groups (`group`,
  `group_title`, `group_order`): Accueil (0), Combat (10), Créatures (20), Monde (30),
  Visuels (40, framework built-ins + Entités). The generic creator header renders single-page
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
  ordered `effects` list. There is no element field. **Passives** (`passive`) are permanent
  and a list of `timing + target + effect` pairs (no cooldown; legacy `cooldown` is ignored
  and stripped). Every effect carries `timing` from
  `EFFECT_TIMING_CHOICES` (turn start/end, spend AP/MP, attack cast/received, cast/hit,
  damage dealt/taken, heal, status, enemy KO, ally damaged, low HP, capture ready) and a type
  (`damage`, `heal`, `status`, `gauge`, `shield`, `buff`, `debuff`, `push`, `pull`, `swap`,
  `cleanse`) with type-specific values. Damage/heal/shield use `power` (base) plus
  `ratios` (`[{stat: force|puissance, ratio: 0..999 %}]`); damage has `damage_type`
  `physical|magical`, `crit_allowed` and `hits` 1–10. Status effects reference existing
  `status` ids. Buff/debuff `stat` and Feat stat rewards use `STAT_CHOICES` (hp, force,
  puissance, defense, resistance, esquive, precision, ap, mp, readiness_seconds,
  crit_chance). Passive effects
  also carry `target` (`self` default, `trigger_target`, `event_source`, `all_allies`,
  `all_enemies`), validated and normalized by builders, and descriptions mention non-self
  targets. Effects editor supports ↑/↓ reorder and duplicate (order is significant). Feat
  Board passive rewards must reference an existing `passive` definition. Legacy single-kind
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
  (import, 158 content assertions, 377 creator assertions, starter validation, main smoke,
  addon generic check). Update tests and docs when behavior changes.
- Screenshots go in a **new versioned folder** under `docs/screenshots/` (e.g.
  `vaylora_creator_v12/`) and are never overwritten; use `tools/capture.gd` (options include
  `--page`, `--item`, `--search`, `--feat-node`, `--reveal`, `--scroll-field`,
  `--scroll-inspector`, `--launcher`).
- Commit messages in English; push to `origin/main` on `EreliaStudio/Vaylora`.
- If the generic addon must change, make the change in `GodotVoxelFramework` first (tests,
  docs/changelog/version, commit/push there), then copy the updated addon into Vaylora.
