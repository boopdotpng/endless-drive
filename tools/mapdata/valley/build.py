"""Bakes the San Fernando Valley through the shared build_city.py.
Usage: tools/.venv/bin/python tools/mapdata/valley/build.py [net] [heights] [geo] ...
Order for a clean build: era.py, this, dressing.py. Stages are those of build_city.py.
Local changes to the pipeline, all because of the hills: a 4 m terrain grid, road profiles solved first
and the ground cut and filled to meet them, and surfaces for a suburb instead of a paved city."""
import os, pickle, sys
from collections import defaultdict
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "..")]
os.environ["CITY"] = "valley"
import numpy as np
import shapely
from shapely import STRtree
from shapely.geometry import LineString
import build_city as bc
import common as co
from common import log

bc.RAW = co.CACHE + "/raw"
EDGE = (-3215.0, -2700.0, 3215.0, 2690.0)      # everything drivable stays inside
bc.STEP = 4.0; bc.GNX, bc.GNZ = int(bc.CITY.GRID[2] / 4) + 1, int(bc.CITY.GRID[3] / 4) + 1
XS = bc.GX0 + bc.STEP * np.arange(bc.GNX); ZS = bc.GZ0 + bc.STEP * np.arange(bc.GNZ)
FLAT = 5.2                                     # m beyond the kerb that share the road's height
#          mwy  prim  sec   tert  res   mlink link
SIGMA = [70.0, 40.0, 26.0, 24.0, 15.0, 32.0, 20.0]     # smoothing length along the road, m
GRADE = [.05, .075, .10, .11, .21, .065, .10]
CLEAR = 5.6

def build_heights(land):
    x0, z0, w, d = bc.CITY.GRID; co.prefetch(15, x0, z0, x0 + w, z0 + d)
    H = co.Dem(15, x0, z0, x0 + w, z0 + d)(*np.meshgrid(XS, ZS))
    return bc.gauss(H, 1.0)
bc.build_heights = build_heights

def prepare():
    """Roads cut at the map edge, without the two short underpasses that have no room here."""
    os.makedirs(bc.RAW, exist_ok=True); x0, z0, x1, z1 = EDGE; out = []
    for e in co.load("roads"):
        t = e["tags"]
        if t.get("tunnel") and t.get("layer") == "-1": continue
        t.pop("tunnel", None); run = []; P = co.line(e); G = [(g["lat"], g["lon"]) for g in e["geometry"]]
        def close():
            if len(run) > 1: out.append({**e, "geometry": [dict(lat=a, lon=b) for a, b in run]})
            run.clear()
        for k, p in enumerate(P):
            q = P[k - 1] if k else p; c = LineString([q, p]).intersection(shapely.box(*EDGE)) if p != q else shapely.Point(p).intersection(shapely.box(*EDGE)); inside = x0 < p[0] < x1 and z0 < p[1] < z1; was = k and x0 < q[0] < x1 and z0 < q[1] < z1
            if k and inside != bool(was) and c.geom_type == "LineString":
                r = max(c.coords, key=lambda v: np.hypot(v[0] - (p if was else q)[0], v[1] - (p if was else q)[1]) * -1); lon, lat = co.unproj(*r); run.append((round(lat, 7), round(lon, 7)))
            if inside: run.append(G[k])
            elif was: close()
        close()
    import json
    json.dump(dict(elements=out), open(bc.RAW + "/roads.json", "w")); json.dump(dict(elements=[e for e in co.load("land") if e["type"] != "node"]), open(bc.RAW + "/land.json", "w"))
    log("road pieces inside the map", len(out))

