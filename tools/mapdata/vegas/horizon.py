"""Everything seen from far away: mountains, desert floor, suburbs, towers, street lights and moving headlights.
Usage: tools/.venv/bin/python tools/mapdata/vegas/horizon.py     (after build.py heights)
Writes data/vegas/horizon.bin + .json (city_pack format), one mesh each, in map metres from the origin:
  land.<n>  v n c i        terrain; c = rgb, a unused
  suburb.<n> v n c i       invented low blocks round the mapped city (it really is built up; the shapes are not data)
  tower     v n u w c i    mapped buildings of 38 m and over; u metres, w = (height, use), c = tint + seed
  lamp      v p c          points; p = path x, y, z + rate; c = rgb * power, kind (0 lamp, 1 traffic, 2 sign, 3 beacon)"""
import os, pickle, sys
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [HERE, os.path.join(HERE, "..")]
os.environ["CITY"] = "vegas"
from common import *
import shapely
from shapely import STRtree
import city_mesh as cm, build_city as bc
rng = np.random.default_rng(1986)
D = pickle.load(open(CACHE + "/c.pkl", "rb")); X = D["X"]; HF = bc.Height(D["H"]); GH = D["H"]
R = 84000.0
D9 = Dem(9, -R, -R, R, R + 30000); D12 = Dem(12, -24000, -22000, 20000, 47000)
CITYBOX = box(CX0, CZ0, CX1, CZ1)
road_pts = STRtree(shapely.points(X[::4]))
out = cm.Pack(OUT + "/horizon")

def in_grid(x, z): return (x > GRID[0]) & (x < GRID[0] + GRID[2]) & (z > GRID[1]) & (z < GRID[1] + GRID[3])
def ground(x, z):
    """Best height anywhere: the baked grid where it exists, raw tiles beyond."""
    x, z = np.asarray(x, float), np.asarray(z, float); g = in_grid(x, z); f = (x > -23900) & (x < 19900) & (z > -21900) & (z < 46900)
    return np.where(g, HF(x, z), np.where(f, D12(x, z), D9(x, z)))

def colour(x, z, y, slope):
    n = np.sin(x * .0011 + 1.3) * np.sin(z * .0013) + .6 * np.sin(x * .0041 + z * .0029); flat = np.array([.42, .325, .225]); red = np.array([.36, .225, .15]); rock = np.array([.30, .255, .22]); pine = np.array([.12, .14, .095])
    c = flat + n[..., None] * .025; k = np.clip((slope - .04) / .16, 0, 1)[..., None]; c = c * (1 - k) + (red * .5 + rock * .5) * k
    r = np.exp(-(((x + 23500) / 5000) ** 2 + ((z + 1500) / 9000) ** 2))[..., None]; c = c * (1 - .7 * r) + np.array([.50, .235, .145]) * .7 * r     # red sandstone in the west
    p = np.clip((y - 1300) / 500, 0, 1)[..., None] * .8; c = c * (1 - p) + pine * p; s = np.clip((y - 2350) / 250, 0, 1)[..., None]; c = c * (1 - s) + .72 * s
    d = np.hypot((x + 5600) / 2300, (z - 34300) / 3300) + .12 * np.sin(np.arctan2(z - 34300, x + 5600) * 5); l = (np.clip((1.05 - d) / .1, 0, 1) * (slope < .02))[..., None]; return c * (1 - l) + np.array([.74, .67, .56]) * l      # dry lake

def grid(x0, x1, z0, z1, s, hole, sink):
    """Regular mesh with a rectangular hole; `sink` lowers it under the detailed tiles near roads."""
    xs, zs = np.arange(x0, x1 + 1, s), np.arange(z0, z1 + 1, s); gx, gz = np.meshgrid(xs, zs); y = ground(gx, gz)
    if sink:
        near = np.zeros(gx.shape, bool); near.ravel()[road_pts.query(shapely.points(gx.ravel(), gz.ravel()), predicate="dwithin", distance=1000)[0]] = True; P = np.pad(y, 1, mode="edge")
        # The lowest of the finer samples around each vertex keeps this below the baked ground.
        lo = y.copy()
        for a in np.linspace(-1, 1, 7):
            for b in np.linspace(-1, 1, 7): lo = np.minimum(lo, ground(gx + a * s, gz + b * s))
        y = np.where(near, lo - 2.2, y)
    sl = np.hypot(*np.gradient(y, s)); nz, nx = np.gradient(y, s); N = np.stack([-nx, np.ones_like(nx), -nz], -1); N /= np.linalg.norm(N, axis=-1)[..., None]; C = colour(gx, gz, y, sl)
    if hole:
        m = (gx > hole[0] + 1) & (gx < hole[1] - 1) & (gz > hole[2] + 1) & (gz < hole[3] - 1)
    else: m = np.zeros(gx.shape, bool)
    I = np.arange(gx.size).reshape(gx.shape); a, b, c, d = I[:-1, :-1], I[:-1, 1:], I[1:, :-1], I[1:, 1:]; bad = m[:-1, :-1] | m[:-1, 1:] | m[1:, :-1] | m[1:, 1:]
    T = np.concatenate([np.stack([a, b, d], -1)[~bad], np.stack([a, d, c], -1)[~bad]]); return np.stack([gx, y, gz], -1).reshape(-1, 3), N.reshape(-1, 3), C.reshape(-1, 3), T

