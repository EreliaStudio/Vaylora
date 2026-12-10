"""Rebuild the packed voxel atlas from the original material tiles (Pillow)."""
from pathlib import Path
from PIL import Image

root = Path(__file__).resolve().parents[2]
source = Image.open(Path(__file__).with_name("source.png")).convert("RGBA")
atlas = Image.new("RGBA", (144, 48))
for row, source_x in enumerate((0, 32, 64)):
    tile = source.crop((source_x, 0, source_x + 16, 16))
    def put(column, y=0, height=16, mask=lambda x, y: True):
        sprite = tile.crop((0, 0, 16, height))
        for sy in range(height):
            for sx in range(16):
                r, g, b, _ = sprite.getpixel((sx, sy))
                sprite.putpixel((sx, sy), (r, g, b, 255 if mask(sx, sy) else 0))
        atlas.paste(sprite, (column * 16, row * 16 + y))
    put(0)
    # B1 is a square section with only its lower half occupied.
    put(1, 8, 8)
    put(2)
    put(3, mask=lambda x, y: x + y >= 15)
    put(4)
    put(5)
    put(6, mask=lambda x, y: x >= 8 or y >= 8)
    put(7, mask=lambda x, y: x < 8 or y >= 8)
    # D3 is one square section: treads above risers.
    put(8, 0, 8)
    put(8, 8, 8)
atlas.save(root / "resources/texture/atlas.png")