def turnarounds():
    """Loops at the map edge joining each freeway's way out to its way in, so the through routes stay drivable."""
    f = bc.CACHE + "/a.pkl"; D = pickle.load(open(f, "rb")); W = D["ways"]; k = lambda p: (round(p[0], 7), round(p[1], 7))
    outs, ins = defaultdict(int), defaultdict(int)
    for w in W:
        for a, b in zip(w["pts"], w["pts"][1:]):
            outs[k(a)] += 1; ins[k(b)] += 1
            if not w["one"]: outs[k(b)] += 1; ins[k(a)] += 1
    P = lambda p: np.array(bc.proj(*p)); hwy = [w for w in W if w["cls"] == 0]
    ends = [w for w in hwy if not outs[k(w["pts"][-1])]]; starts = [w for w in hwy if not ins[k(w["pts"][0])]]
    log("freeway ends", [(w["name"], P(w["pts"][-1]).round().tolist()) for w in ends], "starts", [(w["name"], P(w["pts"][0]).round().tolist()) for w in starts])
    pair = sorted((np.hypot(*(P(a["pts"][-1]) - P(b["pts"][0]))), i, j) for i, a in enumerate(ends) for j, b in enumerate(starts)); ue, us, n = set(), set(), 0
    for d, i, j in pair:
        if d > 160 or (i in ue and j in us): continue
        ue.add(i); us.add(j); a, b = ends[i], starts[j]; p, q = P(a["pts"][-1]), P(b["pts"][0])
        u = p - P(a["pts"][-2]); v = P(b["pts"][1]) - q; r = max(190, d * 1.4); u, v = u / np.hypot(*u) * r, v / np.hypot(*v) * r; t = np.linspace(0, 1, 28)[:, None]
        c = (2*t**3 - 3*t**2 + 1) * p + (t**3 - 2*t**2 + t) * u + (3*t**2 - 2*t**3) * q + (t**3 - t**2) * v
        pts = [co.unproj(x, z) for x, z in c]; pts[0], pts[-1] = a["pts"][-1], b["pts"][0]
        W.append({**a, "id": -1 - n, "pts": pts, "cls": 5, "fw": 1, "bw": 0, "br": False, "order": 0, "name": "", "nm": ""}); n += 1
        log("turnaround", round(d), "m apart at", p.round(), a["name"])
    pickle.dump(D, open(f, "wb"))

def fit_widths(ways, btree):
    """Real streets here are generous; hill streets are narrow and have no kerbside parking."""
    HF = bc.Height(pickle.load(open(bc.CACHE + "/a.pkl", "rb"))["H"])
    for w in ways:
        P = np.array([bc.proj(*q) for q in w["pts"]]); y = HF(P[:, 0], P[:, 1]).mean(); n = w["fw"] + w["bw"]; hill = y > 75
        w["hw"] = bc.half_width(w)
        if w["cls"] == 4: w["hw"] = 4.3 if hill else 5.6
        if "Mulholland" in w["name"]: w["hw"] = 5.6 if n < 3 else n * 1.75 + .8
        elif hill and w["cls"] in (2, 3) and n < 3: w["hw"] = 5.0
bc.fit_widths = fit_widths

