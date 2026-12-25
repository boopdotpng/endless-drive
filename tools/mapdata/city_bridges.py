"""Landmark structures for build_city.py: suspension bridges, trusses, arches, lifts. Dressing only: the road deck exists already."""
import math
import numpy as np
import shapely
from shapely.geometry import Polygon, box
from city_mesh import quads, triangulate

class Kit:
    """Triangles by material in map space."""
    def __init__(s): s.d = {}
    def tri(s, mat, P, N): s.d.setdefault(mat, []).append((np.asarray(P, float), np.asarray(N, float)))
    def beam(s, mat, a, b, w, d=None):
        """Square bars from a to b (arrays of points allowed)."""
        a = np.atleast_2d(np.asarray(a, float)); b = np.atleast_2d(np.asarray(b, float)); a, b = np.broadcast_arrays(a, b); d = d or w
        u = b - a; l = np.linalg.norm(u, axis=1); k = l > .01; a, b, u, l = a[k], b[k], u[k], l[k]
        if len(a) == 0: return
        u = u / l[:, None]; ref = np.where(np.abs(u[:, 1:2]) > .9, [[1., 0, 0]], [[0, 1., 0]]); v = np.cross(u, ref); v /= np.linalg.norm(v, axis=1)[:, None]; t = np.cross(v, u)
        for x, y in ((v * w / 2, t * d / 2), (-v * w / 2, t * d / 2), (t * d / 2, v * w / 2), (-t * d / 2, v * w / 2)):
            n = x / np.linalg.norm(x, axis=1)[:, None]; s.tri(mat, quads(np.stack([a + x - y, b + x - y, b + x + y, a + x + y], 1)), np.concatenate([n, n]))
    def prism(s, mat, poly, at3, nrm, depth):
        """Extrude a 2D polygon by +-depth/2 along nrm. at3(p2) maps (n,2) to (n,3)."""
        nrm = np.asarray(nrm, float); ix, T = triangulate(np.array([poly], object)); P = at3(T.reshape(-1, 2)).reshape(-1, 3, 3)
        for sg in (1, -1): s.tri(mat, P + nrm * sg * depth / 2, np.broadcast_to(nrm * sg, (len(P), 3)))
        p = shapely.geometry.polygon.orient(poly, 1)
        for r in [p.exterior] + list(p.interiors):
            c = np.array(r.coords); d = np.diff(c, axis=0); a, b = at3(c[:-1]), at3(c[1:]); n2 = np.stack([d[:, 1], -d[:, 0]], 1); n = at3(n2) - at3(0 * n2); n /= np.maximum(np.linalg.norm(n, axis=1), 1e-9)[:, None]; h = nrm * depth / 2
            s.tri(mat, quads(np.stack([a - h, b - h, b + h, a + h], 1)), np.concatenate([n, n]))
    def bulbs(s, mat, P, r):
        P = np.atleast_2d(P); o = np.array([[1, 0, 0], [0, 0, 1], [-1, 0, 0], [0, 0, -1]], float) * r
        for y in (1, -1):
            for i in range(4):
                a, b = o[i], o[(i + 1) % 4]; n = a + b + [0, y * r, 0]; s.tri(mat, np.stack([P + a, P + b, P + [0, y * r, 0]], 1), np.broadcast_to(n / np.linalg.norm(n), (len(P), 3)))

class Deck:
    """Straight frame along a bridge: t along, l across, with deck height and edges read from the solved road."""
    def __init__(s, D, ids, mid, reach):
        X, y, hw = D["X"][ids], D["y"][ids], D["shw"][ids]; m = np.hypot(*(X - mid).T) < reach
        if m.sum() < 4: m = np.ones(len(X), bool)
        c = X[m].mean(0); _, _, vt = np.linalg.svd(X[m] - c); s.u = vt[0]
        if abs(s.u[1]) > abs(s.u[0]): s.u = s.u * -np.sign(s.u[1])        # positive t = north
        elif s.u[0] < 0: s.u = -s.u                                       # or east
        s.v = np.array([-s.u[1], s.u[0]]); t, l = (X - c) @ s.u, (X - c) @ s.v; q = m & (np.abs(l) < 30)
        s.lo, s.hi = float((l[q] - hw[q]).min()), float((l[q] + hw[q]).max()); mc = (s.lo + s.hi) / 2; s.w = (s.hi - s.lo) / 2; s.c = c + s.v * mc; off = float((mid - s.c) @ s.u); s.c = s.c + s.u * off; t = t - off
        k = np.abs(l - mc) < s.w + 3; s.tt, s.yy = [], []
        for x in np.arange(t.min(), t.max(), 8.0):
            j = k & (np.abs(t - x) < 9)
            if j.any(): s.tt.append(x); s.yy.append(y[j].mean())
        o = np.argsort(l[q]); g = np.diff(l[q][o]); s.gap = None; i = int(g.argmax()) if len(g) else 0
        if len(g) and g[i] > 5: s.gap = (float(l[q][o][i] + hw[q][o][i]) - mc, float(l[q][o][i + 1] - hw[q][o][i + 1]) - mc)
    def y(s, t): return np.interp(t, s.tt, s.yy)
    def p(s, t, l, y): t, l, y = np.broadcast_arrays(np.asarray(t, float), l, y); return np.stack([s.c[0] + s.u[0] * t + s.v[0] * l, y, s.c[1] + s.u[1] * t + s.v[1] * l], -1)
    def n(s): return np.array([s.u[0], 0, s.u[1]])

