#!/usr/bin/env python
"""Blue Ridge Parkway data for the route engine (data/routes/blue_ridge/). Reuses tools/mapdata/build_route.py.
  build.py plan          centreline, profile, bridges, tunnels, overlooks, walls  -> route.bin, route.json, raw/br_plan.npz
  build.py tiles K N     terrain tiles, slice K of N (each under a minute)        -> raw/br_part_K.bin/.npy
  build.py pack N        join the slices                                           -> tiles.bin, tiles.idx, trees.idx
  build.py far           regional heights to 100 km and valley floors              -> far.bin, far.json"""
import json, math, os, struct, sys, time, zlib
from collections import OrderedDict
from multiprocessing import get_context
import numpy as np
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, ".."))
import build_route as br
RAW = os.path.join(HERE, "..", "raw")
ELEV = os.path.join(RAW, "elev")
OUT = os.path.join(HERE, "..", "..", "..", "data", "routes", "blue_ridge")
STEP, G = br.STEP, br.G
ORIGIN = (36.0945, -81.8130)                    # Linn Cove
LANE, EDGE, SHOULDER = 3.3, 0.35, 1.3
MILE = 1609.344
ROOF = 7.4                                      # ground kept this far over a tunnel road
# Parkway mileposts with a name (public knowledge, checked against the park's own lists).
SITES = [(5.8, "HUMPBACK ROCKS"), (10.7, "RAVENS ROOST"), (29.0, "WHETSTONE RIDGE"), (71.0, "ONION MOUNTAIN"), (83.4, "FALLINGWATER CASCADES"),
         (85.6, "PEAKS OF OTTER"), (129.6, "ROANOKE VALLEY OVERLOOK"), (154.5, "SMART VIEW"), (168.0, "ROCKY KNOB"), (176.1, "MABRY MILL"),
         (188.8, "GROUNDHOG MOUNTAIN"), (217.5, "CUMBERLAND KNOB"), (218.6, "FOX HUNTERS PARADISE"), (238.5, "BRINEGAR CABIN"), (241.0, "DOUGHTON PARK"),
         (260.6, "JUMPINOFF ROCK"), (264.4, "THE LUMP"), (272.0, "JEFFRESS PARK"), (285.1, "DANIEL BOONES TRACE"), (302.8, "ROUGH RIDGE"),
         (308.3, "FLAT ROCK"), (316.4, "LINVILLE FALLS"), (339.5, "CRABTREE FALLS"), (349.9, "LAUREL KNOB"), (359.8, "WALKER KNOB"), (361.2, "GLASSMINE FALLS"),
         (364.6, "CRAGGY GARDENS"), (408.6, "MOUNT PISGAH"), (417.0, "LOOKING GLASS ROCK"), (418.3, "EAST FORK OVERLOOK"), (420.2, "BLACK BALSAM KNOB"),
         (422.4, "DEVILS COURTHOUSE"), (431.4, "RICHLAND BALSAM"), (435.7, "LICKLOG RIDGE"), (451.2, "WATERROCK KNOB")]
PLACES = {"rockfish": 0.4, "ravensroost": 10.5, "james": 63.2, "bluff": 52.8, "otter": 83.0, "roanoke": 114.2, "rockyknob": 167.6, "mabry": 175.9,
          "doughton": 240.8, "boone": 290.0, "linncove": 303.95, "switzerland": 332.7, "twins": 344.1, "mitchell": 355.0, "craggy": 364.0,
          "asheville": 382.0, "pinemountain": 398.6, "pisgah": 408.0, "courthouse": 421.7, "balsam": 431.0, "waterrock": 450.8, "bigwitch": 460.8, "smokies": 468.4}


class Lambert:
    """Conformal conic on a sphere: under 0.02 % scale error from Rockfish Gap to the Smokies."""
    def __init__(s, origin):
        r = math.radians
        a, b, s.l0 = r(35.6), r(37.8), r(origin[1])
        t = lambda p: np.tan(math.pi / 4 + np.asarray(p) / 2)
        s.n = math.log(math.cos(a) / math.cos(b)) / math.log(t(b) / t(a))
        s.f = br.R * math.cos(a) * t(a) ** s.n / s.n
        s.t = t
        s.r0 = s.f / t(r(origin[0])) ** s.n
    def fwd(s, lat, lon):
        q = s.f / s.t(np.radians(lat)) ** s.n
        a = s.n * (np.radians(lon) - s.l0)
        return q * np.sin(a), -(s.r0 - q * np.cos(a))
    def inv(s, x, z):
        x, y = np.asarray(x, float), s.r0 + np.asarray(z, float)
        q = np.hypot(x, y)
        return np.degrees(2 * np.arctan((s.f / q) ** (1 / s.n)) - math.pi / 2), np.degrees(np.arctan2(x, y) / s.n + s.l0)


