"""What's new scroll for MageKit (MageKit/Media/News*.tga).

    NewsPaper  256x256  the parchment, stretched to the window's height
    NewsRod    512x32   the rolled end, used at the top and the bottom
    NewsSeal   128x128  red wax seal with the MageKit logo
    NewsTrade  512x256  2.1.0's picture: 428x179 at the top left (Furkan's screenshot, cropped)

Run: python3 docs/media/magekit_news.py
"""
import math
import os
import struct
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
    t = max(0, min(1, t))
    return tuple(round(x + (y - x) * t) for x, y in zip(a, b))


# Paper: light in the middle, darker toward the left and right edges, soft fibres.
noise = Image.effect_noise((64, 256), 26).resize((256, 256), Image.BICUBIC).filter(ImageFilter.GaussianBlur(1.2))
paper = Image.new("RGBA", (256, 256))
for y in range(256):
    for x in range(256):
        d = math.hypot((x - 127.5) / 127.5, (y - 127.5) / 220)
        c = mix((238, 220, 176), (201, 166, 104), d)
        edge = min(x, 255 - x)
        if edge < 5:
            c = mix((109, 74, 32), c, edge / 5)
        n = (noise.getpixel((x, y)) - 128) * .10
        paper.putpixel((x, y), tuple(max(0, min(255, round(v + n))) for v in c) + (255,))
tga("NewsPaper", paper)

# Rod: a rounded roll, lit from above. Drawn 4x and scaled down for smooth ends.
S = 4
rod = Image.new("RGBA", (512 * S, 32 * S), (0, 0, 0, 0))
shade = Image.new("RGB", rod.size)
px = ImageDraw.Draw(shade)
for y in range(rod.height):
    t = y / rod.height
    c = mix((168, 124, 62), (244, 224, 176), t / .28) if t < .28 else mix((244, 224, 176), (98, 66, 28), (t - .28) / .72)
    px.line([(0, y), (rod.width, y)], fill=c)
for x in (26 * S, rod.width - 26 * S):   # the curled edge at each end
    px.line([(x, 0), (x, rod.height)], fill=(109, 74, 32), width=2 * S)
mask = Image.new("L", rod.size, 0)
ImageDraw.Draw(mask).rounded_rectangle([0, 0, rod.width - 1, rod.height - 1], 15 * S, fill=255)
rod.paste(shade, (0, 0), mask)
tga("NewsRod", rod.resize((512, 32), Image.LANCZOS))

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
box = [110, 146, 209, 169]
glow = Image.new("L", shot.size, 0)
ImageDraw.Draw(glow).rounded_rectangle([box[0] - 5, box[1] - 5, box[2] + 5, box[3] + 5], 6, fill=255)
glow = glow.filter(ImageFilter.GaussianBlur(5))
ImageDraw.Draw(glow).rectangle(box, fill=0)
shot = Image.composite(Image.new("RGBA", shot.size, (140, 215, 255, 255)), shot, glow)
pic = Image.new("RGBA", (512, 256), (0, 0, 0, 0))
pic.paste(shot, (0, 0))
tga("NewsTrade", pic)
