"""Mock-ups of design ideas for the graveyard (not in the addon yet).

    python3 tools/graveyard_ideas.py   -> tools/out/idea-*.png and ideas.png
"""
import math
import os
import random
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import graveyard_preview as P  # noqa: E402
from graveyard_preview import PX, EDGE, HEAD, SW, SH, OUT, text, font  # noqa: E402

PAL = {
    'K': (18, 14, 26), 'g': (70, 74, 94), 'G': (104, 110, 132), 'L': (150, 156, 176), 'W': (204, 210, 224),
    'b': (62, 40, 30), 'B': (104, 68, 42), 'n': (152, 106, 64), 'e': (228, 220, 192), 'E': (168, 158, 128),
    'i': (44, 44, 58), 'I': (78, 82, 104), 'J': (122, 128, 156), 'Y': (236, 198, 60), 'y': (255, 226, 104),
    'o': (246, 146, 40), 'r': (204, 56, 30), 'R': (255, 40, 36), 'c': (150, 246, 255), 'C': (48, 166, 226),
    'v': (84, 124, 44), 'V': (120, 170, 60), 'p': (214, 238, 246), 'P': (136, 176, 206), 'm': (120, 60, 160),
    'M': (170, 110, 220), 'S': (230, 230, 240), 'h': (110, 140, 70), 'D': (86, 60, 46), 'd': (52, 36, 32),
    'u': (60, 90, 170), 'U': (90, 130, 220), 'q': (190, 60, 60),
}


def sprite(rows, outline=True):
    h, w = len(rows), max(len(r) for r in rows)
    im = Image.new('RGBA', (w + 2, h + 2))
    px = im.load()
    for y, r in enumerate(rows):
        for x, ch in enumerate(r):
            if ch in PAL:
                px[x + 1, y + 1] = PAL[ch] + (255,)
    if outline:
        add = []
        for y in range(h + 2):
            for x in range(w + 2):
                if px[x, y][3] == 0:
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        xx, yy = x + dx, y + dy
                        if 0 <= xx < w + 2 and 0 <= yy < h + 2 and px[xx, yy][3] and px[xx, yy][:3] != PAL['K']:
                            add.append((x, y))
                            break
        for x, y in add:
            px[x, y] = PAL['K'] + (255,)
    return im


def put(img, spr, x, y, scale=PX):
    """bottom centre at scene art pixel (x, y)."""
    s = spr.resize((spr.width * scale, spr.height * scale), Image.NEAREST)
    img.alpha_composite(s, (int(EDGE + x * PX - s.width / 2), int(HEAD + EDGE + y * PX - s.height)))


def base():
    graves, total = P.fake(50)
    assists = total // 5
    return P.render(50, graves, total - assists, assists, sum(g[3] for g in graves))


def scene_map(img, fn):
    """recolour every scene pixel: fn(x, y, (r, g, b)) in art pixels."""
    px = img.load()
    for Y in range(HEAD + EDGE, HEAD + EDGE + SH * PX):
        for X in range(EDGE, EDGE + SW * PX):
            r, g, b, a = px[X, Y]
            px[X, Y] = fn((X - EDGE) / PX, (Y - HEAD - EDGE) / PX, (r, g, b)) + (a,)


def mix(c, t, k):
    return tuple(int(c[i] + (t[i] - c[i]) * k) for i in range(3))


def label(img, title, sub):
    d = ImageDraw.Draw(img)
    w = img.width
    d.rectangle((EDGE + 150, EDGE + 2, w - EDGE - 110, EDGE + 52), fill=(13, 10, 20, 255))
    text(d, (EDGE + 160, EDGE + 8), title, 15, (255, 215, 110, 255))
    text(d, (EDGE + 160, EDGE + 32), sub, 10, (200, 200, 215, 255))


