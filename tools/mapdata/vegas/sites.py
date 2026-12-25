"""Plans the hand-made stops: motels, chapels and diners along the old Boulevard, bulbs on Fremont Street, desert stops.
Usage: tools/.venv/bin/python tools/mapdata/vegas/sites.py      (after build.py heights, before build.py geo)
A stop takes the place of small unnamed buildings whose height is only an estimate; larger, named or measured ones stay.
Writes data/vegas/sites.json and CACHE/sites.pkl {remove: solid indices, trim: {index: smaller footprint}}."""
import os, pickle, sys
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [HERE, os.path.join(HERE, "..")]
os.environ["CITY"] = "vegas"
from common import *
import shapely
from shapely import STRtree
import build_city as bc
SIZE = {"motel_l": (50, 40), "motel_two": (48, 36), "diner_car": (34, 26), "diner_googie": (36, 28), "gas": (38, 28), "drive_in": (74, 78), "laundromat": (26, 22), "liquor": (24, 20), "giant": (30, 24), "chapel": (30, 30), "pawn": (24, 20), "stateline": (150, 90)}
D = pickle.load(open(CACHE + "/c.pkl", "rb")); X = D["X"]; HF = bc.Height(D["H"]); S = pickle.load(open(CACHE + "/solids.pkl", "rb")); rng = np.random.default_rng(77)
ROADS = STRtree([LineString(X[w["s"]]).buffer(w["hw"] + 1.2) for w in D["ways"]]); BT = STRtree([s["g"] for s in S]); taken, sites, remove, trim = [], [], set(), {}

def plane(c, r, f, w, d):
    """Best plane through the ground of a lot: height at its front middle and the two slopes."""
    a = np.array([[u, v] for u in np.linspace(-.5, .5, 5) for v in np.linspace(0, 1, 5)]) * [w, -d]; P = c + a[:, :1] * r + a[:, 1:] * f; y = HF(P[:, 0], P[:, 1]); k = np.linalg.lstsq(np.column_stack([np.ones(len(a)), a]), y, rcond=None)[0]
    return k, float(np.abs(y - np.column_stack([np.ones(len(a)), a]) @ k).max())

APART = {"chapel": 420, "gas": 420, "laundromat": 600, "giant": 700, "liquor": 230, "pawn": 210, "diner_car": 600, "diner_googie": 450, "motel_l": 130, "motel_two": 110}
def offer(kind, p, t, hw, side, seed, setback=3.6, region="desert", force=False):
    """Try one lot beside a road at p with direction t. side 1 is right of travel."""
    if not force and any(q["kind"] == kind and math.dist((q["x"], q["z"]), p) < APART.get(kind, 0) for q in sites): return False
    w, d = SIZE[kind]; n = np.array([-t[1], t[0]]) * side; c = p + n * (hw + setback); f = -n; r = np.array([f[1], -f[0]])           # f looks at the road, r is the model's +X
    R = Polygon([c - r * w / 2, c + r * w / 2, c + r * w / 2 - f * d, c - r * w / 2 - f * d])
    if len(ROADS.query(R, predicate="intersects")) or any(R.distance(q) < 4 for q in taken): return False
    out, cut = [], {}
    for i in BT.query(R, predicate="intersects"):
        b = S[i]; a = b["g"].intersection(R).area
        if i in remove: continue
        weak = b["src"] == "estimate" and b["h"] < 9 and b["g"].area < 1500 and (not b["name"] or b["kind"] in ("motel", "chapel"))
        if weak and a > .3 * b["g"].area: out.append(int(i))
        elif a < .25 * b["g"].area and b["src"] == "estimate": g = b["g"].difference(R.buffer(1)); cut[int(i)] = max(shapely.get_parts(g), key=lambda q: q.area)
        elif not force: return False
        else: out.append(int(i))
    k, err = plane(c, r, f, w, d)
    if err > .5 and not force: return False
    remove.update(out); trim.update(cut); taken.append(R); y = float(k[0]) + .16
    sites.append(dict(kind=kind, region=region, seed=int(seed), x=round(float(c[0]), 2), y=round(y, 3), z=round(float(c[1]), 2), heading=round(math.degrees(math.atan2(-f[0], f[1])), 3), sx=round(float(k[1]), 5), sz=round(float(k[2]), 5), w=w, d=d)); return True

