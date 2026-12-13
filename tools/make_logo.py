"""Noobs Forever Dungeon Mapper logo: a gold-ringed parchment emblem with a little dungeon map, a dashed route
from the blue portal to a skull boss pin, and a NOOBS FOREVER banner. Draws at 1200 px, saves 400 px (CurseForge)
and 1024 px, each with the banner (logo-*) and without (logo-icon-*), plus a preview sheet.

    python3 -P tools/make_logo.py art/icons/dungeon-portal.png art/logo

Needs Pillow and numpy, and the URW Bookman font (Debian/Ubuntu: fonts-urw-base35).
The portal is cut from the maintainer's own picture (art/icons/dungeon-portal.png, see CREDITS.md)."""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

S = 1200
C = S / 2
FONT = "/usr/share/fonts/opentype/urw-base35/URWBookman-Demi.otf"
rng = np.random.default_rng(7)


def radial(size, inner, outer, power=1.6):
    y, x = np.mgrid[0:size, 0:size]
    d = np.sqrt((x - size / 2) ** 2 + (y - size / 2) ** 2) / (size / 2)
    t = np.clip(d, 0, 1) ** power
    out = np.zeros((size, size, 3))
    for i in range(3):
        out[..., i] = inner[i] * (1 - t) + outer[i] * t
    return out


def background():
    # deep night-blue stone, lighter in the middle
    img = radial(S, (34, 52, 74), (8, 12, 20), 1.3)
    noise = rng.normal(0, 6, (S, S, 1))
    return Image.fromarray(np.clip(img + noise, 0, 255).astype("uint8")).convert("RGBA")