# ----------------------------------------------------------------------
def winter():
    img = base()

    def fn(x, y, c):
        r, g, b = c
        if y >= 90 and g > r and g >= b and g - r > 8:   # grass -> snow
            return mix(c, (214, 224, 238), 0.82)
        if y < 90:
            return mix(c, (40, 60, 110), 0.18)
        return mix(c, (190, 205, 230), 0.12)
    scene_map(img, fn)
    d = ImageDraw.Draw(img)
    rnd = random.Random(4)
    for _ in range(260):
        x, y = rnd.randrange(SW), rnd.randrange(SH)
        X, Y = EDGE + x * PX, HEAD + EDGE + y * PX
        d.rectangle((X, Y, X + (2 if rnd.random() < 0.3 else 1), Y + (2 if rnd.random() < 0.3 else 1)),
                    fill=(240, 246, 255, 230))
    # snow caps on the fence line and buildings
    cap = sprite(["SSSSSSSSSSSSSSSS"], outline=False)
    for x in range(8, 320, 16):
        put(img, cap, x, 82, PX)
    snowman = sprite([
        "..SSS...",
        ".SKSKS..",
        ".SSoSS..",
        "..SSS...",
        ".SSSSS..",
        "SSSKSSS.",
        "SSSSSSS.",
        ".SSSSS..",
    ])
    put(img, snowman, 300, 176)
    label(img, "1. Seasons", "Winter: snow, frost and snowflakes (October: pumpkins and purple fog)")
    return img


