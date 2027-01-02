# Vaylora

**v0.11.9 — content creator foundation.** Vaylora is a single-player creature-collection tactical
RPG built on [Godot Voxel Framework](https://github.com/EreliaStudio/GodotVoxelFramework)
(addon v0.52.10). The repository contains the Godot 4.8 project, the generic framework addon
under `addons/voxel_framework/`, and the Vaylora game/content-creator layer under `game/`.

The framework addon stays strictly generic: it never imports Vaylora files. Every Vaylora
content type is registered through `VoxelContentPack.register_content_type()` and every
creator page through `VoxelStudio.register_content_page()`. Content is data-only (JSON files
in a pack + Studio prefab JSON), editable live in the embedded Voxel Studio and persisted
with the regular pack save/hash/zip flow.

The approved design reference is the Vaylora GDD (finite procedural world of interconnected
regions, tile exploration, tactical battles on existing world tiles, readiness/AP/MP,
Feat Boards without XP, tactical capture conditions, no inventory, 8 champions + League).
This first milestone delivers the **authoring layer** so the game content can be created;
the gameplay runtime (region generation, tile exploration, combat loop, saves) comes next.

## Quick start

```bash
# Run the content creator (Godot 4.8; opens the Voxel Studio directly, F7 toggles it)
/home/ubuntu/godot-bin/Godot_v4.8-stable_linux.x86_64 --path .

# Full headless validation (import, 551 assertions, starter pack validation, main smoke)
GODOT=/home/ubuntu/godot-bin/Godot_v4.8-stable_linux.x86_64 ./scripts/test.sh
```

On first run the pack at `user://pack` is seeded from `starter_pack/` (framework sample
shapes/voxels/models/animations) and from `game/content/vaylora_seed.gd` (Vaylora starter
content). Bundled prefabs from `game/seed_prefabs/` are copied to `user://prefabs/` when
missing. Saving in the Studio writes the pack and emits `pack_saved`; the launcher and
future game runtime reload the snapshot from it.

## What can be authored

All Vaylora content lives in custom folders of the data-only pack (`user://pack/`).

**Home hub and grouped navigation.** The Studio opens on the **Accueil** hub
(`VayloraHubPage`): compact category cards (**Visuels**, **Créatures**, **Combat**, **Monde**)
listing every page with its validation warning and **Ouvrir** / **Nouveau** (new entry)
buttons; no entry counters and no descriptive copy (private authoring tool). When the pack is
invalid its validation errors are listed above the grid. The creator header uses a compact
grouped navigation bar instead of a truncated tab strip: **Accueil**, **Visuels ▾**,
**Créatures ▾**, **Combat ▾**, **Monde ▾** (direct button for single-page groups, popup menu
for multi-page groups) with the active page title shown next to it unless it duplicates the
active group title. Combat groups Attaques and Passifs & Statuts; Créatures groups Espèce,
Créature and IA. The studio title/subtitle are configurable via project settings
(`vaylora/studio_title`, `vaylora/studio_subtitle`).

**Entry header and Ouvrir menu.** Each content page shows an **entry header** above the
workspace (folder-icon **Ouvrir** menu listing all entries with the selected one checked,
display name, id, validation badge, position, previous/next, new/duplicate/delete icons) and
an error banner when the selected entry is invalid; there is no left content panel (like the
built-in Voxel/Model pages). Non-species Vaylora pages share the same ergonomic
single-view form: a compact section bar with shortcuts (**Général**, **Portée et zone**,
**Effets**, **Description**…), collapsible section cards, label-left compact rows and
tooltip-only field hints (`?`), keeping the controls dense and scannable like the Modèle /
Forme inspectors. **Espèces** keeps its Feat Board graph workspace and right inspector node
mode.

| Page (Studio tab) | Content type / folder | What it defines |
| --- | --- | --- |
| **Attaques** | `ability` / `abilities/` | Attack design (name stored as a translation key `name_key`): target type, **Précision** stat (0–999, default 10), **Précision maximale (ne rate jamais)** checkbox (`max_precision`, ignores Esquive), **range shape** (single/line/diagonal/circle/cone/cross) with the **LoS required** checkbox at the end of the same row, **range min/max on one `Portée : [min] - [max]` row**, **area shape** (none/circle/line/diagonal/cone/cross) with a conditional **Taille** spin box on the same row (hidden when Aucune), AP cost, cooldown and an ordered **effects list** (each effect has a **timing** + type + values). Effect types use the same explicit action-labelled list for attacks and Passifs & Statuts: **Infliger des dégâts**, **Appliquer un soin**, **Appliquer un statut**, **Retirer un statut**, **Modifier la jauge de readiness**, **Donner un bouclier**, **Don de statistique**, **Malus de statistique**, **Repousser la cible**, **Attirer la cible**, **Échanger les positions**. Damage/heal/shield use a calculation source list (`sources`: `{type: "flat", value}` and `{type: "ratio", value, stat}` decimal coefficient on Force/Puissance, add button `Ajouter une source` after the rows; legacy `power`/`ratios` migrate automatically); damage offers `Physique`/`Magique`, crit allowed and hits. Status/remove-status effects pick a status-kind entry + duration in turns or seconds (no application chance); gauge readiness (seconds/percent); buff/debuff (stat among HP/Force/Puissance/Défense/Résistance/Esquive/Précision/AP/MP/readiness/crit chance, modifier, duration); push/pull; swap. No elements. Effects can be reordered (↑/↓) or duplicated; order drives resolution and description. There is no per-effect accuracy field (legacy `accuracy` and `chance` keys are ignored/stripped); statuses/buffs always apply and the `random` AI target policy is removed — only critical hits remain random. Hit resolution is deterministic: a target under a `guaranteed_evasion` (Fantomatique) status dodges every attack (even `max_precision`), a `max_precision` attack otherwise always hits, and otherwise `creature precision + attack precision > target esquive` (strict `>`, equality is dodged); `Esquive`/`Précision` stats and buffs/debuffs drive dodging and accuracy. The description is never stored as text: it is assembled from effects + translation keys from `locales/fr.json`/`en.json` with std::format-style positional parameters (e.g. `inflige {0} dégâts {1}`); the creator shows the formula rendering with decimal multipliers (e.g. `(30 + 1 × Puissance)`) and a FR/EN language selector on the read-only auto description card (runtime passes real caster stats). Everything is edited in one full-width form (spinboxes, combo boxes, lists), with no preview or side inspector. |
| **Passifs & Statuts** | `status` / `statuses/` | Unified **Passif / Statut** content. Single translation key `name_key` and the **Type** row after the name key: combo `Passif` / `Statut`; choosing `Statut` shows **Durée : [value] [Tours/Secondes]** on the same row (`Tours`: integer 1–20; `Secondes`: decimal 0.1–999; switching unit converts/rounds the value). Choosing `Passif` hides duration and stores infinite duration (`duration_unit: "infinite"`, `default_duration: 0`, permanent, never dispensable). Header tag shows `Passif` or `Statut`. Both **Statuts** and **Passifs** use the automatic effect-driven description built from catalog keys (no manual description); statuses add stacking (`refresh`/`stack`/`independent`), max stacks (1–10), tick phase (`turn_start`/`turn_end`) and `cleansable`, hidden for passives. Shared: optional icon only (no color picker), declarative ordered `effects` (timing from the unified list incl. `on_apply`, `before_attack_received`, turn/damage/attack/heal/status/KO/ally/low-HP/capture timings, per-effect target `self` default / `trigger_target` / `event_source` / `all_allies` / `all_enemies`; timed effects carry `duration_unit` turns/seconds) and restriction flags (`prevents_move`, `prevents_action`, `guaranteed_evasion` = esquive toutes les attaques, e.g. `phantom` / Fantomatique). Status effects and capture `has_status` reference status-kind entries; Feat Board passive rewards reference passive-kind entries. |
| **Espèces** | `species` / `species/` | Species identity (translation keys: `name_key`, `description_key`, `base_form_key`, feat node `name_key`/`description_key`), base stats (HP/AP/MP/readiness seconds/**Force**/**Puissance**/**Défense**/**Résistance**/**Esquive**/**Précision**/crit chance 0–100 %), visual entity + tint, base attack, **capture conditions** (all listed conditions must hold; `damaged_by_damage_type` replaces the removed element condition), and the full **Feat Board embedded directly in the species** (acyclic Path-of-Exile-style graph with clickable/draggable nodes, prerequisite links, cycle checks, radial auto-layout/manual positions). Selecting a node switches the right inspector to **node mode**: name text input, **4-type combo** (Passif / Capacité / Statistique / Nouvelle forme, cosmetic graph display type), form **tier** (unlocking a form tier locks all form nodes with tier ≤), prerequisite rows, **unlock conditions** and a **rewards list** (multiple rewards per node: passive ref, attack, stat + modifier one per stat, or new form species). |
| **Créatures** | `creature` / `creatures/` | One **unique creature individual** (display name/description are translation keys), species, AI profile, unlocked Feat Board node ids, stat modifiers (HP/Force/Puissance/Défense/Résistance/Esquive/Précision/crit chance/AP/MP/readiness), visual scale and tint, combat role (wild/trainer/champion/league/ace). Encounter teams reference these unique creatures. |
| **IA** | `ai_profile` / `ai_profiles/` | Reusable tactical AI profile (key-based name/description): archetype (aggressive/defensive/support/controller/opportunist/scripted), target policy, movement policy, preferred range, AP/MP reserves, aggression/caution, focus fire, terrain use, end-turn adjacency, readiness behavior, capture behavior, flee HP %, fallback action, and prioritized ability rules (ability, priority, condition, threshold). |
| **Combats** | `encounter` / `encounters/` | Wild battle, trainer, arena champion, League elite or League champion (name/description/trainer name/intro text are translation keys). Works for every kind with the same **9-team composer** (up to 6 unique creatures per team, statuses shown per team). Optional trainer name/title, arena/town references, badge id, intro text, flee flag. |
| **Arènes** | `arena` / `arenas/` | Arena badge id and badge-name key, town, biome, champion encounter, theme color, music, order, **required interior prefab** (the arena building interior is a Studio prefab; picker + `+` button to create a new prefab document + refresh) + entry marker, optional exterior prefab. |
| **Villes** | `town` / `towns/` | Town (key-based name/description) biome, arena, optional town prefab + spawn marker, heal and reserve services, theme color, music, order, route connections to other towns. |
| **Biomes** | `biome` / `biomes/` | Key-based names/descriptions (biome, strata, sub-biomes); climate (temperature, humidity, weather, surface voxel, grass tint, tree density), **ordered geological strata** (name, voxel, thickness; `0` = infinite last layer), **Perlin height layers** (seed offset, frequency, octaves, persistence, lacunarity, weight, offset), base height, number of height tiers and **`height_step` (5 voxels/tier by default → heights 8 / 13 / 18 / 23)**, **stairs and slope voxel palettes** for level transitions, **road width + weighted road blocks**, and **sub-biomes**. Each sub-biome has id/name, weight, badge range, encounter rate, optional surface override, its own **wild encounter table** (wild encounters only, weight, badges, time, weather) and a **prefab list** (prefab, placement weight, `has_wild_bushes`, `bush_marker`, `bush_wild_encounters` restricted to wild encounters; the prefab must contain the bush marker). |
| **Régions** | `region` / `regions/` | Finite region: start town, seed, order, towns, biomes, arenas and neighboring regions. |

The framework's generic **Entités** page is also installed (`VoxelVisualKit`) so species can
reference visual entities (model + scale + free animation key dictionary).

**Visual effects — work in progress.** The visual-effect content type/page and the visual
slots on attacks/passives are temporarily removed while the visual playback approach (flipbook
sprites, slots, runtime) is designed. Legacy `visual_*` keys in old packs are ignored by
validators and stripped by builders; nothing in the active creator depends on them yet.

### The 9 teams

Every encounter (wild, trainer, champion, League) has exactly 9 team tiers:

| Team | Tier | Usage |
| --- | --- | --- |
| 1 | 0 badge | Base team |
| 2…8 | 1…7 badges | Badge-scaled configurations |
| 9 | 8 badges and more | 8th configuration + post-8-badge / League / rematch tier |

- Champion and League encounters require all 9 teams to be non-empty (`can_flee = false`).
- Wild encounters and trainers require team 1; empty higher tiers fall back to the nearest
  lower authored tier at runtime (`VayloraDefs.team_for_badges`).
- A team holds up to 6 unique creatures; the same species can appear several times through
  distinct unique creature entries, but the same unique creature id cannot be duplicated in
  one team.
- Per-team UI actions: add/remove creature, clear team, copy team 1, copy team 1 to all 9,
  clear all teams.

### Arena interior prefab

1. In **Arènes**, click the `+` button next to **Prefab intérieur du bâtiment** to open a
   new blank Prefab document (or create/open one manually in the Studio), build the arena
   interior blocks and add tagged markers (`entry`, `spawn`, `champion`, `exit`…), then save
   it (JSON in `user://prefabs/`). The interior prefab is mandatory.
2. Back in **Arènes**, pick the saved prefab in **Prefab intérieur du bâtiment** (the refresh
   button re-lists prefabs without leaving the page) and set the entry marker tag (default
   `entry`). Validation rejects an arena without an existing interior prefab.
3. Validation reports missing prefabs and marker tags directly in the form badge and validation list.

### Starter content

A fresh pack is seeded with translation catalogs `locales/fr.json` and `locales/en.json` (282 keys seeded from `game/locales/`; keys for new content are auto-added empty), 10 attacks (multi-effect lists with timings, physical/magical damage and flat/ratio calculation sources, varied range/area shapes; automatic FR/EN descriptions), 7 editable Passifs & Statuts entries (2 permanent passives `ember_instinct`/`tide_ward` with infinite duration and automatic catalog-driven descriptions, plus 5 temporary statuses `burn`, `guard`, `rooted`, `phantom` (Fantomatique, guaranteed evasion) and `chilled` with name keys, declarative effects and restriction flags; automatic descriptions from effects/restrictions), 4 species with Force/Puissance/Défense/Résistance stats and Feat Board graphs (nodes with rewards, including one new form), 4 AI profiles, 10 unique creatures, 7 encounters (3 wild, 1 trainer, 1 champion,
1 League elite, 1 League champion — all 9-team ready where required), 1 arena, 1 town,
2 biomes with 4 sub-biomes (geological strata, Perlin height layers, 5-voxel tiers,
stairs/slopes, weighted road blocks, wild tables and wild-bush prefab lists), 1 region,
3 visual entities and 3 prefab templates (`arena_ember_hall_interior`,
`town_hearthvale_square`, `wild_bush_thicket` with `bush` markers).

## Runtime helpers

`VayloraContent` / `VayloraDefs` expose the data to future gameplay code:

- `pack.build_content(type, id)` and `snapshot["custom"][type][id]` return normalized runtime
  dictionaries (attack builder normalizes timing + effects pairs, flat/ratio `sources`,
  `physical`/`magical` damage types and timed-effect `duration_unit`, exposes `name_key`
  and no localized text; the unified `status` builder normalizes `kind`
  (`passive`/`status`), `permanent`, `name_key`, `duration_unit` (`infinite` for passives
  or `turns`/`seconds`), `default_duration`, mechanics (passives are never cleansable),
  per-effect targets/duration units and restrictions; descriptions render via
  `VayloraDefs.render_description(..., pack.translations)`; species builder exposes
  `base_stats` with Force/Puissance/
  Défense/Résistance/Esquive/Précision and percent crit chance; creature builder merges species stats +
  modifiers + unlocked feat rewards (multiple stat/ability/passive/form rewards) and exposes
  passives/forms; encounter builder exposes per-badge resolved teams;
  arena builder embeds prefab summary/bounds/markers; biome builder aggregates sub-biome wild
  weights).
- `VayloraContent.locked_form_node_ids(nodes, unlocked_node_ids)` applies the form tier rule
  (unlocking a form node locks every other form node with tier ≤ its tier).
- `VoxelTranslations` / `pack.translations` — locale catalogs under `<pack>/locales/*.json`
  (`fr.json`, `en.json`), `ensure_key(s)` auto-add, `resolve`, `format_key` with positional
  std::format-style `{0}`, `{1}` placeholders, `seed_from_dir`. Vaylora helpers:
  `VayloraTranslations.translate(pack, key, locale, args)`, `display(pack, data, ...)`,
  `VayloraDefs.render_description(data, locale, use_formula, stats, translations,
  status_labels)` (automatic descriptions from effects + catalog for attacks, passives and
  statuses, including translated restriction flags; other content types resolve their
  `description_key`).
- `VayloraDefs.attack_hits(attacker_precision, attack_precision, target_esquive, max_precision = false, target_guaranteed_evasion = false)` — deterministic
  hit rule: guaranteed evasion dodges everything, otherwise `max_precision` always hits,
  otherwise `creature precision + attack precision > target esquive` (strict; equality is
  dodged; no RNG outside critical hits). Seeded `light_pulse` has `max_precision: true`.
- `VayloraDefs.team_for_badges(encounter, badges)` resolves the team for 0…8+ badges.
- `VayloraContent.wild_entries_for(biome, badges, time, weather)` filters sub-biome wild
  encounter entries; `bush_prefabs_for(sub_biome, badges)` exposes wild-bush prefabs and
  their filtered bush encounters.
- `VayloraContent.sample_biome_level()` / `sample_biome_height()` / `sample_biome_level_grid()`
  sample the Perlin layers into discrete tiers (`base_height + level × height_step`);
  `biome_level_heights()` returns the tier Y values and `choose_level_transition()` picks a
  stairs or slope voxel with the rise in voxels for a level edge.
- `VayloraDefs.describe_effect(effect, locale, status_labels)` / `describe_effects(effects,
  fallback_timing, locale, status_labels)` and `localized_descriptions(effects,
  fallback_timing, status_labels)` delegate to `VayloraI18n`: natural French/English
  descriptions grouped by application timing (proper agreement, pluralization, localized
  stat/damage labels, Force/Puissance ratio sources, decimal comma in French, authored FR/EN status
  names). `VayloraDefs.localized_status_labels(pack)` builds the status label map. Attack,
  passive and status entries store no description text; descriptions render from effects +
  locale catalog keys (`VayloraDefs.render_description`) and ignore legacy manual
  descriptions. The auto-description card shows the formula text (decimal multipliers like
  `(30 + 1 × Puissance)`, no application chance) with a `Langue` selector (Français /
  English). `VayloraDefs.description_data(effects, fallback_timing, status_labels)` returns
  localized descriptions; `VayloraDefs.format_description(template_key, locale, args,
  translations)` formats catalog keys; `VayloraDefs.render_description(data, locale,
  use_formula, stats, translations, status_labels)` computes real values
  (`Σ flat + Σ(ratio × stat)`) for the future runtime.
- `VayloraDefs.prefab_dir` (default `user://prefabs`) is the prefab directory used by
  validation and prefab pickers; override it in tests/tools.

## Creator architecture & extending

```text
addons/voxel_framework/      generic framework addon (copied from GVF v0.52.1, never game-specific)
game/
  main.gd / main.tscn        content creator entry point + launcher (F7 toggles Studio)
  locales/                   seed locale catalogs fr.json / en.json (translation keys -> strings)
  content/
    vaylora_defs.gd          type ids, option choices, team/prefab helpers
    vaylora_validators.gd    cross-reference validators for all ten types (incl. timing/effects/sources/passives & statuses)
    vaylora_builders.gd      runtime builders for snapshot/custom content
    vaylora_seed.gd          starter content seed
    vaylora_content.gd       install()/ensure_types()/schemas + runtime helpers
  creator/
    vaylora_hub_page.gd      Accueil hub: category cards, entry counts, Ouvrir/+ actions, validation
    vaylora_form_page.gd     VoxelCreatorSchemaPage extension: entry header + Ouvrir menu,
                             nested lists, reference lists, string lists, localized/flags fields,
                             9-team composer, prefab picker and Feat Board graph field
    vaylora_feat_board_graph.gd  interactive PoE-style Feat Board tree (nodes, links, drag, auto-layout)
    vaylora_previews.gd      species Feat Board center workspace (only remaining center pane)
    vaylora_pages.gd         page descriptors/fields for the ten pages (incl. nav group metadata)
    vaylora_translations.gd  Vaylora translation layer (seed locales, key auto-add, built-in name migration)
    vaylora_creator.gd       installs the home hub + all pages + visual entity page, open_home()
  seed_prefabs/              bundled arena/town prefab JSON copied to user://prefabs
starter_pack/                framework sample assets + Vaylora starter pack manifest
tests/                       content_test.gd (160), creator_test.gd (393)
tools/                       validate.gd, capture.gd
scripts/test.sh              full headless validation
docs/                        screenshots + CONTENT_CREATOR.md field reference
```

To add a new Vaylora content type: declare its id/folder/labels in `vaylora_defs.gd`, add a
validator in `vaylora_validators.gd` and optional builder in `vaylora_builders.gd`, register
its schema in `VayloraContent.content_schemas()`, add its page fields in
`vaylora_pages.gd` (full-width form by default), and seed example data if useful. No addon
change is required. See [docs/CONTENT_CREATOR.md](docs/CONTENT_CREATOR.md) for the complete field
and validation reference.

## Screenshots

Fresh captures are stored in `docs/screenshots/vaylora_creator_v12/` (never overwritten; older `v02/`–`v11/` are kept as previous milestones); the Attaques inline-layout update captures are in `docs/screenshots/vaylora_creator_v13/` (`10_attaques_haut.png` shows the LoS checkbox, paired Portée row and conditional Taille with Cercle; `10b_attaques_effets.png` shows the effects editor); the latest Attaques captures are in `docs/screenshots/vaylora_creator_v14/` (`10_attaques_precision_portee_zone.png` shows Précision 16 with Portée 0–3 and Zone d'effet Cercle/Taille 1 on Souffle réparateur, `10b_attaques_precision_max.png` shows Précision 22 + Précision maximale checked on Impulsion lumineuse, `10c_attaques_effets_description.png` shows the effects editor without chance and the formula-only auto description); the first Passifs review captures are in `docs/screenshots/vaylora_creator_v15/` (`14_passifs_haut.png`, `14b_passifs_effets_description.png`, `14c_passifs_cible.png`); the permanent-passive, status-duration and effects-editor updates are in `docs/screenshots/vaylora_creator_v16/` (`10_attaques_ajouter_effet_ratios.png` shows the light-blue `+ Ratio` and `Ajouter un effet` buttons after their lists plus the effect duration unit combo; `14_passifs_permanent_sans_cooldown.png` shows the Permanent header tag, no cooldown and the effect duration unit combo; `15_statuts_duree_tours_secondes.png` shows the turns/seconds duration unit and default duration on a status); the unified Passifs & Statuts and button updates are in `docs/screenshots/vaylora_creator_v17/` (`14_passif_type_infini.png` shows the Type row with Passif selected and no duration, `15_statut_type_duree.png` shows Statut with inline `Durée : [2] [Tours]`, `15b_statut_duree_secondes.png` shows `Durée : [12.5] [Secondes]`, `10_attaques_boutons_centres.png` shows the centered larger `+ Ratio` and `Ajouter un effet` buttons); the « Ajouter un ratio » label update is captured in `docs/screenshots/vaylora_creator_v18/10_attaques_boutons_centres.png`; the translation-key model captures are in `docs/screenshots/vaylora_creator_v19/` (`10_attaques_cle_traduction.png` shows the single « Clé du nom » input on an attack, `14_passif_cle_traduction.png` and `15_statuts_cles_traduction.png` show single name/description keys on Passifs & Statuts, `20_voxel_cle_traduction.png` shows a built-in voxel storing `content.voxel.stone.name`); the screen-by-screen review captures are in `docs/screenshots/vaylora_creator_v20/` (`01_launcher_fr.png` shows the French launcher title, `30_creatures_refs_resolues.png` shows resolved top-level references, `80_biomes_entetes_resolues.png` shows resolved list headers and the compact Biomes nav bar, `93_partie_ancrages_fr.png` shows the French « Ajouter un ancrage » labels, `95_entites_apercu_resolu.png` shows the resolved entity preview and selectors, `96_voxel_selecteurs_resolus.png` shows resolved shape/material selectors); the hub row action label update is captured in `docs/screenshots/vaylora_creator_v21/00_accueil_nouveau.png` (the « Nouveau » buttons replace the bare « + » symbols); the effect calculation-source, explicit effect-list, automatic status-description and icon-only appearance updates are captured in `docs/screenshots/vaylora_creator_v22/` (`10_attaques_sources.png`, `10b_attaques_sources_multiples.png`, `11_passif_apparence_icone.png`, `11b_passif_effets_don_statistique.png`, `12_statut_description_auto.png`, `12b_statut_effets_sources.png`, `12c_phantom_description_auto.png`); the species role/rarity removal is captured in `docs/screenshots/vaylora_creator_v23/20_especes_sans_role_rarete.png`; the Accueil hub review fixes (configurable header, Nouveau prefab, standard built-in rows, Espèce/Créature vocabulary and Visuels-first order) are captured in `docs/screenshots/vaylora_creator_v26/00_accueil.png`, the counter-free hub in `docs/screenshots/vaylora_creator_v28/00_accueil.png`, the cleaned Voxel inspector (no helper paragraphs or tile span, row-based tags, dynamic light) in `docs/screenshots/vaylora_creator_v32/` (`01_voxel_haut.png`, `01b_voxel_bas_tags.png`, `01c_voxel_lumiere.png`), the always-editable positive-only animation fields in `docs/screenshots/vaylora_creator_v33/` (`01_voxel_animation.png`, `01b_voxel_animation_reglages.png`), the Model slot-sphere/Attacher/gizmo workflow in `docs/screenshots/vaylora_creator_v35/` (`02_modele_slots.png`, `02b_modele_attacher.png`, `02c_modele_partie_attachee.png`, `02d_modele_deplacer.png`, `02e_modele_pivoter.png`, `02f_modele_echelle.png`, `02g_modele_deplace.png`), and the selected-slot highlight, slot deletion list and anchor-pivoted gizmo in `docs/screenshots/vaylora_creator_v37/` (`02_modele_sphere_selectionnee.png`, `02b_modele_attacher_liste_suppression.png`, `02c_modele_gizmo_ancre_deplacer.png`, `02d_modele_rotation_slot.png`, `02e_modele_gizmo_reste_sur_ancre.png`, `02f_modele_echelle_slot.png`), the inspector part list with per-row trash buttons in `docs/screenshots/vaylora_creator_v38/` (`02_modele_inspecteur_liste.png`, `02b_modele_inspecteur_apres_suppression.png`), the nested framed part cards, Ajouter partie flow, green-anchor snapping, slot-menu removal and orphan promotion in `docs/screenshots/vaylora_creator_v40/` (`03_modele_inspecteur_cartes.png`, `03b_modele_partie_ajoutee.png`, `03c_modele_ancre_snap.png`, `03d_modele_slot_menu_suppression.png`, `03e_modele_enfant_orphelin.png`), and the final Model cleanup (central violet anchor, translation keys, no animation bar, part selection and Delete key) in `docs/screenshots/vaylora_creator_v44/` (`03_modele_final.png`, `03b_modele_ajouter_partie.png`, `03c_modele_selection.png`, `03d_modele_suppression_suppr.png`), and the Ajouter partie file-explorer window in `docs/screenshots/vaylora_creator_v45/` (`03_modele_explorateur.png`, `03b_modele_explorateur_recherche.png`):

| | |
| --- | --- |
| ![Accueil — hub compact par catégories (Combat, Créatures, Monde, Visuels), compteurs et actions Ouvrir / +](docs/screenshots/vaylora_creator_v12/00_accueil.png) | ![Launcher — Accueil du Studio, Reprendre l’édition, Sauvegarder le pack](docs/screenshots/vaylora_creator_v12/01_launcher.png) |
| Accueil — hub compact par catégories (Combat, Créatures, Monde, Visuels), compteurs et actions Ouvrir / + | Launcher — Accueil du Studio, Reprendre l’édition, Sauvegarder le pack |
| ![Attaques — navigation groupée, liste des contenus, en-tête d’entrée et formulaire en sections](docs/screenshots/vaylora_creator_v12/10_attaques.png) | ![Attaques — recherche « braise » dans la liste des contenus (1/10)](docs/screenshots/vaylora_creator_v12/10d_attaques_recherche.png) |
| Attaques — navigation groupée, liste des contenus, en-tête d’entrée et formulaire en sections | Attaques — recherche « braise » dans la liste des contenus (1/10) |
| ![Attaques — effets réordonnables/duplicables (base, type Physique/Magique, ratios, statut existant)](docs/screenshots/vaylora_creator_v12/10b_attaques_effets.png) | ![Attaques — description naturelle localisée FR/EN](docs/screenshots/vaylora_creator_v12/10c_attaques_description.png) |
| Attaques — effets réordonnables/duplicables (base, type Physique/Magique, ratios, statut existant) | Attaques — description naturelle localisée FR/EN |
| ![Attaques — ratios multiples (Puissance 80 % + Force 30 %)](docs/screenshots/vaylora_creator_v12/10e_attaques_ratios_multiples.png) | ![Statuts — noms/descriptions FR/EN, comportement et apparence](docs/screenshots/vaylora_creator_v12/15_statuts.png) |
| Attaques — ratios multiples (Puissance 80 % + Force 30 %) | Statuts — noms/descriptions FR/EN, comportement et apparence |
| ![Statuts — effets déclaratifs (dégâts magiques de fin de tour)](docs/screenshots/vaylora_creator_v12/15b_statuts_effets.png) | ![Statuts — Enracinement, restriction Empêche le déplacement](docs/screenshots/vaylora_creator_v12/15c_statuts_enracinement.png) |
| Statuts — effets déclaratifs (dégâts magiques de fin de tour) | Statuts — Enracinement, restriction Empêche le déplacement |
| ![Passifs — définition et effets dans la vue principale](docs/screenshots/vaylora_creator_v12/14_passifs.png) | ![Passifs — couples moment d’application + cible + effet](docs/screenshots/vaylora_creator_v12/14b_passifs_effets.png) |
| Passifs — définition et effets dans la vue principale | Passifs — couples moment d’application + cible + effet |
| ![Passifs — cible d’effet (cible du déclencheur) et description localisée](docs/screenshots/vaylora_creator_v12/14c_passifs_cible.png) | ![Espèces — liste des contenus + Feat Board en graphe et inspecteur](docs/screenshots/vaylora_creator_v12/02_especes.png) |
| Passifs — cible d’effet (cible du déclencheur) et description localisée | Espèces — liste des contenus + Feat Board en graphe et inspecteur |
| ![Espèces — mode nœud (nom, type, prérequis, conditions)](docs/screenshots/vaylora_creator_v12/13_especes_node_mode.png) | ![Espèces — liste de récompenses multiples du nœud](docs/screenshots/vaylora_creator_v12/13b_especes_node_rewards.png) |
| Espèces — mode nœud (nom, type, prérequis, conditions) | Espèces — liste de récompenses multiples du nœud |
| ![Créatures uniques — espèce, IA, Feat Board débloqué](docs/screenshots/vaylora_creator_v12/03_creatures.png) | ![IA — politiques et règles d’attaque](docs/screenshots/vaylora_creator_v12/04_ia.png) |
| Créatures uniques — espèce, IA, Feat Board débloqué | IA — politiques et règles d’attaque |
| ![Combats — fiche du champion](docs/screenshots/vaylora_creator_v12/05_combats.png) | ![Combats — éditeur des 9 équipes](docs/screenshots/vaylora_creator_v12/11_combats_equipes.png) |
| Combats — fiche du champion | Combats — éditeur des 9 équipes |
| ![Arènes — badge, champion, ville, prefab](docs/screenshots/vaylora_creator_v12/06_arenes.png) | ![Arènes — prefab intérieur (sélecteur, créer, actualiser)](docs/screenshots/vaylora_creator_v12/12_arenes_prefab.png) |
| Arènes — badge, champion, ville, prefab | Arènes — prefab intérieur (sélecteur, créer, actualiser) |
| ![Villes — services, prefab, connexions](docs/screenshots/vaylora_creator_v12/07_villes.png) | ![Biomes — strates géologiques](docs/screenshots/vaylora_creator_v12/08_biomes_strates.png) |
| Villes — services, prefab, connexions | Biomes — strates géologiques |
| ![Biomes — sous-biomes, combats sauvages et prefabs](docs/screenshots/vaylora_creator_v12/08b_biomes_sous_biomes.png) | ![Biomes — couches Perlin et paliers de 5 voxels](docs/screenshots/vaylora_creator_v12/08c_biomes_perlin_5voxels.png) |
| Biomes — sous-biomes, combats sauvages et prefabs | Biomes — couches Perlin et paliers de 5 voxels |
| ![Régions — ville de départ, villes, biomes, arènes](docs/screenshots/vaylora_creator_v12/09_regions.png) |  |
| Régions — ville de départ, villes, biomes, arènes |  |

## Validation

- `scripts/test.sh` — addon generic check, import, `tests/content_test.gd` (**160** assertions),
  `tests/creator_test.gd` (**391** assertions), starter pack validation JSON, main scene smoke.
- `tools/capture.gd` — reproducible windowed/Xvfb capture helper used for the screenshots:
  `godot --path . -s tools/capture.gd -- --page encounters --item champion_ignis --out <png>`;
  repeatable `--set-field key=value` sets fields before capture, `--toggle-text` enables a
  labelled checkbox and `--scroll-inspector N` scrolls the inspector.
- Framework source: `EreliaStudio/GodotVoxelFramework` @ `c3f2700` (v0.52.10, Voxel page
  without descriptive paragraphs/tile-span/flipbook checkbox, row-based tags, positive
  animation fields; Model page nested framed part cards, Ajouter partie picker, green
  anchors, drag-to-snap, delete-only slot menu, orphan promotion with preserved transform,
  anchor-pivoted transform gizmo and R/T/E shortcuts). Copy
  `addons/voxel_framework/` back and forth to stay in sync.

## Next steps

The creator shell has its ergonomic navigation (hub, grouped pages, visible content list
with search and entry header) and the first content-model refonte from
[docs/CAHIER_DES_CHARGES.md](docs/CAHIER_DES_CHARGES.md): elements removed, Force/Puissance/
Défense/Résistance plus Esquive/Précision stats, percent crit chance, `physical`/`magical` damage with multiple stat
ratios, the unified editable **Passifs & Statuts** content/page, and `damaged_by_damage_type` capture
conditions. Remaining creator chantiers, reviewed page by page: form ergonomics (searchable
pickers, guided capture conditions, collapsible list cards), FR/EN localization of all
content names/descriptions, and scenery/road prefabs. After that the authoring layer feeds
the first playable slice: finite continent generator consuming `region`/`biome`/`town`/`arena`
definitions, tile exploration with sub-biome wild encounters, tactical combat on world tiles
(readiness/AP/MP, AI profiles, capture conditions), Feat Board progression, town
heal/reserve, encounters against the 9 badge-scaled teams, and saves.
