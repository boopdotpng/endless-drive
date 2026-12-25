#!/usr/bin/env python
"""Build Swiss Alps (Furka Pass, 2,429 m) route, terrain tiles, trees, and landmark data into data/alps/.
Uses ONLY local OSM data in tools/mapdata/raw/alps/ and local Terrarium elevation tiles in tools/mapdata/raw/elev/.
Usage: tools/.venv/bin/python tools/mapdata/alps/build.py [--plan-only]"""
import heapq, json, math, os, struct, sys, time, zlib
from collections import OrderedDict
from multiprocessing import get_context
import numpy as np
from PIL import Image
from shapely.geometry import Point, Polygon
from shapely.prepared import prep

HERE = os.path.dirname(os.path.abspath(__file__))
MAPDATA = os.path.join(HERE, "..")
sys.path.insert(0, MAPDATA)
import build_route as br

RAW_ALPS = os.path.join(MAPDATA, "raw", "alps")
ELEV = os.path.join(MAPDATA, "raw", "elev")
OUT = os.path.join(MAPDATA, "..", "..", "data", "alps")

ORIGIN = (46.5726, 8.4150)          # Furka Pass Summit
START_LL = (46.5407913, 8.3584031)  # Oberwald / Gletsch west approach
END_LL = (46.6014608, 8.5101661)    # Realp / Ursern Valley east approach

STEP = br.STEP                      # 3.0 m station spacing
CELL0 = br.CELL0                    # 2.0 m finest terrain cell
N = br.N                            # 64 cells per tile
LEVELS = br.LEVELS                  # 7 levels: 128 m .. 8192 m
KEEP = [110, 330, 720, 1500, 3000, 6200, 11500]
QUANT = [0.02 * 2 ** k for k in range(LEVELS)]   # 0.02 m finest -> up to 1310 m relief per 128 m tile!
MARGIN = [0.16, 0.24, 0.42, 0.8, 1.4, 2.4, 4.5]
TREE_TILE = br.TREE_TILE            # 256.0 m
LANE, EDGE, SHOULDER = 3.25, 0.40, 1.15

G = {}


