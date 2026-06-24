#!/usr/bin/env python3
"""
Midvox app icon generator — the "center peak" design.

Indigo (#3B3791) squircle with a subtle vertical gradient + soft depth shadow,
and five white rounded bars forming a symmetric center peak (dialogue up,
sides down). Renders a true multi-resolution AppIcon.icns plus a 1024 master
PNG and an approval preview.

Run:  python3 make_icon.py        (writes into this Icon/ folder)
"""

import io
import math
import struct
from PIL import Image, ImageDraw, ImageFilter

WORK = 4096                       # supersampled working canvas
INDIGO      = (59, 55, 145)       # #3B3791 base
GRAD_TOP    = (78, 73, 172)       # lighter (top)
GRAD_BOTTOM = (44, 41, 110)       # darker  (bottom)
BAR_HEIGHTS = [0.40, 0.66, 1.0, 0.66, 0.40]


def superellipse(cx, cy, a, n=5.0, steps=1440):
    pts = []
    for i in range(steps):
        t = 2 * math.pi * i / steps
        ct, st = math.cos(t), math.sin(t)
        x = cx + a * math.copysign(abs(ct) ** (2.0 / n), ct)
        y = cy + a * math.copysign(abs(st) ** (2.0 / n), st)
        pts.append((x, y))
    return pts


def lerp(c1, c2, t):
    return tuple(int(round(c1[k] + (c2[k] - c1[k]) * t)) for k in range(3))


def make_master(size=WORK):
    cx = cy = size / 2
    margin = size * 0.098
    a = (size - 2 * margin) / 2          # half-side of the squircle
    Sp = 2 * a

    # Squircle mask (superellipse, Apple-like n=5).
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).polygon(superellipse(cx, cy, a, n=5.0), fill=255)

    # Vertical gradient body.
    grad = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    gd = ImageDraw.Draw(grad)
    y0 = cy - a
    for y in range(size):
        t = min(1.0, max(0.0, (y - y0) / Sp))
        gd.line([(0, y), (size, y)], fill=lerp(GRAD_TOP, GRAD_BOTTOM, t) + (255,))
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    img.paste(grad, (0, 0), mask)

    # Bar geometry.
    barW = 0.075 * Sp
    gap = 0.052 * Sp
    n = len(BAR_HEIGHTS)
    totalW = n * barW + (n - 1) * gap
    startX = cx - totalW / 2
    maxH = 0.52 * Sp
    radius = barW / 2

    def bar_rects():
        out = []
        for i, frac in enumerate(BAR_HEIGHTS):
            h = maxH * frac
            x = startX + i * (barW + gap)
            ytop = cy - h / 2
            out.append((x, ytop, x + barW, ytop + h))
        return out

    # Soft depth shadow under the bars (clipped to the squircle).
    shadow = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    dy = size * 0.006
    for (x0, y0r, x1, y1r) in bar_rects():
        sd.rounded_rectangle([x0, y0r + dy, x1, y1r + dy], radius=radius, fill=(12, 11, 38, 150))
    shadow = shadow.filter(ImageFilter.GaussianBlur(size * 0.008))
    shadow_clipped = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    shadow_clipped.paste(shadow, (0, 0), mask)
    img = Image.alpha_composite(img, shadow_clipped)

    # White bars.
    bars = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    bd = ImageDraw.Draw(bars)
    for r in bar_rects():
        bd.rounded_rectangle(list(r), radius=radius, fill=(255, 255, 255, 255))
    img = Image.alpha_composite(img, bars)
    return img


def png_bytes(im):
    buf = io.BytesIO()
    im.save(buf, format="PNG")
    return buf.getvalue()


def build_icns(master, path):
    # type code -> pixel size  (mirrors what iconutil emits from a full .iconset)
    types = [
        (b"icp4", 16), (b"icp5", 32),
        (b"ic07", 128), (b"ic08", 256), (b"ic09", 512), (b"ic10", 1024),
        (b"ic11", 32), (b"ic12", 64), (b"ic13", 256), (b"ic14", 512),
    ]
    body = b""
    for typ, sz in types:
        data = png_bytes(master.resize((sz, sz), Image.LANCZOS))
        body += typ + struct.pack(">I", len(data) + 8) + data
    icns = b"icns" + struct.pack(">I", len(body) + 8) + body
    with open(path, "wb") as f:
        f.write(icns)
    return [(t.decode(), s) for t, s in types]


# ---- menu-bar glyph mock (for the preview only; real one is drawn in Swift) ----
def menubar_glyph(box, color):
    w, h = box
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    barW = w * 0.115
    gap = w * 0.075
    n = len(BAR_HEIGHTS)
    totalW = n * barW + (n - 1) * gap
    startX = (w - totalW) / 2
    maxH = h * 0.9
    for i, frac in enumerate(BAR_HEIGHTS):
        bh = maxH * frac
        x = startX + i * (barW + gap)
        y = h / 2 - bh / 2
        d.rounded_rectangle([x, y, x + barW, y + bh], radius=barW / 2, fill=color)
    return im


def make_preview(master, path):
    W, H = 1040, 600
    cv = Image.new("RGBA", (W, H), (245, 245, 247, 255))
    d = ImageDraw.Draw(cv)

    icon = master.resize((300, 300), Image.LANCZOS)
    cv.alpha_composite(icon, (60, 60))                      # on light

    d.rounded_rectangle([440, 40, 980, 380], radius=40, fill=(28, 28, 30, 255))  # dark card
    cv.alpha_composite(icon, (560, 60))                     # on dark

    # scaling row: 128 / 64 / 32 / 16
    x = 60
    for s in (128, 64, 32, 16):
        cv.alpha_composite(master.resize((s, s), Image.LANCZOS), (x, 470 - s))
        x += s + 36

    # menu-bar glyph mocks
    d.rounded_rectangle([470, 430, 980, 500], radius=14, fill=(236, 236, 238, 255))  # light bar
    cv.alpha_composite(menubar_glyph((36, 32), (40, 40, 42, 255)), (505, 430 + 19))
    cv.alpha_composite(menubar_glyph((36, 32), (40, 40, 42, 140)), (560, 430 + 19))
    d.rounded_rectangle([470, 515, 980, 585], radius=14, fill=(40, 40, 42, 255))     # dark bar
    cv.alpha_composite(menubar_glyph((36, 32), (255, 255, 255, 255)), (505, 515 + 19))
    cv.alpha_composite(menubar_glyph((36, 32), (255, 255, 255, 150)), (560, 515 + 19))

    cv.convert("RGB").save(path)


if __name__ == "__main__":
    master = make_master(WORK)
    master.resize((1024, 1024), Image.LANCZOS).save("icon_1024.png")
    entries = build_icns(master.resize((1024, 1024), Image.LANCZOS), "AppIcon.icns")
    make_preview(master, "preview.png")
    print("Wrote icon_1024.png, AppIcon.icns, preview.png")
    print("icns entries:", entries)