def put(name, V, N, C, I, **extra):
    u, i = np.unique(I.ravel(), return_inverse=True); C = np.concatenate([C, np.ones((len(C), 1))], 1) if C.shape[1] == 3 else C
    a = {name + ".v": V[u].astype("<f4"), name + ".n": N[u].astype("<f4"), name + ".c": C[u].astype("<f4"), name + ".i": i.reshape(-1).astype("<i4")}
    for k, v in extra.items(): a[f"{name}.{k}"] = v[u].astype("<f4")
    return a

inner = (-24064, 19968, -21760, 46848); s = 256.0
V, N, C, I = grid(*inner, s, None, True); ctr = V[I].mean(1); k = 0
for i in range(2):
    for j in range(3):
        m = (ctr[:, 0] > (-2048 if i else -1e9)) & (ctr[:, 0] <= (1e9 if i else -2048)) & (ctr[:, 2] > -21760 + j * 22870) & (ctr[:, 2] <= -21760 + (j + 1) * 22870); out.put(f"land.{k}", put("land", V, N, C, I[m])); k += 1
sx = 1024.0; V, N, C, I = grid(-80 * sx, 80 * sx, -80 * sx, 106 * sx, sx, (-23 * sx, 19 * sx, -21 * sx, 45 * sx), False); out.put(f"land.{k}", put("land", V, N, C, I)); log("land meshes", k + 1, "outer triangles", len(I))

# ---- suburbs
def built(x, z):
    """Where the valley is built up today, roughly: a wide patch round the mapped city, not on slopes, thinner at the rim."""
    d = np.hypot((x - 500) / 14500, (z + 1500) / 13200); e = 60.0; y = ground(x, z); sl = np.hypot(ground(x + e, z) - y, ground(x, z + e) - y) / e; return (d < 1) & (sl < .035) & (y < 430), d
g = np.arange(-15000, 16500, 152.0); gx, gz = np.meshgrid(g, g); p = np.stack([gx.ravel(), gz.ravel()], 1) + rng.uniform(-30, 30, (gx.size, 2))
ok, d = built(p[:, 0], p[:, 1]); ok &= ~in_city(p[:, 0], p[:, 1], 70) & (rng.random(len(p)) > .12 + .5 * d ** 4); ok[road_pts.query(shapely.points(p), predicate="dwithin", distance=300)[0]] = False; p = p[ok]; q = rng.random(len(p))
size = np.where(q[:, None] < .82, np.stack([rng.uniform(70, 120, len(p)), rng.uniform(13, 20, len(p))], 1), rng.uniform(35, 90, (len(p), 2))); h = np.where(q < .82, rng.uniform(4.5, 7.5, len(p)), rng.uniform(6, 13, len(p))); turn = rng.random(len(p)) < .5; size[turn] = size[turn][:, ::-1]; y = ground(p[:, 0], p[:, 1])
tint = np.array([[.62, .50, .38], [.70, .60, .48], [.55, .42, .32], [.66, .62, .56]])[rng.integers(0, 4, len(p))] * .8; roof = np.array([[.46, .29, .20], [.52, .44, .36], [.60, .58, .54]])[rng.integers(0, 3, len(p))] * .8
F = [((-1, -1), (1, -1), (0, 0, -1)), ((1, -1), (1, 1), (1, 0, 0)), ((1, 1), (-1, 1), (0, 0, 1)), ((-1, 1), (-1, -1), (-1, 0, 0))]; VV, NN, CC = [], [], []
P3 = lambda u, v, yy: np.stack([p[:, 0] + u * size[:, 0] / 2, yy, p[:, 1] + v * size[:, 1] / 2], 1)
for a, b, n in F: VV.append(np.stack([P3(*a, y - 3), P3(*b, y - 3), P3(*b, y + h), P3(*a, y + h)], 1)); NN.append(np.tile(np.array(n, float), (len(p), 4, 1))); CC.append(np.repeat(tint[:, None], 4, 1))
VV.append(np.stack([P3(-1, -1, y + h), P3(1, -1, y + h), P3(1, 1, y + h), P3(-1, 1, y + h)], 1)); NN.append(np.tile([0, 1., 0], (len(p), 4, 1))); CC.append(np.repeat(roof[:, None], 4, 1))
VV, NN, CC = np.concatenate(VV), np.concatenate(NN), np.concatenate(CC); own = np.tile(np.arange(len(p)), 5)
def quad_index(P, N):
    b = np.arange(len(P)) * 4; f = (np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0]) * N[:, 0]).sum(1) > 0; a = np.stack([b, b + 1, b + 2, b, b + 2, b + 3], 1); a[f] = a[f][:, [0, 2, 1, 3, 5, 4]]; return a.reshape(-1, 3)
