"""Writes the themes' textures (Winter*, Christmas*, Frozen*.tga) to MageKit/Media.

    python3 docs/media/magekit_themes.py

WinterSnow     256x64  snow along a top edge, 48 x 12 units, tiles sideways.
WinterSnowEnd   64x64  its left end, 12 x 12 units, lying over the rounded corner.
WinterWire     128x64  one swag of the light string, 24 x 12 units, tiles sideways.
WinterBulb      64x64  a bulb and its socket (white, tinted in game).
WinterGlow      64x64  a soft round glow (also the small falling flakes).
WinterFlake     64x64  a six-armed snowflake.
FrozenRim, FrozenRimEnd   like the snow, but a thin edge of ice.
FrozenIcicles  256x64  icicles under a bottom edge, 48 x 12 units, tiles sideways.
From the SVG files next to this script (needs Node + Playwright), 128x128:
ChristmasLogo, ChristmasSnowman, FrozenLogo, FrozenFrost (frost in the top right corner).
Units match Theme.lua: EDGE is where the box's top edge runs through the snow.
"""
import math, os, struct, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "MageKit", "Media")
PX = 64 / 12          # pixels per game unit
EDGE = 6.0            # units from the texture's top to the box's top edge
RADIUS = 7            # the box's rounded corner (Glass.RADIUS)
OVER = 1.5            # how far the end piece reaches past the box's side


def tga(name, w, h, pixel):
    data = bytearray()
    for y in range(h):
        for x in range(w):
            r, g, b, a = (max(0, min(255, round(v * 255))) for v in pixel(x + 0.5, y + 0.5))
            data += bytes((b, g, r, a))
    head = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, w, h, 32, 0x28)
    with open(os.path.join(OUT, name + ".tga"), "wb") as f:
        f.write(head + data)


def aa(d):            # signed distance in px, negative inside -> coverage
    return max(0.0, min(1.0, 0.5 - d))


def wave(t, *parts):  # sum of (turns, size, phase); every part starts at 0 at t = 0
    return sum(s * (math.sin(2 * math.pi * (n * t + p)) - math.sin(2 * math.pi * p)) for n, s, p in parts)


# Snow profile in units above (top) and below (bottom) the box's edge, t = 0..1 along the tile.
TOP0, LOW0 = 3.3, 1.3


def snow_top(t):
    return TOP0 + wave(t, (1, .55, .1), (2, .45, .6), (3, .25, .2))


def snow_low(t):
    return max(.5, min(2.9, LOW0 + wave(t, (2, .5, .35), (3, .65, .8), (5, .3, .1))))


def snow_color(y, top, low):   # y in units from the edge, up is positive
    k = max(0.0, min(1.0, (top - y) / (top + low)))
    k = k * k
    return 1 - .20 * k, 1 - .10 * k, 1 - .01 * k


def snow(x, y, tops=snow_top, lows=snow_low):
    t, up = x / 256, EDGE - y / PX
    top, low = tops(t), lows(t)
    a = min(aa((up - top) * PX), aa((-low - up) * PX))
    return (*snow_color(up, top, low), a * .97)


def snow_end(x, y, top0=TOP0, low0=LOW0):
    # u = units from the box's left side. The box's edge falls away along the corner.
    u, up = x / PX - OVER, EDGE - y / PX
    c = min(max(u, 0), RADIUS)
    fall = RADIUS - math.sqrt(max(0.0, RADIUS ** 2 - (RADIUS - c) ** 2))
    k = max(0.0, min(1.0, (u + OVER) / 5))
    thick = math.sqrt(1 - (1 - k) ** 2)
    top = top0 * thick - min(fall, 3.2) * (1 - k * .35)
    low = low0 * thick + min(fall, 3.2)
    a = min(aa((up - top) * PX), aa((-low - up) * PX), aa((-OVER - u) * PX + 1))
    return (*snow_color(up, top, low), a * .97)


WIRE_TOP, SAG = 1.0, 3.0


def wire(x, y):
    t = x / 128
    line = WIRE_TOP + SAG * 4 * t * (1 - t)
    slope = SAG * 4 * (1 - 2 * t) / 24
    d = abs(y / PX - line) / math.hypot(1, slope) * PX
    return .10, .22, .15, aa(d - 1.9) * .95


