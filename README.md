# Vaylora

**v0.1.1 — content creator foundation.** Vaylora is a single-player creature-collection tactical
RPG built on [Godot Voxel Framework](https://github.com/EreliaStudio/GodotVoxelFramework)
(addon v0.50.1). The repository contains the Godot 4.8 project, the generic framework addon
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

# Full headless validation (import, 316 assertions, starter pack validation, main smoke)
GODOT=/home/ubuntu/godot-bin/Godot_v4.8-stable_linux.x86_64 ./scripts/test.sh
```

On first run the pack at `user://pack` is seeded from `starter_pack/` (framework sample
shapes/voxels/models/animations) and from `game/content/vaylora_seed.gd` (Vaylora starter
content). Bundled prefabs from `game/seed_prefabs/` are copied to `user://prefabs/` when
missing. Saving in the Studio writes the pack and emits `pack_saved`; the launcher and
future game runtime reload the snapshot from it.

## What can be authored

All Vaylora content lives in custom folders of the data-only pack (`user://pack/`):

| Page (Studio tab) | Content type / folder | What it defines |
| --- | --- | --- |
| **Attaques** | `ability` / `abilities/` | All attacks and active moves: element, effect kind (damage/heal/status/gauge/buff/debuff/shield/push/pull/swap), target type, damage type (physical/elemental/true), attack pattern (single/line/cone/circle/cross), AP cost, range min/max, line of sight, area radius, power, scaling stat, accuracy, crit allowed, hits (1–10), readiness gauge seconds/percent, status + duration + application chance, cooldown, push distance. |
| **Espèces** | `species` / `species/` | Species identity, base stats (HP/AP/MP/readiness seconds/attack/defense/crit), visual entity + tint, base attack, **capture conditions** (all listed conditions must hold), and the full **Feat Board embedded directly in the species**: an acyclic Path-of-Exile-style tree/graph of feats with clickable/draggable nodes, prerequisite links (Shift+click or dropdowns, cycle-checked), attacks/passives/stats, feat conditions (event, count, scope, target, optional), exclusive evolution targets and automatic radial layout or saved manual positions. |
| **Créatures** | `creature` / `creatures/` | One **unique creature individual**: species, AI profile, unlocked Feat Board node ids, stat modifiers (HP/attack/defense/AP/MP/readiness), visual scale and tint, combat role (wild/trainer/champion/league/ace). Encounter teams reference these unique creatures. |
| **IA** | `ai_profile` / `ai_profiles/` | Reusable tactical AI profile: archetype (aggressive/defensive/support/controller/opportunist/scripted), target policy, movement policy, preferred range, AP/MP reserves, aggression/caution, focus fire, terrain use, end-turn adjacency, readiness behavior, capture behavior, flee HP %, fallback action, and prioritized ability rules (ability, priority, condition, threshold). |
| **Combats** | `encounter` / `encounters/` | Wild battle, trainer, arena champion, League elite or League champion. Works for every kind with the same **9-team composer** (up to 6 unique creatures per team, statuses shown per team). Optional trainer name/title, arena/town references, badge id, intro text, flee flag. |
| **Arènes** | `arena` / `arenas/` | Arena badge id/name, town, biome, champion encounter, theme color, music, order, **required interior prefab** (the arena building interior is a Studio prefab; picker + `+` button to create a new prefab document + refresh) + entry marker, optional exterior prefab. Preview shows a top-down map of the prefab with markers. |
| **Villes** | `town` / `towns/` | Town biome, arena, optional town prefab + spawn marker, heal and reserve services, theme color, music, order, route connections to other towns. Preview shows the town prefab map. |
| **Biomes** | `biome` / `biomes/` | Climate (temperature, humidity, weather, surface voxel, grass tint, tree density), **ordered geological strata** (name, voxel, thickness; `0` = infinite last layer), **Perlin height layers** (seed offset, frequency, octaves, persistence, lacunarity, weight, offset), base height, number of height tiers and **`height_step` (5 voxels/tier by default → heights 8 / 13 / 18 / 23)**, **stairs and slope voxel palettes** for level transitions, **road width + weighted road blocks**, and **sub-biomes**. Each sub-biome has id/name, weight, badge range, encounter rate, optional surface override, its own **wild encounter table** (wild encounters only, weight, badges, time, weather) and a **prefab list** (prefab, placement weight, `has_wild_bushes`, `bush_marker`, `bush_wild_encounters` restricted to wild encounters; the prefab must contain the bush marker). Preview shows a 5-voxel Perlin height map with transition edges, strata, road blocks, sub-biome wild chances and prefab/bush tables. |
| **Régions** | `region` / `regions/` | Finite region: start town, seed, order, towns, biomes, arenas and neighboring regions. |

