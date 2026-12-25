"""Placement data for src/worlds/miami: hotel fronts, trees, parked cars, beach profile, docks, pools, port. Runs after build.py heights.
Usage: tools/.venv/bin/python tools/mapdata/miami/places.py  ->  data/miami/places.json, /tmp/.../hero.pkl (footprints the city bake must skip)"""
import os, pickle, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
import shapely
from shapely import STRtree
from common import *

D = pickle.load(open(CACHE + "/c.pkl", "rb")); W = D["ways"]; X = D["X"]; H = D["h"]
R = lambda v, n=2: [round(float(q), n) for q in v]
lines = [LineString(X[w["s"]]) for w in W]; tree = STRtree(lines)
mids, mown = [], []
for i, w in enumerate(W):
    for a, b in zip(w["s"], w["s"][1:]): mids.append((X[a] + X[b]) / 2); mown.append(i)
land = unary_union(D["land"]); shapely.prepare(land)
S = pickle.load(open(CACHE + "/solids.pkl", "rb")); L = load("land")
blds = [s["g"] for s in S]; bt = STRtree(blds)
Z5, Z15 = proj(0, 25.7746)[1], proj(0, 25.7871)[1]
RANK = {"Ocean Drive": 60, "Collins Avenue": 22, "Washington Avenue": 14, "Española Way": 14, "Lincoln Road": 12}

def road_free(p, d, skip_h=True):
    """Clear of every carriageway by d metres."""
    q = Point(*p)
    return not any(lines[i].distance(q) < W[i]["hw"] + d for i in tree.query(q.buffer(d + 16)))

# ---------------------------------------------------------------- hotel fronts
hero, hotels = set(), []
for si, s in enumerate(S):
    g = s["g"]; lon, lat = unproj(g.centroid.x, g.centroid.y)
    if not (lon > -80.1348 and 25.7736 < lat < 25.7915) or g.area < 110 or g.area > 3600 or s["h"] > 30 or s["y0"] > 1 or s["part"]: continue
    c = np.array(shapely.geometry.polygon.orient(g.simplify(.3), -1).exterior.coords); best = None
    for a, b in zip(c, c[1:]):
        d = b - a; l = np.hypot(*d)
        if l < 4: continue
        d /= l; m = (a + b) / 2; n = np.array([-d[1], d[0]])
        if g.contains(Point(*(m + n * .3))): n = -n
        ray = LineString([m + n * .2, m + n * 30])
        for i in tree.query(ray, predicate="intersects"):
            w = W[i]; hit = ray.intersection(lines[i]).distance(Point(*m)); gap = hit - w["hw"]
            t = np.array(lines[i].interpolate(lines[i].project(Point(*m)) + 1).coords[0]) - np.array(lines[i].interpolate(max(lines[i].project(Point(*m)) - 1, 0)).coords[0])
            if abs(np.dot(t / max(np.hypot(*t), 1e-6), n)) > .3 or gap > 17 or gap < .3: continue
            if bt.query(LineString([m + n * .6, m + n * max(gap - .3, .7)]), predicate="intersects").size > 0: continue
            score = min(l, 25) + RANK.get(w["name"], 0) - gap * .5
            if best is None or score > best[0]: best = (score, n, m, gap, w["name"])
    if best is None: continue
    _, n, m, gap, street = best; u = np.array([n[1], -n[0]])          # to the right when facing the front
    q = c - m; dn = q @ n; du = q @ u; front = dn.max(); gap -= front
    if front > 6 or gap < .3: continue
    near = []                                                          # stretch of the outline lying on the front line
    for k in range(len(c) - 1):
        if min(dn[k], dn[k + 1]) > front - 3.2: near += [du[k], du[k + 1]]
    if not near or max(near) - min(near) < 5.5: continue
    u0, u1 = min(near), max(near); o = m + n * front + u * (u0 + u1) / 2
    depth = front - dn.min(); floors = max(2, min(5, round((s["h"] - 1) / 3.2)))
    if street == "Ocean Drive" and n[0] < .5: continue                 # kiosks in the park are not hotels
    ocean = street == "Ocean Drive" and Z15 - 12 < o[1] < Z5 + 12
    if ocean: floors = max(3, floors) + (hash01(s["id"], 3) > .62)
    hero.add(si)
    hotels.append(dict(o=R(o), n=R(n, 4), w=round(u1 - u0, 2), d=round(depth, 2), f=int(min(floors, 5)), gap=round(gap, 2), k=2 if ocean else 1 if street in RANK else 0, s=int(s["id"]) % 100000,
                       p=[R(((v - o) @ u, (v - o) @ n)) for v in c[:-1]]))
