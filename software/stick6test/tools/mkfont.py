#!/usr/bin/env python3
"""Build a 128 KB Neo Geo S ROM with an ASCII font (tile number = ASCII code).

Glyphs come from font8x8_basic.h (public domain, Daniel Hepper / IBM VGA).
Pixels use color index 1 so the fix palette decides the text color.
"""
import re, sys

def load_font(path):
    rows = re.findall(r"\{([^}]*)\}", open(path).read())
    glyphs = []
    for r in rows:
        vals = [int(v, 16) for v in re.findall(r"0x[0-9A-Fa-f]+", r)]
        if len(vals) == 8:
            glyphs.append(vals)
    assert len(glyphs) == 128, len(glyphs)
    return glyphs

def encode_tile(glyph):
    # S ROM tile: 4 groups of 8 rows; column pairs in order (4,5) (6,7) (0,1) (2,3)
    # low nibble = left pixel of the pair, high nibble = right pixel
    out = bytearray()
    for xa, xb in ((4, 5), (6, 7), (0, 1), (2, 3)):
        for y in range(8):
            row = glyph[y]                      # bit 0 = leftmost pixel
            a = 1 if row & (1 << xa) else 0
            b = 1 if row & (1 << xb) else 0
            out.append(a | (b << 4))
    return bytes(out)

def main(font, out):
    rom = bytearray(128 * 1024)
    for code, glyph in enumerate(load_font(font)):
        rom[code * 32:(code + 1) * 32] = encode_tile(glyph)
    open(out, "wb").write(rom)

if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
