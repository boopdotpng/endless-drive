#!/usr/bin/env python
"""Build the Overseas Highway: data/routes/keys/ in the format of tools/mapdata/build_route.py, plus keys.json
(old bridges, buildings, boats) and src/worlds/keys/textures/shore.png (depth and seagrass for the water shader).
Usage: tools/.venv/bin/python tools/mapdata/keys/build_keys.py [--plan-only]
The land is flat, so height comes from the signed distance to the OSM coastline instead of elevation tiles."""
import json, math, os, struct, sys, time
from multiprocessing import get_context
import numpy as np
import shapely
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import build_route as br
from build_route import G, STEP, gauss, resample, smooth, ss, vnoise

RAW = os.path.join(HERE, "..", "raw", "keys")
ROOT = os.path.join(HERE, "..", "..", "..")
OUT = os.path.join(ROOT, "data", "routes", "keys")
MILE = 1609.344
SHORE_CELL = 40.0
CFG = json.load(open(os.path.join(HERE, "config.json")))
PROJ = br.Proj(CFG["origin"])
W = {"duval": 0}                                  # shared with forked workers


def xy(ll):
    a = np.asarray(ll, float)
    return np.stack(PROJ.fwd(a[:, 0], a[:, 1]), 1)


def load(name):
    return json.load(open(os.path.join(RAW, name + ".json")))["elements"]


# ---------------------------------------------------------------- coast
def land_polygon():
    """All land. OSM coastlines keep land on their left; two chains leave the clip box and are closed to the north."""
    ways = [[(p["lat"], p["lon"]) for p in e["geometry"]] for e in load("coast")]
    rings = [w for w in ways if w[0] == w[-1]]
    opened = [w for w in ways if w[0] != w[-1]]
    by, ends, used = {}, {w[-1] for w in opened}, set()
    for w in opened:
        by.setdefault(w[0], []).append(w)
    chains = []
    for h in [w for w in opened if w[0] not in ends] + opened:
        if id(h) in used:
            continue
        cur = list(h)
        used.add(id(h))
        while cur[-1] != cur[0]:
            nxt = [w for w in by.get(cur[-1], []) if id(w) not in used]
            if not nxt:
                break
            used.add(id(nxt[0]))
            cur += nxt[0][1:]
        (rings if cur[0] == cur[-1] else chains).append(cur)
    polys = [shapely.make_valid(shapely.Polygon(xy(r))) for r in rings if len(r) > 3]
    land = shapely.union_all(polys)
    top = 25.6
    add, cut = [], []
    for c in chains:
        closed = c + [(top, c[-1][1]), (top, c[0][1])] if abs(c[0][1] - c[-1][1]) > 0.1 else c + [c[0]]
        p = shapely.make_valid(shapely.Polygon(xy(closed)))
        # West to east has land to the north; east to west means the water lies to the north.
        (add if c[0][1] < c[-1][1] or abs(c[0][1] - c[-1][1]) < 0.1 else cut).append(p)
    land = shapely.union_all([land] + add)
    for c in cut:
        land = shapely.difference(land, c)
    return shapely.union_all([g for g in shapely.get_parts(land) if g.geom_type == "Polygon"])


def signed(points):
    """Metres to the coast, + on land."""
    t = W["tree"]
    pts = shapely.points(points)
    (qi, _), d = t.query_nearest(pts, return_distance=True, all_matches=False)
    out = np.empty(len(points))
    out[qi] = d
    return np.where(shapely.contains_xy(W["land"], points[:, 0], points[:, 1]), out, -out)


def _block(key):
    i, j = key
    c = W["cell"]
    g = np.arange(256) * c
    x, z = np.meshgrid(i * 256 * c + g, j * 256 * c + g)
    return key, signed(np.stack([x.ravel(), z.ravel()], 1)).reshape(256, 256).astype(np.float32)


class Field:
    """Sparse signed distance raster, sampled with a cubic B-spline so shores are smooth."""
    def __init__(s, cell, px, pz, reach):
        s.cell = cell
        size = 256 * cell
        want = set()
        n = int(reach / size) + 1
        ci, cj = np.floor(px / size).astype(int), np.floor(pz / size).astype(int)
        for a in range(-n, n + 1):
            for b in range(-n, n + 1):
                i, j = ci + a, cj + b
                dx = np.maximum(np.maximum(i * size - px, px - (i + 1) * size), 0)
                dz = np.maximum(np.maximum(j * size - pz, pz - (j + 1) * size), 0)
                ok = np.hypot(dx, dz) < reach
                want |= set(zip(i[ok].tolist(), j[ok].tolist()))
        s.i0, s.j0 = min(k[0] for k in want), min(k[1] for k in want)
        s.w, s.h = max(k[0] for k in want) - s.i0 + 1, max(k[1] for k in want) - s.j0 + 1
        s.slot = np.full((s.h, s.w), -1, int)
        W["cell"] = cell
        with get_context("fork").Pool() as pool:
            res = pool.map(_block, sorted(want), 2)
        s.a = np.stack([r[1] for r in res])
        for k, (key, _) in enumerate(res):
            s.slot[key[1] - s.j0, key[0] - s.i0] = k

    def sample(s, x, z):
        X, Z = np.asarray(x) / s.cell - s.i0 * 256, np.asarray(z) / s.cell - s.j0 * 256
        xi, zi = np.floor(X).astype(int), np.floor(Z).astype(int)
        fx, fz = X - xi, Z - zi
        w = lambda t: ((1 - t) ** 3 / 6, (3 * t ** 3 - 6 * t ** 2 + 4) / 6, (-3 * t ** 3 + 3 * t ** 2 + 3 * t + 1) / 6, t ** 3 / 6)
        wx, wz = w(fx), w(fz)
        out, ok = 0, True
        for j in range(4):
            for i in range(4):
                a, b = xi + i - 1, zi + j - 1
                sj, si = b >> 8, a >> 8
                inside = (si >= 0) & (si < s.w) & (sj >= 0) & (sj < s.h)
                k = np.where(inside, s.slot[np.clip(sj, 0, s.h - 1), np.clip(si, 0, s.w - 1)], -1)
                ok = ok & (k >= 0)
                out = out + wx[i] * wz[j] * s.a[np.maximum(k, 0), b & 255, a & 255]
        return out, ok