sector = ((np.arctan2(p[:, 1], p[:, 0]) + math.pi) / (2 * math.pi) * 8).astype(int) % 8
for i in range(8): m = sector[own] == i; out.put(f"suburb.{i}", put("suburb", VV[m].reshape(-1, 3), NN[m].reshape(-1, 3), CC[m].reshape(-1, 3), quad_index(VV[m], NN[m])))
log("suburb blocks", len(p))

# ---- towers
from build import suppressed
GONE = suppressed(); S = [b for b in pickle.load(open(CACHE + "/solids.pkl", "rb")) if b["h"] >= 38]      # hand-made models take over from further out: use + 10
V, N, U, W, C, I = [], [], [], [], [], []; n = 0
GL = np.array([[.40, .30, .20], [.30, .33, .38], [.46, .42, .36], [.55, .48, .40], [.24, .26, .30]])
for b in S:
    ring = np.array(b["g"].simplify(2.0).exterior.coords); 
    if not b["g"].exterior.is_ccw: ring = ring[::-1]
    gy = float(HF(b["x"], b["z"])); y0, y1 = gy + b["y0"], gy + b["h"]; t = 0.0; col = [*GL[int(b["seed"] * 4.99)], b["seed"]]; use = (2 if b["seed"] < .4 else 3) + (10 if int(b["id"]) in GONE else 0)
    for a, c in zip(ring, ring[1:]):
        l = math.dist(a, c)
        if l < .3: continue
        m = np.array([(c - a)[1], 0, -(c - a)[0]]) / l; q = m[[0, 2]] * .8; V += [[a[0] + q[0], y0, a[1] + q[1]], [c[0] + q[0], y0, c[1] + q[1]], [c[0] + q[0], y1, c[1] + q[1]], [a[0] + q[0], y1, a[1] + q[1]]]; N += [m] * 4; U += [[t, b["y0"]], [t + l, b["y0"]], [t + l, b["h"]], [t, b["h"]]]; W += [[b["h"], use]] * 4; C += [col] * 4; I += [[n, n + 2, n + 1], [n, n + 3, n + 2]]; n += 4; t += l
out.put("tower", put("tower", np.array(V), np.array(N), np.array(C), np.array(I), u=np.array(U, float), w=np.array(W, float))); log("towers", len(S))

# ---- lights
L = []                                          # x, y, z, path xyz, rate, r, g, b, kind
SOD, LED, WARM = np.array([1.0, .50, .15]), np.array([.92, .96, 1.0]), np.array([1.0, .74, .44])
def lamp(p, y, c, power, path=None, rate=None, kind=0):
    n = len(p); pw = np.broadcast_to(np.asarray(power, float), (n,)); c = np.broadcast_to(c, (n, 3)); L.append(np.concatenate([np.stack([p[:, 0], y, p[:, 1]], 1), np.zeros((n, 3)) if path is None else path, (rng.random(n) if rate is None else np.broadcast_to(rate, (n,)))[:, None], c * pw[:, None], np.full((n, 1), float(kind))], 1))
A = np.concatenate([X[w["s"]] for w in D["ways"] if w["cls"] in (0, 1, 2)]); B = np.concatenate([X[w["s"]] for w in D["ways"] if w["cls"] not in (0, 1, 2)])
for Q, step, power in ((A, 9, 1.0), (B, 14, .55)):
    q = Q[::step]; q = q[q[:, 1] < 14000]; q = q + rng.uniform(-6, 6, q.shape); led = rng.random(len(q)) < .55; lamp(q, ground(q[:, 0], q[:, 1]) + 8.5, np.where(led[:, None], LED, SOD), power * rng.uniform(.6, 1.2, len(q)))