hotels.sort(key=lambda h: (-h["k"], -h["o"][1]))
stars = [h for h in hotels if h["k"] == 2]
print("fronts", len(hotels), "on Ocean Drive", len(stars), "streets", {k: sum(h["k"] == k for h in hotels) for k in (0, 1, 2)})
pickle.dump(sorted(hero), open(CACHE + "/hero.pkl", "wb"))
ht = STRtree([Polygon([np.array(h["o"]) + np.array([h["n"][1], -h["n"][0]]) * a + np.array(h["n"]) * b for a, b in h["p"]]).buffer(0) for h in hotels])

# ---------------------------------------------------------------- parked cars, street palms, lamps
cars, palms, booths, mopeds = [], [], [], []
PARK = {"Ocean Drive": .86, "Collins Avenue": .5, "Washington Avenue": .45, "Española Way": .4, "Meridian Avenue": .4, "Euclid Avenue": .5, "Jefferson Avenue": .5, "Michigan Avenue": .5, "Lenox Avenue": .5, "Pennsylvania Avenue": .5, "Drexel Avenue": .5, "Brickell Bay Drive": .38, "Southwest 8th Street": .36, "Northwest 2nd Avenue": .42}
def along(L, step, start):
    t = start
    while t < L.length - 2:
        p = np.array(L.interpolate(t).coords[0]); q = np.array(L.interpolate(min(t + 1, L.length)).coords[0]); d = q - p; l = np.hypot(*d)
        if l > .2: yield t, p, d / l
        t += step
nodes = {}
for w in W:
    for k in (0, -1): nodes.setdefault(w["n"][k], set()).add(w["name"])
    for k in w["n"][1:-1]: nodes.setdefault(k, set()).add(w["name"])
arms = {}
for w in W:
    for i, k in enumerate(w["n"]): arms[k] = arms.get(k, 0) + (1 if i in (0, len(w["n"]) - 1) else 2)
cross = STRtree([Point(*proj(*q)) for w in W for q, k in zip(w["pts"], w["n"]) if len(nodes[k]) > 1 or arms[k] > 2])
for i, w in enumerate(W):
    if H[w["s"]].max() > .05: continue
    f = PARK.get(w["name"], .22 if w["cls"] == 4 and w["pts"][0][0] > -80.146 and w["pts"][0][1] < 25.795 else 0)
    nl = max(1, w["fw"] + w["bw"]); lane = min(3.75, 2 * w["hw"] / nl)
    if f and w["hw"] - 1.9 >= lane * (nl / 2 - .5) + 1.3:      # a parked car leaves the outer lane free
        for side in (1, -1):
            for t, p, d in along(lines[i], 6.3, 3 + 2 * hash01(w["id"], side)):
                r = hash01(int(t * 10) + w["id"], side + 5)
                q = p + np.array([-d[1], d[0]]) * side * (w["hw"] - .98)
                if r > f or len(cross.query(Point(*p), "dwithin", 15)): continue
                if any(j != i and lines[j].distance(Point(*q)) < W[j]["hw"] + 1 for j in tree.query(Point(*q).buffer(12)) if W[j]["name"] != w["name"]): continue
                if side == -1 and w["one"]: hd = d
                else: hd = d * side
                cars.append(R((*q, math.atan2(-hd[0], -hd[1])), 3) + [int(r / f * 4096)])
    if w["name"] in ("Ocean Drive", "Collins Avenue", "Washington Avenue", "Alton Road", "5th Street", "MacArthur Causeway", "Meridian Avenue", "Biscayne Boulevard", "Lincoln Road", "Dade Boulevard", "Venetian Way", "West Avenue", "Brickell Avenue", "Brickell Bay Drive", "Brickell Key Drive", "Rickenbacker Causeway", "Southeast 2nd Avenue", "South Miami Avenue", "Southwest 8th Street", "Northwest 2nd Avenue", "South Bayshore Drive") or "Star Island" in w["name"] or w["hw"] and w["cls"] == 4 and -80.170 < w["pts"][0][0] < -80.1485:
        gap = {"MacArthur Causeway": 21, "Ocean Drive": 13, "Brickell Avenue": 15, "Brickell Bay Drive": 14, "Biscayne Boulevard": 16, "Rickenbacker Causeway": 20}.get(w["name"], 17)
        for side in (1, -1):
            if w["name"] == "Ocean Drive" and side == -1: continue
            for t, p, d in along(lines[i], gap, 4 + 6 * hash01(w["id"], side)):
                q = p + np.array([-d[1], d[0]]) * side * (w["hw"] + 1.3 + .5 * hash01(t))
                if len(cross.query(Point(*p), "dwithin", 9)) or not road_free(q, .9) or not land.contains(Point(*q)) or len(bt.query(Point(*q).buffer(1.6), "intersects")): continue
                palms.append(R(q) + [int(hash01(int(t * 7) + w["id"], side) * 4096)])
