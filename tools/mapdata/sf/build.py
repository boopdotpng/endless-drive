"""Bakes San Francisco through the shared build_city.py.
Usage: tools/.venv/bin/python tools/mapdata/sf/build.py [bld] [net] [heights] [geo]
What differs from the shared pipeline is all about the hills: a 4 m lidar terrain grid, street profiles that are level at every
crossing and steep between (profile.py), exact road surfaces taken from those profiles, and our own ground, kerbs and houses (surfaces.py)."""
import json, math, os, pickle, re, sys
from collections import defaultdict
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "..")]
os.environ["CITY"] = "sf"
import numpy as np
import shapely
from shapely import STRtree
from shapely.geometry import LineString, Point, box
import build_city as bc
import common as co
from common import log

bc.RAW = co.CACHE + "/raw"
EDGE = (-7420.0, -7680.0, 7440.0, 7700.0)      # everything drivable stays inside
bc.STEP = 4.0; bc.GNX, bc.GNZ = int(bc.CITY.GRID[2] / 4) + 1, int(bc.CITY.GRID[3] / 4) + 1
XS = bc.GX0 + bc.STEP * np.arange(bc.GNX); ZS = bc.GZ0 + bc.STEP * np.arange(bc.GNZ)

class Height:
    """Catmull-Rom surface through the 4 m grid, so crests are round between grid points too."""
    def __init__(s, g): s.g = g
    def __call__(s, x, z):
        x = (np.asarray(x, float) - bc.GX0) / bc.STEP; z = (np.asarray(z, float) - bc.GZ0) / bc.STEP; sh = np.broadcast(x, z).shape; x, z = np.broadcast_to(x, sh).ravel(), np.broadcast_to(z, sh).ravel(); out = np.empty(len(x))
        for a in range(0, len(x), 400000):
            X, Z = x[a:a + 400000], z[a:a + 400000]; i = np.clip(np.floor(X).astype(int), 0, bc.GNX - 2); j = np.clip(np.floor(Z).astype(int), 0, bc.GNZ - 2); u, v = X - i, Z - j
            w = lambda t: (((-.5 * t + 1) * t - .5) * t, (1.5 * t - 2.5) * t * t + 1, ((-1.5 * t + 2) * t + .5) * t, (.5 * t - .5) * t * t); U, V = w(u), w(v); r = 0.0
            for q in range(4):
                jj = np.clip(j + q - 1, 0, bc.GNZ - 1); r = r + V[q] * sum(U[p] * s.g[jj, np.clip(i + p - 1, 0, bc.GNX - 1)] for p in range(4))
            out[a:a + 400000] = r
        return out.reshape(sh)
bc.Height = Height

def build_heights(land):
    x0, z0, w, d = bc.CITY.GRID; n = co.prefetch(15, x0, z0, x0 + w, z0 + d); H = co.Dem(15, x0, z0, x0 + w, z0 + d)(*np.meshgrid(XS, ZS))
    # The sea floor goes; land keeps at least a metre and a half above the water, and a soft lip at the shore.
    wet = ~shapely.contains_xy(land, *np.meshgrid(XS, ZS)); H = np.where(wet, np.minimum(H, -1.5), np.maximum(H, 1.6)); log("elevation tiles", n, "range", H.min().round(1), H.max().round(1))
    return H.astype(np.float32)
bc.build_heights = build_heights

def stage_bld():
    """Footprints with heights from OSM, once, shared by street widths and the houses."""
    out = []; miss = 0
    for e in co.load("buildings"):
        t = e.get("tags", {})
        if t.get("building") in (None, "roof", "carport", "bridge", "houseboat", "no") or t.get("location") == "underground": continue
        g = co.polygon(e)
        if g is None: continue
        h = co.number(re.match(r"[\d.]*", t.get("height", ""))[0] or None, 0) if t.get("height") else 0; est = h <= 0
        if est: h = co.number(t.get("building:levels"), 0) * 3.2
        for p in shapely.get_parts(g):
            if p.geom_type != "Polygon" or p.area < 14: continue
            q = p.simplify(.25); q = q if q.is_valid and q.geom_type == "Polygon" and q.area > 12 else p
            hh = h if h > 0 else (4.0 if p.area < 45 else 8.5); miss += h <= 0; m = re.match(r"\d{4}", t.get("start_date", "") or ""); out.append(dict(g=q, h=float(hh), yr=int(m[0]) if m else 0, tag=t.get("building"), name=t.get("name", ""), id=e["id"], est=est, shop=bool(t.get("shop") or t.get("amenity")), street=t.get("addr:street", "")))
    pickle.dump(out, open(co.CACHE + "/bld.pkl", "wb")); log("buildings", len(out), "without a height", miss)

