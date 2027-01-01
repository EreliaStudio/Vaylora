# Godot Voxel Framework (addon)

This folder is the **framework library**. It must stay game-agnostic: no imports from
`examples/`, no Vaylora/Erelia/mini-game rules, no demo content.

It provides:

- data-only content packs (`VoxelContentPack`: JSON + PNG, SHA-256 hash, zip, custom content types);
- materials (per-voxel atlas PNG + tile grid + render params + emission), render shapes,
  geometry-only collision shapes, voxels (single material, slot tiles/flipbook config, free
  tags, optional light profile), model parts, models, rigid animations, the occlusion mesher
  (one chunk mesh with one surface per material render group, per-vertex flipbook attributes
  read by the fixed base voxel shader `shaders/voxel_base.gdshader`; the shared sketch workspace uses the depth-masked editor grid shader `shaders/grid_overlay.gdshader` so the ground grid never draws across opaque preview geometry) and greedy collision
  (`BoxShape3D` + `ConcavePolygonShape3D`, per-chunk cache) in the C++ GDExtension;
- `VoxelLightManager` (`runtime/lights/`): pooled `OmniLight3D`/`SpotLight3D` from loaded
  chunk light profiles (defaults 32 lights / 4 shadows / 64 m culling, deterministic flicker);
- tags + callable raycast filter on `VoxelWorld` (`get_voxel_tags`, `has_voxel_tag`,
  `raycast_voxel(from, dir, max_distance, filter)`);
- shared model/material caches (`VoxelModelInstance`);
- generic visual entity catalogue (`runtime/visual/`): `VoxelVisualKit` (`entity` content type
  + Studio **Entités** page), `VoxelVisualEntity` (pure visual model/scale/free key → animation dictionary, strict `play_animation(key)`, open subclass
  hook, no auto-attached effects) and `VoxelVisualPreview`; visual effects are not part of the
  framework for now (future design notes in `docs/VISUAL_CONTENT.md`);
- generic world-generation interfaces and engine only: `VoxelGenerationPass` (chunk pass +
  optional column pass), `VoxelGenerationContext`, `VoxelGenerationColumn`, `VoxelGenerator`
  pipeline/column cache/prefab buffer/markers/threading, and header-only native C++ pass
  interface (`src/world/voxel_generation_pass.hpp`). No concrete generation pass (noise,
  profiles, rules, caves, prefabs) is implemented in the addon; games implement them.
- `VoxelWorld` streaming/meshing container (per-player observers, external chunk source `chunk_requested` / `supply_chunk_volume`, edits signals; no built-in chunk generation);
- authoritative ENet transport (`VoxelNetworkChannel`, `VoxelServer`, `VoxelClient`) with
  multi-world hosting/switching, per-player chunk streaming, edit journals and player states,
  including optional server-authoritative player state transport (`server_authoritative_players`,
  `set_player_state`, `local_player_state_updated`). Player physics/simulation remains game-layer.
  Session orchestration (solo launch, listen host, dedicated menu, join, process launching,
  remote avatar proxies) is **game-layer code**, demonstrated in `examples/mini_minecraft/`;
- generic data-only script/timeline runner (`runtime/scripting/voxel_script_runner.gd`):
  `VoxelScriptRunner` validates JSON script definitions, executes timed steps with
  game-registered actions on the authoritative server and replicates lifecycle/step payloads
  to all clients as `voxel_script` messages. **No concrete action is built in** (cutscenes,
  forced movement, spawns... are game-layer handlers);
- data-only save slots + journal export/import (`VoxelSaveStore`);
- Voxel Studio, creator pages (`VoxelCreator` with built-in **Matériaux**, **Forme**,
  **Collision**, **Voxel**, **Partie**, **Modèle**, **Animation**; `VoxelCreatorPage`,
  `VoxelCreatorSchemaPage`), prefab editor/runtime.

Design analyses for upcoming generic capabilities (entities/extension points, animation sound
cues and rigs, visual effects/particles, fluids/water) live in
[`docs/analysis/`](docs/analysis/README.md). The voxel vertical slice is implemented in
0.25.0 and its example demo became a campfire in 0.25.1; free SketchUp-style part modeling
(Crayon + Pousser/Tirer drawn profiles) landed in 0.26.0 and the shared modeling workspace
(Forme + Collision + Partie) landed in 0.27.0 and the ergonomic cleanup (viewport-first
document bar with « Ouvrir … » menus, no left panel, minimal inspectors, Undo/Redo, keyboard
shortcuts) landed in 0.28.0, the contextual Forme face inspector landed in 0.29.0 and the
icon-only modeling toolbar/document actions (`icons/*.svg`, tooltips) landed in 0.30.0 and
the Forme selected-face 3D numbers + 2D 0–1 UV editor landed in 0.31.0, 0.32.0 added
concave N-gon faces (shared ear-clipped triangulation for preview/CSG/meshing) and UV-edit
undo, 0.33.0 added through-hole/tube validation with depth-tested inner-face labels, 0.34.0
added merged faces with holes (tube top/bottom rings as one face with outer + hole loops,
JSON/Undo/triangulation/collision-copy/mesher/UV-editor support), 0.35.0 made
Pousser/Tirer hole-aware (`push_pull_profile_with_holes` ring-prism extrusion/carving), and
0.36.0 removed all legacy modeling helpers/controls (`extrude_face`, `extrude_profile`,
page box/prism/hole wrappers, hidden legacy form inputs), and 0.37.0 added Rectangle (two
opposite corners) and Circle (center + dragged/clicked diameter; default 32 points,
configurable in the page settings for future circles only) tools plus an always-visible
hierarchical ground grid (thin step lines, medium 0.1 lines, bold 0/0.5/1 lines, 0.2
overflow, configurable step/overflow/visibility with a visual preview), and 0.38.0 turned
Crayon into an edge/stroke tool with automatic planar-face detection/splitting, persistent
`VoxelSketchLayer` stroke data, a Forme stroke inspector (endpoints, locks, length, angle,
delete/Suppr), sketch-face extrusion consuming old strokes, and negative collapse restoring
reversed sketch segments; 0.39.0 made stroke snapping take priority over the grid and splits an existing segment whenever a new point lands on it, 0.42.0 replaced the uniform square part UV grid with variable-size face rects proportional to physical dimensions via a `pixels_per_unit` setting, 0.43.0 merged coplanar CSG fragments into maximal simple part faces, 0.44.0 depth-masks the ground grid behind opaque preview geometry, removes the Modèle page left list in favour of an « Ouvrir un modèle » document-bar menu, and packs touching coplanar part face fragments as one logical atlas group preserving their 2D layout, and 0.45.0 removes the left list panel from every remaining creator page (Matériaux, Voxel, Animation, schema pages such as Biomes/Entités) in favour of the shared document-bar « Ouvrir … » menu and replaces hardcoded entity animation fields with a free `animations` key → animation dictionary and strict `VoxelVisualEntity.play_animation(key)` (see
`docs/VOXEL_VERTICAL_SLICE.md` in the repository root); the remaining analyses are proposals,
not implemented features.

To use it in a game: copy this directory into your Godot project's `addons/` folder (keep the
compiled binaries in `bin/`), then follow `docs/PROJECT_SKELETON.md` and
`docs/VISUAL_CONTENT.md` in the repository root. The runnable example game lives in
`examples/mini_minecraft/` and is **not** part of the framework.
