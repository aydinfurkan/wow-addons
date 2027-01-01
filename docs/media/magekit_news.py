"""What's new scroll for MageKit (MageKit/Media/News*.tga).

    NewsPaper  512x512  the parchment with its shadow, stretched to the window's height
    NewsRod    512x64   the rolled end with its shadow, used at the top and the bottom
    NewsSeal   128x128  red wax seal with the MageKit logo
    NewsTrade  512x256  2.1.0's picture: 428x179 at the top left (Furkan's screenshot, cropped)

Run: python3 docs/media/magekit_news.py
"""
import math
import os
import struct
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
MEDIA = os.path.join(HERE, "..", "..", "MageKit", "Media")
SHOTS = os.path.join(HERE, "..", "curseforge", "magekit", "shots")


def tga(name, im):
    r, g, b, a = im.convert("RGBA").split()
    head = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, im.width, im.height, 32, 0x28)
    with open(os.path.join(MEDIA, name + ".tga"), "wb") as f:
        f.write(head + Image.merge("RGBA", (b, g, r, a)).tobytes())


def mix(a, b, t):
    """a to b by t (an array); colors as float arrays."""
    t = np.clip(t, 0, 1)[..., None]
    return np.array(a, float) * (1 - t) + np.array(b, float) * t


rng = np.random.default_rng(7)


def clouds(w, h, cell, octaves=5, stretch=1.0):
    """Smooth fractal noise, 0 to 1. stretch > 1: longer along x."""
    out, amp = np.zeros((h, w)), 1.0
    for o in range(octaves):
        c = max(1.0, cell / 2 ** o)
        gw, gh = max(2, int(w / (c * stretch)) + 2), max(2, int(h / c) + 2)
        grid = Image.fromarray((rng.random((gh, gw)) * 255).astype("uint8"))
        out += amp * np.asarray(grid.resize((w, h), Image.BICUBIC), float) / 255
        amp *= .55
    out -= out.min()
    return out / out.max()


def blur(a, r):
    return np.asarray(Image.fromarray((np.clip(a, 0, 1) * 255).astype("uint8")).filter(ImageFilter.GaussianBlur(r)), float) / 255


def light(height, strength):
    """How much a bumpy sheet catches light from the top left, around 0."""
    gy, gx = np.gradient(height)
    return -(gx + gy) * strength


def vellum(w, h):
    """Flat old parchment: blotches, stains, fibres, grain and dents. Float RGB."""
    big, mid = clouds(w, h, 190, 4), clouds(w, h, 60, 5)
    c = mix((231, 208, 158), (196, 158, 98), big * 1.1 - .1)
    c += (mid - .5)[..., None] * np.array((34, 36, 34))
    stain = np.clip((clouds(w, h, 120, 4) - .66) * 5, 0, 1)
    c = c * (1 - .20 * stain[..., None]) + np.array((120, 78, 34)) * .20 * stain[..., None]
    fibre = clouds(w, h, 5, 2, 14) + clouds(h, w, 5, 2, 14).T
    c += (fibre - fibre.mean())[..., None] * 16
    c += rng.normal(0, 3.2, (h, w))[..., None]
    c += light(blur(clouds(w, h, 34, 4), 1.2), 240)[..., None]
    return c


def rgba(c, alpha):
    a = np.dstack([np.clip(c, 0, 255), np.clip(alpha, 0, 1) * 255])
    return Image.fromarray(a.astype("uint8"), "RGBA")


def ragged(n, amp, cell):
    """An uneven edge: n offsets, mostly small, with a few deeper nicks."""
    a = clouds(n, 2, cell, 6)[0] * amp
    for _ in range(4):
        at, size, deep = rng.integers(20, n - 20), rng.integers(4, 10), rng.uniform(.5, 1.1) * amp
        a += deep * np.clip(1 - np.abs(np.arange(n) - at) / size, 0, 1)
    return a


