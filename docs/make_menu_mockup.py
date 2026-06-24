#!/usr/bin/env python3
"""Midvox menu-bar UI mockup for the README. Outputs docs/menu.png."""
import os
from PIL import Image, ImageDraw, ImageFont, ImageFilter

S = 2
W, H = 760 * S, 560 * S
BAR_HEIGHTS = [0.40, 0.66, 1.0, 0.66, 0.40]


def font(paths, size):
    for p in paths:
        if os.path.exists(p):
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


REG = ["/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf"]
BOLD = ["/usr/share/fonts/truetype/liberation2/LiberationSans-Bold.ttf"]


def lerp(c1, c2, t):
    return tuple(int(round(c1[k] + (c2[k] - c1[k]) * t)) for k in range(3))


# ---- backdrop: soft brand gradient ----
img = Image.new("RGB", (W, H))
d = ImageDraw.Draw(img)
top, bot = (74, 68, 150), (32, 29, 70)
for y in range(H):
    d.line([(0, y), (W, y)], fill=lerp(top, bot, y / H))

# ---- menu bar strip ----
barH = 30 * S
strip = Image.new("RGBA", (W, barH), (250, 250, 252, 235))
img.paste(strip, (0, 0), strip)
d = ImageDraw.Draw(img, "RGBA")

# menu-bar center-peak glyph (active = solid dark), near right
def peak(cx, cy, h, bw, gap, color):
    n = len(BAR_HEIGHTS)
    total = n * bw + (n - 1) * gap
    x = cx - total / 2
    for frac in BAR_HEIGHTS:
        bh = h * frac
        d.rounded_rectangle([x, cy - bh/2, x + bw, cy + bh/2], radius=bw/2, fill=color)
        x += bw + gap

glyph_cx = W - 70 * S
peak(glyph_cx, barH/2, 15 * S, 2.6 * S, 1.7 * S, (40, 40, 44, 255))

# ---- dropdown menu panel ----
mw = 330 * S
mx = W - mw - 36 * S
my = barH + 6 * S
rows = [
    ("toggle", "Disable"),
    ("sep", None),
    ("dim", "Preset"),
    ("item", "Gentle"),
    ("check", "Medium"),
    ("item", "Aggressive"),
    ("sep", None),
    ("meter", None),
    ("sync", "If lips drift → player delay  −50 ms"),
    ("sep", None),
    ("item", "About Midvox"),
    ("sep", None),
    ("item", "Quit"),
]
rowH = 30 * S
sepH = 13 * S
pad = 14 * S
icol = mx + 34 * S          # text column (after icon gutter)

# panel height
mh = pad * 2
for kind, _ in rows:
    mh += sepH if kind == "sep" else rowH

# shadow + panel
sh = Image.new("RGBA", (W, H), (0, 0, 0, 0))
ImageDraw.Draw(sh).rounded_rectangle([mx, my, mx + mw, my + mh], radius=12*S, fill=(0, 0, 0, 90))
sh = sh.filter(ImageFilter.GaussianBlur(11*S))
img = Image.alpha_composite(img.convert("RGBA"), sh)
d = ImageDraw.Draw(img, "RGBA")
d.rounded_rectangle([mx, my, mx + mw, my + mh], radius=12*S, fill=(252, 252, 253, 255))

f = font(REG, 14*S)
fb = font(BOLD, 14*S)
fdim = font(REG, 12*S)
ink = (28, 28, 32, 255)
gray = (150, 150, 156, 255)

y = my + pad
for kind, label in rows:
    if kind == "sep":
        d.line([(mx + 12*S, y + sepH/2), (mx + mw - 12*S, y + sepH/2)], fill=(0, 0, 0, 28), width=1)
        y += sepH
        continue
    cy = y + rowH/2
    if kind == "toggle":
        d.rectangle([mx + 16*S, cy - 5*S, mx + 26*S, cy + 5*S], fill=ink)   # stop square
        d.text((icol, cy), label, font=f, fill=ink, anchor="lm")
    elif kind == "dim":
        d.text((icol, cy), label, font=fdim, fill=gray, anchor="lm")
    elif kind == "check":
        # checkmark
        d.line([(mx + 16*S, cy), (mx + 21*S, cy + 5*S)], fill=ink, width=2*S)
        d.line([(mx + 21*S, cy + 5*S), (mx + 29*S, cy - 6*S)], fill=ink, width=2*S)
        d.text((icol, cy), label, font=f, fill=ink, anchor="lm")
    elif kind == "item":
        d.text((icol, cy), label, font=f, fill=ink, anchor="lm")
    elif kind == "meter":
        d.text((icol, cy), "Effects", font=f, fill=ink, anchor="lm")
        # meter bars
        bx = icol + 78*S
        filled = 5
        for i in range(8):
            col = (90, 80, 200, 255) if i < filled else (210, 210, 216, 255)
            d.rounded_rectangle([bx, cy - 7*S, bx + 7*S, cy + 7*S], radius=2*S, fill=col)
            bx += 11*S
        d.text((mx + mw - 16*S, cy), "−7.2 dB", font=fdim, fill=gray, anchor="rm")
    elif kind == "sync":
        d.text((icol, cy), label, font=fdim, fill=(90, 90, 96, 255), anchor="lm")
    y += rowH

img.convert("RGB").save(os.path.join(os.path.dirname(__file__), "menu.png"))
print("Wrote docs/menu.png (%dx%d)" % (W, H))