BLOCK = 804.7; spots = []                       # the valley's half-mile grid, beyond the mapped streets
for axis in (0, 1):
    for i in range(-20, 21):
        t = np.arange(-16500, 16500, 62.0); a = np.full(len(t), i * BLOCK) + 60; major = i % 2 == 0; q = np.stack([a, t] if axis == 0 else [t, a], 1) + rng.uniform(-7, 7, (len(t), 2)); spots.append((q[rng.random(len(q)) < (.95 if major else .7)], 1.0 if major else .7))
for q, pw in spots:
    ok, d = built(q[:, 0], q[:, 1]); q = q[ok & ~in_city(q[:, 0], q[:, 1], 20)]
    if len(q): led = rng.random(len(q)) < .5; lamp(q, ground(q[:, 0], q[:, 1]) + 8.5, np.where(led[:, None], LED, SOD), pw * rng.uniform(.5, 1.2, len(q)))
q = rng.uniform([-15000, -15500], [15500, 12500], (30000, 2)); ok, d = built(q[:, 0], q[:, 1]); q = q[ok & ~in_city(q[:, 0], q[:, 1], 20) & (rng.random(len(q)) > d ** 3)]; lamp(q, ground(q[:, 0], q[:, 1]) + 4, np.where(rng.random((len(q), 1)) < .7, WARM, SOD), .28 * rng.uniform(.5, 1.6, len(q)))
b = [s for s in pickle.load(open(CACHE + "/solids.pkl", "rb")) if s["kind"] not in ("house", "roof") and s["g"].area > 400]; q = np.array([[s["x"], s["z"]] for s in b]); hue = np.array([[1, .12, .25], [.1, .7, 1], [1, .6, .12], [1, .95, .8], [.95, .95, 1], [.75, .2, 1], [.15, 1, .45]])[rng.integers(0, 7, len(b))]
strip = np.exp(-(np.minimum(np.abs(q[:, 0] - np.interp(q[:, 1], [-6500, -3000, -1300, 4000], [2900, 1250, 330, 0])), 1500) / 420) ** 2); lamp(q + rng.uniform(-14, 14, q.shape), ground(q[:, 0], q[:, 1]) + np.array([min(s["h"], 60) for s in b]) + 1, hue, .35 + 2.4 * strip, kind=2)
b = [s for s in S if s["h"] > 60]; q = np.array([[s["x"], s["z"]] for s in b]); lamp(q, ground(q[:, 0], q[:, 1]) + np.array([s["h"] for s in b]) + 3, np.array([1.0, .04, .02]), 1.4, kind=3)
# Traffic: points running along pieces of the freeways and the Boulevard.
def stream(w, gap, v):
    P = X[w["s"]]; t = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(P, axis=0).T))]); n = max(1, round(t[-1] / 420)); c = np.linspace(0, t[-1], n + 1); K = np.stack([np.interp(c, t, P[:, 0]), np.interp(c, t, P[:, 1])], 1); y = HF(K[:, 0], K[:, 1]) + np.interp(c, t, D["h"][w["s"]]) + .9
    for i in range(n):
        l = c[i + 1] - c[i]; m = rng.poisson(l / gap)
        if m and l > 30: d3 = np.array([K[i + 1][0] - K[i][0], y[i + 1] - y[i], K[i + 1][1] - K[i][1]]); a = np.tile(K[i], (m, 1)); lamp(a, np.full(m, y[i]), np.array([1.0, 1.0, 1.0]), rng.uniform(.8, 1.3, m), np.tile(d3, (m, 1)), rng.integers(1, 9999, m) + min(v / l, .95), 1)
for w in D["ways"]:
    far = X[w["s"][0]][1] > 14000
    if w["cls"] == 0: stream(w, 300 if far else 70, 29)
    elif "Las Vegas Boulevard" in w["name"]: stream(w, 1500 if far else 55, 24 if far else 11)
    elif w["cls"] == 1: stream(w, 110, 14)
A = np.concatenate(L).astype("<f4"); out.put("lamp", {"lamp.v": A[:, :3], "lamp.p": A[:, 3:7], "lamp.c": A[:, 7:11]}); log("lights", len(A), "traffic", int((A[:, 10] == 1).sum())); log("horizon.bin MB %.1f" % (out.close() / 1e6))
