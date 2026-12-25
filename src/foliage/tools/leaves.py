"""Paints src/foliage/textures/leaves.png: every leaf clump, frond, spray and grass tuft of the plant kit.
tools/.venv/bin/python src/foliage/tools/leaves.py
4 x 6 cells of 512 px. R shade, G leaf id (hue variation, order in which leaves fall), B 0 leaf / 128 wood / 255 flower, A coverage."""
import math, os
import numpy as np
from PIL import Image, ImageDraw

C, S = 512, 2                      # cell size, supersampling
W = C * S
OUT = os.path.join(os.path.dirname(__file__), "..", "textures", "leaves.png")
atlas = Image.new("RGBA", (4 * C, 6 * C), (128, 128, 0, 0))


def blur(q, rad):
    """Three box blurs, close enough to a Gaussian."""
    for axis in (0, 1) * 3:
        p = np.pad(q, [(rad + 1, rad) if i == axis else (0, 0) for i in range(2)], mode="edge")
        s = np.cumsum(p, axis=axis, dtype=np.float64)
        n = 2 * rad + 1
        q = (np.take(s, range(n, s.shape[axis]), axis) - np.take(s, range(s.shape[axis] - n), axis)) / n
    return q.astype(np.float32)


class Cell:
    def __init__(self, seed, w=1):
        self.r = np.random.default_rng(seed)
        self.im = Image.new("RGBA", (W * w, W), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.im)
        self.w = w

    def poly(self, pts, shade, hue, mask=0):
        c = lambda v: int(max(0, min(255, v * 255)))
        self.d.polygon([(x * W, y * W) for x, y in pts], fill=(c(shade), c(hue), mask, 255))

    def leaf(self, x, y, a, l, w, shade, hue, mask=0, kind="oval"):
        """A leaf from (x, y) along angle a. Two tones, split along the rib, so it reads as a brush dab."""
        ca, sa = math.cos(a), math.sin(a)
        prof = {
            "oval": [(0, 0), (.2, .32), (.45, .5), (.72, .38), (1, 0)],
            "long": [(0, 0), (.15, .42), (.4, .5), (.7, .3), (1, 0)],
            "fan": [(0, .03), (.3, .12), (.62, .55), (.92, .56), (1, .2), (.84, .04), (.84, 0)],
            "lobe": [(0, .03), (.12, .14), (.22, .5), (.36, .26), (.55, .58), (.62, .24), (.8, .22), (1, 0)],
            "petal": [(0, 0), (.3, .5), (.7, .55), (.95, .25), (.9, 0)],
        }[kind]
        for side, tone in ((1, 1.0), (-1, .84)):
            pts = [(x + t * l * ca - side * s * w * sa, y + t * l * sa + side * s * w * ca) for t, s in prof]
            pts.append((x, y))
            self.poly(pts, shade * tone, hue, mask)

    def line(self, pts, w0, w1, shade, hue=.5, mask=128):
        n = len(pts) - 1
        for i in range(n):
            (x0, y0), (x1, y1) = pts[i], pts[i + 1]
            a = math.atan2(y1 - y0, x1 - x0)
            r0 = w0 + (w1 - w0) * i / n
            r1 = w0 + (w1 - w0) * (i + 1) / n
            dx, dy = -math.sin(a), math.cos(a)
            self.poly([(x0 + dx * r0, y0 + dy * r0), (x1 + dx * r1, y1 + dy * r1), (x1 - dx * r1, y1 - dy * r1), (x0 - dx * r0, y0 - dy * r0)], shade, hue, mask)

    def done(self, col, row):
        # Premultiplied downsampling keeps edges clean; then colour bleeds outwards under the transparent part.
        big = np.asarray(self.im).astype(np.float32)
        al = big[..., 3:] / 255
        h, w = C, C * self.w
        pm = (big[..., :3] * al).reshape(h, S, w, S, 3).mean((1, 3))
        al = al.reshape(h, S, w, S, 1).mean((1, 3))
        rgb = pm / np.maximum(al, 1e-3)
        k = al.copy()
        acc = pm.copy()
        for rad in (2, 5, 12, 30, 80):
            b = np.stack([blur(acc[..., i], rad) for i in range(3)], -1)
            bk = blur(k[..., 0], rad)[..., None]
            f = np.clip(k * 4, 0, 1)
            rgb = rgb * f + (b / np.maximum(bk, 1e-4)) * (1 - f)
            k = np.maximum(k, np.clip(bk * 3, 0, 1))
            acc = rgb * k
        a = np.concatenate([rgb, al * 255], -1)
        atlas.paste(Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGBA"), (col * C, row * C))


def lobes(r, n=7, base=.27, size=.16):
    """Centres of the bumps that give a clump its cloud outline."""
    out = [(.5, .52, base)]
    for i in range(n):
        a = math.tau * i / n + r.uniform(-.25, .25)
        d = r.uniform(.17, .23)
        out.append((.5 + math.cos(a) * d, .5 + math.sin(a) * d * .92, size * r.uniform(.85, 1.2)))
    return out


def clump(col, row, seed, n, l, w, kind="oval", spread=.9, droop=0.0, mask=0, size=.16, wood=5, base=.27):
    """A cloud of leaves pointing outwards. Lower and inner leaves are drawn first and darker."""
    c = Cell(seed)
    r = c.r
    ls = lobes(r, 7, base, size)
    for i in range(wood):
        a = r.uniform(0, math.tau)
        c.line([(.5, .55), (.5 + math.cos(a) * .16, .52 + math.sin(a) * .15), (.5 + math.cos(a + .2) * .33, .5 + math.sin(a + .2) * .31)], .006, .002, .45)
    items = []
    for i in range(n):
        x0, y0, q = ls[r.integers(len(ls))] if i > n * .3 else ls[0]
        a = r.uniform(0, math.tau)
        d = q * math.sqrt(r.uniform(0, 1))
        items.append((x0 + math.cos(a) * d, y0 + math.sin(a) * d, r.uniform(0, 1)))
    items.sort(key=lambda p: math.hypot(p[0] - .5, p[1] - .5) * -1 + p[2] * .22 - (p[1] - .5) * .25)
    for k, (x, y, q) in enumerate(items):
        a = math.atan2(y - .53, x - .5) + r.normal(0, spread)
        if droop:
            a = (1 - droop) * a + droop * (math.pi / 2 + r.normal(0, .28))
        t = k / n
        # Light falls from the top: each clump is a small round thing with its own shade.
        lit = .5 - (y - .5) * .85 - (x - .5) * .15
        sh = .28 + .42 * lit + .26 * t + r.normal(0, .055)
        ll = l * r.uniform(.75, 1.2)
        if math.hypot(x + math.cos(a) * ll - .5, y + math.sin(a) * ll - .5) > .485:
            continue
        c.leaf(x, y, a, ll, w * r.uniform(.85, 1.15), sh, r.uniform(0, 1), mask, kind)
    c.done(col, row)


def feather(col, row, seed, shoots, l, leaf, droop=.35):
    """Fern-like compound leaves: honey locust, jacaranda, mesquite."""
    c = Cell(seed)
    r = c.r
    for i in range(shoots):
        t = i / shoots
        a0 = r.uniform(0, math.tau)
        d = .30 * math.sqrt(r.uniform(0, 1)) * (1.1 - .5 * t)
        x, y = .5 + math.cos(a0) * d, .49 + math.sin(a0) * d * .9
        a = math.atan2(y - .55, x - .5) + r.normal(0, .6)
        hue = r.uniform(0, 1)
        sh = .3 + .4 * (.5 - (y - .5) * .9) + .25 * t + r.normal(0, .05)
        n = 9
        ll = l * r.uniform(.8, 1.2)
        px, py = x, y
        for k in range(n):
            a += (math.pi / 2 - a if a > -math.pi / 2 else -math.pi * 1.5 - a) * droop * .09
            qx, qy = px + math.cos(a) * ll / n, py + math.sin(a) * ll / n
            if math.hypot(qx - .5, qy - .5) > .47:
                break
            s = leaf * math.sin(math.pi * (k + 1.2) / (n + 1.6))
            for e in (-1, 1):
                c.leaf(qx, qy, a + e * 1.15, s, s * .42, sh * r.uniform(.9, 1.1), min(1, max(0, hue + r.normal(0, .1))))
            px, py = qx, qy
    c.done(col, row)


# ---- row 0: round oak-like leaves, small dense leaves, lobed leaves, compound leaves
clump(0, 0, 1, 330, .105, .062)
clump(1, 0, 2, 620, .062, .040, spread=1.2, size=.17)
clump(2, 0, 3, 210, .135, .125, "lobe", spread=1.0)
feather(3, 0, 4, 120, .21, .046)
# ---- row 1: hanging eucalyptus, ginkgo fans, blossom, cypress pads
clump(0, 1, 5, 330, .150, .026, "long", droop=.72, size=.17)
clump(1, 1, 6, 330, .080, .085, "fan", spread=1.3)


def blossom():
    c = Cell(7)
    r = c.r
    ls = lobes(r, 8, .25, .17)
    for i in range(6):
        a = r.uniform(0, math.tau)
        c.line([(.5, .55), (.5 + math.cos(a) * .2, .5 + math.sin(a) * .2), (.5 + math.cos(a + .2) * .38, .5 + math.sin(a + .2) * .36)], .007, .002, .4)
    pts = []
    for i in range(260):
        x0, y0, q = ls[r.integers(len(ls))]
        a, d = r.uniform(0, math.tau), q * math.sqrt(r.uniform(0, 1))
        pts.append((x0 + math.cos(a) * d, y0 + math.sin(a) * d))
    pts.sort(key=lambda p: -math.hypot(p[0] - .5, p[1] - .5) - (p[1] - .5) * .3)
    for k, (x, y) in enumerate(pts):
        if math.hypot(x - .5, y - .5) > .445:
            continue
        sh = .42 + .3 * (.5 - (y - .5)) + .22 * k / 260 + r.normal(0, .05)
        a0, hue = r.uniform(0, math.tau), r.uniform(0, 1)
        green = r.uniform() < .10
        for p in range(5):
            c.leaf(x, y, a0 + p * math.tau / 5, .033, .034, sh * (.7 if green else 1), hue, 0 if green else 255, "petal")
    c.done(2, 1)


blossom()


def pads():
    """Monterey cypress and juniper: dense flattened sprays, dark below, light on top."""
    c = Cell(8)
    r = c.r
    items = []
    for i in range(520):
        a, d = r.uniform(0, math.tau), math.sqrt(r.uniform(0, 1))
        items.append((.5 + math.cos(a) * d * .40, .54 + math.sin(a) * d * .25 - .06 * math.sin((.5 + math.cos(a) * d * .4) * 17)))
    items.sort(key=lambda p: -p[1])
    for x, y in items:
        up = -math.pi / 2 + (x - .5) * 2.4 + r.normal(0, .35)
        sh = .22 + .62 * (1 - (y - .24) / .62) + r.normal(0, .05)
        hue = r.uniform(0, 1)
        for e in (-.5, 0, .5):
            c.leaf(x, y, up + e, .07 * r.uniform(.7, 1.2), .018, sh, hue, 0, "long")
    c.done(3, 1)


pads()


# ---- row 2: conifer spray, pine tuft, waxy rosettes, fan palm leaf
def spray():
    """A drooping branch, base at the left edge."""
    c = Cell(9)
    r = c.r
    for i in range(52):
        t = (i + .5) / 52
        side = 1 if i % 2 else -1
        px, py = .02 + .92 * t, .47 + .07 * t * t
        l = (.36 * math.sin(math.pi * min(1, t * .86 + .16)) + .05) * r.uniform(.8, 1.1)
        a = side * (1.12 - .5 * t) + .1 + r.normal(0, .07)
        n = max(5, int(l / .017))
        hue = r.uniform(0, 1)
        for k in range(n):
            a += (.35 - a) * .035
            f = k / n
            sh = .30 + .38 * f + .12 * (side < 0) + r.normal(0, .04)
            for e in (-1, 1):
                c.leaf(px, py, a + e * .8, .046 * (1.15 - .5 * f), .013, sh, hue, 0, "long")
            px, py = px + math.cos(a) * l / n, py + math.sin(a) * l / n
        c.leaf(px, py, a, .04, .014, .75, hue, 0, "long")
    c.line([(0.005 + .97 * t, .47 + .07 * t * t) for t in np.linspace(0, 1, 14)], .009, .002, .38)
    for i in range(40):
        t = r.uniform(0.02, .97)
        c.leaf(.01 + .97 * t, .47 + .07 * t * t, r.normal(.1, .6), .05, .014, .62 + r.normal(0, .06), r.uniform(0, 1), 0, "long")
    c.done(0, 2)


spray()


def needles():
    """Long soft needles in hanging tufts: Australian pine and white pine."""
    c = Cell(10)
    r = c.r
    for i in range(34):
        a, d = r.uniform(0, math.tau), .30 * math.sqrt(r.uniform(0, 1))
        x, y = .5 + math.cos(a) * d, .42 + math.sin(a) * d * .75
        c.line([(.5, .5), ((x + .5) / 2, (y + .5) / 2 - .02), (x, y)], .004, .002, .4)
        hue = r.uniform(0, 1)
        out = math.atan2(y - .48, x - .5)
        for k in range(46):
            b = .55 * (out + r.normal(0, 1.0)) + .45 * math.pi / 2
            l = .15 * r.uniform(.6, 1.15)
            if math.hypot(x + math.cos(b) * l - .5, y + math.sin(b) * l - .5) > .48:
                continue
            c.leaf(x + r.normal(0, .02), y + r.normal(0, .02), b, l, .0085, .34 + .5 * (.55 - y) + .25 * i / 34 + r.normal(0, .08), min(1, max(0, hue + r.normal(0, .1))), 0, "long")
    c.done(1, 2)


needles()


def rosettes():
    c = Cell(11)
    r = c.r
    pts = []
    for i in range(30):
        a, d = i * 2.4, .335 * math.sqrt((i + .5) / 30)
        pts.append((.5 + math.cos(a) * d + r.normal(0, .015), .5 + math.sin(a) * d + r.normal(0, .015)))
    pts.sort(key=lambda p: -math.hypot(p[0] - .5, p[1] - .5) + r.normal(0, .05))
    for k, (x, y) in enumerate(pts):
        a0, hue = r.uniform(0, math.tau), r.uniform(0, 1)
        sh = .34 + .34 * (.5 - (y - .5) * .9) + .2 * k / 30
        for p in range(9):
            a = a0 + p * math.tau / 9 * 1.02
            c.leaf(x, y, a, .115 * r.uniform(.85, 1.1), .040, sh * (1 - .22 * math.sin(a)) + r.normal(0, .03), hue)
        for p in range(4):
            c.leaf(x, y, a0 + .5 + p * math.tau / 4, .055, .026, sh + .22, hue)
    c.done(2, 2)


rosettes()


def fan():
    """A fan palm leaf: stalk at the bottom, stiff folded fingers with split tips."""
    c = Cell(12)
    r = c.r
    ox, oy = .5, .70
    c.line([(.5, .995), (.5, .85), (ox, oy)], .012, .009, .62, .5, 0)
    n = 38
    for i in range(n):
        t = i / (n - 1)
        a = -math.pi / 2 + (t - .5) * 4.35
        l = .47 * (1 - .32 * abs(t - .5) ** 1.5 * 2) * r.uniform(.93, 1.03)
        ca, sa = math.cos(a), math.sin(a)
        if oy + sa * l > .985:
            l = (.985 - oy) / sa
        w = .052 * (l / .45)
        sh = .52 + .22 * (i % 2) + .10 * math.cos(a + 1.2)
        pts = [(ox, oy)] + [(ox + q * l * ca - s * w * sa, oy + q * l * sa + s * w * ca) for q, s in ((.55, .5), (.8, .34), (1.0, .02), (.8, -.34), (.55, -.5))]
        c.poly(pts, sh, .35 + .3 * r.uniform())
    c.done(3, 2)


fan()


# ---- row 3: a feather palm frond two cells wide, bare twigs, desert scrub
def frond():
    c = Cell(13, 2)
    r = c.r
    n = 74
    for layer in range(2):
        for i in range(n):
            t = (i + .5 * layer) / n
            for side in (-1, 1):
                l = .47 * min(1, .30 + 2.6 * t) * (1 - max(0, t - .62) / .38 * .72) * r.uniform(.94, 1.04)
                a = side * (1.28 - .72 * t + r.normal(0, .025))
                sh = (.60 if layer else .44) + .05 * r.normal() + (.10 if side < 0 else 0)
                c.leaf(.06 + 1.86 * t, .5, a, l, .030 if layer else .034, sh, .3 + .4 * r.uniform(), 0, "long")
    c.line([(0, .5), (1.0, .5), (1.96, .5)], .016, .003, .86, .8, 0)
    c.done(0, 3)


frond()


def twigs(col, row, seed, leaves):
    c = Cell(seed)
    r = c.r

    def grow(x, y, a, l, w, depth):
        px, py = x, y
        for k in range(4):
            a += r.normal(0, .14)
            qx, qy = px + math.cos(a) * l / 4, py + math.sin(a) * l / 4
            c.line([(px, py), (qx, qy)], w, w * .85, .55 + r.normal(0, .08))
            px, py = qx, qy
            w *= .85
            if depth and k:
                for e in (-1, 1):
                    if r.uniform() < .85:
                        grow(px, py, a + e * r.uniform(.35, .75), l * .56, w * .62, depth - 1)
            if leaves and depth < 2:
                for q in range(4):
                    c.leaf(px + r.normal(0, .012), py + r.normal(0, .012), r.uniform(0, math.tau), .045, .021, .35 + .5 * (.9 - py) + r.normal(0, .06), r.uniform(0, 1))
    for i in range(7 if leaves else 5):
        a = -math.pi / 2 + (i - (3 if leaves else 2)) * (.34 if leaves else .42)
        grow(.5 + (i - 2.5) * .012, .97 if leaves else .9, a, .36 if leaves else .42, .0065 if leaves else .009, 2)
    c.done(col, row)


twigs(2, 3, 14, False)
twigs(3, 3, 15, True)


# ---- row 4: ground cover, roots at the bottom edge
def grass(col, row, seed, n, h0, h1, w, seeds=0, flowers=0, curve=.5):
    c = Cell(seed)
    r = c.r
    for i in range(n):
        x = .5 + .33 * r.uniform(-1, 1)
        k = i / n
        # A tuft: tall in the middle, falling to the sides.
        env = 1 - ((x - .5) / .5) ** 2 * .55
        h = r.uniform(h0, h1) * env * (1.0 - .35 * k)
        lean = (x - .5) * .7 + r.normal(0, .16)
        hue = r.uniform(0, 1)
        m = 6
        pts = [(min(.99, max(.01, x + lean * (j / m * .35 + (j / m) ** 2 * curve))), 1.0 - h * (j / m - .12 * (j / m) ** 2 * abs(lean) * 3)) for j in range(m + 1)]
        for j in range(m):
            w0, w1 = w * (1 - (j / m) ** 2), w * (1 - ((j + 1) / m) ** 2)
            (x0, y0), (x1, y1) = pts[j], pts[j + 1]
            sh = .22 + .55 * (1 - y0) / h1 + .1 * k + (hue - .5) * .1
            c.poly([(x0 - w0, y0), (x1 - w1, y1), (x1 + w1, y1), (x0 + w0, y0)], sh, hue)
        x1, y1 = pts[-1]
        if i < seeds:
            for q in range(7):
                c.leaf(x1 + r.normal(0, .006), y1 + q * .012, -math.pi / 2 + r.normal(0, .5), .035, .012, .85, .9)
        if n - i <= flowers:
            y1 = max(y1, .05)
            a0 = r.uniform(0, 6)
            for p in range(6):
                c.leaf(x1, y1, a0 + p * math.tau / 6, .034, .028, .85 + .1 * (p % 2), hue, 255, "petal")
            c.leaf(x1 - .008, y1, 0, .017, .016, .5, .9, 0)
    c.done(col, row)


grass(0, 4, 16, 170, .45, .80, .0065)
grass(1, 4, 17, 120, .65, .97, .0045, seeds=46, curve=.7)
grass(2, 4, 18, 120, .40, .88, .0050, flowers=30)


def fern():
    c = Cell(19)
    r = c.r
    for i in range(9):
        a = -math.pi / 2 + (i - 4) * .33 + r.normal(0, .05)
        l = .80 - .085 * abs(i - 4)
        px, py = .5, .985
        n = 22
        hue = r.uniform(0, 1)
        for k in range(n):
            t = k / n
            a += .035 * (i - 4) / 4 * (1 + t * 2)
            s = .13 * math.sin(math.pi * (t * .86 + .12))
            for e in (-1, 1):
                c.leaf(px, py, a + e * 1.15, s, s * .26, .42 + .35 * (1 - py) + .06 * e + r.normal(0, .03), hue, 0, "long")
            px, py = px + math.cos(a) * l / n, py + math.sin(a) * l / n
    c.done(3, 4)


fern()


# ---- row 5: litter seen from above, narrow leaves, sword leaves, low ground cover
def litter():
    c = Cell(20)
    r = c.r
    for i in range(420):
        a, d = r.uniform(0, math.tau), abs(r.normal(0, .19))
        if d < .47:
            c.leaf(.5 + math.cos(a) * d, .5 + math.sin(a) * d, r.uniform(0, math.tau), .040, .026, .5 + r.normal(0, .16), r.uniform(0, 1))
    c.done(0, 5)


litter()
clump(1, 5, 21, 480, .098, .024, "long", spread=.8, droop=.25)


def swords():
    """A burst of stiff blades for yucca heads."""
    c = Cell(22)
    r = c.r
    for k in range(120):
        a = r.uniform(0, math.tau)
        t = k / 120
        c.leaf(.5, .5, a, .47 * (1 - .45 * t) * r.uniform(.85, 1), .030, .36 + .3 * t - .16 * math.sin(a) + r.normal(0, .05), r.uniform(0, 1), 0, "long")
    c.done(2, 5)


swords()
grass(3, 5, 23, 200, .25, .55, .010, curve=.9)

atlas.save(OUT)
print("wrote", os.path.normpath(OUT), atlas.size)