n0 = len(palms); rg = np.random.default_rng(3); taken = STRtree([Point(*p[:2]) for p in palms]); shore = []
for isl in D["land"]:                          # a loose row behind every sea wall, and scattered through the islands
    x0, z0, x1, z1 = isl.bounds; inner = isl.buffer(-3.2); keep = 0
    if isl.area > 3e6: continue
    for _ in range(int(isl.area / 420)):
        q = (rg.uniform(x0, x1), rg.uniform(z0, z1)); pt = Point(*q)
        if not inner.contains(pt) or isl.area > 6e5 and isl.exterior.distance(pt) > 26: continue
        if len(bt.query(pt.buffer(1.5), "intersects")) or not road_free(q, 1.2) or len(taken.query(pt, "dwithin", 5)): continue
        shore.append(R(q) + [int(rg.integers(4096))])
palms += shore; print("island palms", len(shore))
for e in L:
    if e.get("tags", {}).get("natural") != "tree" or e["type"] != "node": continue
    q = proj(e["lon"], e["lat"])
    if road_free(q, .6) and land.contains(Point(*q)) and not len(bt.query(Point(*q).buffer(.8), "intersects")): palms.append(R(q) + [int(hash01(e["id"]) * 4096)])
print("street palms", n0, "mapped trees", len(palms) - n0, "parked", len(cars))

# ---------------------------------------------------------------- Ocean Drive line, park, beach
oc = [i for i, w in enumerate(W) if w["name"] == "Ocean Drive"]; pts = np.unique(np.concatenate([np.array(lines[i].segmentize(8).coords) for i in oc]), axis=0); pts = pts[np.argsort(-pts[:, 1])]
ocean = [R(p) for p in pts[::2]]
beaches = unary_union([polygon(e) for e in L if e.get("tags", {}).get("natural") == "beach" and e["bounds"]["maxlon"] > -80.14]); rows = []
z0, z1 = beaches.bounds[1], beaches.bounds[3]; zN = proj(0, 25.8148)[1]
for z in np.arange(max(z0, zN) + 2, z1 - 1, 16.0):
    s = beaches.intersection(LineString([(-9000, z), (9000, z)]))
    if s.is_empty: continue
    b = s.bounds
    if b[2] - b[0] > 12: rows.append(R((z, b[0], b[2])))
rows = [r for r in rows if r[0] > zN]
print("beach rows", len(rows), "width", np.percentile([r[2] - r[1] for r in rows], [0, 50, 100]))
rz = np.array([r[0] for r in rows]); rw = np.array([r[1] for r in rows]); re_ = np.array([r[2] for r in rows])
park = polygon(next(e for e in L if e.get("tags", {}).get("name") == "Lummus Park")); rng = np.random.default_rng(7)
have = STRtree([Point(*p[:2]) for p in palms]); px0, pz0, px1, pz1 = park.bounds; added = []
for _ in range(9000):
    q = np.array([rng.uniform(px0, px1), rng.uniform(pz0, pz1)])
    if not park.contains(Point(*q)) or not road_free(q, 5.5) or len(have.query(Point(*q), "dwithin", 6)) or any(math.dist(q, a) < 6.8 for a in added): continue
    xw = np.interp(q[1], rz, rw)
    if q[0] > xw + 6: continue
    added.append(q)