def parchment(radius):
    size = int(radius * 2)
    base = radial(size, (226, 204, 156), (150, 110, 62), 2.2)
    grain = Image.fromarray((rng.random((size // 6, size // 6)) * 255).astype("uint8")).resize((size, size), Image.BICUBIC)
    grain = np.array(grain.filter(ImageFilter.GaussianBlur(3)), dtype=float)[..., None] / 255 - 0.5
    img = np.clip(base + grain * 26 + rng.normal(0, 3, (size, size, 1)), 0, 255).astype("uint8")
    tile = Image.fromarray(img).convert("RGBA")
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).ellipse((0, 0, size - 1, size - 1), fill=255)
    tile.putalpha(mask)
    return tile


def gold_ring(draw, r_out, r_in):
    # several rings, light to dark, for a metal look
    steps = [(r_out, (92, 62, 18)), (r_out - 6, (214, 170, 72)), (r_out - 18, (248, 214, 120)),
             (r_out - 30, (196, 148, 54)), (r_in + 8, (120, 80, 24)), (r_in, (70, 46, 14))]
    for r, col in steps:
        draw.ellipse((C - r, C - r, C + r, C + r), fill=col)


ROOMS = [  # (x, y, w, h) in 0..1 of the disc box: entrance bottom-left, boss top-right, a dead end bottom-right
    (0.12, 0.56, 0.25, 0.21), (0.42, 0.53, 0.21, 0.25), (0.33, 0.24, 0.27, 0.19), (0.64, 0.20, 0.23, 0.22),
    (0.70, 0.52, 0.19, 0.17),
]
CORRIDORS = [((0.36, 0.665), (0.43, 0.665)), ((0.515, 0.54), (0.475, 0.40)), ((0.59, 0.32), (0.65, 0.31)),
             ((0.62, 0.62), (0.71, 0.61))]
ROUTE = [(0.235, 0.665), (0.525, 0.665), (0.465, 0.335), (0.755, 0.31)]
DETOUR = [(0.525, 0.665), (0.60, 0.615), (0.70, 0.605), (0.775, 0.60)]  # the noob's wrong turn, to a "?"


def dungeon(layer, box):
    x0, y0, w = box[0], box[1], box[2] - box[0]
    d = ImageDraw.Draw(layer)
    P = lambda fx, fy: (x0 + fx * w, y0 + fy * w)
    ink, floor = (96, 66, 34, 255), (236, 216, 170, 255)
    for (a, b) in CORRIDORS:
        d.line([P(*a), P(*b)], fill=ink, width=int(w * 0.075))
    for (rx, ry, rw, rh) in ROOMS:
        d.rounded_rectangle([P(rx, ry), P(rx + rw, ry + rh)], radius=int(w * 0.03), fill=ink)
    for (a, b) in CORRIDORS:
        d.line([P(*a), P(*b)], fill=floor, width=int(w * 0.045))
    for (rx, ry, rw, rh) in ROOMS:
        pad = w * 0.014
        d.rounded_rectangle([P(rx, ry)[0] + pad, P(rx, ry)[1] + pad, P(rx + rw, ry + rh)[0] - pad,
                             P(rx + rw, ry + rh)[1] - pad], radius=int(w * 0.022), fill=floor)
    def dashed(points, colour, width, dash, gap):
        for (ax, ay), (bx, by) in zip(points, points[1:]):
            length = math.hypot(bx - ax, by - ay)
            ux, uy = (bx - ax) / length, (by - ay) / length
            t = 0
            while t < length:
                e = min(t + dash, length)
                d.line([(ax + ux * t, ay + uy * t), (ax + ux * e, ay + uy * e)], fill=colour, width=width)
                t = e + gap
    dashed([P(*p) for p in DETOUR], (150, 110, 70, 200), int(w * 0.011), w * 0.02, w * 0.02)
    qx, qy = P(0.795, 0.605)
    qfont = ImageFont.truetype(FONT, int(w * 0.11))
    d.text((qx, qy), "?", font=qfont, fill=(120, 80, 40, 255), anchor="mm")
    # the route: gold dashes
    pts = [P(*p) for p in ROUTE]
    dash, gap, width = w * 0.035, w * 0.022, int(w * 0.02)
    for (ax, ay), (bx, by) in zip(pts, pts[1:]):
        length = math.hypot(bx - ax, by - ay)
        ux, uy = (bx - ax) / length, (by - ay) / length
        t = 0
        while t < length:
            e = min(t + dash, length)
            d.line([(ax + ux * t, ay + uy * t), (ax + ux * e, ay + uy * e)], fill=(196, 140, 30, 255), width=width)
            t = e + gap
    return pts


def portal(src, size):
    img = Image.open(src).convert("RGBA")
    cx, cy, r = 128, 124, 60
    crop = img.crop((cx - r, cy - r, cx + r, cy + r)).resize((size, size), Image.LANCZOS)
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).ellipse((2, 2, size - 3, size - 3), fill=255)
    crop.putalpha(mask.filter(ImageFilter.GaussianBlur(2)))
    return crop


def skull_pin(size):
    """a red map marker (teardrop) with a white skull, its tip at the bottom middle"""
    W, H = size, int(size * 1.35)
    pin = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(pin)
    r = W * 0.46
    cx, cy = W / 2, r + W * 0.04
    tip = (cx, H - 2)
    for grow, col in ((6, (60, 10, 8, 255)), (0, (196, 36, 28, 255))):
        d.ellipse((cx - r - grow / 2, cy - r - grow / 2, cx + r + grow / 2, cy + r + grow / 2), fill=col)
        ang = math.radians(38)
        d.polygon([(cx - r * math.sin(ang) - grow / 2, cy + r * math.cos(ang)), (tip[0], tip[1] - (0 if grow else 6)),
                   (cx + r * math.sin(ang) + grow / 2, cy + r * math.cos(ang))], fill=col)
    d.ellipse((cx - r * 0.75, cy - r * 0.85, cx + r * 0.2, cy - r * 0.2), fill=(230, 80, 64, 255))  # shine
    # skull
    s = r * 0.62
    bone, dark = (250, 244, 228, 255), (60, 10, 8, 255)
    d.ellipse((cx - s, cy - s * 1.05, cx + s, cy + s * 0.75), fill=bone)
    d.rounded_rectangle((cx - s * 0.55, cy + s * 0.35, cx + s * 0.55, cy + s * 1.0), radius=s * 0.18, fill=bone)
    for ex in (-1, 1):
        d.ellipse((cx + ex * s * 0.42 - s * 0.27, cy - s * 0.25, cx + ex * s * 0.42 + s * 0.27, cy + s * 0.25), fill=dark)
    d.polygon([(cx, cy + s * 0.25), (cx - s * 0.12, cy + s * 0.48), (cx + s * 0.12, cy + s * 0.48)], fill=dark)
    for tx in (-0.25, 0.0, 0.25):
        d.line([(cx + tx * s, cy + s * 0.62), (cx + tx * s, cy + s * 0.98)], fill=dark, width=max(2, int(s * 0.08)))
    return pin


def banner(text):
    w, h = int(S * 0.9), int(S * 0.2)
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    fold = int(h * 0.22)
    band = (int(w * 0.07), int(h * 0.12), w - int(w * 0.07), h - int(h * 0.12))
    for side in (-1, 1):  # the tails behind
        x = band[0] if side < 0 else band[2]
        tail = [(x - side * w * 0.03, band[1] + fold), (x + side * w * 0.075, band[1] + fold),
                (x + side * w * 0.04, (band[1] + band[3]) / 2 + fold / 2), (x + side * w * 0.075, band[3] + fold),
                (x - side * w * 0.03, band[3] + fold)]
        d.polygon(tail, fill=(110, 26, 22, 255), outline=(60, 12, 10, 255))
    d.rectangle(band, fill=(168, 38, 30, 255), outline=(70, 14, 10, 255), width=6)
    d.rectangle((band[0] + 10, band[1] + 10, band[2] - 10, band[3] - 10), outline=(232, 186, 90, 255), width=4)
    size = int(h * 0.48)
    font = ImageFont.truetype(FONT, size)
    while d.textlength(text, font=font) > (band[2] - band[0]) * 0.86:
        size -= 2
        font = ImageFont.truetype(FONT, size)
    tw = d.textlength(text, font=font)
    ty = (band[1] + band[3]) / 2 - size * 0.62
    d.text(((w - tw) / 2 + 4, ty + 4), text, font=font, fill=(50, 10, 8, 255))
    d.text(((w - tw) / 2, ty), text, font=font, fill=(255, 226, 150, 255))
    return img


def make(portal_src, with_banner=True):
    img = background()
    draw = ImageDraw.Draw(img)
    r_out, r_in = S * 0.45, S * 0.40
    cy_shift = -S * 0.04 if with_banner else 0
    # ring and disc centred a little higher when there is a banner
    ring = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    gold_ring(ImageDraw.Draw(ring), r_out, r_in)
    shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).ellipse((C - r_out + 10, C - r_out + 24, C + r_out + 10, C + r_out + 24), fill=(0, 0, 0, 150))
    img.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(18)), (0, int(cy_shift)))
    img.alpha_composite(ring, (0, int(cy_shift)))
    disc = parchment(r_in)
    box = (C - r_in, C - r_in + cy_shift, C + r_in, C + r_in + cy_shift)
    img.alpha_composite(disc, (int(box[0]), int(box[1])))
    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    pts = dungeon(layer, box)
    clip = Image.new("L", (S, S), 0)
    ImageDraw.Draw(clip).ellipse(box, fill=255)
    layer.putalpha(Image.fromarray(np.minimum(np.array(layer.getchannel("A")), np.array(clip))))
    img.alpha_composite(layer)
    p = portal(portal_src, int(S * 0.17))
    img.alpha_composite(p, (int(pts[0][0] - p.width / 2), int(pts[0][1] - p.height / 2)))
    pin = skull_pin(int(S * 0.16))
    img.alpha_composite(pin, (int(pts[-1][0] - pin.width / 2), int(pts[-1][1] - pin.height + S * 0.01)))
    if with_banner:
        b = banner("NOOBS FOREVER")
        img.alpha_composite(b, (int((S - b.width) / 2), int(S * 0.74)))
    return img


def main():
    src, out = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    for name, banner_on in (("logo", True), ("logo-icon", False)):
        big = make(src, banner_on)
        big.convert("RGB").resize((1024, 1024), Image.LANCZOS).save(os.path.join(out, name + "-1024.png"))
        big.convert("RGB").resize((400, 400), Image.LANCZOS).save(os.path.join(out, name + "-400.png"))
    sheet = Image.new("RGB", (1000, 520), (40, 40, 44))
    a = Image.open(os.path.join(out, "logo-400.png"))
    b = Image.open(os.path.join(out, "logo-icon-400.png"))
    sheet.paste(a, (40, 60))
    sheet.paste(b, (520, 60))
    for i, sz in enumerate((64, 32)):  # how it reads small, as CurseForge lists it
        sheet.paste(a.resize((sz, sz), Image.LANCZOS), (450 - 0, 60 + i * 80))
    sheet.save(os.path.join(out, "preview.png"))
    print("done")


main()