def suspension(K, F, b):
    span, side, top, style = b["span"], b["side"], b["top"], b["style"]; W = F.w + 1.5; m = "steel_" + b.get("steel", "grey"); ends = (-span / 2 - side[0], span / 2 + side[1])
    for l in (-W, W):
        T = np.concatenate([np.linspace(ends[0], -span / 2, 14), np.linspace(-span / 2, span / 2, 45)[1:], np.linspace(span / 2, ends[1], 14)[1:]]); mid = float(F.y(0)) + 3.0; c = mid + (top - mid) * (T / (span / 2)) ** 2
        for e, a in ((-1, ends[0]), (1, ends[1])):
            k = T * e > span / 2; f = (np.abs(T[k]) - span / 2) / abs(abs(a) - span / 2); y1 = float(F.y(a)) + .5; c[k] = top + (y1 - top) * f - 9 * f * (1 - f)
        P = F.p(T, l, c); K.beam("cable", P[:-1], P[1:], .75)
        h = np.arange(ends[0] + 12, ends[1] - 6, 12.0); h = h[np.abs(np.abs(h) - span / 2) > 6]; cy = np.interp(h, T, c); dy = F.y(h); k = cy > dy + 1.2; K.beam("cable", F.p(h[k], l, cy[k]), F.p(h[k], l, dy[k] - .6), .12); K.bulbs("bulb", F.p(h, l, cy + .75), .34)
        if style == "stone":                   # the diagonal stays that make the web
            for e in (-1, 1):
                for g in (-1, 1):
                    d = np.arange(12, 122, 11.0); t0 = e * span / 2; K.beam("cable", F.p(t0 + g * 1.5, l, np.full(len(d), top - 1)), F.p(t0 + g * d, l, F.y(t0 + g * d)), .09)
        if b.get("truss", 0):
            t = np.arange(ends[0], ends[1], 9.0); y0 = F.y(t); H = b["truss"]
            for o in (0.0, H): K.beam(m, F.p(t[:-1], l, y0[:-1] + o - .3), F.p(t[1:], l, y0[1:] + o - .3), .4)
            K.beam(m, F.p(t, l, y0 - .3), F.p(t, l, y0 + H - .3), .28); up = np.arange(len(t) - 1) % 2; K.beam(m, F.p(t[:-1], l, y0[:-1] - .3 + H * up), F.p(t[1:], l, y0[1:] - .3 + H * (1 - up)), .24)
    for e in (-1, 1):
        t = e * span / 2; yd = float(F.y(t)); base = -3.0; f = lambda p, t=t: F.p(t, p[:, 0], p[:, 1]); K.bulbs("beacon", F.p([t, t], [-W, W], top + (4.6 if style == "stone" else 2.2)), .7)
        if style == "stone":                   # two pointed portals in a masonry tower
            g = F.gap or (-1.2, 1.2); g = (min(g[0], -1.2), max(g[1], 1.2)); q = box(-W - 3.2, base, W + 3.2, top + 1.0); k = np.linspace(0, 1, 9)[1:]
            for a, c in ((-F.w - .35, g[0] + .4), (g[1] - .4, F.w + .35)):
                r = c - a; s = yd + 17.0; L = [(r * .5 * (1 - math.cos(x * 1.05)) / (1 - math.cos(1.05)), s + r * .95 * math.sin(x * 1.05) / math.sin(1.05)) for x in k]
                q = q.difference(Polygon([(a, yd - 1.2), (a, s)] + [(a + x, y) for x, y in L] + [(c - x, y) for x, y in L[::-1][1:]] + [(c, s), (c, yd - 1.2)]).buffer(0))
            for part in shapely.get_parts(q): K.prism("stone", part, f, F.n(), 9.0)
            K.prism("stone", box(-W - 4.4, top + 1.0, W + 4.4, top + 3.4), f, F.n(), 11.0); K.prism("stone", box(-W - 4.0, base, W + 4.0, 6.0), f, F.n(), 13.0); continue
        D2 = 5.5 if style == "steel" else 9.0; lw = 1.8 if style == "steel" else 1.3
        for l in (-W, W):
            o = np.sign(l)
            for dt in (-D2 / 2, D2 / 2): K.beam(m, F.p(t + dt, l + o * 1.6, base), F.p(t + dt * .8, l + o * .4, top), lw)
            ys = np.arange(4, top - 7, 7.5); K.beam(m, F.p(t - D2 / 2, l + o, ys), F.p(t + D2 / 2, l + o, ys + 7.5), .5); K.beam(m, F.p(t + D2 / 2, l + o, ys), F.p(t - D2 / 2, l + o, ys + 7.5), .5)
            K.prism("stone", box(l - 5, -4, l + 5, 5.5), f, F.n(), 16.0)
        lv = list(np.linspace(yd + 9, top - 1.5, b.get("braces", 4)))
        for y in lv + [yd - 2.2]:
            for dt in (-D2 / 2, D2 / 2): K.beam(m, F.p(t + dt, -W, y), F.p(t + dt, W, y), 1.3)
        for y0, y1 in zip(lv, lv[1:]):
            for dt in (-D2 / 2, D2 / 2): K.beam(m, F.p(t + dt, -W, y0), F.p(t + dt, W, y1), .7); K.beam(m, F.p(t + dt, W, y0), F.p(t + dt, -W, y1), .7)
        K.beam(m, F.p(t, -W - 1.5, top), F.p(t, W + 1.5, top), 2.4, 2.0)
    if style == "stone" and F.gap and F.gap[1] - F.gap[0] > 1.5:       # raised promenade between the carriageways
        t = np.arange(ends[0] + 10, ends[1] - 10, 8.0); y = F.y(t) + 3.4; w = min((F.gap[1] - F.gap[0]) / 2 - .4, 2.0); c = sum(F.gap) / 2; k = np.abs(np.abs(t[:-1] + 4) - span / 2) > 9; a, z, ya, yz = t[:-1][k], t[1:][k], y[:-1][k], y[1:][k]
        P = np.stack([F.p(a, c - w, ya), F.p(z, c - w, yz), F.p(z, c + w, yz), F.p(a, c + w, ya)], 1); n = np.zeros((2 * len(a), 3)); n[:, 1] = 1; K.tri("wood", quads(P), n); K.tri("wood", quads(P - [0, .25, 0]), -n); K.beam("cable", F.p(t, c, y), F.p(t, c, y - 4.2), .5)
        for l in (c - w, c + w): K.beam("cable", F.p(t[:-1], l, y[:-1] + 1.1), F.p(t[1:], l, y[1:] + 1.1), .07); K.beam("cable", F.p(t, l, y), F.p(t, l, y + 1.1), .06)