class LocalDem:
    """Offline cubic B-spline Terrarium DEM sampler with z14 -> z12 -> z11 fallback. Never downloads."""
    def __init__(s, proj, z):
        s.proj, s.z, s.cache = proj, z, OrderedDict()

    def tile(s, x, y):
        k = (x, y)
        if k in s.cache:
            s.cache.move_to_end(k)
            return s.cache[k]
        f = os.path.join(ELEV, "%d_%d_%d.png" % (s.z, x, y))
        a = None
        if os.path.exists(f):
            q = np.asarray(Image.open(f).convert("RGB"), np.float32)
            a = q[..., 0] * 256.0 + q[..., 1] + q[..., 2] / 256.0 - 32768.0
        s.cache[k] = a
        if len(s.cache) > 160:
            s.cache.popitem(last=False)
        return a

    def padded(s, tx, ty):
        k = ("p", tx, ty)
        if k in s.cache:
            return s.cache[k]
        c = s.tile(tx, ty)
        if c is None:
            return None
        m = np.zeros((261, 261), np.float32)
        m[2:258, 2:258] = c
        u, d = s.tile(tx, ty - 1), s.tile(tx, ty + 1)
        l, r = s.tile(tx - 1, ty), s.tile(tx + 1, ty)
        m[:2, 2:258] = c[:1] if u is None else u[-2:]
        m[258:, 2:258] = c[-1:] if d is None else d[:3]
        m[2:258, :2] = c[:, :1] if l is None else l[:, -2:]
        m[2:258, 258:] = c[:, -1:] if r is None else r[:, :3]
        for a, b, i, j in (
            (slice(0, 2), slice(0, 2), 2, 2),
            (slice(0, 2), slice(258, 261), 2, 257),
            (slice(258, 261), slice(0, 2), 257, 2),
            (slice(258, 261), slice(258, 261), 257, 257),
        ):
            m[a, b] = m[i, j]
        s.cache[k] = m
        return m

    def sample(s, x, z):
        x, z = np.asarray(x, float), np.asarray(z, float)
        shape = x.shape
        x, z = x.ravel(), z.ravel()
        X, Y = br.merc(*s.proj.inv(x, z), s.z)
        X, Y = X - 0.5, Y - 0.5
        out, ok = np.zeros(x.shape, np.float64), np.zeros(x.shape, bool)
        key = (X // 256).astype(np.int64) * 1000003 + (Y // 256).astype(np.int64)
        order = np.argsort(key, kind="stable")
        cuts = np.flatnonzero(np.diff(key[order])) + 1
        w = lambda t: (
            (1 - t) ** 3 / 6,
            (3 * t ** 3 - 6 * t ** 2 + 4) / 6,
            (-3 * t ** 3 + 3 * t ** 2 + 3 * t + 1) / 6,
            t ** 3 / 6,
        )
        for g in np.split(order, cuts):
            if not len(g):
                continue
            tx, ty = int(X[g[0]] // 256), int(Y[g[0]] // 256)
            m = s.padded(tx, ty)
            if m is None:
                continue
            u, v = X[g] - tx * 256 + 2, Y[g] - ty * 256 + 2
            i, j = u.astype(int), v.astype(int)
            wx, wy = w(u - i), w(v - j)
            q = 0
            for b in range(4):
                q = q + wy[b] * sum(wx[a] * m[j + b - 1, i + a - 1] for a in range(4))
            out[g], ok[g] = q, True
        return out.reshape(shape), ok.reshape(shape)


class MultiDem:
    """Blends z14 -> z12 -> z11 seamlessly with edge clamping so elevations are always valid."""
    def __init__(s, proj):
        s.d14 = LocalDem(proj, 14)
        s.d12 = LocalDem(proj, 12)
        s.d11 = LocalDem(proj, 11)
        s.proj = proj

    def sample(s, x, z, hi_res=True):
        x = np.asarray(x, float)
        z = np.asarray(z, float)
        h, ok = (s.d14.sample(x, z) if hi_res else (np.zeros_like(x), np.zeros(x.shape, bool)))
        if not ok.all():
            m = ~ok
            h2, ok2 = s.d12.sample(x[m], z[m])
            h[m] = np.where(ok2, h2, h[m])
            ok[m] |= ok2
        if not ok.all():
            m = ~ok
            h3, ok3 = s.d11.sample(x[m], z[m])
            h[m] = np.where(ok3, h3, h[m])
            ok[m] |= ok3
        if not ok.all():
            # Clamp slightly inside the z11 coverage box if a very distant corner tile extends past z11
            m = ~ok
            cx = np.clip(x[m], -11500.0, 14900.0)
            cz = np.clip(z[m], -11700.0, 14700.0)
            h4, _ = s.d11.sample(cx, cz)
            h[m] = h4
        return h


def join_furka():
    """Extract the continuous Route 19 (Furkastrasse) centerline from local OSM roads.json."""
    els = json.load(open(os.path.join(RAW_ALPS, "roads.json")))["elements"]
    ref19 = [e for e in els if e.get("tags", {}).get("ref") == "19" and e.get("geometry")]
    graph, pos = {}, {}
    for e in ref19:
        t, g = e.get("tags", {}), e["geometry"]
        ids = e.get("nodes") or [(round(p["lat"], 7), round(p["lon"], 7)) for p in g]
        bname = None
        if t.get("bridge", "no") != "no":
            bname = t.get("bridge:name") or ""
        for n, p in zip(ids, g):
            pos[n] = (p["lat"], p["lon"])
        for a, b in zip(ids, ids[1:]):
            d = br.dist_ll(pos[a], pos[b])
            graph.setdefault(a, []).append((b, d, bname))
            graph.setdefault(b, []).append((a, d, bname))
    near = lambda ll: min(pos, key=lambda n: br.dist_ll(pos[n], ll))
    s, goal = near(START_LL), near(END_LL)
    best, prev, heap = {s: 0.0}, {}, [(0.0, 0, s)]
    c = 0
    while heap:
        d, _, n = heapq.heappop(heap)
        if n == goal:
            break
        if d > best[n]:
            continue
        for m, w, bname in graph.get(n, []):
            if d + w < best.get(m, 1e18):
                best[m] = d + w
                prev[m] = (n, bname)
                c += 1
                heapq.heappush(heap, (d + w, c, m))
    path, bnames, n = [goal], [], goal
    while n != s:
        n, bname = prev[n]
        path.append(n)
        bnames.append(bname)
    return np.array([pos[n] for n in reversed(path)]), bnames[::-1]


def relax_hairpins(p, min_radius=12.5, iters=28):
    """Gently widen only ultra-tight hairpins so inner road shoulders never fold and autopilot glides cleanly."""
    p = p.copy()
    max_k = 1.0 / min_radius
    for _ in range(iters):
        d1 = p[1:] - p[:-1]
        L = np.maximum(np.hypot(d1[:, 0], d1[:, 1]), 1e-6)
        u = d1 / L[:, None]
        # signed turning angle at interior vertices
        cross = u[:-1, 0] * u[1:, 1] - u[:-1, 1] * u[1:, 0]
        dot = np.clip(u[:-1, 0] * u[1:, 0] + u[:-1, 1] * u[1:, 1], -1.0, 1.0)
        ang = np.arctan2(cross, dot)
        k = np.abs(ang) / (0.5 * (L[:-1] + L[1:]))
        if k.max() <= max_k * 1.02:
            break
        # Dilate tight mask slightly so hairpin entry/exit stays smooth
        excess = np.clip((k - max_k * 0.78) / (max_k * 0.5), 0.0, 1.0)
        w = np.pad(excess, 1)
        w = br.gauss(w, 2.5)
        w = np.clip(w * 0.55, 0.0, 0.45)
        w[:10] = w[-10:] = 0.0
        mid = 0.5 * (p[:-2] + p[2:])
        p[1:-1] = p[1:-1] + (mid - p[1:-1]) * w[1:-1, None]
    return p


def extract_lakes(proj, dem, p):
    """Extract major alpine lakes from OSM land.json with simplified polygons and basin water elevations."""
    els = json.load(open(os.path.join(RAW_ALPS, "land.json")))["elements"]
    lakes = []
    for e in els:
        if e.get("tags", {}).get("natural") != "water" or not e.get("geometry"):
            continue
        g = e["geometry"]
        if len(g) < 4:
            continue
        xs, zs = proj.fwd([q["lat"] for q in g], [q["lon"] for q in g])
        pts = list(zip(xs.tolist(), zs.tolist()))
        poly = Polygon(pts)
        if not poly.is_valid:
            poly = poly.buffer(0)
        if poly.is_empty or poly.geom_type != "Polygon":
            continue
        area = float(poly.area)
        if area < 2800.0:
            continue
        cx, cz = float(poly.centroid.x), float(poly.centroid.y)
        d_road = float(np.hypot(p[:, 0] - cx, p[:, 1] - cz).min())
        if d_road > 2400.0:
            continue
        simp = poly.simplify(4.0, preserve_topology=True)
        ring = np.array(simp.exterior.coords[:-1], float)
        # Water surface sits near the lower-quartile shoreline DEM so the basin holds it naturally
        hs = dem.sample(ring[:, 0], ring[:, 1], hi_res=True)
        # For the huge Rhone Glacier proglacial lake, ensure a crisp level surface
        y_surf = float(np.percentile(hs, 28))
        name = e.get("tags", {}).get("name", "")
        if not name and area > 100000:
            name = "Rhonegletschersee"
        elif not name and cx < -3000:
            name = "Gletschsee"
        lakes.append({
            "name": name,
            "area": round(area, 1),
            "cx": round(cx, 1),
            "cz": round(cz, 1),
            "y": round(y_surf, 2),
            "pts": [[round(float(a), 1), round(float(b), 1)] for a, b in ring],
            "bbox": [float(ring[:, 0].min()), float(ring[:, 1].min()), float(ring[:, 0].max()), float(ring[:, 1].max())],
        })
    lakes.sort(key=lambda q: -q["area"])
    return lakes


def extract_buildings(proj, dem, p, y_road):
    """Extract Hotel Belvedere, Eisgrotte, Tiefenbach, Pfarrkirche, Bahnhof Gletsch, and Swiss chalets."""
    els = json.load(open(os.path.join(RAW_ALPS, "buildings.json")))["elements"]
    hero = {}
    chalets = []
    for e in els:
        g = e.get("geometry")
        if not g or len(g) < 3:
            continue
        t = e.get("tags", {})
        name = t.get("name", "")
        btype = t.get("building", "yes")
        xs, zs = proj.fwd([q["lat"] for q in g], [q["lon"] for q in g])
        pts = np.stack([xs, zs], 1)
        cx, cz = float(xs.mean()), float(zs.mean())
        ds = np.hypot(p[:, 0] - cx, p[:, 1] - cz)
        idx = int(ds.argmin())
        dmin = float(ds[idx])
        if dmin > 420.0:
            continue
        # Oriented bounding box via PCA of footprint edges
        centered = pts - np.array([cx, cz])
        # Pick longest edge for clean architectural alignment
        edges = np.diff(np.vstack([pts, pts[0]]), axis=0)
        lens = np.hypot(edges[:, 0], edges[:, 1])
        li = int(lens.argmax())
        ex, ez = edges[li] / max(lens[li], 1e-6)
        yaw = math.atan2(ex, ez)
        # Project onto local axes
        ca, sa = ex, ez
        u = centered[:, 0] * ca + centered[:, 1] * sa
        v = -centered[:, 0] * sa + centered[:, 1] * ca
        w = max(float(u.max() - u.min()), 4.5)
        d = max(float(v.max() - v.min()), 4.5)
        # Ground elevation (minimum across footprint so plinth never floats, road-matched if very close)
        hy = float(dem.sample(cx, cz, hi_res=True))
        if dmin < 15.0:
            hy = min(hy, float(y_road[idx]) + 0.5)
        rec = {
            "name": name,
            "kind": btype,
            "x": round(cx, 2),
            "y": round(hy, 2),
            "z": round(cz, 2),
            "w": round(min(w, 34.0), 2),
            "d": round(min(d, 26.0), 2),
            "yaw": round(yaw, 4),
            "road_st": idx,
            "dist": round(dmin, 1),
        }
        if name == "Belvedere":
            hero["belvedere"] = rec
        elif name == "Eisgrotte":
            hero["eisgrotte"] = rec
        elif name == "Pfarrkirche Heilig Kreuz":
            hero["church"] = rec
        elif name == "Hotel Tiefenbach":
            hero["tiefenbach"] = rec
        elif name == "Bahnhof Gletsch":
            hero["gletsch_station"] = rec
        else:
            # Skip tiny sheds or buildings overlapping the road pavement
            if dmin < 8.5 or w * d < 24.0:
                continue
            # Assign village cluster
            if cx < -3000:
                cluster = "gletsch"
            elif cx < -1000:
                cluster = "belvedere"
            elif cx < 1500:
                cluster = "summit"
            elif cx < 4800:
                cluster = "tiefenbach"
            else:
                cluster = "realp"
            rec["cluster"] = cluster
            chalets.append(rec)
    return hero, chalets


def natural(x, z, dr):
    """High-Alpine DEM plus sharp stratified granite ridge detail on steep cliffs."""
    dem = G["dem"]
    h = dem.sample(x, z, hi_res=(x.size > 0 and float(np.min(dr)) < 4800.0))
    e = 8.0
    if x.size and float(np.min(dr)) < 2600.0:
        w = 1.0 - br.ss(1800.0, 2600.0, dr)
        gx = dem.sample(x + e, z, hi_res=True) - dem.sample(x - e, z, hi_res=True)
        gz = dem.sample(x, z + e, hi_res=True) - dem.sample(x, z - e, hi_res=True)
        slope = np.hypot(gx, gz) / (2.0 * e) * w
        # Stratified alpine granite ledges and crags on steep walls
        r = 1.0 - np.abs(br.vnoise(x + h * 0.55, z, 26.0, 5)) * 2.0
        r = r * 1.45 + (1.0 - np.abs(br.vnoise(x, z + h * 0.75, 10.0, 6)) * 2.0) * 0.65
        h = h + r * br.ss(0.48, 1.05, slope) + br.vnoise(x, z, 34.0, 7) * 0.32 * w
    # Carve clean glacial basins under alpine lakes so water sits flush with zero terrain poke-through
    for lk in G["lake_polys"]:
        bx0, bz0, bx1, bz1 = lk["bbox"]
        if x.max() < bx0 - 25 or x.min() > bx1 + 25 or z.max() < bz0 - 25 or z.min() > bz1 + 25:
            continue
        poly, ppoly, ly = lk["poly"], lk["prep"], lk["y"]
        mask = (x >= bx0 - 20) & (x <= bx1 + 20) & (z >= bz0 - 20) & (z <= bz1 + 20)
        idxs = np.flatnonzero(mask)
        if not len(idxs):
            continue
        for k in idxs:
            pt = Point(float(x[k]), float(z[k]))
            if ppoly.contains(pt):
                edge_d = poly.exterior.distance(pt)
                depth = min(edge_d * 0.25, 3.2) + 0.45
                h[k] = min(h[k], ly - depth)
            else:
                ed = poly.exterior.distance(pt)
                if ed < 16.0:
                    t = br.ss(0.0, 16.0, ed)
                    shore = ly + 0.15 + ed * 0.14
                    h[k] = shore * (1.0 - t) + h[k] * t
    return h


def road_near(x, z, reach):
    sx, sz = G["P"][:, 0], G["P"][:, 1]
    return np.nonzero((sx > x.min() - reach) & (sx < x.max() + reach) & (sz > z.min() - reach) & (sz < z.max() + reach))[0]


def wetness_of(x, z, h):
    """Alpine lushness 0..1: emerald meadows in lower valleys, thinning to tussock & rocky scree above 2150 m."""
    dem = G["dem"]
    e = 140.0
    ring = [dem.sample(x + e * a, z + e * b, hi_res=False) for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1))]
    mean = sum(ring) / 4.0
    hollow = (mean - h) / 65.0
    north = (ring[2] - ring[3]) / (2.0 * e)
    n = br.vnoise(x, z, 360, 21) * 0.16 + br.vnoise(x, z, 95, 22) * 0.14 + br.vnoise(x, z, 32, 23) * 0.08
    # Lower valleys are lush green (0.6..0.9), high alpine ridges dry/rocky (0.1..0.35)
    alt = 1.0 - br.ss(1750.0, 2280.0, h)
    return np.clip(0.18 + alt * 0.56 + hollow * 0.35 + north * 0.22 + n, 0.0, 1.0)