def shore(x, z):
    a, ok = G["near"].sample(x, z)
    b, okb = G["far"].sample(x, z)
    return np.where(ok, a, np.where(okb, b, -9999.0))


# ---------------------------------------------------------------- terrain, replacing the elevation tiles
def natural(x, z, dr):
    d = shore(x, z)
    n = vnoise(x, z, 60, 5) * 0.6 + vnoise(x, z, 19, 6) * 0.4
    d = d + n * 5.0 * ss(400, 0, np.abs(d))
    up = 1.05 * ss(-2, 26, d) + 0.75 * ss(20, 140, d) + (0.22 * vnoise(x, z, 90, 7) + 0.12 * vnoise(x, z, 23, 8)) * ss(10, 60, d)
    down = 0.35 + 0.040 * np.maximum(-d, 0)
    h = np.where(d > 0, -0.12 + up, -0.12 - down * ss(0, -9, d))
    return np.maximum(h, -12.0)


def lushness(x, z, h, level):
    """0 dry grass and lawn, 1 hammock. Mangroves hug the water."""
    d = shore(x, z)
    n = vnoise(x, z, 210, 21) * 0.24 + vnoise(x, z, 60, 22) * 0.13
    town = town_at(x, z)
    return np.clip(0.52 + n + 0.35 * ss(45, 5, d) - 0.42 * town, 0, 1)


def town_at(x, z):
    P = G["P"][::60]
    out = np.zeros(np.shape(x))
    if np.size(x) == 0:
        return out
    near = np.nonzero((np.abs(P[:, 0] - np.mean(x)) < 9000) & (np.abs(P[:, 1] - np.mean(z)) < 9000))[0]
    if not len(near):
        return out
    q = ((np.asarray(x)[..., None] - P[near, 0]) ** 2 + (np.asarray(z)[..., None] - P[near, 1]) ** 2)
    return G["town"][::60][near[q.argmin(-1)]] * ss(500, 150, np.sqrt(q.min(-1)))


br.natural = natural
br.wetness_of = lushness


