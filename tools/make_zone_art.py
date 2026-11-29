#!/usr/bin/env python3
"""ORIGINAL zone illustrations for the banners (Media/zones/<areaID>.tga, 256x128).

Stylized landscapes generated here (sky, sun/moon, mountain profiles, hills, trees, water, one typical feature):
no game images. Anyone can replace them with their own screenshots: same file name, 256x128 TGA.
Usage: python3 tools/make_zone_art.py
"""
import math
import os
import random
import struct

from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "Media", "zones")
W, H, S = 256, 128, 3          # final size and supersampling
SW, SH = W * S, H * S


def save_tga(img, path):
    img = img.convert("RGBA")
    w, h = img.size
    hdr = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, w, h, 32, 8)
    with open(path, "wb") as f:
        f.write(hdr + img.transpose(Image.FLIP_TOP_BOTTOM).tobytes("raw", "BGRA"))


def hexc(h, a=255):
    h = h.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


def mix(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(len(a)))


# ------------------------------------------------------------------ elements
def sky(im, top, bottom, horizon=0.75):
    d = ImageDraw.Draw(im)
    hy = int(SH * horizon)
    for y in range(SH):
        t = min(1.0, y / max(1, hy))
        d.line([(0, y), (SW, y)], fill=mix(hexc(top), hexc(bottom), t ** 0.9))


def stars(im, rnd, n=60, maxy=0.55, alpha=200):
    d = ImageDraw.Draw(im)
    for _ in range(n):
        x, y = rnd.uniform(0, SW), rnd.uniform(0, SH * maxy)
        r = rnd.choice([0.6, 0.8, 1.0, 1.4]) * S * 0.5
        a = int(alpha * rnd.uniform(0.35, 1.0))
        d.ellipse([x - r, y - r, x + r, y + r], fill=(255, 250, 235, a))