palms += [R(q) + [int(rng.integers(4096))] for q in added]; print("park palms added", len(added))
def near_int(t): return any(abs(c - t) < 9 for c in cts)
ol = LineString(pts); cts = [ol.project(Point(*proj(*w["pts"][k]))) for w in W for k in (0, -1) if w["name"] != "Ocean Drive" and ol.distance(Point(*proj(*w["pts"][k]))) < 3]
wall = []
for t, p, d in along(ol, 4.0, 2):
    if not Z15 - 30 < p[1] < Z5 + 20 or near_int(t): continue
    wall.append(R((*(p + np.array([-d[1], d[0]]) * 9.6), math.atan2(-d[0], -d[1])), 3))
for t, p, d in along(ol, 97, 40):
    r = np.array([-d[1], d[0]]); booths.append(R((*(p + r * 7.1), math.atan2(-d[0], -d[1])), 3))
for t, p, d in along(ol, 41, 21):
    if near_int(t): continue
    r = np.array([-d[1], d[0]]); s = -1 if hash01(t) > .4 else 1; mopeds.append(R((*(p + r * s * 6.5), math.atan2(-d[0], -d[1])), 3))
cabanas = []
for z in np.arange(-1500, 900, 9.0):            # umbrellas and loungers in loose rows on the seaward half of the sand
    a, b = np.interp(z, rz, rw), np.interp(z, rz, re_)
    if b - a < 60 or hash01(int(z / 70) + 9000, 2) < .35: continue
    for k in range(3):
        if hash01(int(z) + 5000, k) < .75: cabanas.append(R((b - 20 - 8 * k + 2 * hash01(int(z) + 4000, k), z + 2 * hash01(int(z) + 3000, k), .4 * hash01(int(z) + 2000, k) - .2)) + [int(hash01(int(z) + 7000, k) * 99)])
steam = []
for i, w in enumerate(W):
    if w["name"] in ("Collins Avenue", "Washington Avenue", "Española Way", "Ocean Drive", "Biscayne Boulevard", "Northeast 2nd Avenue", "Brickell Avenue", "Brickell Bay Drive", "Northwest 2nd Avenue", "Southwest 8th Street") and not w["br"] and H[w["s"]].max() < .05:
        for t, p, d in along(lines[i], 95, 12 + 70 * hash01(w["id"])): steam.append(R(p + np.array([-d[1], d[0]]) * (w["hw"] * .5)))
towers = [R(polygon(e).centroid.coords[0]) for e in load("buildings") if e.get("tags", {}).get("building") == "lifeguard_tower" and polygon(e) is not None]
towers = [t for t in towers if zN < t[1]]

# ---------------------------------------------------------------- docks, pools, port
docks = []
for e in L:
    t = e.get("tags", {})
    if t.get("man_made") != "pier" or e["type"] != "way" or e["bounds"]["maxlat"] > 25.8148: continue
    ln = line(e)
    if ln[0] == ln[-1] and len(ln) > 3: g = Polygon(ln).buffer(0)
    else: g = LineString(ln).buffer(1.2, cap_style=2, join_style=2)
    g = g.simplify(.4)
    for q in shapely.get_parts(g):
        if q.geom_type == "Polygon" and 6 < q.area < 9000:
            tri = shapely.get_parts(shapely.constrained_delaunay_triangles(q)); docks.append(dict(r=[R(p) for p in q.exterior.coords[:-1]], t=[R(v) for p in tri for v in p.exterior.coords[:3]]))
pools = []
for e in L:
    if e.get("tags", {}).get("leisure") != "swimming_pool" or e["type"] != "way" or e["bounds"]["maxlat"] > 25.8148: continue
    g = polygon(e)
    if g is None or g.area < 12: continue
    g = max(shapely.get_parts(g.simplify(.3)), key=lambda q: q.area)
    if not land.contains(g.centroid): continue
    tri = shapely.get_parts(shapely.constrained_delaunay_triangles(g)); pools.append([R(v) for p in tri for v in p.exterior.coords[:3]])
