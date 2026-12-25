#!/usr/bin/env python
"""Textures for the mountain scenery kit, all generated. Output: src/worlds/blue_ridge/textures/
foliage.png  4 x 2 cells of 512: leaves A, B, C, twigs / spruce, rhododendron, fern, needles. R shade, G leaf id, B wood, A cut-out.
canopy.png   64 m of treetops from above, tiling. R height, G crown id, B gaps, A evergreen id.
stone.png    4 m of rubble masonry, tiling. R height, G stone id, B grain.
noise.png    tiling noise, four octave sets."""
import math, os
import numpy as np
from PIL import Image, ImageDraw
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "src", "worlds", "blue_ridge", "textures")
os.makedirs(OUT, exist_ok=True)
S = 512
rng = np.random.default_rng(7)


def box(a, r):
    for ax in (0, 1):
        c = np.cumsum(np.pad(a, [(r + 1, r) if i == ax else (0, 0) for i in (0, 1)]), ax)
        n = a.shape[ax]
        a = (np.take(c, np.arange(2 * r + 1, n + 2 * r + 1), ax) - np.take(c, np.arange(n), ax)) / (2 * r + 1)
    return a


class Cell:
    """Draws at double size, then shrinks. Colour bleeds outwards so mipmaps keep clean edges."""
    def __init__(s):
        s.im = Image.new("RGBA", (S * 2, S * 2), (0, 0, 0, 0)); s.d = ImageDraw.Draw(s.im)
    def poly(s, pts, shade, idv, wood=0):
        s.d.polygon([(x * 2 * S, y * 2 * S) for x, y in pts], fill=(int(shade * 255), int(idv * 255), int(wood * 255), 255))
    def line(s, a, b, w, shade, wood=1.0):
        s.d.line([(a[0] * 2 * S, a[1] * 2 * S), (b[0] * 2 * S, b[1] * 2 * S)], fill=(int(shade * 255), 128, int(wood * 255), 255), width=max(int(w * 2 * S), 2))
    def done(s):
        im = s.im.resize((S, S), Image.LANCZOS)
        a = np.asarray(im).astype(float)
        rgb, al = a[..., :3] * (a[..., 3:] / 255), a[..., 3] / 255
        fill, wgt = rgb.copy(), al.copy()
        for r in (2, 6, 18, 50):
            b = np.stack([box(fill[..., i], r) for i in range(3)], -1)
            w = box(wgt, r)
            need = np.clip(1 - wgt * 4, 0, 1)
            fill += b * need[..., None]; wgt += w * need
        out = np.where(al[..., None] > 0.99, a[..., :3], fill / np.maximum(wgt, 1e-4)[..., None])
        return np.dstack([np.clip(out, 0, 255), a[..., 3]]).astype(np.uint8)


def leaf(c, x, y, ang, L, W, shade, idv, kind):
    """One leaf from stalk (x, y), split down the midrib so it catches light."""
    ca, sa = math.cos(ang), math.sin(ang)
    P = lambda u, v: (x + ca * u * L - sa * v * W, y + sa * u * L + ca * v * W)
    if kind == "lobed":
        prof = [(0, 0), (.12, .16), (.2, .55), (.3, .24), (.42, .8), (.52, .34), (.68, .62), (.76, .25), (1, 0)]
    elif kind == "maple":
        prof = [(0, 0), (.02, .3), (.1, .75), (.2, .38), (.38, 1.0), (.45, .4), (.7, .5), (.72, .2), (1, 0)]
    else:
        prof = [(0, 0), (.15, .32), (.4, .5), (.65, .4), (.85, .18), (1, 0)]
    c.poly([P(u, v) for u, v in prof], shade, idv)
    c.poly([P(u, -v) for u, v in prof], shade * 0.82, idv)


