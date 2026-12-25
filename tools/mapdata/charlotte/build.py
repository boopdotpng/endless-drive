"""Bakes Charlotte through the shared build_city.py.
Usage: tools/.venv/bin/python tools/mapdata/charlotte/build.py [net] [heights] [geo] ...
Order for a clean build: prepare.py, heights.py, this, extras.py. Stages are those of build_city.py.
The only local change to the pipeline: the freeway is dug into the ground where city streets cross over it."""
import heapq, math, os, pickle, sys
from collections import defaultdict
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "..")]
os.environ["CITY"] = "charlotte"
import numpy as np
import shapely, shapely.ops
from shapely.geometry import LineString
import build_city as bc
import common

bc.RAW = common.RAW
CUT, HOLD, GRADE, RAMP = 6.4, 45.0, 0.035, 0.06; ABUT = 13.0   # depth m, half length at full depth m, freeway and ramp grades into the cut

def road_depths(ground):
    """(x, z, depth) of every ground-level road sample: freeway in the cut, ramps climbing out of it, streets at zero."""
    pos, nb, kind, br = [], defaultdict(list), [], []; key = {}
    def node(p, k, b, shared):
        q = (round(p[0], 2), round(p[1], 2))
        if shared and q in key: i = key[q]; kind[i] = min(kind[i], k); br[i] &= b; return i
        pos.append(p); kind.append(k); br.append(b)
        if shared: key[q] = len(pos) - 1
        return len(pos) - 1
    free, over, ramp = [], [], []
    for e in common.load("roads"):
        t = e["tags"]; b = "bridge" in t; k = {"motorway": 2, "motorway_link": 1}.get(t["highway"], 0)
        P = common.line(e); L = LineString(P)
        if L.length < .5: continue
        if k == 2 and not b: free.append(L)
        if k == 1 and not b: ramp.append(L)
        if k == 0 and b: over.append(L)
        ids = [node(P[0], k, b, True)]
        for p, q in zip(P, P[1:]):
            n = max(1, int(math.dist(p, q) // 7))
            for m in range(1, n): ids.append(node((p[0] + (q[0] - p[0]) * m / n, p[1] + (q[1] - p[1]) * m / n), k, b, False))
            ids.append(node(q, k, b, True))
        for i, j in zip(ids, ids[1:]):
            d = math.dist(pos[i], pos[j]); nb[i].append((j, d)); nb[j].append((i, d))
    hits = [p for o in over for f in free if o.intersects(f) for p in shapely.get_parts(o.intersection(f)) if p.geom_type == "Point"]
    under = [p for o in over for f in ramp if o.intersects(f) for p in shapely.get_parts(o.intersection(f)) if p.geom_type == "Point"]
    P = np.array([(p.x, p.y) for p in hits]); X = np.array(pos); kind, br = np.array(kind), np.array(br); N = len(X)
    c = np.zeros(N); m = kind == 2
    c[m] = np.maximum(CUT - GRADE * np.maximum(np.min(np.hypot(X[m, None, 0] - P[None, :, 0], X[m, None, 1] - P[None, :, 1]), 1) - HOLD, 0), 0)
    def spread(seed, g, best):                 # along ramps only
        q = [(-best * v, i) for i, v in seed.items()]; heapq.heapify(q); val = dict(seed)
        while q:
            v, i = heapq.heappop(q); v = -best * v
            if best * (v - val[i]) < 0: continue
            for j, d in nb[i]:
                if kind[j] != 1: continue
                u = v - best * g * d
                if j not in val or best * (u - val[j]) > 1e-6: val[j] = u; heapq.heappush(q, (-best * u, j))
        return val
    down = spread({int(i): c[i] for i in np.nonzero(m & (c > 0))[0]}, RAMP * .6, 1)
    street = spread({int(i): 0.0 for i in np.nonzero(kind == 0)[0]}, RAMP, -1)
    lk = np.nonzero(kind == 1)[0]; seed = {}
    for p in under:                            # a ramp that passes under a street needs the full depth there
        d = np.hypot(X[lk, 0] - p.x, X[lk, 1] - p.y); seed.update({int(i): CUT for i in lk[d < 14]})
    deep = spread(seed, RAMP * 1.3, 1)
    for i in lk: c[i] = max(min(down.get(i, 0), street.get(i, 99)), deep.get(i, 0), 0)
    # Even out freeway and ramp profiles: cut and fill, streets stay where they are.
    G = ground(X[:, 0], X[:, 1]); y = G - c; mv = kind > 0
    I = np.array([i for i in nb for _ in nb[i]]); J = np.array([j for i in nb for j, _ in nb[i]]); w = 1 / np.maximum([d for i in nb for _, d in nb[i]], 1.5)
    ws = np.maximum(np.bincount(I, w, N), 1e-9)
    for _ in range(140): y = np.where(mv, .5 * y + .5 * np.bincount(I, w * y[J], N) / ws, y)
    c = G - y; keep = ~br
    # The first metres of a street bridge stand on their abutment, so the junction before it does not sag into the cut.
    q = [(0.0, int(i)) for i in np.nonzero((kind == 0) & ~br)[0]]; heapq.heapify(q); far = {i: 0.0 for _, i in q}
    while q:
        d, i = heapq.heappop(q)
        for j, l in nb[i]:
            if kind[j] == 0 and br[j] and d + l < min(far.get(j, 1e9), ABUT): far[j] = d + l; heapq.heappush(q, (d + l, j))
    for i in far:
        if br[i]: keep[i] = True; c[i] = 0
    print("  streets cross the freeway at", len(hits), "points; samples in the cut", int((c[keep] > .5).sum()))
    return X[keep], c[keep]

def level_pads(h):
    """Flat ground under the venues; the parking deck sits at the height of its street."""
    X, Z = np.meshgrid(bc.GX0 + bc.STEP * np.arange(bc.GNX), bc.GZ0 + bc.STEP * np.arange(bc.GNZ)); H = bc.Height(h.copy())
    roads = shapely.STRtree([LineString(common.line(e)) for e in common.load("roads")])
    for e in common.load("buildings"):
        if e["id"] not in common.PADS: continue
        g = common.polygon(e).convex_hull; w = common.PADS[e["id"]]
        if e["id"] == common.DECK:
            r = roads.geometries[roads.nearest(g)]; p = shapely.ops.nearest_points(r, g)[0]; y = float(H(p.x, p.y))
        else: c = np.array(g.segmentize(10).exterior.coords); y = float(np.median(H(c[:, 0], c[:, 1])))
        d = shapely.distance(g.buffer(5), shapely.points(X, Z)); k = np.clip(1 - d / w, 0, 1); k = k * k * (3 - 2 * k); h = h * (1 - k) + y * k
    return h

def splat(X, c):
    """Road sample values spread onto the terrain grid: each point takes the value of the roads near it, fading out about 25 m away."""
    xs = bc.GX0 + bc.STEP * np.arange(bc.GNX); zs = bc.GZ0 + bc.STEP * np.arange(bc.GNZ); num = np.zeros((bc.GNZ, bc.GNX)); den = np.full_like(num, 1 / 22.0 ** 4)
    for (x, z), v in zip(X, c):
        i = int((x - bc.GX0) / bc.STEP); j = int((z - bc.GZ0) / bc.STEP); a, b = max(i - 5, 0), max(j - 5, 0)
        d2 = (xs[None, a:i + 7] - x) ** 2 + (zs[b:j + 7, None] - z) ** 2; w = 1 / (d2 + 9) ** 2; num[b:j + 7, a:i + 7] += w * v; den[b:j + 7, a:i + 7] += w
    return num / den

_heights = bc.build_heights
def build_heights(land):
    """Dig: every grid point takes the depth of the roads near it, back to grade about 25 m away."""
    h = level_pads(_heights(land)); X, c = road_depths(bc.Height(h))
    cut = splat(X, c); np.save(bc.CACHE + "/cut.npy", cut); return h - cut
bc.build_heights = build_heights

def turnarounds():
    """Loops at the map edge joining each freeway's way out to its way in, so the through routes stay drivable."""
    f = bc.CACHE + "/a.pkl"; D = pickle.load(open(f, "rb")); W = D["ways"]; k = lambda p: (round(p[0], 7), round(p[1], 7))
    outs, ins = defaultdict(int), defaultdict(int)
    for w in W:
        for a, b in zip(w["pts"], w["pts"][1:]):
            outs[k(a)] += 1; ins[k(b)] += 1
            if not w["one"]: outs[k(b)] += 1; ins[k(a)] += 1
    hwy = [w for w in W if w["cls"] in (0, 5)]
    ends = [w for w in hwy if not outs[k(w["pts"][-1])]]; starts = [w for w in hwy if not ins[k(w["pts"][0])]]
    pair = sorted((math.dist(bc.proj(*a["pts"][-1]), bc.proj(*b["pts"][0])), i, j) for i, a in enumerate(ends) for j, b in enumerate(starts))
    ue, us, n = set(), set(), 0
    for d, i, j in pair:
        if d > 420 or i in ue and j in us: continue
        ue.add(i); us.add(j); a, b = ends[i], starts[j]
        p, q = np.array(bc.proj(*a["pts"][-1])), np.array(bc.proj(*b["pts"][0]))
        u = p - np.array(bc.proj(*a["pts"][-2])); v = np.array(bc.proj(*b["pts"][1])) - q; r = max(170, d * 1.4)
        u, v = u / np.hypot(*u) * r, v / np.hypot(*v) * r; t = np.linspace(0, 1, 28)[:, None]
        c = (2*t**3 - 3*t**2 + 1) * p + (t**3 - 2*t**2 + t) * u + (3*t**2 - 2*t**3) * q + (t**3 - t**2) * v
        pts = [(bc.LON0 + x / bc.KX, bc.LAT0 - z / bc.KZ) for x, z in c]; pts[0], pts[-1] = a["pts"][-1], b["pts"][0]
        W.append({**a, "id": -1 - n, "pts": pts, "cls": 5, "fw": 1, "bw": 0, "br": False, "order": 0, "name": "", "nm": "", "core": False}); n += 1
        print("  turnaround %.0f m apart at %s, %s to %s" % (d, p.round(), a["name"], b["name"]))
    pickle.dump(D, open(f, "wb"))

def ease():
    """Long vertical curves for the freeway: humps over streets are drawn out by raising their approaches, never by lowering the crest."""
    f = bc.CACHE + "/c.pkl"; D = pickle.load(open(f, "rb")); X, H, y, order, sway, W, nb = D["X"], D["HS"], D["y"].copy(), D["order"], D["sway"], D["ways"], D["nb"]; N = len(X)
    hw = np.array([w["hw"] for w in W])[sway]; fast = np.array([w["cls"] in (0, 5) for w in W])[sway]; I = np.array([i for i in nb for _ in nb[i]]); J = np.array([j for i in nb for j in nb[i]]); w = 1 / np.maximum([nb[i][j] for i in nb for j in nb[i]], 1.5)
    slow = np.zeros(N, bool); slow[I[~fast[J]]] = True; mv = fast & ~slow          # ends of ramps keep the height of their street
    A, B = shapely.STRtree(shapely.points(X)).query(shapely.points(X), predicate="dwithin", distance=18.0); d = np.hypot(*(X[A] - X[B]).T); m = (A != B) & (d < hw[A] + hw[B] + .5); A, B, d = A[m], B[m], d[m]; dy = y[A] - y[B]
    over = dy > 3.6; low = H.copy(); np.maximum.at(low, A[over], y[B[over]] + np.minimum(dy[over], 5.4)); low = np.minimum(low, y); roof = np.full(N, 1e9); np.minimum.at(roof, B[over], y[A[over]] - np.minimum(dy[over], 5.4)); roof = np.maximum(roof, y)
    side = (np.abs(dy) < 1.5) & fast[A] & fast[B]; A, B = A[side], B[side]; cw = .4 * np.exp(-d[side] ** 2 / 50); ws = np.bincount(I, w, N) + np.bincount(A, cw, N); new = y.copy()
    for _ in range(170):
        q = (np.bincount(I, w * new[J], N) + np.bincount(A, cw * new[B], N)) / np.maximum(ws, 1e-9); new = np.where(mv, np.clip(.45 * new + .55 * q, np.maximum(low, H), roof), new)
    D["y"], D["h"] = new, np.maximum(new - H, 0); pickle.dump(D, open(f, "wb")); L = 1 / w; g = np.abs(new[I] - new[J]) / L
    print("  freeway eased: raised by up to %.1f m, lowered by up to %.1f m, steepest %.3f (was %.3f)" % ((new - y).max(), (y - new).max(), g[mv[I] & (L > 2)].max(), (np.abs(y[I] - y[J]) / L)[mv[I] & (L > 2)].max()))

# ---------------------------------------------------------------- geo: mapped solids with their base heights, towers left to extras.py
def patch_mesh():
    import city_mesh as cm
    solids = [b for b in pickle.load(open(bc.CACHE + "/solids.pkl", "rb"))["solids"] if b["g"].geom_type == "Polygon" and b["g"].area > 14]
    cut, ground, drape, calls = cm.cut_buildings, cm.emit_ground, cm.drape, []
    def cut_buildings(B, R, own, polys, HF):
        if calls: return cut(B, R, own, polys, HF)
        calls.append(1); rest = [b for b in solids if not b["mine"] and not b["home"]]
        out, n = cut([(b["g"].simplify(.4), b["h"], common.look(b)) for b in rest if b["y0"] < 3 and b["kind"] != "roof"], R, own, polys, HF)
        out = [(p, h, y, u if u or h < 60 else -1.5) for p, h, y, u in out]          # mapped shapes keep their outline: no invented setbacks
        up = [(b["g"].simplify(.4), b["h"], common.look(b), b["y0"]) for b in rest if b["y0"] >= 3]; return out + up, n
    def emit_ground(D, R, own, polys, HF, S, C, B, tiles):
        return ground(D, R, own, polys, HF, S, C, B + [(b["g"], b["h"], 0, 0.0) for b in solids if b["mine"]], tiles)   # yards round homes stay green
    def lay(polys, HF, dy, grid):
        if grid != 256.0: return drape(polys, HF, dy, grid)
        import build_city; H = np.load(bc.CACHE + "/low.npy"); return drape(polys, build_city.Height(H), -1.2, 64.0)   # hills here: follow the valley floors
    import city_props; place = city_props.place; ring = next(b["g"] for b in solids if b["id"] == common.BALLFIELD).convex_hull
    mine = [(g, 3.0, 0, 0.0) for g in [b["g"] for b in solids if b["mine"] or b["home"]] + [ring]]
    city_props.place = lambda D, chains, J, R, own, polys, lift, HF, S, B, *a: place(D, chains, J, R, own, polys, lift, HF, S, B + mine, *a)   # no trees on these either
    cm.cut_buildings, cm.emit_ground, cm.drape = cut_buildings, emit_ground, lay
    chain = cm.build_chains
    def build_chains(D):
        """A carriageway that loses a lane narrows over 1:12, so the merging lane never runs off the edge of a bridge."""
        chains, arms = chain(D)
        for c in chains:
            if c["cls"] not in (0, 5) and D["h"][c["s"]].max() < .25: continue
            w, t = c["hw"].copy(), c["t"]
            for i in range(1, len(w)): w[i] = max(w[i], w[i - 1] - (t[i] - t[i - 1]) / 12)
            for i in range(len(w) - 2, -1, -1): w[i] = max(w[i], w[i + 1] - (t[i + 1] - t[i]) / 12)
            c["hw"] = w
        return chains, arms
    cm.build_chains = build_chains; pieces = cm.road_pieces
    def road_pieces(D, chains, J, lift, *rest):
        """On raised merges the notch between two carriageways is open air right where lanes cross it: fill it like the shared bake does on flat ground."""
        R = pieces(D, chains, J, lift, *rest); allp, out, href, n = R["polys"], R["out"], R["href"], 0
        for c in {q for ch in chains for q in (ch["s"][0], ch["s"][-1])}:
            h = D["h"][c]
            if h < .25: continue
            spot = shapely.Point(*D["X"][c]).buffer(24); k = R["tree"].query(spot, predicate="intersects"); k = k[np.abs(href[k] - h) < 1.1]
            if len(k) < 3: continue
            u = shapely.union_all(out[k], grid_size=.001).intersection(spot); gap = u.buffer(2.4, quad_segs=3).buffer(-2.4, quad_segs=3).difference(u.buffer(.01)).intersection(spot.buffer(-3))
            for g in shapely.get_parts(gap):
                if g.geom_type != "Polygon" or g.area < .4: continue
                i = k[np.argmin(shapely.distance(allp[k], g.representative_point()))]; out[i] = shapely.union_all([out[i], g.buffer(.02)]); R["touched"][i] = True; n += 1
        print("  notches filled on raised merges", n); return R
    cm.road_pieces = road_pieces; edges = cm.emit_edges
    def emit_edges(D, chains, R, lift, HF, S, C, lanes, *rest):
        """Barriers end a car's half width clear of every lane, not just off its centre line."""
        edges(D, chains, R, lift, HF, S, C, lanes, *rest); P, st = np.asarray(lanes["points"], float).reshape(-1, 3), np.asarray(lanes["start"]); i = np.setdiff1d(np.arange(len(P) - 1), st[1:-1] - 1); A, B = P[i], P[i + 1]
        tree = shapely.STRtree(shapely.linestrings(np.stack([A[:, [0, 2]], B[:, [0, 2]]], 1))); y = (A[:, 1] + B[:, 1]) / 2; n = 0
        for soup, names in ((S, ("concrete", "neon_a", "neon_b")), (C, ("wall",))):
            for nm in names:
                for q, item in enumerate(soup.d.get(nm, [])):
                    T = item[1]; lo, hi = T[..., 1].min(1), T[..., 1].max(1); t, k = tree.query(shapely.convex_hull(shapely.multipoints(T[..., [0, 2]])), predicate="dwithin", distance=1.4)
                    bad = np.unique(t[(hi[t] > y[k] + .2) & (lo[t] < y[k] + 1.25) & (hi[t] - lo[t] < 9)]); keep = np.ones(len(T), bool); keep[bad] = False; n += len(bad); soup.d[nm][q] = tuple(None if v is None else v[keep] for v in item)
        print("  barrier faces cleared beside lanes", n)
    cm.emit_edges = emit_edges
    H = pickle.load(open(bc.CACHE + "/c.pkl", "rb"))["H"]
    for _ in range(9): P = np.pad(H, 1, mode="edge"); H = np.minimum.reduce([P[1 + a:P.shape[0] - 1 + a, 1 + b:P.shape[1] - 1 + b] for a in (-1, 0, 1) for b in (-1, 0, 1)])
    np.save(bc.CACHE + "/low.npy", H)

if __name__ == "__main__":
    os.makedirs(bc.CACHE, exist_ok=True); os.makedirs(bc.OUT, exist_ok=True)
    for s in sys.argv[1:] or ["net", "heights", "geo"]:
        if s == "geo": patch_mesh()
        getattr(bc, "stage_" + s)()
        if s == "net": turnarounds()
        if s == "heights": ease()
        bc.log("done", s)
