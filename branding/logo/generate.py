#!/usr/bin/env python3
"""Draws the Archelon logo (a pixel-art sea turtle from above, its keel in signal red)
and writes every format the system uses. Run it after changing the design; the outputs
are committed.

  logo.svg          crisp vector (README, icons)
  logo-<n>.png      raster sizes (boot splash, icons)
  logo.ansi         true-colour half-block art (installer banner, fastfetch)
  dot.png           one pixel of the splash's loading dots
"""
import struct
import zlib
from pathlib import Path

HERE = Path(__file__).resolve().parent
W, H, C = 21, 19, 10
# B shell, S skin (head, flippers, tail), R signal red (the keel), D dark red, H highlight
PAL = {"B": (232, 232, 230), "S": (150, 150, 152), "R": (210, 20, 44), "D": (120, 10, 26), "H": (255, 255, 255)}
# The shell's outline, one (first, last) column per row from row 4 down; plates are cut
# into it by seams, and the keel down the middle is the one red line.
SHELL = {4: (7, 13), 5: (5, 15), 6: (4, 16), 7: (4, 16), 8: (4, 16), 9: (4, 16), 10: (4, 16),
         11: (4, 16), 12: (4, 16), 13: (5, 15), 14: (5, 15), 15: (6, 14), 16: (8, 12)}
# Seams between the plates: two columns down the shell, and rows that stagger between the
# middle plates and the side ones, like a real carapace.
SEAM_COLS, MID_ROWS, SIDE_ROWS = (7, 13), (8, 12), (10,)
# The left half of everything that isn't shell (the right is its mirror).
SKIN = {0: (9, 10), 1: (8, 10), 2: (8, 10), 3: (9, 10),          # head and neck
        4: (4, 6), 5: (1, 4), 6: (0, 3), 7: (0, 2), 8: (0, 1), 9: (0, 0),   # front flipper
        14: (3, 4), 15: (3, 5), 16: (4, 7), 17: (5, 6),           # back flipper
        }
TAIL = (17, 18)


def draw():
    """Archelon, the giant sea turtle, from above: plated shell, red keel, four flippers."""
    g = [["."] * W for _ in range(H)]
    for y, (a, b) in SKIN.items():
        for x in range(a, b + 1):
            g[y][x] = g[y][W - 1 - x] = "S"
    for y in TAIL:
        g[y][C] = "S"
    for y, (a, b) in SHELL.items():
        for x in range(a, b + 1):
            mid = SEAM_COLS[0] < x < SEAM_COLS[1]
            seam = ((x in SEAM_COLS and 6 <= y <= 14)
                    or (y in (MID_ROWS if mid else SIDE_ROWS) and a < x < b and x not in SEAM_COLS))
            g[y][x] = "." if seam else "B"
    for y in range(4, 17):                               # the keel
        g[y][C] = "R" if y < 15 else "D"
    g[4][C] = "H"
    return g


def png(g, path, scale, pad=0, bg=None):
    w, h = (W + 2 * pad) * scale, (H + 2 * pad) * scale
    rows = []
    for py in range(h):
        r = bytearray([0])
        for px in range(w):
            gy, gx = py // scale - pad, px // scale - pad
            c = g[gy][gx] if 0 <= gy < H and 0 <= gx < W else "."
            col = PAL.get(c)
            r += bytes(col) + b"\xff" if col else (bytes(bg) + b"\xff" if bg else b"\0\0\0\0")
        rows.append(bytes(r))

    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
                     + chunk(b"IDAT", zlib.compress(b"".join(rows), 9)) + chunk(b"IEND", b""))


def dot_png(path, size):
    """One square 'pixel' of the splash's loading dots."""
    row = b"\0" + (bytes(PAL["R"]) + b"\xff") * size
    raw = row * size

    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0))
                     + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


def svg(g):
    rects = []
    for y in range(H):
        x = 0
        while x < W:                                     # merge runs of one colour
            c = g[y][x]
            if c not in PAL:
                x += 1
                continue
            run = 1
            while x + run < W and g[y][x + run] == c:
                run += 1
            r, gg, b = PAL[c]
            rects.append(f'<rect x="{x}" y="{y}" width="{run}" height="1" fill="#{r:02x}{gg:02x}{b:02x}"/>')
            x += run
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" shape-rendering="crispEdges">'
            f'<title>Archelon</title>{"".join(rects)}</svg>\n')


def ansi(g):
    """Two pixel rows per text row: upper half block, foreground = top, background = bottom."""
    lines = []
    for y in range(0, H, 2):
        s = ""
        for x in range(W):
            top = PAL.get(g[y][x])
            bot = PAL.get(g[y + 1][x]) if y + 1 < H else None
            if top and bot:
                s += f"\x1b[38;2;{top[0]};{top[1]};{top[2]}m\x1b[48;2;{bot[0]};{bot[1]};{bot[2]}m▀\x1b[0m"
            elif top:
                s += f"\x1b[38;2;{top[0]};{top[1]};{top[2]}m▀\x1b[0m"
            elif bot:
                s += f"\x1b[38;2;{bot[0]};{bot[1]};{bot[2]}m▄\x1b[0m"
            else:
                s += " "
        lines.append(s)
    return "\n".join(lines) + "\n"


if __name__ == "__main__":
    g = draw()
    (HERE / "logo.svg").write_text(svg(g))
    (HERE / "logo.ansi").write_text(ansi(g))
    for size, scale in ((64, 3), (256, 12), (512, 24)):
        png(g, HERE / f"logo-{size}.png", scale)
    splash = HERE.parent / "plymouth" / "archelon"
    png(g, splash / "logo.png", 8)
    dot_png(splash / "dot.png", 6)
    print("\n".join("".join(r) for r in g))
