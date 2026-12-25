"""Bakes Dubai through the shared build_city.py.
Usage: tools/.venv/bin/python tools/mapdata/dubai/build.py [net] [heights] [geo]
Order for a clean build: heights.py, this, extras.py. Local changes: flat ground, a chosen road network, true lane counts, sand."""
import json, math, os, pickle, re, sys
from collections import defaultdict
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "..")]
os.environ["CITY"] = "dubai"
import numpy as np, shapely
from shapely import STRtree
from shapely.geometry import LineString, Point, Polygon, box
import build_city as bc, city_mesh, city_props, city_bridges
import common, extras
from common import GROUND, CACHE, name, load, line, polygon, unary_union

bc.RAW = common.RAW
bc.CITY.ROADS = os.path.relpath(CACHE + "/roads.json", common.RAW)
bc.CITY.drop_way = lambda t, lon, lat: False
bc.CLS["living_street"] = 4
bc.SPEED[:] = [30.0, 18.0, 16.0, 13.0, 9.0, 17.0, 10.0]
bc.build_heights = lambda land: np.full((bc.GNZ, bc.GNX), GROUND)
P = lambda px, py: (12 * px - 8895, 12 * py - 9495)       # from the pixels of the overview plot
DENSE = [Polygon([P(*q) for q in L]) for L in (
    [(0, 1500), (200, 1320), (330, 1225), (480, 1210), (510, 1290), (420, 1365), (290, 1330), (270, 1440), (190, 1590), (0, 1600)],         # Marina, JBR, JLT, Barsha Heights
    [(1130, 420), (1240, 330), (1350, 330), (1420, 420), (1380, 480), (1230, 560), (1070, 500)],                                             # Downtown, Business Bay
    [(1230, 240), (1330, 60), (1420, 40), (1440, 80), (1330, 215), (1290, 300)])]                                                             # the towers of SZR, DIFC, Trade Centre
MAJOR = {"motorway", "trunk", "primary", "secondary", "tertiary"}

SNAGS = {87186102, 87206136, 643265219, 1348493985, 87186566, 164833132, 687172026, 1075454255, 949881428, 10635141, 1082945692, 333210076, 947221455, 1530374517, 254755942, 89618863, 950193272, 100718917, 88653161, 50841190}     # short links that cut through another deck

