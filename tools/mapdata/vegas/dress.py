"""Everything small that stands on the ground: palms, desert plants, parked cars, poles and reflectors.
Usage: tools/.venv/bin/python tools/mapdata/vegas/dress.py     (after build.py geo)
Writes data/vegas/dress.bin + .json, one blob per 256 m tile, read by src/worlds/vegas/dress.gd:
  p.<kind>  float32 rows of 16: MultiMesh transform (12), then tint rgb and a seed; relative to the tile corner"""
import os, pickle, sys
from collections import defaultdict
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [HERE, os.path.join(HERE, "..")]
os.environ["CITY"] = "vegas"
from common import *
import shapely
from shapely import STRtree
import build_city as bc, city_mesh as cm
from city_props import xform, yaw_of
TILE = 256.0; rng = np.random.default_rng(702)
D = pickle.load(open(CACHE + "/c.pkl", "rb")); X = D["X"]; HF = bc.Height(D["H"]); WAYS = D["ways"]; S = pickle.load(open(CACHE + "/standing.pkl", "rb")); SITES = json.load(open(OUT + "/sites.json"))
ROADS = STRtree([LineString(X[w["s"]]).buffer(w["hw"]) for w in WAYS]); BT = STRtree([s["g"] for s in S]); DECK = STRtree(shapely.points(X[D["h"] > .4]))
def lot(s):
    a = math.radians(s["heading"]); f = np.array([-math.sin(a), math.cos(a)]); r = np.array([f[1], -f[0]]); c = np.array([s["x"], s["z"]]); w, d = s["w"] / 2 + 1, s["d"] + 1; return Polygon([c - r * w + f * 2, c + r * w + f * 2, c + r * w - f * d, c - r * w - f * d])
LOTS = STRtree([lot(s) for s in SITES])
T = defaultdict(lambda: defaultdict(list)); count = defaultdict(int)

def clear(q, road=.6, wall=1.0, deck=12.0):
    """Mask of points clear of roads, decks, walls and hand-made stops."""
    q = np.asarray(q, float); ok = np.ones(len(q), bool)
    if len(q) == 0: return ok
    P = shapely.points(q)
    for t, d in ((ROADS, road), (BT, wall), (LOTS, 1.0), (DECK, deck)): ok[np.unique(t.query(P, predicate="dwithin", distance=d)[0])] = False
    return ok

def put(kind, q, yaw, size, tint=None, lift=0.14, sy=None):
    q = np.asarray(q, float).reshape(-1, 2); n = len(q); y = HF(q[:, 0], q[:, 1]) + lift if n else []; size = np.broadcast_to(size, (n,)); sy = size if sy is None else np.broadcast_to(sy, (n,)); yaw = np.broadcast_to(yaw, (n,)); tint = np.ones((n, 3)) if tint is None else np.broadcast_to(tint, (n, 3)); sd = rng.random(n)
    for i in range(n): k = (int(q[i, 0] // TILE), int(q[i, 1] // TILE)); T[k][kind].append(xform((q[i, 0] - k[0] * TILE, y[i], q[i, 1] - k[1] * TILE), float(yaw[i]), size[i], sy[i], size[i], extra=(*tint[i], sd[i])))
    count[kind] += n

def walk(w, step, start=0.0):
    P = X[w["s"]]; t = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(P, axis=0).T))]); u = np.arange(start, t[-1], step)
    if len(u) == 0: return np.zeros((0, 2)), np.zeros((0, 2))
    f = lambda k: np.stack([np.interp(k, t, P[:, 0]), np.interp(k, t, P[:, 1])], 1); v = f(np.minimum(u + 1.5, t[-1])) - f(np.maximum(u - 1.5, 0)); return f(u), v / np.maximum(np.hypot(*v.T), 1e-6)[:, None]

