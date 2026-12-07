"""Writes the MageKit barrier bar textures (white + alpha, tinted in game) to MageKit/Media.

    python3 docs/media/magekit_barrier.py

One canvas covers the whole arc of a bar (CW x CH game units, centred where
Barrier.lua puts it). L = curves like ( (left side), R = like ) (right side).
ArcBandL/R  the boxes' band, anti-aliased: a mask, so the boxes have smooth curved edges.
ArcLineL/R  the thin time line just outside the band.
Keep H, ARC, SEG_W, LINE_GAP, LINE_W, CW, CH in sync with Barrier.lua.
"""
import math, os, struct

H, ARC, SEG_W, LINE_GAP, LINE_W = 150, math.radians(50), 9, 5, 2
R = H / (2 * math.sin(ARC))
CX = R * (1 + math.cos(ARC)) / 2
BULGE = R * (1 - math.cos(ARC))
CW, CH = BULGE + 28 * 2, H + 24          # = Barrier.ArcSize()
OUT_LINE = SEG_W / 2 + LINE_GAP + LINE_W / 2
TW, TH = 256, 512                         # texture pixels
SS = 3                                    # supersampling per axis
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "MageKit", "Media")


def tga(name, alpha):
    data = bytearray()
    for py in range(TH):
        for px in range(TW):
            acc = 0.0
            for sy in range(SS):
                for sx in range(SS):
                    u = (px + (sx + 0.5) / SS) / TW
                    v = (py + (sy + 0.5) / SS) / TH
                    x = (u - 0.5) * CW              # game units, canvas centre = 0
                    y = (0.5 - v) * CH              # up is +
                    acc += alpha(x, y)
            a = max(0, min(255, round(acc / (SS * SS) * 255)))
            data += bytes((255, 255, 255, a))
    head = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, TW, TH, 32, 0x28)
    with open(os.path.join(OUT, name + ".tga"), "wb") as f:
        f.write(head + data)


def polar(x, y, side):
    # Barrier.CurvePoint: x = CX - r cos th (left side), y = r sin th
    if side == "R":
        x = -x
    dx = CX - x
    return math.hypot(dx, y), math.atan2(y, dx)


def band(side):
    def f(x, y):
        r, th = polar(x, y, side)
        if abs(th) > ARC:
            return 0.0
        # the band's ends are cut flat (horizontal), like the boxes
        return 1.0 if abs(r - R) <= SEG_W / 2 else 0.0
    return f


def line(side):
    def f(x, y):
        r, th = polar(x, y, side)
        if abs(y) > (R + OUT_LINE) * math.sin(ARC):
            return 0.0
        return 1.0 if abs(r - (R + OUT_LINE)) <= LINE_W / 2 else 0.0
    return f


if __name__ == "__main__":
    for s in ("L", "R"):
        tga("ArcBand" + s, band(s))
        tga("ArcLine" + s, line(s))
    print("CW %.3f CH %.3f" % (CW, CH))
