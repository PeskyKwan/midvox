#!/usr/bin/env python3
"""Animated before/after demo for the README. Outputs docs/demo.gif."""
import os
from PIL import Image, ImageDraw, ImageFont

W, H = 720, 360


def font(paths, size):
    for p in paths:
        if os.path.exists(p):
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


BOLD = ["/usr/share/fonts/truetype/liberation2/LiberationSans-Bold.ttf"]
REG = ["/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf"]
fb_title = font(BOLD, 30)
fb = font(BOLD, 20)
fr = font(REG, 18)
fr_s = font(REG, 16)


def lerp(a, b, t):
    return a + (b - a) * t


def lerpc(c1, c2, t):
    return tuple(int(round(lerp(c1[k], c2[k], t))) for k in range(3))


def smooth(t):
    return t * t * (3 - 2 * t)


def bar(d, x, y, w, h, frac, color):
    d.rounded_rectangle([x, y, x + w, y + h], radius=h/2, fill=(255, 255, 255, 30))
    fw = max(h, w * frac)
    d.rounded_rectangle([x, y, x + fw, y + h], radius=h/2, fill=color)


def frame(t):
    img = Image.new("RGB", (W, H))
    d = ImageDraw.Draw(img, "RGBA")
    for y in range(H):
        d.line([(0, y), (W, y)], fill=lerpc((50, 46, 104), (22, 20, 48), y / H))
    d = ImageDraw.Draw(img, "RGBA")

    on = t > 0.5
    d.text((40, 34), "Midvox", font=fb_title, fill=(255, 255, 255))

    # toggle pill
    px, py, pw, ph = W - 150, 40, 110, 34
    pill = lerpc((90, 90, 100), (74, 196, 120), smooth(min(1, max(0, (t - 0.4) / 0.2))))
    d.rounded_rectangle([px, py, px + pw, py + ph], radius=ph/2, fill=pill)
    knob_t = smooth(min(1, max(0, (t - 0.4) / 0.2)))
    kx = lerp(px + ph/2, px + pw - ph/2, knob_t)
    d.ellipse([kx - 13, py + 4, kx + 13, py + ph - 4], fill=(255, 255, 255))
    d.text((px - 52, py + 6), "OFF" if not on else "ON ", font=fr_s, fill=(220, 218, 240))

    dialogue = lerp(0.30, 0.80, t)
    effects = lerp(0.95, 0.52, t)
    dcol = lerpc((120, 112, 210), (150, 200, 255), t)
    ecol = lerpc((226, 86, 96), (110, 104, 160), t)   # loud red -> tamed

    # Dialogue row
    d.text((40, 150), "Dialogue", font=fb, fill=(235, 233, 248))
    bar(d, 200, 150, 470, 26, dialogue, dcol)
    # Effects row
    d.text((40, 210), "Effects", font=fb, fill=(235, 233, 248))
    bar(d, 200, 210, 470, 26, effects, ecol)

    cap = "Dialogue lifted · loud effects tamed" if on else "Dialogue buried under loud effects"
    ccol = (150, 210, 170) if on else (230, 150, 150)
    d.text((40, 285), cap, font=fr, fill=ccol)
    return img


frames = []
# hold OFF, OFF->ON, hold ON, ON->OFF
for _ in range(14):
    frames.append(frame(0.0))
for i in range(16):
    frames.append(frame(smooth(i / 15)))
for _ in range(16):
    frames.append(frame(1.0))
for i in range(16):
    frames.append(frame(1 - smooth(i / 15)))

out = os.path.join(os.path.dirname(__file__), "demo.gif")
frames[0].save(out, save_all=True, append_images=frames[1:], duration=60, loop=0, disposal=2, optimize=True)
print("Wrote docs/demo.gif (%d frames)" % len(frames))