_solve = bc.solve_heights
def solve_heights(D, ways):
    """Road profiles over the raw ground, then the ground reshaped around them."""
    if "DEM" not in D: D["DEM"] = D["H"].copy()
    D["H"] = bc.gauss(D["DEM"], 2.0)
    R = _solve(D, ways); X, order, sway, nb = R["X"], R["order"], R["sway"], R["nb"]; N = len(X)
    hw = np.array([w["hw"] for w in ways])[sway]; cls = np.array([w["cls"] for w in ways])[sway]
    sig = np.full(N, 0.0); gmax = np.full(N, 9.0); bridge = np.ones(N, bool)
    for w in ways:                             # a shared node follows the bigger road
        s = w["s"]; sg = SIGMA[w["cls"]]; g = GRADE[w["cls"]]
        if "Mulholland" in w["name"]: sg, g = 34.0, .085
        sig[s] = np.maximum(sig[s], sg); gmax[s] = np.minimum(gmax[s], g)
        if not w["br"]: bridge[s] = False
    I = np.array([i for i in nb for _ in nb[i]]); J = np.array([j for i in nb for j in nb[i]]); L = np.array([nb[i][j] for i in nb for j in nb[i]])
    tree = STRtree(shapely.points(X)); A, B = tree.query(shapely.points(X), predicate="dwithin", distance=24.0); m = A != B; A, B = A[m], B[m]
    d = np.hypot(*(X[A] - X[B]).T); m = d < hw[A] + hw[B] + .5; A, B, d = A[m], B[m], d[m]
    from graph import within                # ids closer than R along the road
    T = R["T"]; up = (order[A] > order[B]) & (np.abs((T[A] * T[B]).sum(1)) < .93)      # not the twin carriageway
    ca, cb = A[up], B[up]; far = ~within(nb, ca, cb, 95.0); ca, cb = ca[far], cb[far]
    base = bc.Height(D["DEM"])(X[:, 0], X[:, 1]); y = base.copy()
    # Bridges span the gap: start them on the line between their abutments.
    for _ in range(400):
        q = np.bincount(I, y[J] / L, N) / np.maximum(np.bincount(I, 1 / L, N), 1e-9); y[bridge] = q[bridge]
    dt = 9.0; wt = np.minimum(np.minimum(sig[I], sig[J]) ** 2 / (2 * 40) / np.maximum(L, 2.0) / 6.0, 4.0); deg = np.bincount(I, wt, N)
    pair = (order[A] == order[B]) & (d < 7); pa, pb = A[pair], B[pair]; cw = 1.2 * np.exp(-d[pair] ** 2 / 24)
    twin = (cls[A] == 0) & (cls[B] == 0) & (np.abs((T[A] * T[B]).sum(1)) > .93) & (d < 26) & (sway[A] != sway[B]); pa, pb, cw = np.concatenate([pa, A[twin]]), np.concatenate([pb, B[twin]]), np.concatenate([cw, np.full(twin.sum(), .7)])     # carriageways side by side stay level
    for it in range(170):
        close = np.abs(y[pa] - y[pb]) < 2.5
        num = y + np.bincount(I, wt * y[J], N) + np.bincount(pa, cw * close * y[pb], N) + .02 * base
        y = num / (1 + deg + np.bincount(pa, cw * close, N) + .02)
        if len(ca):                              # crossings: open the gap, mostly by lifting
            lack = np.maximum(y[cb] + CLEAR - y[ca], 0); u = np.zeros(N); np.maximum.at(u, ca, lack * .55); v = np.zeros(N); np.maximum.at(v, cb, lack * .3); y += u - v
        if it > 100:                             # grades
            e = (y[J] - y[I]); g = np.minimum(gmax[I], gmax[J]) * L; ex = np.where(np.abs(e) > g, e - np.sign(e) * g, 0); c = np.bincount(I, np.abs(ex) > 0, N); y += np.bincount(I, ex * .5, N) / np.maximum(c, 1)
    for _ in range(400):                       # last word to the grade limits
        e = y[J] - y[I]; g = np.minimum(np.minimum(gmax[I], gmax[J]) * 1.15, .24) * L; ex = np.where(np.abs(e) > g, e - np.sign(e) * g, 0); y += .45 * np.bincount(I, ex, N) / np.maximum(np.bincount(I, np.abs(ex) > 0, N), 1)
        if len(ca): lack = np.maximum(y[cb] + CLEAR - .3 - y[ca], 0); u = np.zeros(N); np.maximum.at(u, ca, lack * .5); y += u
    if len(ca): log("crossing gaps: min %.2f, p5 %.2f m over %d samples" % ((y[ca] - y[cb]).min(), np.percentile(y[ca] - y[cb], 5), len(ca)))
    # Embankments beside a bridge become walled ramps: fill the ground in from its surroundings and let the engine raise the road.
    near = reach(nb, np.nonzero(bridge)[0], 190.0, hold=np.unique(cb)); cand = bridge.copy(); cand[near] = True
    base = stamp(fill(D["DEM"], X, hw, cand), X, y, ways, ~cand); hc = y - bc.Height(base)(X[:, 0], X[:, 1]); lifted = cand & (hc > .05); ci = np.nonzero(cand)[0]
    k, m = tree.query(shapely.points(X[ci]), predicate="dwithin", distance=32.0); below = np.zeros(N, bool); below[ci[k[y[m] < y[ci[k]] - 2.0]]] = True
    lifted &= below | (bc.Height(D["DEM"])(X[:, 0], X[:, 1]) < y - .8)          # natural ground stays ground
    ok = bridge.copy(); ok[reach(nb, np.nonzero(bridge)[0], 190.0, hold=np.nonzero(~lifted & ~bridge)[0])] = True; lifted = ok
    fork = np.array([i for i in nb if len(nb[i]) > 2 and hc[i] < 1.4]); flat = reach(nb, fork, 26.0, hold=np.nonzero(hc >= 1.4)[0]); lifted[flat[hc[flat] < 1.4]] = False     # junctions stay on one kind of surface
    ground = ~lifted; D["H"] = H = stamp(fill(D["DEM"], X, hw, lifted), X, y, ways, ground)
    HF = bc.Height(H); hg = HF(X[:, 0], X[:, 1]); h = np.where(ground, 0.0, np.maximum(y - hg, 0)); yy = hg + h; off = np.abs(hg - y)[ground]
    log("ground follows road: p99 %.2f max %.2f m; raised samples %d, highest %.1f m" % (np.percentile(off, 99), off.max(), lifted.sum(), h.max()))
    gr = np.abs(yy[I] - yy[J]) / L; k = (L > 2) & ground[I] & ground[J]; log("grade p99 %.3f max %.3f" % (np.percentile(gr[k], 99), gr[k].max()))
    dy = np.abs(yy[A] - yy[B]); bad = (d < hw[A] + hw[B] - .7) & (dy > .5 + .25 * d) & (dy < 3.3) & (A < B)
    R.update(h=h, y=yy, HS=hg, bad=list(zip(A[bad].tolist(), B[bad].tolist())), wet=np.zeros(N, bool), hwS=hw); return R
bc.solve_heights = solve_heights

