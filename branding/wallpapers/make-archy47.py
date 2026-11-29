#!/usr/bin/env python3
"""Draw Archy47's own wallpapers: black, precise, one line of signal red.

    python3 branding/wallpapers/make-archy47.py      (needs python-pillow and python-numpy)

Writes archy47-*.png at 2560x1600 next to this script, then run make-index.py so
archy47-theme can match them to themes. Everything is drawn from code: no source art.
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = Path(__file__).resolve().parent
W, H = 2560, 1600
RED = np.array([210, 20, 44], float)
INK = np.array([12, 12, 14], float)
rng = np.random.default_rng(47)


def base(top=(18, 18, 21), bottom=(8, 8, 10), vignette=0.55):
    """Vertical gradient, soft vignette and fine film grain (stops banding)."""
    y = np.linspace(0, 1, H)[:, None, None]
    img = np.array(top, float) * (1 - y) + np.array(bottom, float) * y
    img = np.broadcast_to(img, (H, W, 3)).copy()
    yy, xx = np.mgrid[0:H, 0:W]
    d = np.sqrt(((xx - W / 2) / (W / 2)) ** 2 + ((yy - H / 2) / (H / 2)) ** 2)
    img *= (1 - vignette * np.clip(d - 0.35, 0, 1) ** 1.6)[..., None]
    return img


def grain(img, amount=2.2):
    img += rng.normal(0, amount, (H, W, 1))
    return img


def barcode(seed, n):
    """Widths of n alternating bars/gaps, like a printed code."""
    r = np.random.default_rng(seed)
    return r.choice([1, 1, 2, 2, 3, 4], n)


def bars(img, x0, x1, y0, y1, seed, colour, alpha, red_bar=None, fade=None):
    widths = barcode(seed, 95)
    unit = (x1 - x0) / widths.sum()
    x, on, i = x0, True, 0
    for w in widths:
        xe = x + w * unit
        if on:
            a = alpha
            c = RED if red_bar is not None and i == red_bar else colour
            sl = img[int(y0):int(y1), int(x):max(int(x) + 1, int(xe))]
            if fade is not None:
                f = fade[int(y0):int(y1), None, None]
                sl[:] = sl * (1 - a * f) + c * a * f
            else:
                sl[:] = sl * (1 - a) + c * a
            i += 1
        on = not on
        x = xe
    return img


def save(img, name):
    im = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))
    im.save(HERE / name, optimize=True)
    print("wrote", name)


def red_line(img, y, x0, x1, thickness=3, glow=26):
    """A thin red rule with a soft glow."""
    layer = Image.new("L", (W, H), 0)
    ImageDraw.Draw(layer).rectangle([x0, y - thickness // 2, x1, y + thickness // 2], fill=255)
    halo = np.array(layer.filter(ImageFilter.GaussianBlur(glow)), float) / 255 * 0.55
    core = np.array(layer, float) / 255
    a = np.clip(core + halo, 0, 1)[..., None]
    return img * (1 - a) + RED * a


def logo(img, cx, cy, scale, alpha=1.0):
    """Paste the pixel logo (branding/logo/logo-512.png) centred at cx, cy."""
    lg = Image.open(HERE.parent / "logo" / "logo-512.png").convert("RGBA")
    lg = lg.resize((int(lg.width * scale), int(lg.height * scale)), Image.NEAREST)
    a = np.array(lg, float)
    x0, y0 = int(cx - lg.width / 2), int(cy - lg.height / 2)
    sl = img[y0:y0 + lg.height, x0:x0 + lg.width]
    al = a[..., 3:4] / 255 * alpha
    sl[:] = sl * (1 - al) + a[..., :3] * al
    return img


# 1. Signature: the default. A wide, faint barcode, one red bar, a red rule, the logo.
img = base()
fade = np.clip(1 - np.abs(np.linspace(-1, 1, H)) * 1.15, 0, 1) ** 1.5
img = bars(img, 340, W - 340, 0, H, 47, np.array([60, 60, 66], float), 0.35, red_bar=31, fade=fade)
img = red_line(img, int(H * 0.66), int(W * 0.5 - 180), int(W * 0.5 + 180), 3, 22)
img = logo(img, W / 2, H * 0.47, 0.42)
save(grain(img), "archy47-signature.png")

# 2. Contract: near black, a tall barcode at the right edge fading into the dark.
img = base((14, 14, 16), (6, 6, 8), 0.4)
fade = np.clip(1.1 - np.linspace(0, 1, H), 0, 1) ** 0.8
img = bars(img, W * 0.62, W * 0.93, 0, H, 4747, np.array([210, 210, 214], float), 0.10, red_bar=18, fade=fade)
img = red_line(img, int(H * 0.82), int(W * 0.08), int(W * 0.34), 2, 18)
save(grain(img), "archy47-contract.png")

# 3. Pinstripe: dark charcoal with fine suit pinstripes and one red seam.
img = base((22, 22, 26), (10, 10, 12), 0.5)
xs = np.arange(W)
stripe = ((xs % 38) < 2).astype(float)[None, :, None] * 0.05
img = img * (1 - stripe) + 200 * stripe
seam = int(W * 0.618)
layer = Image.new("L", (W, H), 0)
ImageDraw.Draw(layer).rectangle([seam - 1, 0, seam + 1, H], fill=255)
a = np.clip(np.array(layer, float) / 255 + np.array(layer.filter(ImageFilter.GaussianBlur(30)), float) / 255 * 0.5, 0, 1)
a *= np.clip(1 - np.abs(np.linspace(-1, 1, H)) ** 2, 0, 1)[:, None]
img = img * (1 - a[..., None]) + RED * a[..., None]
save(grain(img), "archy47-pinstripe.png")

# 4. Signal: deep red dusk rising from the bottom, barcode silhouette along the horizon.
img = base((10, 8, 10), (10, 8, 10), 0.35)
y = np.linspace(0, 1, H)[:, None, None]
glow = np.clip((y - 0.45) / 0.55, 0, 1) ** 2.2
img = img * (1 - glow * 0.85) + np.array([120, 12, 28], float) * glow * 0.85
heights = rng.integers(40, 420, 200)
x = 0
for i, w in enumerate(barcode(9, 200)):
    xe = x + w * 7
    if i % 2 == 0:
        img[H - int(heights[i]):, int(x):int(xe)] = INK
    x = xe
    if x > W:
        break
save(grain(img), "archy47-signal.png")

# 5. Mono: the signature in greys only (for the mono theme).
img = base((20, 20, 22), (9, 9, 10))
fade = np.clip(1 - np.abs(np.linspace(-1, 1, H)) * 1.15, 0, 1) ** 1.5
img = bars(img, 340, W - 340, 0, H, 47, np.array([70, 70, 74], float), 0.35, fade=fade)
img = logo(img, W / 2, H * 0.47, 0.42)
g = img.mean(axis=2, keepdims=True)
img = np.repeat(g, 3, axis=2)
save(grain(img), "archy47-mono-signature.png")
