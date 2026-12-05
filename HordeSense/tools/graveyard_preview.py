"""Render a still mock-up of the graveyard window at a few levels, from the
same sprites (Graveyard.tga) and level list (Graveyard.lua) the addon uses.

    python3 tools/graveyard_preview.py      -> tools/out/preview-L<level>.png
"""
import math
import os
import random
import re

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, 'tools', 'out')
PX, SW, SH, HEAD, EDGE = 2, 320, 200, 60, 6


def load_atlas():
    raw = open(os.path.join(ROOT, 'Graveyard.tga'), 'rb').read()
    w, h = raw[12] | raw[13] << 8, raw[14] | raw[15] << 8
    im = Image.frombytes('RGBA', (w, h), raw[18:18 + w * h * 4], 'raw', 'BGRA')
    im = im.transpose(Image.FLIP_TOP_BOTTOM)
    art = open(os.path.join(ROOT, 'GraveyardArt.lua')).read()
    sprites = {}
    for m in re.finditer(r'(\w+) = \{ w = (\d+), h = (\d+), (.*?) \},\n', art):
        frames = [tuple(map(int, f)) for f in re.findall(r'\{ (\d+), (\d+) \}', m.group(4))]
        sprites[m.group(1)] = (int(m.group(2)), int(m.group(3)), frames)
    return im, sprites


def unlocks():
    src = open(os.path.join(ROOT, 'Graveyard.lua')).read()
    block = src[src.index('local UNLOCKS = {'):src.index('GY.UNLOCKS')]
    return [(k, int(x), int(y), layer, name) for k, x, y, layer, name in
            re.findall(r'\{ "(\w+)",\s+(-?\d+), (-?\d+),\s+"(\w+)",\s+"([^"]*)" \}', block)]


def eras():
    src = open(os.path.join(ROOT, 'Graveyard.lua')).read()
    block = src[src.index('local ERAS = {'):src.index('GY.ERAS')]
    out = {}
    for m in re.finditer(r'\[(\d+)\] = \{ mood = \{ ([\d.]+), ([\d.]+), ([\d.]+) \},(.*?)\},\n(?=    \[|\})', block, re.S):
        items = [(k, int(x), int(y), layer, rest) for k, x, y, layer, rest in
                 re.findall(r'\{ "(\w+)", (-?\d+), (-?\d+), "(\w+)"([^}]*)\}', m.group(5))]
        out[int(m.group(1))] = (tuple(float(m.group(i)) for i in (2, 3, 4)), items)
    return out


ATLAS, SPR = load_atlas()
UN = unlocks()
for _l in range(10, 100, 10):   # as Graveyard.lua: decorations of the 10s come a level early
    UN[_l - 2] = [UN[_l - 2], UN[_l - 1]]
    UN[_l - 1] = ('era', 160, 60, 'none', 'New era')
UN = [u if isinstance(u, list) else [u] for u in UN]
ERAS = eras()
assert len(ERAS) == 10, sorted(ERAS)
assert len(UN) == 100, len(UN)


def crop(name, frame=0, scale=PX):
    w, h, fr = SPR[name]
    x, y = fr[frame % len(fr)]
    return ATLAS.crop((x, y, x + w, y + h)).resize((w * scale, h * scale), Image.NEAREST)


def tinted(s, rgb):
    r, g, b, a = s.split()
    return Image.merge('RGBA', (r.point(lambda v: int(v * rgb[0])), g.point(lambda v: int(v * rgb[1])),
                                b.point(lambda v: int(v * rgb[2])), a))


MATERIAL = [(0.86, 0.76, 0.62), (1, 1, 1), (1, 1, 1), (0.9, 0.95, 1), (0.9, 0.95, 1), (1, 0.88, 0.66),
            (1, 0.88, 0.66), (0.52, 0.48, 0.68), (0.52, 0.48, 0.68), (1, 0.94, 0.8), (1, 0.94, 0.8)]


def put(img, name, x, y, ox=0, oy=0, frame=0, alpha=1.0, scale=PX, tint=None):
    """bottom centre at art pixel (x, y) of the scene."""
    s = crop(name, frame, scale=scale)
    if tint:
        s = tinted(s, tint)
    if alpha < 1:
        a = s.getchannel('A').point(lambda v: int(v * alpha))
        s.putalpha(a)
    img.alpha_composite(s, (ox + int(x * PX - s.width / 2), oy + int(y * PX - s.height)))