# ---- palms: both kerbs and the median of the Boulevard, then some on every arterial, few on side streets
done = STRtree([]); spots = []
for w in WAYS:
    z = X[w["s"][0]][1]
    if w["br"] or z > 13500: continue
    blvd = "Las Vegas Boulevard" in w["name"] and z < 4700; fre = w["id"] == -100
    if w["cls"] in (0, 5) or fre: continue
    step, odds = (15.0, .92) if blvd else (30.0, .42) if w["cls"] <= 2 else (38.0, .16)
    q, d = walk(w, step, rng.uniform(0, step))
    if len(q) == 0: continue
    n = np.stack([-d[:, 1], d[:, 0]], 1)
    for side in ((1, -1)):
        off = w["hw"] + (1.7 if side == 1 or not w["one"] else 1.1); p = q + n * side * off; ok = rng.random(len(p)) < odds
        if len(p[ok]): spots.append((p[ok], blvd))
for p, blvd in spots:
    k = clear(p, .75, 1.6); p = p[k]
    if len(p) == 0: continue
    date = rng.random(len(p)) < (.45 if blvd else .15); put("fan_palm", p[~date], rng.uniform(0, 6.28, (~date).sum()), rng.uniform(.75, 1.3, (~date).sum())); put("date_palm", p[date], rng.uniform(0, 6.28, date.sum()), rng.uniform(.85, 1.15, date.sum()))
tr = np.array([proj(e["lon"], e["lat"]) for e in load("land") if e["type"] == "node"]); tr = tr[clear(tr, .5, .8)]; k = rng.random(len(tr)) < .6; put("fan_palm", tr[k], rng.uniform(0, 6.28, k.sum()), rng.uniform(.6, 1.1, k.sum())); put("mesquite", tr[~k], rng.uniform(0, 6.28, (~k).sum()), rng.uniform(.8, 1.3, (~k).sum()))
hs = np.array([[s["x"], s["z"]] for s in S if s["kind"] in ("house", "yes", "apartments") and s["g"].area > 90 and s["h"] < 9]); hs = hs[rng.random(len(hs)) < .5]; p = hs + rng.uniform(-17, 17, hs.shape); p = p[clear(p, 1.5, 1.2)]; k = rng.random(len(p)); put("fan_palm", p[k < .3], rng.uniform(0, 6.28, (k < .3).sum()), rng.uniform(.5, 1.1, (k < .3).sum())); m = (k >= .3) & (k < .75); put("mesquite", p[m], rng.uniform(0, 6.28, m.sum()), rng.uniform(.6, 1.2, m.sum()))
log("trees", dict(count))

# ---- the desert: creosote every few steps, yuccas in stands, stones
far = [w for w in WAYS if X[w["s"][0]][1] > 5200 and not w["br"]]; line = np.concatenate([X[w["s"]] for w in far])
cells = np.unique(np.round(line / 24).astype(int), axis=0); P = []
for r, per in ((1, 5.2), (3, 1.9), (6, .42)):
    o = np.array([[i, j] for i in range(-r, r + 1) for j in range(-r, r + 1)]); C = np.unique((cells[:, None] + o[None]).reshape(-1, 2), axis=0); n = rng.poisson(per, len(C)); P.append((np.repeat(C, n, axis=0) + rng.uniform(-.5, .5, (n.sum(), 2))) * 24.0)
p = np.concatenate(P); p = p[clear(p, 2.6, 1.0, 9.0)]; r = rng.random(len(p)); high = HF(p[:, 0], p[:, 1]) > 300; stand = np.sin(p[:, 0] * .006) * np.sin(p[:, 1] * .0047) > .25
yuc = (r < .05) | (high & stand & (r < .22)); rock = ~yuc & (r > .9); bush = ~yuc & ~rock
put("yucca", p[yuc], rng.uniform(0, 6.28, yuc.sum()), rng.uniform(.55, 1.35, yuc.sum()), lift=0.0); put("rock", p[rock], rng.uniform(0, 6.28, rock.sum()), rng.uniform(.25, 1.1, rock.sum()) ** 1.4, lift=-.05)
g = rng.random((bush.sum(), 1)); put("bush", p[bush], rng.uniform(0, 6.28, bush.sum()), rng.uniform(.5, 1.25, bush.sum()), tint=np.array([[.24, .25, .13]]) * (1 - g) + np.array([[.42, .36, .22]]) * g, lift=0.0)
# ---- reflectors on the shoulders, wooden poles along the old road, steel ones across the plain
for w in far:
    if w["cls"] in (0, 5) or "Las Vegas Boulevard" in w["name"]:
        q, d = walk(w, 60.0, 20.0)
        if len(q) == 0: continue
        n = np.stack([-d[:, 1], d[:, 0]], 1)
        for side in (1, -1): p = q + n * side * (w["hw"] + 1.1); k = clear(p, .5, .5, 3.0); put("post", p[k], [yaw_of(v) for v in d[k]], 1.0, tint=(1, .55, .1) if side == -1 and w["one"] else (1, 1, 1), lift=0.0)
    if "Las Vegas Boulevard" in w["name"] and w["cls"] >= 2:
        q, d = walk(w, 58.0, 9.0); 
        if len(q): p = q + np.stack([-d[:, 1], d[:, 0]], 1) * 13.0; k = clear(p, 3.0, 1.0); put("pole", p[k], [yaw_of(v) for v in d[k]], 1.0, lift=0.0)
