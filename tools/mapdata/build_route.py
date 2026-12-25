#!/usr/bin/env python
"""Turn a route file (tools/mapdata/routes/ID.json) into streaming data in data/routes/ID/.
Usage: tools/.venv/bin/python tools/mapdata/build_route.py pch [--plan-only]

Local metres: x east, z south (north is -Z), y up, relative to the route file's "origin".
Outputs  route.bin  stations (see write_route), route.json  bridges, signs, places, biome,
         tiles.bin  zlib terrain tiles, tiles.idx  their index, trees.bin/.idx  props."""
import heapq, json, math, os, struct, sys, time, zlib
from concurrent.futures import ThreadPoolExecutor
from multiprocessing import get_context
import urllib.request
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "data", "routes")
ELEV = os.path.join(HERE, "raw", "elev")
URL = "https://s3.amazonaws.com/elevation-tiles-prod/terrarium/%d/%d/%d.png"
R = 6371008.8
STEP = 3.0              # station spacing, m
CELL0 = 2.0             # finest terrain cell, m
N = 64                  # cells per tile
LEVELS = 7              # tile sizes 128 m .. 8192 m
KEEP = [110, 330, 720, 1500, 3000, 6000, 11000]   # a tile exists if the road is this close
QUANT = [0.01 * 2 ** k for k in range(LEVELS)]
MARGIN = [0.14, 0.2, 0.35, 0.7, 1.2, 2.0, 4.0]    # terrain kept this far under the road
TREE_TILE = 256.0
G = {}                  # shared with forked workers


# ---------------------------------------------------------------- projection
class Proj:
    def __init__(s, origin):
        s.lat0, s.lon0 = origin
        s.kz = math.radians(1) * R
        s.kx = s.kz * math.cos(math.radians(s.lat0))
    def fwd(s, lat, lon):
        return (np.asarray(lon) - s.lon0) * s.kx, -(np.asarray(lat) - s.lat0) * s.kz
    def inv(s, x, z):
        return s.lat0 - np.asarray(z) / s.kz, s.lon0 + np.asarray(x) / s.kx


# ---------------------------------------------------------------- centreline
def join_ways(cfg):
    """Shortest legal path over the OSM ways. Returns lat/lon points and a bridge name (or None) per segment."""
    els = [e for e in json.load(open(os.path.join(HERE, cfg["osm"])))["elements"] if e.get("geometry")]
    graph, pos = {}, {}
    for e in els:
        t, g = e.get("tags", {}), e["geometry"]
        ids = e.get("nodes") or [(round(p["lat"], 7), round(p["lon"], 7)) for p in g]
        name = None
        if t.get("bridge", "no") != "no":
            name = t.get("bridge:name") or (t.get("name") if "ridge" in t.get("name", "") else "") or ""
        for n, p in zip(ids, g):
            pos[n] = (p["lat"], p["lon"])
        for a, b in zip(ids, ids[1:]):
            d = dist_ll(pos[a], pos[b])
            if t.get("oneway") != "-1":
                graph.setdefault(a, []).append((b, d, name))
            if t.get("oneway") not in ("yes", "1", "true"):
                graph.setdefault(b, []).append((a, d, name))
    near = lambda ll: min(pos, key=lambda n: dist_ll(pos[n], ll))
    s, goal = near(cfg["start"]), near(cfg["end"])
    best, prev, heap = {s: 0.0}, {}, [(0.0, 0, s)]
    c = 0
    while heap:
        d, _, n = heapq.heappop(heap)
        if n == goal:
            break
        if d > best[n]:
            continue
        for m, w, name in graph.get(n, []):
            if d + w < best.get(m, 1e18):
                best[m] = d + w
                prev[m] = (n, name)
                c += 1
                heapq.heappush(heap, (d + w, c, m))
    if goal not in best:
        far = max(best, key=lambda n: best[n])
        raise SystemExit("route is broken after %.1f km at %s" % (best[far] / 1000, pos[far]))
    path, names, n = [goal], [], goal
    while n != s:
        n, name = prev[n]
        path.append(n)
        names.append(name)
    return np.array([pos[n] for n in reversed(path)]), names[::-1]


def dist_ll(a, b):
    k = math.radians(1) * R
    return math.hypot((a[0] - b[0]) * k, (a[1] - b[1]) * k * math.cos(math.radians(a[0])))


def smooth(data, weight, lam, order):
    """Penalised least squares: min sum w (y-d)^2 + lam |diff^order y|^2, by banded LDL."""
    n = len(weight)
    data = np.asarray(data, float).reshape(n, -1)
    c = np.array([(-1) ** (order - k) * math.comb(order, k) for k in range(order + 1)], float)
    band = np.zeros((order + 1, n))              # band[k][i] = A[i, i-k]
    band[0] = weight
    for i in range(order + 1):
        for j in range(i + 1):
            band[i - j, i:n - order + i] += lam * c[i] * c[j]
    rows = band.T.tolist()
    b = (data * np.asarray(weight)[:, None]).tolist()
    m = len(b[0])
    L, D = [None] * n, [0.0] * n
    for i in range(n):
        row = rows[i]
        l = [0.0] * (order + 1)
        for k in range(min(order, i), 0, -1):
            j = i - k
            v = row[k]
            for q in range(k + 1, min(order, i) + 1):
                if q - k <= order:
                    v -= l[q] * L[j][q - k] * D[i - q]
            l[k] = v / D[j]
        D[i] = row[0] - sum(l[k] * l[k] * D[i - k] for k in range(1, min(order, i) + 1))
        L[i] = l
        for a in range(m):
            b[i][a] -= sum(l[k] * b[i - k][a] for k in range(1, min(order, i) + 1))
    for i in range(n - 1, -1, -1):
        for a in range(m):
            b[i][a] = b[i][a] / D[i] - sum(L[i + k][k] * b[i + k][a] for k in range(1, min(order, n - 1 - i) + 1))
    return np.array(b)


