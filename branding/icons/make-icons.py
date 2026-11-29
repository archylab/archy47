#!/usr/bin/env python3
"""Predarch's pixel-art app icons. Each icon is a 12x12 glyph drawn on a shared 16x16
crimson tile, written as crisp SVG (one <rect> per pixel run, no anti-aliasing).

Edit a glyph below, then run:  python3 branding/icons/make-icons.py
Output: system/usr/share/icons/hicolor/scalable/apps/predarch-*.svg  (and archpilot/archpilot.svg)
"""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "system/usr/share/icons/hicolor/scalable/apps"

PALETTE = {
    "o": "#3d0010",  # tile outline
    "h": "#c2274d",  # tile highlight
    "b": "#92002a",  # tile body
    "s": "#6e001f",  # tile shade
    "W": "#ffdad9",  # glyph light
    "P": "#ffb3b4",  # glyph pink
    "K": "#3d0010",  # glyph dark
    "Y": "#f2c46d",  # accent yellow
    "G": "#8fd49a",  # accent green
}

TILE = [
    "..oooooooooooo..",
    ".ohhhhhhhhhhhho.",
    "obbbbbbbbbbbbbbo",
    "obbbbbbbbbbbbbbo",
    "obbbbbbbbbbbbbbo",
    "obbbbbbbbbbbbbbo",
    "obbbbbbbbbbbbbbo",
    "obbbbbbbbbbbbbbo",
    "obbbbbbbbbbbbbbo",
    "obbbbbbbbbbbbbbo",
    "obbbbbbbbbbbbbbo",
    "obbbbbbbbbbbbbbo",
    "obbbbbbbbbbbbbbo",
    "obbbbbbbbbbbbbbo",
    ".osssssssssssso.",
    "..oooooooooooo..",
]