def bulb(x, y):
    # socket: a small dark cap at the top; under it a drop shape
    sx, sy = abs(x - 32), y
    socket = aa(max(sx - 7, 4 - sy, sy - 18))
    t = max(0.0, min(1.0, (y - 14) / 46))
    half = 17 * math.sin(math.pi * min(1, t ** .62)) ** .75 if 0 < t < 1 else 0
    glass = aa(sx - half) if 0 < t < 1 else 0
    light = .78 + .22 * max(0, 1 - math.hypot(x - 26, y - 32) / 16)
    if socket > 0 and y < 18:
        return .22, .22, .22, socket
    return light, light, light, glass


def glow(x, y):
    d = math.hypot(x - 32, y - 32) / 31
    return 1, 1, 1, max(0.0, 1 - d) ** 1.8


def flake(x, y):
    x, y = x - 32, y - 32
    best = 99.0
    for i in range(6):
        c, s = math.cos(i * math.pi / 3 + math.pi / 6), math.sin(i * math.pi / 3 + math.pi / 6)
        a, b = x * c + y * s, abs(-x * s + y * c)          # along and across this arm
        best = min(best, math.hypot(max(0, -a, a - 27), b) - 2.2)
        for at, ln in ((11, 8), (19, 6)):                   # two pairs of twigs
            p = max(0, min(ln, (a - at) * .5 + b * .866))
            best = min(best, math.hypot(a - at - p * .5, b - p * .866) - 1.8)
    return 1, 1, 1, aa(best)


RIM_TOP, RIM_LOW = 1.0, 1.0


def rim_top(t):
    return RIM_TOP + wave(t, (4, .15, .2), (7, .15, .6))


def rim_low(t):       # small teeth of ice, all ending back at RIM_LOW
    return RIM_LOW + 1.1 * abs(math.sin(math.pi * 6 * t)) ** 3 * (.6 + .4 * math.sin(2 * math.pi * 2 * t))


# Icicles: (middle, width, length) in units along the 48-unit tile.
ICICLES = [(2, 2.6, 5), (5, 2, 2.6), (8, 2.8, 8.5), (11, 2, 4), (15, 2.4, 3), (18, 2.8, 6.5), (20.6, 2, 3.4),
           (25, 2.8, 10), (28, 2.2, 4.6), (31, 2, 2.4), (34.6, 2.6, 7.4), (37.4, 2, 3.6), (41.4, 2.6, 5.4), (45, 2.4, 3.2)]


def icicles(x, y):
    u, v = x / PX, y / PX
    best, cover = None, 0.0
    for mid, wide, long in ICICLES:
        if v < long:
            half = wide / 2 * (1 - v / long) ** .8
            a = aa((abs(u - mid) - half) * PX)
            if a > cover:
                best, cover = ((u - mid) / max(half, .1), v / long), a
    if not best:
        return .8, .93, 1, 0
    side, down = best
    shine = .80 + .20 * max(0, 1 - abs(side + .35) * 1.6)
    return shine * .95, min(1, shine * 1.05), 1, cover * (.95 - .35 * down)


def svg(name, file):   # draws an SVG to a 128x128 texture
    from PIL import Image
    svg = os.path.join(HERE, file)
    png = os.path.join(tempfile.mkdtemp(), "logo.png")
    js = """const {chromium}=require('playwright'),fs=require('fs');(async()=>{const b=await chromium.launch();
      const p=await b.newPage({viewport:{width:512,height:512}});
      await p.setContent('<style>body{margin:0}svg{width:512px;height:512px;display:block}</style>'+fs.readFileSync(process.argv[1],'utf8'));
      await p.screenshot({path:process.argv[2],omitBackground:true});await b.close()})()"""
    subprocess.run(["node", "-e", js, svg, png], check=True)
    px = Image.open(png).convert("RGBA").resize((128, 128), Image.LANCZOS).load()
    tga(name, 128, 128, lambda x, y: [v / 255 for v in px[int(x), int(y)]])


tga("WinterSnow", 256, 64, snow)
tga("WinterSnowEnd", 64, 64, snow_end)
tga("WinterWire", 128, 64, wire)
tga("WinterBulb", 64, 64, bulb)
tga("WinterGlow", 64, 64, glow)
tga("WinterFlake", 64, 64, flake)
tga("FrozenRim", 256, 64, lambda x, y: snow(x, y, rim_top, rim_low))
tga("FrozenRimEnd", 64, 64, lambda x, y: snow_end(x, y, RIM_TOP, RIM_LOW))
tga("FrozenIcicles", 256, 64, icicles)
svg("ChristmasLogo", "magekit_christmas_logo.svg")
svg("ChristmasSnowman", "magekit_christmas_snowman.svg")
svg("FrozenLogo", "magekit_frozen_logo.svg")
svg("FrozenFrost", "magekit_frozen_frost.svg")
print("written to", os.path.abspath(OUT))
