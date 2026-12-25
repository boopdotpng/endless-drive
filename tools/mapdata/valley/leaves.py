"""Leaf atlas for the Valley's plants: src/worlds/valley/leaves.png, 4 x 2 cells of 512.
fan palm, queen palm frond, broad leaves, oak / jacaranda bloom, eucalyptus, chaparral, bougainvillea and cypress.
Usage: tools/.venv/bin/python tools/mapdata/valley/leaves.py"""
import math, os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
rng = np.random.default_rng(3); C = 512; Q = 2
def leaf(d, x, y, a, l, w, c):
    u = np.array([math.cos(a), math.sin(a)]); v = np.array([-u[1], u[0]]); p = np.array([x, y]); d.polygon([tuple(p), tuple(p + u * l * .35 + v * w), tuple(p + u * l), tuple(p + u * l * .35 - v * w)], fill=c)
def tone(c, k): return tuple(int(np.clip(v * k, 0, 255)) for v in c) + (255,)
def cluster(n, col, l, w, r=.44, droop=0.0, alt=None, ragged=.25):
    im = Image.new("RGBA", (C * Q, C * Q), tone(col, .8)[:3] + (0,)); d = ImageDraw.Draw(im); o = C * Q / 2
    P = [(math.sqrt(rng.random()), rng.uniform(0, 6.283)) for _ in range(n)]
    for i, (q, a) in enumerate(P):
        q *= r * (1 + ragged * math.sin(a * 5 + 1) * .5 + ragged * math.sin(a * 11) * .3); x, y = o + math.cos(a) * q * C * Q, o + math.sin(a) * q * C * Q; k = .55 + .6 * i / n + rng.uniform(-.12, .12) - .22 * (y / (C * Q) - .5); c = alt if alt and rng.random() < .55 else col
        b = math.pi / 2 + rng.normal(0, .35) if rng.random() < droop else rng.uniform(0, 6.283); leaf(d, x, y, b, l * Q * rng.uniform(.7, 1.2), w * Q, tone(c, k))
    return im
def fan():
    im = Image.new("RGBA", (C * Q, C * Q), (78, 96, 50, 0)); d = ImageDraw.Draw(im); o = np.array([C * Q / 2, C * Q * .97]); 
    d.line([tuple(o), (o[0], C * Q * .55)], fill=(120, 122, 70, 255), width=7 * Q)
    for i, a in enumerate(np.linspace(-2.95, -.19, 34)): leaf(d, o[0], C * Q * .56, a, C * Q * (.5 if abs(a + 1.57) < 1.1 else .44) * rng.uniform(.88, 1.04), 6.5 * Q, tone((92, 116, 52), rng.uniform(.7, 1.15)))
    return im
def feather():
    im = Image.new("RGBA", (C * Q, C * Q), (70, 92, 44, 0)); d = ImageDraw.Draw(im); x0 = C * Q / 2; d.line([(x0, C * Q * .99), (x0, C * Q * .03)], fill=(126, 128, 72, 255), width=6 * Q)
    for t in np.linspace(.04, .93, 58):
        for s in (-1, 1): y = C * Q * t; l = C * Q * .44 * math.sin(math.pi * min(1, .25 + t * .75)) ** .6; leaf(d, x0, y, -math.pi / 2 + s * rng.uniform(.95, 1.25), l * rng.uniform(.85, 1.05), 4.6 * Q, tone((80, 112, 46), rng.uniform(.65, 1.15)))
    return im
def tall():
    im = Image.new("RGBA", (C * Q, C * Q), (40, 54, 34, 0)); d = ImageDraw.Draw(im)
    for i in range(1500): t = rng.random(); w = .17 * math.sin(math.pi * min(1, .12 + t * .86)) ** .55; x = C * Q * (.5 + rng.normal(0, .42) * w); y = C * Q * (.02 + .96 * t); leaf(d, x, y, -math.pi / 2 + rng.normal(0, .3), 30 * Q, 5 * Q, tone((52, 72, 42), rng.uniform(.55, 1.2)))
    return im
cells = [fan(), feather(), cluster(2600, (84, 108, 48), 19, 5.5), cluster(3200, (74, 82, 44), 14, 4.6, ragged=.4), cluster(2600, (142, 108, 196), 14, 5, alt=(92, 112, 64)), cluster(1500, (112, 124, 86), 34, 3.6, droop=.85, ragged=.5), cluster(1500, (116, 112, 70), 18, 4, ragged=.6), tall()]
im = Image.new("RGBA", (C * 4, C * 2))
for i, c in enumerate(cells):
    a = np.asarray(c.resize((C, C), Image.LANCZOS)).copy(); a[:3, :, 3] = a[-3:, :, 3] = 0; a[:, :3, 3] = a[:, -3:, 3] = 0; im.paste(Image.fromarray(a), (i % 4 * C, i // 4 * C))
o = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "src", "worlds", "valley"); im.save(o + "/.leaves.png.tmp", "PNG"); os.replace(o + "/.leaves.png.tmp", o + "/leaves.png"); b = Image.new("RGB", im.size, (150, 170, 200)); b.paste(im, mask=im.split()[3]); b.resize((1024, 512)).save("/tmp/valley_leaves.png")
