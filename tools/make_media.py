#!/usr/bin/env python3
"""Generates the original SousouPath textures (Media/*.tga): arrow, ring, icons. White: color is applied in game."""
import os
import struct
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Media")
S = 4  # supersampling


def save_tga(img, name):
    img = img.convert("RGBA")
    w, h = img.size
    hdr = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, w, h, 32, 8)   # uncompressed, bottom-left origin
    px = img.transpose(Image.FLIP_TOP_BOTTOM).tobytes("raw", "BGRA")
    with open(os.path.join(OUT, name), "wb") as f:
        f.write(hdr + px)


def canvas(w, h):
    return Image.new("RGBA", (w * S, h * S), (0, 0, 0, 0))


def down(img, w, h):
    return img.resize((w, h), Image.LANCZOS)


def arrow():
    im = canvas(128, 128)
    d = ImageDraw.Draw(im)
    P = lambda x, y: (x * S, y * S)
    tip, lw, rw, notch = P(64, 8), P(18, 112), P(110, 112), P(64, 86)
    d.polygon([tip, notch, lw], fill=(255, 255, 255, 255))          # light left face
    d.polygon([tip, rw, notch], fill=(176, 176, 176, 255))          # shaded right face
    d.line([tip, notch], fill=(225, 225, 225, 255), width=2 * S)    # edge
    shadow = canvas(128, 128)
    ImageDraw.Draw(shadow).polygon([P(64, 14), P(108, 118), P(64, 94), P(20, 118)], fill=(0, 0, 0, 150))
    shadow = shadow.filter(ImageFilter.GaussianBlur(5 * S))
    out = Image.alpha_composite(shadow, im)
    save_tga(down(out, 128, 128), "arrow.tga")


def ring():
    im = canvas(128, 128)
    d = ImageDraw.Draw(im)
    c, r1, r2, dot = 64 * S, 46 * S, 36 * S, 13 * S
    glow = canvas(128, 128)
    ImageDraw.Draw(glow).ellipse([c - 54 * S, c - 54 * S, c + 54 * S, c + 54 * S], fill=(255, 255, 255, 70))
    glow = glow.filter(ImageFilter.GaussianBlur(8 * S))
    d.ellipse([c - r1, c - r1, c + r1, c + r1], fill=(255, 255, 255, 255))
    d.ellipse([c - r2, c - r2, c + r2, c + r2], fill=(0, 0, 0, 0))
    d.ellipse([c - dot, c - dot, c + dot, c + dot], fill=(255, 255, 255, 255))
    save_tga(down(Image.alpha_composite(glow, im), 128, 128), "ring.tga")


def icons():
    n, sz = 8, 32
    atlas = Image.new("RGBA", (n * sz, sz), (0, 0, 0, 0))
    W = (255, 255, 255, 255)
    for i in range(n):
        im = canvas(sz, sz)
        d = ImageDraw.Draw(im)
        P = lambda x, y: (x * S, y * S)
        if i == 0:   # place (marker)
            d.ellipse([P(8, 3), P(24, 19)], fill=W)
            d.polygon([P(9, 14), P(23, 14), P(16, 29)], fill=W)
            d.ellipse([P(13, 8), P(19, 14)], fill=(0, 0, 0, 0))
        elif i == 1:  # NPC (speech bubble)
            d.rounded_rectangle([P(3, 6), P(29, 22)], radius=5 * S, fill=W)
            d.polygon([P(9, 21), P(16, 21), P(8, 28)], fill=W)
            for x in (10, 16, 22):
                d.ellipse([P(x - 1.6, 12.4), P(x + 1.6, 15.6)], fill=(0, 0, 0, 0))
        elif i == 2:  # !
            d.rounded_rectangle([P(13, 3), P(19, 20)], radius=3 * S, fill=W)
            d.ellipse([P(13, 23), P(19, 29)], fill=W)
        elif i == 3:  # ?
            d.arc([P(8, 3), P(24, 18)], start=180, end=90, fill=W, width=5 * S)
            d.line([P(17, 17), P(16, 21)], fill=W, width=5 * S)
            d.ellipse([P(13, 24), P(19, 30)], fill=W)
        elif i == 4:  # sword (kill)
            d.line([P(7, 25), P(25, 7)], fill=W, width=4 * S)
            d.polygon([P(22, 4), P(28, 4), P(28, 10)], fill=W)
            d.line([P(6, 18), P(14, 26)], fill=W, width=4 * S)
            d.line([P(4, 28), P(8, 24)], fill=W, width=4 * S)
        elif i == 5:  # bag (collect)
            d.rounded_rectangle([P(6, 12), P(26, 29)], radius=6 * S, fill=W)
            d.polygon([P(10, 12), P(22, 12), P(19, 7), P(13, 7)], fill=W)
            d.line([P(12, 5), P(20, 5)], fill=W, width=3 * S)
        elif i == 6:  # tick
            d.line([P(5, 17), P(13, 25), P(27, 8)], fill=W, width=5 * S, joint="curve")
        elif i == 7:  # chevron (route / pace)
            d.line([P(6, 22), P(16, 12), P(26, 22)], fill=W, width=4 * S, joint="curve")
            d.line([P(6, 14), P(16, 4), P(26, 14)], fill=W, width=4 * S, joint="curve")
        atlas.paste(down(im, sz, sz), (i * sz, 0))
    save_tga(atlas, "icons.tga")


