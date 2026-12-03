"""Pixel art for the HordeSense graveyard.

Draws every sprite (graves, decorations, animation frames) and the night
background, packs them into one texture and writes:

    Graveyard.tga      the texture (512x512, 32-bit, what WoW loads)
    GraveyardArt.lua   where each sprite and frame sits in that texture

Run from the repository root:  python3 tools/graveyard_art.py
Sprites are drawn without an outline; one dark outline pixel is added
around every sprite automatically.
"""
import math
import os
import random
import struct
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ATLAS = 512
BG_W, BG_H = 320, 200

PAL = {
    '.': None,
    'K': (18, 14, 26, 255),     # outline
    'g': (70, 74, 94, 255),     # stone, darkest
    'G': (104, 110, 132, 255),  # stone, shade
    'L': (150, 156, 176, 255),  # stone
    'W': (204, 210, 224, 255),  # stone, lit edge
    'm': (62, 104, 58, 255),    # moss
    'M': (108, 150, 72, 255),   # moss, light
    'b': (62, 40, 30, 255),     # wood, dark
    'B': (104, 68, 42, 255),    # wood
    'n': (152, 106, 64, 255),   # wood, light
    'd': (52, 36, 32, 255),     # dirt, dark
    'D': (86, 60, 46, 255),     # dirt
    'w': (255, 250, 222, 255),  # flame core / star
    'y': (255, 226, 104, 255),  # flame / light
    'o': (246, 146, 40, 255),   # flame / pumpkin light
    'r': (204, 56, 30, 255),    # flame tip
    'O': (226, 116, 30, 255),   # pumpkin
    'h': (160, 74, 22, 255),    # pumpkin shade
    'v': (84, 124, 44, 255),    # stem
    'i': (44, 44, 58, 255),     # iron dark
    'I': (78, 82, 104, 255),    # iron
    'J': (122, 128, 156, 255),  # iron lit
    'e': (228, 220, 192, 255),  # bone
    'E': (168, 158, 128, 255),  # bone shade
    'p': (214, 238, 246, 220),  # ghost
    'P': (136, 176, 206, 200),  # ghost shade
    'R': (255, 40, 36, 255),    # red eye
    'c': (150, 246, 255, 255),  # wisp
    'C': (48, 166, 226, 230),   # wisp edge
    'k': (28, 26, 38, 255),     # crow
    'u': (64, 68, 102, 255),    # crow sheen
    'Y': (236, 198, 60, 255),   # gold / beak
    'q': (196, 46, 58, 255),    # mushroom cap
    'Q': (244, 128, 126, 255),  # cap spots
    'l': (244, 238, 204, 255),  # moon
    'z': (206, 200, 162, 255),  # moon shade
    'Z': (172, 166, 138, 255),  # crater
    's': (232, 84, 66, 255),    # blood moon
    'S': (176, 44, 44, 255),
    'x': (124, 28, 36, 255),
    't': (58, 48, 70, 255),     # roof
    'T': (92, 78, 104, 255),    # roof lit
    'U': (40, 70, 160, 255),    # banner blue
    'V': (74, 114, 212, 255),   # banner blue light
    'f': (110, 220, 80, 255),   # brew
    'F': (54, 150, 52, 255),    # brew dark
    'a': (40, 66, 50, 255),     # grass dark
    'A': (66, 104, 62, 255),    # grass
    'H': (255, 255, 255, 255),  # pure white
    '1': (255, 240, 170, 140),  # soft glow
    '2': (255, 240, 170, 70),   # softer glow
    '3': (190, 200, 220, 60),   # fog
    '4': (190, 200, 220, 36),   # fog thin
    '5': (150, 246, 255, 110),  # wisp glow
    '6': (255, 60, 50, 110),    # red glow
    '7': (255, 240, 170, 30),   # faintest glow
    '8': (80, 255, 170, 80),    # aurora green
    '9': (110, 210, 255, 60),   # aurora blue
    '0': (190, 120, 255, 45),   # aurora violet
    '!': (24, 20, 36, 255),     # far silhouette
    '@': (40, 34, 56, 255),     # far silhouette, lit
    '#': (255, 90, 50, 70),     # horizon fire glow
    '$': (255, 60, 40, 35),     # horizon fire glow, faint
}

SPRITES = {}   # name -> list of frames; frame = list of rows (strings)
NO_OUTLINE = set()


def sprite(name, *frames, outline=True):
    w = max(len(r) for f in frames for r in f)
    h = max(len(f) for f in frames)
    out = []
    for f in frames:
        rows = [r.ljust(w, '.') for r in f]
        rows += ['.' * w] * (h - len(rows))
        for r in rows:
            for ch in r:
                if ch not in PAL:
                    sys.exit("%s: unknown colour %r" % (name, ch))
        out.append(rows)
    SPRITES[name] = out
    if not outline:
        NO_OUTLINE.add(name)


class Canvas:
    """A small grid to draw a sprite procedurally."""
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.g = [['.'] * w for _ in range(h)]

    def px(self, x, y, c):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.g[y][x] = c

    def rect(self, x0, y0, x1, y1, c):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.px(x, y, c)

    def get(self, x, y):
        if 0 <= x < self.w and 0 <= y < self.h:
            return self.g[y][x]
        return '.'

    def rows(self):
        return [''.join(r) for r in self.g]

    def copy(self):
        c = Canvas(self.w, self.h)
        c.g = [r[:] for r in self.g]
        return c


# ----------------------------------------------------------------------
# Graves, smallest to grandest (by how often you fought that player)
# ----------------------------------------------------------------------
sprite('g_cross', [
    "...nB...",
    "...nB...",
    "nnnnnnnB",
    "BBBnBBBB",
    "...nB...",
    "...nB...",
    "...nB...",
    "...nB...",
    "...nB...",
    "...nB...",
    "...nB...",
    "...bb...",
])
sprite('g_small', [
    "...LLLL...",
    ".WLLLLLLG.",
    "WLLLLLLLLG",
    "WLLLggLLLG",
    "WLLggggLLG",
    "WLLLggLLLG",
    "WLLLggLLLG",
    "WLLLLLLLGG",
    "WLLLLLLLGG",
    "LmLLLLLGGg",
    "mMmLLLGGgg",
    "mmmGGGGggg",
])
sprite('g_head', [
    "....LLLLLL....",
    "..WLLLLLLLLG..",
    ".WLLLLLLLLLLG.",
    "WLLLLLLLLLLLLG",
    "WLLLLLLLLLLLLG",
    "WLLggggggggLLG",
    "WLLLLLLLLLLLLG",
    "WLLLgggggggLLG",
    "WLLLLLLLLLLLLG",
    "WLLggggggLLLLG",
    "WLLLLLLLLLLLGG",
    "WLLLLLLLLLLLGG",
    "LLLLLLLLLLLGGg",
    "mLLLLLLLLLLGGg",
    "MmLLLLLLLLGGgg",
    "mmMLLLLLLGGGgg",
    "WLLLLLLLLLLLGg",
    "GGGGGGGGGGGGgg",
])
sprite('g_obelisk', [
    "....WG....",
    "....WG....",
    "...WLLG...",
    "...WLLG...",
    "...WLLG...",
    "...WLLG...",
    "...WggG...",
    "...WgRG...",
    "...WggG...",
    "...WLLG...",
    "...WLLG...",
    "...WLLG...",
    "...WLLG...",
    "...WLLG...",
    "...WLLG...",
    "...WLLG...",
    "...WLLG...",
    "..GGGGGG..",
    "..WLLLLG..",
    "..WLggLG..",
    "..WLLLLG..",
    ".gggggggg.",
    ".WLLLLLLG.",
    ".mLLLLLGg.",
    ".MmmLGGgg.",
])
sprite('g_crypt', [
    "...LLLLLLLLLLLL...",
    "..WLLLLLLLLLLLLG..",
    ".WLLLLLLLLLLLLLLG.",
    "gggggggggggggggggg",
    "WLLLLLLLLLLLLLLLLG",
    "WLLLLLLeeeeLLLLLLG",
    "WLLLLLeeeeeeLLLLLG",
    "WLLLLLeKeeKeLLLLLG",
    "WLLLLLeeeeeeLLLLLG",
    "WLLLLLLeEEeLLLLLLG",
    "WLLLLLLLLLLLLLLLLG",
    "WLLLLLLLLLLLLLLLGG",
    "mLLLLLLLLLLLLLLGGg",
    "MmmLLLLLLLLLLLGGgg",
    "GGGGGGGGGGGGGGGGgg",
])
# tiny graves for the crowded middle of the field
sprite('m_cross', [
    ".n.",
    "nnn",
    ".n.",
    ".n.",
    ".b.",
])
sprite('m_stone', [
    ".LL.",
    "WLLG",
    "WLLG",
    "LLGg",
])
sprite('m_head', [
    ".LLL.",
    "WLLLG",
    "WLgLG",
    "WLLLG",
    "LLLGg",
])
sprite('mound', [
    "...DDDDDDDDDD...",
    ".DDDDdDDDDDDdDD.",
    "DDdDDDDDdDDDDDdD",
    "dddddddddddddddd",
])
sprite('mound_fresh', [
    "...DDnDDDDnDD...",
    ".DDnDDDnDDDDnDD.",
    "DnDDDnDDDnDDDnDD",
    "DDDDDDDDDDDDDDDD",
])

