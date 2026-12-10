"""Rebuild the packed voxel atlas from the original material tiles (Pillow)."""
import argparse
from pathlib import Path
from PIL import Image

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--sprite-size", type=int, default=16)
args = parser.parse_args()
size = args.sprite_size
if size <= 0 or size % 2:
    parser.error("--sprite-size must be a positive even integer")
half = size // 2

root = Path(__file__).resolve().parents[2]
source = Image.open(Path(__file__).with_name("source.png")).convert("RGBA")
atlas = Image.new("RGBA", (9 * size, 3 * size))
for row, source_x in enumerate((0, 32, 64)):
    # Only the original source artwork has a fixed resolution.
    tile = source.crop((source_x, 0, source_x + 16, 16))
    tile = tile.resize((size, size), Image.Resampling.NEAREST)

    def put(column, y=0, height=size, mask=lambda x, y: True):
        sprite = tile.crop((0, 0, size, height))
        for sy in range(height):
            for sx in range(size):
                r, g, b, _ = sprite.getpixel((sx, sy))
                sprite.putpixel((sx, sy), (r, g, b, 255 if mask(sx, sy) else 0))
        atlas.paste(sprite, (column * size, row * size + y))

    put(0)
    # B1 is a square section with only its lower half occupied.
    put(1, half, half)
    put(2)
    put(3, mask=lambda x, y: x + y >= size - 1)
    put(4)
    put(5)
    put(6, mask=lambda x, y: x >= half or y >= half)
    put(7, mask=lambda x, y: x < half or y >= half)
    # D3 is one square section: treads above risers.
    put(8, 0, half)
    put(8, half, half)
atlas.save(root / "resources/texture/atlas.png")