# Paper: 24 px of soft shadow at each side, then a worn, darkened edge. The rolls
# above and below it throw a shadow on its ends.
N, SIDE = 512, 24
yy, xx = np.mgrid[0:N, 0:N].astype(float)
left, right = SIDE + ragged(N, 7, 60)[:, None], N - SIDE - ragged(N, 7, 60)[:, None]
inside = np.minimum(xx - left, right - xx)          # px from the worn edge
paper = vellum(N, N)
burn = np.exp(-np.clip(inside, 0, None) / (10 + 26 * clouds(N, N, 70, 3)))
paper = paper * (1 - .55 * burn[..., None]) + np.array((92, 54, 20)) * .55 * burn[..., None]
paper += np.where((inside >= 0) & (inside < 2), 26, 0)[..., None] * (xx < N / 2)[..., None]   # the sheet's thickness
for at in (.34, .67):                                # old folds: a dark line with a lit lip
    d = yy - N * at - 3 * np.sin(xx / 70 + at * 9)
    fade = .45 + .55 * clouds(N, N, 50, 3)
    paper -= (17 * np.exp(-(d / 1.3) ** 2) * fade)[..., None]
    paper += (13 * np.exp(-((d - 3) / 1.8) ** 2) * fade)[..., None]
for d, deep in ((yy, .62), (N - 1 - yy, .34)):       # shadow of the rolls
    paper *= (1 - deep * np.exp(-np.clip(d - 14, 0, None) / 15))[..., None]
solid = np.clip(inside + .5, 0, 1)
shadow = blur(np.roll(solid, 3, 0), 7) * .55
alpha = solid + shadow * (1 - solid)
paper = paper * (solid / np.maximum(alpha, 1e-6))[..., None]
tga("NewsPaper", rgba(paper, alpha))

# Roll: the same sheet wound up. Lit from above, a seam where the sheet's edge lies,
# and the inner turns looking out a little at both ends. Shadow below.
W, H, R = 512, 64, 24                                # the roll is 2 * R high, centred at y = 28
yy, xx = np.mgrid[0:H, 0:W].astype(float)
skin = vellum(W, H)
out, cover = np.zeros((H, W, 3)), np.zeros((H, W))
for inset, r, dark in ((4, 14, .50), (10, 19, .72), (17, R, 1)):   # inner turns first
    lft, rgt = inset + ragged(H, 5, 18)[:, None], W - inset - ragged(H, 5, 18)[:, None]
    t = (yy - 28) / r
    m = np.clip(np.minimum(np.minimum(xx - lft, rgt - xx), r - np.abs(yy - 28)) + .5, 0, 1)
    curve = np.sqrt(np.clip(1 - t ** 2, 0, 1))
    lit = .34 + .80 * np.clip(curve * .80 - t * .46, 0, None)
    lit += .16 * np.exp(-((t + .42) / .16) ** 2)
    c = skin * (lit * dark)[..., None]
    if r == R:
        seam = 9 + 2.5 * np.sin(xx / 60) + ragged(W, 2.5, 40)[None, :]
        d = yy - 28 - seam
        c *= (1 - .48 * np.exp(-np.clip(d, 0, None) / 3) * (d >= 0))[..., None]
        c += (24 * np.exp(-((d + 1.5) / 1.2) ** 2))[..., None]
        end = np.minimum(xx - lft, rgt - xx)
        c *= (1 - .45 * np.exp(-np.clip(end, 0, None) / 7))[..., None]
    out = out * (1 - m[..., None]) + c * m[..., None]
    cover = np.maximum(cover, m)
under = blur(np.roll(cover, 7, 0), 4) * .5
alpha = cover + under * (1 - cover)
tga("NewsRod", rgba(out * (cover / np.maximum(alpha, 1e-6))[..., None], alpha))

# Seal: uneven wax, a pressed ring, the logo in the middle.
N = 512
seal = Image.new("RGBA", (N, N), (0, 0, 0, 0))
d = ImageDraw.Draw(seal)


def blob(r, wobble):
    return [(N / 2 + (r + wobble * math.sin(5 * a) + wobble * .6 * math.sin(9 * a + 1)) * math.cos(a),
             N / 2 + (r + wobble * math.sin(5 * a) + wobble * .6 * math.sin(9 * a + 1)) * math.sin(a))
            for a in (i * math.tau / 360 for i in range(360))]


