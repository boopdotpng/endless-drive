"""Bakes Miami through the shared build_city.py.
Usage: tools/.venv/bin/python tools/mapdata/miami/build.py [net] [heights] [geo]
Order for a clean build: heights.py, this with net heights, places.py, this with geo, trim.py.
Local changes: flat ground, sand left to src/worlds/miami, pastel stucco, hand-made footprints removed, no broadleaf trees."""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "..")]
os.environ["CITY"] = "miami"
import numpy as np
import build_city as bc
import common
from common import GROUND

bc.RAW = common.RAW
bc.CLS["living_street"] = 4                   # Espanola Way
bc.build_heights = lambda land: np.full((bc.GNZ, bc.GNX), GROUND)
_load_land = bc.load_land
def load_land():
    """The sand belongs to beach.gd: cut it out of the land the city engine paves."""
    bb, land, parks = _load_land(); sand = common.unary_union([common.polygon(e) for e in common.load("land") if e.get("tags", {}).get("natural") == "beach" and e["bounds"]["maxlon"] > -80.14])
    out = []
    for p in land:
        d = p.difference(sand.buffer(.5)); out += [q for q in getattr(d, "geoms", [d]) if q.area > 60]
    return bb, out, parks
bc.load_land = load_land

_fit = bc.fit_widths
def fit_widths(ways, btree):
    """Streets with kerbside parking keep room for it."""
    _fit(ways, btree)
    for w in ways:
        if w["name"] == "Ocean Drive": w["cls"] = 2            # orange sodium lamps, as on the avenues
        want = {"Ocean Drive": 6.0, "Collins Avenue": 6.6, "Washington Avenue": 8.6}.get(w["name"])
        if want and not w["br"]: w["hw"] = max(w["hw"], want - (2.2 if w["one"] else 0))
bc.fit_widths = fit_widths

_solve = bc.solve_heights
def solve_heights(D, ways):
    """Canals inside Miami Beach are crossed by low culverts, not by the 3 m humps meant for navigable water."""
    from shapely.geometry import box
    x0, z1 = bc.proj(-80.1475, 25.7870); x1, z0 = bc.proj(-80.1200, 25.8030); town = D["land_u"].intersection(box(x0, z0, x1, z1))
    R = _solve({**D, "land_u": common.unary_union([D["land_u"], town.buffer(17).buffer(-17)])}, ways)
    X, h, nb = R["X"], R["h"], R["nb"]; true_wet = ~bc.shapely.contains_xy(D["land_u"], X[:, 0], X[:, 1]); low = np.nonzero(true_wet & ~R["wet"] & (h < .35))[0]; best = {}
    q = [(0.0, int(i)) for i in low]
    while q:
        d, i = q.pop(0)
        if d > 14 or best.get(i, 1e9) <= d: continue
        best[i] = d; q += [(d + l, j) for j, l in nb[i].items()]
    for i, d in best.items(): h[i] = max(h[i], .35 * max(0, 1 - max(d - 3, 0) / 11)); R["y"][i] = R["HS"][i] + h[i]
    for w in ways:
        if w["name"] == "Ocean Drive": w["hw"] = 6.0
    return {**R, "wet": true_wet}
bc.solve_heights = solve_heights

def turnarounds():
    """Highways that leave the expanded map get turnaround loops so every freeway stays drivable both ways."""
    import math, pickle
    from collections import Counter
    f = bc.CACHE + "/a.pkl"; D = pickle.load(open(f, "rb")); W = D["ways"]; k = lambda p: (round(p[0], 7), round(p[1], 7))
    outs, ins = Counter(), Counter()
    for w in W:
        for a, b in zip(w["pts"], w["pts"][1:]):
            outs[k(a)] += 1; ins[k(b)] += 1
            if not w["one"]: outs[k(b)] += 1; ins[k(a)] += 1
    edge = [w for w in W if w["cls"] == 0 and (min(p[0] for p in w["pts"]) < -80.232 or max(p[1] for p in w["pts"]) > 25.812 or min(p[1] for p in w["pts"]) < 25.738)]
    ends = [w for w in edge if not outs[k(w["pts"][-1])]]; starts = [w for w in edge if not ins[k(w["pts"][0])]]
    pair = sorted((math.dist(bc.proj(*a["pts"][-1]), bc.proj(*b["pts"][0])), i, j) for i, a in enumerate(ends) for j, b in enumerate(starts)); ue, us = set(), set()
    for d, i, j in pair:
        if d > 300 or i in ue or j in us: continue
        ue.add(i); us.add(j); a, b = ends[i], starts[j]; p, q = np.array(bc.proj(*a["pts"][-1])), np.array(bc.proj(*b["pts"][0]))
        u = p - np.array(bc.proj(*a["pts"][-2])); v = np.array(bc.proj(*b["pts"][1])) - q; r = max(190, d * 1.8); u, v = u / np.hypot(*u) * r, v / np.hypot(*v) * r; t = np.linspace(0, 1, 28)[:, None]
        c = (2*t**3 - 3*t**2 + 1) * p + (t**3 - 2*t**2 + t) * u + (3*t**2 - 2*t**3) * q + (t**3 - t**2) * v
        pts = [common.unproj(*xz) for xz in c]; pts[0], pts[-1] = a["pts"][-1], b["pts"][0]
        W.append({**a, "id": -1 - i, "pts": pts, "cls": 5, "fw": 2, "bw": 0, "name": "", "nm": "", "br": a["br"], "core": False}); print("  turnaround %.0f m apart" % d, a["name"], p.round())
    pickle.dump(D, open(f, "wb"))

