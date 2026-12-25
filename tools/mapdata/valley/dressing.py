"""Everything that stands on the Valley's ground: homes for HouseKit, shops, trees, poles, wires, lights, cars.
Usage: tools/.venv/bin/python tools/mapdata/valley/dressing.py    (after era.py and build.py)
Writes data/valley/dress.bin + dress.json, one zstd blob of named arrays per 256 m tile, read by src/worlds/valley/dress.gd.
  p.<kind>  float32 rows of 16: MultiMesh transform (12) and custom data (tint rgb, seed), relative to the tile corner
  homes / homes_poly   float32 rows of 20 (HF below) and flat x, z pairs
  <surface>.v n u w c i   triangles for the shop shader and signs;  wire.v  float32 rows of 7: a, b, sag
  col.<cx>_<cz>  collision triangles per 128 m cell;  h  65 x 65 heights every 4 m;  lamps  x, y, z, warmth"""
import os, pickle, sys
from collections import defaultdict
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [HERE, os.path.join(HERE, "..")]
from common import *
import shapely
from shapely import STRtree
from shapely.affinity import scale
import city_mesh as cm
from city_props import xform, yaw_of
from signs import INDEX, S as SIGNS
TILE = 256.0; KERB = .12
D = pickle.load(open(CACHE + "/c.pkl", "rb")); H = D["H"]; X = D["X"]; WAYS = D["ways"]; NEAR = np.load(CACHE + "/near.npy")
NZ, NX = H.shape; rng = np.random.default_rng(88)

def grid(g, x, z):
    """Same triangles as the baked ground."""
    a = np.clip((np.asarray(x, float) - GRID[0]) / 4, 0, NX - 1.001); b = np.clip((np.asarray(z, float) - GRID[1]) / 4, 0, NZ - 1.001); i, j = a.astype(int), b.astype(int); u, v = a - i, b - j
    p, q, r, s = g[j, i], g[j, i + 1], g[j + 1, i], g[j + 1, i + 1]; return np.where(u >= v, p + u * (q - p) + v * (s - q), p + v * (r - p) + u * (s - r))
def HF(x, z): return grid(H, x, z)
def hh(s, k=0):
    import zlib; return zlib.crc32(f"{s}/{k}".encode()) / 2 ** 32