d.polygon(blob(236, 9), fill=(104, 14, 10, 255))
d.polygon([(x - 5, y - 7) for x, y in blob(222, 9)], fill=(168, 32, 24, 255))
d.ellipse([86, 86, 426, 426], fill=(110, 15, 11, 255))
d.ellipse([92, 94, 426, 426], fill=(134, 22, 16, 255))
logo = Image.open(os.path.join(MEDIA, "Logo.tga")).convert("RGBA").resize((340, 340), Image.LANCZOS)
round_ = Image.new("L", (N, N), 0)
ImageDraw.Draw(round_).ellipse([104, 104, 408, 408], fill=255)
layer = Image.new("RGBA", (N, N), (0, 0, 0, 0))
layer.paste(logo, (86, 86))
seal = Image.composite(layer, seal, round_)
tga("NewsSeal", seal.resize((128, 128), Image.LANCZOS))

# 2.1.0: the button on the trade window, with a soft light around it.
shot = Image.open(os.path.join(SHOTS, "trade-button.png")).convert("RGBA")
# The screenshot is from before - and + and food: redraw its row from its own pixels, 1.18 px per
# unit. Drop this once there is a new screenshot (and glow around the whole row).
old = shot.crop((110, 146, 210, 169))                 # "Conjure 0/20"


def blank(w):
    """The same button, w wide, without text."""
    b = Image.new("RGBA", (w, 23))
    fill = old.crop((5, 0, 6, 23)).resize((w, 23))
    b.paste(fill, (0, 0))
    b.paste(old.crop((0, 0, 5, 23)), (0, 0))
    b.paste(old.crop((95, 0, 100, 23)), (w - 5, 0))
    return b


def sign(plus):
    b = blank(16)
    d = ImageDraw.Draw(b)
    for off, color in ((1, (20, 0, 0, 255)), (0, (255, 209, 0, 255))):
        d.rectangle([4 + off, 11 + off, 10 + off, 12 + off], fill=color)
        if plus:
            d.rectangle([6 + off, 8 + off, 8 + off, 15 + off], fill=color)
    return b


water = Image.new("RGBA", (64, 64), (18, 44, 84, 255))
d = ImageDraw.Draw(water)
d.polygon([(24, 8), (40, 8), (40, 24), (52, 38), (52, 54), (46, 60), (18, 60), (12, 54), (12, 38), (24, 24)], fill=(214, 236, 250, 255))
d.polygon([(15, 40), (49, 40), (49, 53), (45, 57), (19, 57), (15, 53)], fill=(52, 140, 224, 255))
d.rectangle([22, 3, 42, 10], fill=(176, 128, 70, 255))
bread = Image.new("RGBA", (64, 64), (58, 34, 14, 255))
d = ImageDraw.Draw(bread)
d.ellipse([4, 16, 60, 54], fill=(146, 84, 30, 255))
d.ellipse([7, 16, 57, 46], fill=(222, 160, 82, 255))
for x in (17, 29, 41):
    d.line([(x + 6, 21), (x, 38)], fill=(250, 214, 146, 255), width=5)


def amount(icon):
    """- (icon) 0/20 +, 91 px wide."""
    out = Image.new("RGBA", (91, 23), (18, 16, 15, 255))
    mid = blank(59)
    mid.paste(icon.resize((15, 15), Image.LANCZOS), (4, 4))
    text = old.crop((58, 3, 93, 20))                  # "0/20"
    mid.paste(text, (20, 3))
    out.paste(sign(False), (0, 0))
    out.paste(mid, (16, 0))
    out.paste(sign(True), (75, 0))
    return out


row = Image.new("RGBA", (91 * 2 + 5, 23))
row.paste(amount(water), (0, 0))
row.paste(amount(bread), (96, 0))
row.paste(shot.crop((60, 146, 65, 169)), (91, 0))
empty = shot.crop((60, 142, 100, 173)).resize((198, 31))
shot.paste(empty.crop((0, 0, 100, 31)), (110, 142))
shot.paste(row, (209 - row.width, 146))
box = [209 - row.width, 146, 209, 169]
glow = Image.new("L", shot.size, 0)
ImageDraw.Draw(glow).rounded_rectangle([box[0] - 5, box[1] - 5, box[2] + 5, box[3] + 5], 6, fill=255)
glow = glow.filter(ImageFilter.GaussianBlur(5))
ImageDraw.Draw(glow).rectangle(box, fill=0)
shot = Image.composite(Image.new("RGBA", shot.size, (140, 215, 255, 255)), shot, glow)
pic = Image.new("RGBA", (512, 256), (0, 0, 0, 0))
pic.paste(shot, (0, 0))
tga("NewsTrade", pic)