class Dem:
    """Sparse version of build_route.Dem: decodes tiles on demand, so the route can be any length."""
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
            a = q[..., 0] * 256 + q[..., 1] + q[..., 2] / 256 - 32768
        s.cache[k] = a
        if len(s.cache) > 90:
            s.cache.popitem(last=False)
        return a
    def sample(s, x, z):
        x, z = np.asarray(x, float), np.asarray(z, float)
        shape = x.shape
        x, z = x.ravel(), z.ravel()
        X, Y = br.merc(*s.proj.inv(x, z), s.z)
        X, Y = X - 0.5, Y - 0.5
        out, ok = np.zeros(x.shape, np.float64), np.zeros(x.shape, bool)
        # Group by tile; each group gets a small mosaic with its neighbours.
        key = (X // 256).astype(np.int64) * 1000003 + (Y // 256).astype(np.int64)
        order = np.argsort(key, kind="stable")
        cuts = np.flatnonzero(np.diff(key[order])) + 1
        w = lambda t: ((1 - t) ** 3 / 6, (3 * t ** 3 - 6 * t ** 2 + 4) / 6, (-3 * t ** 3 + 3 * t ** 2 + 3 * t + 1) / 6, t ** 3 / 6)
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
    def padded(s, tx, ty):
        k = ("p", tx, ty)
        if k in s.cache:
            return s.cache[k]
        c = s.tile(tx, ty)
        if c is None:
            return None
        m = np.zeros((261, 261), np.float32)
        m[2:258, 2:258] = c
        m[:2, 2:258], m[258:, 2:258] = c[0], c[-1]
        r, l, d, u = s.tile(tx + 1, ty), s.tile(tx - 1, ty), s.tile(tx, ty + 1), s.tile(tx, ty - 1)
        if u is not None: m[:2, 2:258] = u[-2:]
        if d is not None: m[258:, 2:258] = d[:3]
        m[2:258, :2] = c[:, :1] if l is None else l[:, -2:]
        m[2:258, 258:] = c[:, -1:] if r is None else r[:, :3]
        for a, b, i, j in ((slice(0, 2), slice(0, 2), 2, 2), (slice(0, 2), slice(258, 261), 2, 257), (slice(258, 261), slice(0, 2), 257, 2), (slice(258, 261), slice(258, 261), 257, 257)):
            m[a, b] = m[i, j]
        s.cache[k] = m
        return m


def smooth(data, weight, lam, order):
    """build_route.smooth (penalised least squares), solved in overlapping windows all at once."""
    data = np.asarray(data, float)
    flat = data.ndim == 1
    data = data.reshape(len(data), -1)
    n, core, pad = len(data), 1000, 500
    k = math.ceil(n / core)
    ix = np.arange(-pad, core + pad)[:, None] + np.arange(k)[None] * core
    inside = (ix >= 0) & (ix < n)
    ic = np.clip(ix, 0, n - 1)
    W = np.where(inside, np.asarray(weight, float)[ic], 0.0) + 1e-12
    D = data[ic]
    m = len(ix)
    c = [(-1) ** (order - q) * math.comb(order, q) for q in range(order + 1)]
    L2 = np.broadcast_to(np.asarray(lam, float), (n,))[ic]
    band = np.zeros((order + 1, m, k))
    band[0] = W
    for i in range(order + 1):
        for j in range(i + 1):
            # penalty rows whose whole stencil is inside the data
            row = np.zeros((m, k))
            r = np.arange(order, m)
            good = inside[r] & inside[r - order]
            row[r - order + i] = np.where(good, L2[r - order], 0)
            band[i - j] += c[i] * c[j] * row
    L = np.zeros_like(band)
    Dg = np.zeros((m, k))
    B = D * W[..., None]
    for i in range(m):
        for q in range(min(order, i), 0, -1):
            v = band[q][i].copy()
            for h in range(q + 1, min(order, i) + 1):
                v -= L[h][i] * L[h - q][i - q] * Dg[i - h]
            L[q][i] = v / Dg[i - q]
        Dg[i] = band[0][i] - sum(L[q][i] ** 2 * Dg[i - q] for q in range(1, min(order, i) + 1))
        for q in range(1, min(order, i) + 1):
            B[i] -= L[q][i][:, None] * B[i - q]
    B /= Dg[..., None]
    for i in range(m - 1, -1, -1):
        for q in range(1, min(order, m - 1 - i) + 1):
            B[i] -= L[q][i + q][:, None] * B[i + q]
    out = B[pad:pad + core].transpose(1, 0, 2).reshape(-1, data.shape[1])[:n]
    return out[:, 0] if flat else out


def ss(a, b, x):
    return br.ss(a, b, x)


def plan():
    line = json.load(open(os.path.join(RAW, "blue_ridge_line.json")))
    ll = np.array([q[:2] for q in line["points"]])
    proj = Lambert(ORIGIN)
    raw = np.stack(proj.fwd(ll[:, 0], ll[:, 1]), 1)
    p1, s_raw = br.resample(raw, STEP)
    p = smooth(p1, np.ones(len(p1)), 220.0, 3)
    dev = np.hypot(*(p - p1).T)
    cum = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(p, axis=0).T))])
    n = int(cum[-1] / STEP) + 1
    at = np.arange(n) * STEP
    p = np.stack([np.interp(at, cum, p[:, 0]), np.interp(at, cum, p[:, 1])], 1)
    raw_at = np.interp(at, cum, np.arange(len(cum)) * STEP)       # arc length on the source line
    T = np.gradient(p, axis=0)
    T /= np.hypot(T[:, 0], T[:, 1])[:, None]
    head = np.unwrap(np.arctan2(T[:, 1], T[:, 0]))
    curv = br.gauss(np.gradient(head) / STEP, 3)
    print("plan: %d stations, %.2f km, source moved avg %.2f p99 %.2f max %.2f m, tightest radius %.0f m, stations under 40 m radius: %d" %
          (n, (n - 1) * STEP / 1000, dev.mean(), np.percentile(dev, 99), dev.max(), 1 / np.abs(curv).max(), (np.abs(curv) > 1 / 40).sum()))
    idx = lambda s: int(np.clip(np.searchsorted(raw_at, s), 0, n - 1))
    near, far = Dem(proj, 14), Dem(proj, 12)
    ground = near.sample(p[:, 0], p[:, 1])[0]
    bridge, tunnel = np.zeros(n, int), np.zeros(n, int)
    bridges, tunnels, inferred = [], [], []
    for a, b, kind, name, why in line["spans"]:
        i, j = idx(s_raw[a]), idx(s_raw[b])
        if kind == "bridge" and (j - i) * STEP >= 9 and i > 30 and j < n - 30:
            bridges.append({"a": i, "b": j, "name": name})
            bridge[i:j + 1] = len(bridges)
        elif kind == "tunnel":
            tunnels.append({"a": i, "b": j, "name": name, "evidence": why})
        elif kind == "closed_gap":
            # Fork Mountain: the published 119 m bore lies somewhere in this 203 m gap; the ridge crest says where.
            half = int(392 * 0.3048 / STEP / 2)
            c = i + int(br.gauss(ground[i:j], 5).argmax())
            c = min(max(c, i + half), j - half)
            tunnels.append({"a": c - half, "b": c + half, "name": "Fork Mountain", "evidence": "NPS length centred on the crest inside a 203 m gap at its milepost"})
        elif kind == "inferred":
            inferred.append([i, j])
    # Milepost scale through the published tunnel mileposts, so signs land where the real ones stand.
    nps, feet = dict((q[1], q[0]) for q in NPS), dict((q[1], q[2]) for q in NPS)
    knots = [(0, 0.0)] + sorted([((t["a"] + t["b"]) // 2, nps[t["name"]]) for t in tunnels] +
                                [((max(bridges, key=lambda b: b["b"] - b["a"])["a"] + 60), 304.4)]) + [(n - 1, 469.1)]
    mile = lambda m: int(np.interp(m, [k[1] for k in knots], [k[0] for k in knots]))

    # Profile.
    w = np.ones(n)
    for b in bridges:
        w[max(b["a"] - 6, 0):b["b"] + 7] = 0
    for t in tunnels:
        w[max(t["a"] - 4, 0):t["b"] + 5] = 0
    for a, b in inferred:
        w[a:b] = 0.2
    y = smooth(ground, w + 1e-9, 4e5, 2)
    for _ in range(5):
        y = smooth(ground, w / (1 + ((ground - y) / 1.8) ** 2) + 1e-9, 4e5, 2)
    lim = 0.082
    for _ in range(14):
        g = np.gradient(y, STEP)
        if np.abs(g).max() <= lim * 1.02:
            break
        g = np.clip(g, -lim * 0.97, lim * 0.97)
        q = y[0] + np.concatenate([[0], np.cumsum((g[1:] + g[:-1]) / 2 * STEP)])
        y = br.gauss(q + br.gauss(y - q, 150), 8)
    k = 40
    for s in (slice(None), slice(None, None, -1)):
        v = y[s].copy()
        t = ss(0, 1, np.arange(k) / k)
        v[:k] = v[k] + (v[:k] - v[k]) * t * 0.6
        v[:12] = v[:12].mean()
        v[:k + 20] = np.concatenate([[v[0]] * 6, br.gauss(v[:k + 20], 7)[6:]])
        y[s] = v
    y = br.gauss(y, 4)
    grade = np.gradient(y, STEP)
    off = np.abs(ground - y)[w > 0.5]
    print("profile: %.0f..%.0f m, steepest %.1f %%, grade change max %.2f %% per station, off the ground p50 %.1f p95 %.1f max %.1f m" %
          (y.min(), y.max(), np.abs(grade).max() * 100, np.abs(np.diff(grade)).max() * 100, *np.percentile(off, [50, 95]), off.max()))
    rock = br.gauss(ground, 1) - y
    for t in tunnels:
        # Where the map leaves the open road under rock, slide or stretch the bore up to 42 m to the published length.
        a0, b0 = t["a"], t["b"]
        cut = lambda a, b: np.maximum(rock[a - 12:a] - 9, 0).sum() + np.maximum(rock[b + 1:b + 13] - 9, 0).sum()
        if cut(a0, b0) > 12:
            want = feet[t["name"]] * 0.3048 / STEP
            t["a"], t["b"] = min(((a, b) for a in range(a0 - 14, a0 + 15) for b in range(b0 - 14, b0 + 15) if abs(b - a - want) <= 2 or (a, b) == (a0, b0)),
                                 key=lambda q: cut(*q) + np.maximum(2 - rock[q[0]:q[1] + 1], 0).sum() * 2 + abs(q[0] - a0) + abs(q[1] - b0))
            print("  %s: portals moved %+d m and %+d m to meet the rock" % (t["name"], (t["a"] - a0) * STEP, (t["b"] - b0) * STEP))
        r = np.arange(t["a"], t["b"] + 1)
        cover = br.gauss(ground, 1)[r] - y[r]
        t["cover"] = round(float(cover.max()), 1)
        tunnel[t["a"]:t["b"] + 1] = 1
        t["mile"] = nps[t["name"]]
        print("  tunnel %-22s mp %.1f  %3.0f m  rock over road: max %.0f m, at the portals %.0f / %.0f m" % (t["name"], t["mile"], len(r) * STEP - STEP, cover.max(), cover[1], cover[-2]))

    bank = np.clip(curv * 20.0 ** 2 / 9.81 * 0.35, -0.07, 0.07)
    ends = ss(0, 40, np.minimum(np.arange(n), np.arange(n)[::-1]) - 8.0)
    bank = br.gauss(bank * ends * np.where(bridge > 0, 0.6, 1), 7) * ends
    half = LANE + EDGE
    ii = np.arange(n)
    lateral = lambda i, u: (p[i, 0] - T[i, 1] * u, p[i, 1] + T[i, 0] * u)
    shL, shR = np.full(n, SHOULDER), np.full(n, SHOULDER)
    drop, view = {}, {}
    for side in (-1, 1):
        drop[side] = y - near.sample(*lateral(ii, side * (half + 14)))[0]
        view[side] = y - near.sample(*lateral(ii, side * 220.0))[0]
    solid = br.gauss(((bridge > 0) | (tunnel > 0)).astype(float), 6)
    looks, taken = [], np.zeros(n, bool)
    def add_look(i, name, length=46.0, width=9.0):
        w0 = slice(max(i - 10, 0), i + 11)
        side = max((-1, 1), key=lambda q: view[q][w0].mean() - 4 * abs(drop[q][w0].mean() - 3))
        prof = ss(0, 1, 1 - np.clip((np.abs(ii - i) * STEP - length / 2) / 18, 0, 1)) * (1 - ss(0.02, 0.2, solid))
        a = shL if side < 0 else shR
        a[:] = np.maximum(a, SHOULDER + (width - SHOULDER) * prof)
        taken[max(i - 330, 0):i + 330] = True
        looks.append({"i": int(i), "side": side, "name": name, "elev": int(round(y[i] * 3.28084))})
    def score(i):
        w0 = slice(i - 10, i + 11)
        if solid[i - 22:i + 23].max() > 0.02 or np.abs(curv[w0]).max() > 1 / 90:
            return -1e9
        return max(min(view[q][w0].mean(), 90) - 5 * abs(drop[q][w0].mean() - 2.5) for q in (-1, 1)) - np.abs(curv[w0]).mean() * 2000
    for m, name in SITES:
        c = mile(m)
        best = max(range(max(c - 110, 60), min(c + 110, n - 60), 3), key=score)
        if score(best) > -1e8:
            add_look(best, name)
    for i in range(400, n - 400, 420):               # unnamed pull-offs where the ground offers one with a view
        r = [j for j in range(i, i + 420, 6) if not taken[j]]
        if r:
            b = max(r, key=score)
            if score(b) > 48:
                add_look(b, "")
    looks.sort(key=lambda q: q["i"])
    print("overlooks: %d (%d named)" % (len(looks), sum(q["name"] != "" for q in looks)))

    # Walls and fences. Stone where it falls away hard and at overlooks, split rail along gentler open edges.
    flags = (bridge > 0) * 4 + (tunnel > 0) * 128
    for side, bs, bt in ((-1, 8, 32), (1, 16, 64)):
        sh = shR if side > 0 else shL
        d = np.zeros(n)
        for u in (4.0, 9.0):
            d = np.maximum(d, (y - near.sample(*lateral(ii, side * (half + sh + u)))[0]) / u)
        clear = solid < 0.02
        clear[:16] = clear[-16:] = False
        stone = br.fill_runs((np.convolve(d > 0.85, np.ones(9), "same") > 0) & clear, 16, 14) & clear
        for q in looks:
            if q["side"] == side:
                stone[q["i"] - 9:q["i"] + 10] = True
        stone &= clear
        noise = br.vnoise(p[:, 0], p[:, 1], 600, 40 + side)
        rail = br.fill_runs((d < 0.35) & (d > -0.12) & (noise > 0.6) & clear & ~stone, 10, 20) & clear & ~stone
        flags = flags + stone * bs + rail * bt
        print("  %s: stone wall %.0f km, split rail %.0f km" % ("right" if side > 0 else "left", stone.sum() * STEP / 1000, rail.sum() * STEP / 1000))

    for b in bridges:
        r = np.arange(b["a"], b["b"] + 1)
        g = np.minimum(ground[r], y[r] - 2.6)
        b["ground"] = [round(float(v), 1) for v in g]
        L, deep = (b["b"] - b["a"]) * STEP, float((y[r] - g).max())
        b["deep"] = round(deep, 1)
        b["style"] = "arch" if L <= 66 else "pier"
        if L > 330 and abs(np.interp((b["a"] + b["b"]) / 2, [k[0] for k in knots], [k[1] for k in knots]) - 304.4) < 0.6:
            b["style"], b["name"] = "linn_cove", "Linn Cove Viaduct"
    big = max(bridges, key=lambda b: b["b"] - b["a"])
    print("bridges %d: %s, longest %.0f m %s" % (len(bridges), {q: sum(b["style"] == q for b in bridges) for q in ("arch", "pier", "linn_cove")}, (big["b"] - big["a"]) * STEP, big["name"]))

    pad_r, pads = 23.0, []
    for i, sgn in ((0, -1), (n - 1, 1)):
        c = p[i] + T[i] * sgn * math.sqrt(pad_r ** 2 - half ** 2)
        pads.append((float(c[0]), float(c[1]), float(y[i]), pad_r))
    rec = np.zeros((n, 3), "<i4")
    rec[:, 0], rec[:, 1], rec[:, 2] = np.round(p[:, 0] * 1000), np.round(y * 1000), np.round(p[:, 1] * 1000)
    with open(os.path.join(OUT, "route.bin"), "wb") as f:
        f.write(struct.pack("<ii", 1, n) + rec.tobytes())
        f.write(np.round(bank * 1e4).astype("<i4").tobytes())
        f.write(np.round(curv * 1e6).astype("<i4").tobytes())
        for a in (shL * 10, shR * 10, flags):
            f.write(np.round(a).astype("u1").tobytes())
    biome = {"grass": [0.13, 0.19, 0.045], "scrub": [0.09, 0.14, 0.035], "forest": [0.10, 0.075, 0.045], "rock": [0.20, 0.19, 0.18], "soil": [0.17, 0.125, 0.085], "sand": [0.3, 0.28, 0.24]}
    json.dump({"id": "blue_ridge", "title": "Blue Ridge Parkway", "biome": biome, "spawn": "linncove", "sea": False, "step": STEP, "half": half, "lane": LANE,
               "stations": n, "cell": br.CELL0, "cells": br.N, "quant": br.QUANT, "tree_tile": br.TREE_TILE, "species": [], "signs": [], "bridges": [], "pullouts": [],
               "spans": bridges, "tunnels": tunnels, "overlooks": looks, "inferred": inferred, "miles": [[int(a), b] for a, b in knots],
               "pads": [{"x": a, "z": b, "y": c, "r": d} for a, b, c, d in pads], "places": {k: min(max(mile(v), 20), n - 21) for k, v in PLACES.items()},
               "attribution": "Road data (c) OpenStreetMap contributors, ODbL 1.0. Elevation: Mapzen/Tilezen terrain tiles on AWS (USGS 3DEP, SRTM, GMTED2010, ETOPO1). Tunnel lengths and mileposts: US National Park Service."},
              open(os.path.join(OUT, "route.json"), "w"))
    np.savez(os.path.join(RAW, "br_plan.npz"), P=p, Y=y, T=T, bank=bank, grade=grade, curv=curv, bridge=bridge, tunnel=tunnel, shL=shL, shR=shR, pads=np.array(pads),
             looks=np.array([(q["i"], q["side"]) for q in looks]), half=half, dem=ground)


def setup():
    d = np.load(os.path.join(RAW, "br_plan.npz"))
    proj = Lambert(ORIGIN)
    P, T, tun = d["P"], d["T"], d["tunnel"] > 0
    open_p = P.copy()
    open_p[tun] = 1e9                            # the cutting stops at the portals
    looks = d["looks"]
    i, s = looks[:, 0], looks[:, 1]
    disc = np.concatenate([np.stack([P[i, 0] - T[i, 1] * s * u, P[i, 1] + T[i, 0] * s * u, np.full(len(i), r)], 1) for u, r in ((30, 34), (72, 48))])
    G.update(P=open_p, realP=P, Y=d["Y"], T=T, bank=d["bank"], grade=d["grade"], curv=d["curv"], bridge=d["bridge"], near=Dem(proj, 14), far=Dem(proj, 12), sea=False,
             half=float(d["half"]), coarse=P[::12], species={}, treegrid=None, shL=d["shL"], shR=d["shR"], pads=[tuple(q) for q in d["pads"]], tun=np.flatnonzero(tun), discs=disc, bri=np.flatnonzero(d["bridge"] > 0), looks=P[i])


def forest(x, z, h, level):
    """Canopy cover 0..1. Farm fields on the gentle plateau, grassy balds on some high tops, forest everywhere else."""
    far, e = G["far"], 70.0
    q = [far.sample(x + e * a, z + e * b)[0] for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1))]
    slope = np.hypot(q[0] - q[1], q[2] - q[3]) / (2 * e)
    n = br.vnoise(x, z, 900, 21) * 0.6 + br.vnoise(x, z, 260, 22) * 0.3 + br.vnoise(x, z, 60, 23) * 0.15
    farm = ss(0.24, 0.08, slope) * ss(1250, 1000, h) * ss(0.02, 0.22, n + 0.12)
    crest = h - sum(q) / 4
    bald = ss(1560, 1700, h) * ss(0.12, 0.35, n + np.clip(crest, -4, 8) * 0.03)
    c = 1 - np.maximum(farm, bald)
    for cx, cz, r in G["discs"]:
        if cx + r > x.min() and cx - r < x.max() and cz + r > z.min() and cz - r < z.max():
            c = np.minimum(c, ss(0.8, 1.15, np.hypot(x - cx, z - cz) / r + 0.12 * br.vnoise(x, z, 18, 9)))
    return c