def network():
    """Which streets exist: Sheikh Zayed Road with everything along it, the grid down to the sea, and the dense quarters."""
    R = load("roads"); szr = unary_union([LineString(line(e)) for e in R if e["tags"]["highway"] == "motorway" and "Sheikh Zayed Road" in name(e["tags"])])
    jum = unary_union([LineString(line(e)) for e in R if name(e["tags"]) in ("Jumeira Street", "King Salman bin Abdulaziz Al Saud Street") and e["tags"]["highway"] == "primary"])
    dense = unary_union(DENSE); coastal = unary_union([szr, jum]).convex_hull.difference(szr.buffer(1)); parts = list(shapely.get_parts(coastal))
    inland = Point(*P(900, 900)); sea = unary_union([p for p in parts if not p.contains(inland)]).buffer(30)       # between the highway and the beach road
    strip, near = szr.buffer(620), szr.buffer(170); region = unary_union([dense, strip, sea, jum.buffer(60)]); shapely.prepare(region); shapely.prepare(dense); shapely.prepare(near)
    out = []; km = defaultdict(float)
    for e in R:
        if e["id"] in SNAGS: continue
        t = dict(e["tags"]); hw = t["highway"]; g = e["geometry"]
        if any(abs(x) > 9000 or abs(z) > 9850 for x, z in line(e)):          # cut at the edge of the map
            c = [p for p in shapely.get_parts(LineString(line(e)).intersection(box(-9000, -9850, 9000, 9850))) if p.geom_type == "LineString" and p.length > 5]
            if not c: continue
            q = np.array(max(c, key=lambda p: p.length).coords); known = {(round(x, 2), round(z, 2)): o for (x, z), o in zip(line(e), g)}
            g = [known.get((round(x, 2), round(z, 2))) or dict(zip(("lon", "lat"), common.unproj(x, z))) for x, z in q]
        if len(g) < 2: continue
        e = {**e, "geometry": g}; l = LineString(line(e)); m = l.interpolate(.5, normalized=True); c = hw.replace("_link", "")
        if math.dist((m.x, m.y), (7790, -8830)) < 330:                                                               # Trade Centre: the highway stays level and one square bridges it
            if hw in ("motorway", "motorway_link") and t.get("tunnel"): t.pop("tunnel"); t.pop("layer", 0)
            elif t.get("tunnel") or t.get("bridge"): continue
            elif c in ("primary", "secondary") and l.intersects(szr): t.update(bridge="yes", layer="1")
        if t.get("access") in ("private", "no") and c not in MAJOR: continue
        if t.get("tunnel") == "yes" and math.dist((m.x, m.y), (7800, -8850)) > 1100: continue                      # a street under the highway would push it up into a hump
        if hw == "motorway" and l.distance(szr) < 400: ok = True
        elif hw == "motorway" or "Al Khail Road" in name(t): ok = False
        elif c in MAJOR: ok = region.contains(m) or hw in ("motorway_link", "trunk_link") and l.distance(szr) < 500
        else: ok = dense.contains(m) or near.contains(m) and l.length > 60
        if m.x < P(300, 0)[0] and m.y < P(0, 1180)[1] and not l.distance(szr) < 500 and jum.distance(l) > 40: ok = False       # the Palm stays scenery
        if not ok: continue
        if t.get("bridge") == "viaduct": t["bridge"] = "yes"
        if hw in ("residential", "unclassified", "living_street") and not t.get("lanes"): t["lanes"] = "2"
        out.append({**e, "tags": t}); km[hw] += l.length / 1e3
    # Bends drawn with few points become curves: a Catmull-Rom spline through every point, so junctions stay where they are.
    for e in out:
        q = np.array(line(e)); k = np.concatenate([[True], np.hypot(*np.diff(q, axis=0).T) > .05]); src = [g for g, a in zip(e["geometry"], k) if a]; q = q[k]
        if len(q) < 3: continue
        n = len(q); d = np.diff(q, axis=0); l = np.hypot(*d.T); a = np.arctan2(d[:, 1], d[:, 0]); turn = np.abs((np.diff(a) + math.pi) % (2 * math.pi) - math.pi); turn = np.concatenate([[0], turn, [0]]); m = np.empty_like(q)
        for i in range(1, n - 1): m[i] = (d[i - 1] / l[i - 1] * l[i] + d[i] / l[i] * l[i - 1]) / (l[i - 1] + l[i])
        m[0] = 2 * d[0] / l[0] - m[1]; m[-1] = 2 * d[-1] / l[-1] - m[-2]; g = []
        for i in range(n - 1):
            g.append(src[i]); t1, t2 = turn[i], turn[i + 1]
            if l[i] > 5 and max(t1, t2) > .045 and max(t1, t2) < 1.0:
                for t in np.linspace(0, 1, int(min(6, max(2, l[i] / 7))) + 1)[1:-1]:
                    c = (2*t**3 - 3*t**2 + 1) * q[i] + (t**3 - 2*t**2 + t) * m[i] * l[i] + (3*t**2 - 2*t**3) * q[i + 1] + (t**3 - t**2) * m[i + 1] * l[i]; lo, la = common.unproj(*c); g.append(dict(lon=lo, lat=la))
        e["geometry"] = g + [src[-1]]
    json.dump(dict(elements=out), open(CACHE + "/roads.json", "w")); print("chosen", len(out), {k: round(v) for k, v in km.items()}, round(sum(km.values())), "km")

_load_land = bc.load_land
def load_land():
    """Cuts lakes, the Marina and the canal out of the land; everything green and watered becomes a park."""
    bb, land, parks = _load_land(); water, green = [], []
    for e in load("land"):
        t = e.get("tags", {})
        if e["type"] == "node" or not (e.get("geometry") or e.get("members")): continue
        if t.get("natural") == "water" and t.get("water") not in ("pool", "shallow", "reflecting_pool") and "future" not in name(t): water.append(polygon(e))
        elif t.get("landuse") == "grass" or t.get("leisure") in ("park", "golf_course", "pitch"): green.append(polygon(e))
    w = unary_union([g for g in water if g is not None and g.area > 1500]).buffer(1).buffer(-1).simplify(.6); out = []
    land = list(shapely.get_parts(unary_union(land + [box(-9472, 9440, 9472, 10240), box(8790, -10240, 9472, 10240), box(5100, -10240, 9472, -9430)])))      # the extract ends here, the desert does not
    for p in land: out += [q for q in shapely.get_parts(p.difference(w)) if q.area > 60]
    parks = [("", q) for g in green if g is not None for q in shapely.get_parts(g.simplify(1)) if q.geom_type == "Polygon" and q.area > 800]
    pickle.dump(dict(water=w, sea=bb.difference(unary_union(land))), open(CACHE + "/water.pkl", "wb")); return box(-9440, -10200, 9440, 10200), out, parks
