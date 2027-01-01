# Changelog

All notable changes to Vaylora are recorded here.

## [0.1.1] — 2027-01-01

- **Explicit Attaques page + richer attacks**: the former « Capacités » page/type is now
  presented as **Attaques** (internal content id/folder stays `ability`/`abilities/` for
  compatibility) and adds attack-specific fields: `damage_type` (physical/elemental/true),
  `pattern` (single/line/cone/circle/cross), `accuracy` (0–100), `crit_allowed`, multi-hit
  `hits` (1–10) and `status_chance` (0–100), with validators, builder defaults, preview rows
  and updated starter attacks (cone/line patterns, accuracy/status chances).
- **Feat Board as an embedded PoE-style graph**: species definitions keep `feat_nodes`
  directly with `requires` links and optional `pos` [x, y]. The species preview hosts an
  interactive `VayloraFeatBoardGraph`: radial tree auto-layout (circle 0 center, outer rings
  ordered by parent angle), click to select, drag to move (bakes positions), Shift+click to
  add/remove prerequisite links (cycles refused), toolbar add/delete/auto-layout, and an
  inspector editing the selected node with prerequisite dropdown rows. Validators now reject
  prerequisite cycles and invalid positions; adding a node creates a valid linked stat feat.
- **Biome generation authoring**: ordered geological `strata` (name/voxel/thickness, 0 =
  infinite last layer), multiple **Perlin height layers** (seed offset, frequency, octaves,
  persistence, lacunarity, weight, offset), 5-voxel-tall height tiers
  (`height_step` = 5, `base_height`, `height_levels`, resolved `level_heights`), stairs and
  slope voxel palettes for level transitions, and weighted `road_blocks` + `road_width`.
  Runtime helpers sample deterministic Perlin levels/heights/grids and pick stairs/slope
  transition voxels. Preview draws a top-down 5-voxel height map with transition edges,
  strata column and road block shares.
- **Sub-biome prefabs + wild bushes**: prefab placement lists exist **only on sub-biomes**
  (`prefab`, `weight`, `has_wild_bushes`, `bush_marker`, `bush_wild_encounters`). Wild-bush
  prefabs require an existing prefab containing the marker tag and a non-empty wild-only bush
  encounter table; a new seed prefab `wild_bush_thicket` (bush markers) is bundled and used
  in Verdant sub-biomes. `VayloraContent.bush_prefabs_for()` resolves bush prefabs per badge.
- **Arena interior prefab shortcut**: the required interior prefab picker now has a `+`
  button that opens a new blank Studio Prefab document (plus refresh); validation still
  rejects arenas without an existing interior prefab. Town/exterior/sub-biome prefabs also
  get the create shortcut.
- Tests: content **102** (+16), creator **214** (+35); full suite **316 assertions** green.
  Fresh v03 screenshots (`docs/screenshots/vaylora_creator_v03/`, 14 captures).

## [0.1.0] — 2027-01-01

- **Repository reset onto Godot Voxel Framework**: removed the Sparkle/CMake placeholder
  README/AGENTS, added the Godot 4.8 project (`game/main.tscn`), copied the generic
  `addons/voxel_framework/` addon (GVF 0.50.1, data-only pack + Voxel Studio) and the
  framework starter assets, and added the content creator launcher.
- **Vaylora content types + validators + builders** (`game/content/`):
  - `ability`, `species` (base stats, capture conditions, Feat Boards with circles,
    prerequisites, feat conditions and evolutions), `ai_profile` (policies + prioritized
    ability rules), `creature` (unique individual: species + AI + unlocked feats + modifiers),
    `encounter` (wild/trainer/champion/League with 9 badge tiers × up to 6 creatures),
    `arena` (badge/champion/town/interior prefab + entry marker), `town` (services, prefab,
    connections), `biome` (climate + sub-biomes with per-sub-biome wild encounter tables),
    `region` (start town, towns, biomes, arenas, neighbors).
  - Cross-reference validation, runtime builders (merged creature stats + feat bonuses,
    per-badge team resolution, prefab summaries/bounds, normalized sub-biome weights),
    pack save/reload/hash/zip support.
- **Starter content seed**: 10 abilities, 4 species, 4 AI profiles, 10 unique creatures,
  7 encounters (wild, trainer, champion, League elite/champion), 1 arena, 1 town, 2 biomes
  with 4 sub-biomes, 1 region, 3 visual entities, and 2 bundled prefabs (arena interior +
  town square) copied to `user://prefabs`.
- **Vaylora creator pages** (`game/creator/`): Capacités, Espèces, Créatures, IA, Combats,
  Arènes, Villes, Biomes, Régions, plus the generic Entités page. Extended schema page with
  nested list editors (Feat nodes/conditions, sub-biomes/wild tables), reference lists,
  string lists, prefab picker with refresh, 9-team encounter composer (add/remove/clear/copy
  team 1, copy to all 9), live validation, and dedicated previews with top-down prefab maps.
- **Framework sync**: GVF 0.50.1 (`8f834ec`) — Voxel Creator tabs now live in a horizontal
  scroll container so many custom pages no longer push the inspector outside the viewport.
- **Tests/tools/docs**: `tests/content_test.gd` (86), `tests/creator_test.gd` (179),
  `tools/validate.gd`, `tools/capture.gd`, `scripts/test.sh`, English README/AGENTS/content
  creator reference, fresh screenshots in `docs/screenshots/vaylora_creator_v02/`.