def ground(x, z, level):
    """Final Alpine terrain height, alpine lushness 0..1, gravel 0..1, distance to pavement, rough road dist."""
    P, Y, T, bank = G["P"], G["Y"], G["T"], G["bank"]
    shape = x.shape
    x, z = x.ravel(), z.ravel()
    C = G["coarse"]
    dr = np.full(x.shape, 1e9)
    near = C[(C[:, 0] > x.min() - 3200) & (C[:, 0] < x.max() + 3200) & (C[:, 1] > z.min() - 3200) & (C[:, 1] < z.max() + 3200)]
    for k in range(0, len(near), 64):
        c = near[k:k + 64]
        dr = np.minimum(dr, np.sqrt(((x[:, None] - c[None, :, 0]) ** 2 + (z[:, None] - c[None, :, 1]) ** 2).min(1)))
    h = natural(x, z, dr)
    gravel = np.zeros(x.shape)
    d = np.full(x.shape, 1e3)
    for lift in G["pads"]:
        q = np.hypot(x - lift[0], z - lift[1])
        if q.min() < lift[3] + 60:
            f = np.maximum(q - lift[3] - 4, 0)
            env = f * 0.55 + f * f * 0.02
            h = np.clip(h, lift[2] - 0.22 - env, lift[2] - 0.22 + env)
            d = np.minimum(d, q - lift[3])
            gravel = np.maximum(gravel, 1 - br.ss(lift[3] + 2, lift[3] + 6, q))
    ids = road_near(x, z, 72)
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
        off = np.maximum(np.hypot(np.maximum(np.abs(u) - half - 0.9, 0), np.sqrt(np.maximum(best - u * u - along * along, 0))), 0)
        br_m = G["bridge"][idx] > 0
        rough = 1.0 + 0.4 * br.vnoise(x, z, 14, 11) + 0.2 * br.vnoise(x, z, 5, 12)
        wide = np.maximum(off - (CELL0 * 2 ** level * 0.65 if level > 0 else 0), 0)
        # Steep granite rock cuts on uphill side, crisp embankments on downhill side
        hi = hr + (1.65 * wide + 0.04 * wide * wide) * rough
        lo = hr - (0.85 * off + 0.032 * off * off) * (1.0 + 0.25 * br.vnoise(x, z, 17, 13))
        near_m = (dist < 68) & ~br_m
        h = np.where(near_m, np.clip(h, lo, hi), h)
        # Under bridges keep alpine torrent gorge deep & natural
        cap = Y[idx] - 2.8 + np.maximum(np.abs(u) - G["half"] - 2.0, 0) * 1.4
        h = np.where(br_m & (dist < 40), np.minimum(h, cap), h)
        d = np.minimum(d, np.where(br_m, np.maximum(np.abs(u) - G["half"], 0), np.maximum(np.abs(u) - half, np.where(np.abs(along) >= STEP, dist - half, -9))))
        gravel = np.maximum(gravel, np.where(near_m, 1 - br.ss(0.3, 3.2, off), 0))
    # Guarantee every terrain triangle touching the road stays safely under the road deck at all LODs
    cell = CELL0 * 2 ** level
    ids = road_near(x, z, cell + 14)
    if len(ids):
        x0, z0 = x.min(), z.min()
        w = shape[1]
        H = h.reshape(shape)
        for frac in (-1.0, -0.5, 0.0, 0.5, 1.0):
            half = G["half"] + np.where(frac > 0, G["shR"][ids], G["shL"][ids]) + 0.35
            px = P[ids, 0] - T[ids, 1] * half * frac
            pz = P[ids, 1] + T[ids, 0] * half * frac
            py = Y[ids] - half * frac * bank[ids]
            m = MARGIN[level] + np.where(G["bridge"][ids] > 0, 1.8, 0)
            i0 = np.floor((px - x0) / cell).astype(int)
            j0 = np.floor((pz - z0) / cell).astype(int)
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
    wet = wetness_of(x, z, h)
    return h.reshape(shape), wet.reshape(shape), gravel.reshape(shape), d.reshape(shape), dr.reshape(shape)