_ground = br.ground


def ground(x, z, level):
    h, wet, gravel, d, dr = _ground(x, z, level)
    cell = br.CELL0 * 2 ** level
    edge = 5.5 + 2.5 * br.vnoise(x, z, 37, 51) + 1.2 * br.vnoise(x, z, 11, 52)
    P, Y, T = G["realP"], G["Y"], G["T"]
    near = lambda t, reach: t[(P[t, 0] > x.min() - reach) & (P[t, 0] < x.max() + reach) & (P[t, 1] > z.min() - reach) & (P[t, 1] < z.max() + reach)]
    clear = ss(edge, edge + 3.0, np.where(d < 500, d, 1e3) - max(cell - 6, 0) * 0.6)
    b = near(G["bri"], 30)
    if len(b):
        # Forest floor, not lawn, right up to and under a bridge.
        q = np.sqrt(((x[..., None] - P[b, 0]) ** 2 + (z[..., None] - P[b, 1]) ** 2).min(-1))
        clear = np.where(q < 26, np.where(q < G["half"] + 2.2, 0.33, ss(1.5, 3.5, d)), clear)
    wet = wet * clear
    # Verges are mown grass; bare gravel only at the overlooks.
    keep = np.full(x.shape, 0.12)
    for cx, cz in G["looks"]:
        if cx + 60 > x.min() and cx - 60 < x.max() and cz + 60 > z.min() and cz - 60 < z.max():
            keep = np.maximum(keep, ss(48, 36, np.hypot(x - cx, z - cz)))
    gravel = gravel * keep
    t = G["tun"]
    t = near(t, 40 + cell)
    if len(t):
        dx, dz = x[..., None] - P[t, 0], z[..., None] - P[t, 1]
        q = (dx * dx + dz * dz).argmin(-1)
        i = t[q]
        ax, az = x - P[i, 0], z - P[i, 1]
        al, u = ax * T[i, 0] + az * T[i, 1], np.abs(-ax * T[i, 1] + az * T[i, 0])
        tun = np.zeros(len(P) + 80, bool); tun[G["tun"]] = True
        k = int(math.ceil(cell * 1.45 / STEP)) + 1            # stay this many stations clear of the open road
        deep = tun[i] & tun[np.maximum(i - k, 0)] & tun[i + k] & (np.abs(al) <= STEP * 1.5)
        roof = Y[i] + ROOF + 1.2 - np.maximum(u - 8, 0) * 0.9
        h = np.where(deep & (u < 30), np.maximum(h, roof), h)
    return h, wet, gravel, d, dr