def cluster(kind, n, size, seed):
    r = np.random.default_rng(seed); c = Cell()
    for _ in range(7):
        a = r.random() * 6.28
        c.line((.5, .5), (.5 + .38 * math.cos(a), .5 + .38 * math.sin(a)), .006, .35)
    pts = []
    while len(pts) < n:
        x, y = r.random(2) * 2 - 1
        q = math.hypot(x, y)
        if q < 1 and r.random() > q ** 3 * .75:
            pts.append((x, y))
    for k, (x, y) in enumerate(pts):                # back to front: later leaves are brighter
        t = k / n
        a = math.atan2(y, x) + r.normal(0, .8)
        L = size * r.uniform(.7, 1.2)
        leaf(c, .5 + x * .40 - math.cos(a) * L * .5, .5 + y * .40 - math.sin(a) * L * .5, a, L, L * .5, .42 + .5 * t + r.normal(0, .05), r.random(), kind)
    return c.done()


def twigs(seed):
    r = np.random.default_rng(seed); c = Cell()
    def grow(x, y, a, L, w, d):
        ex, ey = x + math.cos(a) * L, y + math.sin(a) * L
        c.line((x, y), (ex, ey), w, .55 + .1 * r.random())
        if d:
            for q in (.45, .75, 1.0):
                for sgn in (-1, 1):
                    if r.random() < .85:
                        grow(x + (ex - x) * q, y + (ey - y) * q, a + sgn * r.uniform(.3, .8), L * r.uniform(.42, .66), w * .6, d - 1)
    for a in (-1.57, -1.0, -2.2, -.35, -2.8):
        grow(.5, .97, a, .33 if abs(a + 1.57) < .7 else .27, .009, 4)
    return c.done()


def spruce(seed):
    """A flat branch seen from above, base at the left edge, with drooping side sprays."""
    r = np.random.default_rng(seed); c = Cell()
    c.line((0, .5), (.95, .5), .012, .3)
    for k in range(46):
        u = .02 + .93 * k / 46
        L = .44 * (1 - u) ** .7 + .05
        for sgn in (-1, 1):
            a = sgn * r.uniform(.75, 1.0)
            ex, ey = u + math.cos(a) * L, .5 + math.sin(a) * L
            c.line((u, .5), (ex, ey), .004, .35)
            for q in np.linspace(.1, 1, int(8 + 24 * L)):
                bx, by = u + (ex - u) * q, .5 + (ey - .5) * q
                for g in (-1, 1):
                    b = a + g * r.uniform(.5, .9); n = .034 * r.uniform(.7, 1.2)
                    c.line((bx, by), (bx + math.cos(b) * n, by + math.sin(b) * n), .0042, .45 + .5 * q * r.uniform(.7, 1), 0)
    return c.done()


def rhodo(seed):
    r = np.random.default_rng(seed); c = Cell()
    whorls = [(r.random() * .76 + .12, r.random() * .76 + .12) for _ in range(34)]
    whorls = [w for w in whorls if math.hypot(w[0] - .5, w[1] - .5) < .42]
    for k, (x, y) in enumerate(whorls):
        t = k / len(whorls); a0 = r.random() * 6
        for j in range(9):
            leaf(c, x, y, a0 + j * .7 + r.normal(0, .1), .115 * r.uniform(.85, 1.15), .042, .35 + .5 * t + r.uniform(-.06, .1), r.random() * .6, "oval")
        if r.random() < .45:                        # flower head, marked by a high id
            for j in range(16):
                q = r.normal(0, .017, 2)
                c.poly([(x + q[0] + .012 * math.cos(m), y + q[1] + .012 * math.sin(m)) for m in np.arange(5) * 1.256], .7 + .3 * r.random(), .97)
    return c.done()


def fern(seed):
    r = np.random.default_rng(seed); c = Cell()
    for a0 in (-1.57, -1.1, -2.05, -.7, -2.45):
        x, y, a, st = .5, .98, a0, .034
        for k in range(26):
            nx, ny = x + math.cos(a) * st, y + math.sin(a) * st
            c.line((x, y), (nx, ny), .004, .4, .2)
            L = .13 * math.sin(math.pi * min((k + 3) / 28, 1)) + .01
            for g in (-1, 1):
                leaf(c, nx, ny, a + g * 1.15, L, L * .3, .5 + .4 * k / 26 + r.uniform(-.08, .08), r.random(), "oval")
            x, y = nx, ny; a += (.028 if a0 > -1.57 else -.028 if a0 < -1.57 else 0) * (1 + k * .06)
    return c.done()


