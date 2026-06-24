#!/usr/bin/env python3
"""
Turn the agent-generated icon photo (squircle on white, with a baked drop shadow)
into a clean macOS app icon:
  - cut out just the indigo squircle + white bars
  - restore transparent corners, drop the baked shadow (macOS adds its own)
  - rescale to the standard ~80% macOS icon grid, centered on 1024
  - emit a true multi-resolution AppIcon.icns + master PNG + preview

Run from the Icon/ folder:  python3 icon_from_image.py
"""

import io
import struct
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage

SRC = "../photo_2026-06-24_04-34-36.jpg"
BG_LIGHT_THRESHOLD = 170     # min-channel above this = background/shadow (light)
ICON_BODY_FRAC = 0.80        # squircle body as fraction of the 1024 canvas


def extract_squircle(path):
    im = Image.open(path).convert("RGB")
    arr = np.asarray(im).astype(np.int16)
    mn = arr.min(axis=2)

    bg_like = mn > BG_LIGHT_THRESHOLD               # background + soft shadow + (interior bars)
    lbl, _ = ndimage.label(bg_like)
    border_labels = set(lbl[0, :]) | set(lbl[-1, :]) | set(lbl[:, 0]) | set(lbl[:, -1])
    border_labels.discard(0)
    outside = np.isin(lbl, list(border_labels))     # only the bg region touching the border
    inside = ndimage.binary_fill_holes(~outside)    # squircle body + bars, solid

    inside = ndimage.binary_erosion(inside, iterations=1)   # shave the lightest 1px fringe
    alpha = Image.fromarray((inside * 255).astype(np.uint8), "L")
    alpha = alpha.filter(ImageFilter.GaussianBlur(0.6))     # gentle anti-alias

    rgba = im.convert("RGBA")
    rgba.putalpha(alpha)
    bbox = alpha.point(lambda v: 255 if v > 10 else 0).getbbox()
    return rgba.crop(bbox)


def fit_to_grid(squircle, canvas_px=1024, body_frac=ICON_BODY_FRAC):
    target = int(round(canvas_px * body_frac))
    cw, ch = squircle.size
    s = target / max(cw, ch)
    resized = squircle.resize((max(1, round(cw * s)), max(1, round(ch * s))), Image.LANCZOS)
    canvas = Image.new("RGBA", (canvas_px, canvas_px), (0, 0, 0, 0))
    canvas.alpha_composite(resized, ((canvas_px - resized.size[0]) // 2,
                                     (canvas_px - resized.size[1]) // 2))
    return canvas


def png_bytes(im):
    buf = io.BytesIO(); im.save(buf, format="PNG"); return buf.getvalue()


def build_icns(master, path):
    types = [(b"icp4", 16), (b"icp5", 32),
             (b"ic07", 128), (b"ic08", 256), (b"ic09", 512), (b"ic10", 1024),
             (b"ic11", 32), (b"ic12", 64), (b"ic13", 256), (b"ic14", 512)]
    body = b""
    for typ, sz in types:
        data = png_bytes(master.resize((sz, sz), Image.LANCZOS))
        body += typ + struct.pack(">I", len(data) + 8) + data
    open(path, "wb").write(b"icns" + struct.pack(">I", len(body) + 8) + body)
    return [(t.decode(), s) for t, s in types]


def make_preview(master, path):
    W, H = 900, 520
    cv = Image.new("RGBA", (W, H), (245, 245, 247, 255))
    d = ImageDraw.Draw(cv)
    icon = master.resize((300, 300), Image.LANCZOS)
    cv.alpha_composite(icon, (60, 60))
    d.rounded_rectangle([430, 40, 860, 380], radius=40, fill=(28, 28, 30, 255))
    cv.alpha_composite(icon, (495, 60))
    x = 60
    for s in (128, 64, 32, 16):
        cv.alpha_composite(master.resize((s, s), Image.LANCZOS), (x, 470 - s))
        x += s + 36
    cv.convert("RGB").save(path)


if __name__ == "__main__":
    squircle = extract_squircle(SRC)
    master = fit_to_grid(squircle)
    master.save("icon_1024.png")
    entries = build_icns(master, "AppIcon.icns")
    make_preview(master, "preview.png")
    print("squircle crop size:", squircle.size, "-> master 1024 grid")
    print("wrote icon_1024.png, AppIcon.icns, preview.png")
    print("icns entries:", entries)
