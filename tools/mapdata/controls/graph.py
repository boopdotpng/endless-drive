"""The road graph a map is drawn from: baked lanes and road surface when the city exists, else a plain one from OSM ways."""
import importlib.util, json, math, os, re, struct, time
from collections import defaultdict
import compression.zstd as zstd
import numpy as np, shapely
from shapely import STRtree
from refs import RAW, ROADS, HERE
ROOT = os.path.join(HERE, "..", "..", "..")
FAST = {"motorway", "trunk", "motorway_link", "trunk_link"}
RANK = {"motorway": 0, "trunk": 0, "primary": 1, "secondary": 2, "tertiary": 3, "residential": 4, "unclassified": 4, "living_street": 5, "motorway_link": 0, "trunk_link": 0, "primary_link": 1, "secondary_link": 2, "tertiary_link": 3}

def origin(city):
    """LON0, LAT0 as written in the city's own config."""
    for f in (f"../{city}/common.py", f"../city_{city}.py", f"../{city}/city_{city}.py"):
        p = os.path.join(HERE, f)
        if not os.path.exists(p): continue
        s = open(p).read(); n = r"\s*(-?\d+\.\d+)\s*"
        m = re.search(r"^ORIGIN = \(" + n + "," + n + r"\)", s, re.M) or re.search(r"^LON0, LAT0(?:, \w+)? =" + n + "," + n, s, re.M)
        if m: return float(m[1]), float(m[2])
    raise SystemExit("no origin for " + city)

def projector(city):
    lon0, lat0 = origin(city); a = math.radians(lat0)
    kx = 111412.84 * math.cos(a) - 93.5 * math.cos(3 * a); kz = 111132.95 - 559.85 * math.cos(2 * a)
    return lambda lon, lat: ((lon - lon0) * kx, -(lat - lat0) * kz)

def blob(f, e):
    f.seek(e[0]); b = zstd.decompress(f.read(e[1])); out = {}; q = 4
    for _ in range(struct.unpack_from("<I", b, 0)[0]):
        n = struct.unpack_from("<I", b, q)[0]; k = b[q + 4:q + 4 + n].decode(); q += 4 + n + (-n % 4)
        n = struct.unpack_from("<I", b, q)[0]; out[k] = b[q + 4:q + 4 + n]; q += 4 + n + (-n % 4)
    return out

class Graph:
    """pts: list of (n,3) per lane; w, v, left, right, next, link (True for a path through an intersection)."""
    def finish(s, tri):
        s.tri_y = tri[:, :, 1].mean(1); s.tree = STRtree(shapely.polygons(tri[:, :, [0, 2]])); n = len(s.pts)
        s.end = np.array([p[-1] for p in s.pts]); s.beg = np.array([p[0] for p in s.pts])
        def u(a): return a / np.maximum(np.hypot(a[:, 0], a[:, 1]), 1e-6)[:, None]
        s.dend = u(np.array([p[-1] - p[max(len(p) - 3, 0)] for p in s.pts])[:, [0, 2]]); s.dbeg = u(np.array([p[min(2, len(p) - 1)] - p[0] for p in s.pts])[:, [0, 2]])
        s.len = np.array([np.hypot(*np.diff(p[:, [0, 2]], axis=0).T).sum() for p in s.pts])
    def clear(s, P, r):
        """True where no road surface at about the same level lies within r of (n,3) points."""
        P = np.asarray(P, float).reshape(-1, 3); ok = np.ones(len(P), bool)
        if len(P):
            i, j = s.tree.query(shapely.points(P[:, 0], P[:, 2]), predicate="dwithin", distance=r); ok[i[np.abs(s.tri_y[j] - P[i, 1]) < 3.4]] = False
        return ok
    def at(s, i, d):
        """Point and direction d metres along lane i."""
        p = s.pts[i]; l = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(p[:, [0, 2]], axis=0).T))]); d = min(max(d, 0), l[-1]); q = np.array([np.interp(d, l, p[:, k]) for k in range(3)])
        a, b = (np.array([np.interp(min(max(d + e, 0), l[-1]), l, p[:, k]) for k in (0, 2)]) for e in (-2, 2)); t = b - a; return q, t / max(np.hypot(*t), 1e-6)

def baked(city):
    d = os.path.join(ROOT, "data", city)
    if not (os.path.exists(d + "/lanes.json") and os.path.exists(d + "/tiles.json")): return None
    for attempt in range(8):                  # another agent may be rewriting the city right now
        try:
            L = blob(open(d + "/lanes.bin", "rb"), json.load(open(d + "/lanes.json"))["lanes"]); idx = json.load(open(d + "/tiles.json")); T = []
            with open(d + "/tiles.bin", "rb") as f:
                for k, e in idx.items():
                    if k[0] != "g": continue
                    b = blob(f, e)
                    if "road.v" in b: x, z = k[1:].split(","); v = np.frombuffer(b["road.v"], "<f4").reshape(-1, 3) + np.array([int(x) * 256, 0, int(z) * 256]); T.append(v[np.frombuffer(b["road.i"], "<i4").reshape(-1, 3)])
            break
        except Exception as ex:
            if attempt == 7: raise
            print(city, "is being rebuilt, waiting:", ex, flush=True); time.sleep(5)
    s = Graph(); i4 = lambda k: np.frombuffer(L[k], "<i4"); st = i4("start"); P = np.frombuffer(L["points"], "<f4").reshape(-1, 3).astype(float); s.pts = [P[a:b] for a, b in zip(st, st[1:])]
    s.w = np.frombuffer(L["width"], "<f4").astype(float); s.v = np.frombuffer(L["speed"], "<f4").astype(float); s.left, s.right = i4("left"), i4("right"); ns, nx = i4("next_start"), i4("next")
    s.next = [nx[a:b].tolist() for a, b in zip(ns, ns[1:])]; s.link = i4("chain") < 0; s.source = "baked"; s.finish(np.concatenate(T)); return s