yachts = []
for d in docks:
    g = Polygon(d["r"]); c = np.array(shapely.segmentize(g.exterior, 9).coords)
    for a, b in zip(c, c[1:]):
        v = b - a; l = np.hypot(*v)
        if l < 6: continue
        v /= l; m = (a + b) / 2; n = np.array([-v[1], v[0]])
        if g.contains(Point(*(m + n * .3))): n = -n
        q = m + n * 3.0; r = hash01(abs(int(m[0] * 7 + m[1] * 13)))
        if r > .5 or land.distance(Point(*q)) < 3.5 or any(math.dist(q, y[:2]) < 7.5 for y in yachts): continue
        yachts.append(R((*q, math.atan2(-v[0], -v[1])), 3) + [int(r * 8191)])
dodge = next(p for p in D["land"] if p.contains(Point(*proj(-80.1680, 25.7735)))); ring = np.array(dodge.exterior.coords)
def quay(lo, off):
    """Point and heading on the port's north or south quay at a longitude."""
    x = proj(lo, 0)[0]; hit = dodge.exterior.intersection(LineString([(x, -9000), (x, 9000)])); zs = sorted(p.y for p in shapely.get_parts(hit) if p.geom_type == "Point")
    z = zs[0] if off < 0 else zs[-1]; i = np.argmin([LineString([a, b]).distance(Point(x, z)) for a, b in zip(ring, ring[1:])]); d = ring[i + 1] - ring[i]; d = d / np.hypot(*d) * (1 if d[0] > 0 else -1)
    return np.array([x, z]), d
ships, cranes = [], []
for lo in (-80.1745, -80.1685): p, d = quay(lo, -1); n = np.array([d[1], -d[0]]); ships.append(R((*(p + n * 20), math.atan2(-d[0], -d[1])), 3))
for lo in (-80.1660, -80.1645, -80.1628, -80.1600, -80.1585): p, d = quay(lo, 1); n = np.array([-d[1], d[0]]); cranes.append(R((*(p - n * 12), math.atan2(n[0], n[1])), 3))
print("docks", len(docks), "pools", len(pools), "yachts", len(yachts), "towers", len(towers), "ships", ships, "cranes", cranes)

# ---------------------------------------------------------------- drawbridges and Star Island
bascules, mansions = [], []
for lon, lat, name in ((-80.1455, 25.7731, "MacArthur Causeway"), (-80.1822, 25.78985, "Venetian Way"), (-80.1522, 25.79125, "Venetian Way"), (-80.1900, 25.76995, "Brickell Avenue")):
    x, z = proj(lon, lat); mine = [i for i, w in enumerate(W) if w["name"] == name and w["br"] and lines[i].distance(Point(x, z)) < 40]
    if not mine: continue
    best = min(mine, key=lambda i: lines[i].distance(Point(x, z))); g = lines[best]; t = g.project(Point(x, z)); a, b = np.array(g.interpolate(t - 2).coords[0]), np.array(g.interpolate(t + 2).coords[0]); d = (b - a) / np.hypot(*(b - a)); r = np.array([-d[1], d[0]]); m = (a + b) / 2
    off = [float((np.array(lines[i].interpolate(lines[i].project(Point(*m))).coords[0]) - m) @ r) for i in mine]; lo = min(o - W[i]["hw"] for o, i in zip(off, mine)); hi = max(o + W[i]["hw"] for o, i in zip(off, mine))
    s = W[best]["s"]; k = min(s, key=lambda j: math.dist(X[j], m)); c = m + r * (lo + hi) / 2
    bascules.append(R((c[0], H[k] + GROUND, c[1], math.atan2(-d[0], -d[1]), (hi - lo) / 2), 3))
star = unary_union([g for g, w in zip(lines, W) if "Star Island" in w["name"]]); cand = []
for i, s in enumerate(S):
    c = s["g"].centroid; lon, lat = unproj(c.x, c.y)
    if -80.1527 < lon < -80.1485 and 25.7740 < lat < 25.7812 and s["g"].area > 330 and 22 < star.distance(c) < 75: cand.append((s["g"].area, i, c))