The framework's generic **Entités** page is also installed (`VoxelVisualKit`) so species can
reference visual entities (model + scale + free animation key dictionary).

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
3. Validation reports missing prefabs; the preview draws the top-down block map and highlights
   the configured entry marker.

### Starter content

A fresh pack is seeded with 10 attacks, 4 species with Feat Board graphs (including one
evolution), 4 AI profiles, 10 unique creatures, 7 encounters (3 wild, 1 trainer, 1 champion,
1 League elite, 1 League champion — all 9-team ready where required), 1 arena, 1 town,
2 biomes with 4 sub-biomes (geological strata, Perlin height layers, 5-voxel tiers,
stairs/slopes, weighted road blocks, wild tables and wild-bush prefab lists), 1 region,
3 visual entities and 3 prefab templates (`arena_ember_hall_interior`,
`town_hearthvale_square`, `wild_bush_thicket` with `bush` markers).

## Runtime helpers

`VayloraContent` / `VayloraDefs` expose the data to future gameplay code:

- `pack.build_content(type, id)` and `snapshot["custom"][type][id]` return normalized runtime
  dictionaries (creature builder merges species stats + modifiers + unlocked feat stat
  bonuses and abilities; encounter builder exposes per-badge resolved teams; arena builder
  embeds prefab summary/bounds/markers; biome builder aggregates sub-biome wild weights).
- `VayloraDefs.team_for_badges(encounter, badges)` resolves the team for 0…8+ badges.
- `VayloraContent.wild_entries_for(biome, badges, time, weather)` filters sub-biome wild
  encounter entries; `bush_prefabs_for(sub_biome, badges)` exposes wild-bush prefabs and
  their filtered bush encounters.
- `VayloraContent.sample_biome_level()` / `sample_biome_height()` / `sample_biome_level_grid()`
  sample the Perlin layers into discrete tiers (`base_height + level × height_step`);
  `biome_level_heights()` returns the tier Y values and `choose_level_transition()` picks a
  stairs or slope voxel with the rise in voxels for a level edge.
- `VayloraDefs.prefab_dir` (default `user://prefabs`) is the prefab directory used by
  validation and previews; override it in tests/tools.

## Creator architecture & extending

```text
addons/voxel_framework/      generic framework addon (copied from GVF v0.50.1, never game-specific)
game/
  main.gd / main.tscn        content creator entry point + launcher (F7 toggles Studio)
  content/
    vaylora_defs.gd          type ids, option choices, team/prefab helpers
    vaylora_validators.gd    cross-reference validators for all nine types
    vaylora_builders.gd      runtime builders for snapshot/custom content
    vaylora_seed.gd          starter content seed
    vaylora_content.gd       install()/ensure_types()/schemas + runtime helpers
  creator/
    vaylora_form_page.gd     VoxelCreatorSchemaPage extension: nested lists, reference lists,
                             string lists, 9-team composer, prefab picker and Feat Board graph field
    vaylora_feat_board_graph.gd  interactive PoE-style Feat Board tree (nodes, links, drag, auto-layout)
    vaylora_biome_height_map.gd  Perlin height sample preview (5-voxel tiers + transition edges)
    vaylora_previews.gd      center previews for every page
    vaylora_prefab_map.gd    top-down prefab block/marker preview control
    vaylora_pages.gd         page descriptors/fields for the nine pages
    vaylora_creator.gd       installs all pages on VoxelStudio + visual entity page
  seed_prefabs/              bundled arena/town prefab JSON copied to user://prefabs
starter_pack/                framework sample assets + Vaylora starter pack manifest
tests/                       content_test.gd (102), creator_test.gd (214)
tools/                       validate.gd, capture.gd
scripts/test.sh              full headless validation
docs/                        screenshots + CONTENT_CREATOR.md field reference
```