def prepare():
    """Roads cut at the map edge; footpaths, private drives and one service tunnel left out."""
    os.makedirs(bc.RAW, exist_ok=True); x0, z0, x1, z1 = EDGE; out = []; bx = box(*EDGE)
    for e in co.load("roads"):
        t = e["tags"]
        if t.get("highway") not in list(bc.CLS) + ["living_street"] or t.get("access") in ("private", "no") and t["highway"] not in ("tertiary", "secondary", "primary"): continue
        if t["highway"] == "living_street": t["highway"] = "residential"
        if t.get("tunnel") and not (t.get("layer") or "").startswith("-"): t.pop("tunnel")
        P = co.line(e); G = e["geometry"]; run = []
        def close():
            if len(run) > 1: out.append({**e, "geometry": list(run)})
            run.clear()
        for k, p in enumerate(P):
            inside = x0 < p[0] < x1 and z0 < p[1] < z1; was = k and x0 < P[k - 1][0] < x1 and z0 < P[k - 1][1] < z1
            if k and inside != bool(was) and p != P[k - 1]:
                c = LineString([P[k - 1], p]).intersection(bx)
                if c.geom_type == "LineString" and c.length > 0: a = P[k - 1] if was else p; r = max(c.coords, key=lambda v: math.dist(v, a)); lon, lat = co.unproj(*r); run.append(dict(lat=round(lat, 7), lon=round(lon, 7)))
            if inside: run.append(G[k])
            elif was: close()
        close()
    json.dump(dict(elements=out), open(bc.RAW + "/roads.json", "w")); json.dump(dict(elements=[e for e in co.load("land") if e["type"] != "node" and not e.get("tags", {}).get("highway")]), open(bc.RAW + "/land.json", "w")); log("road pieces inside the map", len(out))

def turnarounds():
    """Loops at the map edge joining each freeway's way out to its way in, so the through routes stay drivable."""
    f = bc.CACHE + "/a.pkl"; D = pickle.load(open(f, "rb")); W = D["ways"]; k = lambda p: (round(p[0], 7), round(p[1], 7)); outs, ins = defaultdict(int), defaultdict(int)
    for w in W:
        for a, b in zip(w["pts"], w["pts"][1:]):
            outs[k(a)] += 1; ins[k(b)] += 1
            if not w["one"]: outs[k(b)] += 1; ins[k(a)] += 1
    P = lambda p: np.array(bc.proj(*p)); edge = lambda p: min(p[0] - EDGE[0], EDGE[2] - p[0], p[1] - EDGE[1], EDGE[3] - p[1]) < 60; W2 = [w for w in W if w["one"] and w["cls"] < 5]
    ends = [w for w in W2 if not outs[k(w["pts"][-1])] and edge(P(w["pts"][-1])) and P(w["pts"][-1])[0] < 7000]; starts = [w for w in W2 if not ins[k(w["pts"][0])] and edge(P(w["pts"][0]))]
    pair = sorted((math.dist(P(a["pts"][-1]), P(b["pts"][0])), i, j) for i, a in enumerate(ends) for j, b in enumerate(starts)); ue, us, n = set(), set(), 0
    for d, i, j in pair:
        if d > 160 or (i in ue and j in us): continue
        ue.add(i); us.add(j); a, b = ends[i], starts[j]; p, q = P(a["pts"][-1]), P(b["pts"][0]); u = p - P(a["pts"][-2]); v = P(b["pts"][1]) - q; r = max(190 if a["cls"] == 0 else 70, d * 1.4); u, v = u / np.hypot(*u) * r, v / np.hypot(*v) * r; t = np.linspace(0, 1, 28)[:, None]
        c = (2*t**3 - 3*t**2 + 1) * p + (t**3 - 2*t**2 + t) * u + (3*t**2 - 2*t**3) * q + (t**3 - t**2) * v; pts = [co.unproj(x, z) for x, z in c]; pts[0], pts[-1] = a["pts"][-1], b["pts"][0]
        W.append({**a, "id": -1 - n, "pts": pts, "cls": 5, "fw": 1, "bw": 0, "br": False, "order": 0, "name": "", "nm": ""}); n += 1; log("turnaround", round(d), "m apart at", p.round().tolist(), a["name"])
    pickle.dump(D, open(f, "wb"))

if __name__ == "__main__":
    for s in sys.argv[1:] or ["bld", "net", "heights", "geo"]:
        if s == "bld": stage_bld()
        if s == "net": prepare(); bc.stage_net(); turnarounds()
        if s == "heights": import profile_sf; profile_sf.stage()
        if s == "geo": import surfaces; surfaces.run()
        log("done", s)
