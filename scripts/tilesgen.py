"""The tiles (tiles.bin) as a PNG, to draw in Aseprite, and back.

tiles.bin is 90 tiles of 16 x 16 pixels, Super Hi-Res 320 mode: 4 bits
a pixel (the left one in the high nibble), 8 bytes a line, 128 bytes a tile,
tile N at N * 128. drawTile copies a tile over the screen; drawSprite (the
man) ANDs it on, so his color 15 ($F) pixels let the background through.

images/tiles.png is a sheet of 8 tiles across, in order (tile 0 at the top
left), indexed color with the game's palette (palette 0, as clearScreen sets
it): edit the pixels, keep the palette's order. The empty places after the
last tile are ignored.

    python3 tilesgen.py png tiles.bin tiles.png   the tiles as a sheet
    python3 tilesgen.py bin tiles.png tiles.bin   the sheet as the file

Which tile is which (the game's tile numbers):
    0-5    the man (ANDed on): running right (0, 1), left (2, 3), climbing (4, 5)
    6, 62, 64, 66, 68   the buildings' walls and floors (wallTiles)
    9, 63, 65, 67, 69   a ladder's top, on each of those walls (ladderTiles)
    7      an elevator shaft: the elevators erase themselves with it
    8      a ladder
    10     unused (it was the squashed man)
    11, 12 decorations inside the buildings: a picture, a table with a vase
    13, 14 decorations on the roof: an aerial, a chimney
    15     blank: erases the squashed man when the next man comes
    16-47  the elevators: 4 sets of 4 kinds, 2 frames each (elevatorTiles).
           The game draws lights on the 2 x 2 pixels in all four corners
    48-57  the digits 0-9 (their ASCII codes, $30-$39)
    58-61  BUILDING (2 tiles), LEVEL, MEN
    70     unused
    71-78  the title's letters: A E L O R S T V
    79-82  the man knocked out, with stars circling his head: 4 frames, each star
           goes 1/4 of the way to the next one's place. Color 1 is see-through
    83-87  more letters, for YOU WON!: Y U W N !
    88, 89 the man on the roof when he has won (ANDed on): standing, in the air
"""

import sys
from PIL import Image

TILE = 16
ACROSS = 8
COUNT = 90
BYTES = TILE * TILE // 2

# palette 0 ($0RGB), from src/elevators.asm (palette)
PALETTE = [0x0000, 0x0555, 0x0777, 0x0AAA, 0x0CCC, 0x0B63, 0x0846, 0x0D00,
           0x000F, 0x0FF0, 0x00F0, 0x0070, 0x0520, 0x0630, 0x00DF, 0x0FFF]


def rgb(color):
    return [((color >> shift) & 15) * 17 for shift in (8, 4, 0)]


def to_png(data_path, png_path):
    data = open(data_path, "rb").read()
    if len(data) != COUNT * BYTES:
        sys.exit(f"{data_path}: {len(data)} bytes, not {COUNT} tiles")
    rows = -(-COUNT // ACROSS)
    img = Image.new("P", (ACROSS * TILE, rows * TILE), 0)
    img.putpalette(sum((rgb(c) for c in PALETTE), []))
    for n in range(COUNT):
        tile = data[n * BYTES:(n + 1) * BYTES]
        ox, oy = n % ACROSS * TILE, n // ACROSS * TILE
        for i, b in enumerate(tile):
            y, x = divmod(i * 2, TILE)
            img.putpixel((ox + x, oy + y), b >> 4)
            img.putpixel((ox + x + 1, oy + y), b & 15)
    img.save(png_path)


def to_bin(png_path, data_path):
    img = Image.open(png_path)
    if img.mode != "P":
        sys.exit(f"{png_path}: not indexed color")
    rows = -(-COUNT // ACROSS)
    if img.size != (ACROSS * TILE, rows * TILE):
        sys.exit(f"{png_path}: {img.size}, not {ACROSS * TILE} x {rows * TILE}")
    out = bytearray()
    for n in range(COUNT):
        ox, oy = n % ACROSS * TILE, n // ACROSS * TILE
        for y in range(TILE):
            for x in range(0, TILE, 2):
                left = img.getpixel((ox + x, oy + y))
                right = img.getpixel((ox + x + 1, oy + y))
                if left > 15 or right > 15:
                    sys.exit(f"{png_path}: tile {n} has a color past 15")
                out.append(left << 4 | right)
    with open(data_path, "wb") as f:
        f.write(out)


def main():
    if len(sys.argv) == 4 and sys.argv[1] == "png":
        to_png(sys.argv[2], sys.argv[3])
    elif len(sys.argv) == 4 and sys.argv[1] == "bin":
        to_bin(sys.argv[2], sys.argv[3])
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