# ---------------------------------------------------------------- plants
def make_trees(key):
    ix, iz = key
    T = br.TREE_TILE
    rng = np.random.default_rng((ix * 73856093 ^ iz * 19349663) & 0x7fffffff)
    gx, gz = np.meshgrid(np.arange(0, 66) * 4.0 + ix * T, np.arange(0, 66) * 4.0 + iz * T)
    H, L, _, D, DR = br.ground(gx, gz, 1)
    if H.max() < -0.6:
        return key, (0, b"")
    out = []
    boxes = W["sites"].get(key, np.zeros((0, 3)))
    for k, (name, sp) in enumerate(CFG["species"].items()):
        n = rng.poisson(sp["per_ha"] * (T / 100) ** 2)
        if name == "palm":                      # palms stand in loose groups
            m = max(n // 4, 1)
            c = rng.random((m, 2))
            u = np.clip(c[rng.integers(0, m, n)] + rng.normal(0, 9 / T, (n, 2)), 0, 0.9999)
        else:
            u = rng.random((n, 2))
        if n == 0:
            continue
        x, z = (ix + u[:, 0]) * T, (iz + u[:, 1]) * T
        roll, size, rot = rng.random(n), rng.random(n), rng.random(n)
        gi, gj = u[:, 0] * T / 4, u[:, 1] * T / 4
        ii, jj = gi.astype(int), gj.astype(int)
        fx, fz = gi - ii, gj - jj
        lerp = lambda A: (A[jj, ii] * (1 - fx) + A[jj, ii + 1] * fx) * (1 - fz) + (A[jj + 1, ii] * (1 - fx) + A[jj + 1, ii + 1] * fx) * fz
        cell = lambda A, f: f(f(A[jj, ii], A[jj, ii + 1]), f(A[jj + 1, ii], A[jj + 1, ii + 1]))
        h, w, dr = lerp(H), lerp(L), lerp(np.minimum(DR, 3000))
        dmin = cell(D, np.minimum)
        d = shore(x, z)
        town = town_at(x, z)
        if name == "mangrove":
            p = ss(-9, -2, d) * ss(24, 6, d) * ss(-0.35, 0.25, vnoise(x, z, 260, 41)) * (h > -0.75)
            p = p * (1 - 0.8 * town)
        elif name == "palm":
            p = ss(3, 9, d) * (h > 0.35) * (0.22 + 0.78 * np.maximum(town, ss(0.1, 0.4, vnoise(x, z, 500, 42)))) * np.where(dmin < 22, 1.0, 0.55)
        elif name == "pine":
            p = ss(4, 12, d) * (h > 0.5) * (vnoise(x, z, 340, 43) > 0.22) * (1 - 0.7 * town)
        elif name == "broadleaf":
            p = ss(10, 24, d) * ss(0.36, 0.6, w) * (1 - 0.6 * town)
        else:
            p = ss(2, 8, d) * (h > 0.2) * ss(0.25, 0.55, w)
        p = p * (dmin > sp["clear"]) * (1 - (0.85 if name in ("shrub", "mangrove") else 0.65 if name == "broadleaf" else 0.35) * ss(250, 900, dr))
        for bx, bz, r in boxes:
            p = p * (np.hypot(x - bx, z - bz) > r)
        ok = roll < p
        y = cell(H, np.minimum) - 0.08
        rec = np.zeros(ok.sum(), dtype=[("x", "<u2"), ("z", "<u2"), ("y", "<u2"), ("k", "u1"), ("s", "u1"), ("r", "u1"), ("w", "u1")])
        rec["x"], rec["z"] = u[ok, 0] * 65535, u[ok, 1] * 65535
        rec["y"] = np.clip(np.round((y[ok] + 20) * 20), 0, 65535)
        rec["k"], rec["s"], rec["r"], rec["w"] = k, size[ok] * 255, rot[ok] * 255, w[ok] * 255
        out.append(rec)
    return key, (sum(map(len, out)), b"".join(r.tobytes() for r in out))


# ---------------------------------------------------------------- centreline
def centreline():
    """Follow the westbound carriageway and slide to the middle wherever the eastbound one runs beside it.
    Ends at the ocean end of Whitehead Street rather than at the zero marker."""
    us1 = [e for e in load("route") if e.get("tags", {}).get("highway") in ("trunk", "primary", "trunk_link")]
    tmp = os.path.join(HERE, ".us1.json")
    json.dump({"elements": us1}, open(tmp, "w"))
    cfg = {"osm": tmp, "start": [25.3285, -80.4535], "end": [24.55479, -81.80385]}
    ll, names = br.join_ways(cfg)
    back, _ = br.join_ways(dict(cfg, start=cfg["end"], end=[25.3311, -80.4538]))
    os.remove(tmp)
    west, east = xy(ll), xy(back)
    zero = west[-1]
    corner = int(np.hypot(*(west - xy([[24.5504066, -81.8003768]])[0]).T).argmin())
    s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(west, axis=0).T))])
    official = s[-1]
    names = [(s[k], s[k + 1], n) for k, n in enumerate(names) if n is not None and k < corner]
    # Straight on down Whitehead Street to the water.
    a, b = xy([[24.5522328, -81.8017239], [24.5504066, -81.8003768]])
    tip = xy([[24.54675, -81.79768]])[0]
    t = (b - a) / np.hypot(*(b - a))
    end = b + t * (np.dot(tip - b, t) - 40)
    west = np.concatenate([west[:corner + 1], [end]])
    p, s_raw = resample(west, STEP)
    q, _ = resample(east, 5.0)
    off, gap = np.zeros(len(p)), np.zeros(len(p))
    T = np.gradient(p, axis=0)
    T /= np.hypot(*T.T)[:, None]
    for k in range(0, len(p), 500):
        c = p[k:k + 500]
        m = q[(np.abs(q[:, 0] - c[:, 0].mean()) < 2500) & (np.abs(q[:, 1] - c[:, 1].mean()) < 2500)]
        if len(m):
            d2 = ((c[:, None] - m[None]) ** 2).sum(2)
            v = m[d2.argmin(1)] - c
            u = -v[:, 0] * T[k:k + 500, 1] + v[:, 1] * T[k:k + 500, 0]
            gap[k:k + 500] = np.sqrt(d2.min(1))
            off[k:k + 500] = np.where(np.abs(u) < 40, u / 2, 0)
    n = len(p)
    off[int(n - 600 / STEP):] = 0
    print("divided: %.1f km of %.1f km, median offset max %.1f m, wider than 40 m apart (kept westbound): %.1f km" %
          ((gap > 4).sum() * STEP / 1000, n * STEP / 1000, np.abs(off).max(), (gap > 40).sum() * STEP / 1000))
    off = gauss(off, 45)
    p = p + np.stack([-T[:, 1], T[:, 0]], 1) * off[:, None]
    mm = (official - np.arange(n) * STEP) / MILE              # measured along the real road to the zero marker
    return p, mm, names, official


def at_mile(mm, m):
    return int(np.abs(mm - m).argmin())


# ---------------------------------------------------------------- old bridges
def old_bridges(p, mm):
    out = []
    for e in load("route"):
        t = e.get("tags", {})
        if t.get("highway") in ("trunk", "primary", "trunk_link", "tertiary", "service") or t.get("bridge", "no") == "no":
            continue
        q = xy([(g["lat"], g["lon"]) for g in e["geometry"]])
        L = np.hypot(*np.diff(q, axis=0).T).sum()
        near = lambda v: at_mile(mm, mm[((p - v) ** 2).sum(1).argmin()])
        m0, m1 = mm[near(q[0])], mm[near(q[-1])]
        if L < 60 or min(np.hypot(*(p[::4] - q[0]).T)) > 560:
            continue
        if m0 < m1:
            q, m0, m1 = q[::-1], m1, m0
        name = t.get("bridge:name") or t.get("name", "")
        style = "girder"
        if 62 < m1 < 66:
            style, name = "arch", "Long Key Viaduct"
        elif 35 < m0 < 36.3 and "Bahia" in name:
            style = "truss"
        elif 39.8 < m0 < 40.7:
            style, name = "arch", "Old Seven Mile Bridge"
        elif 40.5 < m0 < 46.8:
            name = "Old Seven Mile Bridge"
        elif t.get("railway") != "abandoned":
            style = "plank"
        elif m0 < 30 or 60 < m0 < 62 or 70 < m0 < 73:
            style = "arch"
        out.append({"id": e["id"], "name": name, "style": style, "mm": [round(m0, 2), round(m1, 2)], "len": round(L),
                    "ends": [q[0].tolist(), q[-1].tolist()], "line": q})
    out.sort(key=lambda b: -b["mm"][0])
    return out