def reach(nb, seeds, R, hold):
    """Samples within R metres of the seeds along the road, not crossing into the roads underneath."""
    import heapq
    hold = set(hold.tolist()); dist = {int(i): 0.0 for i in seeds}; q = [(0.0, i) for i in dist]
    while q:
        e, v = heapq.heappop(q)
        if e > dist[v]: continue
        for u, l in nb[v].items():
            if e + l < R and u not in hold and e + l < dist.get(u, 1e9): dist[u] = e + l; heapq.heappush(q, (e + l, u))
    return np.array(sorted(dist))

def fill(dem, X, hw, sel):
    """Ground without the banks under the selected samples: a smooth sheet stretched across from both sides."""
    m = np.zeros(dem.shape, bool)
    for (x, z), r in zip(X[sel], hw[sel] + 17.0):
        i0, i1 = np.searchsorted(XS, (x - r, x + r)); j0, j1 = np.searchsorted(ZS, (z - r, z + r)); m[j0:j1, i0:i1] |= (XS[i0:i1] - x) ** 2 + (ZS[j0:j1, None] - z) ** 2 < r * r
    h = dem.copy(); j, i = np.nonzero(m); k = (i > 0) & (i < m.shape[1] - 1) & (j > 0) & (j < m.shape[0] - 1); j, i = j[k], i[k]
    for it in range(1400): h[j, i] += 1.0 * ((h[j - 1, i] + h[j + 1, i] + h[j, i - 1] + h[j, i + 1]) / 4 - h[j, i])
    return h

def stamp(dem, X, y, ways, ground):
    """Cut and fill: the ground takes the height of the nearest road, and returns to nature on a slope beyond."""
    seg = []
    for w in ways:
        s = np.array(w["s"]); k = ground[s[:-1]] & ground[s[1:]]
        seg.append(np.stack([s[:-1][k], s[1:][k], np.full(k.sum(), w["hw"])], 1))
    seg = np.concatenate(seg); a, b, hw = seg[:, 0].astype(int), seg[:, 1].astype(int), seg[:, 2]
    P, Q = X[a], X[b]; num = np.zeros(dem.size); den = np.zeros(dem.size); near = np.full(dem.size, 1e9)
    R = hw + FLAT + 30.0; n = int(np.ceil(R.max() / bc.STEP)) + 2; o = np.arange(-n, n + 1); ox, oz = [q.ravel() for q in np.meshgrid(o, o)]
    M = (P + Q) / 2; ci = np.round((M[:, 0] - bc.GX0) / bc.STEP).astype(int); cj = np.round((M[:, 1] - bc.GZ0) / bc.STEP).astype(int)
    for s in range(0, len(a), 2000):
        e = slice(s, s + 2000); i = ci[e][:, None] + ox; j = cj[e][:, None] + oz; ok = (i >= 0) & (i < bc.GNX) & (j >= 0) & (j < bc.GNZ)
        px = bc.GX0 + i * bc.STEP; pz = bc.GZ0 + j * bc.STEP; p, q = P[e], Q[e]; v = q - p; l2 = np.maximum((v ** 2).sum(1), 1e-6)[:, None]
        t = np.clip(((px - p[:, :1]) * v[:, :1] + (pz - p[:, 1:]) * v[:, 1:]) / l2, 0, 1); dd = np.hypot(px - p[:, :1] - t * v[:, :1], pz - p[:, 1:] - t * v[:, 1:])
        w = hw[e][:, None]; ok &= dd < w + FLAT + 30.0; g = 1 / (dd / w + .6) ** 6 * np.sqrt(l2); yy = y[a[e]][:, None] * (1 - t) + y[b[e]][:, None] * t
        ix = (j * bc.GNX + i)[ok]; num += np.bincount(ix, (g * yy)[ok], dem.size); den += np.bincount(ix, g[ok], dem.size); np.minimum.at(near, ix, (dd - w)[ok])
    r = (num / np.maximum(den, 1e-30)).reshape(dem.shape); near = near.reshape(dem.shape); has = near < 29 + FLAT
    diff = dem - r; width = np.clip(np.abs(diff) * 1.1, 6.0, 24.0); t = np.clip((near - FLAT) / width, 0, 1); t = t * t * (3 - 2 * t)
    np.save(bc.CACHE + "/near.npy", near.astype(np.float32))
    return np.where(has, r + diff * t, dem)

if __name__ == "__main__":
    for s in sys.argv[1:] or ["net", "heights", "geo"]:
        if s == "geo": import surfaces
        if s == "net": prepare()
        getattr(bc, "stage_" + s)()
        if s == "net": turnarounds()
        bc.log("done", s)
