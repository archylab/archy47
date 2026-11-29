#!/usr/bin/env python3
"""Draws the Predarch logo (a pixel-art peak with three claw cuts) and writes every
format the system uses. Run it after changing the design; the outputs are committed.

  logo.svg          crisp vector (archpilot, README, icons)
  logo-<n>.png      raster sizes (boot splash, icons)
  logo.ansi         true-colour half-block art (installer banner, fastfetch)
  dot.png           one pixel of the splash's loading dots
"""
import struct
import zlib
from collections import deque
from pathlib import Path

HERE = Path(__file__).resolve().parent
W, H, C = 21, 20, 10
PAL = {"R": (225, 29, 72), "L": (251, 113, 133), "D": (136, 19, 55), "H": (255, 228, 230)}


def draw():
    g = [["."] * W for _ in range(H)]
    for y in range(H):                                   # the peak
        half = min(C, round(y * 10.5 / (H - 1)))
        for x in range(C - half, C + half + 1):
            g[y][x] = "R"
    for y in range(13, H):                               # the opening underneath
        w = round((y - 12) * 0.9)
        for x in range(C - w, C + w + 1):
            g[y][x] = "."
    for x0 in (12, 15, 18):                              # three claw cuts
        for i in range(7):
            y, x = 5 + i, x0 - i
            if 0 <= x < W and g[y][x] == "R":
                g[y][x] = "c"
    out = [[False] * W for _ in range(H)]                # outside = reachable from the border
    q = deque((y, x) for y in range(H) for x in range(W)
              if (y in (0, H - 1) or x in (0, W - 1)) and g[y][x] == ".")
    for y, x in q:
        out[y][x] = True
    while q:
        y, x = q.popleft()
        for ny, nx in ((y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)):
            if 0 <= ny < H and 0 <= nx < W and not out[ny][nx] and g[ny][nx] == ".":
                out[ny][nx] = True
                q.append((ny, nx))

    def open_(y, x):
        return not (0 <= x < W) or g[y][x] == "c" or (g[y][x] == "." and out[y][x])
    for y in range(H):                                   # light from the left, shadow on the right
        for x in range(W):
            if g[y][x] != "R":
                continue
            if open_(y, x - 1) and (x == 0 or g[y][x - 1] == "."):
                g[y][x] = "L"
            elif open_(y, x + 1) and (x == W - 1 or g[y][x + 1] == "."):
                g[y][x] = "D"
    g = [["." if c == "c" else c for c in row] for row in g]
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
            f'<title>Predarch</title>{"".join(rects)}</svg>\n')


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
    splash = HERE.parent / "plymouth" / "predarch"
    png(g, splash / "logo.png", 8)
    dot_png(splash / "dot.png", 6)
    print("\n".join("".join(r) for r in g))
