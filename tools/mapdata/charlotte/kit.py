"""Mesh building blocks for Charlotte's own geometry. Everything lands in the Soup S under an object key k.
Surfaces are named by material: facade, solid (vertex colour, a = roughness), wash (floodlit; COLOR = light, UV.y 0 at the
lamp .. 1), turf, screen, beacon (COLOR.r = blink phase), neon#rrggbb. col entries are sRGB."""
import math, os, pickle, sys
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [HERE, os.path.join(HERE, "..")]
os.environ["CITY"] = "charlotte"
import numpy as np
import shapely
from shapely import STRtree
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import nearest_points, unary_union
import build_city as bc
import city_mesh as cm
import common

D = pickle.load(open(bc.CACHE + "/c.pkl", "rb")); SOL = pickle.load(open(bc.CACHE + "/solids.pkl", "rb"))["solids"]
HF = bc.Height(D["H"]); NAT = bc.Height(D["H"] + np.load(bc.CACHE + "/cut.npy"))   # NAT: ground before the freeway was dug in
WAYS = D["ways"]; LINES = [LineString(D["X"][w["s"]]) for w in WAYS]; RT = STRtree(LINES); RHW = np.array([w["hw"] for w in WAYS])
FIELDS = {"facade": "uwc", "wash": "uc", "screen": "u", "solid": "c", "beacon": "c"}   # what each material reads; neon and turf need neither
class Soup(cm.Soup):
    def add(s, name, P, N, UV=None, UV2=None, C=None, key=None):
        f = FIELDS.get(name, ""); super().add(name, P, N, UV if "u" in f else None, UV2 if "w" in f else None, C if "c" in f else None, key)
S = Soup(); COL = {}; META = {}
UP = np.array([0, 1.0, 0])

def lin(h): return [int(h[i:i + 2], 16) / 255 for i in (1, 3, 5)]

# The facade shader derives neon, crown and equaliser from the seed in COLOR.a: these are its hashes.
def fr(x): return x - np.floor(x)
def h11(p): p = fr(p * .1031); p *= p + 33.33; p *= p + p; return fr(p)
def h32(x, y):
    q = [fr(x * .1031), fr(y * .1030), fr(x * .0973)]; k = q[0] * (q[1] + 33.33) + q[1] * (q[0] + 33.33) + q[2] * (q[2] + 33.33)
    q = [v + k for v in q]; return [fr((q[0] + q[1]) * q[2]), fr((q[0] + q[2]) * q[1]), fr((q[1] + q[2]) * q[0])]
def seed_for(h, lit=.55, eq=False, cool=True):
    """COLOR.a for a tower without random neon, with a chosen share of lit rooms and, if asked, the equaliser."""
    best, ba = 9e9, .5
    for a in range(3, 253):
        s = a + math.floor(h * 7); rt = h32(s, 71.3)
        e = abs(rt[1] - lit) + (5 if h11(s + 9.4) > .64 else 0) + (3 if rt[2] > .60 else 0) + (3 if (h11(s + 41.9) > .8) != eq else 0) + (2 if (rt[2] > .25) != cool else 0)
        if e < best: best, ba = e, a / 255
    return ba

def v3(p, y): p = np.asarray(p, float); return np.stack([p[..., 0], np.broadcast_to(y, p.shape[:-1]).astype(float), p[..., 1]], -1)
def split(q): return np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]])
def unit(g): return g / np.maximum(np.linalg.norm(g, axis=-1, keepdims=True), 1e-9)
def solid_col(k, T, n): COL.setdefault(k, []).append((np.asarray(T, float), np.broadcast_to(n, (len(T), 3))))
def quad(surf, k, a, b, c, d, n, uv=((0, 0),) * 4, col=None):
    S.add(surf, split(np.array([[a, b, c, d]], float)), np.asarray(n, float), split(np.array([uv], float)), None, col, key=(k, 0))

def walls(k, ring, y0, y1, g, surf, col, uv2=None, collide=False, out=1, v01=False):
    """Vertical faces along a closed ring of xz points. y1 may be per point; g is the ground for the storey grid."""
    c = np.asarray(ring, float); top = np.broadcast_to(y1, len(c)).astype(float); a, b = c[:-1], c[1:]; d = b - a; l = np.hypot(*d.T); m = l > .04
    s = np.concatenate([[0], np.cumsum(l)])[:-1]; a, b, d, l, s, ta, tb = a[m], b[m], d[m], l[m], s[m], top[:-1][m], top[1:][m]
    if len(a) == 0: return
    sign = (1 if shapely.is_ccw(shapely.linearrings(c)) else -1) * out; n = np.stack([d[:, 1], 0 * l, -d[:, 0]], 1) / l[:, None] * sign
    P = np.stack([v3(a, y0), v3(b, y0), v3(b, tb), v3(a, ta)], 1); lo = 0 * s + (0 if v01 else y0 - g)
    ua, ub = (0 * s + 1, 0 * s + 1) if v01 else (ta - g, tb - g)
    U = np.stack([np.stack([s, lo], 1), np.stack([s + l, lo], 1), np.stack([s + l, ub], 1), np.stack([s, ua], 1)], 1)
    S.add(surf, split(P), np.concatenate([n, n]), split(U), uv2, col, key=(k, 0))
    if collide: Q = P.copy(); Q[:, 2:, 1] = np.minimum(Q[:, 2:, 1], y0 + 26); solid_col(k, split(Q), np.concatenate([n, n]))