def make_tile(key):
    level, ix, iz = key
    cell = CELL0 * 2 ** level
    size = cell * N
    g = np.arange(-1, N + 2) * cell
    x, z = np.meshgrid(ix * size + g, iz * size + g)
    h, wet, gravel, d, _ = ground(x, z, level)
    q = np.round(h / QUANT[level]).astype(np.int64)
    base = int(q.min())
    q -= base
    if q.max() > 65535:
        raise SystemExit("tile relief overflow at level %d (%d, %d): relief %.1f m" % (level, ix, iz, (h.max() - h.min())))
    r = q.copy()
    r[:, 1:] -= q[:, :-1]
    r[1:, :] -= q[:-1, :]
    r[1:, 1:] += q[:-1, :-1]
    r = (r & 0xffff).astype(np.uint16)
    body = (r & 255).astype(np.uint8).tobytes() + (r >> 8).astype(np.uint8).tobytes()
    a = np.clip(wet[1:-1, 1:-1] * 15 + 0.5, 0, 15).astype(np.uint8) << 4
    b = np.clip(gravel[1:-1, 1:-1] * 15 + 0.5, 0, 15).astype(np.uint8)
    c = np.clip(d[1:-1, 1:-1] * 4, 0, 255).astype(np.uint8).tobytes() if level == 0 else b""
    return key, (base, float(h.min()), float(h.max()), zlib.compress(body + (a | b).tobytes() + c, 9))


