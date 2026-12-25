#!/usr/bin/env python
"""Bakes a real city into data/<city>/ for src/worlds/real_city/.
Usage: tools/.venv/bin/python tools/mapdata/build_city.py <city> [net] [heights] [geo]
  <city> names a config module city_<city>.py next to this file; see city_manhattan.py for every field.
  net: roads, coast, terrain -> cache.  heights: levels, ramps -> cache.  geo: meshes, collision, lanes -> data/.
Map frame: metres, x east, z south (north = -Z), true north up, origin at LAT0, LON0.
Sources: OpenStreetMap (ODbL), Terrain Tiles (AWS Open Data) and the config's building source."""
import importlib, json, math, os, pickle, re, struct, sys, time, heapq
from collections import defaultdict
import numpy as np
import shapely
from shapely import STRtree
from shapely.geometry import LineString, MultiPolygon, Point, Polygon, box
from shapely.ops import polygonize, unary_union

HERE = os.path.dirname(os.path.abspath(__file__))
RAW = os.path.join(HERE, "raw")
sys.path.insert(0, HERE)
NAME = sys.argv[1] if len(sys.argv) > 1 and __name__ == "__main__" else os.environ.get("CITY", "manhattan")
CITY = importlib.import_module("city_" + NAME)
OUT = os.path.join(HERE, "..", "..", "data", NAME)
CACHE = "/tmp/endless-drive-" + NAME
LON0, LAT0 = CITY.ORIGIN
FAR, BRIDGES, DROP = CITY.FAR, CITY.BRIDGES, CITY.DROP
KX = 111412.84 * math.cos(math.radians(LAT0)) - 93.5 * math.cos(3 * math.radians(LAT0))
KZ = 111132.95 - 559.85 * math.cos(2 * math.radians(LAT0))
T0 = time.time()

def log(*a): print("[%5.1f]" % (time.time() - T0), *a, flush=True)
def proj(lon, lat): return (lon - LON0) * KX, -(lat - LAT0) * KZ

# ---------------------------------------------------------------- terrain
STEP = 8.0                                   # height grid spacing, m
GX0, GZ0, _w, _d = CITY.GRID                  # corner and size in m, multiples of 256
GNX, GNZ = int(_w / STEP) + 1, int(_d / STEP) + 1

def gauss(a, s):
    r = int(3 * s) + 1
    k = np.exp(-0.5 * (np.arange(-r, r + 1) / s) ** 2); k /= k.sum()
    for ax in (0, 1):
        p = [(0, 0), (0, 0)]; p[ax] = (r, r)
        b = np.pad(a, p, mode="edge"); c = np.zeros_like(a)
        for i, w in enumerate(k):
            c += w * np.take(b, range(i, i + a.shape[ax]), axis=ax)
        a = c
    return a