a = np.array([-1500.0, 14500.0]); b = np.array([-12300.0, 38200.0]); L = np.hypot(*(b - a)); t = np.arange(0, L, 330.0)[:, None] / L; p = a + (b - a) * t + np.array([1300.0, 700.0]); k = clear(p, 10, 3); put("pylon", p[k], yaw_of((b - a) / L), 1.0, lift=0.0)

# ---- parked cars on the painted stalls of lot.gdshader
shops = [s for s in S if s["kind"] not in ("house", "roof") and s["g"].area > 260]; SH = STRtree([s["g"] for s in shops]); big = STRtree([LineString(X[w["s"]]) for w in WAYS if w["cls"] <= 2 and X[w["s"][0]][1] < 5200]); q = []
gx = np.arange(math.floor(CX0 / 18.5), math.ceil(CX1 / 18.5)) * 18.5; gz = np.arange(math.floor(CZ0 / 2.75), math.ceil(CZ1 / 2.75)) * 2.75 + 1.4
for u, face in ((2.75, 1), (15.75, -1)):
    x, z = np.meshgrid(gx + u, gz); x, z = x.ravel(), z.ravel(); full = .5 + .5 * np.sin(x * .013 + 2) * np.sin(z * .011 + 1); m = rng.random(len(x)) < .30 * full; x, z = x[m], z[m]; P = shapely.points(x, z); m = np.zeros(len(x), bool); m[np.unique(SH.query(P, predicate="dwithin", distance=33)[0])] = True; k = np.zeros(len(x), bool); k[np.unique(big.query(P, predicate="dwithin", distance=150)[0])] = True; m &= k; p = np.stack([x[m], z[m]], 1); p = p[clear(p, 4.4, 2.4)]; q.append((p, face))
CARS = np.array([(.72, .68, .58), (.55, .08, .07), (.9, .89, .85), (.12, .18, .32), (.35, .24, .12), (.62, .55, .3), (.2, .28, .22), (.05, .05, .06), (.55, .58, .62), (.75, .5, .25), (.95, .95, .95), (.3, .31, .33)])
for p, face in q: put("car", p + rng.uniform(-.25, .25, p.shape) * [1, .3], math.pi / 2 * face + (rng.random(len(p)) < .25) * math.pi, rng.uniform(.95, 1.05, len(p)), tint=CARS[rng.integers(0, len(CARS), len(p))])
x, z = np.meshgrid(gx[::2] + 9.25, gz[::16]); p = np.stack([x.ravel(), z.ravel()], 1); P = shapely.points(p); m = np.zeros(len(p), bool); m[np.unique(SH.query(P, predicate="dwithin", distance=33)[0])] = True; p = p[m]; p = p[clear(p, 5.0, 4.0)]; put("lot_lamp", p, 0.0, 1.0)

out = cm.Pack(OUT + "/dress")
for k, kinds in sorted(T.items()): out.put("t%d,%d" % k, {"p." + n: np.array(r, "<f4") for n, r in kinds.items()})
log(dict(count), "tiles", len(T), "MB %.1f" % (out.close() / 1e6))
