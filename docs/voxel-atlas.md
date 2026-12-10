# Packed voxel atlas

Each material has a 144 × 16 pixel row: grass, stone, wood. The atlas is
144 × 48 pixels, with no gaps between sprite columns. The original source
tiles are preserved under tools/texture/source.png; build_atlas.py regenerates
the atlas using Pillow.

| Sprite | Size | Shape surface |
| --- | --- | --- |
| A | 16 × 16 | Cube faces; full square stair faces |
| B1 | 16 × 8 | Slab vertical side |
| B2 | 16 × 16 | Slab top and bottom |
| C1 | 16 × 16 triangle | Slope profile, shared by both sides |
| C2 | 16 × 16 | Inclined surface |
| C3 | 16 × 16 | Slope back and bottom |
| D1 | 16 × 16 stepped profile | One stair side |
| D2 | 16 × 16 mirrored stepped profile | Opposite stair side |
| D3 | 16 × 8 | Horizontal stair treads |
| D4 | 16 × 8 | Vertical half-height stair risers |

B1 occupies the lower half of its column. D3 and D4 share one column, with
D3 above D4. Triangles and stepped profiles have transparent unused pixels.
Shape JSON uses semantic slots (`side`, `top`, `bottom`, `profile`). Stairs
add `profileMirrored` and `riser` to distinguish faces with different sprites.
The atlas sprite IDs A–D4 are independent of geometric slot names. The
`VoxelAtlas::Bindings` table resolves each shape and slot to a sprite.
Vertices retain their local UV coordinates in [0,1] relative to the selected sprite;
the definition maps each slot to material.sprite. Sparkle converts pixel
rectangles to normalized texture sections inset to texel centers.
The inclined face is square in the atlas as in the design sketch, not a
sqrt(2)-wide physical unfolding. The shape meshes and navigation geometry
are unchanged.