def font(size):
    for f in ('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',):
        if os.path.exists(f):
            return ImageFont.truetype(f, size)
    return ImageFont.load_default()


def text(d, xy, s, size, fill, anchor='la'):
    f = font(size)
    x, y = xy
    for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1), (1, 1)):
        d.text((x + dx, y + dy), s, font=f, fill=(0, 0, 0, 255), anchor=anchor)
    d.text((x, y), s, font=f, fill=fill, anchor=anchor)


CLASS = {'WARRIOR': (199, 156, 110), 'ROGUE': (255, 244, 104), 'HUNTER': (170, 211, 114),
         'SHAMAN': (0, 112, 222), 'MAGE': (63, 199, 235), 'WARLOCK': (135, 136, 238),
         'PRIEST': (255, 255, 255), 'DRUID': (255, 124, 10)}
GRAVES = [("Gorzak", 2, 9, 'ROGUE'), ("Urkbash", 41, 3, 'WARRIOR'), ("Mogra", 19, 2, 'SHAMAN'),
          ("Tazzik", 8, 4, 'MAGE'), ("Vexa", 3, 1, 'WARLOCK'), ("Grubnak", 1, 0, 'HUNTER'),
          ("Lokar", 6, 7, 'DRUID'), ("Shadowfang", 12, 1, 'ROGUE'), ("Drezz", 2, 2, 'PRIEST'),
          ("Nashka", 1, 1, 'MAGE'), ("Brog", 4, 0, 'WARRIOR'), ("Ziggi", 1, 0, 'SHAMAN')]


def tier(f):
    return 'g_crypt' if f >= 30 else 'g_obelisk' if f >= 15 else 'g_head' if f >= 6 else 'g_small' if f >= 3 else 'g_cross'