def truss(K, F, b):
    """Through truss whose top chord height follows b['profile'] [(t, height above deck)]."""
    m = "steel_" + b.get("steel", "grey"); pt = np.array(b["profile"], float); step = b.get("step", 11.0); t = np.arange(pt[0, 0], pt[-1, 0] + .1, step); H = np.interp(t, pt[:, 0], pt[:, 1]); y = F.y(t); W = F.w + .9; th = b.get("bar", .55)
    for l in (-W, W):
        for o in (H, 0 * H - .6): K.beam(m, F.p(t[:-1], l, y[:-1] + o[:-1]), F.p(t[1:], l, y[1:] + o[1:]), th * 1.3)
        K.beam(m, F.p(t, l, y - .6), F.p(t, l, y + H), th * .8); u = np.arange(len(t) - 1) % 2; K.beam(m, F.p(t[:-1], l, y[:-1] - .6 + (H[:-1] + .6) * u), F.p(t[1:], l, y[1:] - .6 + (H[1:] + .6) * (1 - u)), th * .7); K.bulbs("bulb", F.p(t, l, y + H + .7), .26)
    k = H > 6.5; K.beam(m, F.p(t[k], -W, y[k] + H[k]), F.p(t[k], W, y[k] + H[k]), th * .8); q = np.nonzero(k[:-1] & k[1:])[0]; K.beam(m, F.p(t[q], -W, y[q] + H[q]), F.p(t[q + 1], W, y[q + 1] + H[q + 1]), th * .4)
    for tt, up in b.get("piers", []):
        yd = float(F.y(tt))
        for l in (-W, W):
            K.prism("stone", box(l - 2.2, -4, l + 2.2, yd - 1.0), lambda p, tt=tt: F.p(tt, p[:, 0], p[:, 1]), F.n(), 5.0)
            if up: K.beam(m, F.p(tt, l, yd), F.p(tt, l, yd + up), th * 2.6); K.beam(m, F.p(tt, l, yd + up), F.p(tt, l, yd + up + 9), th); K.bulbs("beacon", F.p(tt, l, yd + up + 9.5), .6)