def cap(k, poly, y, surf, col, uv2=None, n=UP, fn=None, collide=False):
    """Horizontal face, or draped over fn(points)."""
    for p in shapely.get_parts(poly):
        if p.geom_type != "Polygon" or p.area < .05: continue
        _, T = cm.triangulate(np.array([p], object)); f = T.reshape(-1, 2); yy = fn(f) if fn else np.full(len(f), y, float)
        P = v3(f, yy).reshape(-1, 3, 3); nn = np.broadcast_to(n, (len(P), 3))
        if fn: g = np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0]); nn = unit(g * np.where(g[:, 1:2] < 0, -1, 1))
        S.add(surf, P, nn, T, uv2, col, key=(k, 0))
        if collide: solid_col(k, P, nn)

def prism(k, poly, y0, y1, g, surf="facade", col=(.5, .5, .5, .5), style=.9, total=None, roof=True, collide=False, slope=None, bottom=False):
    """Extrusion. slope = (downhill unit vector, drop) tilts the roof; total = height the facade shader should assume."""
    H = total if total is not None else y1 - g; fac = surf == "facade"
    for p in shapely.get_parts(poly):
        if p.geom_type != "Polygon" or p.area < 1: continue
        fn = None
        if slope:
            v = np.array(slope[0]); r = np.array(p.exterior.coords) @ v; lo, hi = r.min(), r.max()
            fn = lambda f, v=v, lo=lo, hi=hi: y1 - slope[1] * np.clip((f @ v - lo) / max(hi - lo, .1), 0, 1)
        for ring, o in [(p.exterior, 1)] + [(i, -1) for i in p.interiors]:
            c = np.array(ring.coords); walls(k, c, y0, fn(c) if fn else y1, g, surf, col, (H, style) if fac else None, collide, o, surf == "wash")
        if roof: cap(k, p, y1, "facade" if fac else "solid", col if fac else (.35, .36, .38, .6), (H, -1) if fac else None, fn=fn)
        if bottom: cap(k, p, y0, "solid", (.3, .3, .32, .8), n=-UP)

def strip(k, poly, y, color, h=.5, off=.18):
    """Neon line round a roof edge."""
    for p in shapely.get_parts(poly.buffer(off, join_style=2)):
        if p.geom_type == "Polygon": walls(k, p.exterior.coords, y - h / 2, y + h / 2, 0, "neon" + color, None)

def block(k, p, u, a, b, y0, y1, surf="solid", col=(.5, .5, .5, .8), collide=False):
    """Box at xz p; u is the axis of half size a, b runs across it."""
    T, N = cm.boxes([(p, u, (-u[1], u[0]), a, b, y0, y1)]); S.add(surf, T, N, np.zeros((len(T), 3, 2)), None, col, key=(k, 0))
    if collide: solid_col(k, T, N)

def beam(k, a, b, w, surf="solid", col=None):
    a, b = np.array(a, float), np.array(b, float); d = unit(b - a); s = unit(np.cross(d, UP if abs(d[1]) < .9 else [1.0, 0, 0])); t = np.cross(s, d); s, t = s * w / 2, t * w / 2; c = [s + t, s - t, -s - t, -s + t]
    for i in range(4): p, q = c[i], c[(i + 1) % 4]; quad(surf, k, a + p, a + q, b + q, b + p, unit(p + q), ((0, 0), (0, 0), (0, 1), (0, 1)), col)

def loft(k, A, B, surf, col, face="up"):
    """Quads between two closed rings of 3D points. col may be one colour per segment. face: up, in or out."""
    P = np.stack([A[:-1], A[1:], B[1:], B[:-1]], 1); T = split(P); g = unit(np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0])); m = T.mean(1) - A.mean(0)
    side = g[:, 1] if face == "up" else (g[:, 0] * m[:, 0] + g[:, 2] * m[:, 2]) * (1 if face == "out" else -1); g = g * np.where(side < 0, -1, 1)[:, None]
    C = np.asarray((1, 1, 1, 1) if col is None else col, float); C = C if C.ndim == 1 else np.repeat(np.concatenate([C, C])[:, None], 3, 1)
    U = np.zeros((len(P), 4, 2)); U[:, 2:, 1] = 1; S.add(surf, T, g, split(U), None, C, key=(k, 0)); return T, g

def frame(poly):
    """Centre, long and short unit axes and half sizes of the minimum rotated rectangle."""
    c = np.array(poly.minimum_rotated_rectangle.exterior.coords); a, b = c[1] - c[0], c[2] - c[1]; la, lb = np.hypot(*a), np.hypot(*b)
    if la < lb: a, b, la, lb = b, a, lb, la
    return c[:4].mean(0), a / la, b / lb, la / 2, lb / 2
def rect(c, u, v, a, b, cut=0.0):
    """Rectangle, or an octagon when cut > 0."""
    p = [(a - cut, b), (a, b - cut), (a, -b + cut), (a - cut, -b), (-a + cut, -b), (-a, -b + cut), (-a, b - cut), (-a + cut, b)] if cut else [(a, b), (a, -b), (-a, -b), (-a, b)]
    return Polygon([np.asarray(c) + np.asarray(u) * x + np.asarray(v) * y for x, y in p])
def road_area(poly, pad=.4):
    """Road space close to a footprint, to be kept free."""
    i = RT.query(poly, predicate="dwithin", distance=12); return unary_union([LINES[j].buffer(RHW[j] + pad, cap_style=2) for j in i]) if len(i) else Polygon()
def ground(poly): c = np.array((poly if poly.geom_type == "Polygon" else poly.convex_hull).exterior.coords); return float(HF(c[:, 0], c[:, 1]).min())
def outline(i): return common.polygon(next(e for e in common.load("buildings") if e["id"] == i))
def beacon(k, p, y, phase): block(k, p, (1.0, 0.0), .45, .45, y, y + .9, "beacon", (phase, 0, 0, 1)); beam(k, (p[0], y - 3, p[1]), (p[0], y, p[1]), .18, "solid", (.3, .3, .32, .6))