# 12x12 glyphs, placed at columns/rows 2..13 of the tile. "." = tile shows through.
GLYPHS = {
    "shell": [  # the desktop: a screen with a top bar and a dock
        "............",
        ".WWWWWWWWWW.",
        ".WPPPPPPYPW.",
        ".WWWWWWWWWW.",
        ".WKKKKKKKKW.",
        ".WKKKKKKKKW.",
        ".WKKKKKKKKW.",
        ".WKKKKKKKKW.",
        ".WKKPPPPKKW.",
        ".WWWWWWWWWW.",
        "............",
        "............",
    ],
    "archpilot": [  # the archpilot "A" mark
        "............",
        ".....WW.....",
        ".....WW.....",
        "....WWWW....",
        "....WWWW....",
        "...WWWWWW...",
        "...WWWWWW...",
        "..WWW..WWW..",
        "..WWW..WWW..",
        ".WWW....WWW.",
        ".WWW....WWW.",
        "............",
    ],
    "files": [  # folder
        "............",
        "............",
        ".PPPPP......",
        ".PPPPPPPPPP.",
        ".PWWWWWWWWP.",
        ".PWWWWWWWWP.",
        ".PWWWWWWWWP.",
        ".PWWWWWWWWP.",
        ".PWWWWWWWWP.",
        ".PPPPPPPPPP.",
        "............",
        "............",
    ],
    "terminal": [  # prompt and cursor
        "............",
        ".WWWWWWWWWW.",
        ".WKKKKKKKKW.",
        ".WKWKKKKKKW.",
        ".WKKWKKKKKW.",
        ".WKKKWKKKKW.",
        ".WKKWKKKKKW.",
        ".WKWKKPPPKW.",
        ".WKKKKKKKKW.",
        ".WWWWWWWWWW.",
        "............",
        "............",
    ],
    "email": [  # envelope
        "............",
        "............",
        ".WWWWWWWWWW.",
        ".WPWWWWWWPW.",
        ".WWPWWWWPWW.",
        ".WWWPWWPWWW.",
        ".WWWWPPWWWW.",
        ".WWWWWWWWWW.",
        ".WWWWWWWWWW.",
        ".WWWWWWWWWW.",
        "............",
        "............",
    ],
    "video": [  # play button on a screen
        "............",
        "............",
        ".WWWWWWWWWW.",
        ".WKKKKKKKKW.",
        ".WKKKWKKKKW.",
        ".WKKKWWKKKW.",
        ".WKKKWWWKKW.",
        ".WKKKWWKKKW.",
        ".WKKKWKKKKW.",
        ".WKKKKKKKKW.",
        ".WWWWWWWWWW.",
        "............",
    ],
    "images": [  # photo: sun and hills
        "............",
        ".WWWWWWWWWW.",
        ".WKKKKKKYYW.",
        ".WKKKKKKYYW.",
        ".WKKKKKKKKW.",
        ".WKKKPKKKKW.",
        ".WKKPPPKKGW.",
        ".WKPPPPPGGW.",
        ".WPPPPPGGGW.",
        ".WWWWWWWWWW.",
        "............",
        "............",
    ],
    "documents": [  # page with a folded corner
        "............",
        "..WWWWWWP...",
        "..WWWWWWPP..",
        "..WKKKKWWW..",
        "..WWWWWWWW..",
        "..WKKKKKKW..",
        "..WWWWWWWW..",
        "..WKKKKKKW..",
        "..WWWWWWWW..",
        "..WKKKKWWW..",
        "..WWWWWWWW..",
        "............",
    ],
    "calculator": [
        "............",
        "..WWWWWWWW..",
        "..WKKKKKKW..",
        "..WKKKGGKW..",
        "..WKKKKKKW..",
        "..WWWWWWWW..",
        "..WPWPWPWW..",
        "..WWWWWWWW..",
        "..WPWPWYWW..",
        "..WWWWWWWW..",
        "..WPWPWYWW..",
        "..WWWWWWWW..",
    ],
    "notepad": [  # spiral pad
        "............",
        "..K.K.K.K...",
        ".WKWKWKWKWW.",
        ".WWWWWWWWWW.",
        ".WPPPPPPPPW.",
        ".WWWWWWWWWW.",
        ".WPPPPPPPPW.",
        ".WWWWWWWWWW.",
        ".WPPPPPWWWW.",
        ".WWWWWWWWWW.",
        "............",
        "............",
    ],
    "open-with": [  # arrow out of a box
        "............",
        "......WWWWW.",
        ".........WW.",
        "........WWW.",
        ".WWWW..WW.W.",
        ".W....WW....",
        ".W...WW...W.",
        ".W........W.",
        ".W........W.",
        ".WWWWWWWWWW.",
        "............",
        "............",
    ],
}


def grid(name):
    rows = [list(r) for r in TILE]
    assert len(rows) == 16 and all(len(r) == 16 for r in rows), "tile must be 16x16"
    g = GLYPHS[name]
    assert len(g) == 12 and all(len(r) == 12 for r in g), f"{name}: glyph must be 12x12"
    for y, row in enumerate(g):
        for x, c in enumerate(row):
            if c != ".":
                rows[y + 2][x + 2] = c
    return rows


def svg(rows):
    out = ['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 16 16" width="128" height="128" '
           'shape-rendering="crispEdges">']
    for y, row in enumerate(rows):
        x = 0
        while x < 16:
            c = row[x]
            if c == ".":
                x += 1
                continue
            run = x
            while run < 16 and row[run] == c:
                run += 1
            out.append(f'<rect x="{x}" y="{y}" width="{run - x}" height="1" fill="{PALETTE[c]}"/>')
            x = run
    out.append("</svg>\n")
    return "\n".join(out)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for name in GLYPHS:
        data = svg(grid(name))
        (OUT / f"predarch-{name}.svg").write_text(data)
        if name == "archpilot":
            (ROOT / "archpilot/archpilot.svg").write_text(data)
    print(f"{len(GLYPHS)} icons -> {OUT.relative_to(ROOT)}")