# ---------------------------------------------------------------- shore map for the water
def _depth_row(j):
    x = W["sx"]
    z = np.full(len(x), W["sz"][j])
    d = -G["far"].sample(x, z)[0]
    P = W["axis"]
    q = (x[:, None] - P[None, :, 0]) ** 2 + (z[:, None] - P[None, :, 1]) ** 2
    k = q.argmin(1)
    T = W["axis_t"][k]
    v = np.stack([x, z], 1) - P[k]
    ocean = ss(-600, 600, T[:, 0] * -v[:, 1] + T[:, 1] * v[:, 0])      # left of a westward road is the Atlantic
    r = np.sqrt(q.min(1))
    wob = vnoise(x, z, 2600, 61) * 0.6 + vnoise(x, z, 900, 62) * 0.4
    d = np.maximum(d, 0)
    # Atlantic: Hawk Channel, then the reef line about 8 km out, then the Straits.
    a = 0.4 + 5.2 * (1 - np.exp(-d / 900.0)) + 2.2 * ss(2500, 5200, r)
    reef = np.exp(-((r - 8200 - 900 * wob) / 850) ** 2) * ss(-0.35, 0.3, vnoise(x, z, 1500, 63))
    a = a * (1 - 0.72 * reef) + 32 * ss(9300, 13500, r + 700 * wob)
    # Gulf and bay: wide flats cut by winding tidal channels.
    flat = 0.35 + 1.9 * (1 - np.exp(-d / 420.0)) + 3.5 * ss(9000, 26000, r)
    chan = 1 - np.abs(vnoise(x + 500 * wob, z, 1700, 64)) * 2.6
    g = flat + 3.0 * np.clip(chan, 0, 1) ** 2 * ss(40, 260, d)
    bank = ss(0.15, 0.55, vnoise(x, z, 700, 65) * 0.65 + vnoise(x, z, 230, 66) * 0.35)
    depth = (a * ocean + g * (1 - ocean)) * (1 - 0.55 * bank * ss(15, 0, a * ocean))
    depth = np.where(d < 60, np.minimum(depth, 0.3 + d * 0.05), depth)
    weed = ss(0.02, 0.4, vnoise(x, z, 520, 67) * 0.6 + vnoise(x, z, 150, 68) * 0.5) * ss(0.6, 1.4, depth) * ss(14, 7, depth)
    weed = np.maximum(weed * 0.85, reef * 0.6 * ss(0, 0.4, vnoise(x, z, 190, 69)))
    return np.round(np.sqrt(np.clip(depth / 40, 0, 1)) * 255).astype(np.uint8), np.round(weed * 255).astype(np.uint8)


def shore_map(p):
    lo, hi = p.min(0) - 16000, p.max(0) + 16000
    x0, z0 = np.floor(lo / SHORE_CELL) * SHORE_CELL
    w, h = (np.ceil((hi - [x0, z0]) / SHORE_CELL / 4) * 4).astype(int)
    W["sx"], W["sz"] = x0 + (np.arange(w) + 0.5) * SHORE_CELL, z0 + (np.arange(h) + 0.5) * SHORE_CELL
    ax = np.stack([gauss(p[:, 0], 900), gauss(p[:, 1], 900)], 1)[::330]
    t = np.gradient(ax, axis=0)
    W["axis"], W["axis_t"] = ax, t / np.hypot(*t.T)[:, None]
    with get_context("fork").Pool() as pool:
        rows = pool.map(_depth_row, range(h), 16)
    im = np.stack([np.stack([r[0] for r in rows]), np.stack([r[1] for r in rows])], -1)
    rgb = np.concatenate([im, np.zeros((h, w, 1), np.uint8)], -1)
    d = os.path.join(ROOT, "src", "worlds", "keys", "textures")
    Image.fromarray(rgb).save(os.path.join(d, "shore.png"))
    open(os.path.join(d, "shore.png.import"), "w").write('[remap]\nimporter="texture"\ntype="CompressedTexture2D"\n[deps]\nsource_file="res://src/worlds/keys/textures/shore.png"\n'
        '[params]\ncompress/mode=0\nmipmaps/generate=true\nprocess/fix_alpha_border=false\ndetect_3d/compress_to=0\n')
    print("shore map %d x %d" % (w, h))
    return [float(x0), float(z0), float(w * SHORE_CELL), float(h * SHORE_CELL)]


