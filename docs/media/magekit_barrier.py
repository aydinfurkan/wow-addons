"""Writes the MageKit barrier bar textures (white, tinted in game) to MageKit/Media.

    python3 docs/media/magekit_barrier.py

BarFill  32x32  the fill of a box: a soft tube, darker at both long edges and a
                faint light streak down the middle (glass look); opaque.
BarGlow  64x64  a soft blurred blob: the glow under the filled part and around
                the time line's tip (alpha only, drawn with ADD).
"""
import math, os, struct

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "MageKit", "Media")


def tga(name, n, pixel):
    data = bytearray()
    for y in range(n):
        for x in range(n):
            v, a = pixel((x + 0.5) / n, (y + 0.5) / n)
            v = max(0, min(255, round(v * 255)))
            a = max(0, min(255, round(a * 255)))
            data += bytes((v, v, v, a))  # BGRA, grey so the tint shows as is
    head = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, n, n, 32, 0x28)
    with open(os.path.join(OUT, name + ".tga"), "wb") as f:
        f.write(head + data)


def fill(u, v):
    d = abs(2 * u - 1)                    # 0 middle .. 1 edge (across the box)
    tube = 0.72 + 0.28 * math.sqrt(max(0.0, 1 - d * d))
    streak = 0.12 * math.exp(-((u - 0.4) / 0.12) ** 2)
    return min(1.0, tube + streak), 1.0


def glow(u, v):
    # rounded-rectangle falloff, soft on every side
    dx = max(0.0, abs(2 * u - 1) - 0.25) / 0.75
    dy = max(0.0, abs(2 * v - 1) - 0.25) / 0.75
    d = min(1.0, math.hypot(dx, dy))
    a = (1 - d) ** 2
    return 1.0, a


if __name__ == "__main__":
    tga("BarFill", 32, fill)
    tga("BarGlow", 64, glow)