def worley(n, cells, seed, stretch=1.0, jitter=.9):
    """Tiling distances to the two nearest points, plus the nearest id."""
    r = np.random.default_rng(seed)
    cx, cy = cells
    px, py, pid = r.random((cy, cx)) * jitter + (1 - jitter) / 2, r.random((cy, cx)) * jitter + (1 - jitter) / 2, r.random((cy, cx))
    v, u = np.mgrid[0:n, 0:n] / n
    u, v = u * cx, v * cy
    iu, iv = u.astype(int), v.astype(int)
    f1, f2, idd = np.full((n, n), 9.), np.full((n, n), 9.), np.zeros((n, n))
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            a, b = (iv + dy) % cy, (iu + dx) % cx
            d = np.hypot((iu + dx + px[a, b] - u) * stretch, iv + dy + py[a, b] - v)
            near = d < f1
            f2 = np.where(near, f1, np.minimum(f2, d)); idd = np.where(near, pid[a, b], idd); f1 = np.minimum(f1, d)
    return f1, f2, idd


def fbm(n, base, octaves, seed):
    out, amp, tot = np.zeros((n, n)), 1.0, 0.0
    for o in range(octaves):
        c = base * 2 ** o
        g = np.random.default_rng(seed + o).random((c, c))
        t = np.arange(n) * c / n; i = t.astype(int); f = t - i; f = f * f * (3 - 2 * f); j = (i + 1) % c
        a = g[np.ix_(i, i)] * (1 - f)[None] + g[np.ix_(i, j)] * f[None]
        b = g[np.ix_(j, i)] * (1 - f)[None] + g[np.ix_(j, j)] * f[None]
        out += amp * (a * (1 - f)[:, None] + b * f[:, None]); tot += amp; amp *= .55
    out /= tot
    return (out - out.min()) / (out.max() - out.min())


top = [cluster("lobed", 95, .15, 1), cluster("oval", 130, .12, 2), cluster("maple", 90, .14, 3), twigs(4)]
low = [spruce(5), rhodo(6), fern(7), cluster("oval", 230, .055, 8)]
Image.fromarray(np.vstack([np.hstack(top), np.hstack(low)])).save(os.path.join(OUT, "foliage.png"))

n = 1024
f1, f2, idd = worley(n, (8, 8), 11)
g1, g2, gid = worley(n, (15, 15), 12)
dome = np.clip(1 - (f1 / .72) ** 2, 0, 1) ** .6
small = np.clip(1 - (g1 / .72) ** 2, 0, 1) ** .6 * .72
h = np.maximum(dome, small); ident = np.where(dome >= small, idd, gid)
leafy = fbm(n, 64, 3, 20)
h = np.clip(h * (.8 + .4 * leafy), 0, 1)
gap = np.clip((.42 - h) * 4, 0, 1)
Image.fromarray((np.dstack([h, ident, gap, fbm(n, 4, 4, 30)]) * 255).astype(np.uint8)).save(os.path.join(OUT, "canopy.png"))

warp = (fbm(n, 8, 3, 40) - .5)
f1, f2, idd = worley(n, (9, 14), 13, 1.0, .7)
joint = np.clip((f2 - f1) * 5.5 + warp * .7, 0, 1)
grain = fbm(n, 32, 5, 50)
Image.fromarray((np.dstack([joint ** .5 * (.72 + .28 * grain), idd, grain]) * 255).astype(np.uint8)).save(os.path.join(OUT, "stone.png"))
Image.fromarray((np.dstack([fbm(512, 4, 6, 60), fbm(512, 8, 5, 70), fbm(512, 16, 5, 80), fbm(512, 64, 3, 90)]) * 255).astype(np.uint8)).save(os.path.join(OUT, "noise.png"))