# ---------------------------------------------------------------- buildings and boats
def key_west(p, half):
    """Real footprints near the road become conch houses, as oriented boxes."""
    line = shapely.LineString(p[-4200:])
    end = p[-1]
    out = []
    for e in load("buildings"):
        q = xy([(g["lat"], g["lon"]) for g in e["geometry"]])
        if len(q) < 4 or ((q - p[-1]) ** 2).sum(1).min() > 9000 ** 2:
            continue
        poly = shapely.make_valid(shapely.Polygon(q))
        d = shapely.distance(poly, line)
        if poly.area < 24 or d > 95 or d < half + 1.2 or shapely.distance(poly, shapely.Point(W["pad"])) < 34:
            continue
        r = np.array(shapely.minimum_rotated_rectangle(poly).exterior.coords)[:4]
        a, b = r[1] - r[0], r[2] - r[1]
        la, lb = np.hypot(*a), np.hypot(*b)
        if min(la, lb) < 3:
            continue
        c = r.mean(0)
        k = ((p[-4200:] - c) ** 2).sum(1).argmin() + len(p) - 4200
        to = p[k] - c
        to /= np.hypot(*to)
        # Front faces the street: pick the box axis closest to it.
        ax = [a / la, b / lb]
        f = max([ax[0], -ax[0], ax[1], -ax[1]], key=lambda v: float(v @ to))
        along = abs(f @ ax[0]) > 0.7
        depth, width = (la, lb) if along else (lb, la)
        fill = poly.area / (la * lb)
        lv = int(e.get("tags", {}).get("building:levels", 0) or 0)
        kind = "conch" if poly.area < 420 else "block"
        out.append({"k": kind, "x": round(float(c[0]), 2), "z": round(float(c[1]), 2), "yaw": round(math.atan2(-f[0], -f[1]), 4),
                    "w": round(width * math.sqrt(fill), 2), "d": round(depth * math.sqrt(fill), 2), "n": lv or (2 if e["id"] % 5 < 2 else 1),
                    "s": e["id"] % 997, "i": int(k)})
        if k > len(p) - 200 and kind == "conch" and e["id"] % 7 < 4 and d < 30:
            pool = CFG["business"]["duval"]
            out[-1].update(k="duval", name=pool[W["duval"] % len(pool)], n=2)
            W["duval"] += 1
    return out


# Lot sizes (along the road, depth) and odds of src/roadside/roadside_kit.gd for the kinds that suit the Keys.
KIT = {"motel_l": (50, 40, 3), "motel_two": (48, 36, 1), "bait": (28, 22, 3), "ice_cream": (24, 18, 1.5), "gas": (38, 28, 1.2),
       "liquor": (24, 20, 1), "giant": (30, 24, 1.2), "diner_car": (34, 26, 0.8)}


def sites(p, Y, mm, T, bridge, half):
    """Roadside stops, tiki bars and cottages on dry land beside the road, denser in towns."""
    rng = np.random.default_rng(8)
    out, tikis, kits = [], 0, []
    taken = []
    kinds, odds = list(KIT), np.array([k[2] for k in KIT.values()])
    odds = odds / odds.sum()
    old = np.array([q[:2] for q in W["old_pts"]])
    for side in (-1, 1):
        i = 200
        while i < len(p) - 2300:
            t = next((t for t in CFG["towns"] if t[1] >= mm[i] >= t[2]), None)
            i += int(rng.uniform(7, 13))
            if rng.random() > (t[3] if t else 0.05) or bridge[max(i - 14, 0):i + 15].any():
                continue
            r = rng.random()
            want = ["tiki"] if r < 0.09 else ["conch"] if r < 0.46 else ["stilt"]
            if (r < 0.24 if t else r < 0.4) and all(abs(i - k) > (90 if t else 700) for k in kits):
                first = str(rng.choice(kinds, p=odds))
                want = [first, "bait", "ice_cream"] + want
            nrm = np.array([-T[i, 1], T[i, 0]]) * side
            for kind in want:
                kit = kind in KIT
                w, d = KIT[kind][:2] if kit else {"tiki": (13, 11), "conch": (9, 11), "stilt": (11, 10)}[kind]
                front = half + (2.2 if kit else rng.uniform(8, 12) if kind == "tiki" else rng.uniform(12, 42))
                c = p[i] + nrm * (front + d / 2)
                cr = np.array([c + T[i] * a * (w / 2) + nrm * b * (d / 2) for a in (-1, 0, 1) for b in (-1, 0, 1)])
                rad = math.hypot(w, d) / 2
                if shore(cr[:, 0], cr[:, 1]).min() < (4 if kit else 8):
                    continue
                near = p[max(i - 260, 0):i + 260:2]
                if min(np.hypot(*(near - q).T).min() for q in cr) < half + (1.2 if kit else 5):
                    continue
                if any(math.hypot(c[0] - q[0], c[1] - q[1]) < rad * 0.85 + q[2] * 0.85 + 2 for q in taken[-60:]) or np.hypot(*(old - c).T).min() < rad + 5:
                    continue
                taken.append((c[0], c[1], rad))
                o = {"k": kind, "x": round(float(c[0]), 2), "z": round(float(c[1]), 2), "yaw": round(math.atan2(nrm[0], nrm[1]), 4),
                     "w": w, "d": d, "n": 1, "s": int(rng.integers(1, 99999)), "i": int(i)}
                if kit:
                    kits.append(i)
                    o["fx"], o["fz"] = (round(float(v), 2) for v in p[i] + nrm * front)
                    o["top"] = round(float(max(Y[i] - 0.14, 2.2)), 2)
                elif kind == "tiki":
                    pool = CFG["business"]["tiki"]
                    o["name"] = pool[tikis % len(pool)]
                    tikis += 1
                out.append(o)
                i += int(w / STEP * 0.75)
                break
    print("roadside stops %d, tiki bars %d" % (len(kits), tikis))
    return out


def boats(p, mm):
    rng = np.random.default_rng(3)
    n = 60000
    i = rng.integers(0, len(p), n)
    a, r = rng.random(n) * 2 * math.pi, rng.uniform(40, 900, n)
    x, z = p[i, 0] + np.cos(a) * r, p[i, 1] + np.sin(a) * r
    d = shore(x, z)
    dens = np.array([next((t[3] for t in CFG["towns"] if t[1] + 0.4 >= m >= t[2] - 0.6), 0.08) for m in mm[i]])
    near = np.array([np.hypot(*(p[max(k - 330, 0):k + 330:4] - (u, v)).T).min() for k, u, v in zip(i[:9000], x[:9000], z[:9000])])
    ok = (d[:9000] < -35) & (d[:9000] > -700) & (near > 32) & (rng.random(9000) < dens[:9000] * 0.5)
    out = []
    for k in np.nonzero(ok)[0]:
        if all(math.hypot(x[k] - b[0], z[k] - b[1]) > 28 for b in out[-300:]):
            out.append([round(float(x[k]), 1), round(float(z[k]), 1), int(rng.integers(3)), round(float(rng.normal(0.9, 0.25)), 2), int(rng.integers(256))])
    return out