def skin_textures():
    """Pieces for the box skins (all white: tinted in game)."""
    W = (255, 255, 255, 255)
    # disc: filled circle; its quarters are the rounded corners, its halves the pill ends
    im = canvas(32, 32)
    ImageDraw.Draw(im).ellipse([0, 0, 32 * S - 1, 32 * S - 1], fill=W)
    save_tga(down(im, 32, 32), "disc.tga")
    # ring: 1.5 px outline of the same circle (rounded border)
    im = canvas(32, 32)
    ImageDraw.Draw(im).ellipse([0, 0, 32 * S - 1, 32 * S - 1], outline=W, width=int(1.5 * S))
    save_tga(down(im, 32, 32), "roundline.tga")
    # shadow: blurred rounded square, used as a 9-slice (corners 24 px)
    im = Image.new("RGBA", (64 * S, 64 * S), (0, 0, 0, 0))
    ImageDraw.Draw(im).rounded_rectangle([18 * S, 18 * S, 46 * S, 46 * S], radius=8 * S, fill=W)
    im = im.filter(ImageFilter.GaussianBlur(7 * S))
    save_tga(down(im, 64, 64), "shadow.tga")
    # vertical fade for the header (opaque at the top)
    im = Image.new("RGBA", (8, 32), (0, 0, 0, 0))
    for y in range(32):
        for x in range(8):
            im.putpixel((x, y), (255, 255, 255, int(255 * (1 - y / 31) ** 1.2)))
    save_tga(im, "vfade.tga")
    # parchment (style B): dark warm grain, tinted in game
    import random
    rnd = random.Random(7)
    im = Image.new("RGBA", (256, 128), (0, 0, 0, 0))
    px = im.load()
    for y in range(128):
        for x in range(256):
            v = 200 + rnd.randint(-28, 28)
            px[x, y] = (v, v, v, 255)
    im = im.filter(ImageFilter.GaussianBlur(0.8))
    save_tga(im, "parchment.tga")
    # gold frame (style B): double border with diamond corners, 9-slice 64x64, corners 16 px
    im = canvas(64, 64)
    d = ImageDraw.Draw(im)
    P = lambda v: v * S
    d.rectangle([P(5), P(5), P(59) - 1, P(59) - 1], outline=W, width=P(2))
    d.rectangle([P(10), P(10), P(54) - 1, P(54) - 1], outline=(255, 255, 255, 110), width=P(1))
    for cx, cy in ((5, 5), (59, 5), (5, 59), (59, 59)):
        d.polygon([(P(cx - 5), P(cy)), (P(cx), P(cy - 5)), (P(cx + 5), P(cy)), (P(cx), P(cy + 5))], fill=W)
    save_tga(down(im, 64, 64), "frame_b.tga")
    # spinner: arc with a fading tail (rotated in game)
    im = canvas(64, 64)
    d = ImageDraw.Draw(im)
    for k in range(60):
        a0 = -90 + k * 5
        alpha = int(255 * (k / 59) ** 1.6)
        d.arc([4 * S, 4 * S, 60 * S - 1, 60 * S - 1], a0, a0 + 6, fill=(255, 255, 255, alpha), width=6 * S)
    save_tga(down(im, 64, 64), "spinner.tga")
    # small diamond for dividers
    im = canvas(16, 16)
    ImageDraw.Draw(im).polygon([(0, 8 * S), (8 * S, 0), (16 * S, 8 * S), (8 * S, 16 * S)], fill=W)
    save_tga(down(im, 16, 16), "diamond.tga")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    arrow(); ring(); icons(); skin_textures()
    print("ok:", sorted(os.listdir(OUT)))