bc.load_land = load_land

def lanes_and_loops():
    """True lane counts (the shared code stops at five), and loops at the map edge joining each way out to its way in."""
    f = CACHE + "/a.pkl"; D = pickle.load(open(f, "rb")); W = D["ways"]; tags = {e["id"]: e["tags"] for e in json.load(open(CACHE + "/roads.json"))["elements"]}
    for w in W:
        n = bc.num(tags[w["id"]].get("lanes"), 0)
        if w["one"] and n > 5: w["fw"] = min(n, 8)
        w["szr"] = w["hw"] == "motorway"; w["en"] = name(tags[w["id"]])
    k = lambda p: (round(p[0], 7), round(p[1], 7)); outs, ins = defaultdict(int), defaultdict(int)
    for w in W:
        for a, b in zip(w["pts"], w["pts"][1:]):
            outs[k(a)] += 1; ins[k(b)] += 1
            if not w["one"]: outs[k(b)] += 1; ins[k(a)] += 1
    M = [w for w in W if w["one"] and w["cls"] in (0, 1, 2, 5)]; at = lambda w, i: np.array(bc.proj(*w["pts"][i]))
    ends = [w for w in M if not outs[k(w["pts"][-1])]]; starts = [w for w in M if not ins[k(w["pts"][0])]]; ue, us, n = set(), set(), 0
    for d, i, j in sorted((math.dist(at(a, -1), at(b, 0)), i, j) for i, a in enumerate(ends) for j, b in enumerate(starts)):
        a, b = ends[i], starts[j]
        if d > (900 if a["cls"] == 0 and b["cls"] == 0 else 90) or i in ue or j in us or (a["cls"] == 0) != (b["cls"] == 0): continue
        ue.add(i); us.add(j); p, q = at(a, -1), at(b, 0); u, v = p - at(a, -2), at(b, 1) - q; r = max(230 if a["cls"] == 0 else 70, d * 1.6); u, v = u / np.hypot(*u) * r, v / np.hypot(*v) * r; t = np.linspace(0, 1, 30)[:, None]
        c = (2*t**3 - 3*t**2 + 1) * p + (t**3 - 2*t**2 + t) * u + (3*t**2 - 2*t**3) * q + (t**3 - t**2) * v
        pts = [common.unproj(*xz) for xz in c]; pts[0], pts[-1] = a["pts"][-1], b["pts"][0]; n += 1
        W.append({**a, "id": -n, "pts": pts, "cls": 5, "fw": min(3, a["fw"]), "bw": 0, "br": False, "order": 0, "name": "", "nm": "", "en": "", "szr": False}); print("  turnaround %.0f m apart" % d, a["en"], p.round())
    print("motorway lanes", sorted({(w["fw"]) for w in W if w["szr"]})); pickle.dump(D, open(f, "wb"))