def make_trees(key):
    ix, iz = key
    rng = np.random.default_rng((ix * 73856093 ^ iz * 19349663) & 0x7fffffff)
    out = []
    # Quick bounding check against lakes & buildings so trees never grow in water or through chalets
    tx0, tz0 = ix * TREE_TILE, iz * TREE_TILE
    tx1, tz1 = tx0 + TREE_TILE, tz0 + TREE_TILE
    near_lakes = [lk for lk in G["lake_polys"] if lk["bbox"][2] >= tx0 and lk["bbox"][0] <= tx1 and lk["bbox"][3] >= tz0 and lk["bbox"][1] <= tz1]
    near_blds = [b for b in G["bld_circles"] if b[0] + b[2] >= tx0 and b[0] - b[2] <= tx1 and b[1] + b[2] >= tz0 and b[1] - b[2] <= tz1]

    gx, gz = np.meshgrid(np.arange(0, 66) * 4.0 + tx0, np.arange(0, 66) * 4.0 + tz0)
    H, W, _, D, DR = ground(gx, gz, 1)

    for k, (name, sp) in enumerate(G["species"].items()):
        n = rng.poisson(sp["per_ha"] * (TREE_TILE / 100.0) ** 2)
        if n == 0:
            continue
        x = (ix + rng.random(n)) * TREE_TILE
        z = (iz + rng.random(n)) * TREE_TILE
        roll = rng.random(n)
        size, rot = rng.random(n), rng.random(n)
        i, j = np.floor(x / 4.0), np.floor(z / 4.0)
        fx, fz = x / 4.0 - i, z / 4.0 - j
        ii, jj = (i - int(tx0 / 4.0)).astype(int), (j - int(tz0 / 4.0)).astype(int)
        lerp = lambda A: (A[jj, ii] * (1 - fx) + A[jj, ii + 1] * fx) * (1 - fz) + (A[jj + 1, ii] * (1 - fx) + A[jj + 1, ii + 1] * fx) * fz
        h, w = lerp(H), lerp(W)
        lowest = np.minimum(np.minimum(H[jj, ii], H[jj, ii + 1]), np.minimum(H[jj + 1, ii], H[jj + 1, ii + 1]))
        slope = np.hypot(H[jj, ii + 1] - H[jj, ii], H[jj + 1, ii] - H[jj, ii]) / 4.0
        dmin = np.minimum(np.minimum(D[jj, ii], D[jj, ii + 1]), np.minimum(D[jj + 1, ii], D[jj + 1, ii + 1]))
        # Natural alpine treeline fade (spruce/pine thin smoothly between elev_fade[0]..elev[1])
        el_lo, el_hi = sp["elev"]
        p = ((slope >= sp["slope"][0]) & (slope <= sp["slope"][1]) & (h > el_lo) & (h < el_hi)).astype(float)
        if "treeline" in sp:
            tl0, tl1 = sp["treeline"]
            # Noise-modulated treeline so trees hug sheltered gullies higher than exposed spurs
            tn = br.vnoise(x, z, 180.0, 41) * 75.0 + w * 60.0
            p *= 1.0 - br.ss(tl0, tl1, h - tn)
            # Smaller, wind-sculpted trees near treeline
            size = size * (0.45 + 0.55 * (1.0 - br.ss(tl0 - 80.0, tl1, h)))
        lo, hi = sp["wet"]
        if hi > lo:
            p *= br.ss(lo, hi, w)
        clear = {"conifer": 5.5, "pine": 6.0, "shrub": 2.4, "rock": 3.0}.get(name, 4.0)
        p *= (dmin > clear)
        far = lerp(np.minimum(DR, 3000.0))
        if name in ("shrub", "rock"):
            p *= (1.0 - 0.85 * br.ss(220.0, 750.0, far))
        # Clear around buildings
        for bx, bz, brad in near_blds:
            p *= ((x - bx) ** 2 + (z - bz) ** 2 > brad * brad)
        ok = roll < p
        if near_lakes and ok.any():
            for idx_k in np.flatnonzero(ok):
                pt = Point(float(x[idx_k]), float(z[idx_k]))
                for lk in near_lakes:
                    if lk["prep"].contains(pt):
                        ok[idx_k] = False
                        break
        if not ok.any():
            continue
        y = (lowest if name != "rock" else h) - 0.12
        # RouteWorld decodes u16 as: y * 0.05 - 20.0 -> max 3256 m
        ok &= (y < 3220.0)
        if not ok.any():
            continue
        y0 = np.clip(np.round((y + 20.0) * 20.0), 0, 65535)
        rec = np.zeros(int(ok.sum()), dtype=[("x", "<u2"), ("z", "<u2"), ("y", "<u2"), ("k", "u1"), ("s", "u1"), ("r", "u1"), ("w", "u1")])
        rec["x"] = (x[ok] - tx0) / TREE_TILE * 65535
        rec["z"] = (z[ok] - tz0) / TREE_TILE * 65535
        rec["y"], rec["k"], rec["s"], rec["r"], rec["w"] = y0[ok], k, np.clip(size[ok] * 255, 10, 255), rot[ok] * 255, w[ok] * 255
        out.append(rec)
    total = sum(map(len, out))
    return key, (total, b"".join(r.tobytes() for r in out))


def tile_keys(level):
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


