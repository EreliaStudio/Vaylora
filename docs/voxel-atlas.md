# Packed voxel atlas

The atlas is a 10 × 10 grid of square sprites, without gutters. The first
nine columns and first three rows contain the current grass, stone and wood
sprites. The other 73 cells are reserved for future artwork and are not
registered as materials. Sprite resolution is not fixed: for sprite size S
the atlas is 10S × 10S. The runtime derives S from the loaded PNG dimensions
and validates that all cells are square and even-sized.

Examples: 16 px sprites use a 160 × 160 atlas; 32 px sprites use a 320 × 320
atlas; 64 px sprites use a 640 × 640 atlas. Replace the PNG with an atlas
of the same layout at any supported resolution: no shape JSON, UV, binding
or C++ changes are required.

The atlas PNG is the source artwork. Edit or replace it directly in
`resources/texture/atlas.png`; no generation or resizing script is required.

| Sprite | Shape surface | Local UV region |
| --- | --- | --- |
| A | Cube faces; full square stair faces | Full square |
| B1 | Slab vertical side | U 0–1, V 0.5–1 |
| B2 | Slab top and bottom | Full square |
| C1 | Slope profile, shared by both sides | Triangle |
| C2 | Inclined surface | Full square |
| C3 | Slope back and bottom | Full square |
| D1 | One stair side | Stepped profile |
| D2 | Opposite stair side | Mirrored stepped profile |
| D3 | Stair treads and risers | Treads: V 0–0.5; risers: V 0.5–1 |

All texture sections are square, including the partially occupied B1
and the shared D3. The upper half of B1 is unused; D3 contains the
former D3 and D4 halves, without changing the existing atlas pixels.
Triangles and stepped profiles have transparent unused pixels.

Shape JSON uses semantic slots (`side`, `top`, `bottom`, `profile`).
Stairs retain `profileMirrored` and `riser` as separate geometric slots.
The `VoxelAtlas::Bindings` table resolves each shape and slot to a sprite.
Vertices use local UV coordinates in [0,1] relative to the complete square
sprite; partial surfaces select the relevant subregion in UV space.
The definition maps each slot to material.sprite. The runtime loads the
atlas with `spk::SpriteSheet::open(path, {10, 10})` and retrieves the normalized
section with `sprite({column, row})`. Its edges are inset by half a texel
using the actual image dimensions to prevent nearest-filter boundary bleed.
The inclined face is square in the atlas as in the design sketch, not a
sqrt(2)-wide physical unfolding. Shape geometry and navigation are unchanged.
