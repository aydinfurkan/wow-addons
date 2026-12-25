"""Writes the themes' textures (Winter*, Christmas*.tga) to MageKit/Media.

    python3 docs/media/magekit_themes.py

WinterSnow     256x64  snow along a top edge, 48 x 12 units, tiles sideways.
WinterSnowEnd   64x64  its left end, 12 x 12 units, lying over the rounded corner.
WinterWire     128x64  one swag of the light string, 24 x 12 units, tiles sideways.
WinterBulb      64x64  a bulb and its socket (white, tinted in game).
WinterGlow      64x64  a soft round glow (also the small falling flakes).
WinterFlake     64x64  a six-armed snowflake.
WinterAurora   128x64  a soft curtain of light (white, tinted in game).
NightDark, NightMoon (64x64), NightEyes (128x64): all lights off.
From the SVG files next to this script (needs Node + Playwright), 128x128:
ChristmasLogo, Snowman* (his parts and the bits of his tricks: Figure.lua moves them).
Units match Theme.lua: EDGE is where the box's top edge runs through the snow.
"""
import math, os, struct, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor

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


def snow(x, y):
    t, up = x / 256, EDGE - y / PX
    top, low = snow_top(t), snow_low(t)
    a = min(aa((up - top) * PX), aa((-low - up) * PX))
    return (*snow_color(up, top, low), a * .97)


def snow_end(x, y):
    # u = units from the box's left side. The box's edge falls away along the corner.
    u, up = x / PX - OVER, EDGE - y / PX
    c = min(max(u, 0), RADIUS)
    fall = RADIUS - math.sqrt(max(0.0, RADIUS ** 2 - (RADIUS - c) ** 2))
    k = max(0.0, min(1.0, (u + OVER) / 5))
    thick = math.sqrt(1 - (1 - k) ** 2)
    top = TOP0 * thick - min(fall, 3.2) * (1 - k * .35)
    low = LOW0 * thick + min(fall, 3.2)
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


def aurora(x, y):     # a curtain of light: rays, bright at the foot, gone at the sides
    u, v = x / 128, y / 64
    side = math.sin(math.pi * u) ** 1.5
    foot = .80 + .08 * math.sin(u * 9)
    high = max(0, 1 - (foot - v) / foot) ** 1.4 if v < foot else max(0, 1 - (v - foot) / (1 - foot)) ** 2
    rays = .72 + .16 * math.sin(u * 41) + .12 * math.sin(u * 67 + 1)
    return 1, 1, 1, side * high * rays


def dark(x, y):       # night over the box, soft at the rim
    edge = min(1, min(x, 64 - x) / 1.2) * min(1, min(y, 64 - y) / 4)
    return .01, .015, .05, edge


def moon(x, y):       # a crescent with a soft shine
    d = math.hypot(x - 32, y - 32)
    a = min(aa(d - 21), aa(18.5 - math.hypot(x - 42, y - 26)))
    shine = .30 * max(0, 1 - d / 31) ** 1.2
    k = a + shine * (1 - a)
    return 1, .95, .78, k


def eyes(x, y):       # two slanted glowing eyes
    a = glow_ = 0
    for side in (-1, 1):
        u, v = (x - 64) * side - 26, y - 32          # outward and down from this eye's middle
        v = v + u * .30                               # the outer corner is higher
        r = math.hypot(u / 17, v / 9)
        a = max(a, aa((r - 1) * 9))
        if math.hypot(u / 3.2, v / 9) < 1:            # the slit
            a = min(a, .25)
        glow_ = max(glow_, .55 * max(0, 1 - math.hypot(u / 30, v / 24)) ** 1.6)
    k = a + glow_ * (1 - a)
    return 1, .80 - .25 * (1 - a), .12, k


def svg(name, file, part=None, box=""):
    """Draws an SVG to a 128x128 texture; with `part` only that class, `box` = which part of the picture (all of it)."""
    from PIL import Image
    svg = os.path.join(HERE, file)
    png = os.path.join(tempfile.mkdtemp(), "logo.png")
    js = """const {chromium}=require('playwright'),fs=require('fs');(async()=>{const b=await chromium.launch();
      const p=await b.newPage({viewport:{width:512,height:512}});
      await p.setContent('<style>body{margin:0}svg{width:512px;height:512px;display:block}'+process.argv[3]+'</style>'+fs.readFileSync(process.argv[1],'utf8').replace(/viewBox="[^"]*"/,m=>process.argv[4]?`viewBox="${process.argv[4]}"`:m));
      await p.screenshot({path:process.argv[2],omitBackground:true});await b.close()})()"""
    css = f".part{{display:none}}.{part}{{display:inline}}" if part else ""
    subprocess.run(["node", "-e", js, svg, png, css, box], check=True)
    px = Image.open(png).convert("RGBA").resize((128, 128), Image.LANCZOS).load()
    tga(name, 128, 128, lambda x, y: [v / 255 for v in px[int(x), int(y)]])


tga("WinterSnow", 256, 64, snow)
tga("WinterSnowEnd", 64, 64, snow_end)
tga("WinterWire", 128, 64, wire)
tga("WinterBulb", 64, 64, bulb)
tga("WinterGlow", 64, 64, glow)
tga("WinterFlake", 64, 64, flake)
tga("WinterAurora", 128, 64, aurora)
tga("NightDark", 64, 64, dark)
tga("NightMoon", 64, 64, moon)
tga("NightEyes", 128, 64, eyes)
svg("ChristmasLogo", "magekit_christmas_logo.svg")
SNOWMAN = "magekit_christmas_snowman.svg"
HEAD, SMALL = "36 22 56 56", "30 30 68 68"
# Arm, head and hat turn around the middle of their box: the shoulder, the head's middle, the hat's (see Themes.lua).
PIECES = {"Body": None, "Scarf": None, "Pile": None, "Arm": "54 40 68 68", "Hat": "29 -16 72 72",
          "Head": HEAD, "Face": HEAD, "FaceSleep": HEAD, "FaceDizzy": HEAD, "FaceScared": HEAD,
          "Star": SMALL, "Zzz": SMALL, "Ball": SMALL, "BallGold": SMALL, "SplatGold": "10 12 108 108", **{"Splat" + n: "10 14 108 108" for n in ("", "2", "3", "4", "5", "6")}}
with ThreadPoolExecutor(4) as pool:   # each piece starts its own browser
    list(pool.map(lambda p: svg("Snowman" + p[0], SNOWMAN, p[0].lower(), p[1] or ""), PIECES.items()))
print("written to", os.path.abspath(OUT))
