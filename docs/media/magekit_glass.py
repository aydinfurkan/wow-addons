"""Writes MageKit's Glass textures (white + alpha, tinted in game) to MageKit/Media.

    python3 docs/media/magekit_glass.py

Corner      64x64  top-left quarter of a rounded box (filled, anti-aliased).
IconMask    64x64  rounded square used to round the spell icons.
GlowCorner  64x64  top-left corner of the soft shadow/glow around the box.
GlowEdge    64x64  top edge of that glow (fades along y only).
Ring        64x64  top-left quarter of the rounded outline, OUTLINE units thick.
Circle     256x256 a soft thin ring with a faint haze on both sides (Range half ring).
CircleLine 256x256 the same ring without the haze (Show glow off).
Dot         64x64  a filled circle (on / off switch track ends and knob).
Glow sizes match QuickBuff.lua: RADIUS units of rounding inside, GLOW units of fade outside.
"""
import math, os, struct, sys

RADIUS, GLOW, OUTLINE = 7, 10, 1.5   # keep in sync with Glass.lua
N = 64
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "MageKit", "Media")


def tga(name, alpha, n=None):
    n = n or N
    data = bytearray()
    for y in range(n):
        for x in range(n):
            a = max(0, min(255, round(alpha(x + 0.5, y + 0.5) * 255)))
            data += bytes((255, 255, 255, a))
    # 32-bit uncompressed, origin top-left (descriptor bit 5) with 8 alpha bits.
    head = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, n, n, 32, 0x28)
    with open(os.path.join(OUT, name + ".tga"), "wb") as f:
        f.write(head + data)


def aa(d):  # signed distance (px, negative inside) -> coverage
    return max(0.0, min(1.0, 0.5 - d))


def corner(x, y):
    return aa(math.hypot(N - x, N - y) - N)


def icon_mask(x, y, r=10):
    cx = min(max(x, r), N - r)
    cy = min(max(y, r), N - r)
    return aa(math.hypot(x - cx, y - cy) - r)


S = N / (RADIUS + GLOW)       # pixels per game unit in the glow pieces


def fade(d):                  # d = units outside the box edge
    if d <= 0:
        return 1.0
    t = max(0.0, 1 - d / GLOW)
    return t * t


def glow_corner(x, y):
    c = GLOW + RADIUS
    return fade(math.hypot(c - x / S, c - y / S) - RADIUS)


def glow_edge(x, y):
    return fade(GLOW - y / S)


def ring(x, y):
    d = math.hypot(N - x, N - y)
    t = OUTLINE * N / RADIUS
    return min(aa(d - N), aa((N - t) - d))


def circle(x, y, n=256, glow=True):
    # A soft line: no hard core, a gentle falloff, then a faint wide haze.
    d = abs(math.hypot(x - n / 2, y - n / 2) - n * 0.40)  # px from the ring's middle line
    line = math.exp(-(d / 3.2) ** 2) * 0.70
    haze = math.exp(-(d / 14) ** 2) * 0.22 if glow else 0.0
    # The ends of the half ring (near the middle row) fade out instead of being cut off.
    t = max(0.0, min(1.0, abs(y - n / 2) / (n * 0.16)))
    ends = t * t * (3 - 2 * t)
    return min(1.0, line + haze) * ends


os.makedirs(OUT, exist_ok=True)
tga("Corner", corner)
tga("IconMask", icon_mask)
tga("GlowCorner", glow_corner)
tga("GlowEdge", glow_edge)
tga("Ring", ring)
tga("Circle", circle, 256)
tga("CircleLine", lambda x, y: circle(x, y, glow=False), 256)
tga("Dot", lambda x, y: aa(math.hypot(x - N / 2, y - N / 2) - (N / 2 - 1)))
print("written to", os.path.abspath(OUT))
