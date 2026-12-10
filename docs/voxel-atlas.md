# Packed voxel atlas

The atlas layout is nine sprite columns by three material rows (grass, stone,
wood), without gutters. Sprite resolution is not fixed: for a square sprite
of size S the atlas is 9S × 3S. The runtime derives S from the loaded PNG
dimensions and validates that all cells are square and even-sized (so the
half-sprite regions align to whole pixels).

Examples: 16 px sprites use a 144 × 48 atlas; 32 px sprites use a 288 × 96
atlas; 64 px sprites use a 576 × 192 atlas. Replace the PNG with an atlas
of the same layout at any supported resolution: no shape JSON, UV, binding
or C++ changes are required.

The original 16 px source tiles are preserved under tools/texture/source.png.
`python tools/texture/build_atlas.py --sprite-size 32` generates an atlas
at the requested size using nearest-neighbor scaling of those source tiles.
For genuinely higher-detail textures, supply newly authored artwork.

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
rectangles to normalized texture sections inset to texel centers, using the
actual image dimensions.
The inclined face is square in the atlas as in the design sketch, not a
sqrt(2)-wide physical unfolding. Shape geometry and navigation are unchanged.