def glow_disc(im, x, y, r, color, glow=3.0, alpha=255):
    layer = Image.new("RGBA", im.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    c = hexc(color)
    gr = r * glow
    d.ellipse([x - gr, y - gr, x + gr, y + gr], fill=(c[0], c[1], c[2], 70))
    layer = layer.filter(ImageFilter.GaussianBlur(r * 1.2))
    d = ImageDraw.Draw(layer)
    d.ellipse([x - r, y - r, x + r, y + r], fill=(c[0], c[1], c[2], alpha))
    im.alpha_composite(layer)


def moon(im, x, y, r, color="#f3ead2", crescent=True, bg=None):
    glow_disc(im, x * SW, y * SH, r * S, color, glow=3.2)
    if crescent and bg:
        d = ImageDraw.Draw(im)
        cx, cy, rr = x * SW + r * S * 0.45, y * SH - r * S * 0.25, r * S * 0.92
        d.ellipse([cx - rr, cy - rr, cx + rr, cy + rr], fill=hexc(bg))


def ridge(rnd, base, amp, rough=0.55, n=9):
    """Mountain profile (midpoint displacement): list of y for x in [0, SW]."""
    pts = [base + rnd.uniform(-amp, amp) * 0.5, base + rnd.uniform(-amp, amp) * 0.5]
    a = amp
    for _ in range(n):
        new = []
        for i in range(len(pts) - 1):
            new.append(pts[i])
            new.append((pts[i] + pts[i + 1]) / 2 + rnd.uniform(-a, a))
        new.append(pts[-1])
        pts = new
        a *= rough
    return pts


def fill_profile(im, ys, color, peaks_snow=None, snow_line=None):
    d = ImageDraw.Draw(im)
    n = len(ys)
    poly = [(i * SW / (n - 1), ys[i] * SH) for i in range(n)] + [(SW, SH), (0, SH)]
    d.polygon(poly, fill=hexc(color))
    if peaks_snow and snow_line is not None:
        layer = Image.new("RGBA", im.size, (0, 0, 0, 0))
        dl = ImageDraw.Draw(layer)
        dl.polygon(poly, fill=hexc(peaks_snow, 235))
        mask = Image.new("L", im.size, 0)
        ImageDraw.Draw(mask).rectangle([0, 0, SW, snow_line * SH], fill=255)
        layer.putalpha(Image.composite(layer.getchannel("A"), Image.new("L", im.size, 0), mask))
        im.alpha_composite(layer)


def mountains(im, rnd, base, amp, color, rough=0.55, snow=None, snow_line=None):
    ys = ridge(rnd, base, amp, rough)
    fill_profile(im, ys, color, snow, snow_line)
    return ys


def hills(im, rnd, base, amp, color, waves=3):
    ph = [rnd.uniform(0, 6.28) for _ in range(waves)]
    ys = []
    for i in range(129):
        x = i / 128
        v = sum(math.sin(x * math.pi * (k + 1.3) * 1.7 + ph[k]) / (k + 1) for k in range(waves))
        ys.append(base + v * amp * 0.5)
    fill_profile(im, ys, color)
    return ys


def ground_y(ys, x):
    n = len(ys)
    f = max(0, min(n - 1.001, x / SW * (n - 1)))
    i = int(f)
    return (ys[i] + (ys[i + 1] - ys[i]) * (f - i)) * SH


def pine(d, x, gy, h, color):
    w = h * 0.42
    c = hexc(color)
    d.rectangle([x - h * 0.03, gy - h * 0.15, x + h * 0.03, gy], fill=c)
    for k in range(3):
        top = gy - h + k * h * 0.22
        bot = gy - h * 0.18 - (2 - k) * h * 0.12
        ww = w * (0.55 + k * 0.25)
        d.polygon([(x, top), (x - ww, bot), (x + ww, bot)], fill=c)


def round_tree(d, x, gy, h, color, trunk=None):
    c = hexc(color)
    d.rectangle([x - h * 0.05, gy - h * 0.5, x + h * 0.05, gy], fill=hexc(trunk) if trunk else c)
    r = h * 0.32
    for dx, dy, rr in ((0, -0.7, 1.0), (-0.28, -0.55, 0.78), (0.3, -0.55, 0.8)):
        cx, cy = x + dx * h, gy + dy * h
        d.ellipse([cx - r * rr, cy - r * rr, cx + r * rr, cy + r * rr], fill=c)


def palm(d, x, gy, h, color):
    c = hexc(color)
    pts = [(x + math.sin(t / 10 * 1.2) * h * 0.18, gy - t / 10 * h) for t in range(11)]
    d.line(pts, fill=c, width=max(2, int(h * 0.06)))
    tx, ty = pts[-1]
    for a in (-160, -125, -90, -55, -20, 200):
        r = math.radians(a)
        ex, ey = tx + math.cos(r) * h * 0.45, ty + math.sin(r) * h * 0.25 + h * 0.12
        mx, my = (tx + ex) / 2, min(ty, ey) - h * 0.08
        d.line([(tx, ty), (mx, my), (ex, ey)], fill=c, width=max(2, int(h * 0.05)))


def dead_tree(d, x, gy, h, color, rnd):
    c = hexc(color)

    def branch(x0, y0, ang, ln, w, depth):
        x1, y1 = x0 + math.cos(ang) * ln, y0 + math.sin(ang) * ln
        d.line([(x0, y0), (x1, y1)], fill=c, width=max(1, int(w)))
        if depth > 0:
            for da in (-0.5, 0.45):
                branch(x1, y1, ang + da + rnd.uniform(-0.2, 0.2), ln * 0.68, w * 0.62, depth - 1)

    branch(x, gy, -math.pi / 2, h * 0.42, h * 0.07, 4)


def mushroom(d, x, gy, h, cap, stem):
    d.rectangle([x - h * 0.06, gy - h * 0.75, x + h * 0.06, gy], fill=hexc(stem))
    d.pieslice([x - h * 0.38, gy - h * 1.05, x + h * 0.38, gy - h * 0.5], 180, 360, fill=hexc(cap))


def forest(im, ys, rnd, kind, color, n, hmin, hmax, x0=0.0, x1=1.0, **kw):
    d = ImageDraw.Draw(im)
    for _ in range(n):
        x = rnd.uniform(x0, x1) * SW
        gy = ground_y(ys, x) + S * 2
        h = rnd.uniform(hmin, hmax) * S
        if kind == "pine":
            pine(d, x, gy, h, color)
        elif kind == "round":
            round_tree(d, x, gy, h, color, kw.get("trunk"))
        elif kind == "palm":
            palm(d, x, gy, h, color)
        elif kind == "dead":
            dead_tree(d, x, gy, h, color, rnd)
        elif kind == "mush":
            mushroom(d, x, gy, h, kw.get("cap", color), kw.get("stem", color))


def water(im, y, color, shine="#ffffff", rnd=None, alpha=255):
    d = ImageDraw.Draw(im)
    top = int(y * SH)
    c = hexc(color, alpha)
    d.rectangle([0, top, SW, SH], fill=c)
    if rnd:
        for _ in range(26):
            yy = rnd.uniform(top + 2 * S, SH)
            xx = rnd.uniform(0, SW)
            ln = rnd.uniform(6, 22) * S
            d.line([(xx, yy), (xx + ln, yy)], fill=hexc(shine, 70), width=S)


def fog(im, y0, y1, color, alpha=110):
    layer = Image.new("RGBA", im.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    c = hexc(color)
    a0, a1 = int(y0 * SH), int(y1 * SH)
    for y in range(a0, a1):
        t = (y - a0) / max(1, a1 - a0)
        a = int(alpha * math.sin(t * math.pi))
        d.line([(0, y), (SW, y)], fill=(c[0], c[1], c[2], a))
    im.alpha_composite(layer)


def glow_band(im, y, color, h=0.25, alpha=150):
    layer = Image.new("RGBA", im.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    c = hexc(color)
    yy = int(y * SH)
    d.rectangle([0, yy - int(h * SH * 0.3), SW, yy + int(h * SH * 0.3)], fill=(c[0], c[1], c[2], alpha))
    im.alpha_composite(layer.filter(ImageFilter.GaussianBlur(h * SH * 0.4)))


def snowfall(im, rnd, n=90):
    d = ImageDraw.Draw(im)
    for _ in range(n):
        x, y, r = rnd.uniform(0, SW), rnd.uniform(0, SH), rnd.uniform(0.5, 1.4) * S
        d.ellipse([x - r, y - r, x + r, y + r], fill=(255, 255, 255, int(rnd.uniform(90, 200))))


def motes(im, rnd, color, n=40, maxy=1.0):
    layer = Image.new("RGBA", im.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    c = hexc(color)
    for _ in range(n):
        x, y, r = rnd.uniform(0, SW), rnd.uniform(SH * 0.2, SH * maxy), rnd.uniform(0.8, 2.0) * S
        d.ellipse([x - r, y - r, x + r, y + r], fill=(c[0], c[1], c[2], int(rnd.uniform(120, 230))))
    im.alpha_composite(layer.filter(ImageFilter.GaussianBlur(S * 0.6)))
    im.alpha_composite(layer)


# ------------------------------------------------------------------ typical features (stylized, generic)
def P(x, y):
    return (x * SW, y * SH)


def tower(d, x, gy, h, color, roof=None, window=None):
    w = h * 0.22
    d.rectangle([x - w / 2, gy - h, x + w / 2, gy], fill=hexc(color))
    d.polygon([(x - w * 0.75, gy - h), (x + w * 0.75, gy - h), (x, gy - h * 1.45)], fill=hexc(roof or color))
    if window:
        d.rectangle([x - w * 0.12, gy - h * 0.75, x + w * 0.12, gy - h * 0.6], fill=hexc(window))


def windmill(d, x, gy, h, color, rot=0.3):
    w = h * 0.26
    d.polygon([(x - w, gy), (x + w, gy), (x + w * 0.55, gy - h), (x - w * 0.55, gy - h)], fill=hexc(color))
    cx, cy = x, gy - h
    for k in range(4):
        a = rot + k * math.pi / 2
        ex, ey = cx + math.cos(a) * h * 0.75, cy + math.sin(a) * h * 0.75
        px, py = math.cos(a + math.pi / 2) * h * 0.07, math.sin(a + math.pi / 2) * h * 0.07
        d.polygon([(cx, cy), (ex, ey), (ex + px * 2, ey + py * 2), (cx + px, cy + py)], fill=hexc(color))


def tent(d, x, gy, h, color, pole=None):
    w = h * 0.7
    d.polygon([(x - w, gy), (x + w, gy), (x, gy - h)], fill=hexc(color))
    if pole:
        d.line([(x - h * 0.12, gy - h * 1.15), (x + h * 0.12, gy - h * 0.85)], fill=hexc(pole), width=S * 2)
        d.line([(x + h * 0.12, gy - h * 1.15), (x - h * 0.12, gy - h * 0.85)], fill=hexc(pole), width=S * 2)


def hut(d, x, gy, h, color, spike=None):
    w = h * 0.8
    d.pieslice([x - w, gy - h, x + w, gy + h], 180, 360, fill=hexc(color))
    if spike:
        for k in (-1, 1):
            d.line([(x + k * w * 0.4, gy - h * 0.75), (x + k * w * 0.9, gy - h * 1.3)], fill=hexc(spike), width=S * 2)


def mesa(d, x, gy, h, w, color, top=None):
    d.polygon([(x - w, gy), (x - w * 0.55, gy - h), (x + w * 0.55, gy - h), (x + w, gy)], fill=hexc(color))
    if top:
        d.rectangle([x - w * 0.55, gy - h, x + w * 0.55, gy - h + S * 2], fill=hexc(top))


def spire(d, x, gy, h, w, color):
    d.polygon([(x - w, gy), (x - w * 0.3, gy - h * 0.6), (x - w * 0.15, gy - h), (x + w * 0.25, gy - h * 0.95),
               (x + w * 0.35, gy - h * 0.5), (x + w, gy)], fill=hexc(color))


def pyramid(d, x, gy, h, color, shade):
    d.polygon([(x - h * 1.2, gy), (x, gy - h), (x + h * 1.2, gy)], fill=hexc(color))
    d.polygon([(x, gy - h), (x + h * 1.2, gy), (x + h * 0.35, gy)], fill=hexc(shade))


def arch(d, x, gy, h, color, inner):
    w = h * 0.75
    d.rectangle([x - w, gy - h, x + w, gy], fill=hexc(color))
    d.polygon([(x - w * 1.15, gy - h), (x + w * 1.15, gy - h), (x + w * 0.9, gy - h * 1.15), (x - w * 0.9, gy - h * 1.15)],
              fill=hexc(color))
    d.rectangle([x - w * 0.6, gy - h * 0.8, x + w * 0.6, gy], fill=hexc(inner))


def big_tree(d, x, gy, h, color, canopy):
    d.polygon([(x - h * 0.09, gy), (x - h * 0.035, gy - h * 0.8), (x + h * 0.035, gy - h * 0.8), (x + h * 0.09, gy)],
              fill=hexc(color))
    for dx, dy, r in ((0, -0.95, 0.32), (-0.3, -0.8, 0.24), (0.3, -0.82, 0.25), (-0.12, -1.1, 0.22), (0.16, -1.08, 0.2)):
        cx, cy, rr = x + dx * h, gy + dy * h, r * h
        d.ellipse([cx - rr, cy - rr * 0.7, cx + rr, cy + rr * 0.7], fill=hexc(canopy))


def dam(d, x0, x1, gy, h, color, line):
    d.rectangle([x0, gy - h, x1, gy], fill=hexc(color))
    for k in range(1, 6):
        xx = x0 + (x1 - x0) * k / 6
        d.line([(xx, gy - h), (xx, gy)], fill=hexc(line), width=S)


def cauldron(d, x, gy, h, color, goo):
    d.pieslice([x - h, gy - h * 1.2, x + h, gy + h * 0.6], 0, 180, fill=hexc(color))
    d.ellipse([x - h * 0.85, gy - h * 0.45, x + h * 0.85, gy - h * 0.15], fill=hexc(goo))


def hive(d, x, gy, h, color):
    for k, (dx, hh) in enumerate(((0, 1.0), (-0.35, 0.65), (0.38, 0.75))):
        cx = x + dx * h
        d.polygon([(cx - h * 0.16, gy), (cx - h * 0.05, gy - h * hh), (cx + h * 0.05, gy - h * hh), (cx + h * 0.16, gy)],
                  fill=hexc(color))


def ziggurat(d, x, gy, h, color, light=None):
    for k in range(4):
        w = h * (1.0 - k * 0.22)
        d.rectangle([x - w, gy - h * (k + 1) * 0.25, x + w, gy - h * k * 0.25], fill=hexc(color))
    if light:
        d.rectangle([x - h * 0.08, gy - h * 0.25, x + h * 0.08, gy], fill=hexc(light))


def wall(d, x0, x1, gy, h, color):
    d.rectangle([x0, gy - h, x1, gy], fill=hexc(color))
    step = h * 0.6
    x = x0
    while x < x1:
        d.rectangle([x, gy - h - step * 0.5, x + step * 0.5, gy - h], fill=hexc(color))
        x += step


def volcano(im, d, x, gy, h, color, lava):
    d.polygon([(x - h * 1.6, gy), (x - h * 0.22, gy - h), (x + h * 0.22, gy - h), (x + h * 1.6, gy)], fill=hexc(color))
    glow_disc(im, x, gy - h, h * 0.18, lava, glow=4)


def moonwell(im, d, x, gy, h, stone, glow):
    d.rectangle([x - h, gy - h * 0.35, x + h, gy], fill=hexc(stone))
    glow_disc(im, x, gy - h * 0.4, h * 0.5, glow, glow=2.5, alpha=200)


def totem(d, x, gy, h, color, wing=None):
    d.rectangle([x - h * 0.07, gy - h, x + h * 0.07, gy], fill=hexc(color))
    if wing:
        d.polygon([(x - h * 0.4, gy - h * 0.92), (x + h * 0.4, gy - h * 0.92), (x, gy - h * 0.75)], fill=hexc(wing))


# ------------------------------------------------------------------ zones
def scene(area, rnd):
    im = Image.new("RGBA", (SW, SH), (0, 0, 0, 255))
    g = lambda y: y * SH
    if area == 12:   # Elwynn: green forest, abbey, golden evening
        sky(im, "#3b5a8a", "#f2c27a")
        glow_disc(im, P(0.78, 0.42)[0], P(0.78, 0.42)[1], 10 * S, "#ffe7a8")
        mountains(im, rnd, 0.55, 0.12, "#5f7f8f")
        ys = hills(im, rnd, 0.72, 0.08, "#3f6b3a")
        d = ImageDraw.Draw(im)
        tower(d, 0.30 * SW, ground_y(ys, 0.30 * SW), 30 * S, "#d8cbb0", "#4b5f9e", "#ffd77a")
        forest(im, ys, rnd, "round", "#2c5229", 18, 16, 26, trunk="#3a2a1c")
        ys2 = hills(im, rnd, 0.9, 0.05, "#2a4b25")
        forest(im, ys2, rnd, "round", "#1d3a1b", 10, 22, 32, trunk="#2a1d12")
    elif area == 1:   # Dun Morogh: snow, mountains, blue night
        sky(im, "#1a2b4f", "#8fb3d9")
        stars(im, rnd, 40)
        mountains(im, rnd, 0.45, 0.22, "#6f86a8", snow="#eef4ff", snow_line=0.5)
        ys = mountains(im, rnd, 0.68, 0.1, "#b8cde6")
        forest(im, ys, rnd, "pine", "#2f4a5a", 16, 16, 28)
        ys2 = hills(im, rnd, 0.9, 0.04, "#e6eef8")
        snowfall(im, rnd)
    elif area == 141:   # Teldrassil: huge tree, purple night, fireflies
        sky(im, "#120f2e", "#4f3f86")
        stars(im, rnd, 80)
        moon(im, 0.18, 0.25, 7, bg="#1b1640")
        d = ImageDraw.Draw(im)
        big_tree(d, 0.62 * SW, SH * 1.05, 130 * S, "#3a2c5e", "#5a4a9a")
        ys = hills(im, rnd, 0.82, 0.06, "#1e2e3a")
        forest(im, ys, rnd, "round", "#173326", 14, 18, 30, trunk="#1b1a2a")
        motes(im, rnd, "#b8f5d0", 34)
    elif area == 14:   # Durotar: red desert, spiked huts
        sky(im, "#7a3a2a", "#f1a35c")
        glow_disc(im, P(0.25, 0.38)[0], P(0.25, 0.38)[1], 12 * S, "#ffd28a")
        mountains(im, rnd, 0.58, 0.14, "#8e4a33")
        ys = hills(im, rnd, 0.78, 0.05, "#b4643e")
        d = ImageDraw.Draw(im)
        for x in (0.55, 0.7):
            hut(d, x * SW, ground_y(ys, x * SW), 14 * S, "#5a3322", "#e8d6b8")
        forest(im, ys, rnd, "dead", "#4a2a1c", 3, 22, 30)
        hills(im, rnd, 0.93, 0.03, "#7c3f27")
    elif area == 215:   # Mulgore: grasslands, mesas, tents
        sky(im, "#3d6fa6", "#f4d9a0")
        mountains(im, rnd, 0.56, 0.08, "#8a7c6a")
        d = ImageDraw.Draw(im)
        mesa(d, 0.78 * SW, g(0.7), 34 * S, 30 * S, "#9c6b48", "#5f8a3a")
        ys = hills(im, rnd, 0.76, 0.06, "#7ea24a")
        for x in (0.25, 0.36):
            tent(d, x * SW, ground_y(ys, x * SW), 16 * S, "#c8a070", "#4a3321")
        totem(d, 0.47 * SW, ground_y(ys, 0.47 * SW), 26 * S, "#6a4a2f", "#c8553a")
        hills(im, rnd, 0.92, 0.03, "#5d7f35")
    elif area == 85:   # Tirisfal: green night, dead trees, fog
        sky(im, "#0f1a1a", "#3e5b4a")
        stars(im, rnd, 30)
        moon(im, 0.8, 0.22, 7, "#dfe8c8", bg="#14221f")
        mountains(im, rnd, 0.6, 0.1, "#243630")
        ys = hills(im, rnd, 0.78, 0.06, "#1c2b24")
        d = ImageDraw.Draw(im)
        tower(d, 0.25 * SW, ground_y(ys, 0.25 * SW), 34 * S, "#1a2420", "#1a2420", "#9be38a")
        forest(im, ys, rnd, "dead", "#0f1712", 7, 26, 40)
        fog(im, 0.62, 0.95, "#9fd8a0", 90)
    elif area == 40:   # Westfall: golden fields, windmill
        sky(im, "#5a86b8", "#f6d58e")
        ys0 = hills(im, rnd, 0.62, 0.07, "#a7945a")
        ys = hills(im, rnd, 0.76, 0.05, "#d0aa4e")
        d = ImageDraw.Draw(im)
        windmill(d, 0.66 * SW, ground_y(ys, 0.66 * SW), 30 * S, "#5c4430", 0.4)
        for k in range(10):
            y = g(0.8 + k * 0.022)
            d.line([(0, y), (SW, y + rnd.uniform(-3, 3) * S)], fill=hexc("#b58a35", 110), width=S)
        hills(im, rnd, 0.94, 0.02, "#a37a2e")
    elif area == 38:   # Loch Modan: lake, dam, hills
        sky(im, "#4a78a8", "#c9dff0")
        mountains(im, rnd, 0.5, 0.15, "#6b7f8a", snow="#f0f4f8", snow_line=0.44)
        d = ImageDraw.Draw(im)
        dam(d, 0.08 * SW, 0.45 * SW, g(0.7), 18 * S, "#8c8577", "#6d665a")
        ys = hills(im, rnd, 0.66, 0.05, "#5d7d45")
        forest(im, ys, rnd, "pine", "#2e4c33", 12, 14, 22, 0.5, 1.0)
        water(im, 0.74, "#3f6f9a", rnd=rnd)
    elif area == 148:   # Darkshore: night coast, waves, moon
        sky(im, "#0f1830", "#3a4d7a")
        stars(im, rnd, 70)
        moon(im, 0.7, 0.24, 8, bg="#17223f")
        ys = mountains(im, rnd, 0.6, 0.12, "#1c2a3e")
        forest(im, ys, rnd, "pine", "#122030", 16, 14, 26, 0.0, 0.6)
        water(im, 0.76, "#1e3557", "#a9c4ff", rnd)
    elif area == 17:   # Barrens: savanna, acacia, warm sky
        sky(im, "#6a98c4", "#f0cd8e")
        ys = hills(im, rnd, 0.72, 0.04, "#c49a58")
        d = ImageDraw.Draw(im)
        for x, h in ((0.28, 26), (0.72, 20)):
            gy = ground_y(ys, x * SW)
            d.line([(x * SW, gy), (x * SW, gy - h * S * 0.7)], fill=hexc("#4a3a24"), width=S * 2)
            d.ellipse([x * SW - h * S * 0.7, gy - h * S * 0.95, x * SW + h * S * 0.7, gy - h * S * 0.62], fill=hexc("#5b6b2c"))
        mesa(d, 0.5 * SW, ground_y(ys, 0.5 * SW), 14 * S, 22 * S, "#a36d3e")
        hills(im, rnd, 0.9, 0.03, "#9c7440")
    elif area == 130:   # Silverpine: dark pines, fog, evening
        sky(im, "#2a3346", "#7f8aa0")
        mountains(im, rnd, 0.5, 0.15, "#4a5466")
        ys = mountains(im, rnd, 0.68, 0.08, "#2e3a3c")
        forest(im, ys, rnd, "pine", "#1b2626", 26, 22, 38)
        fog(im, 0.6, 0.9, "#c6d0dc", 80)
        ys2 = hills(im, rnd, 0.93, 0.02, "#162020")
    elif area == 44:   # Redridge: red rocks, lake, bridge
        sky(im, "#516fa0", "#f2b582")
        ys = mountains(im, rnd, 0.52, 0.16, "#a5503a")
        mountains(im, rnd, 0.66, 0.08, "#7d3c2c")
        water(im, 0.74, "#46709a", rnd=rnd)
        d = ImageDraw.Draw(im)
        d.arc([0.35 * SW, g(0.64), 0.7 * SW, g(0.86)], 180, 360, fill=hexc("#5a3a2a"), width=S * 3)
        ys2 = hills(im, rnd, 0.92, 0.03, "#3e5a30")
        forest(im, ys2, rnd, "pine", "#2a4426", 6, 18, 26, 0.75, 1.0)
    elif area == 10:   # Duskwood: eternal night, bare trees, huge moon
        sky(im, "#0b0f1d", "#2a2f4a")
        stars(im, rnd, 25)
        moon(im, 0.62, 0.32, 16, "#e9e4d0", crescent=False)
        ys = hills(im, rnd, 0.74, 0.06, "#121624")
        forest(im, ys, rnd, "dead", "#080a12", 8, 34, 52)
        d = ImageDraw.Draw(im)
        tower(d, 0.18 * SW, ground_y(ys, 0.18 * SW), 26 * S, "#0c0f18", "#0c0f18", "#ffcf6a")
        fog(im, 0.7, 1.0, "#8e9ab8", 70)
    elif area == 11:   # Wetlands: marshes, rain, grey hills
        sky(im, "#4c5a5e", "#9fb0a8")
        mountains(im, rnd, 0.55, 0.12, "#5d6a5c")
        ys = hills(im, rnd, 0.7, 0.04, "#4a5e3a")
        forest(im, ys, rnd, "round", "#36482c", 10, 14, 22)
        water(im, 0.8, "#4b6a62", rnd=rnd)
        d = ImageDraw.Draw(im)
        for _ in range(70):
            x, y = rnd.uniform(0, SW), rnd.uniform(0, SH)
            d.line([(x, y), (x - 3 * S, y + 9 * S)], fill=(220, 230, 235, 60), width=1)
    elif area == 406:   # Stonetalon: peaks, cold sky
        sky(im, "#4a6c96", "#cfd9e0")
        mountains(im, rnd, 0.35, 0.25, "#7c7468", rough=0.62)
        d = ImageDraw.Draw(im)
        spire(d, 0.7 * SW, g(0.85), 70 * S, 18 * S, "#5e5649")
        ys = mountains(im, rnd, 0.72, 0.1, "#4e5c44")
        forest(im, ys, rnd, "pine", "#2f3e2c", 12, 14, 22)
    elif area == 331:   # Ashenvale: purple-teal forest, night
        sky(im, "#141a3a", "#3f5a7a")
        stars(im, rnd, 50)
        ys = hills(im, rnd, 0.66, 0.06, "#1d3042")
        forest(im, ys, rnd, "pine", "#1d3a46", 20, 22, 36)
        ys2 = hills(im, rnd, 0.86, 0.04, "#162a33")
        forest(im, ys2, rnd, "round", "#24415a", 12, 22, 34, trunk="#141a2a")
        motes(im, rnd, "#a4e8ff", 26)
    elif area == 267:   # Hillsbrad: green hills, farms, snowy mountains
        sky(im, "#5d8cc0", "#dfeef6")
        mountains(im, rnd, 0.45, 0.16, "#8494a8", snow="#f5f8fb", snow_line=0.45)
        ys = hills(im, rnd, 0.7, 0.06, "#6a9a4a")
        d = ImageDraw.Draw(im)
        windmill(d, 0.3 * SW, ground_y(ys, 0.3 * SW), 18 * S, "#7a5a3a", 0.9)
        forest(im, ys, rnd, "round", "#3e6a30", 10, 14, 22, 0.5, 1.0)
        hills(im, rnd, 0.92, 0.03, "#4e7c36")
    elif area == 400:   # Thousand Needles: rock spires
        sky(im, "#5b86b8", "#f3d4a2")
        d = ImageDraw.Draw(im)
        for x, h, w in ((0.12, 60, 10), (0.3, 80, 13), (0.52, 50, 9), (0.7, 90, 14), (0.88, 64, 11)):
            spire(d, x * SW, SH, h * S, w * S, "#a86b42")
        for x, h, w in ((0.2, 40, 8), (0.62, 36, 7), (0.95, 44, 9)):
            spire(d, x * SW, SH, h * S, w * S, "#7b4a2e")
        hills(im, rnd, 0.92, 0.02, "#c99a62")
    elif area == 36:   # Alterac: snowy mountains, ruins
        sky(im, "#46628c", "#c5d4e6")
        mountains(im, rnd, 0.38, 0.22, "#7d8aa0", snow="#f4f7fb", snow_line=0.48)
        ys = mountains(im, rnd, 0.68, 0.1, "#a8b6c8", snow="#eef3f8", snow_line=0.7)
        d = ImageDraw.Draw(im)
        tower(d, 0.7 * SW, ground_y(ys, 0.7 * SW), 22 * S, "#5c5f66", "#5c5f66")
        forest(im, ys, rnd, "pine", "#3a4a52", 10, 14, 22, 0.0, 0.5)
        snowfall(im, rnd, 50)
    elif area == 45:   # Arathi: highlands, standing stones
        sky(im, "#5a7fa8", "#e8d8b2")
        mountains(im, rnd, 0.56, 0.1, "#7c8a6c")
        ys = hills(im, rnd, 0.72, 0.06, "#8fa25a")
        d = ImageDraw.Draw(im)
        for x in (0.35, 0.42, 0.5, 0.58):
            gy = ground_y(ys, x * SW)
            d.rectangle([x * SW - 2 * S, gy - 14 * S, x * SW + 2 * S, gy], fill=hexc("#6a6a62"))
        d.rectangle([0.35 * SW - 2 * S, ground_y(ys, 0.35 * SW) - 16 * S, 0.42 * SW + 2 * S, ground_y(ys, 0.35 * SW) - 13 * S], fill=hexc("#6a6a62"))
        hills(im, rnd, 0.92, 0.03, "#6f8442")
    elif area == 33:   # Stranglethorn: jungle, palms, sea
        sky(im, "#3d8ac0", "#bfe8e0")
        mountains(im, rnd, 0.55, 0.14, "#3e6a4a")
        ys = hills(im, rnd, 0.7, 0.06, "#2f5a34")
        forest(im, ys, rnd, "round", "#24502c", 14, 18, 28, trunk="#2a1d12")
        water(im, 0.84, "#2f7fa8", "#e4fbff", rnd)
        ys2 = [0.9] * 10
        forest(im, ys2, rnd, "palm", "#183a20", 5, 30, 44)
    elif area == 405:   # Desolace: grey, beast skeletons
        sky(im, "#5c5a64", "#b8aa98")
        mountains(im, rnd, 0.55, 0.12, "#6a6058")
        ys = hills(im, rnd, 0.74, 0.04, "#8a7e6c")
        d = ImageDraw.Draw(im)
        cx, gy = 0.55 * SW, ground_y(ys, 0.55 * SW)
        for k in range(6):
            x = cx + (k - 2.5) * 7 * S
            d.arc([x - 9 * S, gy - 22 * S, x + 9 * S, gy + 8 * S], 200, 340, fill=hexc("#e8dfcc"), width=S * 2)
        forest(im, ys, rnd, "dead", "#4a4038", 3, 18, 26)
        hills(im, rnd, 0.93, 0.02, "#6c6252")
    elif area == 15:   # Dustwallow: swamp, tower by the sea
        sky(im, "#4a6070", "#a9bdb0")
        ys = hills(im, rnd, 0.68, 0.04, "#41573a")
        forest(im, ys, rnd, "dead", "#2a3424", 8, 20, 30)
        water(im, 0.76, "#3f5c58", rnd=rnd)
        d = ImageDraw.Draw(im)
        tower(d, 0.8 * SW, g(0.8), 34 * S, "#c8c2b0", "#3f5f9a", "#ffe08a")
        fog(im, 0.55, 0.85, "#d2dccc", 80)
    elif area == 3:   # Badlands: dry canyon, mesas
        sky(im, "#b06a3a", "#f3c08a")
        glow_disc(im, P(0.82, 0.3)[0], P(0.82, 0.3)[1], 11 * S, "#fff0c0")
        d = ImageDraw.Draw(im)
        for x, h, w, c in ((0.2, 46, 40, "#9a5432"), (0.62, 58, 46, "#b0643a"), (0.92, 36, 30, "#8c4a2c")):
            mesa(d, x * SW, g(0.86), h * S, w * S, c, "#c88a5a")
        hills(im, rnd, 0.88, 0.03, "#c48a58")
        forest(im, [0.88] * 10, rnd, "dead", "#5a3420", 2, 16, 22)
    elif area == 8:   # Swamp of Sorrows: gloomy swamp, drooping trees
        sky(im, "#1e2a2a", "#4f6a5c")
        moon(im, 0.25, 0.3, 6, "#dfe8d0", bg="#243230")
        ys = hills(im, rnd, 0.7, 0.04, "#1f2e24")
        forest(im, ys, rnd, "round", "#1a2a1e", 12, 26, 40, trunk="#121812")
        water(im, 0.8, "#223a34", "#9fc6b0", rnd)
        fog(im, 0.6, 0.95, "#9fbfa8", 100)
    elif area == 47:   # Hinterlands: green hills, troll ziggurat
        sky(im, "#4c86b4", "#d9edd8")
        mountains(im, rnd, 0.52, 0.14, "#5b7a5a")
        ys = hills(im, rnd, 0.72, 0.06, "#4e8a40")
        d = ImageDraw.Draw(im)
        ziggurat(d, 0.68 * SW, ground_y(ys, 0.68 * SW), 26 * S, "#7a7a62", "#2a2a20")
        forest(im, ys, rnd, "pine", "#2a5a30", 14, 16, 26, 0.0, 0.5)
        hills(im, rnd, 0.92, 0.03, "#3d7232")
    elif area == 357:   # Feralas: giant ancient forest, red-green
        sky(im, "#3f6a8a", "#d8e0b0")
        d = ImageDraw.Draw(im)
        big_tree(d, 0.25 * SW, SH * 1.02, 90 * S, "#3a2a20", "#2f5a2a")
        big_tree(d, 0.78 * SW, SH * 1.05, 110 * S, "#3a2a20", "#3a6a2e")
        ys = hills(im, rnd, 0.82, 0.04, "#2e4c26")
        forest(im, ys, rnd, "round", "#264a22", 12, 18, 28, trunk="#2a1d12")
        motes(im, rnd, "#ffe9a0", 18)
    elif area == 440:   # Tanaris: dunes, strong sun, pyramid
        sky(im, "#4f8ac4", "#f7e2ac")
        glow_disc(im, P(0.18, 0.28)[0], P(0.18, 0.28)[1], 12 * S, "#fffbe0")
        hills(im, rnd, 0.6, 0.06, "#d8b06a")
        d = ImageDraw.Draw(im)
        pyramid(d, 0.68 * SW, g(0.7), 32 * S, "#c79a5a", "#a57a42")
        hills(im, rnd, 0.76, 0.08, "#e7c27a")
        hills(im, rnd, 0.92, 0.06, "#d4a55c")
    elif area == 16:   # Azshara: pink autumn, ruins by the sea
        sky(im, "#5a4a8a", "#f2b8a8")
        ys = mountains(im, rnd, 0.6, 0.1, "#6a4060")
        forest(im, ys, rnd, "round", "#b0466a", 12, 16, 24, trunk="#3a1c2a")
        water(im, 0.78, "#3e5a8e", "#ffd8e6", rnd)
        d = ImageDraw.Draw(im)
        for x in (0.62, 0.68, 0.74):
            d.rectangle([x * SW - 2 * S, g(0.62), x * SW + 2 * S, g(0.8)], fill=hexc("#d8cce0"))
    elif area == 51:   # Searing Gorge: black rock, lava
        sky(im, "#2a1410", "#a8442a")
        d = ImageDraw.Draw(im)
        volcano(im, d, 0.6 * SW, g(0.8), 48 * S, "#2a1a16", "#ffb040")
        ys = mountains(im, rnd, 0.74, 0.08, "#3a201a")
        glow_band(im, 0.9, "#ff6a20", 0.2, 160)
        motes(im, rnd, "#ffa040", 30)
    elif area == 46:   # Burning Steppes: ash, fire, red sky
        sky(im, "#1a0c0c", "#c2502a")
        mountains(im, rnd, 0.52, 0.16, "#3a1c16")
        ys = hills(im, rnd, 0.75, 0.05, "#2a1610")
        forest(im, ys, rnd, "dead", "#120806", 6, 22, 34)
        glow_band(im, 0.85, "#ff5a1a", 0.25, 150)
        motes(im, rnd, "#ff9a4a", 40)
    elif area == 4:   # Blasted Lands: portal, red earth
        sky(im, "#2a1a2e", "#b04a3a")
        ys = hills(im, rnd, 0.74, 0.04, "#6a2e24")
        d = ImageDraw.Draw(im)
        arch(d, 0.55 * SW, ground_y(ys, 0.55 * SW), 38 * S, "#2e2228", "#7cff7a")
        glow_disc(im, 0.55 * SW, ground_y(ys, 0.55 * SW) - 14 * S, 10 * S, "#7cff7a", glow=2.5, alpha=120)
        forest(im, ys, rnd, "dead", "#2a120e", 3, 16, 24)
        hills(im, rnd, 0.93, 0.02, "#4e2018")
    elif area == 361:   # Felwood: corrupted forest, acid green
        sky(im, "#141a10", "#4a5a2a")
        ys = hills(im, rnd, 0.66, 0.06, "#1c2416")
        forest(im, ys, rnd, "dead", "#0d120a", 10, 30, 46)
        glow_band(im, 0.86, "#8aff40", 0.2, 90)
        motes(im, rnd, "#b6ff5a", 34)
        fog(im, 0.7, 1.0, "#5a7a2a", 90)
    elif area == 490:   # Un'Goro: prehistoric jungle, giant mushrooms, volcano
        sky(im, "#4a8ab0", "#e4f0c0")
        d = ImageDraw.Draw(im)
        volcano(im, d, 0.78 * SW, g(0.66), 34 * S, "#4a4038", "#ff8a40")
        ys = hills(im, rnd, 0.74, 0.05, "#3e7a32")
        forest(im, ys, rnd, "mush", "#c86a4a", 5, 26, 40, cap="#c86a4a", stem="#e8d8b8")
        forest(im, ys, rnd, "palm", "#24502a", 5, 24, 34)
        hills(im, rnd, 0.93, 0.03, "#2e6226")
    elif area == 618:   # Winterspring: snow, aurora, pines
        sky(im, "#0f1e3a", "#6a8ab8")
        stars(im, rnd, 60)
        glow_band(im, 0.28, "#6affc8", 0.18, 70)
        mountains(im, rnd, 0.5, 0.18, "#7a90b4", snow="#f5f8ff", snow_line=0.52)
        ys = hills(im, rnd, 0.76, 0.05, "#dfe8f6")
        forest(im, ys, rnd, "pine", "#2a4a5a", 14, 16, 28)
        snowfall(im, rnd, 70)
    elif area == 28:   # Western Plaguelands: sick fields, farm, yellow fog
        sky(im, "#3a3a34", "#a49a6a")
        ys = hills(im, rnd, 0.7, 0.05, "#5a5a3a")
        d = ImageDraw.Draw(im)
        windmill(d, 0.6 * SW, ground_y(ys, 0.6 * SW), 22 * S, "#2a2620", 0.2)
        forest(im, ys, rnd, "dead", "#242218", 6, 20, 30)
        fog(im, 0.6, 0.95, "#c8c080", 90)
    elif area == 139:   # Eastern Plaguelands: cauldron, ziggurat, rotten green
        sky(im, "#1a1e18", "#5a6a3a")
        ys = hills(im, rnd, 0.72, 0.05, "#2e3424")
        d = ImageDraw.Draw(im)
        ziggurat(d, 0.72 * SW, ground_y(ys, 0.72 * SW), 26 * S, "#22241e", "#9aff6a")
        cauldron(d, 0.32 * SW, ground_y(ys, 0.32 * SW) - 2 * S, 10 * S, "#1a1a16", "#8aff50")
        glow_disc(im, 0.32 * SW, ground_y(ys, 0.32 * SW) - 6 * S, 6 * S, "#8aff50", glow=3, alpha=110)
        forest(im, ys, rnd, "dead", "#14160f", 5, 20, 30)
        fog(im, 0.62, 1.0, "#9ac070", 80)
    elif area == 1377:   # Silithus: ochre desert, hive spires
        sky(im, "#6a5a3a", "#e8c07a")
        hills(im, rnd, 0.66, 0.05, "#b08a4a")
        d = ImageDraw.Draw(im)
        hive(d, 0.3 * SW, g(0.78), 40 * S, "#6a4a26")
        hive(d, 0.75 * SW, g(0.8), 30 * S, "#5a3e20")
        hills(im, rnd, 0.86, 0.05, "#c89a52")
        motes(im, rnd, "#fff0b0", 16)
    elif area == 16593:   # Zephras Isle (Skyborne): floating islands above the clouds, wind motes
        sky(im, "#3a5a8e", "#cfe6f0")
        glow_disc(im, 0.78, 0.25, 10, "#fff4d6", glow=4.0, alpha=230)
        d = ImageDraw.Draw(im)
        for cx, cy, w, h, top in ((0.28, 0.48, 0.30, 0.20, "#4f8a5a"), (0.70, 0.60, 0.20, 0.14, "#5a9a62"),
                                  (0.52, 0.30, 0.10, 0.07, "#6aa870")):
            x0, x1, y = (cx - w / 2) * SW, (cx + w / 2) * SW, cy * SH
            d.polygon([(x0, y), (x1, y), (cx * SW + w * SW * 0.12, y + h * SH), (cx * SW - w * SW * 0.08, y + h * SH * 0.8)],
                      fill=hexc("#5a4a5e"))
            d.rectangle([x0, y - 3 * S, x1, y + 2 * S], fill=hexc(top))
        tower(d, 0.30 * SW, g(0.48), 30 * S, "#e8e2f0", "#7a6ab0", "#ffe08a")
        d.line([(0.33 * SW, g(0.5)), (0.33 * SW, g(0.66))], fill=hexc("#dff4ff", 200), width=2 * S)
        fog(im, 0.72, 1.0, "#f4f8ff", alpha=200)
        motes(im, rnd, "#ffffff", 22, maxy=0.7)
    elif area == 16591:   # Riverglades: green glades, a wide river, a goblin port tower
        sky(im, "#5a8ab8", "#e8f0d0")
        ys = hills(im, rnd, 0.62, 0.06, "#4a7a4a")
        forest(im, ys, rnd, "round", "#3a6a3a", 10, 16, 30)
        water(im, 0.74, "#3a7aa8", rnd=rnd)
        d = ImageDraw.Draw(im)
        tower(d, 0.78 * SW, g(0.74), 34 * S, "#6a5a4a", "#a0503a", "#ffd27a")
        hills(im, rnd, 0.9, 0.03, "#5a8a4a")
    elif area == 616:   # Mount Hyjal: the World Tree above snowy peaks, green glow
        sky(im, "#1e3a4a", "#9ac8b8")
        mountains(im, rnd, 0.6, 0.22, "#3a5a5a", snow="#e8f4f4", snow_line=0.5)
        d = ImageDraw.Draw(im)
        big_tree(d, 0.5 * SW, g(0.66), 70 * S, "#4a3a2a", "#3a8a5a")
        glow_band(im, 0.35, "#8aff9a", h=0.2, alpha=60)
        ys = hills(im, rnd, 0.8, 0.04, "#2a4a3a")
        forest(im, ys, rnd, "pine", "#1e3a2e", 12, 16, 28)
    elif area == 493:   # Moonglade: moonwell, night
        sky(im, "#0e1630", "#3a4e80")
        stars(im, rnd, 70)
        moon(im, 0.5, 0.22, 9, bg="#121c3c")
        ys = hills(im, rnd, 0.72, 0.05, "#1a2a3a")
        forest(im, ys, rnd, "pine", "#14223a", 14, 20, 32)
        d = ImageDraw.Draw(im)
        moonwell(im, d, 0.5 * SW, g(0.92), 18 * S, "#3a4a5e", "#9ad8ff")
    else:   # cities and fallback: walls and towers at sunset
        sky(im, "#2a3a6a", "#e0a870")
        ys = hills(im, rnd, 0.78, 0.03, "#3a3a4a")
        d = ImageDraw.Draw(im)
        wall(d, 0.1 * SW, 0.9 * SW, g(0.86), 18 * S, "#2a2a38")
        for x, h in ((0.25, 40), (0.5, 56), (0.75, 40)):
            tower(d, x * SW, g(0.86), h * S, "#2a2a38", "#3a3a52", "#ffd27a")
    # light vignette
    vig = Image.new("RGBA", im.size, (0, 0, 0, 0))
    dv = ImageDraw.Draw(vig)
    for k in range(18):
        a = int(5 * k)
        dv.rectangle([k * S * 2, k * S, SW - k * S * 2, SH - k * S], outline=(0, 0, 0, max(0, 90 - a)), width=S * 2)
    im.alpha_composite(vig.filter(ImageFilter.GaussianBlur(S * 3)))
    return im


def fade():
    """White horizontal fade (alpha 1 -> 0): in game it is tinted night blue over the image."""
    im = Image.new("RGBA", (256, 8), (255, 255, 255, 0))
    px = im.load()
    for x in range(256):
        t = x / 255
        a = int(255 * max(0.0, 1 - t * 1.25) ** 1.4)
        for y in range(8):
            px[x, y] = (255, 255, 255, a)
    save_tga(im, os.path.join(ROOT, "Media", "fade.tga"))


def main():
    os.makedirs(OUT, exist_ok=True)
    import re
    src = open(os.path.join(ROOT, "Data", "Zones.lua"), encoding="utf-8").read()
    areas = sorted(int(a) for a in re.findall(r"\[(\d+)\]=\{cont=", src))
    for area in areas:
        rnd = random.Random(area * 7919)
        im = scene(area, rnd).resize((W, H), Image.LANCZOS)
        save_tga(im, os.path.join(OUT, "%d.tga" % area))
    fade()
    print("zones:", len(areas))


if __name__ == "__main__":
    main()
