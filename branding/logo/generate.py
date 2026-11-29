#!/usr/bin/env python3
"""Draws the Archy47 logo (a pixel-art peak cut into barcode bars, one bar in signal red)
and writes every format the system uses. Run it after changing the design; the outputs
are committed.

  logo.svg          crisp vector (archpilot, README, icons)
  logo-<n>.png      raster sizes (boot splash, icons)
  logo.ansi         true-colour half-block art (installer banner, fastfetch)
  dot.png           one pixel of the splash's loading dots
"""
import struct
import zlib
from pathlib import Path

HERE = Path(__file__).resolve().parent
W, H, C = 21, 20, 10
# B bar, S bar shade (right edge of the peak), R signal red, D dark red, H apex highlight
PAL = {"B": (232, 232, 230), "S": (150, 150, 152), "R": (210, 20, 44), "D": (120, 10, 26), "H": (255, 255, 255)}
# One barcode across the 21 columns: 1 = bar, 0 = gap, r = the red bar. Column 10 is the apex.
LEFT = "1101101011"
CODE = LEFT + "r" + LEFT[::-1]                        # mirrored, red spine at the apex


def draw():
    g = [["."] * W for _ in range(H)]
    for y in range(H):                                   # the peak
        half = min(C, round(y * 10.5 / (H - 1)))
        for x in range(C - half, C + half + 1):
            g[y][x] = "B"
    for y in range(13, H):                               # the opening underneath
        w = round((y - 12) * 0.9)
        for x in range(C - w, C + w + 1):
            g[y][x] = "."
    for y in range(H):                                   # cut the peak into bars
        for x in range(W):
            if g[y][x] != "B":
                continue
            c = CODE[x]
            if c == "0" and y > 1:
                g[y][x] = "."
            elif c == "r":
                g[y][x] = "R" if y < H - 3 else "D"
    g[0][C] = "H"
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
            f'<title>Archy47</title>{"".join(rects)}</svg>\n')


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
    splash = HERE.parent / "plymouth" / "archy47"
    png(g, splash / "logo.png", 8)
    dot_png(splash / "dot.png", 6)
    print("\n".join("".join(r) for r in g))