def resample(p, step):
    s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(p, axis=0).T))])
    n = int(s[-1] / step)
    t = np.arange(n + 1) * step
    return np.stack([np.interp(t, s, p[:, 0]), np.interp(t, s, p[:, 1])], 1), s


def gauss(a, sigma):
    r = int(sigma * 3) + 1
    k = np.exp(-0.5 * (np.arange(-r, r + 1) / sigma) ** 2)
    return np.convolve(np.pad(a, r, mode="edge"), k / k.sum(), "valid")


# ---------------------------------------------------------------- elevation
def merc(lat, lon, z):
    n = 2 ** z * 256
    lat = np.radians(lat)
    return (np.asarray(lon) + 180) / 360 * n, (1 - np.log(np.tan(lat) + 1 / np.cos(lat)) / math.pi) / 2 * n


class Dem:
    """Mosaic of terrarium tiles, sampled with a cubic B-spline so there are no facets."""
    def __init__(s, proj, z, px, pz, reach):
        s.proj, s.z = proj, z
        want = set()
        for dx in np.linspace(-reach, reach, 5):
            for dz in np.linspace(-reach, reach, 5):
                if math.hypot(dx, dz) <= reach * 1.01:
                    X, Y = merc(*proj.inv(px + dx, pz + dz), z)
                    want |= set(zip((X // 256).astype(int).tolist(), (Y // 256).astype(int).tolist()))
        xs, ys = [t[0] for t in want], [t[1] for t in want]
        s.x0, s.y0 = min(xs), min(ys)
        s.w, s.h = max(xs) - s.x0 + 1, max(ys) - s.y0 + 1
        with ThreadPoolExecutor(6) as ex:
            tiles = dict(zip(want, ex.map(lambda t: s.fetch(*t), want)))
        s.a = np.zeros((s.h * 256, s.w * 256), np.float32)
        s.has = np.zeros((s.h, s.w), bool)
        for (x, y), im in tiles.items():
            if im is not None:
                s.a[(y - s.y0) * 256:(y - s.y0 + 1) * 256, (x - s.x0) * 256:(x - s.x0 + 1) * 256] = im
                s.has[y - s.y0, x - s.x0] = True
        print("  elevation z%d: %d tiles" % (z, len(want)))

    def fetch(s, x, y):
        f = os.path.join(ELEV, "%d_%d_%d.png" % (s.z, x, y))
        if not os.path.exists(f):
            req = urllib.request.Request(URL % (s.z, x, y), headers={"User-Agent": "terrain-builder/1.0"})
            for k in range(4):
                try:
                    data = urllib.request.urlopen(req, timeout=20).read()
                    break
                except Exception as e:
                    if k == 3:
                        raise SystemExit("tile %s: %s" % (URL % (s.z, x, y), e))
                    time.sleep(1 + k)
            tmp = f + ".%d.part" % os.getpid()
            open(tmp, "wb").write(data)
            os.replace(tmp, f)
        a = np.asarray(Image.open(f).convert("RGB"), np.float32)
        return a[..., 0] * 256 + a[..., 1] + a[..., 2] / 256 - 32768

    def sample(s, x, z):
        X, Y = merc(*s.proj.inv(x, z), s.z)
        X = np.clip(X - s.x0 * 256 - 0.5, 2, s.w * 256 - 4)
        Y = np.clip(Y - s.y0 * 256 - 0.5, 2, s.h * 256 - 4)
        xi, yi = X.astype(int), Y.astype(int)
        fx, fy = (X - xi).astype(np.float32), (Y - yi).astype(np.float32)
        w = lambda t: ((1 - t) ** 3 / 6, (3 * t ** 3 - 6 * t ** 2 + 4) / 6, (-3 * t ** 3 + 3 * t ** 2 + 3 * t + 1) / 6, t ** 3 / 6)
        wx, wy = w(fx), w(fy)
        out = 0
        for j in range(4):
            out = out + wy[j] * sum(wx[i] * s.a[yi + j - 1, xi + i - 1] for i in range(4))
        ok = s.has[np.clip(yi // 256, 0, s.h - 1), np.clip(xi // 256, 0, s.w - 1)]
        return out, ok


# ---------------------------------------------------------------- noise
def vnoise(x, z, wl, seed):
    """Smooth value noise in -1..1 with wavelength wl metres."""
    x, z = x / wl, z / wl
    xi, zi = np.floor(x).astype(np.int64), np.floor(z).astype(np.int64)
    fx, fz = x - xi, z - zi
    fx, fz = fx ** 3 * (fx * (fx * 6 - 15) + 10), fz ** 3 * (fz * (fz * 6 - 15) + 10)
    def h(a, b):
        v = (a * 374761393 + b * 668265263 + seed * 2147483647) & 0xffffffff
        v = ((v ^ (v >> 13)) * 1274126177) & 0xffffffff
        return ((v ^ (v >> 16)) & 0xffff) / 32767.5 - 1
    return (h(xi, zi) * (1 - fx) + h(xi + 1, zi) * fx) * (1 - fz) + (h(xi, zi + 1) * (1 - fx) + h(xi + 1, zi + 1) * fx) * fz


def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


# ---------------------------------------------------------------- terrain function
def natural(x, z, dr):
    """DEM plus rocky detail on steep ground. dr = rough distance to the road."""
    near, far = G["near"], G["far"]
    a, ok = near.sample(x, z)
    b, _ = far.sample(x, z)
    w = np.where(ok, 1 - ss(1500, 2100, dr), 0)
    h = a * w + b * (1 - w)
    e = 8.0
    if x.size and float(np.min(dr)) < 1500:
        gx = near.sample(x + e, z)[0] - near.sample(x - e, z)[0]
        gz = near.sample(x, z + e)[0] - near.sample(x, z - e)[0]
        slope = np.hypot(gx, gz) / (2 * e) * w
        r = 1 - np.abs(vnoise(x + h * 0.6, z, 23, 5)) * 2
        r = r * 1.5 + (1 - np.abs(vnoise(x, z + h * 0.8, 9, 6)) * 2) * 0.7
        h = h + r * ss(0.45, 1.0, slope) * ss(0.5, 6, h) + vnoise(x, z, 31, 7) * 0.35 * ss(2, 8, h)
    if G["sea"]:
        # The DEM is flat zero offshore. Slope the sea bed away from the land so surf stays near the shore.
        w = np.flatnonzero(h < 1.2)
        if len(w):
            land = np.zeros(len(w))
            total = 0.0
            for rad, k in ((10, 1.0), (22, 1.0), (42, 1.2), (75, 1.4)):
                for q in range(8):
                    t = q * math.pi / 4 + rad
                    v, ok = near.sample(x[w] + math.cos(t) * rad, z[w] + math.sin(t) * rad)
                    v = np.where(ok, v, far.sample(x[w], z[w])[0]) if not ok.all() else v
                    land += ss(0.3, 1.5, v) * k
                    total += k
            bed = -0.45 - 13.0 * ss(0.42, 0.02, land / total) + vnoise(x[w], z[w], 26, 8) * 0.5
            bed = np.minimum(bed, np.minimum(h[w], 0) * 0.5 - 0.3)
            h[w] = bed + (h[w] - bed) * ss(0.0, 1.2, h[w])
        h = np.maximum(h, -14.0)
    return h


def road_near(x, z, reach):
    """Indices of road stations near a block of points, or None."""
    sx, sz = G["P"][:, 0], G["P"][:, 1]
    return np.nonzero((sx > x.min() - reach) & (sx < x.max() + reach) & (sz > z.min() - reach) & (sz < z.max() + reach))[0]


def ground(x, z, level):
    """Final terrain height, plus veg wetness 0..1, gravel 0..1 and the road distance."""
    P, Y, T, bank = G["P"], G["Y"], G["T"], G["bank"]
    shape = x.shape
    x, z = x.ravel(), z.ravel()
    C = G["coarse"]
    dr = np.full(x.shape, 1e9)
    near = C[(C[:, 0] > x.min() - 2300) & (C[:, 0] < x.max() + 2300) & (C[:, 1] > z.min() - 2300) & (C[:, 1] < z.max() + 2300)]
    for k in range(0, len(near), 64):
        c = near[k:k + 64]
        dr = np.minimum(dr, np.sqrt(((x[:, None] - c[None, :, 0]) ** 2 + (z[:, None] - c[None, :, 1]) ** 2).min(1)))
    h = natural(x, z, dr)
    gravel = np.zeros(x.shape)
    d = np.full(x.shape, 1e3)
    for lift in G["pads"]:              # flat turning circles at both ends
        q = np.hypot(x - lift[0], z - lift[1])
        if q.min() < lift[3] + 60:
            f = np.maximum(q - lift[3] - 4, 0)
            env = f * 0.5 + f * f * 0.02
            h = np.clip(h, lift[2] - 0.2 - env, lift[2] - 0.2 + env)
            d = np.minimum(d, q - lift[3])
            gravel = np.maximum(gravel, 1 - ss(lift[3] + 2, lift[3] + 6, q))
    ids = road_near(x, z, 75)
    if len(ids):
        best = np.full(x.shape, 1e18)
        idx = np.zeros(x.shape, int)
        for k in range(0, len(ids), 48):
            j = ids[k:k + 48]
            q = (x[:, None] - P[None, j, 0]) ** 2 + (z[:, None] - P[None, j, 1]) ** 2
            m = q.argmin(1)
            v = q[np.arange(len(x)), m]
            up = v < best
            best[up], idx[up] = v[up], j[m[up]]
        ax, az = x - P[idx, 0], z - P[idx, 1]
        along = np.clip(ax * T[idx, 0] + az * T[idx, 1], -STEP, STEP)
        u = -ax * T[idx, 1] + az * T[idx, 0]
        dist = np.sqrt(best)
        side = np.where(u > 0, G["shR"][idx], G["shL"][idx])
        half = G["half"] + side
        hr = Y[idx] + G["grade"][idx] * along - np.clip(u, -half, half) * bank[idx] - 0.22
        off = np.maximum(np.hypot(np.maximum(np.abs(u) - half - 1.0, 0), np.sqrt(np.maximum(best - u * u - along * along, 0))), 0)
        br = G["bridge"][idx] > 0
        rough = 1 + 0.45 * vnoise(x, z, 14, 11) + 0.25 * vnoise(x, z, 5, 12)
        # Coarse grids get a wider bench, so the cut does not zigzag from vertex to vertex.
        wide = np.maximum(off - (CELL0 * 2 ** level * 0.6 if level > 0 else 0), 0)
        hi = hr + (1.5 * wide + 0.035 * wide * wide) * rough
        lo = hr - (0.75 * off + 0.03 * off * off) * (1 + 0.25 * vnoise(x, z, 17, 13))
        near = (dist < 70) & ~br
        h = np.where(near, np.clip(h, lo, hi), h)
        # Under a bridge the gorge stays natural but never reaches the deck.
        cap = Y[idx] - 2.6 + np.maximum(np.abs(u) - G["half"] - 2, 0) * 1.4
        h = np.where(br & (dist < 40), np.minimum(h, cap), h)
        d = np.minimum(d, np.where(br, np.maximum(np.abs(u) - G["half"], 0), np.maximum(np.abs(u) - half, np.where(np.abs(along) >= STEP, dist - half, -9))))
        gravel = np.maximum(gravel, np.where(near, 1 - ss(0.3, 3.0, off), 0))
    # Keep every triangle that touches the road under the road plane, at every level of detail.
    cell = CELL0 * 2 ** level
    ids = road_near(x, z, cell + 12)
    if len(ids):
        # Work on the block's own grid so it costs one small loop per road sample.
        x0, z0 = x.min(), z.min()
        w = shape[1]
        H = h.reshape(shape)
        for frac in (-1, -0.5, 0, 0.5, 1):
            half = G["half"] + np.where(frac > 0, G["shR"][ids], G["shL"][ids]) + 0.3
            px = P[ids, 0] - T[ids, 1] * half * frac
            pz = P[ids, 1] + T[ids, 0] * half * frac
            py = Y[ids] - half * frac * bank[ids]
            m = MARGIN[level] + np.where(G["bridge"][ids] > 0, 1.6, 0)
            i0, j0 = np.floor((px - x0) / cell).astype(int), np.floor((pz - z0) / cell).astype(int)
            for di in (0, 1):
                for dj in (0, 1):
                    i, j = i0 + di, j0 + dj
                    ok = (i >= 0) & (i < w) & (j >= 0) & (j < shape[0])
                    i, j, q = i[ok], j[ok], ids[ok]
                    ex, ez = x0 + i * cell - px[ok], z0 + j * cell - pz[ok]
                    al = ex * T[q, 0] + ez * T[q, 1]
                    ac = -ex * T[q, 1] + ez * T[q, 0]
                    np.minimum.at(H, (j, i), py[ok] + al * G["grade"][q] - ac * bank[q] - m[ok])
        for cx, cz, cy, rad in G["pads"]:
            q = np.hypot(x - cx, z - cz).reshape(shape)
            H[q < rad + cell * 1.5] = np.minimum(H[q < rad + cell * 1.5], cy - MARGIN[level])
        h = H.ravel()
    wet = wetness_of(x, z, h, level)
    return h.reshape(shape), wet.reshape(shape), gravel.reshape(shape), d.reshape(shape), dr.reshape(shape)


def wetness_of(x, z, h, level):
    """How lush it is: valley floors and shaded slopes high, exposed ridges low."""
    far = G["far"]
    e = 160.0
    ring = [far.sample(x + e * a, z + e * b)[0] for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1))]
    mean = sum(ring) / 4
    here = far.sample(x, z)[0]
    hollow = (mean - here) / 45.0
    north = (ring[2] - ring[3]) / (2 * e)            # rises to the south: faces north
    n = vnoise(x, z, 420, 21) * 0.16 + vnoise(x, z, 110, 22) * 0.16 + vnoise(x, z, 38, 23) * 0.08
    return np.clip(G.get("lush", 0.38) + hollow * 0.5 + north * 0.35 + n - ss(5, 0, h) * 0.6, 0, 1)


# ---------------------------------------------------------------- tiles
def make_tile(key):
    level, ix, iz = key
    cell = CELL0 * 2 ** level
    size = cell * N
    g = np.arange(-1, N + 2) * cell
    x, z = np.meshgrid(ix * size + g, iz * size + g)
    h, wet, gravel, d, dr = ground(x, z, level)
    if G["sea"] and h.max() < -3.5:
        return key, None
    q = np.round(h / QUANT[level]).astype(np.int64)
    base = int(q.min())
    q -= base
    if q.max() > 65535:
        raise SystemExit("tile relief overflow")
    r = q.copy()                                    # residual against left + up - upleft
    r[:, 1:] -= q[:, :-1]
    r[1:, :] -= q[:-1, :]
    r[1:, 1:] += q[:-1, :-1]
    r = (r & 0xffff).astype(np.uint16)
    body = (r & 255).astype(np.uint8).tobytes() + (r >> 8).astype(np.uint8).tobytes()
    a = np.clip(wet[1:-1, 1:-1] * 15 + 0.5, 0, 15).astype(np.uint8) << 4
    b = np.clip(gravel[1:-1, 1:-1] * 15 + 0.5, 0, 15).astype(np.uint8)
    # Metres to the pavement edge, 0..255 at 0.25 m, for grass placement; finest level only.
    c = np.clip(d[1:-1, 1:-1] * 4, 0, 255).astype(np.uint8).tobytes() if level == 0 else b""
    return key, (base, float(h.min()), float(h.max()), zlib.compress(body + (a | b).tobytes() + c, 9))


def make_trees(key):
    ix, iz = key
    rng = np.random.default_rng((ix * 73856093 ^ iz * 19349663) & 0x7fffffff)
    out = []
    for k, (name, sp) in enumerate(G["species"].items()):
        n = rng.poisson(sp["per_ha"] * (TREE_TILE / 100) ** 2)
        x = (ix + rng.random(n)) * TREE_TILE
        z = (iz + rng.random(n)) * TREE_TILE
        roll = rng.random(n)
        size, rot = rng.random(n), rng.random(n)
        if n == 0:
            continue
        # On the finest grid's own triangles, so nothing floats.
        i, j = np.floor(x / 4), np.floor(z / 4)
        fx, fz = x / 4 - i, z / 4 - j
        i0, j0 = int(ix * TREE_TILE / 4), int(iz * TREE_TILE / 4)
        grid = G["treegrid"]
        if grid is None or grid[0] != key:
            gx, gz = np.meshgrid(np.arange(0, 66) * 4.0 + ix * TREE_TILE, np.arange(0, 66) * 4.0 + iz * TREE_TILE)
            G["treegrid"] = grid = (key, ground(gx, gz, 1))
        H, W, _, D, DR = grid[1]
        ii, jj = (i - i0).astype(int), (j - j0).astype(int)
        lerp = lambda A: (A[jj, ii] * (1 - fx) + A[jj, ii + 1] * fx) * (1 - fz) + (A[jj + 1, ii] * (1 - fx) + A[jj + 1, ii + 1] * fx) * fz
        h, w = lerp(H), lerp(W)
        lowest = np.minimum(np.minimum(H[jj, ii], H[jj, ii + 1]), np.minimum(H[jj + 1, ii], H[jj + 1, ii + 1]))
        slope = np.hypot(H[jj, ii + 1] - H[jj, ii], H[jj + 1, ii] - H[jj, ii]) / 4
        dmin = np.minimum(np.minimum(D[jj, ii], D[jj, ii + 1]), np.minimum(D[jj + 1, ii], D[jj + 1, ii + 1]))
        lo, hi = sp["wet"]
        p = ss(lo, hi, w) if hi > lo else np.ones(n)
        p = p * ((slope >= sp["slope"][0]) & (slope <= sp["slope"][1])) * ((h > sp["elev"][0]) & (h < sp["elev"][1]))
        clear = {"conifer": 4.5, "cypress": 6.0, "broadleaf": 6.0, "shrub": 1.8, "rock": 2.5}.get(name, 3.0)
        p = p * (dmin > clear)
        if "coast" in sp:
            e = sp["coast"]
            sea = np.minimum.reduce([G["far"].sample(x + a * e, z + b * e)[0] for a, b in ((-1, 0), (-.5, 0), (0, 1), (0, -1), (-.7, .7), (-.7, -.7))])
            p = p * (sea < 1.0) * (0.3 + 0.7 * (vnoise(x, z, 130, 31) > 0.1))
        # Thin small stuff away from the road, where nobody can see it.
        far = lerp(np.minimum(DR, 3000))
        if name in ("shrub", "rock"):
            p = p * (1 - 0.85 * ss(200, 700, far))
        ok = roll < p
        y = (lowest if name != "rock" else h) - 0.1
        y0 = np.clip(np.round((y + 20) * 20), 0, 65535)
        rec = np.zeros(ok.sum(), dtype=[("x", "<u2"), ("z", "<u2"), ("y", "<u2"), ("k", "u1"), ("s", "u1"), ("r", "u1"), ("w", "u1")])
        rec["x"] = (x[ok] - ix * TREE_TILE) / TREE_TILE * 65535
        rec["z"] = (z[ok] - iz * TREE_TILE) / TREE_TILE * 65535
        rec["y"], rec["k"], rec["s"], rec["r"], rec["w"] = y0[ok], k, size[ok] * 255, rot[ok] * 255, w[ok] * 255
        out.append(rec)
    G["treegrid"] = None
    n = sum(map(len, out))
    return key, (n, b"".join(r.tobytes() for r in out))


def tile_keys(level):
    """All tiles near the road, closed so that a split parent always has four children."""
    P = G["P"][::8]
    size = CELL0 * 2 ** level * N
    r = KEEP[level]
    keys = set()
    m = int(r // size) + 1
    ci, cj = np.floor(P[:, 0] / size).astype(int), np.floor(P[:, 1] / size).astype(int)
    for di in range(-m, m + 1):
        for dj in range(-m, m + 1):
            i, j = ci + di, cj + dj
            dx = np.maximum(np.maximum(i * size - P[:, 0], P[:, 0] - (i + 1) * size), 0)
            dz = np.maximum(np.maximum(j * size - P[:, 1], P[:, 1] - (j + 1) * size), 0)
            ok = np.hypot(dx, dz) < r
            keys |= set(zip(i[ok].tolist(), j[ok].tolist()))
    return keys


# ---------------------------------------------------------------- main
def runs(mask):
    e = np.flatnonzero(np.diff(np.concatenate([[0], mask.astype(int), [0]])))
    return list(zip(e[::2].tolist(), (e[1::2] - 1).tolist()))


def fill_runs(mask, gap, least):
    """Close gaps shorter than gap and drop runs shorter than least."""
    m = mask.copy()
    for a, b in runs(~m):
        if b - a + 1 < gap and a > 0 and b < len(m) - 1:
            m[a:b + 1] = True
    for a, b in runs(m):
        if b - a + 1 < least:
            m[a:b + 1] = False
    return m


def main():
    t0 = time.time()
    name = sys.argv[1]
    cfg = json.load(open(os.path.join(HERE, "routes", name + ".json")))
    out = os.path.join(OUT, name)
    os.makedirs(out, exist_ok=True)
    os.makedirs(ELEV, exist_ok=True)
    proj = Proj(cfg["origin"])
    ll, names = join_ways(cfg)
    raw = np.stack(proj.fwd(ll[:, 0], ll[:, 1]), 1)
    print("joined %d points, %.1f km" % (len(raw), np.hypot(*np.diff(raw, axis=0).T).sum() / 1000))

    # Plan: light smoothing that penalises change of curvature, so real bends survive.
    p1, s_raw = resample(raw, STEP)
    p = smooth(p1, np.ones(len(p1)), cfg.get("plan_stiffness", 60.0), 3)
    dev = np.hypot(*(p - p1).T)
    p, _ = resample(p, STEP)
    n = len(p)
    T = np.gradient(p, axis=0)
    T /= np.hypot(T[:, 0], T[:, 1])[:, None]
    head = np.unwrap(np.arctan2(T[:, 1], T[:, 0]))
    curv = gauss(np.gradient(head) / STEP, 3)        # + turns right
    print("plan: %d stations, %.2f km, moved avg %.2f max %.2f m, tightest radius %.0f m, under 40 m: %d" %
          (n, (n - 1) * STEP / 1000, dev.mean(), dev.max(), 1 / np.abs(curv).max(), (np.abs(curv) > 1 / 40).sum()))

    # Bridges, as station ranges. The smoothed line is a little shorter, so map by nearest point.
    bridge = np.zeros(n, int)
    bridges = []
    k = 0
    at = lambda q, lo=0, hi=None: lo + int(((p[lo:hi] - q) ** 2).sum(1).argmin())
    while k < len(names):
        if names[k] is None:
            k += 1
            continue
        j = k
        while j + 1 < len(names) and names[j + 1] is not None:
            j += 1
        guess = int(s_raw[k] / STEP * n / len(p1))
        a = at(raw[k], max(guess - 80, 0), guess + 80)
        b = at(raw[j + 1], max(a - 5, 0), a + int((s_raw[j + 1] - s_raw[k]) / STEP) + 40)
        if (b - a) * STEP > 18 and a > 30 and b < n - 30:
            bridges.append({"a": a, "b": b, "name": next((q for q in names[k:j + 1] if q), "")})
            bridge[a:b + 1] = len(bridges)
        k = j + 1

    near = Dem(proj, cfg["zoom_near"], p[::60, 0], p[::60, 1], 2300)
    far = Dem(proj, cfg["zoom_far"], p[::200, 0], p[::200, 1], 13000)

    # Profile: DEM along the line, ignoring gorges under bridges and outliers from cliff misalignment.
    z = near.sample(p[:, 0], p[:, 1])[0].astype(float)
    if cfg.get("sea"):
        z = np.maximum(z, cfg.get("min_height", 4.0))
    w = np.ones(n)
    for b in bridges:
        w[max(b["a"] - 6, 0):b["b"] + 7] = 0
    lam = np.full(n, cfg.get("profile_stiffness", 3e4))
    y = smooth(z, w + 1e-9, lam[0], 2)[:, 0]
    for it in range(6):
        res = np.abs(z - y)
        y = smooth(z, w / (1 + (res / 1.5) ** 2) + 1e-9, lam[0], 2)[:, 0]
    # Limit grade by shaving peaks and filling dips until it holds.
    for it in range(12):
        g = np.gradient(y, STEP)
        lim = cfg["max_grade"]
        if np.abs(g).max() <= lim * 1.02:
            break
        g = np.clip(g, -lim * 0.97, lim * 0.97)
        q = np.concatenate([[0], np.cumsum((g[1:] + g[:-1]) / 2 * STEP)])
        q += y[0]
        drift = gauss(y - q, 150)
        y = gauss(q + drift, 8)
    # Level ends for the turning circles.
    k = 40
    for s in (slice(None), slice(None, None, -1)):
        v = y[s].copy()
        t = ss(0, 1, np.arange(k) / k)
        v[:k] = v[k] + (v[:k] - v[k]) * t * 0.6 + (1 - t) * 0
        flat = v[:12].mean()
        v[:12] = flat
        v[:k + 20] = np.concatenate([[flat] * 6, gauss(v[:k + 20], 7)[6:]])
        y[s] = v
    y = gauss(y, 4)
    grade = np.gradient(y, STEP)
    print("profile: %.0f..%.0f m, steepest %.1f%%, grade change max %.2f%% per station, off DEM p95 %.1f m" %
          (y.min(), y.max(), np.abs(grade).max() * 100, np.abs(np.diff(grade)).max() * 100, np.percentile(np.abs(z - y)[w > 0], 95)))

    v = cfg["bank_speed"]
    bank = np.clip(curv * v * v / 9.81 * 0.35, -0.07, 0.07)
    ends = ss(0, 40, np.minimum(np.arange(n), np.arange(n)[::-1]) - 8.0)
    bank = gauss(bank * ends * np.where(bridge > 0, 0.35, 1), 10)
    bank *= ends

    half = cfg["lane_width"] + cfg["edge"]
    G.update(P=p, Y=y, T=T, bank=bank, grade=grade, curv=curv, bridge=bridge, near=near, far=far, sea=cfg.get("sea", False),
             half=half, coarse=p[::12], species=cfg["species"], lush=cfg.get("lushness", 0.38), treegrid=None)
    base = cfg["shoulder"]
    G["shL"], G["shR"] = np.full(n, base), np.full(n, base)
    pad_r = 23.0
    pads = []
    for i, sgn in ((0, -1), (n - 1, 1)):
        c = p[i] + T[i] * sgn * math.sqrt(pad_r ** 2 - half ** 2)
        pads.append((float(c[0]), float(c[1]), float(y[i]), pad_r))
    G["pads"] = pads

    # Pull-outs: a gravel bench on the side with the drop, at chosen signs and wherever it is easy.
    idx_of = lambda q: at(np.array(proj.fwd(*q), float))
    def lateral(i, u):
        return p[i, 0] - T[i, 1] * u, p[i, 1] + T[i, 0] * u
    ii = np.arange(n)
    drop = {}
    for side in (-1, 1):
        x, zz = lateral(ii, side * (half + 14))
        drop[side] = y - near.sample(x, zz)[0]
    def add_pull(i, side, length, width):
        prof = ss(0, 1, 1 - np.clip((np.abs(ii - i) * STEP - length / 2) / 18, 0, 1))
        if (bridge[max(i - 30, 0):i + 31] > 0).any():
            prof = prof * (1 - ss(0, 1, gauss((bridge > 0).astype(float), 5) * 4))
        a = G["shL"] if side < 0 else G["shR"]
        a[:] = np.maximum(a, base + (width - base) * prof)
    pull = []
    signs = []
    for s in cfg.get("signs", []):
        i = idx_of(s["at"])
        side = 1 if drop[1][i] > drop[-1][i] else -1
        if s.get("pullout"):
            add_pull(i, side, s["pullout"], 8.5)
            pull.append(i)
        signs.append(dict(s, i=i, side=side, pull=bool(s.get("pullout"))))
    i = 300
    while i < n - 300:
        w0 = slice(i - 14, i + 15)
        if (bridge[i - 40:i + 41] == 0).all() and np.abs(curv[w0]).max() < 1 / 220 and all(abs(i - q) > 350 for q in pull):
            side = 1 if drop[1][i] > drop[-1][i] else -1
            if -2 < drop[side][w0].mean() < 6:
                add_pull(i, side, 36, 6.5)
                pull.append(i)
                i += 500
                continue
        i += 20
    print("pull-outs: %d" % len(pull))

    # Guard rails where the ground drops away, from the finished terrain.
    guard = {}
    for side in (-1, 1):
        sh = G["shR"] if side > 0 else G["shL"]
        worst = np.zeros(n)
        for u in (5.0, 9.0):
            x, zz = lateral(ii, side * (half + sh + u))
            worst = np.maximum(worst, (y - natural(x, zz, np.zeros(n))) / u)
        m = worst > 0.62
        m = np.convolve(m, np.ones(9), "same") > 0
        m &= bridge == 0
        m = fill_runs(m, 14, 16) & (bridge == 0)
        m[:14] = m[-14:] = False
        guard[side] = m
    print("guard rail: %.1f km left, %.1f km right" % (guard[-1].sum() * STEP / 1000, guard[1].sum() * STEP / 1000))

    # Bridge details.
    for k, b in enumerate(bridges):
        for o in cfg.get("bridges", []):
            i = idx_of(o["at"])
            if b["a"] - 25 <= i <= b["b"] + 25:
                b.update({q: r for q, r in o.items() if q != "at"})
        r = np.arange(b["a"], b["b"] + 1)
        b.setdefault("style", "piers")
        g = np.minimum.reduce([near.sample(p[r, 0] - T[r, 1] * u, p[r, 1] + T[r, 0] * u)[0] for u in (-8, 0, 8)])
        b["ground"] = [round(float(v), 1) for v in np.minimum(g, y[r] - 2.6)]
        L = (b["b"] - b["a"]) * STEP
        depth = float((y[r] - g).max())
        if b["style"] == "arch":
            m = min(int(b["arch_span"] / STEP / 2), (len(r) - 8) // 2)
            c = np.arange(m + 2, len(r) - m - 2)
            score = np.abs(g[c - m] - g[c + m]) + 0.6 * (g[c - m] + g[c + m]) - g[c] * 0.2
            b["arch_mid"] = int(c[score.argmin()]) if len(c) else len(r) // 2
            b["arch_span"] = 2 * m * STEP
        print("  bridge %-26s %6.2f km  %4.0f m long  %3.0f m deep  %s" % (b["name"] or "-", b["a"] * STEP / 1000, L, depth, b["style"]))

    # Files.
    rec = np.zeros((n, 3), "<i4")
    rec[:, 0], rec[:, 1], rec[:, 2] = np.round(p[:, 0] * 1000), np.round(y * 1000), np.round(p[:, 1] * 1000)
    flags = guard[-1] * 1 + guard[1] * 2 + (bridge > 0) * 4
    with open(os.path.join(out, "route.bin"), "wb") as f:
        f.write(struct.pack("<ii", 1, n) + rec.tobytes())
        f.write(np.round(bank * 1e4).astype("<i4").tobytes())
        f.write(np.round(curv * 1e6).astype("<i4").tobytes())
        for a in (G["shL"] * 10, G["shR"] * 10, flags):
            f.write(np.round(a).astype("u1").tobytes())
    meta = {k: cfg[k] for k in ("id", "title", "biome", "spawn")}
    meta.update(sea=cfg.get("sea", False), step=STEP, half=half, lane=cfg["lane_width"], stations=n, cell=CELL0, cells=N,
                quant=QUANT, tree_tile=TREE_TILE, species=list(cfg["species"]), signs=signs,
                bridges=[{q: r for q, r in b.items()} for b in bridges],
                pads=[{"x": a, "z": b, "y": c, "r": d} for a, b, c, d in pads], pullouts=pull,
                places={q: idx_of(r) for q, r in cfg["places"].items()},
                attribution="Road data (c) OpenStreetMap contributors, ODbL 1.0. Elevation: Mapzen/Tilezen terrain tiles on AWS (USGS 3DEP, SRTM, GMTED2010, ETOPO1).")
    json.dump(meta, open(os.path.join(out, "route.json"), "w"))
    if "--plan-only" in sys.argv:
        return
    keys = []
    want = [tile_keys(l) for l in range(LEVELS)]
    for l in range(LEVELS - 1):                      # parents of everything, then whole sibling groups
        up = {(i >> 1, j >> 1) for i, j in want[l]}
        want[l + 1] |= up
        want[l] = {(2 * i + a, 2 * j + b) for i, j in up for a in (0, 1) for b in (0, 1)}
    for l in range(LEVELS):
        keys += [(l, i, j) for i, j in sorted(want[l])]
    print("terrain: %s tiles per level" % [len(q) for q in want])
    P8 = p[::8]
    tk = set()
    for i, j in {(int(a), int(b)) for a, b in np.floor(P8 / TREE_TILE)}:
        for a in range(-6, 7):
            for b in range(-6, 7):
                if a * a + b * b <= 38:
                    tk.add((i + a, j + b))
    with get_context("fork").Pool(7) as pool:
        idx, off = [], 0
        with open(os.path.join(out, "tiles.bin"), "wb") as f:
            for (l, i, j), t in pool.imap(make_tile, keys, 16):
                if t is None:
                    idx.append((l, i, j, 0, 0, 0, 0, 0))
                    continue
                f.write(t[3])
                idx.append((l, i, j, off, len(t[3]), t[0], int(t[1] * 10), int(t[2] * 10) + 1))
                off += len(t[3])
        np.array(idx, "<i4").tofile(os.path.join(out, "tiles.idx"))
        print("  tiles.bin %.1f MB, %.0f s" % (off / 1e6, time.time() - t0))
        idx, off, total = [], 0, 0
        with open(os.path.join(out, "trees.bin"), "wb") as f:
            for (i, j), (c, data) in pool.imap(make_trees, sorted(tk), 16):
                if c:
                    f.write(data)
                    idx.append((i, j, off, c))
                    off += len(data)
                    total += c
        np.array(idx, "<i4").tofile(os.path.join(out, "trees.idx"))
        print("  %d plants and rocks, %.1f MB" % (total, off / 1e6))
    print("done in %.0f s" % (time.time() - t0))


if __name__ == "__main__":
    main()