def upsample(a, n):
    """Bilinear upsample by integer factor n, corners preserved."""
    for _ in range(2):
        t = np.arange((a.shape[0] - 1) * n + 1); i = np.minimum(t // n, a.shape[0] - 2)
        f = ((t - i * n) / n)[:, None]
        a = (a[i] * (1 - f) + a[i + 1] * f).T
    return a

def build_heights(land):
    from PIL import Image
    n = 2 ** 12
    TX, TY = CITY.ELEV
    mos = np.zeros((len(TY) * 256, len(TX) * 256))
    for i, tx in enumerate(TX):
        for j, ty in enumerate(TY):
            p = np.asarray(Image.open(f"{RAW}/elev/12_{tx}_{ty}.png").convert("RGB")).astype(float)
            mos[j * 256:j * 256 + 256, i * 256:i * 256 + 256] = p[..., 0] * 256 + p[..., 1] + p[..., 2] / 256 - 32768
    C = 32.0; k = int(C / STEP)
    xs = GX0 + C * np.arange((GNX - 1) // k + 1); zs = GZ0 + C * np.arange((GNZ - 1) // k + 1)
    lon = LON0 + xs / KX; lat = np.radians(LAT0 - zs / KZ)
    px = ((lon + 180) / 360 * n - TX[0]) * 256 - .5
    py = ((1 - np.arcsinh(np.tan(lat)) / math.pi) / 2 * n - TY[0]) * 256 - .5
    i = np.clip(px.astype(int), 0, mos.shape[1] - 2); j = np.clip(py.astype(int), 0, mos.shape[0] - 2)
    fx = np.clip(px - i, 0, 1)[None, :]; fy = np.clip(py - j, 0, 1)[:, None]
    J, I = np.meshgrid(j, i, indexing="ij")
    h = (mos[J, I] * (1 - fx) + mos[J, I + 1] * fx) * (1 - fy) + (mos[J + 1, I] * (1 - fx) + mos[J + 1, I + 1] * fx) * fy
    XX, ZZ = np.meshgrid(xs, zs)
    wet = ~shapely.contains_xy(land, XX, ZZ)
    # Spread land heights over water so banks do not drag streets down.
    w = (~wet).astype(float); h = np.clip(h, 2.5, 90) * w
    num, den = gauss(h, 3), gauss(w, 3)
    num2, den2 = gauss(h, 14), gauss(w, 14)
    fill = np.where(den > .05, num / np.maximum(den, 1e-6), np.where(den2 > 1e-4, num2 / np.maximum(den2, 1e-6), 3))
    h = np.where(wet, fill, h)
    h = gauss(h, 1.5)
    S = 0.045 * C                             # slope limit
    up, lo = h.copy(), h.copy()
    for _ in range(60):
        for (a, b, d) in ((0, 1, 1), (1, 0, 1), (1, 1, 1.414), (1, -1, 1.414)):
            for s in (1, -1):
                q = np.roll(up, (s * a, s * b), (0, 1)) - S * d; up = np.maximum(up, q)
                q = np.roll(lo, (s * a, s * b), (0, 1)) + S * d; lo = np.minimum(lo, q)
    h = gauss(np.maximum((up + lo) / 2, 2.5), 2.2)
    h = gauss(upsample(h, k), 2.5)
    return h.astype(np.float64)

class Height:
    """Piecewise-linear on the STEP grid, split along the (0,0)-(1,1) diagonal, same as the baked ground mesh."""
    def __init__(s, g): s.g = g
    def __call__(s, x, z):
        x = (np.asarray(x, float) - GX0) / STEP; z = (np.asarray(z, float) - GZ0) / STEP
        i = np.clip(np.floor(x).astype(int), 0, GNX - 2); j = np.clip(np.floor(z).astype(int), 0, GNZ - 2)
        u, v = x - i, z - j; g = s.g
        a, b, c, d = g[j, i], g[j, i + 1], g[j + 1, i], g[j + 1, i + 1]
        return np.where(u >= v, a + u * (b - a) + v * (d - b), a + v * (c - a) + u * (d - c))

# ---------------------------------------------------------------- network
HWY = {"motorway", "trunk", "motorway_link", "trunk_link"}
CLS = {"motorway": 0, "trunk": 0, "primary": 1, "secondary": 2, "tertiary": 3, "residential": 4, "unclassified": 4,
       "motorway_link": 5, "trunk_link": 5, "primary_link": 6, "secondary_link": 6, "tertiary_link": 6}
SPEED = [24.0, 14.0, 13.0, 12.0, 9.5, 14.0, 10.0]

def num(v, d=0):
    m = re.match(r"\d+", v or ""); return int(m.group()) if m else d

def load_land():
    w = json.load(open(f"{RAW}/{CITY.WATER}"))["elements"]
    x0, z1 = proj(*CITY.BBOX[:2]); x1, z0 = proj(*CITY.BBOX[2:])
    bb = box(x0, z0, x1, z1)
    coast = [LineString([proj(g["lon"], g["lat"]) for g in e["geometry"]]) for e in w
             if e["type"] == "way" and e.get("tags", {}).get("natural") == "coastline"]
    # OSM coastline: land on the left. Classify polygons by the coast segments on their edge.
    net = unary_union([c.intersection(bb) for c in coast] + [bb.exterior])
    polys = list(polygonize(net))
    tree = STRtree(coast); land = []
    for p in polys:
        votes = 0
        for ci in tree.query(p, predicate="intersects"):
            c = np.asarray(coast[ci].coords)
            m = (c[1:] + c[:-1]) / 2; d = c[1:] - c[:-1]
            L = np.hypot(d[:, 0], d[:, 1]) + 1e-9
            left = m + np.stack([d[:, 1], -d[:, 0]], 1) / L[:, None] * .5     # z points south, so left is (dz,-dx)
            right = m - np.stack([d[:, 1], -d[:, 0]], 1) / L[:, None] * .5
            votes += (shapely.contains_xy(p, left) * L).sum() - (shapely.contains_xy(p, right) * L).sum()
        if votes > 0: land.append(p)
    if not coast: land = [bb]
    for q in CITY.EXTRA_WATER: land = [r for p in land for r in shapely.get_parts(p.difference(Polygon(q)))]
    parks = []
    def rings(e):
        if e["type"] == "way": return [LineString([proj(g["lon"], g["lat"]) for g in e["geometry"]])]
        return [LineString([proj(g["lon"], g["lat"]) for g in m["geometry"]]) for m in e.get("members", [])
                if m.get("role") != "inner" and len(m.get("geometry") or []) > 1]
    for e in w:
        t = e.get("tags", {})
        if t.get("leisure") == "park":
            for p in polygonize(unary_union(rings(e))):
                if p.area > 1500: parks.append((t.get("name", ""), p))
    return bb, land, parks

def stage_net():
    bb, land, parks = load_land()
    land_u = unary_union(land).buffer(0)
    manh = next(p for p in land if p.contains(Point(*proj(*CITY.CORE[0]))))
    islands = [p for p in land if p is not manh and any(p.contains(Point(*proj(*q))) for q in CITY.CORE[1:])]
    log("land", len(land), "manhattan km2", manh.area / 1e6, "parks", len(parks), "islands", [round(p.area) for p in islands])
    H = build_heights(land_u); HF = Height(H)
    gz, gx = np.gradient(H, STEP); log("H range", H.min(), H.max(), "max slope", np.hypot(gx, gz).max())
    core = (box(*proj(*CITY.CORE_BOX[:2]), *proj(*CITY.CORE_BOX[2:])) if CITY.CORE_BOX else unary_union([manh] + islands)).buffer(60)
    far = unary_union([Point(*proj(a, b)).buffer(r) for a, b, r in FAR])
    ways = []
    for e in json.load(open(f"{RAW}/{CITY.ROADS}"))["elements"]:
        t = e["tags"]; nm = t.get("name", "") + "|" + t.get("bridge:name", "") + "|" + t.get("alt_name", "")
        if DROP.search(nm): continue
        pts = [(g["lon"], g["lat"]) for g in e["geometry"]]
        ln = LineString([proj(*p) for p in pts])
        if ln.length < .3 or not bb.contains(ln): continue
        tun = t.get("tunnel") in ("yes", "building_passage"); br = t.get("bridge", "no") != "no"
        inside = core.contains(ln.interpolate(.5, normalized=True))
        isb = any(re.search(b[0], x) and "Bridge" in x for b in BRIDGES.values() for x in nm.split("|") if x)
        if not (inside or isb or far.intersects(ln)): continue
        hw = t["highway"]
        mid = ln.interpolate(.5, normalized=True)
        if CITY.drop_way(t, LON0 + mid.x / KX, LAT0 - mid.y / KZ): continue
        one = t.get("oneway") in ("yes", "-1", "reversible") or t.get("junction") == "roundabout" or (hw in HWY and t.get("oneway") != "no" and "link" in hw)
        if t.get("oneway") == "-1": pts = pts[::-1]
        c = CLS[hw]
        lanes = num(t.get("lanes"), 0)
        if not lanes: lanes = {0: 3, 1: 4, 2: 3, 3: 2, 4: 2, 5: 1, 6: 1}[c] if one or c > 2 else 4
        if one and c == 4: lanes = min(lanes, 1) if not t.get("lanes") else lanes
        if not one: lanes = max(lanes, 2)
        fw = lanes if one else max(1, num(t.get("lanes:forward"), lanes // 2 + (lanes % 2)))
        bw = 0 if one else max(1, num(t.get("lanes:backward"), lanes - fw if lanes > fw else fw))
        fw, bw = min(fw, 5), min(bw, 5)
        lay = num((t.get("layer") or "").lstrip("-"), 0) * (-1 if (t.get("layer") or "").startswith("-") else 1)
        order = max(1, lay) if br else (-1 if tun and lay < 0 or lay < 0 else 0)
        ways.append(dict(id=e["id"], pts=pts, cls=c, fw=fw, bw=bw, one=one, br=br, order=order, name=t.get("name", ""), nm=nm, hw=hw,
                         core=inside, tun=tun))
    log("ways", len(ways))
    pickle.dump(dict(bb=bb, land=land, parks=parks, manh=manh, islands=islands, H=H, ways=ways), open(CACHE + "/a.pkl", "wb"))

def scc(n, adj):
    """Iterative Tarjan: component id per node."""
    idx = [-1] * n; low = [0] * n; comp = [-1] * n; st = []; on = [False] * n; c = k = 0
    for r in range(n):
        if idx[r] >= 0: continue
        work = [(r, 0)]
        while work:
            v, i = work.pop()
            if i == 0: idx[v] = low[v] = k; k += 1; st.append(v); on[v] = True
            rec = False
            a = adj[v]
            while i < len(a):
                w = a[i]; i += 1
                if idx[w] < 0: work.append((v, i)); work.append((w, 0)); rec = True; break
                if on[w]: low[v] = min(low[v], idx[w])
            if rec: continue
            if low[v] == idx[v]:
                while True:
                    w = st.pop(); on[w] = False; comp[w] = c
                    if w == v: break
                c += 1
            if work: u = work[-1][0]; low[u] = min(low[u], low[v])
    return comp

def main_component(ways):
    """Keep only the part of the graph where every point can reach every other: no driving traps."""
    ids = {}; adj = []
    def nid(p):
        k = (round(p[0], 7), round(p[1], 7))
        if k not in ids: ids[k] = len(adj); adj.append([])
        return ids[k]
    for w in ways:
        w["n"] = [nid(p) for p in w["pts"]]
        for a, b in zip(w["n"], w["n"][1:]):
            adj[a].append(b)
            if not w["one"]: adj[b].append(a)
    comp = scc(len(adj), adj); big = max(set(comp), key=comp.count)
    keep = []
    for w in ways:                            # split ways at the boundary of the main component
        run = [0]
        for i in range(1, len(w["n"]) + 1):
            if i < len(w["n"]) and comp[w["n"][i]] == big and comp[w["n"][i - 1]] == big: run.append(i); continue
            if len(run) > 1: keep.append({**w, "n": [w["n"][j] for j in run], "pts": [w["pts"][j] for j in run]})
            run = [i]
    return keep

def is_bridge(w, k=None):
    return w["br"] and any(re.search(b[0], x) for q, b in BRIDGES.items() if k in (None, q) for x in w["nm"].split("|") if x)

def report_bridges(ways, ref=None):
    for k, b in BRIDGES.items():
        f = lambda W: sum(LineString([proj(*p) for p in w["pts"]]).length for w in W if is_bridge(w, k) and LineString([proj(*p) for p in w["pts"]]).distance(Point(*proj(b[1], b[2]))) < 1200)
        log("  bridge %-12s km %.2f of %.2f" % (k, f(ways) / 1e3, f(ref or ways) / 1e3))

GRADE_HWY, GRADE_ST, CLEAR = 0.055, 0.075, 5.0

def half_width(w):
    n = w["fw"] + w["bw"]
    if w["cls"] in (0, 5): return max(n * 3.5 / 2 + .9, 3.0)
    if w["br"]: return max(n * 3.4 / 2 + .8, 3.2)
    if w["cls"] == 6: return max(n * 3.3 / 2 + 1.0, 3.2)
    return max((n * 3.2 + 4.6) / 2, 4.6)

def fit_widths(ways, btree):
    for w in ways:
        P = [proj(*q) for q in w["pts"]]; h = half_width(w)
        if btree and w["cls"] not in (0, 5) and not w["br"] and w["core"]:      # fit the street between its real facades
            L = LineString(P); q = [L.interpolate(t) for t in np.arange(4, max(L.length - 4, 4.1), 6)]
            i, d = btree.query_nearest(q, max_distance=h + 2, return_distance=True, all_matches=False)
            dd = np.full(len(q), h + 2.0); dd[i[0]] = d
            h = min(h, max(2.8, float(np.percentile(dd, 15)) - 1.6))
        w["hw"] = h

def solve_heights(D, ways):
    HF = Height(D["H"])
    X = []; key = {}; nb = defaultdict(dict); order = []; sway = []; hwyf = []
    def add(p, w, wi):
        X.append(p); order.append(w["order"]); sway.append(wi); hwyf.append(w["cls"] in (0, 5) or w["br"]); return len(X) - 1
    for wi, w in enumerate(ways):
        P = [proj(*q) for q in w["pts"]]; ids = []
        for k in range(len(P)):
            if k:
                a, b = P[k - 1], P[k]; n = max(1, math.ceil(math.dist(a, b) / 6))
                for m in range(1, n):
                    t = m / n; ids.append(add((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t), w, wi))
            n0 = w["n"][k]
            if n0 not in key: key[n0] = add(P[k], w, wi)
            else: order[key[n0]] = min(order[key[n0]], w["order"], key=abs)
            ids.append(key[n0])
        w["s"] = ids
        for a, b in zip(ids, ids[1:]):
            d = max(math.dist(X[a], X[b]), .05); nb[a][b] = d; nb[b][a] = d
    X = np.array(X); order = np.array(order); hwyf = np.array(hwyf); sway = np.array(sway); N = len(X)
    H = HF(X[:, 0], X[:, 1]); wet = ~shapely.contains_xy(D["land_u"], X[:, 0], X[:, 1])
    T = np.zeros((N, 2))
    for w in ways:
        q = X[w["s"]]; t = np.gradient(q, axis=0); T[w["s"]] = t / np.maximum(np.hypot(t[:, 0], t[:, 1]), 1e-9)[:, None]
    pts = shapely.points(X); tree = STRtree(pts)
    A, B = tree.query(pts, predicate="dwithin", distance=17.0)
    m = A != B; A, B = A[m], B[m]; d = np.hypot(*(X[A] - X[B]).T)
    # Parallel carriageways at the same level must not overlap: narrow them to share the gap.
    hw = np.array([w["hw"] for w in ways])[sway]
    par = (order[A] == order[B]) & (np.abs((T[A] * T[B]).sum(1)) > .93) & (sway[A] != sway[B]) & (d < hw[A] + hw[B]) & (np.abs(((X[B] - X[A]) * T[A]).sum(1)) < 3.2)
    lim = defaultdict(list)
    for i, j, e in zip(A[par].tolist(), B[par].tolist(), d[par].tolist()): lim[sway[i]].append(e * hw[i] / (hw[i] + hw[j]))
    for wi, v in lim.items():
        w = ways[wi]
        if len(v) > 3: w["hw"] = max(min(w["hw"], float(np.percentile(v, 25))), (w["fw"] + w["bw"]) * 3.0 / 2 + .2)
    hw = np.array([w["hw"] for w in ways])[sway]
    m = d < hw[A] + hw[B] + .5; A, B, d = A[m], B[m], d[m]
    def near(i, R):
        dist = {i: 0.0}; q = [(0.0, i)]
        while q:
            e, v = heapq.heappop(q)
            if e > dist[v]: continue
            for u, l in nb[v].items():
                f = e + l
                if f < R and f < dist.get(u, 1e9): dist[u] = f; heapq.heappush(q, (f, u))
        return dist
    up = order[A] > order[B]; cons = []; cache = {}
    for i, j in zip(A[up].tolist(), B[up].tolist()):
        if i not in cache: cache[i] = near(i, 95.0)
        if j not in cache[i]: cons.append((i, j))
    ci = np.array([c[0] for c in cons], int); cj = np.array([c[1] for c in cons], int)
    base = np.zeros(N)
    for k, (pat, lo, la, y, r) in BRIDGES.items():
        x, z = proj(lo, la); e = np.hypot(X[:, 0] - x, X[:, 1] - z)
        sel = [i for i in np.nonzero(e < r + 60)[0] if is_bridge(ways[sway[i]], k)]
        if not sel: log("  !! no samples at", k); continue
        for i in sel:
            if e[i] < r + 40: base[i] = max(base[i], y - H[i])
    base[wet] = np.maximum(base[wet], np.maximum(5.5 - H[wet], 3.4))      # always a real bridge over water
    def cone(h, cap=None):
        h = h.copy(); q = [(-v, i) for i, v in enumerate(h) if v > .02]; heapq.heapify(q)
        while q:
            v, i = heapq.heappop(q); v = -v
            if v < h[i]: continue
            g = cap or (GRADE_HWY if hwyf[i] else GRADE_ST)
            for j, l in nb[i].items():
                u = v - max(.03 * l, g * l - (H[i] - H[j]))
                if u > h[j] + 1e-4 and u > .01: h[j] = u; heapq.heappush(q, (-u, j))
        return h
    def widen(c, R):                          # hold a constraint R metres along the road so smoothing keeps it
        o = c.copy()
        for i in np.nonzero(c > .02)[0]:
            for j in near(int(i), R): o[j] = max(o[j], c[i] + H[i] - H[j])
        return o
    base = widen(base, 14.0); h = cone(base)
    for it in range(3):
        c = base.copy(); np.maximum.at(c, ci, H[cj] + h[cj] + CLEAR - H[ci])
        h = cone(np.maximum(widen(c, 14.0), 0))
    # Vertical curves: diffusion along the graph (about 12 m sigma), coupled across overlapping connected ribbons.
    I = np.array([i for i in nb for j in nb[i]]); J = np.array([j for i in nb for j in nb[i]]); L = np.array([nb[i][j] for i in nb for j in nb[i]])
    wt = 1 / np.maximum(L, 1.5)
    hot = (h[A] > .02) | (h[B] > .02)
    HA, HB, HD = A[hot], B[hot], d[hot]
    y = H + h
    for it in range(52):
        if it in (26, 34, 42): h = cone(h, .085); y = H + h        # iron out what coupling made too steep
        near_y = np.abs(y[HA] - y[HB]) < 2.6
        a, b = HA[near_y], HB[near_y]; cw = .5 * np.exp(-HD[near_y] ** 2 / 50)
        ws = np.bincount(I, wt, N) + np.bincount(a, cw, N)
        # Diffuse h (terrain itself is smooth) but couple absolute heights.
        q = np.bincount(I, wt * h[J], N) + np.bincount(a, cw * (y[b] - H[a]), N)
        h = np.maximum(.4 * h + .6 * q / np.maximum(ws, 1e-9), 0); y = H + h
    h = np.maximum(h - .03, 0); y = H + h
    gr = np.abs(y[I] - y[J]) / L
    log("samples", N, "raised", (h > 0).sum(), "grade max %.3f p99.9 %.3f" % (gr[L > 2].max(), np.percentile(gr[L > 2], 99.9)))
    # Two surfaces fighting for the same spot: heights above ground differ by more than the road's own slope explains.
    dy = np.abs(h[A] - h[B])
    bad = (d < hw[A] + hw[B] - .7) & (dy > .3 + .065 * d) & (np.abs(y[A] - y[B]) < 3.3) & (A < B)
    return dict(X=X, h=h, y=y, HS=H, order=order, sway=sway, nb=dict(nb), wet=wet, T=T, bad=list(zip(A[bad].tolist(), B[bad].tolist())))

def priority(w):
    if is_bridge(w) and w["cls"] < 5: return 100
    return [80, 60, 50, 40, 30, 20, 20][w["cls"]] - (5 if w["order"] else 0)

def stage_heights():
    D = pickle.load(open(CACHE + "/a.pkl", "rb")); D["land_u"] = unary_union(D["land"]); allw = D["ways"]
    ways = main_component(allw)
    D["bld"] = CITY.load_buildings(proj, RAW); D["replaced"] = list(getattr(CITY, "_replaced", []))
    fit_widths(ways, STRtree([b[0] for b in D["bld"]]) if D["bld"] else None); log("buildings", len(D["bld"]))
    safe = set()                              # ids that hold the network together: never dropped
    def bkm(W): return {k: sum(w["len"] for w in W if is_bridge(w, k)) for k in BRIDGES}
    for w in allw: w["len"] = LineString([proj(*q) for q in w["pts"]]).length
    def measure(W):
        for w in W: w["len"] = LineString([proj(*q) for q in w["pts"]]).length
        return sum(w["len"] for w in W), bkm(W)
    def harmless(W, V):
        (la, ba), (lb, bb) = measure(W), measure(V)
        return la - lb < 700 and all(bb[k] > .93 * ba[k] - 60 for k in ba)
    for it in range(16):
        R = solve_heights(D, ways); cnt = defaultdict(int)
        for i, j in R["bad"]:
            a, b = int(R["sway"][i]), int(R["sway"][j])
            if a != b: cnt[(a, b)] += 1
        gone = set(); names = []
        for (a, b), n in sorted(cnt.items(), key=lambda t: -t[1]):
            if n < 3 or a in gone or b in gone or len(gone) >= 12: continue
            pa, pb = priority(ways[a]), priority(ways[b])
            for v in ((a, b) if pa <= pb else (b, a)):
                if ways[v]["id"] in safe: continue
                now = main_component([w for i, w in enumerate(ways) if i not in gone])
                new = main_component([w for i, w in enumerate(ways) if i not in gone and i != v])
                if harmless(now, new): gone.add(v); names.append(ways[v]["name"] or ways[v]["hw"]); break
                safe.add(ways[v]["id"])
        log("pass", it, "ways", len(ways), "conflict samples", len(R["bad"]), "pairs", len(cnt), "drop", names)
        if not gone: break
        ways = main_component([w for i, w in enumerate(ways) if i not in gone])
    report_bridges(ways, allw)
    D.update(R); D["ways"] = ways
    kept = {w["id"] for w in ways}; D["lost"] = [w for w in allw if w["id"] not in kept]
    pickle.dump(D, open(CACHE + "/c.pkl", "wb"))

def stage_geo():
    import city_mesh; city_mesh.run(sys.modules[__name__])

if __name__ == "__main__":
    os.environ["CITY"] = NAME; sys.modules["build_city"] = sys.modules["__main__"]
    os.makedirs(CACHE, exist_ok=True); os.makedirs(OUT, exist_ok=True)
    for s in sys.argv[2:] or ["net", "solve", "heights", "geo"]:
        globals()["stage_" + s]()
        log("done", s)