To add a new Vaylora content type: declare its id/folder/labels in `vaylora_defs.gd`, add a
validator in `vaylora_validators.gd` and optional builder in `vaylora_builders.gd`, register
its schema in `VayloraContent.content_schemas()`, add its page fields/preview in
`vaylora_pages.gd` / `vaylora_previews.gd`, and seed example data if useful. No addon change
is required. See [docs/CONTENT_CREATOR.md](docs/CONTENT_CREATOR.md) for the complete field
and validation reference.

## Screenshots

Fresh captures are stored in `docs/screenshots/vaylora_creator_v03/` (never overwritten; older `v02/` is kept as the previous milestone):

| | |
| --- | --- |
| ![Launcher](docs/screenshots/vaylora_creator_v03/01_launcher.png) | ![Espèces](docs/screenshots/vaylora_creator_v03/02_especes.png) |
| Launcher | Espèces — Feat Board en graphe (arbre de déblocage) |
| ![Créatures](docs/screenshots/vaylora_creator_v03/03_creatures.png) | ![IA](docs/screenshots/vaylora_creator_v03/04_ia.png) |
| Créatures uniques — stats effectives + Feat Board débloqué | IA — politiques et règles d'attaque |
| ![Combats](docs/screenshots/vaylora_creator_v03/05_combats_9_equipes.png) | ![Arènes](docs/screenshots/vaylora_creator_v03/06_arenes_prefab.png) |
| Combats — les 9 équipes | Arènes — prefab intérieur + carte |
| ![Villes](docs/screenshots/vaylora_creator_v03/07_villes.png) | ![Régions](docs/screenshots/vaylora_creator_v03/09_regions.png) |
| Villes — services, prefab, connexions | Régions |
| ![Biomes — relief](docs/screenshots/vaylora_creator_v03/08_biomes_relief.png) | ![Biomes — sous-biomes et prefabs](docs/screenshots/vaylora_creator_v03/08b_biomes_sous_biomes_prefabs.png) |
| Biomes — strates, Perlin et paliers de 5 voxels | Biomes — sous-biomes, combats et prefabs à buissons sauvages |
| ![Attaques](docs/screenshots/vaylora_creator_v03/10_attaques.png) | ![Éditeur des 9 équipes](docs/screenshots/vaylora_creator_v03/11_combats_editeur_equipes.png) |
| Attaques — toutes les propriétés offensives | Combats — éditeur des 9 équipes (panneau de droite) |
| ![Arène — prefab intérieur](docs/screenshots/vaylora_creator_v03/12_arenes_prefab_editeur.png) | ![Espèces — éditeur de graphe](docs/screenshots/vaylora_creator_v03/13_especes_featboard_editeur.png) |
| Arènes — sélecteur de prefab intérieur (créer / actualiser) | Espèces — inspecteur du nœud de Feat Board et liens |

## Validation

- `scripts/test.sh` — addon generic check, import, `tests/content_test.gd` (**102** assertions),
  `tests/creator_test.gd` (**214** assertions), starter pack validation JSON, main scene smoke.
- `tools/capture.gd` — reproducible windowed/Xvfb capture helper used for the screenshots:
  `godot --path . -s tools/capture.gd -- --page encounters --item champion_ignis --out <png>`.
- Framework source: `EreliaStudio/GodotVoxelFramework` @ `8f834ec` (v0.50.1, scrollable creator
  tab bar). Copy `addons/voxel_framework/` back and forth to stay in sync.

## Next steps

The authoring layer is ready for the first playable slice: finite region generator consuming
`region`/`biome`/`town`/`arena` definitions, tile exploration with sub-biome wild encounters,
tactical combat on world tiles (readiness/AP/MP, AI profiles, capture conditions), Feat Board
progression, town heal/reserve, encounters against the 9 badge-scaled teams, and saves.