def verges():
    """The highway's planted strips count as parks, so the shared code leaves them unpaved."""
    f = CACHE + "/c.pkl"; D = pickle.load(open(f, "rb")); real = [p for _, p in D["parks"]]; L = unary_union([LineString(D["X"][w["s"]]) for w in D["ways"] if w.get("szr")]); strip = L.buffer(46, cap_style=2).simplify(1).intersection(D["land_u"])
    # Real lane widths for the highway, leaving room for the median wall.
    X = D["X"]; W = [w for w in D["ways"] if w.get("szr")]; side = {k: unary_union([LineString(X[w["s"]]) for w in W if ("(north)" in w["en"].lower()) == k]) for k in (True, False)}
    owner = np.array([bool(w.get("szr")) for w in D["ways"]])[D["sway"]]; shw = np.array([w["hw"] for w in D["ways"]])[D["sway"]]; up = np.nonzero((D["h"] > .2) & (D["h"] < 5) & ~owner)[0]; near = STRtree(shapely.points(X[up]))
    def room(w):                              # a ramp that climbs beside the carriageway keeps its own ground
        a, b = near.query(shapely.points(X[w["s"]]), predicate="dwithin", distance=24.0); return float((np.hypot(*(X[np.array(w["s"])[a]] - X[up[b]]).T) - shw[up[b]]).min()) - .2 if len(a) else 99.0
    for w in W: sep = float(np.percentile([side["(north)" not in w["en"].lower()].distance(Point(*q)) for q in X[w["s"]]], 20)); w["hw"] = max(min(w["hw"], sep / 2 - 1.4 if sep > 16 else 99), min(w["fw"] * 3.6 / 2 + 1.0, sep / 2 - 1.4 if sep > 16 else 99, room(w)))
    # Divided avenues give up a little width for a kerbed median.
    V = [w for w in D["ways"] if w["one"] and w["cls"] in (1, 2, 3) and w["en"] and not w["br"] and len(w["s"]) > 3 and D["h"][w["s"]].max() < .05]; T = STRtree([LineString(X[w["s"]]) for w in V]); n = 0
    for w in V:
        P = X[w["s"]]; d = np.gradient(P, axis=0); d /= np.maximum(np.hypot(*d.T), 1e-6)[:, None]; left = np.stack([d[:, 1], -d[:, 0]], 1); S = []
        for p, l in zip(P[1:-1], left[1:-1]):
            hit = [(T.geometries[i].distance(Point(*p)), i) for i in T.query(LineString([p, p + l * 34]), predicate="intersects") if V[i] is not w and V[i]["en"] == w["en"]]
            if hit: S.append(min(hit)[0])
        if len(S) < .5 * len(P): continue
        want = float(np.percentile(S, 25)) / 2 - 2.65
        if want < w["hw"] and want > w["fw"] * 2.95 / 2 + .3: w["hw"] = want; n += 1
    print("kerbed medians", n, "of", len(V))
    grass = [p for p in real]; b = strip.bounds
    for x in np.arange(b[0], b[2], 256.0):
        for z in np.arange(b[1], b[3], 256.0):
            if float(city_mesh.hash01(x, z, 4)) < (.75 if x > 2500 or x < -5500 else .35): grass.append(box(x, z, x + 256, z + 256).intersection(strip))
    for x0, z0, x1, z1, k in ((5600, -6000, 7300, -4200, .75), (-8800, 6000, -6300, 9000, .7), (6250, -7750, 7450, -6100, .6), (5300, -4700, 7800, -2700, .4)):       # lawns between the towers of the dense quarters
        for x in np.arange(x0, x1, 72.0):
            for z in np.arange(z0, z1, 72.0):
                if float(city_mesh.hash01(x, z, 6)) < k: grass.append(box(x, z, x + 72, z + 72))
    pickle.dump(dict(real=unary_union(real), grass=unary_union([g for g in grass if not g.is_empty]).buffer(-9).buffer(9, quad_segs=4)), open(CACHE + "/green.pkl", "wb")); D["parks"] = [("", p) for p in real] + [("", p) for p in shapely.get_parts(strip)]; pickle.dump(D, open(f, "wb"))