ERA = pickle.load(open(CACHE + "/era.pkl", "rb"))
# Real corridors win over footprints that lean into them.
C = np.array([(b["g"].centroid.x, b["g"].centroid.y) for b in ERA]); inside = (abs(C[:, 0]) < 3300) & (abs(C[:, 1]) < 2790)
SOLID = [b for b, k in zip(ERA, inside) if b["h"] > 0 and k]; LOTS = [b for b, k in zip(ERA, inside) if b["h"] == 0 and k]
def lane_points():
    """Every lane's centre line, a point a metre or so, with its height: nothing solid may stand on these."""
    from backdrop import read
    a = read(OUT + "/lanes", "lanes"); st = np.frombuffer(a["start"], "<i4"); P = np.frombuffer(a["points"], "<f4").reshape(-1, 3).astype(float); k = np.ones(len(P) - 1, bool); k[st[1:-1] - 1] = False; p, q = P[:-1][k], P[1:][k]; n = np.maximum(np.hypot(*(q - p)[:, [0, 2]].T) // 1.2, 1).astype(int); i = np.repeat(np.arange(len(p)), n); t = (np.arange(len(i)) - np.repeat(np.cumsum(n) - n, n)) / n[i]; return p[i] + (q[i] - p[i]) * t[:, None]
LANE = lane_points(); LT = STRtree(shapely.points(LANE[:, [0, 2]]))
def fits(g):
    q = shapely.get_coordinates(shapely.segmentize(g.exterior, 2.5))
    return float(grid(NEAR, q[:, 0], q[:, 1]).min()) > .35 and not len(LT.query(g, predicate="dwithin", distance=1.6))
def settle(b):
    """Footprints that lean into a street pull back from it; hopeless ones go."""
    for k in (1.0, .94, .86, .76, .62):
        g = scale(b["g"], k, k, origin="centroid")
        if fits(g): b["g"] = g; return True
    return False
n0 = len(SOLID); SOLID = [b for b in SOLID if settle(b)]; log("buildings in the way of a street:", n0 - len(SOLID))
BT = STRtree([b["g"] for b in SOLID]); LAND = load("land"); GREEN, TREES, POOLS, RIVER, FIELDS = [], [], [], [], []
for e in LAND:
    t = e.get("tags", {})
    if e["type"] == "node": t.get("natural") == "tree" and TREES.append(proj(e["lon"], e["lat"])); continue
    if t.get("natural") == "tree_row": L = LineString(line(e)); TREES += [L.interpolate(s).coords[0] for s in np.arange(0, L.length, 9)]; continue
    g = polygon(e)
    if g is None: continue
    if t.get("leisure") == "swimming_pool": POOLS.append(g)
    elif t.get("leisure") in ("park", "golf_course"): GREEN.append(g)
    elif t.get("leisure") == "pitch": FIELDS.append((g, t.get("sport", "")))
    elif t.get("riverbed") == "concrete": RIVER.append(g)
GREENU = shapely.unary_union(GREEN); GT = STRtree(GREEN); PARKG = GREENU.buffer(0); shapely.prepare(PARKG)
DECK = X[(D["h"] > .5)]; DT = STRtree(shapely.points(DECK))

def off_lanes(p, r=2.0): return not len(LT.query(shapely.Point(p), predicate="dwithin", distance=r))
def clear(q, road=.6, wall=1.0):
    """Mask of points clear of roads, decks and walls."""
    q = np.asarray(q, float); ok = (grid(NEAR, q[:, 0], q[:, 1]) > road) & (np.abs(q[:, 0]) < 3300) & (np.abs(q[:, 1]) < 2790); P = shapely.points(q)
    ok[BT.query(P, predicate="dwithin", distance=wall)[0]] = False
    ok[LT.query(P, predicate="dwithin", distance=1.7 + min(wall, 1.0) * .4)[0]] = False
    if len(DECK): ok[DT.query(P, predicate="dwithin", distance=13.0)[0]] = False
    return ok

class Out:
    def __init__(s): s.t = defaultdict(lambda: defaultdict(list)); s.soup = cm.Soup(); s.n = defaultdict(int)
    def key(s, x, z): return int(np.floor(x / TILE)), int(np.floor(z / TILE))
    def prop(s, kind, x, z, yaw=0.0, sx=1.0, sy=None, tint=(1, 1, 1), y=None, seed=None):
        k = s.key(x, z); y = float(HF(x, z)) if y is None else y; s.n[kind] += 1
        s.t[k]["p." + kind].append(xform((x - k[0] * TILE, y, z - k[1] * TILE), yaw, sx, sy or sx, sx, extra=(*tint, rng.random() if seed is None else seed)))
    def row(s, name, x, z, r): s.t[s.key(x, z)][name].append(r)
O = Out(); COL = []

# ------------------------------------------------------------------ streets
def walk(w, step, start=0.0):
    """Points along a way: (xz, unit direction)."""
    P = X[w["s"]]; d = np.hypot(*np.diff(P, axis=0).T); t = np.concatenate([[0], np.cumsum(d)]); q = np.arange(start, t[-1], step)
    if len(q) == 0: return np.zeros((0, 2)), np.zeros((0, 2))
    f = lambda u: np.stack([np.interp(u, t, P[:, 0]), np.interp(u, t, P[:, 1])], 1); v = f(np.minimum(q + 1.5, t[-1])) - f(np.maximum(q - 1.5, 0)); return f(q), v / np.maximum(np.hypot(*v.T), 1e-6)[:, None]
CARS = [(.72, .68, .58), (.55, .1, .08), (.9, .89, .85), (.2, .28, .42), (.45, .32, .18), (.62, .55, .3), (.3, .4, .32), (.12, .12, .13), (.55, .58, .62), (.75, .5, .25)]

def streets():
    names = defaultdict(list)
    for w in WAYS: names[w["name"] or str(w["id"])].append(w)
    wires = 0
    for nm, L in names.items():
        c = min(w["cls"] for w in L); P = np.concatenate([X[w["s"]] for w in L]); alt = float(np.median(HF(P[:, 0], P[:, 1]))); hill = alt > 62; r = hh(nm)
        if c in (0, 5): continue
        # One kind of street tree per street, the way tracts were planted.
        if hill: tree = "oak" if r < .3 else "euca" if r < .5 else "cypress" if r < .6 else None; gap = 26.0
        elif c <= 3: tree = "palm" if r < .55 else "ficus"; gap = 24.0
        else: tree = "palm" if r < .34 else "jacaranda" if r < .56 else "ficus" if r < .8 else "queen" if r < .9 else None; gap = 13.5 if r < .34 else 15.0
        if "Mulholland" in nm: tree = None
        poles = (hh(nm, 1) < (.55 if c >= 3 else .4)) and "Mulholland" not in nm; side0 = 1 if hh(nm, 2) < .5 else -1; mul = "Mulholland" in nm
        for w in L:
            if w["br"]: continue
            hw = w["hw"]
            if tree:
                for side in (1, -1):
                    q, d = walk(w, gap, 7 + 3 * side)
                    if len(q) == 0: continue
                    n = np.stack([-d[:, 1], d[:, 0]], 1) * side; p = q + n * (hw + (1.5 if tree in ("palm", "queen") else 2.2)); ok = clear(p, 1.0, 1.2) & (rng.random(len(p)) < (.93 if tree == "palm" else .72))
                    for a in p[ok]: k = rng.uniform(.82, 1.12); O.prop(tree, a[0], a[1], rng.uniform(0, 6.28), k, k * rng.uniform(.9, 1.15))
            if poles:
                q, d = walk(w, 42.0, 12.0)
                if len(q):
                    n = np.stack([-d[:, 1], d[:, 0]], 1) * side0; p = q + n * (hw + 1.0); ok = clear(p, .55, .4); last = None
                    for a, v, k in zip(p, d, ok):
                        if not k: last = None; continue
                        y = float(HF(*a)); O.prop("pole", a[0], a[1], yaw_of(v), 1.0)
                        if last is not None and np.hypot(*(a - last[0])) < 62:
                            b, yb, vb = last; t = O.key(*a); org = np.array([t[0] * TILE, 0, t[1] * TILE])
                            for off, hgt in ((-1.05, 10.35), (0.0, 10.7), (1.05, 10.35), (.12, 7.9), (.12, 7.3)):
                                f = lambda s, u, yy: np.array([s[0] - u[1] * off, yy + hgt, s[1] + u[0] * off]) - org
                                O.t[t]["wire"].append([*f(b, vb, yb), *f(a, v, y), (1.1 if hgt > 9 else 1.5) * rng.uniform(.8, 1.2)]); wires += 1
                        last = (a, y, v)
            # Sodium cobra heads.
            step = 44.0 if c <= 3 else 62.0
            if not (hill and c == 4) or hh(nm, 5) < .5:
                q, d = walk(w, step, 20.0)
                for i, (a, v) in enumerate(zip(q, d)):
                    side = -side0 if c > 2 else (1 if i % 2 else -1)
                    if mul and i % 3: continue
                    p = a + np.array([-v[1], v[0]]) * side * (hw + .8)
                    if clear(p[None], .35, .3)[0]:
                        f = -np.array([-v[1], v[0]]) * side; O.prop("light", p[0], p[1], yaw_of(f)); y = float(HF(*p)); O.row("lamps", p[0], p[1], [p[0] + f[0] * 2.2, y + 8.3, p[1] + f[1] * 2.2, 1.0])
            # Parked cars at the kerb on the flats.
            if not hill and c == 4 and hw > 5.2:
                for side in (1, -1):
                    q, d = walk(w, 7.2, 11.0)
                    if len(q) == 0: continue
                    n = np.stack([-d[:, 1], d[:, 0]], 1) * side; p = q + n * (hw - 1.15); m = rng.random(len(p)) < .16 + .14 * hh(nm, 7)
                    j = grid(NEAR, *(q + n * (hw + 2.5)).T) > .8; m &= j                  # not across a side street
                    for a, v in zip(p[m], d[m] * side): O.prop(("sedan", "wagon", "van", "coupe")[int(rng.choice(4, p=[.42, .22, .14, .22]))], a[0], a[1], yaw_of(v), 1.0, tint=CARS[int(rng.integers(10))])
            # Guard rail where the hillside falls away.
            if hill and c <= 4:
                for side in (1, -1):
                    q, d = walk(w, 3.81, 6.0)
                    if len(q) == 0: continue
                    n = np.stack([-d[:, 1], d[:, 0]], 1) * side; p = q + n * (hw + 1.1); o = q + n * (hw + 13); drop = HF(p[:, 0], p[:, 1]) - HF(o[:, 0], o[:, 1]); near = grid(NEAR, *(q + n * (hw + 2.2)).T)
                    b = STRtree(shapely.points(p)); ok = clear(p, .8, 2.5) & (near > 1.6) & (grid(NEAR, o[:, 0], o[:, 1]) > 5); m = ok & (drop > (2.6 if mul or c < 4 else 4.0))
                    for a, v in zip(p[m], d[m]): O.prop("rail", a[0], a[1], yaw_of(v))
                    # Retaining wall on the uphill side: a run of cast panels stepped with the road.
                    p = q + n * (hw + 1.9); o = q + n * (hw + 11); rise = HF(o[:, 0], o[:, 1]) - HF(q[:, 0], q[:, 1]); m = clear(p, 1.3, .8) & (rise > 3.0) & (grid(NEAR, *(q + n * (hw + 3.2)).T) > 2.6)
                    for a, v, u in zip(p[m], d[m], rise[m]): O.prop("wall", a[0], a[1], yaw_of(v), 1.0, float(np.clip(u * .42, .9, 2.8)))
    log("wires", wires)

_f = [w for w in WAYS if w["cls"] == 0]; TI = np.concatenate([w["s"] for w in _f]); TS = np.concatenate([[id(w)] * len(w["s"]) for w in _f]); TWIN = STRtree(shapely.points(X[TI]))
def freeways():
    """Gantries over the lanes, light masts, eucalyptus and oleander on the banks."""
    n = 0
    for w in WAYS:
        if w["cls"] not in (0, 5) or w["br"]: continue
        for side in (1, -1):
            q, d = walk(w, 15.0, 5.0)
            if len(q) == 0: continue
            nn = np.stack([-d[:, 1], d[:, 0]], 1) * side; p = q + nn * (w["hw"] + 5.5 + 5 * rng.random(len(q)))[:, None]; ok = clear(p, 3.5, 2.0)
            for a in p[ok & (rng.random(len(p)) < .5)]: O.prop("euca" if rng.random() < .45 else "shrub", a[0], a[1], rng.uniform(0, 6.28), rng.uniform(.8, 1.4))
        # Concrete barriers: one down the middle, one along each open edge. Decks bring their own.
        q, d = walk(w, 3.9, 2.0); nn = np.stack([-d[:, 1], d[:, 0]], 1); tw = TWIN.query(shapely.points(q), predicate="dwithin", distance=2 * w["hw"] + 3.0) if len(q) else [[], []]
        mate = {}
        for i, j in zip(*tw):
            v = X[TI[j]] - q[i]; side = v @ nn[i]; along = abs(v @ d[i])
            if TS[j] != id(w) and side < -w["hw"] and along < 5 and (i not in mate or side > mate[i]): mate[i] = side
        for i, (a, v, n0) in enumerate(zip(q, d, nn)):
            if len(DECK) and len(DT.query(shapely.Point(a), predicate="dwithin", distance=5.0)): continue
            for side in (-1, 1):
                if side < 0 and i in mate and w["cls"] == 0:
                    if v[0] + v[1] * .1 < 0: continue        # the other carriageway sets it
                    p = a + n0 * mate[i] / 2
                else:
                    p = a + n0 * side * (w["hw"] + .3)
                    if float(grid(NEAR, *(a + n0 * side * (w["hw"] + 2.6)))) < 1.9 or float(grid(NEAR, *p)) < -.6: continue
                if not (off_lanes(p, 2.1) and off_lanes(p + v * 1.9, 1.8) and off_lanes(p - v * 1.9, 1.8)): continue
                O.prop("krail", p[0], p[1], yaw_of(v)); COL.append(box_tris(p, v, n0, 1.96, .2, float(HF(*p)) - .3, float(HF(*p)) + 1.0))
        if w["cls"] == 0:
            q, d = walk(w, 60.0, 30.0)
            for a, v in zip(q, d):
                p = a + np.array([-v[1], v[0]]) * (w["hw"] + 1.0)
                if clear(p[None], .4, .3)[0]: f = np.array([v[1], -v[0]]); O.prop("light", p[0], p[1], yaw_of(f), 1.25); y = float(HF(*p)); O.row("lamps", p[0], p[1], [p[0] + f[0] * 2.7, y + 10.4, p[1] + f[1] * 2.7, 1.0])
            q, d = walk(w, 1.0); L = len(q)
            if L > 420:
                for at, sg in ((L // 3, "Ventura Fwy" if "Ventura" in w["name"] else "San Diego Fwy"),):
                    a, v = q[at], d[at]; gantry(a, v, w["hw"], [sg, "NEXT EXIT 1/2 MILE"]); n += 1
    log("gantries", n)

# ------------------------------------------------------------------ shops, signs
def quad(name, c4, n, uv, uv2, col): 
    c4 = np.asarray(c4, float)[None]; O.soup.add(name, cm.quads(c4), n, np.stack([np.array(uv)[[0, 1, 2]], np.array(uv)[[0, 2, 3]]]), uv2, col); 
def slab(c, u, hu, v, hv, y0, y1, kind, col, seed=0.5, top=None, bottom=False):
    """Upright box, c centre xz, u and v unit axes with half sizes."""
    c, u, v = map(np.asarray, (c, u, v)); e = [(u, v, hu, hv), (-u, -v, hu, hv), (v, -u, hv, hu), (-v, u, hv, hu)]
    for n, t, dn, dt in e:
        t = np.array([n[1], -n[0]]); a, b = c + n * dn - t * dt, c + n * dn + t * dt; quad("shop", [(a[0], y0, a[1]), (b[0], y0, b[1]), (b[0], y1, b[1]), (a[0], y1, a[1])], [n[0], 0, n[1]], [(0, 0), (2 * dt, 0), (2 * dt, y1 - y0), (0, y1 - y0)], [kind, seed], [*col, 1])
    k = [c - u * hu - v * hv, c + u * hu - v * hv, c + u * hu + v * hv, c - u * hu + v * hv]; quad("shop", [(p[0], y1, p[1]) for p in k], [0, 1, 0], [tuple(p) for p in k], [kind if top is None else top, seed], [*col, 1])
    if bottom: quad("shop", [(p[0], y0, p[1]) for p in k], [0, -1, 0], [tuple(p) for p in k], [bottom, seed], [*col, 1])
def panel(a, b, y0, y1, n, name, glow=1.0):
    """Sign panel from a to b, left to right for the viewer."""
    i = INDEX[name]; u0, v0 = i % 4 / 4, i // 4 / 16; e = .0012; rt = np.array([n[1], -n[0]])
    if (np.asarray(b) - a) @ rt < 0: a, b = b, a
    quad("vsign", [(a[0], y0, a[1]), (b[0], y0, b[1]), (b[0], y1, b[1]), (a[0], y1, a[1])], [n[0], 0, n[1]], [(u0 + e, v0 + 1 / 16 - e), (u0 + .25 - e, v0 + 1 / 16 - e), (u0 + .25 - e, v0 + e), (u0 + e, v0 + e)], [glow, rng.random()], [1, 1, 1, 1])
def gantry(p, d, hw, names):
    n = np.array([-d[1], d[0]]); y = float(HF(*p)); g = (.45, .46, .47)
    for s in (1, -1): slab(p + n * s * (hw + 1.2), d, .22, n, .22, y - .5, y + 7.6, 0, g)
    slab(p, d, .18, n, hw + 1.3, y + 6.9, y + 7.3, 0, g, bottom=0.0)
    for i, nm in enumerate(names): c = p - d * .4 + n * (hw * (-.45 + .9 * i)); w = min(4.6, hw * .42); panel(c - n * w, c + n * w, y + 5.7, y + 5.7 + w * .5, -d, nm, .5); slab(c + d * .08, d, .05, n, w, y + 5.7, y + 5.7 + w * .5, 0, g)
def pole_sign(p, d, names, tall=6.0, wide=3.4):
    """Two-sided cabinets on a pole; d is the direction of traffic, signs face both ways."""
    n = np.array([-d[1], d[0]]); y = float(HF(*p)); col = [(.8, .78, .72), (.35, .2, .12), (.7, .15, .1), (.15, .3, .5)][int(rng.integers(4))]; slab(p, d, .16, n, .16, y - .5, y + tall + .3, 0, col); slab(p + n * .55, d, .16, n, .16, y - .5, y + tall + .9, 0, col); t = y + tall
    for k, nm in enumerate(names):
        w = wide * (1 if k == 0 else .74); hgt = w / 4 * 1.3; t -= hgt + .14; slab(p, d, .2, n, w / 2 + .1, t - .06, t + hgt + .06, 0, col, bottom=0.0)
        for s in (1, -1): panel(p + d * s * .22 - n * w / 2, p + d * s * .22 + n * w / 2, t, t + hgt, d * s, nm)
    COL.append(box_tris(p, d, n, .3, .5, y - .5, y + 3))
def box_tris(c, u, v, hu, hv, y0, y1): P, _ = cm.boxes([(c, u, v, hu, hv, y0, y1)]); return P

TENANT = [n for n in INDEX if n not in ("STARLITE DRIVE-IN", "CASTLE PUTT MINI GOLF", "ZOOM GAS", "COMET GAS", "SELF SERVE 89.9", "FULL SERVE 109.9", "OPEN", "NOW SHOWING", "NO VACANCY", "2 TAPES 99c", "SUMMER SPLASH SALE", "SUDS N SUN CAR WASH", "Rancho Motor Lodge", "LUNA LANES BOWL",
    "NEXT EXIT 1/2 MILE", "Ventura Fwy", "San Diego Fwy", "Mulholland Dr", "SCENIC OVERLOOK")]
BIG = [w for w in WAYS if w["cls"] in (1, 2, 3, 4) and not w["br"]]
SI = np.concatenate([w["s"] for w in BIG]); SW = np.concatenate([np.full(len(w["s"]), i) for i, w in enumerate(BIG)])
SD = np.concatenate([np.gradient(X[w["s"]], axis=0) for w in BIG]); SD /= np.maximum(np.hypot(*SD.T), 1e-6)[:, None]; ST = STRtree(shapely.points(X[SI]))
def front_of(g, major=False):
    """(unit vector to the street, distance to its kerb, way, street direction, foot point)."""
    c = g.centroid; k = ST.query(c.buffer(90 if major else 60))
    if len(k) == 0: k = ST.query_nearest(c)
    q = X[SI[k]]; dist = np.hypot(q[:, 0] - c.x, q[:, 1] - c.y); cl = np.array([BIG[i]["cls"] for i in SW[k]])
    m = k[np.argmin(dist + (cl * 22 if major else 0))]; q = X[SI[m]]; w = BIG[SW[m]]; d = SD[m]; n = np.array([-d[1], d[0]]); v = q - (c.x, c.y); n = n if n @ v > 0 else -n
    return n, float(max(v @ n - w["hw"], 0)), w, d, q
WALLC = [(.86, .8, .68), (.8, .7, .56), (.72, .6, .5), (.9, .88, .82), (.62, .52, .46), (.78, .74, .66), (.68, .46, .36), (.55, .6, .58)]

def outward(p):
    e = np.array(shapely.geometry.polygon.orient(p, 1).exterior.coords)[:, :2]; a, b = e[:-1], e[1:]; d = b - a; l = np.hypot(*d.T); k = l > .3; a, b, d, l = a[k], b[k], d[k], l[k]; return a, b, l, np.stack([d[:, 1], -d[:, 0]], 1) / l[:, None]
def shops():
    count = defaultdict(int); drive = []
    for b in SOLID:
        use = b["use"]
        if use in ("house", "outbuilding", "apartments"): continue
        g, h, yr, seed = b["g"], b["h"], b["yr"], b["seed"]
        if float(grid(NEAR, g.centroid.x, g.centroid.y)) < 0: continue
        n, setb, w, d, foot = front_of(g, True); a, e, l, nn = outward(g); gy = float(HF(a[:, 0], a[:, 1]).max()); lo = float(HF(a[:, 0], a[:, 1]).min()) - .6; count[use] += 1
        col = WALLC[int(seed * 7.99)]; storefront = use in ("shop", "diner", "cinema", "fuel", "carwash"); h = max(h, 4.0); storeys = max(1, round(h / 3.7))
        body = {"office": 2, "tower": 2, "school": 3, "parking": 6, "civic": 3, "other": 3, "church": 10}.get(use, 0); band = min(3.3, h - .9); far = g.area > 250
        tenants = []
        if h > 45: body = 7                       # curtain wall
        open_canopy = use == "fuel"
        for p, q, L, m in zip(a, e, l, nn):
            face = m @ n > .55 and L > 5 and storefront; z = [(lo, gy + h, body, 0)]
            if face: z = [(lo, gy + band, 1, 0), (gy + band, gy + h, 0, band)]
            if open_canopy: z = [(gy + max(h - 1.2, 3.8), gy + max(h, 5.0), 0, 0)]
            for y0, y1, k, v0 in z: quad("shop", [(q[0], y0, q[1]), (p[0], y0, p[1]), (p[0], y1, p[1]), (q[0], y1, q[1])], [m[0], 0, m[1]], [(0, y0 - gy), (L, y0 - gy), (L, y1 - gy), (0, y1 - gy)], [k, seed], [*col, 1])
            if not open_canopy: COL.append(cm.quads(np.array([[(p[0], lo, p[1]), (q[0], lo, q[1]), (q[0], gy + min(h, 9), q[1]), (p[0], gy + min(h, 9), p[1])]])))
            if face and not open_canopy:
                t = (q - p) / L; bays = max(1, int(L // 8.5)); mid = (p + q) / 2
                if seed < .75:                    # canopy: tile mansard or flat fascia, lights beneath
                    tile = 5 if seed < .42 else 0; hv = .95; slab(mid + m * hv, m, hv, t, L / 2, gy + 2.85, gy + 3.75, tile, (.42, .2, .13) if tile else (.32, .2, .14), seed, top=tile or 4, bottom=8)
                y0 = gy + min(3.95, h - 1.05); hgt = min(1.25, h - (y0 - gy) - .12)
                for i in range(bays):
                    if rng.random() < .1 or hgt < .5: continue
                    nm = TENANT[int(rng.integers(len(TENANT)))]; tenants.append(nm); wd = min(hgt * 4 * 1.1, L / bays * .86); c = p + t * L * (i + .5) / bays + m * .12; slab(c, m, .1, t, wd / 2 + .06, y0 - .05, y0 + hgt + .05, 0, (.25, .22, .2)); panel(c + m * .12 - t * wd / 2, c + m * .12 + t * wd / 2, y0, y0 + hgt, m, nm)
        if not open_canopy and h < 30:             # a cap along the parapet
            for p, q, L, m in zip(a, e, l, nn):
                if L > 2: t = (q - p) / L; slab((p + q) / 2 + m * .03, m, .1, t, L / 2 + .1, gy + h - .22, gy + h + .06, 0, tuple(c * .72 for c in col))
        top = gy + (max(h, 5.0) if open_canopy else h - .45); ix, T = cm.triangulate(np.array([g], object))
        if len(T): O.soup.add("shop", np.stack([T[..., 0], np.full(T.shape[:2], top), T[..., 1]], 2), [0, 1, 0], T, [4, seed], [.55, .52, .48, 1])
        if open_canopy and len(T):
            O.soup.add("shop", np.stack([T[..., 0], np.full(T.shape[:2], gy + max(h - 1.2, 3.8)), T[..., 1]], 2), [0, -1, 0], T, [8, seed], [1, 1, 1, 1]); r = np.array(g.minimum_rotated_rectangle.exterior.coords)[:4]; c = r.mean(0)
            for k in range(4): slab(c + (r[k] - c) * .72, d, .2, n, .2, gy - .3, gy + max(h - 1.2, 3.8), 0, (.9, .9, .88))
            for s in (-.3, .3): slab(c + (r[1] - r[0]) * s, d, .3, n, .45, gy, gy + 1.5, 0, (.85, .3, .15))
            O.row("lamps", c[0], c[1], [c[0], gy + 3.6, c[1], 0.0])
        elif far and h < 40:
            for _ in range(1 + int(g.area > 900)): c = g.representative_point(); k = np.array([c.x, c.y]) + rng.uniform(-3, 3, 2); shapely.contains_xy(g, *k) and slab(k, d, .9, n, 1.3, top, top + 1.1, 9, (.6, .6, .58))
        # A pole sign at the kerb.
        if storefront and 5 < setb < 70 and w["cls"] <= 3:
            p = foot - n * (w["hw"] + 2.6) + d * float((np.array([g.centroid.x, g.centroid.y]) - foot) @ d)
            p = p + d * rng.uniform(-9, 9)
            if clear(p[None], 1.5, .8)[0]:
                nm = {"fuel": [("ZOOM GAS", "COMET GAS")[int(seed * 2)], "SELF SERVE 89.9", "FULL SERVE 109.9"], "carwash": ["SUDS N SUN CAR WASH", "SUMMER SPLASH SALE"], "cinema": ["NOW SHOWING", "ARCADE GALAXY"]}.get(use, (tenants or [TENANT[int(seed * len(TENANT))]])[:3]); pole_sign(p, d, nm, rng.uniform(5.5, 8.5), rng.uniform(3.2, 4.6)); count["pole signs"] += 1
        # Cars on the forecourt, nose in.
        if storefront and setb > 9:
            for s in np.arange(-l.max() / 2, l.max() / 2, 2.9):
                p = np.array([g.centroid.x, g.centroid.y]); r = shapely.geometry.LineString([p, p + n * 200]).intersection(g); reach = r.length; q = p + n * (reach + 4.4) + d * s
                if rng.random() < .5 and clear(q[None], 1.2, 1.6)[0]: O.prop(("sedan", "wagon", "van", "coupe")[int(rng.integers(4))], q[0], q[1], yaw_of(-n), 1.0, tint=CARS[int(rng.integers(10))])
    # Period one-offs on lots cleared by the rollback: a drive-in, a mini-golf, a motor lodge, a bowl.
    big = sorted([b for b in LOTS if b["use"] == "carpark"], key=lambda b: -b["g"].area); special = ([["STARLITE DRIVE-IN", "NOW SHOWING"], ["CASTLE PUTT MINI GOLF", "ARCADE GALAXY"], ["LUNA LANES BOWL", "OPEN"], ["Rancho Motor Lodge", "NO VACANCY"]] + [["SUMMER SPLASH SALE", "2 TAPES 99c"]] * 20)
    for i, b in enumerate(big):
        n, setb, w, d, foot = front_of(b["g"], True); c = np.array([b["g"].centroid.x, b["g"].centroid.y]); p = foot - n * (w["hw"] + 3.2) + d * float((c - foot) @ d)
        if clear(p[None], 1.0, .5)[0]: pole_sign(p, d, special[i], 10.5 if i < 4 else 6.0, 7.2 if i < 4 else 4.0); log("  landmark", special[i][0], p.round().tolist(), w["name"])
        if i == 1:                             # mini-golf: little castle, windmill, strings of bulbs
            gy = float(HF(*c)); slab(c, d, 3, n, 2, gy, gy + 3.4, 0, (.85, .55, .7)); [slab(c + d * a + n * f, d, .9, n, .9, gy, gy + 5.2, 0, (.6, .75, .9)) for a in (-3, 3) for f in (-2, 2)]
            for a in np.arange(-14, 15, 4.0): O.prop("bulb", *(c + d * a + n * 6), y=gy + 3.0); O.prop("bulb", *(c + d * a - n * 6), y=gy + 3.0)
            O.row("lamps", c[0], c[1], [c[0], gy + 4, c[1], .4])
        for s in range(14):
            q = c + d * rng.uniform(-22, 22) + n * rng.uniform(-14, 14)
            if clear(q[None], 1.5, 1.5)[0]: O.prop("sedan", q[0], q[1], yaw_of(n), 1.0, tint=CARS[int(rng.integers(10))])
    log("commerce", dict(count))

# ------------------------------------------------------------------ homes
def homes():
    """Rows of 20 for HouseKit: cx, cz, ground, height, year, tag, street x, z, setback, slope, left, right, back, tract, index, id, poly start, poly count, pool start, pool count."""
    H0 = [b for b in SOLID if b["use"] in ("house", "apartments", "outbuilding")]; PT = STRtree(POOLS); n = 0; tag = {"house": 0, "apartments": 1, "outbuilding": 2}; tracts = defaultdict(list); rows = []
    allg = STRtree([b["g"] for b in SOLID])
    for b in H0:
        g = b["g"]; c = np.array([g.centroid.x, g.centroid.y]); s, setb, w, d, foot = front_of(g); P = np.array(shapely.geometry.polygon.orient(g, 1).exterior.coords)[:-1, :2]
        if float(grid(NEAR, P[:, 0], P[:, 1]).min()) < .3: continue
        y = HF(P[:, 0], P[:, 1]); c_alt = float(HF(*foot)); reach = ((P - c) @ s).max(); gap = float((foot - c) @ s - w["hw"] - reach); q = np.array([s[1], -s[0]]); hx = np.abs((P - c) @ q).max(); lr = []
        for v, base in ((-q, hx), (q, hx), (-s, ((P - c) @ -s).max())):
            L = LineString([c + v * base * .98, c + v * (base + 40)]); near = [L.project(shapely.Point(*np.array(i.coords)[0])) if not i.is_empty else 40 for k in allg.query(L, predicate="intersects") for i in [L.intersection(SOLID[k]["g"].exterior)] if i.geom_type in ("LineString", "Point") and SOLID[k] is not b and not i.is_empty]
            # Fences end at the pavement, on corner lots and where a street runs behind.
            o = np.array([-v[1], v[0]]); reach2 = max(np.abs((P - c) @ o).max(), 3.0) + (6.0 if abs(v @ s) < .5 else 9.0); t = np.arange(0, 12.1, .5)
            q2 = c + v * (base + t)[:, None, None] + o * np.linspace(-reach2, reach2, 7)[None, :, None]; bad = grid(NEAR, q2[..., 0], q2[..., 1])
            if abs(v @ s) < .5: bad = np.where((q2 - foot) @ s > -(w["hw"] + 4.5), 9.0, bad)          # the street in front is no obstacle to a side line
            bad = (bad < (3.6 if c_alt < 62 else 1.2)).any(1); lr.append(max(min(min(near + [18.0]) / 2, t[np.argmax(bad)] - .4 if bad.any() else 99), .2))
        # The front garden stops at the real kerb, wherever it curves.
        t = np.arange(0, max(gap, 0) + .1, .4); wide = np.linspace(-hx - 2.5, hx + 2.5, 9); q2 = c + s * (reach + t)[:, None, None] + q * wide[None, :, None]; bad = (grid(NEAR, q2[..., 0], q2[..., 1]) < (3.3 if c_alt < 62 else .8)).any(1)
        gap = (t[np.argmax(bad)] if bad.any() else gap - (3.2 if c_alt < 62 else .7)) - .2
        # A plot that still reaches the asphalt gets no garden at all: setback -1.
        gx = np.linspace(-hx - max(lr[0], .3), hx + max(lr[1], .3), 9); gz = np.linspace(((P - c) @ s).min() - lr[2], reach + max(gap, .5), 9); q2 = c + q * gx[:, None, None] + s * gz[None, :, None]
        if float(grid(NEAR, q2[..., 0], q2[..., 1]).min()) < .15: gap = -1.0; O.n["no garden"] += 1
        t = (w["name"] or str(w["id"])) + str(int(c @ d // 260)); tracts[t].append((float(c @ d), len(rows)))
        rows.append([c[0], c[1], np.percentile(y, 70) + .15, b["h"], b["yr"], tag[b["use"]], s[0], s[1], max(gap, .5) if gap > -1 else -1.0, y.max() - y.min(), *lr, 0, 0, b["id"] % 2 ** 20 + len(rows) % 7, P, g, s])
        rows[-1][13] = int(hh(t) * 65535)
    for L in tracts.values():
        for i, (_, k) in enumerate(sorted(L)): rows[k][14] = i
    owner = defaultdict(list); mains = [i for i, r in enumerate(rows) if r[5] != 2]; MT = STRtree([rows[i][17] for i in mains])
    for g in POOLS: owner[mains[int(MT.query_nearest(g.centroid)[0])]].append(g)
    for i, r in enumerate(rows):
        t = O.t[O.key(r[0], r[1])]; pl = t["homes_poly"]; org = np.array([np.floor(r[0] / TILE), np.floor(r[1] / TILE)]) * TILE; s0 = len(pl) // 2; pl += (r[16] - org).ravel().tolist(); s1 = len(pl) // 2
        for g in owner.get(i, [])[:3]: pl += (np.array(g.simplify(.3).exterior.coords)[:-1, :2] - org).ravel().tolist()
        s2 = len(pl) // 2; np_ = [len(np.array(g.simplify(.3).exterior.coords)) - 1 for g in owner.get(i, [])[:3]]
        t["homes"].append([r[0] - org[0], r[1] - org[1], *r[2:16], s0, s1 - s0, s1, np_[0] if np_ else 0]); y0, h = r[2] - r[9] - .6, min(r[3], 7)
        P = r[16]; Q = np.roll(P, -1, 0); COL.append(cm.quads(np.stack([np.stack([P[:, 0], np.full(len(P), y0), P[:, 1]], 1), np.stack([Q[:, 0], np.full(len(P), y0), Q[:, 1]], 1), np.stack([Q[:, 0], np.full(len(P), r[2] + h), Q[:, 1]], 1), np.stack([P[:, 0], np.full(len(P), r[2] + h), P[:, 1]], 1)], 1)))
        # Life on the lawn: a bike dropped on the grass (HouseKit does the rest).
        if r[5] == 0 and r[8] > 4:
            s = np.array(r[6:8]); q = np.array([s[1], -s[0]]); f = np.array(r[:2]) + s * (((P - r[:2]) @ s).max() + r[8] * .5); u = rng.random(3)
            if u[0] < .05: k = f + q * rng.uniform(-4, 4); clear(k[None], 1, 1)[0] and O.prop("bike", k[0], k[1], rng.uniform(0, 6.28), 1.0, tint=CARS[int(rng.integers(10))])
    log("homes", len(rows), "with a pool", len(owner))

# ------------------------------------------------------------------ hills, parks, fields
def wild():
    x, z = np.meshgrid(np.arange(-3300, 3300, 11.0), np.arange(-2790, 2790, 11.0)); q = np.stack([x.ravel(), z.ravel()], 1) + rng.uniform(-5, 5, (x.size, 2)); y = HF(q[:, 0], q[:, 1]); gx = HF(q[:, 0] + 4, q[:, 1]) - y; gz = HF(q[:, 0], q[:, 1] + 4) - y; slope = np.hypot(gx, gz) / 4
    near = grid(NEAR, q[:, 0], q[:, 1]); hill = (y > 58) & (slope > .13); park = shapely.contains_xy(PARKG, q[:, 0], q[:, 1]); basin = (q[:, 0] < -760) & (q[:, 1] < -1560 + .0 * q[:, 0]) & (y < 45); f = shapely.unary_union([g for g, _ in FIELDS] + RIVER + POOLS); shapely.prepare(f)
    hollow = grid(cm_blur(H) - H, q[:, 0], q[:, 1]); u = rng.random(len(q)); ok = clear(q, 4.5, 4.0) & ~shapely.contains_xy(f, q[:, 0], q[:, 1])
    for i in np.nonzero(ok & (hill | park | basin))[0]:
        a = q[i]; k = rng.uniform(.75, 1.25)
        if hill[i]:
            p = np.clip(.16 + hollow[i] * .06, .03, .5)
            if u[i] < p: O.prop("oak", a[0], a[1], rng.uniform(0, 6.28), k)
            elif u[i] < p + .42: O.prop("shrub", a[0], a[1], rng.uniform(0, 6.28), k * 1.2)
            elif u[i] > .985: O.prop("euca", a[0], a[1], rng.uniform(0, 6.28), k)
        elif u[i] < .13: O.prop(("ficus", "euca", "oak", "palm", "ficus")[int(u[i] * 38)], a[0], a[1], rng.uniform(0, 6.28), k)
    for t in TREES:
        if clear(np.array([t]), .5, .8)[0]: O.prop("ficus", t[0], t[1], rng.uniform(0, 6.28), rng.uniform(.8, 1.1))
    # Yard trees behind the houses, so blocks read as gardens from above.
    hs = [b for b in SOLID if b["use"] in ("house", "apartments")]; c = np.array([[b["g"].centroid.x, b["g"].centroid.y] for b in hs]); r = np.sqrt([b["g"].area for b in hs]); a = rng.uniform(0, 6.28, len(c)); p = c + np.stack([np.cos(a), np.sin(a)], 1) * (r * .75 + 4)[:, None]; ok = clear(p, 3.5, 2.2) & (rng.random(len(p)) < .25)
    for q0 in p[ok]: v = rng.random(); k = rng.uniform(.6, 1.0); O.prop("jacaranda" if v < .13 else "palm" if v < .3 else "queen" if v < .42 else "cypress" if v < .52 else "euca" if v < .58 else "ficus", q0[0], q0[1], rng.uniform(0, 6.28), k)
def cm_blur(a):
    from build_city import gauss; return gauss(a, 7.0)

def main():
    streets(); log("streets"); freeways(); shops(); homes(); wild(); log("props", dict(O.n))
    # Poles and palm trunks stop a car.
    P = np.concatenate([np.array([[r[3] + k[0] * TILE, r[7], r[11] + k[1] * TILE] for r in t["p." + n]]) for k, t in O.t.items() for n in ("pole", "palm") if t.get("p." + n)]); e = np.array([1.0, 0]), np.array([0, 1.0]); b, _ = cm.boxes([((p[0], p[2]), *e, .2, .2, p[1] - .3, p[1] + 3.5) for p in P]); COL.append(b)
    T = np.concatenate(COL); key = np.floor(T.mean(1)[:, [0, 2]] / 128).astype(int); o = np.lexsort((key[:, 1], key[:, 0])); T, key = T[o], key[o]; cut = np.nonzero(np.any(np.diff(key, axis=0), axis=1))[0] + 1
    for s in np.split(np.arange(len(T)), cut):
        cx, cz = key[s[0]]; k = (int(cx) // 2, int(cz) // 2); O.t[k][f"col.{cx}_{cz}"] = [T[s] - [k[0] * TILE, 0, k[1] * TILE]]
    ground = pickle.load(open(CACHE + "/ground.pkl", "rb")); tiles = O.soup.tiles(); pack = cm.Pack(OUT + "/dress"); tri = 0
    for tx in range(-13, 13):
        for tz in range(-11, 11):
            k = (tx, tz); x0, z0 = tx * TILE, tz * TILE; A = {}
            i, j = int((x0 - GRID[0]) / 4), int((z0 - GRID[1]) / 4); A["h"] = np.pad(H[max(j, 0):j + 65, max(i, 0):i + 65], ((0, 65 - H[max(j, 0):j + 65].shape[0]), (0, 65 - H[:, max(i, 0):i + 65].shape[1])), mode="edge").astype("<f4")
            for n, v in O.t.get(k, {}).items(): 
                if v: A[n] = np.concatenate(v).astype("<f4") if n.startswith("col.") else np.array(v, "<f4")
            for n, s in tiles.get(k, {}).items(): cm.surf(A, n, s, np.array([x0, 0, z0])); tri += len(s[0])
            A.update(ground.get(k, {})); pack.put(f"{tx}_{tz}", A)
    log("shop triangles", tri, "file MB", round(pack.close() / 1e6, 1))
if __name__ == "__main__": main()