def plain(city, ways):
    """Stand-in until the city is baked: straight from the OSM ways, flat, widths guessed from lane counts."""
    s = Graph(); s.pts, s.w, s.v, s.left, s.right, s.next, s.link = [], [], [], [], [], [], []; use = defaultdict(int); E = []; tris = []
    for w in ways:
        for k in w["keys"]: use[k] += 1
        use[w["keys"][0]] += 1; use[w["keys"][-1]] += 1
    def add(p, wd, v, link): s.pts.append(np.column_stack([p[:, 0], np.zeros(len(p)), p[:, 1]])); s.w.append(wd); s.v.append(v); s.left.append(-1); s.right.append(-1); s.next.append([]); s.link.append(link); return len(s.pts) - 1
    width = defaultdict(float)
    for w in ways:
        t = w["t"]; n = min(max(int(re.match(r"\d+", t.get("lanes", "") or "0")[0]) if re.match(r"\d+", t.get("lanes", "")) else (1 if w["one"] else 2), 1), 8); w["n"] = n if w["one"] else max(n, 2); w["hw"] = w["n"] * 1.75 + .6; a = 0
        for i in range(1, len(w["keys"])):
            if use[w["keys"][i]] > 1: E.append((w, a, i)); a = i
        for k in w["keys"]: width[k] = max(width[k], w["hw"])
    gin, gout = defaultdict(list), defaultdict(list)
    for ei, (w, a, b) in enumerate(E):
        p = w["xy"][a:b + 1]; L = shapely.LineString(p); ends = [min(width[w["keys"][k]] + 4.5, L.length * .4) for k in (a, b)]
        if L.length < 1: continue
        c = np.array(shapely.ops.substring(L, ends[0], L.length - ends[1]).coords) if L.length > 2 else p
        if len(c) < 2: continue
        full = L.buffer(w["hw"], cap_style="flat"); full = shapely.get_parts(shapely.constrained_delaunay_triangles(full)) if hasattr(shapely, "constrained_delaunay_triangles") else []
        for t in full: q = np.array(t.exterior.coords)[:3]; tris.append(np.column_stack([q[:, 0], np.zeros(3), q[:, 1]]))
        v = {0: 24, 1: 14, 2: 13, 3: 12}.get(w["rank"], 9.5); fw = w["n"] if w["one"] else (w["n"] + 1) // 2
        for rev in ((False,) if w["one"] else (False, True)):
            m = w["n"] - fw if rev else fw; ids = []
            for i in range(m):
                o = (i + .5 - w["n"] / 2) * 3.5 if w["one"] else (i + .5) * 3.5; g = shapely.LineString(c[::-1] if rev else c); g = shapely.offset_curve(g, o) if abs(o) > .1 else g       # z points south: + is right
                q = np.array(g.coords) if g.geom_type == "LineString" and len(g.coords) > 1 else (c[::-1] if rev else c); ids.append(add(q, 3.5, v, False))
            for x, y in zip(ids, ids[1:]): s.right[x] = y; s.left[y] = x
            if ids: gin[w["keys"][a if rev else b]].append((ei, ids)); gout[w["keys"][b if rev else a]].append((ei, ids))
    for k, G in gin.items():
        for ei, g in G:
            O = [o for o in gout[k] if o[0] != ei]
            for _, o in O:
                a, b = s.pts[g[-1]], s.pts[o[-1]]; d, e = a[-1] - a[-2], b[1] - b[0]; cr = d[0] * e[2] - d[2] * e[0]; co = d @ e / max(np.linalg.norm(d) * np.linalg.norm(e), 1e-6)
                for i, x in enumerate(g):
                    if co > .7: y = o[min(int((i + .5) * len(o) / len(g)), len(o) - 1)]
                    elif cr > 0 and i == len(g) - 1: y = o[-1]
                    elif cr <= 0 and i == 0: y = o[0]
                    else: continue
                    c = add(np.stack([s.pts[x][-1], (s.pts[x][-1] + s.pts[y][0]) / 2, s.pts[y][0]])[:, [0, 2]], 3.5, 9, True); s.next[x].append(c); s.next[c].append(y)
    for k in ("w", "v"): setattr(s, k, np.array(getattr(s, k), float))
    s.left, s.right, s.link, s.source = np.array(s.left), np.array(s.right), np.array(s.link), "osm"; s.finish(np.array(tris)); return s

def load_ways(city, proj):
    out = []
    for e in json.load(open(os.path.join(RAW, ROADS[city])))["elements"]:
        t = e.get("tags", {}); h = t.get("highway")
        if h not in RANK or len(e.get("geometry", [])) < 2: continue
        g = e["geometry"][::-1] if t.get("oneway") == "-1" else e["geometry"]; one = t.get("oneway") in ("yes", "-1", "1", "true") or t.get("junction") in ("roundabout", "circular") or h in ("motorway", "motorway_link")
        out.append(dict(t=t, h=h, rank=RANK[h], one=one, keys=[(round(p["lat"], 7), round(p["lon"], 7)) for p in g], xy=np.array([proj(p["lon"], p["lat"]) for p in g])))
    return out