def far_towns(p, mm):
    """Points to light on the horizon: beside the middle of the bigger towns, off the road."""
    out = []
    for m, side, glow in ((101.5, 1, 0.6), (82.5, 1, 0.4), (51.0, 1, 0.8), (31.0, 1, 0.3), (2.6, -1, 1.0)):
        i = at_mile(mm, m)
        q = p[i] + np.array([-G["T"][i, 1], G["T"][i, 0]]) * side * 420
        out.append([round(float(q[0])), round(float(q[1])), glow])
    return out


def pigeon_key():
    """The old railway camp: a handful of cottages on the island under the old bridge."""
    c = xy([[24.70385, -81.15555]])[0]
    rng = np.random.default_rng(5)
    out = []
    for _ in range(400):
        q = c + rng.uniform(-95, 95, 2)
        if len(out) < 9 and shore(q[:1], q[1:])[0] > 12 and all(math.hypot(q[0] - o["x"], q[1] - o["z"]) > 21 for o in out) and \
           all(math.hypot(q[0] - b[0], q[1] - b[1]) > 16 for b in W["old_pts"]):
            out.append({"k": "conch", "x": round(float(q[0]), 2), "z": round(float(q[1]), 2), "yaw": round(float(rng.integers(4)) * math.pi / 2 + 0.2, 3),
                        "w": 9.0, "d": 12.0, "n": 1, "s": 90 + len(out)})
    return out


def poles(p, mm, bridge, houses):
    """Concrete utility poles marching beside the road, mostly out in the shallows."""
    hx = np.array([[o["x"], o["z"], math.hypot(o["w"], o["d"]) / 2] for o in houses])
    out = []
    T = G["T"]
    for i in range(36, len(p) - 1500, 36):
        if 39.9 < mm[i] < 46.55 or 34.9 < mm[i] < 36.6:
            out.append(None)
            continue
        for u in (31.0, 24.0, 40.0, 17.0):
            c = p[i] + np.array([-T[i, 1], T[i, 0]]) * u
            if (np.hypot(hx[:, 0] - c[0], hx[:, 1] - c[1]) > hx[:, 2] + 1.5).all() and all(abs(c[0] - q[0]) + abs(c[1] - q[1]) > 11 for q in W["old_pts"]):
                break
        else:
            out.append(None)
            continue
        out.append([round(float(c[0]), 2), round(float(c[1]), 2)])
    return out