def along(name, z0, z1, x0=-1e9, x1=1e9):
    """Points every 7 m on a named road inside a window: (point, unit direction, half width, one way)."""
    for w in D["ways"]:
        if name not in w["name"] or w["br"]: continue
        P = X[w["s"]]; t = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(P, axis=0).T))])
        for u in np.arange(6, t[-1] - 5, 7.0):
            q = np.array([np.interp(u, t, P[:, 0]), np.interp(u, t, P[:, 1])]); e = np.array([np.interp(u + 2, t, P[:, 0]), np.interp(u + 2, t, P[:, 1])]); v = e - q; l = np.hypot(*v)
            if l > .5 and z0 < q[1] < z1 and x0 < q[0] < x1: yield q, v / l, w["hw"], w["one"]

def street(name, window, kinds, region="desert", gap=0, most=99):
    """Walk a street and take the next stop of the list wherever it fits."""
    n = len(sites); c = list(along(name, *window)); c.sort(key=lambda q: q[0][1] * 1.0 + q[0][0] * .3); k = int(rng.integers(len(kinds)))
    for q, t, hw, one in c:
        if len(sites) - n >= most: break
        if gap and any(math.dist((s["x"], s["z"]), q) < gap for s in sites[n:]): continue
        for side in ((1,) if one else (1, -1)):
            for j in range(3):                 # a smaller neighbour may fit where the big one does not
                if offer(kinds[(k + j) % len(kinds)], q, t, hw, side, rng.integers(1, 10 ** 6), region=region): k += 1 + j; break
    log(name, "stops", len(sites) - n)

def nearest(name, x, z):
    return min(along(name, z - 900, z + 900), key=lambda q: math.dist(q[0], (x, z)))

# Hand-made signs, chapels and downtown fronts with their own surveyed places (src/landmarks/vegas).
VG = os.path.join(HERE, "..", "..", "..", "src", "landmarks", "vegas", "vg_sites.gd"); DOWN = set()
if os.path.exists(VG):
    t = open(VG).read(); PL = json.loads(re.sub(r",\s*\]$", "]", re.search(r"const PLACES := (\[.*?\n\])", t, re.S).group(1).strip())); DOWN = set(json.loads(re.search(r"DOWNTOWN_OSM := (\[.*?\])", t).group(1)))
    W = {"f_nugget_rush": 40, "f_silver_mule": 30, "f_gold_pan": 36, "f_comet_club": 32, "f_queen_of_night": 36, "f_prairie_star": 34, "f_mint_julep": 34, "f_lucky_lantern": 28, "f_boxcar": 38, "f_four_aces": 32, "chapel_steeple": 22, "chapel_drive_in": 32, "parking_helix": 31, "pylon_starburst": 26, "pylon_domes": 24, "pylon_cascade": 26, "pylon_paddle": 22}
    for pid, la, lo, h in PL:
        x, z = proj(lo, la); a = math.radians(h); f = np.array([-math.sin(a), math.cos(a)]); r = np.array([f[1], -f[0]]); w = W.get(pid, 13); d0, d1 = (5, 34) if pid[:2] == "f_" else (4, 17) if "chapel" in pid else (15, 15) if "helix" in pid else (2, 2); c = np.array([x, z]); taken.append(Polygon([c - r * w / 2 + f * d0, c + r * w / 2 + f * d0, c + r * w / 2 - f * d1, c - r * w / 2 - f * d1]))
        if pid[:2] == "f_": remove.update(int(i) for i in BT.query(taken[-1], predicate="intersects") if S[i]["g"].intersection(taken[-1]).area > .12 * min(taken[-1].area, S[i]["g"].area))
        sites.append(dict(kind="part:" + pid, region="", seed=1, x=round(x, 2), y=round(float(HF(x, z)) + .14, 3), z=round(z, 2), heading=h, sx=0, sz=0, w=w, d=d1))
    remove.update(i for i, b in enumerate(S) if int(b["id"]) in DOWN); log("surveyed parts", len(PL))