def arch(K, F, b):
    m = "steel_" + b.get("steel", "grey"); W = F.w * .8
    for a, c in b["arches"]:
        t = np.linspace(a, c, 25); f = 1 - ((t - (a + c) / 2) / ((c - a) / 2)) ** 2; y0 = b.get("spring", 7.0); y = y0 + (F.y((a + c) / 2) - 2.4 - y0) * f; yd = F.y(t) - .8
        for l in (-W, 0, W): K.beam(m, F.p(t[:-1], l, y[:-1]), F.p(t[1:], l, y[1:]), 1.1, 1.8); k = yd > y + 1; K.beam(m, F.p(t[k], l, y[k]), F.p(t[k], l, yd[k]), .5)
        for tt in (a, c): K.prism("stone", box(-W - 2, -4, W + 2, max(y0 + 2, float(F.y(tt)) - .9)), lambda p, tt=tt: F.p(tt, p[:, 0], p[:, 1]), F.n(), 7.0)

def lift_towers(K, F, b):
    m = "steel_" + b.get("steel", "grey"); W = F.w + 1.6; top = b["top"]
    for t in (-b["span"] / 2, b["span"] / 2):
        yd = float(F.y(t))
        for l in (-W, W):
            for dt in (-3.5, 3.5): K.beam(m, F.p(t + dt, l, -3), F.p(t + dt * .8, l, top), 1.0)
            ys = np.arange(3, top - 7, 7.0); K.beam(m, F.p(t - 3.3, l, ys), F.p(t + 3.3, l, ys + 7), .4); K.beam(m, F.p(t + 3.3, l, ys), F.p(t - 3.3, l, ys + 7), .4); K.bulbs("beacon", F.p(t, l, top + 1), .5)
        for y in np.linspace(yd + 7.5, top, 5):
            for dt in (-3, 3): K.beam(m, F.p(t + dt, -W, y), F.p(t + dt, W, y), .9)

KIND = dict(suspension=suspension, truss=truss, arch=arch, lift=lift_towers)

def crown(K, x, z, y, kind, size, h, neon):
    """Rooftop signature for a landmark tower."""
    q = lambda s, yy: np.array([[x + s, yy, z + s], [x - s, yy, z + s], [x - s, yy, z - s], [x + s, yy, z - s]])
    def tier(s0, s1, y0, y1, mat):
        a, b = q(s0, y0), q(s1, y1)
        for i in range(4): j = (i + 1) % 4; c = (a[i] + a[j]) / 2 - [x, y0, z]; n = np.array([c[0], (s0 - s1) * .3, c[2]]); n /= np.linalg.norm(n); K.tri(mat, quads(np.array([[a[i], a[j], b[j], b[i]]])), [n, n])
    if kind == "spire": tier(size, size * .7, y, y + h * .16, "stone"); tier(size * .7, size * .35, y + h * .16, y + h * .3, "flood"); tier(size * .3, .3, y + h * .3, y + h, "steel_grey"); K.bulbs("beacon", [[x, y + h, z]], .9)
    elif kind == "deco":
        s, yy = size, y
        for i in range(6): tier(s, s * .72, yy, yy + h * .1, "steel_bright" if i % 2 == 0 else "flood"); yy += h * .1; s *= .72
        tier(s, .2, yy, y + h, "steel_bright")
    elif kind == "mast": K.beam("steel_grey", [x, y, z], [x, y + h, z], size * .3); K.bulbs("beacon", [[x, y + h, z]], 1.0)
    elif kind == "pyramid": tier(size, .3, y, y + h, "copper"); K.bulbs("bulb", [[x, y + h, z]], .8)