# class emblems: stand beside a grave and show how that player fought
sprite('cl_WARRIOR', [   # sword driven into the ground
    "...YY...",
    "..YyyY..",
    "...YY...",
    "...bB...",
    "...bB...",
    "...bB...",
    "YYYYYYYY",
    ".YyyyyY.",
    "...WJ...",
    "...WJ...",
    "...WJ...",
    "...WJ...",
    "...WJ...",
    "...WJ...",
    "...WJ...",
    "..DDDD..",
])
sprite('cl_PALADIN', [   # warhammer
    ".YYYYYY.",
    "YWLLLLGY",
    "YWLLLLGY",
    "YWLLLLGY",
    ".YYYYYY.",
    "...nB...",
    "...nB...",
    "...nB...",
    "...Yy...",
    "...nB...",
    "...nB...",
    "...nB...",
    "...nB...",
    "...nB...",
    "..DDDD..",
])
sprite('cl_MAGE', [      # staff with a glowing orb
    "..5555..",
    ".5cHcC5.",
    ".5ccCC5.",
    "..5CC5..",
    "..YnBY..",
    "...nB...",
    "...nB...",
    "...nB...",
    "...nB...",
    "...nB...",
    "...nB...",
    "...nB...",
    "...nB...",
    "...nB...",
    "...nB...",
    "...bb...",
    "..DDDD..",
])
sprite('cl_HUNTER', [    # bow, string and arrow
    "..nB....",
    ".n..e...",
    "n...e.Y.",
    "n...e.J.",
    "B...e.J.",
    "B...e.J.",
    "B...e.J.",
    "B...e.J.",
    "n...e.J.",
    "n...e.b.",
    ".n..e.q.",
    "..nB..q.",
    "...b....",
    "..DDDD..",
])
sprite('cl_ROGUE', [     # two daggers, crossed
    "W.....W",
    "WJ...JW",
    ".WJ.JW.",
    "..WJW..",
    "..YJY..",
    ".Yb.bY.",
    ".b...b.",
    "b.....b",
    "DDDDDDD",
])
sprite('cl_SHAMAN', [    # carved totem
    "U......U",
    "UV.qq.VU",
    ".VqqqqV.",
    "..qyqy..",
    "..qqqq..",
    "..qKKq..",
    "..nnBB..",
    "..nyny..",
    "..nBBB..",
    "..nKKB..",
    "..UUVV..",
    "..UyVy..",
    "..UVVV..",
    "..bbbb..",
    ".DDDDDD.",
])
sprite('cl_PRIEST', [    # holy symbol
    "...ee...",
    "..eYYe..",
    "..eYYe..",
    "eeeYYeee",
    "eYYYYYYe",
    "eeeYYeee",
    "...YY...",
    "...YY...",
    "...YE...",
    "...YE...",
    "...YE...",
    "..DDDD..",
])
sprite('cl_WARLOCK', [   # skull in fel fire
    "..f..f..",
    ".fFf.F..",
    ".fFffFf.",
    "fFeeeeFf",
    "FeeeeeeF",
    "FeKKeKKe",
    ".eKKeKKe",
    ".eeeKeee",
    "..eEeEe.",
    "..ieiei.",
    ".iIIIIi.",
    "DDDDDDDD",
])
sprite('cl_DRUID', [     # antlered staff with a leaf
    "M.....M.",
    "M..M..M.",
    ".M.M.M..",
    "..MMMM..",
    "..MnBM..",
    "...nB...",
    "..MnB...",
    ".MMnB...",
    "..MnB...",
    "...nB...",
    "...nB...",
    "...nB...",
    "...nB...",
    "..DDDD..",
])

# ----------------------------------------------------------------------
# Eras: a big set piece every 10 levels
# ----------------------------------------------------------------------
def far_crosses():
    rnd = random.Random(10)
    c = Canvas(100, 16)
    c.rect(0, 14, 99, 15, '!')
    x = 2
    while x < 97:
        h = rnd.randint(5, 11)
        kind = rnd.random()
        if kind < 0.6:                    # cross
            c.rect(x, 14 - h, x, 13, '!')
            c.rect(x - 1, 14 - h + 2, x + 1, 14 - h + 2, '!')
            c.px(x, 14 - h, '@')
        else:                             # stone
            c.rect(x - 1, 14 - h + 3, x + 1, 13, '!')
            c.px(x, 14 - h + 2, '!')
            c.px(x - 1, 14 - h + 3, '@')
        x += rnd.randint(3, 6)
    return c.rows()