# The desert first: these have to be exactly there.
for kind, name, x, z, side, region in (("stateline", "Las Vegas Boulevard", -13650, 36650, 1, "desert"), ("motel_l", "Las Vegas Boulevard", -13500, 36480, -1, "desert"), ("gas", "Las Vegas Boulevard", -13420, 36400, 1, "desert"),
                                       ("gas", "Las Vegas Boulevard", -9150, 29900, 1, "desert"), ("diner_car", "Las Vegas Boulevard", -9080, 29840, 1, "desert"), ("giant", "Las Vegas Boulevard", -4800, 25500, 1, "desert"), ("motel_l", "Las Vegas Boulevard", -1900, 20600, 1, "desert"), ("drive_in", "Las Vegas Boulevard", 0, 15200, 1, "desert"), ("liquor", "Las Vegas Boulevard", 0, 9000, 1, "desert")):
    done = False
    for r in range(0, 900, 14):
        for s in (1, -1):
            q, t, hw, one = nearest(name, x + s * r * .6, z + s * r * .8)
            if offer(kind, q, t, hw, side if not one else 1, rng.integers(1, 10 ** 6), setback=16 if kind == "stateline" else 5.0, region=region): done = True; break
        if done: break
    log("desert", kind, "at" if done else "NOT placed", [sites[-1]["x"], sites[-1]["z"]] if done else "")
OLD = ["chapel", "motel_two", "liquor", "motel_l", "pawn", "chapel", "diner_googie", "motel_two", "laundromat", "gas", "motel_l", "pawn", "chapel", "giant", "motel_two", "diner_car"]
street("Las Vegas Boulevard", (-6050, -3900), OLD)
street("Fremont Street", (-6400, -4400, 3150, 6000), ["motel_two", "motel_l", "liquor", "motel_two", "diner_googie", "pawn", "motel_l", "gas", "chapel"])
street("Main Street", (-5600, -3700), ["pawn", "motel_two", "liquor", "gas", "laundromat"], "city")
street("Las Vegas Boulevard", (-3300, -2300), ["motel_l", "gas", "diner_googie", "liquor"])
street("Las Vegas Boulevard", (2750, 4500), ["motel_two", "motel_l", "gas", "diner_googie", "motel_l"], gap=120, most=11)

# Fremont Street: every wall that faces it gets a front of bulbs.
F = LineString(np.concatenate([X[w["s"]] for w in D["ways"] if w["id"] == -100])); fw = next(w["hw"] for w in D["ways"] if w["id"] == -100); fronts = []; clear = F.buffer(fw + 2.5, cap_style=2)
for i in BT.query(F.buffer(40), predicate="intersects"):
    b = S[i]; c = b["g"].centroid
    if clear.contains(c) or b["kind"] == "roof" and b["g"].intersects(clear): remove.add(int(i)); continue
    if b["y0"] > 1 or b["h"] < 4 or i in remove: continue
    g = b["g"].difference(clear); g = max(shapely.get_parts(g), key=lambda q: q.area)
    e = np.array(shapely.geometry.polygon.orient(g.simplify(.8), 1).exterior.coords)
    for p, q in zip(e, e[1:]):
        l = math.dist(p, q); m = (p + q) / 2; s = F.project(Point(*m)); near = np.array(F.interpolate(s).coords[0]); to = near - m; dist = np.hypot(*to)
        if l < 6 or not 5 < s < F.length - 5 or dist > fw + 15: continue
        nrm = np.array([(q - p)[1], -(q - p)[0]]) / l
        if nrm @ to / dist < .85 or any(q.distance(Point(*m)) < 6 for q in taken): continue
        fronts.append((s, l, p, q, nrm, b["h"], m))
