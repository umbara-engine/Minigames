"""Pictures the build makes itself: the lawn's mowing stripes."""

import random
import struct
import zlib


def write_png(path, width, height, pixel):
    """An RGB PNG; `pixel(x, y)` gives each pixel's (r, g, b), 0 to 255."""
    rows = []
    for y in range(height):
        row = bytearray([0])
        for x in range(width):
            row.extend(pixel(x, y))
        rows.append(bytes(row))
    raw = zlib.compress(b"".join(rows), 9)

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF)

    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)))
        f.write(chunk(b"IDAT", raw))
        f.write(chunk(b"IEND", b""))


def write_lawn(path):
    """Two greens in broad stripes, as a freshly mown lawn, with a little speckle so it
    doesn't look flat up close. Tiles both ways."""
    import os

    os.makedirs(os.path.dirname(path), exist_ok=True)
    size = 128
    rnd = random.Random(7)
    speckle = [[rnd.uniform(-1, 1) for _ in range(size)] for _ in range(size)]
    light = (110, 164, 88)
    dark = (92, 144, 74)

    def pixel(x, y):
        # Stripes along y, with a soft edge between them.
        t = (x % size) / size
        band = 0.5 + 0.5 * max(-1.0, min(1.0, 6.0 * __import__("math").cos(t * 2 * 3.14159265)))
        base = [dark[i] + (light[i] - dark[i]) * band for i in range(3)]
        n = speckle[y][x] * 7
        return bytes(max(0, min(255, int(c + n))) for c in base)

    write_png(path, size, size, pixel)
