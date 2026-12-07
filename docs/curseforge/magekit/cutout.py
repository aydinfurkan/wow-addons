"""Cuts the addon parts out of Furkan's in-game screenshots (shots/*.png) so
gallery.js can put them on a sharp background. Writes shots/cut/*.png (RGBA).
Run: python3 cutout.py   (needs Pillow and numpy)"""
import os, numpy as np
from PIL import Image, ImageFilter, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
SRC, OUT = os.path.join(HERE, 'shots'), os.path.join(HERE, 'shots', 'cut')
os.makedirs(OUT, exist_ok=True)

def load(name):
    a = np.asarray(Image.open(os.path.join(SRC, name)).convert('RGB')).astype(float) / 255
    return a

def ramp(x, lo, hi):
    return np.clip((x - lo) / (hi - lo), 0, 1)

def save(name, rgb, alpha, scale=3):
    im = Image.fromarray((np.dstack([rgb, alpha]) * 255).astype('uint8'), 'RGBA')
    w, h = im.size
    # premultiplied upscale so edges don't pick up the old ground colour
    big = im.resize((w * scale, h * scale), Image.LANCZOS)
    big = big.crop(big.getchannel('A').point(lambda v: 255 if v > 8 else 0).getbbox())
    big.save(os.path.join(OUT, name))

def region(shape, boxes, circles=()):
    m = Image.new('L', (shape[1], shape[0]), 0)
    d = ImageDraw.Draw(m)
    for b in boxes: d.rounded_rectangle(b[:4], radius=b[4] if len(b) > 4 else 0, fill=255)
    for (x, y, r) in circles: d.ellipse((x - r, y - r, x + r, y + r), fill=255)
    return np.asarray(m).astype(float) / 255

# Barrier: the light green arc, the time line, the icon and the number.
a = load('barrier.png')
L = a.mean(axis=2)
al = ramp(L, .38, .62) * region(a.shape, [(235, 20, 330, 250)])
al = np.maximum(al, region(a.shape, [(228, 240, 252, 264, 3)]))           # spell icon
al = np.maximum(al, ramp(L, .45, .7) * region(a.shape, [(252, 240, 300, 266)]))  # number
save('barrier.png', a, al)

# Range: green half ring and its yards text.
a = load('range-half-ring.png')
g = a[:, :, 1] - np.maximum(a[:, :, 0], a[:, :, 2])
al = ramp(g, .03, .16) * region(a.shape, [(0, 150, 262, 265)])
al = np.maximum(al, ramp(g, .02, .08) * region(a.shape, [(95, 225, 170, 250)]))
save('range-half-ring.png', a, al)

# Quick Buff: the unit frame and the Glass panel under it.
a = load('quick-buff-solo.png')
al = region(a.shape, [(99, 30, 256, 89, 2), (21, 130, 254, 200, 7)], [(56, 59, 41), (30, 90, 18), (10, 73, 9)])
save('quick-buff-solo.png', a, al)

# Portal ring: lavender rings and ticks, spell icons, city names, Hearthstone text.
a = load('portal-ring.png')
r, gg, b = a[:, :, 0], a[:, :, 1], a[:, :, 2]
lav = ramp(b - gg, .04, .14) * ramp(r - gg + .1, .08, .2)
gold = ramp(r - b, .25, .45) * ramp(gg - b, .12, .3)
white = ramp(a.min(axis=2), .45, .7) * region(a.shape, [(225, 295, 340, 345)])
icons = region(a.shape, [], [(280, 103, 28), (280, 172, 28), (280, 270, 28), (201, 319, 25), (137, 351, 28), (361, 319, 26), (424, 351, 28)])
al = np.clip(np.maximum.reduce([lav, gold, white, icons]), 0, 1)
al *= region(a.shape, [(0, 0, 557, 462)])  # leave out the action bar bits at the bottom
save('portal-ring.png', a, al, scale=2)
print('ok')

# Close range count: the small Glass label (Frost Nova and Arcane Explosion counts).
a = load('close-range-count.png')
al = region(a.shape, [(11, 14, 119, 46, 5)])
save('close-range-count.png', a, al, scale=4)
print('ok')