def barrens():
    img = base()

    def fn(x, y, c):
        r, g, b = c
        if y < 92:
            t = y / 92
            return mix(c, mix((70, 30, 60), (230, 120, 60), t), 0.55)
        if g > r and g >= b:
            return mix(c, (196, 150, 92), 0.75)
        return mix(c, (170, 120, 80), 0.25)
    scene_map(img, fn)
    cactus = sprite([
        "...vv...",
        "...vV...",
        "v..vV...",
        "vV.vV..v",
        "vV.vV.vV",
        "vVvvVvvV",
        ".vvvVvV.",
        "...vV...",
        "...vV...",
        "...vV...",
        "...vV...",
    ])
    skull = sprite([
        "e.......e",
        ".e.eee.e.",
        "..eeeee..",
        "..eKeKe..",
        "...eEe...",
    ])
    for x, y, s in ((22, 150, 2), (300, 140, 2), (60, 96, 1), (250, 96, 1), (128, 97, 1)):
        put(img, cactus, x, y, s * PX // 2 * 2 if s == 2 else PX)
    put(img, skull, 150, 199)
    label(img, "2. Zone theme", "Looks like the zone you kill most in: here the Barrens")
    return img


CLASS_GRAVES = {
    'WARRIOR': ["...J...", "...J...", "..JJJ..", ".YYYYY.", "...b...", "...b...", "...J...", "...J...", "...J...",
                "..DDD..", ".DDDDD."],
    'MAGE': ["..M....", ".MMm...", "..b....", "..b....", "..b....", "...b...", "...b...", "....b..", "..DDD..",
             ".DDDDD."],
    'HUNTER': [".n.....", "n.J....", "n..J...", "n...J..", "n...Y..", "n...J..", "n..J...", "n.J....", ".n.....",
               "DDDDD.."],
    'ROGUE': ["J.....J", "J.....J", ".J...J.", ".J...J.", "..J.J..", "..YbY..", ".b...b.", "DDDDDDD"],
    'SHAMAN': [".qqqq.", "qyqqyq", "qqqqqq", ".UUUU.", "UyUUyU", "UUUUUU", ".bbbb.", ".bBBb.", ".bBBb.", "DDDDDD"],
    'PRIEST': ["..YY..", ".YeeY.", "..YY..", "..ee..", "eeeeee", "..ee..", "..ee..", "..ee..", "DDDDDD"],
    'WARLOCK': ["..mm..", ".mMMm.", "mMcMMm", "mMMMMm", ".mMMm.", "..mm..", "..ii..", ".iIIi.", "DDDDDD"],
    'DRUID': ["..vV..", ".vVVv.", "vVhVVv", ".vVVv.", "..bB..", "..bB..", ".bbBB.", "DDDDDD"],
}


def classes():
    img = base()
    d = ImageDraw.Draw(img)
    # a strip over the field with one grave per class
    y0 = HEAD + EDGE + 128 * PX
    d.rectangle((EDGE + 8, y0 - 4, EDGE + SW * PX - 8, y0 + 120), fill=(14, 20, 18, 235))
    names = list(CLASS_GRAVES)
    for i, cls in enumerate(names):
        x = 22 + i * 39
        spr = sprite(CLASS_GRAVES[cls])
        put(img, spr, x, 182, PX * 2)
        col = P.CLASS[cls] if cls in P.CLASS else (255, 255, 255)
        text(d, (EDGE + x * PX, y0 + 112), cls.title(), 10, col + (255,), 'ms')
    label(img, "3. Class graves", "Each grave shows how they fought: sword, staff, bow, daggers, totem...")
    return img


def throne():
    img = base()
    rows = [
        "..........eee..........",
        ".........eKeKe.........",
        ".........eeeee.........",
        "...ee.....eEe.....ee...",
        "..eeee...RRRRR...eeee..",
        "..eKKe..eeeeeee..eKKe..",
        "..eeee.eKeeeeKe..eeee..",
        "..eEEe.eeeeeeee..eEEe..",
        "..eeeeeeKeeeKeeeeeeee..",
        "..eKeKeeeeeeeeeeeKeKe..",
        ".eeeeeemmmmmmmmmeeeeee.",
        ".eKeKeemMMMMMMMmeeKeKe.",
        ".eeeeeemmmmmmmmmeeeeee.",
        "eeKeeKeeeKeeKeeeKeeKeee",
        "eeeeeeeeeeeeeeeeeeeeeee",
        "eKeKeKeKeKeKeKeKeKeKeKe",
        "eeeeeeeeeeeeeeeeeeeeeee",
        ".EEEEEEEEEEEEEEEEEEEEE.",
    ]
    put(img, sprite(rows), 160, 150, PX * 2)
    d = ImageDraw.Draw(img)
    text(d, (EDGE + 160 * PX, HEAD + EDGE + 108 * PX), "x3", 11, (255, 210, 110, 255), 'mm')
    label(img, "4. Bone throne", "Grows a tier every 1,000 kills; your nemesis's skull on top")
    return img


def nemesis():
    img = base()
    d = ImageDraw.Draw(img)
    ghost = sprite([
        "....pppppp.....",
        "...pppppppp....",
        "..ppRRppRRpp...",
        "..ppRRppRRpP...",
        "..pppppppppP...",
        ".pppppKKppppP..",
        ".ppppKKKKpppPP.",
        "pppppppppppPPP.",
        ".pppppppppPPP..",
        ".ppppppppPPP...",
        "..pPpp.pPP.P...",
        "...P....P......",
    ])
    # a fading red trail behind it
    for k in range(8):
        x = 70 + k * 12
        y = 150 - math.sin(k / 2) * 8
        r = 3 + k * 0.6
        X, Y = EDGE + x * PX, HEAD + EDGE + y * PX
        d.ellipse((X - r * PX, Y - r * PX, X + r * PX, Y + r * PX), fill=(255, 50, 40, 20 + k * 10))
    put(img, ghost, 172, 156, PX * 2)
    text(d, (EDGE + 172 * PX, HEAD + EDGE + 124 * PX), "Gorzak", 11, (255, 90, 80, 255), 'ms')
    label(img, "5. Living nemesis", "Your nemesis haunts the field; kill them and the ghost bursts apart")
    return img


def dawn():
    img = base()

    def fn(x, y, c):
        if y < 92:
            t = y / 92
            sky = mix((40, 40, 110), (250, 160, 120), t ** 1.4)
            return mix(c, sky, 0.7)
        return mix(c, (255, 190, 150), 0.12)
    scene_map(img, fn)
    d = ImageDraw.Draw(img)
    cx, cy = EDGE + 230 * PX, HEAD + EDGE + 88 * PX
    for r, a in ((60, 40), (44, 70), (30, 255)):
        d.pieslice((cx - r, cy - r, cx + r, cy + r), 180, 360, fill=(255, 220, 130, a))
    label(img, "6. Night to dawn", "The sky turns towards sunrise as you level; level 100 brings the blood moon")
    return img


if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    made = []
    for name, fn in (("seasons", winter), ("zone", barrens), ("classes", classes), ("throne", throne),
                     ("nemesis", nemesis), ("dawn", dawn)):
        im = fn()
        p = os.path.join(OUT, "idea-%s.png" % name)
        im.save(p)
        made.append(im)
    w, h = made[0].width // 2, made[0].height // 2
    sheet = Image.new('RGBA', (w * 2 + 12, h * 3 + 18), (13, 10, 20, 255))
    for i, im in enumerate(made):
        sheet.alpha_composite(im.resize((w, h), Image.LANCZOS), ((i % 2) * (w + 12), (i // 2) * (h + 9)))
    sheet.save(os.path.join(OUT, "ideas.png"))
    print("ok")
