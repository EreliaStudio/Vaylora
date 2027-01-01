# Changelog

All notable changes to Vaylora are recorded here.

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
