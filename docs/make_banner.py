#!/usr/bin/env python3
"""Midvox README hero banner. Outputs docs/banner.png (2x for crisp GitHub render)."""
import os
from PIL import Image, ImageDraw, ImageFont, ImageFilter

S = 2
W, H = 1280 * S, 440 * S
BAR_HEIGHTS = [0.40, 0.66, 1.0, 0.66, 0.40]


def font(paths, size):
    for p in paths:
        if os.path.exists(p):
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


BOLD = ["/usr/share/fonts/truetype/liberation2/LiberationSans-Bold.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf"]
REG = ["/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf"]
ITAL = ["/usr/share/fonts/truetype/liberation/LiberationSans-Italic.ttf"]


def lerp(c1, c2, t):
    return tuple(int(round(c1[k] + (c2[k] - c1[k]) * t)) for k in range(3))


img = Image.new("RGB", (W, H))
top, bot = (60, 55, 124), (17, 15, 38)
d = ImageDraw.Draw(img)
for y in range(H):
    d.line([(0, y), (W, y)], fill=lerp(top, bot, y / H))

# faint giant center-peak bars on the right (decorative)
ov = Image.new("RGBA", (W, H), (0, 0, 0, 0))
od = ImageDraw.Draw(ov)
cx = W * 0.80
barW = 30 * S
gap = 26 * S
n = len(BAR_HEIGHTS)
totalW = n * barW + (n - 1) * gap
x = cx - totalW / 2
maxH = H * 0.62
for frac in BAR_HEIGHTS:
    h = maxH * frac
    od.rounded_rectangle([x, H/2 - h/2, x + barW, H/2 + h/2], radius=barW/2, fill=(255, 255, 255, 22))
    x += barW + gap
img = Image.alpha_composite(img.convert("RGBA"), ov).convert("RGB")
d = ImageDraw.Draw(img)

# app icon
icon = Image.open(os.path.join(os.path.dirname(__file__), "..", "Icon", "icon_1024.png")).convert("RGBA")
isz = 188 * S
icon = icon.resize((isz, isz), Image.LANCZOS)
img.paste(icon, (96 * S, (H - isz) // 2), icon)

# text block
tx = 320 * S
d.text((tx, 150 * S), "Midvox", font=font(BOLD, 70 * S), fill=(255, 255, 255))
d.text((tx + 3 * S, 240 * S), "Hear every word.", font=font(ITAL, 30 * S), fill=(202, 198, 242))
d.text((tx + 3 * S, 292 * S),
       "Boost movie dialogue · tame loud effects — live, on your Mac.",
       font=font(REG, 21 * S), fill=(176, 172, 210))

img.save(os.path.join(os.path.dirname(__file__), "banner.png"))
print("Wrote docs/banner.png (%dx%d)" % (W, H))
