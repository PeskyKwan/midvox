#!/usr/bin/env python3
"""
Midvox DMG background art + a layout preview.

Window is 660x420 points; everything is drawn at 2x (1320x840 px) so it stays
crisp on Retina. The icon CENTER positions here must match `icon_locations`
in dmg_settings.py exactly — that's what keeps the arrow aligned.

Outputs (into this Icon/ folder):
  dmg_background.png  — the art only (no icons); used by dmgbuild
  dmg_preview.png     — art + the real Midvox icon + a stand-in Applications
                        folder, so you can approve the alignment/look
"""

import os
from PIL import Image, ImageDraw, ImageFont, ImageFilter

S = 2                      # 2x supersample for Retina
W, H = 660 * S, 420 * S

# Icon centres (in POINTS) — keep in sync with dmg_settings.py icon_locations.
APP_PT = (175, 238)
APPLICATIONS_PT = (485, 238)
ICON_PT = 128              # icon size in points


def font(paths, size):
    for p in paths:
        if os.path.exists(p):
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


BOLD = ["/usr/share/fonts/truetype/liberation2/LiberationSans-Bold.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf"]
REG = ["/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf",
       "/usr/share/fonts/truetype/liberation2/LiberationSans-Regular.ttf"]
ITAL = ["/usr/share/fonts/truetype/liberation/LiberationSans-Italic.ttf",
        "/usr/share/fonts/truetype/liberation2/LiberationSans-Italic.ttf"]


def centered(draw, cx, y, text, fnt, fill):
    l, t, r, b = draw.textbbox((0, 0), text, font=fnt)
    draw.text((cx - (r - l) / 2, y - (b - t) / 2), text, font=fnt, fill=fill)


def lerp(c1, c2, t):
    return tuple(int(round(c1[k] + (c2[k] - c1[k]) * t)) for k in range(3))


def make_background():
    img = Image.new("RGB", (W, H), (20, 18, 46))
    px = img.load()
    top, bot = (58, 53, 120), (18, 16, 38)          # deep indigo gradient
    for y in range(H):
        col = lerp(top, bot, y / H)
        for x in range(W):
            px[x, y] = col
    # soft glow top-center
    glow = Image.new("L", (W, H), 0)
    gd = ImageDraw.Draw(glow)
    gd.ellipse([W/2 - 380*S/1, 0 - 220*S, W/2 + 380*S/1, 240*S], fill=70)
    glow = glow.filter(ImageFilter.GaussianBlur(120))
    img = Image.composite(Image.new("RGB", (W, H), (120, 112, 210)), img, glow)

    d = ImageDraw.Draw(img, "RGBA")

    # Title + tagline
    centered(d, W/2, 62*S, "Midvox", font(BOLD, 40*S), (255, 255, 255))
    centered(d, W/2, 104*S, "Hear every word.", font(ITAL, 17*S), (201, 197, 240))

    # Arrow, centred on the icon row, pointing at Applications
    y = APP_PT[1] * S
    x0 = 262 * S
    x1 = 398 * S
    th = 11 * S
    head_l = 26 * S
    head_h = 19 * S
    col = (210, 206, 248, 240)
    d.rounded_rectangle([x0, y - th/2, x1 - head_l + 2*S, y + th/2], radius=th/2, fill=col)
    d.polygon([(x1 - head_l, y - head_h), (x1, y), (x1 - head_l, y + head_h)], fill=col)

    # Instruction + footer (kept clear of the Finder icon labels)
    centered(d, W/2, 352*S, "Drag Midvox into the Applications folder",
             font(REG, 15*S), (223, 221, 245))
    centered(d, W/2, 397*S, "Requires macOS 14.4 or later",
             font(REG, 11*S), (150, 146, 188))

    return img


def applications_folder(size):
    """A simple stand-in macOS Applications folder icon (preview only)."""
    s = size
    im = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    blue1, blue2 = (94, 170, 232), (40, 120, 205)
    # back tab + body
    d.rounded_rectangle([s*0.08, s*0.20, s*0.50, s*0.34], radius=s*0.05, fill=blue1)
    grad = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    gd = ImageDraw.Draw(grad)
    for i in range(int(s*0.28), int(s*0.86)):
        t = (i - s*0.28) / (s*0.58)
        gd.line([(s*0.07, i), (s*0.93, i)], fill=lerp(blue1, blue2, t) + (255,))
    body = Image.new("L", (s, s), 0)
    ImageDraw.Draw(body).rounded_rectangle([s*0.07, s*0.28, s*0.93, s*0.86], radius=s*0.09, fill=255)
    im.paste(grad, (0, 0), body)
    d = ImageDraw.Draw(im)
    centered(d, s/2, s*0.59, "A", font(BOLD, int(s*0.42)), (255, 255, 255, 235))
    return im


def make_preview(bg):
    cv = bg.copy().convert("RGBA")
    icon_px = ICON_PT * S
    # Real Midvox icon
    midvox = Image.open("icon_1024.png").convert("RGBA").resize((icon_px, icon_px), Image.LANCZOS)
    ax, ay = APP_PT[0]*S, APP_PT[1]*S
    cv.alpha_composite(midvox, (int(ax - icon_px/2), int(ay - icon_px/2)))
    # Stand-in Applications folder
    apps = applications_folder(icon_px)
    bx, by = APPLICATIONS_PT[0]*S, APPLICATIONS_PT[1]*S
    cv.alpha_composite(apps, (int(bx - icon_px/2), int(by - icon_px/2)))
    # icon labels (Finder draws these under icons)
    d = ImageDraw.Draw(cv)
    centered(d, ax, ay + icon_px/2 + 13*S, "Midvox", font(REG, 13*S), (240, 240, 245))
    centered(d, bx, by + icon_px/2 + 13*S, "Applications", font(REG, 13*S), (240, 240, 245))
    cv.convert("RGB").save("dmg_preview.png")


if __name__ == "__main__":
    bg = make_background()                       # rendered at 2x (1320x840) for smooth AA
    # dmgbuild sizes the installer window to the BACKGROUND image's pixel size, and
    # the icon_locations in dmg_settings.py are in 660x420 points — so the saved
    # background MUST be exactly 660x420 or the window opens the wrong size and the
    # icons fall off the art. Downscale the 2x render to 1x for crisp-enough output.
    bg.resize((660, 420), Image.LANCZOS).save("dmg_background.png")
    make_preview(bg)                             # hi-res preview for review only
    print("Wrote dmg_background.png (660x420) and dmg_preview.png")