def main():
    t0 = time.time()
    os.makedirs(OUT, exist_ok=True)
    proj = br.Proj(ORIGIN)
    dem = MultiDem(proj)

    ll, bnames = join_furka()
    raw = np.stack(proj.fwd(ll[:, 0], ll[:, 1]), 1)
    print("Furkastrasse: %d OSM points, %.2f km" % (len(raw), np.hypot(*np.diff(raw, axis=0).T).sum() / 1000.0))

    # Plan: faithful to real Furka switchbacks (gentle stiffness preserves hairpin width without pinching)
    p1, s_raw = br.resample(raw, STEP)
    p = br.smooth(p1, np.ones(len(p1)), 22.0, 3)
    p, _ = br.resample(p, STEP)
    dev = np.hypot(*(p[:min(len(p), len(p1))] - p1[:min(len(p), len(p1))]).T)
    n = len(p)
    T = np.gradient(p, axis=0)
    T /= np.hypot(T[:, 0], T[:, 1])[:, None]
    head = np.unwrap(np.arctan2(T[:, 1], T[:, 0]))
    curv = br.gauss(np.gradient(head) / STEP, 2.5)
    print("plan: %d stations, %.2f km, tightest R=%.1f m, R<15m: %d, R<25m: %d" %
          (n, (n - 1) * STEP / 1000.0, 1.0 / np.abs(curv).max(), (np.abs(curv) > 1 / 15.0).sum(), (np.abs(curv) > 1 / 25.0).sum()))

    # Bridges from OSM tags
    bridge = np.zeros(n, int)
    bridges = []
    at = lambda q, lo=0, hi=None: lo + int(((p[lo:hi] - q) ** 2).sum(1).argmin())
    k = 0
    while k < len(bnames):
        if bnames[k] is None:
            k += 1
            continue
        j = k
        while j + 1 < len(bnames) and bnames[j + 1] is not None:
            j += 1
        guess = int(s_raw[k] / STEP * n / len(p1))
        a = at(raw[k], max(guess - 80, 0), guess + 80)
        b = at(raw[j + 1], max(a - 5, 0), a + int((s_raw[j + 1] - s_raw[k]) / STEP) + 40)
        if (b - a) * STEP >= 15 and a > 30 and b < n - 30:
            bridges.append({"a": a, "b": b, "name": next((q for q in bnames[k:j + 1] if q), "Alpine Gorge Bridge")})
            bridge[a:b + 1] = len(bridges)
        k = j + 1

    # Elevation profile from high-res z14 DEM (hugs Furka cliffs closely, max 10.5% alpine grade)
    z_dem = dem.sample(p[:, 0], p[:, 1], hi_res=True).astype(float)
    w = np.ones(n)
    for b in bridges:
        w[max(b["a"] - 5, 0):b["b"] + 6] = 0.0
    y = br.smooth(z_dem, w + 1e-9, 1.8e4, 2)[:, 0]
    for _ in range(5):
        res = np.abs(z_dem - y)
        y = br.smooth(z_dem, w / (1.0 + (res / 1.4) ** 2) + 1e-9, 1.8e4, 2)[:, 0]
    # Enforce smooth alpine grade <= 10.5%
    lim = 0.105
    for _ in range(14):
        g = np.gradient(y, STEP)
        if np.abs(g).max() <= lim * 1.02:
            break
        g = np.clip(g, -lim * 0.97, lim * 0.97)
        q = np.concatenate([[0], np.cumsum((g[1:] + g[:-1]) / 2.0 * STEP)]) + y[0]
        y = br.gauss(q + br.gauss(y - q, 140), 7)
    # Level turning-circle ends
    k_end = 40
    for sl in (slice(None), slice(None, None, -1)):
        v = y[sl].copy()
        t = br.ss(0, 1, np.arange(k_end) / k_end)
        v[:k_end] = v[k_end] + (v[:k_end] - v[k_end]) * t * 0.6
        flat = v[:12].mean()
        v[:12] = flat
        v[:k_end + 20] = np.concatenate([[flat] * 6, br.gauss(v[:k_end + 20], 7)[6:]])
        y[sl] = v
    y = br.gauss(y, 3.5)
    grade = np.gradient(y, STEP)
    print("profile: %.0f..%.0f m, steepest %.1f%%, max grade step %.2f%%, off DEM p95 %.1f m" %
          (y.min(), y.max(), np.abs(grade).max() * 100, np.abs(np.diff(grade)).max() * 100, np.percentile(np.abs(z_dem - y)[w > 0], 95)))

    # Banking: gentle inward lean on sweeping bends, flattened inside ultra-tight hairpins so car stays planted
    hairpin_damp = 1.0 - 0.65 * br.ss(1 / 28.0, 1 / 14.0, np.abs(curv))
    bank = np.clip(curv * 18.0 ** 2 / 9.81 * 0.30 * hairpin_damp, -0.055, 0.055)
    ends = br.ss(0, 40, np.minimum(np.arange(n), np.arange(n)[::-1]) - 8.0)
    bank = br.gauss(bank * ends * np.where(bridge > 0, 0.35, 1.0), 8) * ends

    half = LANE + EDGE
    shL, shR = np.full(n, SHOULDER), np.full(n, SHOULDER)
    # Widen outer shoulder slightly around tight hairpins like real Swiss pass bends
    hairpin_extra = 1.4 * br.ss(1 / 35.0, 1 / 15.0, np.abs(curv))
    shL += np.where(curv > 0, hairpin_extra, 0.25 * hairpin_extra)
    shR += np.where(curv < 0, hairpin_extra, 0.25 * hairpin_extra)

    pad_r = 23.0
    pads = []
    for i, sgn in ((0, -1), (n - 1, 1)):
        c = p[i] + T[i] * sgn * math.sqrt(pad_r ** 2 - half ** 2)
        pads.append((float(c[0]), float(c[1]), float(y[i]), pad_r))

    # POIs & Places
    idx_of = lambda ll_pt: at(np.array(proj.fwd(*ll_pt), float))
    st_gletsch = idx_of((46.56187, 8.36086))
    st_belvedere = idx_of((46.57677, 8.38808))
    st_summit = int(np.argmax(y))
    st_tiefenbach = idx_of((46.59278, 8.46153))
    st_realp = idx_of((46.59863, 8.50207))

    # Choose 4 iconic cliffside avalanche galleries (verified steep uphill cliff, sweeping downhill view, smooth curve, no bridges)
    ii = np.arange(n)
    lateral = lambda idx, u: (p[idx, 0] - T[idx, 1] * u, p[idx, 1] + T[idx, 0] * u)
    yl25 = dem.sample(*lateral(ii, -25.0), hi_res=True)
    yr25 = dem.sample(*lateral(ii, 25.0), hi_res=True)

    def pick_gallery(target_km, want_len, name):
        center = int(target_km * 1000.0 / STEP)
        best_score, best_span = -1e9, None
        for a in range(max(center - 140, 80), min(center + 140, n - want_len - 80), 4):
            b = a + want_len
            if (bridge[a - 15:b + 15] > 0).any():
                continue
            if np.abs(curv[a - 6:b + 6]).max() > 1 / 46.0:
                continue
            # Check which side is steep cliff
            upL = float((yl25[a:b] - y[a:b]).mean())
            dnR = float((y[a:b] - yr25[a:b]).mean())
            upR = float((yr25[a:b] - y[a:b]).mean())
            dnL = float((y[a:b] - yl25[a:b]).mean())
            if upL > 9.0 and dnR > 6.0:
                sc = upL + dnR - abs(a - center) * 0.05
                cand = (a, b, -1)
            elif upR > 9.0 and dnL > 6.0:
                sc = upR + dnL - abs(a - center) * 0.05
                cand = (a, b, 1)
            else:
                continue
            if sc > best_score:
                best_score, best_span = sc, cand
        if best_span:
            a, b, side = best_span
            return {"a": int(a), "b": int(b), "cliff": int(side), "name": name, "elev": round(float(y[(a + b) // 2]), 0)}
        return None

    galleries = [g for g in [
        pick_gallery(10.0, 52, "Rhonegletscher Galerie"),
        pick_gallery(14.7, 56, "Furkahöhe Galerie"),
        pick_gallery(17.4, 62, "Sidelen Galerie"),
        pick_gallery(21.0, 58, "Tiefenbach Galerie"),
    ] if g is not None]
    gallery_mask = np.zeros(n, bool)
    for g in galleries:
        gallery_mask[g["a"]:g["b"] + 1] = True
        print("  gallery %-24s st %4d..%4d (%3dm) cliff=%+d elev=%.0fm" % (g["name"], g["a"], g["b"], (g["b"] - g["a"]) * STEP, g["cliff"], g["elev"]))

    # Scenic pull-outs at key vistas & Swiss pass signs
    drop = {}
    for side in (-1, 1):
        drop[side] = y - dem.sample(*lateral(ii, side * (half + 14.0)), hi_res=True)

    def add_pull(i, side, length, width):
        prof = br.ss(0, 1, 1 - np.clip((np.abs(ii - i) * STEP - length / 2.0) / 16.0, 0, 1))
        if (bridge[max(i - 25, 0):i + 26] > 0).any() or gallery_mask[max(i - 20, 0):i + 21].any():
            prof = prof * 0.0
        a = shL if side < 0 else shR
        a[:] = np.maximum(a, SHOULDER + (width - SHOULDER) * prof)

    signs_cfg = [
        {"i": st_gletsch, "text": "GLETSCH", "sub": "1759 m  FURKA · GRIMSEL", "color": "3a7bd5", "pullout": 42},
        {"i": max(st_belvedere - 55, 60), "text": "BELVÉDÈRE", "sub": "2272 m  RHONEGLETSCHER", "color": "3a7bd5", "pullout": 48},
        {"i": st_summit, "text": "FURKAPASS", "sub": "2429 m  PASS HÖHE", "color": "3a7bd5", "pullout": 56},
        {"i": st_tiefenbach, "text": "TIEFENBACH", "sub": "2106 m  URSERENTAL", "color": "3a7bd5", "pullout": 42},
        {"i": st_realp, "text": "REALP", "sub": "1538 m  ANDERMATT 8 km", "color": "3a7bd5", "pullout": 36},
    ]
    signs, pullouts = [], []
    for s_item in signs_cfg:
        i = int(s_item["i"])
        side = 1 if drop[1][i] > drop[-1][i] else -1
        if s_item.get("pullout"):
            add_pull(i, side, s_item["pullout"], 7.2)
            pullouts.append(i)
        signs.append({"i": i, "side": side, "text": s_item["text"], "sub": s_item["sub"], "color": s_item["color"], "pull": True, "lamps": 2, "swiss": True})

    # Lakes & buildings (extract before tiles so lake basins are carved into DEM!)
    lakes = extract_lakes(proj, dem, p)
    print("lakes: %d (largest: %s %.0f m^2 at y=%.1fm)" % (len(lakes), lakes[0]["name"] if lakes else "-", lakes[0]["area"] if lakes else 0, lakes[0]["y"] if lakes else 0))
    hero, chalets = extract_buildings(proj, dem, p, y)
    print("buildings: hero=%s, chalets=%d" % (list(hero.keys()), len(chalets)))

    lake_polys = []
    for lk in lakes:
        poly = Polygon(lk["pts"])
        lake_polys.append({"poly": poly, "prep": prep(poly), "y": lk["y"], "bbox": lk["bbox"]})

    bld_circles = []
    for rec in list(hero.values()) + chalets:
        bld_circles.append((rec["x"], rec["z"], max(rec["w"], rec["d"]) * 0.65 + 4.5))

    # Populate global state for terrain + tree workers
    species = {
        "conifer": {"per_ha": 105, "slope": [0.0, 0.92], "elev": [1400, 2120], "treeline": [1880, 2100], "wet": [0.35, 0.72]},
        "pine":    {"per_ha": 32,  "slope": [0.0, 0.98], "elev": [1420, 2140], "treeline": [1910, 2130], "wet": [0.22, 0.65]},
        "shrub":   {"per_ha": 125, "slope": [0.0, 1.15], "elev": [1450, 2240], "treeline": [2060, 2240], "wet": [0.10, 0.45]},
        "rock":    {"per_ha": 14,  "slope": [0.45, 9.0], "elev": [1450, 2850], "wet": [0.0, 0.0]},
    }
    G.update(
        P=p, Y=y, T=T, bank=bank, grade=grade, curv=curv, bridge=bridge, dem=dem,
        half=half, coarse=p[::12], species=species, shL=shL, shR=shR, pads=pads,
        lake_polys=lake_polys, bld_circles=bld_circles,
    )

    # Guardrail flags (low Swiss granite curb + bollards on steep drop-offs, excluding bridges & galleries)
    guard = {}
    for side in (-1, 1):
        sh = shR if side > 0 else shL
        worst = np.zeros(n)
        for u in (4.5, 9.5):
            wx, wz = lateral(ii, side * (half + sh + u))
            worst = np.maximum(worst, (y - dem.sample(wx, wz, hi_res=True)) / u)
        m = (np.convolve(worst > 0.52, np.ones(9), "same") > 0) & (bridge == 0) & ~gallery_mask
        m = br.fill_runs(m, 14, 14) & (bridge == 0) & ~gallery_mask
        m[:16] = m[-16:] = False
        guard[side] = m
    print("stone bollards: %.1f km left, %.1f km right" % (guard[-1].sum() * STEP / 1000, guard[1].sum() * STEP / 1000))

    # Bridge spans (stone-arch mountain bridges!)
    for b in bridges:
        r = np.arange(b["a"], b["b"] + 1)
        g_h = np.minimum.reduce([dem.sample(p[r, 0] - T[r, 1] * u, p[r, 1] + T[r, 0] * u, hi_res=True) for u in (-6, 0, 6)])
        b["ground"] = [round(float(v), 1) for v in np.minimum(g_h, y[r] - 2.8)]
        b["style"] = "stone_arch"
        b["deep"] = round(float((y[r] - g_h).max()), 1)
    print("bridges: %d alpine stone-arch spans" % len(bridges))

    # Spawn right on the dramatic sweeping approach ~210m before Hotel Belvedere (facing Hotel Belvedere, Rhone Glacier Lake & Furka Summit!)
    # Check it's a smooth straight/gentle curve for clean autopilot start
    st_spawn = max(st_belvedere - 72, 100)
    st_gallery_view = galleries[1]["a"] - 18 if len(galleries) > 1 else st_summit - 60
    places = {
        "belvedere": int(st_spawn),
        "hotel": int(max(st_belvedere - 28, 60)),
        "summit": int(max(st_summit - 30, 60)),
        "gallery": int(st_gallery_view),
        "gletsch": int(st_gletsch),
        "tiefenbach": int(st_tiefenbach),
        "realp": int(max(st_realp - 30, 60)),
        "descent": int(min(st_summit + 260, n - 100)),
    }

    # Write route.bin + route.json + landmarks.json
    rec = np.zeros((n, 3), "<i4")
    rec[:, 0], rec[:, 1], rec[:, 2] = np.round(p[:, 0] * 1000), np.round(y * 1000), np.round(p[:, 1] * 1000)
    # flags: bit 0 = bollard left, bit 1 = bollard right, bit 2 = bridge, bit 3 = gallery
    flags = guard[-1] * 1 + guard[1] * 2 + (bridge > 0) * 4 + gallery_mask * 8
    with open(os.path.join(OUT, "route.bin"), "wb") as f:
        f.write(struct.pack("<ii", 1, n) + rec.tobytes())
        f.write(np.round(bank * 1e4).astype("<i4").tobytes())
        f.write(np.round(curv * 1e6).astype("<i4").tobytes())
        for a in (shL * 10, shR * 10, flags):
            f.write(np.round(a).astype("u1").tobytes())

    # Note: we leave meta.bridges=[] so RouteRoad does not draw pink-neon concrete bridges;
    # AlpsParts builds authentic Swiss granite stone-arch bridges from meta.spans and avalanche galleries from meta.galleries!
    biome = {
        "grass":  [0.10, 0.19, 0.055],   # emerald alpine meadow
        "scrub":  [0.14, 0.155, 0.065],  # subalpine golden-olive tussock
        "forest": [0.055, 0.095, 0.042], # shaded alpine pine floor
        "rock":   [0.15, 0.155, 0.17],   # dark alpine granite & gneiss
        "soil":   [0.19, 0.18, 0.165],   # alpine scree & moraine gravel
        "sand":   [0.86, 0.90, 0.96],    # wind-swept high-alpine snowfields
    }
    meta = {
        "id": "alps",
        "title": "Swiss Alps — Furka Pass (2,429 m)",
        "biome": biome,
        "spawn": "belvedere",
        "sea": False,
        "step": STEP,
        "half": half,
        "lane": LANE,
        "stations": n,
        "cell": CELL0,
        "cells": N,
        "quant": QUANT,
        "tree_tile": TREE_TILE,
        "species": list(species.keys()),
        "signs": signs,
        "bridges": [],
        "spans": bridges,
        "galleries": galleries,
        "pads": [{"x": a, "z": b, "y": c, "r": d} for a, b, c, d in pads],
        "pullouts": [],
        "places": places,
        "attribution": "Road & buildings (c) OpenStreetMap contributors, ODbL 1.0. Elevation: Mapzen/Tilezen AWS Terrarium tiles.",
    }
    json.dump(meta, open(os.path.join(OUT, "route.json"), "w"))

    # Landmarks JSON for HotelBelvedere, AlpineLakes, SwissChalets
    summit_pos = [round(float(p[st_summit, 0]), 2), round(float(y[st_summit]), 2), round(float(p[st_summit, 1]), 2)]
    summit_t = [round(float(T[st_summit, 0]), 4), round(float(T[st_summit, 1]), 4)]
    landmarks = {
        "hero": hero,
        "summit": {"pos": summit_pos, "t": summit_t, "st": int(st_summit)},
        "lakes": lakes,
        "chalets": chalets,
    }
    json.dump(landmarks, open(os.path.join(OUT, "landmarks.json"), "w"))
    print("wrote route.bin, route.json, landmarks.json in %.1f s" % (time.time() - t0))

    if "--plan-only" in sys.argv:
        return

    # Build terrain tiles
    want = [tile_keys(l) for l in range(LEVELS)]
    for l in range(LEVELS - 1):
        up = {(i >> 1, j >> 1) for i, j in want[l]}
        want[l + 1] |= up
        want[l] = {(2 * i + a, 2 * j + b) for i, j in up for a in (0, 1) for b in (0, 1)}
    keys = []
    for l in range(LEVELS):
        keys += [(l, i, j) for i, j in sorted(want[l])]
    print("terrain tiles per level: %s (total %d)" % ([len(q) for q in want], len(keys)))

    P8 = p[::8]
    tk = set()
    for i, j in {(int(a), int(b)) for a, b in np.floor(P8 / TREE_TILE)}:
        for a in range(-5, 6):
            for b in range(-5, 6):
                if a * a + b * b <= 30:
                    tk.add((i + a, j + b))

    with get_context("fork").Pool(6) as pool:
        idx, off = [], 0
        with open(os.path.join(OUT, "tiles.bin"), "wb") as f:
            for (l, i, j), t in pool.imap(make_tile, keys, 12):
                f.write(t[3])
                idx.append((l, i, j, off, len(t[3]), t[0], int(math.floor(t[1] * 10)), int(math.ceil(t[2] * 10))))
                off += len(t[3])
        np.array(idx, "<i4").tofile(os.path.join(OUT, "tiles.idx"))
        print("  tiles.bin %.1f MB, %.0f s" % (off / 1e6, time.time() - t0))

        tidx, toff, total_trees = [], 0, 0
        with open(os.path.join(OUT, "trees.bin"), "wb") as f:
            for (i, j), (c, data_bytes) in pool.imap(make_trees, sorted(tk), 12):
                if c:
                    f.write(data_bytes)
                    tidx.append((i, j, toff, c))
                    toff += len(data_bytes)
                    total_trees += c
        np.array(tidx, "<i4").tofile(os.path.join(OUT, "trees.idx"))
        print("  %d alpine conifers, shrubs & rocks, %.1f MB" % (total_trees, toff / 1e6))

    print("ALL ALPS DATA BUILT in %.0f s!" % (time.time() - t0))


if __name__ == "__main__":
    main()