def castle():
    c = Canvas(72, 46)
    rnd = random.Random(20)
    def tower(x0, x1, top, broken):
        c.rect(x0, top, x1, 45, '!')
        for x in range(x0, x1 + 1, 3):     # crenellations
            c.rect(x, top - 2, x + 1, top - 1, '!')
        if broken:
            for x in range(x0, x1 + 1):
                for y in range(top - 2, top + rnd.randint(0, 6)):
                    c.px(x, y, '.')
        for y in range(top, 46):
            c.px(x0, y, '@')
    tower(4, 15, 6, False)
    tower(50, 62, 14, True)
    c.rect(15, 22, 50, 45, '!')            # wall
    for x in range(15, 51, 3):
        c.rect(x, 20, x + 1, 21, '!')
    for x in range(28, 40):                # a breach in the wall
        for y in range(20, 22 + abs(x - 34) // 1 * 0 + (6 - abs(x - 34))):
            c.px(x, y, '.')
    c.rect(8, 12, 9, 14, 'o')              # windows, one still lit
    c.rect(8, 22, 9, 24, '@')
    c.rect(55, 24, 56, 26, '@')
    c.rect(22, 30, 24, 34, '@')
    c.rect(64, 36, 71, 45, '!')            # rubble
    c.px(66, 35, '!')
    c.px(69, 34, '!')
    return c.rows()


def aurora():
    w, h = 220, 40
    c = Canvas(w, h)
    for x in range(w):
        if math.sin(x / 5.0) + math.sin(x / 13.0) < -1.6:
            continue
        cy = 22 + 7 * math.sin(x / 26.0) + 3 * math.sin(x / 8.5)
        fade = min(1.0, x / 30.0, (w - 1 - x) / 30.0)
        if fade < 0.5 and (x % 3 == 0 or (fade < 0.25 and x % 2)):
            continue
        ray = 6 + 10 * abs(math.sin(x / 3.1)) * abs(math.sin(x / 17.0))   # tall rays rise from the band
        top = int(cy - ray)
        for y in range(max(0, top), min(h, int(cy) + 4)):
            d = y - cy
            ch = '8' if d > -2 else ('9' if d > -8 else '0')
            c.px(x, y, ch)
    return c.rows()


def dragon():
    c = Canvas(112, 34)
    # spine: a long sagging curve from the tail (left) to the neck (right)
    pts = []
    for x in range(4, 92):
        y = int(24 - 10 * math.sin((x - 4) / 88.0 * math.pi) + (3 if x < 20 else 0) * (20 - x) / 20.0)
        pts.append((x, y))
    for i, (x, y) in enumerate(pts):
        c.px(x, y, 'e' if i % 3 else 'E')
        if i % 3 == 0:
            c.px(x, y - 1, 'e')
    # ribs hanging from the middle of the spine
    for x in range(30, 70, 4):
        y0 = dict(pts)[x]
        for k in range(1, 12 - abs(x - 50) // 4):
            c.px(x + (1 if k > 6 else 0), y0 + k, 'e' if k % 4 else 'E')
    # legs, folded on the ground
    for x0 in (28, 66):
        for k in range(6):
            c.px(x0 - k, 30 - k // 2, 'E')
        c.rect(x0 - 7, 32, x0 + 1, 32, 'e')
    # neck rising to the skull
    for k in range(10):
        c.px(92 + k, 24 - int(k * 1.1), 'e')
    sk = ["..eee.......",
          ".eeeeeeee...",
          "eeKeeeeeeeee",
          "eeeeeEeEeEe.",
          ".eeeEeEeEe..",
          "..E...E....."]
    for y, row in enumerate(sk):
        for x, ch in enumerate(row):
            if ch != '.':
                c.px(99 + x, 9 + y, ch)
    c.px(100, 8, 'E')                      # horns
    c.px(99, 7, 'E')
    c.px(98, 6, 'e')
    c.rect(0, 33, 111, 33, '.')
    return c.rows()


def comet():
    c = Canvas(52, 22)
    for k in range(44):                    # tail toward the upper right
        x, y = 6 + k, 15 - int(k * 0.32)
        for dy in range(-2, 3):
            if abs(dy) * 10 > 44 - k + 4:
                continue
            ch = 'c' if (k < 10 and dy == 0) else ('5' if k < 26 and abs(dy) < 2 else '2')
            if k > 34 and (k + dy) % 2:
                continue
            c.px(x, y + dy, ch)
    c.rect(3, 14, 7, 18, '1')
    c.rect(4, 15, 6, 17, 'H')
    c.px(5, 16, 'w')
    return c.rows()


def warbanner(wave):
    c = Canvas(10, 24)
    c.rect(1, 0, 1, 23, 'b')
    c.px(1, 0, 'Y')
    c.rect(1, 2, 8, 2, 'n')
    for y in range(3, 19):
        off = 0
        if wave:
            off = 1 if 6 <= y <= 12 else 0
        for x in range(2, 9):
            edge = 18 - (2 if x in (4, 5, 6) else 0)
            if y > edge:
                continue
            c.px(x + off, y, 'S' if x in (2, 8) else 's')
    skull = [".eee.", "eKeKe", "eeeee", ".eEe."]
    for y, row in enumerate(skull):
        for x, ch in enumerate(row):
            if ch != '.':
                c.px(3 + x + (1 if wave else 0), 7 + y, ch)
    return c.rows()


def brazier(f):
    c = Canvas(14, 30)
    flames = [
        ["....r.....", "...ror..r.", "..royor.ro", ".rowwyorr.", "royywwyor.", ".rywwwyr..", "..oyyyo..."],
        [".....r....", ".r..ror...", "ror.royor.", ".royywwor.", "rorywwyor.", ".roywwyr..", "..oyyyo..."],
        ["...r......", "..ror..r..", "..royr.ror", ".royywyor.", "rroywwyorr", ".ryywwwr..", "..oyyyo..."],
    ][f]
    for y, row in enumerate(flames):
        for x, ch in enumerate(row):
            if ch != '.':
                c.px(2 + x, y, ch)
    c.rect(1, 7, 12, 7, 'J')               # bowl
    c.rect(2, 8, 11, 9, 'I')
    c.rect(3, 10, 10, 10, 'i')
    c.rect(6, 11, 7, 26, 'I')              # stand
    for y in range(11, 27):
        c.px(6, y, 'J')
    c.rect(3, 27, 10, 27, 'I')
    c.rect(2, 28, 11, 29, 'i')
    return c.rows()


def necropolis():
    c = Canvas(66, 46)
    # floating rock, an upside-down cone
    for y in range(26, 46):
        half = int(28 - (y - 26) * 1.35)
        for x in range(33 - half, 33 + half):
            c.px(x, y, '@' if (x + y * 3) % 7 == 0 else '!')
    # three tiers of a dark ziggurat with green windows
    for i, (w2, y0, y1) in enumerate(((26, 18, 26), (19, 10, 18), (12, 3, 10))):
        c.rect(33 - w2, y0, 32 + w2, y1, '!')
        c.rect(33 - w2, y0, 32 + w2, y0, '@')
        for x in range(33 - w2 + 3, 33 + w2 - 3, 5):
            c.px(x, y0 + 3, 'f')
    c.rect(32, 0, 33, 3, 'F')              # crystal spire
    c.px(32, 0, 'f')
    for x in (12, 53):                     # glowing shards dripping from the rock
        c.px(x, 30, 'F')
        c.px(x, 31, 'f')
    return c.rows()


def bolt(f):
    c = Canvas(18, 64)
    rnd = random.Random(90 + f)
    x = 9
    for y in range(64):
        if y % 6 == 0:
            x = max(2, min(15, x + rnd.choice((-3, -2, 2, 3))))
        c.px(x, y, 'H')
        c.px(x - 1, y, 'c')
        c.px(x + 1, y, '5')
        if y in (20, 38) and f == 0:
            for k in range(1, 8):
                c.px(x + k, y + k, 'c')
    return c.rows()


def clouds():
    c = Canvas(170, 22)
    rnd = random.Random(91)
    for _ in range(26):
        cx, cy, r = rnd.randint(8, 162), rnd.randint(7, 13), rnd.randint(5, 9)
        for y in range(cy - r, cy + r):
            for x in range(cx - r * 2, cx + r * 2):
                if ((x - cx) / 2.0) ** 2 + (y - cy) ** 2 < r * r:
                    c.px(x, y, '@' if y < cy - r + 3 else '!')
    return c.rows()


def horizon():
    c = Canvas(320, 14)
    for y in range(14):
        for x in range(320):
            if y >= 6 or (x * 7 + y * 13) % (7 - y // 2 + 1) == 0:
                c.px(x, y, '#' if y > 8 else '$')
    return c.rows()


def dragonskull():
    """a giant skull and ribs arching up over the horizon."""
    c = Canvas(120, 44)
    for i, (cx, r) in enumerate(((12, 8), (28, 12), (46, 15), (65, 16), (84, 14))):
        for a in range(0, 181, 3):          # a rib: half a ring standing on the ground
            ang = math.radians(a)
            x = int(round(cx + math.cos(ang) * r * 0.6))
            y = int(round(43 - math.sin(ang) * r * 1.7))
            c.px(x, y, 'e')
            c.px(x + 1, y, 'E')
    for x in range(6, 92):                  # the spine along the ground
        c.px(x, 42 - (1 if x % 5 == 0 else 0), 'e')
        c.px(x, 43, 'E')
    sk = [
        "......eeeeeee.........",
        "....eeeeeeeeeeee......",
        "..eeeeeeeeeeeeeeeE....",
        ".eeeKKKeeeeeeeeeeeEE..",
        "eeeKKKKKeeeeeeeeeeeeE.",
        "eeeeKKKeeeeeeeeeeeeeee",
        "eeeeeeeeeeeeEeeEeeEeeE",
        ".eeeeeeeeeeeKeeKeeKeeK",
        "..eEeEeEeEe..eEeeEeeE.",
        "...e.e.e.e...........",
    ]
    for y, row in enumerate(sk):
        for x, ch in enumerate(row):
            if ch != '.':
                c.px(97 + x, 33 + y, ch)
    for k in range(9):                      # horns sweeping back
        c.px(99 - k, 32 - k // 2, 'E' if k % 3 else 'e')
        c.px(104 - k, 32 - k, 'e')
    return c.rows()


def risen(f):
    """a skeleton climbing out of the ground: arms down, then raised."""
    rows = [
        ["..eee..", ".eKeKe.", "..eee..", "...e...", ".eeeee.", "e.eee.e", "e.eee.e", "..e.e..", "..e.e..", ".e...e."],
        ["e.eee.e", "eeKeKee", "..eee..", "...e...", ".eeeee.", "..eee..", "..eee..", "..e.e..", "..e.e..", ".e...e."],
    ][f]
    return rows


def throne(tiers):
    base = [
        "..........eee..........",
        ".........eKeKe.........",
        ".........eeeee.........",
        "...ee.....eEe.....ee...",
        "..eeee...sssss...eeee..",
        "..eKKe..eeeeeee..eKKe..",
        "..eeee.eKeeeeKe..eeee..",
        "..eEEe.eeeeeeee..eEEe..",
        "..eeeeeeKeeeKeeeeeeee..",
        "..eKeKeeeeeeeeeeeKeKe..",
        ".eeeeeexxxxxxxxxeeeeee.",
        ".eKeKeexsssssssxeeKeKe.",
        ".eeeeeexxxxxxxxxeeeeee.",
        "eeKeeKeeeKeeKeeeKeeKeee",
        "eeeeeeeeeeeeeeeeeeeeeee",
    ]
    pile = []
    for t in range(tiers):                  # one more row of skulls a tier
        w = 23 + 2 * (t + 1)
        pile.append(''.join('e' if i % 3 else 'E' for i in range(w)))
        pile.append(''.join('K' if i % 3 == 1 else 'e' for i in range(w)))
    W = 23 + 2 * 5
    rows = [r.center(W, '.') for r in base] + [r.center(W, '.') for r in pile]
    H = len(base) + 10
    return ['.' * W] * (H - len(rows)) + rows


sprite('dragonskull', dragonskull())
sprite('risen', risen(0), risen(1))
sprite('throne', *[throne(k) for k in range(6)])
sprite('far_crosses', far_crosses(), outline=False)
sprite('castle', castle(), outline=False)
sprite('aurora', aurora(), outline=False)
sprite('comet', comet(), outline=False)
sprite('warbanner', warbanner(0), warbanner(1))
sprite('brazier', brazier(0), brazier(1), brazier(2))
sprite('necropolis', necropolis(), outline=False)
sprite('bolt', bolt(0), bolt(1), outline=False)
sprite('clouds', clouds(), outline=False)
sprite('horizon', horizon(), outline=False)

# ----------------------------------------------------------------------
# Animated little things
# ----------------------------------------------------------------------
sprite('candle', [
    "..y..",
    ".yoy.",
    ".ywy.",
    "..K..",
    ".eeE.",
    ".eeE.",
    ".eeE.",
    ".eeE.",
    "EEEEE",
], [
    ".y...",
    ".yo..",
    ".ywy.",
    "..K..",
    ".eeE.",
    ".eeE.",
    ".eeE.",
    ".eeE.",
    "EEEEE",
], [
    "...y.",
    "..oy.",
    ".ywy.",
    "..K..",
    ".eeE.",
    ".eeE.",
    ".eeE.",
    ".eeE.",
    "EEEEE",
])
sprite('torch', [
    ".r..r.",
    ".ror..",
    "royor.",
    ".ywyo.",
    "..yo..",
    ".bBBb.",
    "..nB..",
    "..nB..",
    "..nB..",
    "..nB..",
    "..nB..",
    "..nB..",
    "..bb..",
], [
    "..r...",
    "..ro.r",
    ".royo.",
    ".ywyor",
    "..oy..",
    ".bBBb.",
    "..nB..",
    "..nB..",
    "..nB..",
    "..nB..",
    "..nB..",
    "..nB..",
    "..bb..",
], [
    "...r..",
    "r.or..",
    ".oyor.",
    "royw..",
    "..yo..",
    ".bBBb.",
    "..nB..",
    "..nB..",
    "..nB..",
    "..nB..",
    "..nB..",
    "..nB..",
    "..bb..",
])
_lantern = [
    "...JJ...",
    "..J..J..",
    ".IIIIII.",
    ".IyyyyI.",
    ".IywwyI.",
    ".IyyyyI.",
    ".IIIIII.",
    "...IJ...",
    "...IJ...",
    "...IJ...",
    "...IJ...",
    "...IJ...",
    "...IJ...",
    "...IJ...",
    "...IJ...",
    "...IJ...",
    "..IIJJ..",
    ".IIIJJJ.",
]
sprite('lantern', _lantern, [r.replace('y', 'o').replace('w', 'y') for r in _lantern])
_pumpkin = [
    ".....vv.....",
    "....vv......",
    "..hOOOOOOh..",
    ".hOOhOOhOOh.",
    "hOOyOhOOyOOh",
    "hOyyyhOyyyOh",
    "hOOOOhOOOOOh",
    "hOyOyOyOyOOh",
    ".hOyyyyyyOh.",
    "..hhOOOOhh..",
]
sprite('pumpkin', _pumpkin, [r.replace('y', 'o') for r in _pumpkin])
sprite('cauldron', [
    "...f....f.....",
    "..fFf.......f.",
    ".iFfFfFfFFfi..",
    "iiiiiiiiiiiiii",
    ".IJJIIIIIIIIi.",
    "IJIIIIIIIIIIii",
    "IJIIIIIIIIIIii",
    ".IIIIIIIIIIii.",
    "..iiiiiiiiii..",
    "..i..oyo...i..",
    "....royor.....",
], [
    "........f.....",
    "...f...fFf....",
    ".iFfFfFFFfFi..",
    "iiiiiiiiiiiiii",
    ".IJJIIIIIIIIi.",
    "IJIIIIIIIIIIii",
    "IJIIIIIIIIIIii",
    ".IIIIIIIIIIii.",
    "..iiiiiiiiii..",
    "..i..yoy...i..",
    "....oryro.....",
], [
    "....f.........",
    "...fFf....f...",
    ".iFFfFfFfFFi..",
    "iiiiiiiiiiiiii",
    ".IJJIIIIIIIIi.",
    "IJIIIIIIIIIIii",
    "IJIIIIIIIIIIii",
    ".IIIIIIIIIIii.",
    "..iiiiiiiiii..",
    "..i..oyo...i..",
    "...ryoyor.....",
])
sprite('crow', [
    "..kkk....",
    ".kYkkY...",
    "..kkkk...",
    "..kukkk..",
    ".kkuukkk.",
    "..kkuukkk",
    "...kkk...",
    "...Y.Y...",
], [
    "..kkk....",
    ".kkkkY...",
    "..kkkk...",
    "..kukkk..",
    ".kkuukkk.",
    "..kkuukkk",
    "...kkk...",
    "...Y.Y...",
], [
    "....kkk..",
    "...YkkYk.",
    "...kkkk..",
    "..kukkk..",
    ".kkuukkk.",
    "..kkuukkk",
    "...kkk...",
    "...Y.Y...",
])
sprite('bat', [
    "k.....k.....k",
    "kk...kkk...kk",
    "kkk.kRkRk.kkk",
    ".kkkkkkkkkkk.",
    "..kk.kkk.kk..",
    "......k......",
], [
    ".....k.k.....",
    "....kRkRk....",
    "..kkkkkkkkk..",
    ".kkkkkkkkkkk.",
    "kk.k..k..k.kk",
    "k...........k",
])
sprite('wisp', [
    "..555..",
    ".5cCc5.",
    "5cHcCc5",
    "5CccHc5",
    "5cCcCc5",
    ".5cCc5.",
    "..555..",
], [
    "...5...",
    "..5c5..",
    ".5cHc5.",
    "5cHHcC5",
    ".5cCc5.",
    "..5c5..",
    "...5...",
], outline=False)
sprite('firefly', [
    ".1.",
    "1y1",
    ".1.",
], outline=False)
sprite('star', [
    ".2.",
    "2w2",
    ".2.",
], outline=False)
sprite('star_big', [
    "..2..",
    "..1..",
    "21w12",
    "..1..",
    "..2..",
], outline=False)
sprite('shooting', [
    "22111ww",
    "....2w.",
], outline=False)
sprite('ghost', [
    "...pppp....",
    "..pppppp...",
    ".ppKppKpp..",
    ".ppKppKpP..",
    ".pppppppP..",
    "pppppKppPP.",
    "ppppppppPP.",
    "pppppppPPP.",
    ".ppppppPP..",
    ".pppppPPP..",
    "..pPp.pP.P.",
    "...P...P...",
], [
    "...pppp....",
    "..pppppp...",
    ".ppKppKpp..",
    ".ppKppKpP..",
    ".pppppppP..",
    ".ppppKppPP.",
    "pppppppPPP.",
    "pppppppPPP.",
    ".ppppppPP..",
    "..pppppPP..",
    "..PpP.pPp..",
    "..P...P....",
])
sprite('nemesis', [
    "..6666...",
    ".6pppp6..",
    "6ppRppR6.",
    "6ppRppR6.",
    "6pppppp6.",
    "6ppppppP6",
    ".ppppppP.",
    ".pPp.pPP.",
    "..P...P..",
], [
    "..6666...",
    ".6pppp6..",
    "6ppRppR6.",
    "6ppppppP.",
    "6pppppp6.",
    "6ppppppP6",
    ".pppppPP.",
    "..PpPp.P.",
    "..P..P...",
], outline=False)
sprite('hand', [
    "...e....",
    ".e.e.e..",
    ".e.e.e..",
    ".eeeee.e",
    ".eeeeeE.",
    "..eeeE..",
    "..eE....",
    "DDDDDDDD",
], [
    "........",
    "..e.e...",
    ".e.e.e..",
    ".eeeeee.",
    ".eeeeE..",
    "..eeeE..",
    "..eE....",
    "DDDDDDDD",
])
_banner = [
    "Y.........",
    "nYYYYYYYY.",
    "nUVVVVVU..",
    "nUVVYVVU..",
    "nUVYYYVU..",
    "nUVVYVVU..",
    "nUVVVVVU..",
    "nUVVVVU...",
    "nUVVVU....",
    "nUVVU.....",
    "nUVU......",
    "nUU.......",
    "n.........",
    "n.........",
    "n.........",
    "n.........",
    "n.........",
    "n.........",
    "bb........",
]
sprite('banner', _banner, [
    "Y.........",
    "nYYYYYYYY.",
    "n.UVVVVVU.",
    "n.UVVYVVU.",
    "nUVVYYYVU.",
    "nUVVVYVU..",
    "nUVVVVVU..",
    "nUVVVVU...",
    "n.UVVU....",
    "n.UVVU....",
    "n.UVU.....",
    "n.UU......",
    "n.........",
    "n.........",
    "n.........",
    "n.........",
    "n.........",
    "n.........",
    "bb........",
])

# ----------------------------------------------------------------------
# Still decorations
# ----------------------------------------------------------------------
sprite('mushroom', [
    ".qqQq.",
    "qQqqqq",
    "qqqQqq",
    "..ee..",
    "..eE..",
])
sprite('mushrooms', [
    "....qqq.....",
    "...qQqqq....",
    "...qqqQq.qq.",
    ".....e..qQqq",
    ".qq..e....e.",
    "qQqq.E....E.",
    "..e..E....E.",
])
sprite('skulls', [
    "....eee.....",
    "...eeeee....",
    "...eKeKe....",
    "..eeeeEee...",
    ".eeeeeEeeee.",
    "eKeKeEeKeKeE",
    "eeeeEEeeeeEE",
    ".eEeE..eEeE.",
])
sprite('bones', [
    "e.......e.",
    "eeEEEEEEee",
    "e..e.....e",
    "..eeEEEEe.",
    "..e....ee.",
])
sprite('bush', [
    "..b.....b...",
    "b.b..b..b.b.",
    ".bb.b..bb.b.",
    "..bbb.b.bb..",
    "b..bbbbbb..b",
    ".bb.bBbb.bb.",
    "...bbBbbb...",
    "....bBb.....",
])
sprite('coffin', [
    "..bbbbb..",
    ".bBnnnBb.",
    "bBnnnnnBb",
    "bBnnYnnBb",
    "bBnYYYnBb",
    "bBnnYnnBb",
    "bBnnYnnBb",
    "bBnnnnnBb",
    ".bBnnnBb.",
    ".bBnnnBb.",
    ".bBnnnBb.",
    ".bBnnnBb.",
    "..bBnBb..",
    "..bbbbb..",
])
sprite('shovel', [
    "..nBn.",
    "..n.n.",
    "...n..",
    "...n..",
    "...n..",
    "...n..",
    "...n..",
    "...n..",
    "..IJI.",
    ".IJJJI",
    ".IJJJI",
    ".IJJJI",
    "..IJI.",
    "DDDDDD",
])
sprite('sign', [
    "nnnnnnnnnnnnn",
    "nBBBBBBBBBBBn",
    "nBKBKKBKKBBBn",
    "nBKBKBBKBKBBn",
    "nBKKBBBKKBBBn",
    "nBKBKBBKBBBBn",
    "nBBBBBBBBBBBn",
    "nnnnnnnnnnnnn",
    ".....bB......",
    ".....bB......",
    ".....bB......",
    ".....bB......",
    ".....bB......",
    "...DDDDDD....",
])
sprite('web', [
    "JJ.....J.....",
    "J.JJ..J....JJ",
    "J...JJJJJJJ..",
    "J..J.J.J..J..",
    ".JJ...JJ..J..",
    ".J...J..JJ...",
    ".J..J..J.....",
    "J..J..J......",
    "J.J...J......",
    "JJ...J.......",
    "J....J.......",
], outline=False)
sprite('well', [
    "....tttttttt....",
    "..tTTTTTTTTTTt..",
    ".tTTTTTTTTTTTTt.",
    "ttttttttttttttt.",
    "..b..........b..",
    "..b....J.....b..",
    "..b....J.....b..",
    "..b...IJI....b..",
    "..b...IJI....b..",
    "WLLLLLLLLLLLLLLG",
    "LggLLggLLggLLggG",
    "LLLLLLLLLLLLLLLG",
    "LGGLLGGLLGGLLGGg",
    "LLLLLLLLLLLLLLGg",
    "GGGGGGGGGGGGGGgg",
])
sprite('angel', [
    "......ee.......",
    "LL...WLLG...LG.",
    "WLL..WLLG..LLG.",
    "WLLL.WLLG.LLLG.",
    "WLLLLWLLGLLLLG.",
    ".WLLLWLLLLLLG..",
    ".WLLLLLLLLLLG..",
    "..WLLLLLLLLG...",
    "..WLLLLLLLLG...",
    "....WLLLLG.....",
    "....WLLLLG.....",
    "....WLLLLG.....",
    "...WLLLLLLG....",
    "...WLLLLLLG....",
    "...WLLLLLLG....",
    "...WLLLLLLGG...",
    "..WLLLLLLLLGG..",
    "..WLLLLLLLLGG..",
    "..mLLLLLLLLGg..",
    ".GGGGGGGGGGGGg.",
    ".WLLLLLLLLLLGg.",
    ".WLLLLLLLLLLGg.",
    ".mMmLLLLLLGGgg.",
    "GGGGGGGGGGGGGgg",
])
sprite('reaper', [
    "...............J",
    "..........JJJJJ.",
    ".....kkk.J......",
    "....kkkkkb......",
    "...kkkRkRb......",
    "...kkkkkkb......",
    "...kkkkkkkb.....",
    "..kkkkkkkkb.....",
    "..kkkkkkkkkb....",
    "..kkkkkekkkb....",
    "..kkkkkkkkkkb...",
    "..kkkkkkkkkkb...",
    ".kkkkkkkkkkkkb..",
    ".kkkkkkkkkkkkb..",
    ".kkkkkkkkkkkkkb.",
    ".kkkkkkkkkkkkkb.",
    "kkkkkkkkkkkkkkkb",
    "kkkkkkkkkkkkkkkk",
    "WLLLLLLLLLLLLLGg",
    "GGGGGGGGGGGGGGgg",
])
sprite('moon', [
    ".......lllllll........",
    ".....lllllllllll......",
    "....lllllllllllllz....",
    "...lllllZZlllllllzz...",
    "..llllllZZllllllllzz..",
    ".lllllllllllllllllzzz.",
    ".llllllllllllZZZllzzz.",
    "lllllllllllllZZZlllzzz",
    "llllZZllllllllZlllllzz",
    "lllZZZZllllllllllllzzz",
    "lllZZZZlllllllllllzzzz",
    "llllZZlllllllZlllllzzz",
    "llllllllllllllllllzzzz",
    "lllllllllllllllllzzzzz",
    ".llllllllZZlllllzzzzz.",
    ".lllllllZZZZlllzzzzzz.",
    "..llllllZZZlllzzzzzz..",
    "...llllllllllzzzzzz...",
    "....llllllzzzzzzzz....",
    ".....zzzzzzzzzzzz.....",
    ".......zzzzzzzz.......",
], outline=False)
def moon_phase(rows, lit):
    """keep the right part lit; the shadow covers the left (1 - lit) of the disc."""
    w = len(rows[0])
    out = []
    for y, r in enumerate(rows):
        xs = [x for x, ch in enumerate(r) if ch != '.']
        if not xs:
            out.append(r)
            continue
        x0, x1 = xs[0], xs[-1]
        half = (x1 - x0 + 1) / 2.0
        cx = (x0 + x1) / 2.0
        # terminator: an ellipse edge moving from the left limb to the right
        edge = cx + half * (1 - 2 * lit) * 1.0
        row = ''
        for x, ch in enumerate(r):
            if ch == '.':
                row += '.'
            elif x < edge - 0.5:
                row += '!' if ch != '.' else '.'
            else:
                row += ch
        out.append(row)
    return out


SPRITES['moon'] = [SPRITES['moon'][0]] + [moon_phase(SPRITES['moon'][0], f) for f in (0.75, 0.5, 0.3, 0.15)]
sprite('bloodmoon', *[[r.replace('l', 's').replace('z', 'S').replace('Z', 'x')
                       for r in SPRITES['moon'][0]]], outline=False)
def glow():
    c = Canvas(30, 30)
    for y in range(30):
        for x in range(30):
            d = math.hypot(x - 14.5, y - 14.5)
            if d < 9:
                c.px(x, y, '1')
            elif d < 12:
                c.px(x, y, '2')
            elif d < 15:
                c.px(x, y, '7')
    return c.rows()


sprite('glow', glow(), outline=False)


# fog: a soft band that tiles left to right
def fog():
    rnd = random.Random(7)
    c = Canvas(96, 10)
    for x in range(96):
        ph = math.sin(x / 96 * 2 * math.pi * 2) * 1.5 + math.sin(x / 96 * 2 * math.pi * 3 + 1) * 1
        top = int(3 + ph)
        for y in range(10):
            if y >= top:
                c.px(x, y, '3' if (y - top) % 4 < 2 or rnd.random() < 0.3 else '4')
    return c.rows()


sprite('fog', fog(), outline=False)


def gate(swing=0.0):
    """swing 0 = shut, 1 = wide open (the leaves turn toward you and narrow)."""
    c = Canvas(34, 30)
    for x0 in (0, 28):   # stone pillars
        c.rect(x0, 2, x0 + 5, 29, 'L')
        for y in range(2, 30):
            c.px(x0, y, 'W')
            c.px(x0 + 5, y, 'G')
        c.rect(x0 - 0, 0, x0 + 5, 1, 'G')
        c.rect(x0, 0, x0 + 4, 0, 'W')
        c.rect(x0 + 1, 6, x0 + 4, 6, 'g')
        c.rect(x0 + 1, 26, x0 + 4, 26, 'g')
        c.px(x0 + 1, 27, 'm')
        c.px(x0 + 2, 28, 'M')
        c.px(x0 + 1, 28, 'm')

    def column(x, to, bar=None):
        """draw the shut gate's column x at column 'to'."""
        mid = 16.5
        arch = int(2 + abs(x - mid) ** 1.35 / 3.2)
        if bar is None:
            bar = x % 2 == 0 or x in (16, 17)
        if bar:
            for y in range(arch, 30):
                c.px(to, y, 'J' if x % 4 else 'I')
            c.px(to, arch - 1, 'J')
        c.px(to, arch, 'J')
        c.px(to, 11, 'J')
        c.px(to, 26, 'J')

    if swing <= 0:
        for x in range(6, 28):
            column(x, x)
        c.px(16, 0, 'Y')
        c.px(17, 0, 'Y')
        c.px(16, 1, 'Y')
        c.px(17, 1, 'Y')
        return c.rows()
    # the path through the open gate, and the leaves folded to the pillars
    w = max(3, round(11 * (1 - swing * 0.75)))
    for y in range(24, 30):
        for x in range(6 + w, 28 - w):
            c.px(x, y, 'D' if (x + y) % 3 else 'd')
    for i in range(w):
        src = 6 + int(i * 11 / w)
        bar = i % 2 == 0 or i == w - 1
        column(src, 6 + i, bar)            # left leaf
        column(33 - src, 27 - i, bar)      # right leaf, mirrored
    return c.rows()


sprite('gate', gate(), gate(0.5), gate(1.0))


def fence():
    c = Canvas(16, 15)
    for x in range(0, 16, 4):
        c.px(x + 1, 0, 'J')
        c.px(x, 1, 'J')
        c.px(x + 1, 1, 'J')
        c.px(x + 2, 1, 'J')
        for y in range(2, 15):
            c.px(x + 1, y, 'J' if y < 13 else 'I')
    for x in range(16):
        c.px(x, 4, 'I')
        c.px(x, 11, 'I')
    return c.rows()


sprite('fence', fence(), outline=True)


def tree():
    c = Canvas(34, 46)
    rnd = random.Random(3)

    def branch(x, y, ang, length, width):
        for i in range(length):
            x += math.cos(ang)
            y -= math.sin(ang)
            for w in range(width):
                c.px(int(round(x)) + w, int(round(y)), 'b' if w == 0 else 'B')
            ang += rnd.uniform(-0.18, 0.18)
        if length > 3:
            for d in (-0.6, 0.55):
                branch(x, y, ang + d + rnd.uniform(-0.2, 0.2), int(length * 0.68), max(1, width - 1))

    for x in range(14, 19):
        for y in range(34, 46):
            c.px(x, y, 'b' if x == 14 else ('n' if x == 16 else 'B'))
    c.px(12, 45, 'b')
    c.px(13, 45, 'b')
    c.px(19, 45, 'B')
    c.px(20, 45, 'b')
    branch(16, 34, math.pi / 2, 14, 3)
    branch(15, 38, math.pi * 0.8, 9, 2)
    branch(18, 37, math.pi * 0.22, 9, 2)
    return c.rows()


sprite('tree', tree())


def mausoleum():
    c = Canvas(40, 32)
    # pediment
    for y in range(0, 8):
        half = y * 2 + 2
        c.rect(20 - half, y, 19 + half, y, 'L')
        c.px(20 - half, y, 'W')
        c.px(19 + half, y, 'G')
    c.rect(4, 5, 35, 5, 'L')
    c.rect(4, 6, 35, 6, 'G')
    c.rect(2, 7, 37, 8, 'L')
    c.rect(2, 8, 37, 8, 'G')
    c.rect(17, 2, 22, 4, 'g')        # round window
    c.px(19, 3, 'Y')
    c.px(20, 3, 'Y')
    # walls and columns
    c.rect(4, 9, 35, 27, 'G')
    for x0 in (5, 11, 25, 31):
        c.rect(x0, 9, x0 + 3, 27, 'L')
        c.rect(x0, 9, x0, 27, 'W')
        c.rect(x0 + 3, 9, x0 + 3, 27, 'G')
        c.rect(x0 - 1, 9, x0 + 4, 10, 'L')
        c.rect(x0 - 1, 26, x0 + 4, 27, 'L')
    c.rect(16, 14, 23, 27, 'K')      # door
    c.rect(17, 13, 22, 13, 'K')
    c.rect(19, 17, 20, 22, 'g')
    c.px(21, 21, 'Y')
    # steps
    c.rect(1, 28, 38, 29, 'L')
    c.rect(1, 29, 38, 29, 'G')
    c.rect(0, 30, 39, 31, 'G')
    c.rect(0, 31, 39, 31, 'g')
    for (x, y) in ((4, 26), (5, 27), (33, 25), (34, 26), (35, 27), (2, 29), (36, 29)):
        c.px(x, y, 'm')
    c.px(6, 27, 'M')
    return c.rows()


sprite('mausoleum', mausoleum())


def chapel(lit):
    c = Canvas(44, 56)
    # tower with spire
    c.rect(18, 14, 25, 30, 'L')
    c.rect(18, 14, 18, 30, 'W')
    c.rect(25, 14, 25, 30, 'G')
    for y in range(4, 14):
        half = (y - 4) // 2 + 1
        c.rect(22 - half, y, 21 + half, y, 't')
        c.px(22 - half, y, 'T')
    c.px(21, 0, 'Y')
    c.px(21, 1, 'Y')
    c.px(20, 1, 'Y')
    c.px(22, 1, 'Y')
    c.px(21, 2, 'Y')
    c.px(21, 3, 'Y')
    c.rect(20, 17, 23, 22, 'K')     # belfry window
    c.rect(21, 16, 22, 16, 'K')
    c.rect(21, 19, 22, 21, 'Y' if lit else 'J')
    # roof
    for y in range(24, 36):
        half = (y - 24) * 2 + 2
        c.rect(22 - half, y, 21 + half, y, 't')
        c.rect(22 - half, y, 22 - half + 1, y, 'T')
    # walls
    c.rect(2, 36, 41, 55, 'L')
    c.rect(2, 36, 2, 55, 'W')
    c.rect(41, 36, 41, 55, 'G')
    c.rect(2, 55, 41, 55, 'G')
    for y in range(38, 55, 4):       # stone courses
        for x in range(3, 41):
            if (x + (y // 4) * 3) % 7 == 0:
                c.px(x, y, 'G')
    win = 'y' if lit else 'o'
    for x0 in (6, 32):               # windows
        c.rect(x0, 40, x0 + 5, 48, 'K')
        c.rect(x0 + 1, 39, x0 + 4, 39, 'K')
        c.rect(x0 + 1, 41, x0 + 4, 47, win)
        c.rect(x0 + 1, 44, x0 + 4, 44, 'K')
        c.rect(x0 + 2, 41, x0 + 3, 47, 'w' if lit else 'y')
        c.rect(x0 + 2, 44, x0 + 3, 44, 'K')
    # round rose window
    for y in range(-3, 4):
        for x in range(-3, 4):
            d = x * x + y * y
            if d <= 10:
                c.px(22 + x - 1 if False else 21 + x, 31 + y, 'K' if d > 6 else (win if d > 1 else 'w'))
    # door
    c.rect(17, 43, 26, 55, 'K')
    c.rect(18, 42, 25, 42, 'K')
    c.rect(18, 44, 25, 55, 'b')
    c.rect(21, 44, 22, 55, 'B')
    c.px(24, 50, 'Y')
    c.px(3, 54, 'm')
    c.px(4, 54, 'M')
    c.px(3, 53, 'm')
    c.px(39, 54, 'm')
    c.px(40, 54, 'm')
    return c.rows()


sprite('chapel', chapel(False), chapel(True))


def belltower(swing):
    c = Canvas(20, 60)
    for y in range(0, 10):
        half = y // 2 + 1
        c.rect(10 - half, y, 9 + half, y, 't')
        c.px(10 - half, y, 'T')
    c.rect(2, 10, 17, 11, 'G')
    c.rect(3, 12, 16, 59, 'L')
    c.rect(3, 12, 3, 59, 'W')
    c.rect(16, 12, 16, 59, 'G')
    c.rect(6, 14, 13, 24, 'K')       # bell opening
    c.rect(7, 13, 12, 13, 'K')
    bx = 9 + swing
    c.rect(bx - 1, 16, bx + 1, 16, 'Y')
    c.rect(bx - 2, 17, bx + 2, 20, 'Y')
    c.rect(bx - 3, 21, bx + 3, 21, 'o')
    c.px(bx, 22, 'o')
    c.rect(7, 25, 12, 25, 'G')
    for y in range(28, 58, 5):
        for x in range(4, 16):
            if (x + y) % 6 == 0:
                c.px(x, y, 'G')
    c.rect(8, 32, 11, 38, 'K')
    c.rect(9, 31, 10, 31, 'K')
    c.rect(9, 34, 10, 36, 'y')
    c.rect(7, 50, 12, 59, 'K')
    c.rect(8, 49, 11, 49, 'K')
    c.rect(2, 58, 17, 59, 'G')
    c.px(4, 57, 'm')
    c.px(5, 58, 'M')
    return c.rows()


sprite('belltower', belltower(0), belltower(-1), belltower(0), belltower(1))


def hills():
    """The night background: sky, distant hills, the ground."""
    rnd = random.Random(11)
    img = [[(0, 0, 0, 255)] * BG_W for _ in range(BG_H)]
    bayer = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]
    sky = [(10, 9, 26), (16, 14, 38), (24, 20, 52), (34, 28, 66), (46, 36, 80), (60, 46, 92)]
    horizon = 92
    for y in range(BG_H):
        for x in range(BG_W):
            if y < horizon:
                t = y / horizon * (len(sky) - 1)
                i = int(t)
                f = t - i
                if i >= len(sky) - 1:
                    c = sky[-1]
                else:
                    c = sky[i + 1] if f * 16 > bayer[y % 4][x % 4] else sky[i]
                img[y][x] = c + (255,)
    # two rows of distant hills
    for layer, (base, amp, col, seed) in enumerate(((74, 10, (30, 28, 56), 1), (84, 6, (22, 22, 42), 2))):
        r = random.Random(seed)
        p1, p2 = r.uniform(0, 6), r.uniform(0, 6)
        for x in range(BG_W):
            h = base - amp * (0.6 * math.sin(x / 41 + p1) + 0.4 * math.sin(x / 17 + p2))
            for y in range(int(h), horizon):
                img[y][x] = col + (255,)
    # distant pine silhouettes on the back hill
    for _ in range(26):
        x0 = rnd.randrange(0, BG_W)
        hgt = rnd.randrange(5, 11)
        base = 86
        for k in range(hgt):
            half = (k * 2) // 5
            for dx in range(-half, half + 1):
                xx = x0 + dx
                yy = base - hgt + k
                if 0 <= xx < BG_W and 0 <= yy < BG_H:
                    img[yy][xx] = (18, 20, 36, 255)
    # the ground
    for y in range(horizon, BG_H):
        t = (y - horizon) / (BG_H - horizon)
        a = (36, 54, 44)
        b = (20, 28, 30)
        c = tuple(int(a[k] + (b[k] - a[k]) * t) for k in range(3))
        for x in range(BG_W):
            img[y][x] = c + (255,)
    for x in range(BG_W):                       # grass edge
        img[horizon][x] = (58, 92, 60, 255)
        if rnd.random() < 0.5:
            img[horizon - 1][x] = (44, 74, 50, 255)
        if rnd.random() < 0.15:
            img[horizon - 2][x] = (44, 74, 50, 255)
    for _ in range(420):                        # tufts and pebbles
        x, y = rnd.randrange(BG_W), rnd.randrange(horizon + 2, BG_H)
        t = (y - horizon) / (BG_H - horizon)
        if rnd.random() < 0.75:
            col = (62, 98, 62) if t < 0.5 else (46, 72, 50)
            img[y][x] = col + (255,)
            if y - 1 > horizon:
                img[y - 1][x] = col + (255,)
            if rnd.random() < 0.5 and x + 1 < BG_W:
                img[y][x + 1] = col + (255,)
        else:
            img[y][x] = (84, 86, 96, 255)
    return img


# ----------------------------------------------------------------------
def to_pixels(rows, outline):
    h, w = len(rows), len(rows[0])
    pad = 1 if outline else 0
    W, H = w + 2 * pad, h + 2 * pad
    pix = [[None] * W for _ in range(H)]
    for y, r in enumerate(rows):
        for x, ch in enumerate(r):
            pix[y + pad][x + pad] = PAL[ch]
    if outline:
        add = []
        for y in range(H):
            for x in range(W):
                if pix[y][x] is None:
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        xx, yy = x + dx, y + dy
                        if 0 <= xx < W and 0 <= yy < H and pix[yy][xx] and pix[yy][xx][3] >= 200 \
                                and pix[yy][xx] != PAL['K']:
                            add.append((x, y))
                            break
        for x, y in add:
            pix[y][x] = PAL['K']
    return pix


def build():
    atlas = [[(0, 0, 0, 0)] * ATLAS for _ in range(ATLAS)]
    bg = hills()
    for y in range(BG_H):
        atlas[y][:BG_W] = bg[y]
    placed = {}
    items = []
    for name, frames in SPRITES.items():
        pix = [to_pixels(f, name not in NO_OUTLINE) for f in frames]
        items.append((name, pix))
    # shelf packing: tallest first; right of the background, then below it
    items.sort(key=lambda it: -len(it[1][0]))
    regions = [[BG_W + 1, 0, ATLAS, BG_H], [0, BG_H + 1, ATLAS, ATLAS]]
    shelves = []   # [region, x, y, height]
    for name, frames in items:
        w, h = len(frames[0][0]), len(frames[0])
        spots = []
        for f in frames:
            spot = None
            for s in shelves:
                reg = s[0]
                if h <= s[3] and s[1] + w <= reg[2]:
                    spot = (s[1], s[2])
                    s[1] += w + 1
                    break
            if not spot:
                for reg in regions:
                    used = max([s[2] + s[3] + 1 for s in shelves if s[0] is reg] or [reg[1]])
                    if used + h <= reg[3] and reg[0] + w <= reg[2]:
                        shelves.append([reg, reg[0] + w + 1, used, h])
                        spot = (reg[0], used)
                        break
            if not spot:
                sys.exit("atlas full at " + name)
            x0, y0 = spot
            for y in range(h):
                for x in range(w):
                    if f[y][x]:
                        atlas[y0 + y][x0 + x] = f[y][x]
            spots.append(spot)
        placed[name] = (w, h, spots)
    return atlas, placed


def write_tga(path, pix):
    h, w = len(pix), len(pix[0])
    with open(path, 'wb') as fh:
        fh.write(struct.pack('<BBBHHBHHHHBB', 0, 0, 2, 0, 0, 0, 0, 0, w, h, 32, 8))
        for y in range(h - 1, -1, -1):           # bottom row first
            fh.write(b''.join(struct.pack('BBBB', p[2], p[1], p[0], p[3]) for p in pix[y]))


def write_lua(path, placed):
    out = ["-- Generated by tools/graveyard_art.py: where each graveyard sprite sits in",
           "-- Graveyard.tga (pixels, top-left origin). Do not edit by hand.",
           "HordeSenseFrame.GY_ART = {",
           "    size = %d," % ATLAS,
           "    bg = { 0, 0, %d, %d }," % (BG_W, BG_H),
           "    sprites = {"]
    for name in sorted(placed):
        w, h, spots = placed[name]
        fr = ", ".join("{ %d, %d }" % s for s in spots)
        out.append("        %s = { w = %d, h = %d, %s }," % (name, w, h, fr))
    out += ["    },", "}", ""]
    with open(path, 'w') as fh:
        fh.write("\n".join(out))


if __name__ == '__main__':
    atlas, placed = build()
    write_tga(os.path.join(ROOT, 'Graveyard.tga'), atlas)
    write_lua(os.path.join(ROOT, 'GraveyardArt.lua'), placed)
    try:
        from PIL import Image
        im = Image.new('RGBA', (ATLAS, ATLAS))
        im.putdata([p for row in atlas for p in row])
        os.makedirs(os.path.join(ROOT, 'tools', 'out'), exist_ok=True)
        im.resize((ATLAS * 2, ATLAS * 2), Image.NEAREST).save(os.path.join(ROOT, 'tools', 'out', 'atlas.png'))
    except ImportError:
        pass
    print("sprites:", len(placed))