used = []
for area, i, c in sorted(cand, key=lambda t: -t[0]):
    if len(used) == 4 or any(c.distance(S[j]["g"].centroid) < 90 for j in used): continue
    q = star.interpolate(star.project(c)) if star.geom_type == "LineString" else shapely.ops.nearest_points(star, c)[0]; n = np.array([q.x - c.x, q.y - c.y]); l = np.hypot(*n); n /= l
    o = np.array([q.x, q.y]) - n * (18.5 + 4.5)
    pad = Polygon([o + np.array([n[1], -n[0]]) * a + n * b for a, b in ((-16, -14), (16, -14), (16, 3), (-16, 3))]); gone = [j for j in bt.query(pad.buffer(2), "intersects")]
    if not land.contains(pad): continue
    mansions.append(dict(o=R(o), n=R(n, 4), w=30, kind=len(used))); used.append(i); hero.update(int(j) for j in gone)
    palms = [p for p in palms if not pad.buffer(1.5).contains(Point(*p[:2]))]
for lon, lat, r in (
    (-80.1915, 25.7723, 42), (-80.1877, 25.7722, 40), (-80.1868, 25.7722, 34), (-80.1855, 25.7726, 30), (-80.1880, 25.7739, 28), (-80.1897, 25.7803, 24), (-80.1951, 25.7746, 32),
    (-80.1903, 25.7631, 38), (-80.1917, 25.7590, 36), (-80.1925, 25.7660, 32), (-80.1882, 25.7706, 36),
):
    hero.update(int(j) for j in bt.query(Point(*proj(lon, lat)).buffer(r * .8), "intersects") if S[j]["h"] > 34 or bt.geometries[j].centroid.distance(Point(*proj(lon, lat))) < r * .8)
pickle.dump(sorted(hero), open(CACHE + "/hero.pkl", "wb")); print("bascules", bascules, "mansions", mansions)

# ---------------------------------------------------------------- island houses, built at run time by HouseKit
NAMES = {"Star Island", "Palm Island", "Hibiscus Island", "San Marco Island", "San Marino Island", "Di Lido Island", "Rivo Alto Island"}
isles = [polygon(e) for e in L if e.get("tags", {}).get("name") in NAMES and e["type"] == "way"] + [box(*proj(-80.1476, 25.8019), *proj(-80.1352, 25.7957))]
houses, yards = [], unary_union([g for g in isles if g is not None]); shapely.prepare(yards)
for i, b in enumerate(S):
    g = b["g"]
    if i in hero or b["h"] > 15 or not 45 < g.area < 1500 or not yards.contains(g.centroid): continue
    hero.add(i); c = shapely.geometry.polygon.orient(g.simplify(.35)).exterior.coords[:-1]; houses.append(dict(p=[R(q) for q in c], h=round(b["h"], 1), i=int(b["id"]) % 1000003, a=round(g.area)))
lanes_ = [dict(p=[R(q) for q in l.coords[::2]] + [R(l.coords[-1])], w=round(w["hw"], 1)) for l, w in zip(lines, W) if w["cls"] >= 3 and w["cls"] != 5 and yards.buffer(20).intersects(l)]
ypools = [p for p in pools if yards.contains(Point(*p[0]))]; pools = [p for p in pools if not yards.contains(Point(*p[0]))]
ypools = [[R(q) for q in MultiPolygon([Polygon(p[k:k + 3]) for k in range(0, len(p), 3)]).buffer(.01).convex_hull.exterior.coords[:-1]] for p in ypools]
pickle.dump(sorted(hero), open(CACHE + "/hero.pkl", "wb")); print("houses", len(houses), "their pools", len(ypools))

# ---------------------------------------------------------------- skyline overlay: every tall building as a lit box
sky = []
for i, b in enumerate(S):
    g = b["g"]; area = g.area
    if b["h"] < 26 or area < 120 or i in hero: continue
    r = np.array(g.minimum_rotated_rectangle.exterior.coords); a, c = r[1] - r[0], r[2] - r[1]; m = r[:4].mean(0)
    sky.append(R((m[0], m[1], *(a / 2), *(c / 2), b["h"])) + [int(hash01(b["id"], 5) * 999)])
print("skyline boxes", len(sky))
out = dict(hotels=hotels, palms=palms, cars=cars, booths=booths, mopeds=mopeds, wall=wall, ocean=ocean, beach=rows, towers=towers, steam=steam, cabanas=cabanas, docks=docks, pools=pools, yachts=yachts, ships=ships, cranes=cranes, bascules=bascules, mansions=mansions, sky=sky, houses=houses, streets=lanes_, yard_pools=ypools)
f = OUT + "/places.json"; json.dump(out, open(f, "w"), separators=(",", ":")); print("KB", os.path.getsize(f) // 1024)
