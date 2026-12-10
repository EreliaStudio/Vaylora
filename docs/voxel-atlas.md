# Packed voxel atlas

Each material has a 144 × 16 pixel row: grass, stone, wood. The atlas is
144 × 48 pixels, with nine 16 × 16 sprites per row and no gutters. The
original source tiles are preserved under tools/texture/source.png;
build_atlas.py regenerates the atlas using Pillow.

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
The definition maps each slot to material.sprite. Sparkle converts pixel
rectangles to normalized texture sections inset to texel centers.
The inclined face is square in the atlas as in the design sketch, not a
sqrt(2)-wide physical unfolding. Shape geometry and navigation are unchanged.