fronts.sort(key=lambda f: f[0])
for s, l, p, q, nrm, h, m in fronts:
    n = max(1, round(l / 34))
    for k in range(n):
        c = p + (q - p) * (k + .5) / n; o = nrm; sites.append(dict(kind="front", region="desert", seed=int(rng.integers(1, 10 ** 6)), x=round(float(c[0]), 2), y=round(float(HF(*c)) + .14, 3), z=round(float(c[1]), 2), heading=round(math.degrees(math.atan2(-o[0], o[1])), 3), sx=0, sz=0, w=round(l / n, 2), d=0.0, h=round(float(h), 1)))
log("Fremont fronts", len(fronts), "in", sum(s["kind"] == "front" for s in sites), "pieces")
# Boards beside the freeway and the old road: what is ahead, and what is for sale.
def beside(kind, name, z, off, gives, seed=0, need=None):
    c = [q for q in along(name, z - 260, z + 260) if q[1][1] < -.2 or not q[3]]; c.sort(key=lambda q: abs(q[0][1] - z))
    for q, t, hw, one in c:
        if t[1] > 0: t = -t
        n = np.array([-t[1], t[0]]); p = q + n * (hw + off); b = Point(*p).buffer(need or 1.5)
        if len(ROADS.query(b, predicate="intersects")) or len(BT.query(b, predicate="intersects")) or any(k.intersects(b) for k in taken): continue
        f = -t; sites.append(dict(kind=kind, region=gives, seed=int(seed or rng.integers(1, 10 ** 6)), x=round(float(p[0]), 2), y=round(float(HF(*p)), 3), z=round(float(p[1]), 2), heading=round(math.degrees(math.atan2(-f[0], f[1])), 3), sx=0, sz=0, w=8, d=1)); return True
    log("no room for", kind, gives, z); return False
for z, text in ((36300, "Las Vegas|32 miles"), (33000, "Sloan 11|Las Vegas 29"), (29300, "Las Vegas|24 miles"), (24200, "Sloan|2 miles"), (19700, "Las Vegas|15 miles"), (14800, "Las Vegas|Next 9 exits"), (11200, "Airport|5 miles"), (7000, "The Strip|next exits"), (4400, "Tropicana Ave|2 miles"), (-2600, "Downtown|2 miles")): beside("roadsign", "Las Vegas Freeway", z, 3.2, text)
ADS = ["LUCKY STAR|loosest slots in the desert", "SUNDOWN|rooms 18.95", "PRIME RIB 4.95|all night", "WEDDINGS|no waiting", "ACES HIGH|show at ten", "DESERT ROSE|cold air  warm welcome", "NEON KOI|cocktails", "99 CENT|shrimp cocktail", "STARLITE|free breakfast", "GOLD DUST|the sign you were waiting for", "PAWN 24 HRS|we buy guitars", "LAST CHANCE|gas  ice  fireworks"]
for i, z in enumerate((35700, 34300, 31900, 30500, 27500, 25600, 23000, 21900, 18300, 17000, 13300, 12200, 10300, 9200, 8300, 6300, 5400, -4200)): beside("billboard", "Las Vegas Freeway", z, 14.0, ADS[i % len(ADS)], need=5.0)
for i, z in enumerate((34900, 32300, 28900, 22600, 16400, 12700, 7900, 5900)): beside("billboard", "Las Vegas Boulevard", z, 12.0, ADS[(i * 5 + 3) % len(ADS)], need=5.0)
json.dump(sites, open(OUT + "/sites.json", "w"), separators=(",", ":")); pickle.dump(dict(remove=remove, trim=trim), open(CACHE + "/sites.pkl", "wb"))
import collections; log(collections.Counter(s["kind"] for s in sites).most_common(), "footprints given up", len(remove), "trimmed", len(trim))