def render(level, graves, kills, assists, deaths, gate=0, page=False):
    n_graves = len(graves)
    W, H = SW * PX + EDGE * 2, SH * PX + HEAD + EDGE * 2
    img = Image.new('RGBA', (W, H), (13, 10, 20, 255))
    d = ImageDraw.Draw(img)
    for i, c in enumerate(((13, 10, 20), (107, 92, 133), (41, 33, 56), (26, 20, 36))):
        d.rectangle((i * PX, i * PX, W - 1 - i * PX, H - 1 - i * PX), fill=c + (255,))
    ox, oy = EDGE, HEAD + EDGE
    scene = Image.new('RGBA', (SW * PX, SH * PX))
    scene.alpha_composite(ATLAS.crop((0, 0, SW, SH)).resize((SW * PX, SH * PX), Image.NEAREST))
    glow = crop('glow', scale=PX * 2)
    glow.putalpha(glow.getchannel('A').point(lambda v: int(v * 0.65)))
    scene.alpha_composite(glow, (262 * PX - glow.width // 2, 21 * PX - glow.height // 2))
    step = level % 10
    phase = 0 if step == 0 else 4 - int((step - 1) / 2.25)
    put(scene, 'bloodmoon' if level >= 100 else 'moon', 262, 32, frame=0 if level >= 100 else phase)
    for x, y in ((20, 12), (64, 30), (104, 8), (142, 26), (186, 36), (214, 8), (300, 30), (236, 52)):
        put(scene, 'star', x, y)
    got = [u for lst in UN[:level] for u in lst]
    mat = MATERIAL[min(level, 100) // 10]
    order = {'sky': 0, 'far': 1, 'mid': 2, 'fx': 4, 'side': 5, 'front': 5}

    def draw_layer(layers):
        for i, (k, x, y, layer, _) in enumerate(got):
            if layer not in layers or k == 'bloodmoon':
                continue
            if k == 'fireflies':
                for j in range(5):
                    put(scene, 'firefly', 20 + ((i + 1) * 37 + (j + 1) * 61) % 280, 110 + ((i + 1) * 13 + (j + 1) * 29) % 80)
            elif k == 'fog':
                for j in range(5):
                    put(scene, 'fog', j * 96 + 48 - 20, 100 if i == 40 else 108, alpha=0.9)
            elif k == 'shooting':
                put(scene, 'shooting', 110, 22)
            else:
                put(scene, k, x, y, frame=gate if k == 'gate' else 0, alpha=0.75 if k == 'ghost' else 1)

    def draw_eras(layer):
        for l in sorted(ERAS):
            if l > level:
                continue
            for k, x, y, ly, rest in ERAS[l][1]:
                if ly != layer:
                    continue
                if ly == 'sky' and l != max(e for e in ERAS if e <= level):
                    continue
                if k == 'bolt':
                    if l == max(e for e in ERAS if e <= level):
                        put(scene, k, 200, y)
                    continue
                sc = PX * 2 if 'scale = 2' in rest else PX
                put(scene, k, x, y, alpha={'aurora': 0.8}.get(k, 1), scale=sc,
                    tint=(1, 0.35, 0.3) if 'red' in rest else None)

    draw_layer({'sky'})
    draw_eras('sky')
    draw_layer({'far'})
    draw_eras('far')
    era = max([l for l in ERAS if l <= level], default=0)
    if era:
        mood = ERAS[era][0]
        top = scene.crop((0, 0, SW * PX, 98 * PX))
        r, g, b, a = top.split()
        r = r.point(lambda v: int(v * mood[0]))
        g = g.point(lambda v: int(v * mood[1]))
        b = b.point(lambda v: int(v * mood[2]))
        scene.paste(Image.merge('RGBA', (r, g, b, a)), (0, 0))
    draw_layer({'mid'})
    draw_eras('mid')
    if kills + assists >= 10000:
        put(scene, 'throne', 118, 98, frame=min(5, (kills + assists - 10000) // 1000))
    # the field: big graves in front, then half-size, tiny, and dots
    gd = ImageDraw.Draw(scene)
    lst = sorted(graves, key=lambda g: -(g[1] + g[2] + g[3]))
    idx = 0
    big_slots = (136, 184, 88, 232, 40, 280)
    # dots first (back), then tiny, medium, big
    order_big = lst[:6]
    med = lst[6:6 + 25]
    small = lst[31:31 + 84]
    dots = lst[115:]
    di = 0
    for r, (y, sp) in enumerate(((117, 3), (115, 3), (113, 2.6), (111, 2.4), (109, 2.2), (107, 2),
                                 (105, 2), (103, 1.8), (101, 1.6), (99, 1.5))):
        count = int((292 - 28) / sp)
        size = PX if r < 4 else (1.5 if r < 7 else 1)
        x0 = 160 - (count - 1) * sp / 2
        dim = 0.55 + 0.45 * (1 - (r + 1) / 10)
        for k in range(count):
            if di >= len(dots):
                break
            c = CLASS[dots[di][4]]
            cx, cy = (x0 + k * sp) * PX, (y + (k % 2) * 0.5) * PX
            gd.rectangle((cx - size / 2, cy - size / 2, cx + size / 2 - 0.01, cy + size / 2 - 0.01),
                         fill=tuple(int(v * dim) for v in c) + (255,))
            di += 1
    si = 0
    for (y, count, sp) in ((135, 26, 10), (128, 28, 9), (122, 30, 8.5)):
        x0 = 160 - (count - 1) * sp / 2
        for k in range(count):
            if si >= len(small):
                break
            g = small[si]
            f = g[1] + g[2] + g[3]
            put(scene, 'm_head' if f >= 6 else 'm_stone' if f >= 3 else 'm_cross', round(x0 + k * sp), y, tint=mat)
            si += 1
    mi = 0
    for (y, count, sp) in ((160, 12, 22), (147, 13, 20)):
        x0 = 160 - (count - 1) * sp / 2
        for k in range(count):
            if mi >= len(med):
                break
            g = med[mi]
            s1 = tinted(crop(tier(g[1] + g[2] + g[3]), scale=1), mat)
            cx = int((x0 + k * sp) * PX)
            scene.alpha_composite(s1, (cx - s1.width // 2, y * PX - s1.height))
            if 'cl_' + g[4] in SPR:
                em = crop('cl_' + g[4], scale=1)
                scene.alpha_composite(em, (cx + s1.width // 2 - 2, y * PX - em.height))
            mi += 1
    rest = len(lst) - 6 - len(med) - len(small) - di
    if rest > 0:
        pass
    draw_layer({'fx'})
    draw_layer({'side', 'front'})
    for i, g in enumerate(order_big):
        name, k, a, dd, cls = g
        cx = big_slots[i] * PX
        bottom = 188 * PX
        mound = crop('mound')
        scene.alpha_composite(mound, (cx - mound.width // 2, bottom - 26 - mound.height))
        s = tinted(crop(tier(k + a + dd)), mat)
        scene.alpha_composite(s, (cx - s.width // 2, bottom - 30 - s.height))
        if 'cl_' + cls in SPR:
            em = crop('cl_' + cls)
            scene.alpha_composite(em, (cx + s.width // 2 - 2 * PX, bottom - 30 - em.height))
        if dd > k + a:
            gh = crop('nemesis')
            scene.alpha_composite(gh, (cx + 10 - gh.width // 2, bottom - 30 - s.height + 4 - gh.height))
        text(gd, (cx, bottom - 14), name, 11, CLASS[cls] + (255,), 'ms')
        f = font(11)
        sa, sb = str(k + a), str(dd)
        wa, ws, wb = gd.textlength(sa, font=f), gd.textlength('/', font=f), gd.textlength(sb, font=f)
        x0 = cx - (wa + ws + wb) / 2
        text(gd, (x0, bottom - 2), sa, 11, (85, 255, 85, 255), 'ls')
        text(gd, (x0 + wa, bottom - 2), '/', 11, (230, 230, 230, 255), 'ls')
        text(gd, (x0 + wa + ws, bottom - 2), sb, 11, (255, 85, 85, 255), 'ls')
    if n_graves == 0:
        text(gd, (SW, 140 * PX), "No graves yet.", 13, (190, 190, 215, 255), 'mm')
    if page:
        pd = ImageDraw.Draw(scene)
        x0, y0, x1, y1 = 14, 86 * PX, SW * PX - 14, SH * PX - 8
        pd.rectangle((x0 - 2, y0 - 2, x1 + 2, y1 + 2), fill=(107, 92, 133, 255))
        pd.rectangle((x0, y0, x1, y1), fill=(10, 8, 18, 240))

        def btn(x, y, w, h, label, on=False):
            pd.rectangle((x, y, x + w - 1, y + h - 1), fill=(13, 10, 20, 255))
            pd.rectangle((x + 2, y + 2, x + w - 3, y + h - 3), fill=(158, 115, 31, 255) if on else (64, 51, 87, 255))
            text(pd, (x + w / 2, y + h / 2), label, 10, (235, 235, 235, 255), 'mm')
        btn(x0 + 8, y0 + 4, 70, 16, "Kills", True)
        btn(x0 + 82, y0 + 4, 70, 16, "Killed by")
        btn(x1 - 58, y0 + 4, 50, 16, "Back")
        for c, h in ((4, "Kills"), (5, "Assists"), (6, "Deaths")):
            hx = (0, 46, 230, 360, 430, 500)[c - 1]
            text(pd, (x0 + 10 + hx + 50, y0 + 20), h, 9, (153, 153, 178, 255), 'ra')
        lst = sorted(graves, key=lambda g: -(g[1] + g[2]))
        for i, g in enumerate(lst[:10]):
            ry = y0 + 28 + i * 17
            if i % 2:
                pd.rectangle((x0 + 10, ry, x1 - 10, ry + 16), fill=(24, 22, 32, 255))
            cy2 = ry + 8
            text(pd, (x0 + 10 + 22, cy2), str(i + 1), 10, (136, 136, 153, 255), 'rm')
            ic = crop('m_head')
            scene.alpha_composite(ic, (x0 + 10 + 28 - ic.width // 2 + 4, cy2 - ic.height // 2))
            text(pd, (x0 + 10 + 46, cy2), g[0], 10, CLASS[g[4]] + (255,), 'lm')
            text(pd, (x0 + 10 + 230, cy2), "60 " + g[4].title(), 10, (170, 170, 170, 255), 'lm')
            for hx, v, col in ((360, g[1] + g[2], (85, 255, 85)), (430, g[2], (153, 221, 153)), (500, g[3], (255, 85, 85))):
                text(pd, (x0 + 10 + hx + 50, cy2), str(v), 10, col + (255,), 'rm')
        pages = max(1, (len(lst) + 9) // 10)
        cx, by2 = SW, y1 - 14
        text(pd, (cx, by2), "1/%d" % pages, 10, (191, 184, 217, 255), 'mm')
        btn(cx + 22, by2 - 8, 22, 16, ">")
    img.alpha_composite(scene, (ox, oy))
    # header: level badge, kills / assists / deaths, Visit
    d = ImageDraw.Draw(img)
    bx, by = EDGE + 8, EDGE + 4
    d.rectangle((bx, by, bx + 41, by + 41), fill=(242, 191, 51, 255) if level >= 70 else (199, 204, 219, 255) if level >= 30 else (184, 115, 56, 255))
    d.rectangle((bx + 2, by + 2, bx + 39, by + 39), fill=(82, 51, 13, 255))
    text(d, (bx + 21, by + 21), str(level), 20, (255, 220, 90, 255), 'mm')
    cy = by + 21
    for i, (sprite, num, col) in enumerate((('skulls', kills, (102, 255, 102)), ('nemesis', deaths, (255, 90, 90)),
                                             ('hand', assists, (166, 230, 166)))):
        x = bx + 42 + 18 + i * 104 + 6
        w, h, _ = SPR[sprite]
        sc = min(3, 28 / h)
        ic = crop(sprite, scale=1).resize((int(w * sc), int(h * sc)), Image.NEAREST)
        img.alpha_composite(ic, (int(x), int(cy - ic.height / 2)))
        text(d, (x + ic.width + 8, cy), str(num), 18, col + (255,), 'lm')
    text(d, (bx + 42 + 18 + 3 * 104 + 10 - 8, cy), "%.1f" % ((kills + assists) / max(1, deaths)), 18,
         (255, 220, 90, 255), 'lm')
    vx = W - EDGE - 32
    d.rectangle((vx - 70, EDGE + 16, vx - 1, EDGE + 37), fill=(13, 10, 20, 255))
    d.rectangle((vx - 68, EDGE + 18, vx - 3, EDGE + 35), fill=(64, 51, 87, 255))
    text(d, (vx - 35, EDGE + 27), "Visit", 10, (235, 235, 235, 255), 'mm')
    d.rectangle((W - EDGE - 26, EDGE + 6, W - EDGE - 6, EDGE + 26), fill=(120, 20, 20, 255))
    text(d, (W - EDGE - 16, EDGE + 16), "x", 12, (255, 220, 200, 255), 'mm')
    return img


SYL1 = "Gor Zul Urk Mog Krag Taz Vex Grub Lok Drez Nash Brog Zig Tor Hras Mir Gul Ash Rok Tau Siz Kez Dron Zal Mor Jin Ug Nar".split()
SYL2 = "zak bash ra gg zik a nak ar ka o vak ul rok gi mul esh dor ix ga tha rim uz".split()
CLS = list(CLASS)


def fake(level):
    rnd = random.Random(level)
    total = level * level
    n = max(3, min(1200, total // 8))
    out, names = [], set()
    while len(out) < n:
        nm = rnd.choice(SYL1) + rnd.choice(SYL2) + (rnd.choice(SYL2) if len(out) > 300 else '')
        if nm in names:
            continue
        names.add(nm)
        i = len(out)
        k = rnd.randrange(4) + (12 + rnd.randrange(30) if i < 6 else 0) + (rnd.randrange(6) if i < 30 else 0)
        out.append((nm, k, rnd.randrange(3), rnd.randrange(3) + (rnd.randrange(8) if i < 6 else 0), rnd.choice(CLS)))
    out[1] = (out[1][0], 1, 1, 40, out[1][4])
    return out, total


if __name__ == '__main__':
    import random as _r
    os.makedirs(OUT, exist_ok=True)
    for level in (2, 10, 20, 25, 30, 40, 50, 60, 70, 80, 90, 100):
        graves, total = fake(level)
        assists = total // 5
        render(level, graves, total - assists, assists, sum(g[3] for g in graves)).save(
            os.path.join(OUT, 'preview-L%d.png' % level))
    graves, total = fake(50)
    assists = total // 5
    deaths = sum(g[3] for g in graves)
    render(50, graves, total - assists, assists, deaths, gate=2).save(os.path.join(OUT, 'preview-gate-open.png'))
    render(50, graves, total - assists, assists, deaths, page=True).save(os.path.join(OUT, 'preview-list.png'))
    print("ok")