# ---------------------------------------------------------------- main
def main():
    t0 = time.time()
    os.makedirs(OUT, exist_ok=True)
    p1, mm1, spans, official = centreline()
    # Keep real bends; the two street corners in Key West become tight radii.
    p = smooth(p1, np.ones(len(p1)), 250.0, 3)
    print("moved avg %.2f max %.2f m" % tuple(f(np.hypot(*(p - p1).T)) for f in (np.mean, np.max)))
    start = at_mile(mm1, 113.0)
    p, mm1 = p[start:], mm1[start:]
    s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(p, axis=0).T))])
    p, _ = resample(p, STEP)
    n = len(p)
    mm = np.interp(np.arange(n) * STEP, s, mm1)
    T = np.gradient(p, axis=0)
    T /= np.hypot(*T.T)[:, None]
    curv = gauss(np.gradient(np.unwrap(np.arctan2(T[:, 1], T[:, 0]))) / STEP, 3)
    print("%d stations, %.2f km = %.1f miles (official 113; real road from here to the zero marker %.1f), tightest radius %.0f m" %
          (n, (n - 1) * STEP / 1000, (n - 1) * STEP / MILE, mm[0], 1 / np.abs(curv).max()))

    bridge = np.zeros(n, int)
    bridges = []
    joined = []
    for a, b, name in spans:
        if joined and a - joined[-1][1] < 60:
            joined[-1] = (joined[-1][0], b, joined[-1][2] or name)
        else:
            joined.append((a, b, name))
    for a, b, name in joined:
        a, b = (official - a) / MILE, (official - b) / MILE
        if a > mm[0] - 0.05 or (a - b) * MILE < 18:
            continue
        i, j = at_mile(mm, a), at_mile(mm, b)
        bridges.append({"a": i, "b": j, "name": name, "mm": [round(a, 2), round(b, 2)]})
        bridge[i:j + 1] = len(bridges)

    # Profile: a low causeway that climbs to each bridge, with the high crossings where ships pass.
    y = 2.55 + 0.25 * gauss(np.random.default_rng(1).normal(0, 1, n), 60) * 10
    for b in bridges:
        L = (b["b"] - b["a"]) * STEP
        deck = 3.6 + 3.9 * ss(60, 700, L)
        y[b["a"]:b["b"] + 1] = deck
    y[at_mile(mm, 5.8):] = np.minimum(y[at_mile(mm, 5.8):], 4.2)
    y = gauss(y, 22)
    for k in CFG["peaks"]:
        c = at_mile(mm, k.get("at", (k["from"] + k["to"]) / 2))
        u = np.clip(np.abs(np.arange(n) - c) * STEP / k["half"], 0, 1)
        y = np.maximum(y, y + (k["top"] - y) * (0.5 + 0.5 * np.cos(math.pi * u)))
    y[:60] = y[60]
    y[-60:] = y[-60]
    y = gauss(y, 9)
    grade = np.gradient(y, STEP)
    print("profile %.1f..%.1f m, steepest %.1f%%, bridges %d, %.1f km of them" % (y.min(), y.max(), np.abs(grade).max() * 100, len(bridges), (bridge > 0).sum() * STEP / 1000))

    v = CFG["bank_speed"]
    ends = ss(0, 40, np.minimum(np.arange(n), np.arange(n)[::-1]) - 8.0)
    bank = gauss(np.clip(curv * v * v / 9.81 * 0.35, -0.05, 0.05) * ends * np.where(mm < 5, 0.0, 1), 7) * ends
    half = CFG["lane_width"] + CFG["edge"]
    town = np.zeros(n)
    for _, a, b, d in CFG["towns"]:
        town[(mm < a) & (mm > b)] = 0.5 + 0.5 * d
    town[mm < 4.4] = 1
    G.update(P=p, Y=y, T=T, bank=bank, grade=grade, curv=curv, bridge=bridge, sea=True, half=half, coarse=p[::12],
             species=CFG["species"], treegrid=None, town=gauss(town, 40))
    G["shL"], G["shR"] = np.full(n, CFG["shoulder"]), np.full(n, CFG["shoulder"])
    pad_r, pads = 23.0, []
    for i, sgn in ((0, -1), (n - 1, 1)):
        c = p[i] + T[i] * sgn * math.sqrt(pad_r ** 2 - half ** 2)
        pads.append((float(c[0]), float(c[1]), float(y[i]), pad_r))
    G["pads"] = pads
    W["pad"] = pads[1][:2]

    land = land_polygon()
    parts = shapely.get_parts(shapely.get_rings(shapely.get_parts(land)))
    seg = np.concatenate([np.stack([c[:-1], c[1:]], 1) for c in (shapely.get_coordinates(r) for r in parts)])
    W["tree"] = shapely.STRtree(shapely.linestrings(seg))
    shapely.prepare(land)
    W["land"] = land
    G["near"] = Field(8.0, p[::60, 0], p[::60, 1], 1300)
    G["far"] = Field(64.0, p[::200, 0], p[::200, 1], 26000)
    print("coast fields %.0f s" % (time.time() - t0))

    old = old_bridges(p, mm)
    W["old_pts"] = [(q[0], q[1], 6.0) for b in old for q in resample(b["line"], 12.0)[0]]
    structures = []
    for k, b in enumerate(old):
        line = b["line"]
        if k + 1 < len(old) and 0 < np.hypot(*(line[-1] - old[k + 1]["line"][0])) < 25:
            line = np.concatenate([line, old[k + 1]["line"][:1]])
        q, _ = resample(line, 5.0)
        st = np.array([((p - v) ** 2).sum(1).argmin() for v in q])
        top = np.minimum(np.maximum(gauss(y[st], 8) - 0.6, 3.0), {"truss": 17.6, "arch": 6.6}.get(b["style"], 6.1))
        if b["style"] == "truss":
            top[:] = 17.6
        elif b["name"] == "Old Seven Mile Bridge":
            top = np.minimum(top + 9, 6.2)
        # Ramp down to the ground at shore ends, but not where a span was taken out.
        for e, s in ((0, slice(None)), (-1, slice(None, None, -1))):
            broken = any(np.hypot(*(np.array(o["line"][j]) - q[e])) < 160 for o in old if o is not b for j in (0, -1))
            if not broken and b["style"] != "truss" and len(q) > 8:
                m = min(12, len(q) // 3)
                v = top[s].copy()
                v[:m] = 2.6 + (v[:m] - 2.6) * ss(0, 1, np.arange(m) / m)
                top[s] = v
        structures.append({"name": b["name"], "style": b["style"], "mm": b["mm"], "len": b["len"], "pts": np.round(q, 2).ravel().tolist(),
                           "y": np.round(top, 2).tolist(), "st": st.tolist()})
    for a, b in zip(old, old[1:]):
        g = np.hypot(*(np.array(a["ends"][1]) - b["ends"][0]))
        if g < 160:
            print("  gap %.0f m between %s and %s at MM %.2f" % (g, a["name"], b["name"], a["mm"][1]))

    kw = key_west(p, half)
    st = sites(p, y, mm, T, bridge > 0, half)
    pk = pigeon_key()
    for o in pk:
        o["i"] = int(((p - (o["x"], o["z"])) ** 2).sum(1).argmin())
    everything = kw + st + pk
    sd = shore(np.array([o["x"] for o in everything]), np.array([o["z"] for o in everything]))
    for o, d in zip(everything, sd):
        o["y"] = round(float(natural(np.array([o["x"]]), np.array([o["z"]]), None)[0]), 2)
    everything = [o for o in everything if o["y"] > 0.3]
    W["sites"] = {}
    for o in everything:
        r = math.hypot(o["w"], o["d"]) / 2 + 1.5
        for a in (-1, 0, 1):
            for c in (-1, 0, 1):
                k = (int((o["x"] + a * 30) // br.TREE_TILE), int((o["z"] + c * 30) // br.TREE_TILE))
                W["sites"].setdefault(k, set()).add((o["x"], o["z"], r))
    W["sites"] = {k: np.array(sorted(v)) for k, v in W["sites"].items()}
    bt = [b + [int(((p - b[:2]) ** 2).sum(1).argmin())] for b in boats(p, mm)]
    pl = poles(p, mm, bridge, everything)
    print("Key West houses %d, roadside sites %d, boats %d" % (len(kw), len(st), len(bt)))

    signs = []
    for name, a, _, _ in CFG["towns"]:
        i = at_mile(mm, a - 0.08)
        while bridge[max(i - 20, 0):i + 20].any():
            i += 5
        signs.append({"text": name, "sub": "MILE MARKER %d" % round(mm[i]), "color": "2fe6ff", "lamps": 2, "i": int(i), "side": 1, "pull": False})
    places = {k: at_mile(mm, m) for k, m in CFG["places"].items()}
    miles = [int(at_mile(mm, m)) for m in range(0, 114) if m < mm[0] and m > mm[-1]]
    guard = np.zeros((2, n), bool)
    ii = np.arange(n)
    for q, sgn in enumerate((-1, 1)):             # rails only where the causeway is thinner than its shoulder
        u = sgn * (half + 9)
        x, z = p[:, 0] - T[:, 1] * u, p[:, 1] + T[:, 0] * u
        m = (shore(x, z) < -2) & (bridge == 0) & (ii > 60) & (ii < n - 60) & (mm > 5)
        guard[q] = br.fill_runs(m, 20, 20) & (bridge == 0)
    print("guard rail %.1f / %.1f km" % (guard[0].sum() * STEP / 1000, guard[1].sum() * STEP / 1000))
    rec = np.zeros((n, 3), "<i4")
    rec[:, 0], rec[:, 1], rec[:, 2] = np.round(p[:, 0] * 1000), np.round(y * 1000), np.round(p[:, 1] * 1000)
    with open(os.path.join(OUT, "route.bin"), "wb") as f:
        f.write(struct.pack("<ii", 1, n) + rec.tobytes())
        f.write(np.round(bank * 1e4).astype("<i4").tobytes())
        f.write(np.round(curv * 1e6).astype("<i4").tobytes())
        for a in (G["shL"] * 10, G["shR"] * 10, guard[0] * 1 + guard[1] * 2 + (bridge > 0) * 4):
            f.write(np.round(a).astype("u1").tobytes())
    meta = {k: CFG[k] for k in ("id", "title", "biome", "spawn")}
    meta.update(sea=True, step=STEP, half=half, lane=CFG["lane_width"], stations=n, cell=br.CELL0, cells=br.N, quant=br.QUANT,
                tree_tile=br.TREE_TILE, species=list(CFG["species"]), signs=signs, bridges=[], pullouts=[], places=places,
                pads=[{"x": a, "z": b, "y": c, "r": d} for a, b, c, d in pads],
                attribution="Road, coastline and building data (c) OpenStreetMap contributors, ODbL 1.0.")
    json.dump(meta, open(os.path.join(OUT, "route.json"), "w"))
    shore_rect = shore_map(p)
    json.dump({"bridges": bridges, "old": structures, "buildings": everything, "boats": bt, "miles": miles, "poles": pl, "pole_step": 36, "mile0": float(mm[0]), "towns": far_towns(p, mm),
               "shore": shore_rect}, open(os.path.join(OUT, "keys.json"), "w"), separators=(",", ":"))
    for b in bridges:
        if (b["b"] - b["a"]) * STEP > 700:
            print("  MM %6.2f..%6.2f %-24s %5.0f m, top %.1f m" % (*b["mm"], b["name"], (b["b"] - b["a"]) * STEP, y[b["a"]:b["b"]].max()))
    print("plan done %.0f s" % (time.time() - t0))
    if "--plan-only" in sys.argv:
        return

    want = [br.tile_keys(l) for l in range(br.LEVELS)]
    for l in range(br.LEVELS - 1):
        up = {(i >> 1, j >> 1) for i, j in want[l]}
        want[l + 1] |= up
        want[l] = {(2 * i + a, 2 * j + b) for i, j in up for a in (0, 1) for b in (0, 1)}
    keys = [(l, i, j) for l in range(br.LEVELS) for i, j in sorted(want[l])]
    print("terrain tiles per level", [len(q) for q in want])
    tk = {(int(a) + i, int(b) + j) for a, b in {tuple(v) for v in np.floor(p[::8] / br.TREE_TILE)} for i in range(-5, 6) for j in range(-5, 6) if i * i + j * j <= 26}
    with get_context("fork").Pool() as pool:
        idx, off = [], 0
        with open(os.path.join(OUT, "tiles.bin"), "wb") as f:
            for (l, i, j), t in pool.imap(br.make_tile, keys, 16):
                if t is None:
                    idx.append((l, i, j, 0, 0, 0, 0, 0))
                    continue
                f.write(t[3])
                idx.append((l, i, j, off, len(t[3]), t[0], int(t[1] * 10), int(t[2] * 10) + 1))
                off += len(t[3])
        np.array(idx, "<i4").tofile(os.path.join(OUT, "tiles.idx"))
        print("tiles.bin %.1f MB, %.0f s" % (off / 1e6, time.time() - t0))
        idx, off, total = [], 0, 0
        with open(os.path.join(OUT, "trees.bin"), "wb") as f:
            for (i, j), (c, data) in pool.imap(make_trees, sorted(tk), 16):
                if c:
                    f.write(data)
                    idx.append((i, j, off, c))
                    off += len(data)
                    total += c
        np.array(idx, "<i4").tofile(os.path.join(OUT, "trees.idx"))
    print("%d plants, %.1f MB, done %.0f s" % (total, off / 1e6, time.time() - t0))


if __name__ == "__main__":
    main()
