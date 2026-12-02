#!/usr/bin/env python3
"""Write index.json: the accent colour of every Archelon wallpaper, so archelon-theme
can give each theme a matching wallpaper without image libraries at runtime.

    python3 branding/wallpapers/make-index.py     (needs python-pillow; run after adding wallpapers)

It first strips each PNG's metadata (text, XMP, EXIF): image generators write the
account name, the prompt and a job ID there, which mustn't ship. The pixels are untouched.

Accent = the average hue of the wallpaper's vivid pixels (saturated and not too dark),
plus how colourful the image is overall (so the grey themes can pick the greyest ones)
and how light it is (so mono, grey and white each get their own).
"""
import colorsys
import json
import math
import struct
from pathlib import Path

from PIL import Image

here = Path(__file__).resolve().parent

# PNG chunks that carry the picture; everything else (tEXt, iTXt, zTXt, eXIf, tIME) goes.
KEEP = {b"IHDR", b"PLTE", b"IDAT", b"IEND", b"sRGB", b"gAMA", b"cHRM", b"iCCP", b"pHYs",
        b"sBIT", b"bKGD", b"tRNS"}


def strip_png(path):
    data = path.read_bytes()
    out, pos = [data[:8]], 8
    while pos < len(data):
        (n,) = struct.unpack(">I", data[pos:pos + 4])
        if data[pos + 4:pos + 8] in KEEP:
            out.append(data[pos:pos + 12 + n])
        pos += 12 + n
    clean = b"".join(out)
    if clean != data:
        path.write_bytes(clean)
        print(f"{path.name}: metadata removed")


for f in sorted(here.glob("*.png")):
    strip_png(f)

index = {}
for f in sorted(here.glob("*.png")) + sorted(here.glob("*.jpg")):
    im = Image.open(f).convert("RGB").resize((96, 60))
    x = y = weight = light = 0.0
    vivid = 0
    pixels = list(im.get_flattened_data() if hasattr(im, "get_flattened_data") else im.getdata())
    for r, g, b in pixels:
        h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
        light += (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255
        if s > 0.35 and v > 0.2:
            w = s * v
            x += math.cos(h * 2 * math.pi) * w
            y += math.sin(h * 2 * math.pi) * w
            weight += w
            vivid += 1
    hue = (math.degrees(math.atan2(y, x)) % 360) if weight else 0.0
    colourful = vivid / len(pixels)
    r, g, b = colorsys.hsv_to_rgb(hue / 360, 0.8, 0.9)
    index[f.name] = {
        "hue": round(hue, 1),
        "colourful": round(colourful, 3),
        "accent": "#%02x%02x%02x" % (round(r * 255), round(g * 255), round(b * 255)),
        "light": round(light / len(pixels), 3),
    }

# Archelon's own wallpapers are near-black with one thin red line, too little colour to
# measure, so they would count as grey. Say what they are: signal red.
for name in ("archelon-signature.png", "archelon-carapace.png", "archelon-pinstripe.png", "archelon-tide.png"):
    if name in index:
        index[name].update(hue=352.0, colourful=0.05, accent="#d2142c")

(here / "index.json").write_text(json.dumps(index, indent=1) + "\n")
print(f"index.json: {len(index)} wallpapers")
