"""Welcome page pictures for MageKit (MageKit/Media/Welcome*.tga), 256x128.

Made from Furkan's in-game screenshot cutouts (docs/curseforge/magekit/shots/cut/,
PR 24). Run: python3 docs/media/magekit_welcome.py [cut folder]
"""
import os
import struct
import sys
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
CUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "..", "curseforge", "magekit", "shots", "cut")
OUT = os.path.join(HERE, "..", "..", "MageKit", "Media")
W, H, PAD = 256, 128, 6


def fit(im):
    im = im.convert("RGBA")
    im = im.crop(im.getbbox())
    im.thumbnail((W - 2 * PAD, H - 2 * PAD), Image.LANCZOS)
    out = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    out.alpha_composite(im, ((W - im.width) // 2, (H - im.height) // 2))
    return out


def tga(name, im):
    data = bytearray()
    for r, g, b, a in im.getdata():
        data += bytes((b, g, r, a))
    # 32-bit uncompressed, origin top-left (descriptor bit 5) with 8 alpha bits.
    head = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, W, H, 32, 0x28)
    with open(os.path.join(OUT, name + ".tga"), "wb") as f:
        f.write(head + data)


def cut(name):
    return Image.open(os.path.join(CUT, name + ".png")).convert("RGBA")


tga("WelcomeQuickBuff", fit(cut("quick-buff-solo")))
tga("WelcomeMacros", fit(cut("portal-ring")))
# Range: the close range count above the half ring, as they sit in game.
ring, count = cut("range-half-ring"), cut("close-range-count")
count = count.resize((count.width * 2 // 3, count.height * 2 // 3), Image.LANCZOS)
both = Image.new("RGBA", (max(ring.width, count.width), ring.height + count.height + 10), (0, 0, 0, 0))
both.alpha_composite(count, ((both.width - count.width) // 2, 0))
both.alpha_composite(ring, ((both.width - ring.width) // 2, count.height + 10))
tga("WelcomeRange", fit(both))
# Barrier: the bar beside you, turned on its side to fit the row.
tga("WelcomeBarrier", fit(cut("barrier").rotate(90, expand=True)))
