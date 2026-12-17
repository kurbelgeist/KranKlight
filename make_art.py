#!/usr/bin/env python3
"""Baked art for KranKlight: the title backdrop (400x240: night specks, a
crescent moon, the lettering, a row of rooftops with lit windows and a street
lamp throwing its cone), the launcher card (350x155), icon (32x32) and launch
image. Pure 1-bit.

    python3 make_art.py
"""
import os
from PIL import Image, ImageDraw, ImageFont, ImageChops

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "source", "images", "launcher")
TITLE_FONT = "/System/Library/Fonts/Supplemental/Futura.ttc"

LIT = [0xFF, 0xDD, 0xFF, 0x77] * 2
ROOF = [0x55, 0x00, 0xAA, 0x00] * 2
GREY = [0xAA, 0x55] * 4


def pattern(img, mask, pat):
    px, mp = img.load(), mask.load()
    w, h = img.size
    for y in range(h):
        row = pat[y % 8]
        for x in range(w):
            if mp[x, y]:
                px[x, y] = 255 if (row >> (7 - x % 8)) & 1 else 0


def specks(d, w, h, count=60, maxy=None):
    for i in range(1, count):
        x, y = (i * 97) % w, (i * 53) % h
        if maxy is None or y < maxy:
            d.point((x, y), fill=255)


def moon(img, d, x, y, r):
    d.ellipse([x - r, y - r, x + r, y + r], fill=255)
    d.ellipse([x - r + r // 2, y - r - r // 4, x + r + r // 2, y + r - r // 4], fill=0)


def lamp(img, d, x, ground, h, cone_to=None):
    """a street lamp at x standing on `ground`, h tall; its light cone below"""
    top = ground - h
    if cone_to:
        m = Image.new("L", img.size, 0)
        ImageDraw.Draw(m).polygon([(x - 5, top + 14), (x + 5, top + 14), (x + cone_to, ground), (x - cone_to, ground)], fill=255)
        pattern(img, m, LIT)
    d.rectangle([x - 2, top + 16, x + 1, ground], fill=255)
    d.rectangle([x - 6, ground - 3, x + 5, ground], fill=255)
    d.polygon([(x - 9, top + 2), (x + 8, top + 2), (x, top - 5)], fill=255)
    d.rectangle([x - 7, top + 2, x + 6, top + 14], fill=255)
    d.rectangle([x - 4, top + 5, x + 3, top + 11], fill=0)
    d.rectangle([x - 1, top + 6, x, top + 10], fill=255)
    d.rectangle([x - 5, top + 14, x + 4, top + 16], fill=255)


def houses(img, d, x0, x1, ground, seed=3):
    """a row of gabled rooftops, roofs in the game's roof dither, windows lit"""
    x = x0
    k = seed
    while x < x1:
        w = 28 + (k * 13) % 22
        h = 34 + (k * 17) % 30
        top = ground - h
        m = Image.new("L", img.size, 0)
        md = ImageDraw.Draw(m)
        md.rectangle([x, top, x + w, ground], fill=255)
        md.polygon([(x - 3, top + 1), (x + w + 3, top + 1), (x + w // 2, top - 14)], fill=255)
        d.rectangle([x - 1, top - 1, x + w + 1, ground], fill=0)
        d.polygon([(x - 5, top + 2), (x + w + 5, top + 2), (x + w // 2, top - 16)], fill=0)
        pattern(img, m, ROOF if k % 2 else GREY)
        d.line([(x - 3, top + 1), (x + w // 2, top - 14), (x + w + 3, top + 1)], fill=255)
        for wy in range(top + 8, ground - 8, 14):
            for wx in range(x + 6, x + w - 6, 11):
                if (wx * 7 + wy * 3 + k) % 5 != 0:
                    d.rectangle([wx, wy, wx + 4, wy + 6], fill=255)
        if k % 3 == 0:
            d.rectangle([x + w // 2 + 4, top - 12, x + w // 2 + 8, top - 4], fill=255)
        x += w + 8
        k += 1


def title():
    img = Image.new("L", (400, 240), 0)
    d = ImageDraw.Draw(img)
    specks(d, 400, 240, 70, maxy=150)
    moon(img, d, 196, 124, 9)
    d.text((14, 18), "KranKlight", font=ImageFont.truetype(TITLE_FONT, 38), fill=255)
    houses(img, d, 4, 196, 236, 3)
    lamp(img, d, 120, 236, 70, 26)
    d.rectangle([0, 236, 222, 240], fill=255)
    return img.point(lambda v: 255 if v > 127 else 0).convert("1")


def card():
    img = Image.new("L", (350, 155), 0)
    d = ImageDraw.Draw(img)
    specks(d, 350, 155, 50, maxy=90)
    moon(img, d, 318, 26, 13)
    houses(img, d, 150, 346, 152, 4)
    lamp(img, d, 120, 152, 92, 30)
    d.text((14, 22), "KranKlight", font=ImageFont.truetype(TITLE_FONT, 42), fill=255)
    d.rectangle([0, 151, 350, 155], fill=255)
    return img.point(lambda v: 255 if v > 127 else 0).convert("1")


def launch():
    img = title().convert("L")
    d = ImageDraw.Draw(img)
    houses(img, d, 226, 396, 236, 6)
    lamp(img, d, 312, 236, 84, 34)
    return img.point(lambda v: 255 if v > 127 else 0).convert("1")


def icon():
    img = Image.new("L", (32, 32), 255)
    d = ImageDraw.Draw(img)
    d.polygon([(6, 8), (26, 8), (16, 1)], fill=0)
    d.rectangle([8, 8, 24, 22], fill=0)
    d.rectangle([11, 11, 21, 19], fill=255)
    d.rectangle([15, 12, 17, 18], fill=0)
    d.rectangle([14, 22, 18, 31], fill=0)
    d.rectangle([9, 29, 23, 31], fill=0)
    return img.convert("1")


def main():
    os.makedirs(OUT, exist_ok=True)
    title().save(os.path.join(HERE, "source", "images", "title.png"))
    card().save(os.path.join(OUT, "card.png"))
    launch().save(os.path.join(OUT, "launchImage.png"))
    icon().save(os.path.join(OUT, "icon.png"))
    print("art ->", OUT)


if __name__ == "__main__":
    main()