def paint_town():
    """Pastels on the beach, modern glass in Brickell/Downtown, vibrant Wynwood murals, warm Little Havana stucco."""
    import pickle, city_mesh as cm, city_props as cp
    hx = lambda s: [int(s[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    soft = np.array([hx(c) for c in "f3cfd0 bfe0da f4e8c2 d6cce6 f5d8bd cfe6d0 c6dbee f5f0e4 f2efe6 eedcc4 f7f3ea".split()])
    pale = np.array([hx(c) for c in "d8d0c2 c9c2b6 e2dccf bdb8b0 d5c6ae cfd2d0".split()])
    glass = np.array([hx(c) for c in "6b9eb0 5b849e 78a8b2 8aa6b8 4e7890 8eb0ba".split()])
    wynwood = np.array([hx(c) for c in "f08ea2 6bc7c2 f4be58 a782db ef7c5c 76c98e f2ece0 5ba2db".split()])
    havana = np.array([hx(c) for c in "efd0a4 eab898 f4e4bd d7c9b0 e8c49e c8d8c4 f2ece0".split()])
    def h11(p): p = np.modf(p * .1031)[0]; p = p * (p + 33.33); p = p * (p + p); return np.modf(p)[0]
    from shapely import STRtree, LineString, Point
    M = pickle.load(open(common.CACHE + "/c.pkl", "rb")); busy = STRtree([LineString(M["X"][w["s"]]) for w in M["ways"] if w["cls"] in (1, 2, 3)])
    A = np.arange(3, 250); real = cm.emit_buildings
    def emit(B, HF, S, C, name="facade", detail=True):
        n0 = len(S.d[name]); real(B, HF, S, C, name, detail)
        for k in range(n0, len(S.d[name])):
            key, P, N, U, W, col = S.d[name][k]; f = np.concatenate([col[:, 0], W[:, 0, :2]], 1); u, first, inv = np.unique(np.round(f, 4), axis=0, return_index=True, return_inverse=True); new = np.zeros((len(u), 4))
            up = np.zeros(len(u))          # the shader puts shops below 4.5 m: homes and far blocks start above that line, foundations included
            for i, r in enumerate(u):
                x, z = P[first[i], 0, 0], P[first[i], 0, 2]; up[i] = 6.3 if name == "lod" or not len(busy.query(Point(x, z), "dwithin", 26)) else 0; r = r.copy(); r[4] += up[i]; q = float(cm.hash01(r[0] * 91, r[3] * 57, r[4])); beach = x > -3300; h = r[4]; st = r[5]
                if beach:
                    c = soft[int(q * len(soft))]
                elif st > 0.78 and h - up[i] > 48:
                    c = glass[int(q * len(glass))]
                elif -5650 < x < -4200 and -3300 < z < -1300:
                    c = wynwood[int(q * len(wynwood))]
                elif x < -5400 and 500 < z < 2400:
                    c = havana[int(q * len(havana))]
                else:
                    c = pale[int(q * len(pale))]
                w = h11(np.floor(h * 7.0) + A + 9.4); lit = (beach or (x < -3300 and h - up[i] > 48)) and h - up[i] > 12 and q > .65; ok = A[(w > .67) if lit else (w > .602) & (w < .655)]
                a = (ok[int(q * 977) % len(ok)] if len(ok) else 128) / 255; new[i] = [*((.35 * r[:3] + .65 * c) if r[2] > r[0] else c), a]
            lift = up[inv.ravel()][:, None] * (W[:, :1, 1] >= 0); U = U.copy(); W = W.copy(); U[..., 1] += lift; W[..., 0] += up[inv.ravel()][:, None]
            S.d[name][k] = (key, P, N, U, W, np.repeat(new[inv.ravel()][:, None], 3, 1))
    cm.emit_buildings = emit; place = cp.place
    def fewer(*a):
        pr, n = place(*a); org = pr.d
        for t in org:
            if "tree" in org[t]: org[t]["tree"] = []                      # places.py plants palms instead
            if not org[t].get("tree"): org[t].pop("tree", None)
            org[t].pop("tank", None)
        return pr, n
    cp.place = fewer

def geo():
    import pickle, city_mesh
    paint_town(); D = pickle.load(open(common.CACHE + "/c.pkl", "rb")); hero = set(pickle.load(open(common.CACHE + "/hero.pkl", "rb"))); D["bld"] = [b for i, b in enumerate(D["bld"]) if i not in hero]
    bc.CACHE = common.CACHE + "/geo"; os.makedirs(bc.CACHE, exist_ok=True); pickle.dump(D, open(bc.CACHE + "/c.pkl", "wb")); print("hand-made footprints", len(hero)); city_mesh.run(bc)

if __name__ == "__main__":
    os.makedirs(bc.CACHE, exist_ok=True); os.makedirs(bc.OUT, exist_ok=True)
    for s in sys.argv[1:] or ["net", "heights", "geo"]:
        (geo if s == "geo" else getattr(bc, "stage_" + s))()
        if s == "net": turnarounds()
        bc.log("done", s)