br.wetness_of = forest
br.ground = ground


def keys():
    G["P"], hold = G["realP"], G["P"]
    want = [br.tile_keys(l) for l in range(br.LEVELS)]
    G["P"] = hold
    for l in range(br.LEVELS - 1):
        up = {(i >> 1, j >> 1) for i, j in want[l]}
        want[l + 1] |= up
        want[l] = {(2 * i + a, 2 * j + b) for i, j in up for a in (0, 1) for b in (0, 1)}
    out = []
    for l in range(br.LEVELS):
        # Morton-ish order keeps each worker on neighbouring elevation tiles.
        size = 2 ** (br.LEVELS - 1 - l)
        out += sorted(((l, i, j) for i, j in want[l]), key=lambda q: (q[1] // size, q[2] // size, q[0], q[1], q[2]))
    return want, out


def tiles(k, n):
    t0 = time.time()
    setup()
    want, ks = keys()
    if k == 0:
        print("terrain tiles per level %s, total %d" % ([len(q) for q in want], len(ks)))
    ks = ks[len(ks) * k // n:len(ks) * (k + 1) // n]
    idx, off = [], 0
    with get_context("fork").Pool(5) as pool, open(os.path.join(RAW, "br_part_%d.bin" % k), "wb") as f:
        for (l, i, j), t in pool.imap(br.make_tile, ks, 24):
            f.write(t[3])
            idx.append((l, i, j, off, len(t[3]), t[0], int(math.floor(t[1] * 10)), int(t[2] * 10) + 1))
            off += len(t[3])
    np.save(os.path.join(RAW, "br_part_%d.npy" % k), np.array(idx, "<i4"))
    print("slice %d/%d: %d tiles, %.1f MB, %.0f s" % (k, n, len(ks), off / 1e6, time.time() - t0))


def pack(n):
    off, all_idx = 0, []
    with open(os.path.join(OUT, "tiles.bin"), "wb") as f:
        for k in range(n):
            data = open(os.path.join(RAW, "br_part_%d.bin" % k), "rb").read()
            i = np.load(os.path.join(RAW, "br_part_%d.npy" % k))
            i[:, 3] += off
            off += len(data)
            f.write(data)
            all_idx.append(i)
    idx = np.concatenate(all_idx)
    idx.astype("<i4").tofile(os.path.join(OUT, "tiles.idx"))
    np.zeros(0, "<i4").tofile(os.path.join(OUT, "trees.idx"))     # plants are scattered at run time
    print("packed %d tiles, %.1f MB" % (len(idx), off / 1e6))


def far():
    """Regional height (m) and smoothed valley floor (m) on a 128 m grid, as half floats, zlib."""
    d = np.load(os.path.join(RAW, "br_plan.npz"))
    P = d["P"]
    cell, m = 128.0, 90000.0
    x0, z0 = math.floor((P[:, 0].min() - m) / 1024) * 1024, math.floor((P[:, 1].min() - m) / 1024) * 1024
    w, h = int((P[:, 0].max() + m - x0) / cell) // 8 * 8, int((P[:, 1].max() + m - z0) / cell) // 8 * 8
    dem = Dem(Lambert(ORIGIN), 10)
    H = np.zeros((h, w), np.float32)
    x = x0 + (np.arange(w) + 0.5) * cell
    for a in range(0, h, 64):
        X, Z = np.meshgrid(x, z0 + (np.arange(a, min(a + 64, h)) + 0.5) * cell)
        v, ok = dem.sample(X, Z)
        H[a:a + 64] = np.where(ok, np.maximum(v, 0), 0)
    q = 8                                        # valley floor: low percentile in 1 km blocks, spread and blurred
    B = H[:h // q * q, :w // q * q].reshape(h // q, q, w // q, q).min((1, 3))
    for _ in range(3):
        c = np.pad(B, 1, mode="edge")
        B = np.minimum.reduce([c[1:-1, 1:-1], c[:-2, 1:-1], c[2:, 1:-1], c[1:-1, :-2], c[1:-1, 2:]])
    for _ in range(14):
        c = np.pad(B, 1, mode="edge")
        B = (c[1:-1, 1:-1] * 4 + c[:-2, 1:-1] + c[2:, 1:-1] + c[1:-1, :-2] + c[1:-1, 2:]) / 8
    data = zlib.compress(H.astype("<f2").tobytes(), 6)
    floor = zlib.compress(B.astype("<f2").tobytes(), 6)
    open(os.path.join(OUT, "far.bin"), "wb").write(data + floor)
    json.dump({"x0": x0, "z0": z0, "cell": cell, "w": w, "h": h, "bytes": len(data), "floor_w": w // q, "floor_h": h // q, "floor_bytes": len(floor)}, open(os.path.join(OUT, "far.json"), "w"))
    print("far heights %d x %d, %.1f MB, %.0f..%.0f m" % (w, h, (len(data) + len(floor)) / 1e6, H.min(), H.max()))


NPS = []
if __name__ == "__main__":
    src = open(os.path.join(HERE, "centreline.py")).read()
    NPS = eval(src[src.index("NPS = [") + 6:src.index("]\n", src.index("NPS = [")) + 1])
    a = sys.argv[1:]
    {"plan": plan, "tiles": lambda: tiles(int(a[1]), int(a[2])), "pack": lambda: pack(int(a[1])), "far": far}[a[0]]()