def solids():
    """Building budget: full footprints beside the drivable streets, merged blocks behind them, nothing low beyond."""
    B = pickle.load(open(CACHE + "/all.pkl", "rb")); W = [LineString([bc.proj(*q) for q in w["pts"]]) for w in pickle.load(open(CACHE + "/a.pkl", "rb"))["ways"] if w["cls"] != 4]
    T = STRtree(W); c = [b["g"] for b in B]; d = np.full(len(B), 1e9); i, q = T.query_nearest(c, return_distance=True, all_matches=False); d[i[0]] = q; h = np.array([b["h"] for b in B]); a = np.array([b["g"].area for b in B])
    big = h > 18; keep = (d < 75) & (a > 45) | big & (d < 2600) | (a > 900) & (d < 500); mid = ~keep & (d < 260) & (a > 60) & ~big; cells = defaultdict(list); out = [B[i] for i in np.nonzero(keep)[0]]
    for i in np.nonzero(mid)[0]: p = B[i]["g"].centroid; cells[(p.x // 90, p.y // 90)].append(i)
    m = 0
    for (x, z), L in cells.items():           # neighbouring villas become one block with a garden-wall outline
        u = unary_union([c[i].buffer(4, join_style=2) for i in L]).buffer(-4, join_style=2).simplify(2.5)
        for p in shapely.get_parts(u):
            if p.geom_type == "Polygon" and p.area > 90: out.append(dict(g=Polygon(p.exterior), h=float(np.mean(h[L])), yr=1930)); m += 1
    pickle.dump(out, open(CACHE + "/solids.pkl", "wb")); print("solids: full", int(keep.sum()), "merged", int(mid.sum()), "into", m, "dropped", int((~keep & ~mid).sum()))

# ---- look: pale walls, blue and bronze glass, sand
city_mesh.TINTS = np.array([[.80, .74, .64], [.86, .82, .75], [.74, .66, .54], [.90, .88, .84], [.70, .64, .56], [.82, .72, .60], [.78, .78, .76]])
city_mesh.GLASS = np.array([[.32, .44, .54], [.22, .34, .44], [.40, .50, .54], [.50, .46, .40], [.26, .30, .36]])
city_props.SIGN_WORDS = ["MARINA CAFE", "PHARMACY", "TOWER GRILL", "DATE HOUSE", "GOLD LANE", "JUICE BAR", "SUPERMARKET", "BLUE DUNE", "KARAK & CO", "HOTEL APARTMENTS", "PEARL SPA", "TAILOR",
    "DESERT ROSE", "SILK ROAD", "OPEN 24 H", "BAKERY", "FALCON GYM", "RUG GALLERY", "SAFFRON", "BANK", "OASIS LOUNGE", "CAMERA CITY", "SEA BREEZE", "NOODLE HOUSE", "PERFUMES", "SPICE BOX",
    "FLOWERS", "OPTICS", "MOONLIGHT", "GALLERY 9", "CORAL ROOM", "CAR WASH"]
_drape = city_mesh.drape
def drape(polys, HF, dy, grid):
    """The second kerb-height layer is the open ground: split it along the lawns, so grass ends in clean lines."""
    if dy == city_mesh.CURB:
        drape.n += 1
        if drape.n == 2: polys = np.concatenate([city_mesh.flat_parts(f(polys, _add.parks), .3)[0] for f in (shapely.intersection, shapely.difference)])
    return _drape(polys, HF, dy, grid)
drape.n = 0

def walls_face_in():
    """The shared emit_buildings has drawn walls inside out (it negates every normal). Ask it, so this heals itself once that is fixed."""
    S = city_mesh.Soup(); city_mesh.emit_buildings([(box(0, 0, 20, 20), 12.0, 1960, 0.0)], lambda x, z: np.zeros(np.shape(x)), S, None, "probe", False); r = S.d["probe"][0]; m = r[1].mean(1) - [10, 6, 10]; return float((m * r[2][:, 0] * [1, 0, 1]).sum()) < 0

_place = city_props.place
def place(D, chains, J, R, own, polys, lift, HF, S, B, zones, tiles):
    """The shared code would plant every open plot: only real parks get trees. Then the city's own things."""
    full = D["green_polys"]; q = shapely.intersection(full, _place.real); D["green_polys"] = city_mesh.flat_parts(q, 200)[0]; pr, n = _place(D, chains, J, R, own, polys, lift, HF, S, B, zones, tiles); D["green_polys"] = full
    extras.dress(D, chains, R, own, polys, HF, S, B, pr); return pr, n
_add = city_mesh.Soup.add
def add(s, nm, Q, N, UV=None, UV2=None, C=None, key=None):
    if nm == "deck": extras.C[0] = s
    if nm in ("facade", "lod") and _add.flip and UV2 is not None:
        N = np.array(N, float); w = np.asarray(UV2)[:, 0, 1] >= 0; N[w] *= -1
    if nm == "terrain" and C is None and len(Q) and _add.parks is not None:
        m = np.asarray(Q)[..., [0, 2]].mean(1); g = shapely.contains_xy(_add.parks, m[:, 0], m[:, 1]); C = np.repeat(np.where(g[:, None], [[.30, .42, .18, 1.0]], [[.86, .77, .62, 0.0]])[:, None], 3, 1)
    return _add(s, nm, Q, N, UV, UV2, C, key)

if __name__ == "__main__":
    os.makedirs(bc.CACHE, exist_ok=True); os.makedirs(bc.OUT, exist_ok=True)
    for s in sys.argv[1:] or ["net", "heights", "geo"]:
        if s == "net": network()
        if s == "geo":
            _add.flip = walls_face_in(); print("walls turned round:", _add.flip); G = pickle.load(open(CACHE + "/green.pkl", "rb")); _add.parks = G["grass"]; _place.real = G["real"]; shapely.prepare(_add.parks); city_mesh.Soup.add = add; city_mesh.drape = drape; city_props.place = place; city_bridges.Kit = lambda: extras.KIT
        getattr(bc, "stage_" + s)()
        if s == "net": lanes_and_loops(); solids()
        if s == "heights": verges()
        bc.log("done", s)
