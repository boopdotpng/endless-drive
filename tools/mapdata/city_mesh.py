"""Mesh, collision and prop baking for build_city.py (the "geo" stage)."""
import json, math, multiprocessing, os, pickle, struct
import compression.zstd as zstd
from collections import defaultdict
import numpy as np
import shapely, shapely.affinity
from shapely import STRtree
from shapely.geometry import LineString, MultiPoint, Point, Polygon, box
from shapely.ops import unary_union

TILE = 256.0; CELL = 128.0                   # visual tile, collision cell
CURB = 0.14; SOLID = 2.8                     # curb height; decks lower than SOLID are walled down to the ground
DECK = 0.8                                   # deck thickness

# ------------------------------------------------------------------ containers
class Soup:
    """Collects triangles per tile and surface name."""
    def __init__(s): s.d = defaultdict(list)
    def add(s, name, P, N, UV=None, UV2=None, C=None, key=None):
        """P (n,3,3) map metres; N (n,3) or (n,3,3); winding is fixed to match N."""
        P = np.asarray(P, float)
        if len(P) == 0: return
        N = np.asarray(N, float)
        if N.ndim == 1: N = np.broadcast_to(N, (len(P), 3))
        if N.ndim == 2: N = np.repeat(N[:, None], 3, 1)
        g = np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0]); flip = (g * N[:, 0]).sum(1) > 0
        ok = (g ** 2).sum(1) > 1e-10
        o = np.where(flip[:, None], [0, 2, 1], [0, 1, 2]); r = np.arange(len(P))[:, None]
        take = lambda a, w: None if a is None else np.asarray(np.broadcast_to(a, (len(P), 3, w)), float)[r, o][ok]
        if key is None:
            c = P.mean(1); key = np.stack([np.floor(c[:, 0] / TILE), np.floor(c[:, 2] / TILE)], 1)
        else: key = np.broadcast_to(key, (len(P), 2))
        s.d[name].append((key[ok].astype(int), P[r, o][ok], N[ok], take(UV, 2), take(UV2, 2), take(C, 4)))
    def tiles(s):
        """{(tx, tz): {name: (P, N, UV, UV2, C)}}"""
        out = defaultdict(dict)
        for name, L in s.d.items():
            K = np.concatenate([l[0] for l in L]); arr = [None if L[0][i] is None else np.concatenate([l[i] for l in L]) for i in range(1, 6)]
            code = K[:, 0] * 100000 + K[:, 1]; o = np.argsort(code, kind="stable"); code = code[o]
            cut = np.nonzero(np.diff(code))[0] + 1
            for seg in np.split(o, cut):
                out[tuple(K[seg[0]].tolist())][name] = [None if a is None else a[seg] for a in arr]
        return out

def weld(P, N, UV, UV2, C, org):
    """Indexed arrays from a soup, positions relative to the tile corner."""
    n = len(P) * 3
    V = np.round((P - org).reshape(n, 3), 3).astype("<f4"); N = np.round(N.reshape(n, 3), 2).astype("<f4")
    cols = [V, N] + [np.round(a.reshape(n, -1), 3).astype("<f4") for a in (UV, UV2, C) if a is not None]
    M = np.concatenate(cols, 1) + 0.0
    _, first, inv = np.unique(M.view("V%d" % (M.shape[1] * 4)).ravel(), return_index=True, return_inverse=True)
    order = np.argsort(first); rank = np.empty_like(order); rank[order] = np.arange(len(order))
    keep = first[order]
    return [V[keep], N[keep]] + [None if a is None else np.round(a.reshape(n, -1)[keep], 3).astype("<f4") for a in (UV, UV2, C)] + [rank[inv].astype("<i4")]

class Pack:
    """One file: zstd blobs of named arrays. Index json maps key -> [offset, packed, raw]."""
    def __init__(s, path): s.path = path; s.f = open(path + ".tmp", "wb"); s.idx = {}
    def put(s, key, arrays):
        b = bytearray(struct.pack("<I", len(arrays)))
        for name, a in arrays.items():
            a = np.ascontiguousarray(a); nb = name.encode(); raw = a.tobytes()
            b += struct.pack("<I", len(nb)) + nb + b"\0" * (-len(nb) % 4) + struct.pack("<I", len(raw)) + raw + b"\0" * (-len(raw) % 4)
        z = zstd.compress(bytes(b), 9); s.idx[key] = [s.f.tell(), len(z), len(b)]; s.f.write(z)
    def close(s):
        s.f.close(); t = json.dumps(s.idx, separators=(",", ":")); os.replace(s.path + ".tmp", s.path + ".bin"); open(s.path + ".json", "w").write(t)      # a running game keeps the old file
        return os.path.getsize(s.path + ".bin")

def surf(arrays, name, S, org):
    V, N, UV, UV2, C, I = weld(*S, org)
    for k, a in (("v", V), ("n", N), ("u", UV), ("w", UV2), ("c", C), ("i", I)):
        if a is not None: arrays[name + "." + k] = a

def triangulate(polys):
    """(owner index, (n,3,2) triangles) for an array of polygons."""
    if len(polys) == 0: return np.zeros(0, int), np.zeros((0, 3, 2))
    t = shapely.constrained_delaunay_triangles(polys); parts, ix = shapely.get_parts(t, return_index=True)
    if len(parts) == 0: return np.zeros(0, int), np.zeros((0, 3, 2))
    c = shapely.get_coordinates(parts).reshape(-1, 4, 2)[:, :3]
    return ix, c

def flat_parts(geoms, min_area):
    """Explode to polygons: (polygons, owner)."""
    p, ix = shapely.get_parts(geoms, return_index=True); p2, i2 = shapely.get_parts(p, return_index=True)
    m = (shapely.get_type_id(p2) == 3) & (shapely.area(p2) > min_area)
    return p2[m], ix[i2][m]

# ------------------------------------------------------------------ road graph
def build_chains(D):
    ways, X = D["ways"], D["X"]; arms = defaultdict(list)
    for wi, w in enumerate(ways):
        s = w["s"]
        for k, n in enumerate(s):
            if k + 1 < len(s): arms[n].append((wi, k, 1))
            if k: arms[n].append((wi, k, -1))
    def flow(n):                              # degree-2 node where one-way direction breaks
        (a, _, da), (b, _, db) = arms[n]
        A, B = ways[a], ways[b]
        return A["one"] != B["one"] or (A["one"] and da == db)
    keyn = {n for n, a in arms.items() if len(a) != 2 or flow(n)}
    used = set(); chains = []
    def walk(n, arm):
        wi, k, d = arm; S = [n]; E = []
        while True:
            s = ways[wi]["s"]; e = (wi, min(k, k + d))
            if e in used: break
            used.add(e); k += d; m = s[k]; S.append(m); E.append((wi, d))
            if m in keyn or m == n: break
            nxt = [a for a in arms[m] if not (a[0] == wi and a[1] == k and a[2] == -d)]
            if len(nxt) != 1: break
            wi, k, d = nxt[0]
        return S, E
    for pool in (sorted(keyn), sorted(arms)):
        for n in pool:
            for a in arms[n]:
                if (a[0], min(a[1], a[1] + a[2])) in used: continue
                S, E = walk(n, a)
                if len(S) < 2: continue
                w = ways[E[0][0]]
                if w["one"] and E[0][1] < 0: S = S[::-1]; E = [(x, -d) for x, d in E[::-1]]
                chains.append(dict(s=S, e=E))
    for c in chains:
        P = X[c["s"]]; d = np.hypot(*np.diff(P, axis=0).T); c["t"] = np.concatenate([[0], np.cumsum(d)]); c["L"] = c["t"][-1]
        w = [ways[i] for i, _ in c["e"]]
        hw = np.array([q["hw"] for q in w]); c["hw"] = np.concatenate([[hw[0]], (hw[1:] + hw[:-1]) / 2, [hw[-1]]])
        c["one"] = w[0]["one"]
        c["n"] = [q["fw"] if q["one"] else 2 * max(1, round((q["fw"] + q["bw"]) / 2)) for q in w]
        c["cls"] = min(q["cls"] for q in w); c["core"] = w[0]["core"]; c["br"] = any(q["br"] for q in w)
    return chains, arms

def at(c, X, t, a=None):
    """Point (and any per-sample array) at distance t along a chain."""
    t = np.clip(t, 0, c["L"]); P = X[c["s"]]
    r = np.stack([np.interp(t, c["t"], P[:, 0]), np.interp(t, c["t"], P[:, 1])], -1)
    return r if a is None else (r, np.interp(t, c["t"], a))

def junctions(D, chains):
    X = D["X"]; ends = defaultdict(list)
    for ci, c in enumerate(chains):
        for e in (0, 1):
            n = c["s"][-e]; q = at(c, X, 10.0 if e == 0 else c["L"] - 10.0); v = q - X[n]
            ends[n].append(dict(c=ci, e=e, d=v / max(np.hypot(*v), 1e-6), hw=float(c["hw"][-e]), t=0.0))
    J = {}
    for n, A in ends.items():
        sq = False
        for a in A:
            for b in A:
                if a is b: continue
                sin = abs(a["d"][0] * b["d"][1] - a["d"][1] * b["d"][0]); cos = float(a["d"] @ b["d"])
                if sin > .42 or (cos > 0 and sin > .3): a["t"] = max(a["t"], min((b["hw"] + a["hw"] * abs(cos)) / max(sin, .3), 24) + 1.0); sq = True
        if len(A) >= 3 and sq: J[n] = A
        else:
            for a in A: a["t"] = 0.0
    T = np.zeros((len(chains), 2))
    for n, A in J.items():
        for a in A: T[a["c"], a["e"]] = max(a["t"], 1.0)
    for ci, c in enumerate(chains):
        s = T[ci].sum()
        if s > .8 * c["L"]: T[ci] *= .8 * c["L"] / s
        c["trim"] = T[ci]
    for n, A in J.items():
        for a in A: a["t"] = float(T[a["c"], a["e"]])
    return J, ends

class Lift:
    """Height above terrain anywhere on a road, averaged over nearby samples at the same level."""
    def __init__(s, D):
        hot = np.nonzero(D["h"] > 0)[0]; near = STRtree(shapely.points(D["X"][hot]))
        i, _ = near.query(shapely.points(D["X"]), predicate="dwithin", distance=30.0)
        s.i = np.unique(i); s.X = D["X"][s.i]; s.h = D["h"][s.i]; s.tree = STRtree(shapely.points(s.X)); s.deg = np.array([sum(D["nb"][int(k)].values()) / 2 for k in s.i])
    def __call__(s, P, ref):
        P = np.asarray(P, float); out = np.zeros(len(P))
        if len(P) == 0: return out
        a, b = s.tree.query(shapely.points(P), predicate="dwithin", distance=16.0)
        g = np.exp(-((P[a] - s.X[b]) ** 2).sum(1) / 50) * s.deg[b]; out = np.array(ref, float)
        for _ in range(4):                    # mean shift: neighbours that start at slightly different levels settle on the same one
            w = g * np.clip(1 - ((s.h[b] - out[a]) / 3.0) ** 2, 0, None) ** 2; W = np.bincount(a, w, len(P)); ok = W > 1e-9; out[ok] = np.bincount(a, w * s.h[b], len(P))[ok] / W[ok]
        return np.maximum(out - .02, 0)

# ------------------------------------------------------------------ road surface
def road_pieces(D, chains, J, ends, patches=()):
    """Non-overlapping polygons that tile every road surface, with paint coordinates."""
    X, h, ways = D["X"], D["h"], D["ways"]; Q = []
    for ci, c in enumerate(chains):
        t0, t1 = c["trim"][0], c["L"] - c["trim"][1]
        hs = h[c["s"]]; cut = [t0]; last = None
        for k in range(1, len(c["s"]) - 1):
            t = c["t"][k]
            if t <= t0 + 1.0 or t >= t1 - 1.0: continue
            straight = c["e"][k - 1][0] == c["e"][k][0] and hs[k] == 0
            if straight:
                a, b, e = X[c["s"][k - 1]], X[c["s"][k]], X[c["s"][k + 1]]; u, v = b - a, e - b
                straight = abs(u[0] * v[1] - u[1] * v[0]) < .02 * np.hypot(*u) * np.hypot(*v)
            if straight and c["t"][k + 1] - cut[-1] < 13: continue
            cut.append(t)
        cut.append(t1); cut = np.array(cut)
        P, hq = at(c, X, cut, hs); hw = np.interp(cut, c["t"], c["hw"])
        a, b = at(c, X, cut - 1.5), at(c, X, cut + 1.5); T = b - a; T /= np.maximum(np.hypot(T[:, 0], T[:, 1]), 1e-6)[:, None]
        R = np.stack([-T[:, 1], T[:, 0]], 1); Lp, Rp = P - R * hw[:, None], P + R * hw[:, None]
        mid = np.searchsorted(c["t"], (cut[1:] + cut[:-1]) / 2) - 1
        for k in range(len(cut) - 1):
            Q.append((c["cls"] * 1000 - int(hw[k] * 10), ci, int(mid[k]), (Lp[k], Rp[k], Rp[k + 1], Lp[k + 1]), (P[k], P[k + 1]), (cut[k], cut[k + 1]), (hw[k], hw[k + 1]), (hq[k], hq[k + 1])))
    Q.sort(key=lambda q: q[0])
    G = np.array([q[3] for q in Q]); polys = shapely.polygons(np.concatenate([G, G[:, :1]], 1))
    inv = ~shapely.is_valid(polys); polys[inv] = shapely.convex_hull(polys[inv])
    jp, jh, jn = [], [], []
    for n, A in J.items():
        pts = [X[n]]
        for a in A:
            c = chains[a["c"]]; t = a["t"] if a["e"] == 0 else c["L"] - a["t"]; p = at(c, X, t); d = at(c, X, t + 1.5) - at(c, X, t - 1.5); d /= max(np.hypot(*d), 1e-6)
            r = np.array([-d[1], d[0]]); hw = float(np.interp(t, c["t"], c["hw"])); pts += [p + r * hw, p - r * hw]
        q = MultiPoint(pts).convex_hull; jp.append(q.buffer(1.2, quad_segs=2) if h[n] > 0 else q); jh.append(h[n]); jn.append(n)
    # Gores: the wedge between ramps that split without an intersection. Lowest priority, so it only fills gaps.
    gp, gh = [], []
    for n, A in ends.items():
        if len(A) == 1:                        # dead end: a turning circle
            c = chains[A[0]["c"]]; t = min(2.0, c["L"] / 2); gp.append(Point(*at(c, X, t if A[0]["e"] == 0 else c["L"] - t)).buffer(9.0, quad_segs=5)); gh.append(h[n])
        if n in J or len(A) < 3: continue
        for i, a in enumerate(A):
            for b in A[i + 1:]:
                if abs(a["d"] @ b["d"]) < .7: continue      # diverging pair, or a taper between unequal widths
                pts = []
                for q in (a, b):
                    c = chains[q["c"]]
                    for t in (1.0, min(13.0, c["L"] * .6)):
                        t = t if q["e"] == 0 else c["L"] - t; p = at(c, X, t); d = at(c, X, t + 1.5) - at(c, X, t - 1.5); d /= max(np.hypot(*d), 1e-6); r = np.array([-d[1], d[0]]); hw = float(np.interp(t, c["t"], c["hw"])) - .1; pts += [p + r * hw, p - r * hw]
                g = MultiPoint(pts).convex_hull
                if g.geom_type == "Polygon": gp.append(g); gh.append(h[n])
    for g, hh in patches: gp.append(g); gh.append(hh)
    j = len(jp); allp = np.concatenate([np.array(jp, object), polys] + ([np.array(gp, object)] if gp else [])); href = np.concatenate([np.array(jh), [sum(q[7]) / 2 for q in Q], gh])
    # Earlier polygons win; later ones give way where they share a level.
    t = STRtree(allp); a, b = t.query(allp, predicate="intersects"); m = (b < a) & (np.abs(href[a] - href[b]) < 1.7); a, b = a[m], b[m]
    ar = shapely.area(shapely.intersection(allp[a], allp[b])); m = ar > .02; a, b = a[m], b[m]
    o = np.argsort(a, kind="stable"); a, b = a[o], b[o]; own, st = np.unique(a, return_index=True)
    out = allp.copy()
    cutters = np.array([unary_union(allp[g]) for g in np.split(b, st[1:])], object)
    out[own] = shapely.difference(allp[own], cutters)
    touched = np.zeros(len(allp), bool); touched[own] = True; touched[:j] = True
    return dict(Q=Q, polys=allp, out=out, touched=touched, href=href, nj=j, ng=len(gp), jn=jn, tree=t)

def emit_roads(D, chains, R, lift, HF, S, C):
    X = D["X"]; Q = R["Q"]; nj = R["nj"]; polys, own = flat_parts(R["out"], .03)
    powner = own; ix, T = triangulate(polys); pix = ix; own = own[ix]
    # Frame of each quad for paint coordinates.
    n = len(R["polys"]); A = np.zeros((n, 2)); Dv = np.zeros((n, 2)); V0 = np.zeros(n); Hr = np.zeros((n, 2)); Ln = np.ones(n); Hw = np.zeros(n); lanes = np.ones(n); one = np.zeros(n)
    for k, q in enumerate(Q):
        i = nj + k; d = q[4][1] - q[4][0]; l = max(np.hypot(*d), 1e-6); A[i] = q[4][0]; Dv[i] = d / l; Ln[i] = l; V0[i] = q[5][0]; Hr[i] = q[7]; Hw[i] = min(q[6]); lanes[i] = chains[q[1]]["n"][q[2]]; one[i] = chains[q[1]]["one"]
    plain = np.ones(n, bool); plain[nj:n - R["ng"]] = False; Hr[plain] = R["href"][plain, None]; Hw[plain] = 8
    f = T.reshape(-1, 2); o = np.repeat(own, 3); r = f - A[o]; along = (r * Dv[o]).sum(1); across = r[:, 1] * Dv[o][:, 0] - r[:, 0] * Dv[o][:, 1]
    ref = Hr[o, 0] + (Hr[o, 1] - Hr[o, 0]) * np.clip(along / Ln[o], 0, 1)
    hs = lift(f, ref); y = HF(f[:, 0], f[:, 1]) + hs
    P = np.stack([f[:, 0], y, f[:, 1]], 1).reshape(-1, 3, 3)
    g = np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0]); g *= np.sign(g[:, 1:2]) + (g[:, 1:2] == 0); N = g / np.maximum(np.linalg.norm(g, axis=1), 1e-9)[:, None]
    UV = np.stack([across, V0[o] + along], 1).reshape(-1, 3, 2); UV2 = np.stack([Hw[o], lanes[o]], 1).reshape(-1, 3, 2)
    col = np.stack([one[o], plain[o].astype(float), 0 * one[o], 1 + 0 * one[o]], 1).reshape(-1, 3, 4)
    S.add("road", P, N, UV, UV2, col)
    # Collision: the same pieces grown by a few centimetres, so no wheel finds a slit between two of them.
    deck = np.unique(pix[hs.reshape(-1, 3).max(1) > 0]); gp, go = flat_parts(shapely.buffer(polys[deck], .05, join_style="mitre", mitre_limit=2, quad_segs=1), .01); gi, gt = triangulate(gp); f2 = gt.reshape(-1, 2); o2 = np.repeat(powner[deck[go[gi]]], 3)
    a2 = ((f2 - A[o2]) * Dv[o2]).sum(1); r2 = Hr[o2, 0] + (Hr[o2, 1] - Hr[o2, 0]) * np.clip(a2 / Ln[o2], 0, 1); G = np.stack([f2[:, 0], HF(f2[:, 0], f2[:, 1]) + lift(f2, r2), f2[:, 1]], 1).reshape(-1, 3, 3); C.add("deck", G, [0, 1., 0], key=ckey(G))
    # Underside of open decks.
    opn = (np.minimum(Hr[own, 0], Hr[own, 1]) >= SOLID)
    U = P[opn].copy(); U[..., 1] -= DECK; S.add("concrete", U, [0, -1, 0])
    R["min_h"] = np.minimum(Hr[:, 0], Hr[:, 1]); R["max_h"] = Hr.max(1); R["Hr"] = Hr
    return polys, powner

def uncovered(lanes, R, HF):
    """Pieces of lane that leave the paved area: [(polygon, height above ground)]. They become extra pavement."""
    q = lanes["points"].astype(float); st = lanes["start"]; keep = np.nonzero(lanes["chain"] < 0)[0]
    L = shapely.buffer(np.array([shapely.LineString(q[st[i]:st[i + 1]][:, [0, 2]]) for i in keep], object), 1.25, cap_style="flat", quad_segs=2); h = np.array([(q[st[i]:st[i + 1], 1] - HF(q[st[i]:st[i + 1], 0], q[st[i]:st[i + 1], 2])).mean() for i in keep])
    a, b = R["tree"].query(L, predicate="intersects"); m = np.abs(R["href"][b] - h[a]) < 2; a, b = a[m], b[m]; o = np.argsort(a, kind="stable"); a, b = a[o], b[o]; own, s0 = np.unique(a, return_index=True); out = []
    for i, g in zip(own, np.split(b, s0[1:])):
        d = shapely.difference(L[i], unary_union(R["polys"][g]))
        if d.area > .15:
            for p in shapely.get_parts(d):
                if p.geom_type == "Polygon" and p.area > .1: out.append((p.buffer(.3, join_style=2), float(h[i])))
    return out

def fit_columns(chains, X, cols):
    """Fewer lanes where pillars stand in the street, so that none of them stands in a lane."""
    if not len(cols): return 0
    t = STRtree(shapely.points(cols)); n = 0
    for c in chains:
        line = LineString(X[c["s"]]); k = t.query(line, predicate="dwithin", distance=float(c["hw"].max()) + .5)
        if len(k) < 2: continue
        lat = []
        for i in k:
            s = line.project(Point(*cols[i])); d = at(c, X, s + 1.5) - at(c, X, s - 1.5); d /= max(np.hypot(*d), 1e-6); lat.append(((cols[i] - at(c, X, s)) @ np.array([-d[1], d[0]]), float(np.interp(s, c["t"], c["hw"]))))
        lat = np.array(lat); best = None
        for m in range(max(c["n"]), 0, -1):
            if not c["one"] and m % 2: continue
            lw = np.minimum(3.75, 2 * lat[:, 1] / m); x = (np.arange(m) + .5 - m / 2)[None] * lw[:, None]; bad = (np.abs(x - lat[:, :1]).min(1) < 1.45).mean()
            if best is None or bad < best[0] - .02: best = (bad, m)
        c["n"] = [min(v, best[1]) for v in c["n"]]; n += 1
    return n

def ckey(P):
    c = P.mean(1) if P.ndim == 3 else P; return np.stack([np.floor(c[:, 0] / CELL), np.floor(c[:, 2] / CELL)], 1)

def quads(P):                                 # (n,4,3) -> triangles
    return np.concatenate([P[:, [0, 1, 2]], P[:, [0, 2, 3]]])

def emit_edges(D, chains, R, lift, HF, S, C, lanes):
    """Barriers, deck sides, retaining walls and end caps along raised roads."""
    X = D["X"]; nj = R["nj"]; E = []         # a, b (ccw around the road so the outside is on the left), href a, b
    for k, q in enumerate(R["Q"]):
        if max(q[7]) < .06: continue
        l0, r0, r1, l1 = q[3]; E.append((r0, r1, q[7][0], q[7][1], k + nj)); E.append((l1, l0, q[7][1], q[7][0], k + nj))
    for i in list(range(nj)) + list(range(len(R["polys"]) - R["ng"], len(R["polys"]))):
        if R["href"][i] < .06 or R["polys"][i].geom_type != "Polygon": continue
        c = np.array(shapely.geometry.polygon.orient(R["polys"][i], -1).exterior.coords)
        # orient -1 = clockwise in x,z(up = +z) terms; outside test below fixes the sign.
        for a, b in zip(c, c[1:]):
            m = max(1, int(np.hypot(*(b - a)) // 7))
            for s in range(m): E.append((a + (b - a) * s / m, a + (b - a) * (s + 1) / m, R["href"][i], R["href"][i], i))
    # Split into about 3 m pieces so walls stop cleanly where another road joins.
    e2 = []
    for a, b, ha, hb, i in E:
        l = np.hypot(*(b - a)); m = max(1, round(l / 3)) if l > .05 else 0
        for s in range(m): e2.append((a + (b - a) * s / m, a + (b - a) * (s + 1) / m, ha + (hb - ha) * s / m, ha + (hb - ha) * (s + 1) / m, i))
    A = np.array([e[0] for e in e2]); B = np.array([e[1] for e in e2]); ha = np.array([e[2] for e in e2]); hb = np.array([e[3] for e in e2]); own = np.array([e[4] for e in e2])
    d = B - A; d /= np.hypot(d[:, 0], d[:, 1])[:, None]; out = np.stack([-d[:, 1], d[:, 0]], 1); M = (A + B) / 2
    ins = shapely.contains(R["polys"][own], shapely.points(M + out * .05)); out[ins] *= -1
    t, p = R["tree"].query(shapely.points(M + out * .45), predicate="intersects")
    same = (p != own[t]) & (np.abs(R["href"][p] - (ha[t] + hb[t]) / 2) < 2.4); hit = np.zeros(len(A), bool); hit[t[same]] = True
    # Also open where the edge itself lies inside a neighbour.
    t, p = R["tree"].query(shapely.points(M - out * .3), predicate="intersects"); same = (p != own[t]) & (np.abs(R["href"][p] - (ha[t] + hb[t]) / 2) < 2.4)
    t2, p2 = R["tree"].query(shapely.points(M + out * 1.2), predicate="intersects"); s2 = (p2 != own[t2]) & (np.abs(R["href"][p2] - (ha[t2] + hb[t2]) / 2) < 2.4)
    far = np.zeros(len(A), bool); far[t2[s2]] = True; hit[t[same][far[t[same]]]] = True
    k = ~hit; A, B, ha, hb, out, own = A[k], B[k], ha[k], hb[k], out[k], own[k]
    sa, sb = lift(A - out * .02, ha), lift(B - out * .02, hb)
    k = np.maximum(sa, sb) > .05; A, B, sa, sb, out, own = A[k], B[k], sa[k], sb[k], out[k], own[k]
    ga, gb = HF(A[:, 0], A[:, 1]), HF(B[:, 0], B[:, 1]); ya, yb = ga + sa, gb + sb
    # Never across a lane.
    q = lanes["points"].astype(float); last = lanes["start"][1:] - 1; m = np.ones(len(q), bool); m[last] = False; i = np.nonzero(m)[0]; seg = shapely.linestrings(np.stack([q[i][:, [0, 2]], q[i + 1][:, [0, 2]]], 1))
    e, l = STRtree(seg).query(shapely.linestrings(np.stack([A, B], 1)), predicate="dwithin", distance=.9); m = np.abs(q[i[l], 1] - (ya[e] + yb[e]) / 2) < 2.2; k = np.ones(len(A), bool); k[e[m]] = False
    A, B, sa, sb, out, own, ga, gb, ya, yb = [v[k] for v in (A, B, sa, sb, out, own, ga, gb, ya, yb)]
    ra, rb = np.minimum(.85, sa * 2), np.minimum(.85, sb * 2)       # barrier grows out of the ground
    solid = np.minimum(sa, sb) < SOLID
    ba = np.where(solid, ga - .4, ya - DECK); bb = np.where(solid, gb - .4, yb - DECK); W = .28
    Ao, Bo = A + out * W, B + out * W; v = lambda p, y: np.stack([p[:, 0], y, p[:, 1]], 1)
    no = np.stack([out[:, 0], 0 * sa, out[:, 1]], 1)
    q = lambda *c: np.stack(c, 1)
    inner = q(v(A, ya - .05), v(B, yb - .05), v(B, yb + rb), v(A, ya + ra)); top = q(v(A, ya + ra), v(B, yb + rb), v(Bo, yb + rb), v(Ao, ya + ra)); outer = q(v(Ao, ba), v(Bo, bb), v(Bo, yb + rb), v(Ao, ya + ra))
    for g, nn in ((inner, -no), (top, np.broadcast_to([0, 1., 0], no.shape)), (outer, no)): S.add("concrete", quads(g), np.concatenate([nn, nn]))
    tall = np.maximum(ra, rb) > .2; ph = q(v(A, ya - .3), v(B, yb - .3), v(B, yb + 1.3), v(A, ya + 1.3))[tall]; C.add("wall", quads(ph), np.concatenate([-no[tall]] * 2), key=ckey(quads(ph)))
    # The same faces seen from below, so nothing can drive in under a ramp.
    lo = (np.maximum(sa, sb) > .3) & solid; ph = q(v(Ao, ba), v(Bo, bb), v(Bo, yb), v(Ao, ya))[lo]; C.add("wall", quads(ph), np.concatenate([no[lo]] * 2), key=ckey(quads(ph)))
    # End caps where a walled ramp becomes an open deck.
    Hr = R["Hr"]; caps = []
    byc = defaultdict(list)
    for k, q0 in enumerate(R["Q"]): byc[q0[1]].append((q0[5][0], k))
    for L in byc.values():
        L.sort()
        for (_, a), (_, b) in zip(L, L[1:]):
            s, u = (min(R["Q"][a][7]) < SOLID), (min(R["Q"][b][7]) < SOLID)
            if s != u: caps.append((R["Q"][b][3][0], R["Q"][b][3][1], R["Q"][b][7][0], R["Q"][b][4][0] - R["Q"][b][4][1] if s is False else R["Q"][b][4][1] - R["Q"][b][4][0]))
    if caps:
        a = np.array([c[0] for c in caps]); b = np.array([c[1] for c in caps]); hh = np.array([c[2] for c in caps]); nn = np.array([c[3] for c in caps]); nn /= np.hypot(nn[:, 0], nn[:, 1])[:, None]
        g = np.stack([v(a, HF(a[:, 0], a[:, 1]) - .4), v(b, HF(b[:, 0], b[:, 1]) - .4), v(b, HF(b[:, 0], b[:, 1]) + hh - .1), v(a, HF(a[:, 0], a[:, 1]) + hh - .1)], 1)
        n3 = np.stack([nn[:, 0], 0 * hh, nn[:, 1]], 1); S.add("concrete", quads(g), np.concatenate([n3, n3])); C.add("wall", quads(g), np.concatenate([n3, n3]), key=ckey(quads(g)))

def emit_pillars(D, chains, R, HF, S, C, spans):
    """Columns under open decks, kept off every road below."""
    X, h = D["X"], D["h"]; cand = []
    for c in chains:
        hs = h[c["s"]]
        if hs.max() < SOLID + 1.2: continue
        for t in np.arange(14, c["L"] - 6, 26.0):
            p, hh = at(c, X, t, hs)
            if hh < SOLID + 1.2: continue
            if spans is not None and shapely.intersects_xy(spans, *p): continue
            d = at(c, X, t + 2) - at(c, X, t - 2); d /= max(np.hypot(*d), 1e-6); hw = float(np.interp(t, c["t"], c["hw"])); r = np.array([-d[1], d[0]])
            opts = [(0,)] if hw < 5.5 else [(-.62, .62), (0,)]
            for o in opts + [(.8,), (-.8,)]:
                qs = [p + r * hw * k for k in o]
                if not any((R["href"][R["tree"].query(Point(*q).buffer(1.3), predicate="intersects")] < hh - 2).any() for q in qs):
                    for q in qs: cand.append((q, d, hh, min(1.1, .7 + hh * .02)))
                    if len(o) == 2 or hw >= 5.5: cand.append((p, d, hh, -hw * .8))       # crosshead beam
                    break
    bxs = []
    for q, d, hh, s in cand:
        g = float(HF(*q)); r = np.array([-d[1], d[0]])
        if s < 0: bxs.append((q, d, r, .8, -s, g + hh - DECK - 1.0, g + hh - DECK))
        else: bxs.append((q, d, r, s, s, min(g, 0) - 3.0 if g < 3 else g - .3, g + hh - DECK - .9))
    P, N = boxes(bxs); S.add("concrete", P, N); C.add("wall", P, N, key=ckey(P)); return len(bxs)

def boxes(L):
    """[(centre xz, axis u, axis v, half u, half v, y0, y1)] -> triangles, normals (no bottom)."""
    if not L: return np.zeros((0, 3, 3)), np.zeros((0, 3))
    c = np.array([b[0] for b in L], float); u = np.array([b[1] for b in L], float); v = np.array([b[2] for b in L], float); a, b, y0, y1 = [np.array([q[i] for q in L], float) for i in (3, 4, 5, 6)]
    k = lambda su, sv, y: np.stack([c[:, 0] + u[:, 0] * a * su + v[:, 0] * b * sv, y, c[:, 1] + u[:, 1] * a * su + v[:, 1] * b * sv], 1)
    z = 0 * a; nu = np.stack([u[:, 0], z, u[:, 1]], 1); nv = np.stack([v[:, 0], z, v[:, 1]], 1); up = np.stack([z, z + 1, z], 1); P, N = [], []
    for cs, n in ((((1, -1), (1, 1)), nu), (((-1, -1), (-1, 1)), -nu), (((-1, 1), (1, 1)), nv), (((-1, -1), (1, -1)), -nv)):
        P.append(quads(np.stack([k(*cs[0], y0), k(*cs[1], y0), k(*cs[1], y1), k(*cs[0], y1)], 1))); N += [n, n]
    P.append(quads(np.stack([k(-1, -1, y1), k(1, -1, y1), k(1, 1, y1), k(-1, 1, y1)], 1))); N += [up, up]
    return np.concatenate(P), np.concatenate(N)

# ------------------------------------------------------------------ ground
def drape(polys, HF, dy, grid):
    """Clip polygons to a grid, triangulate and lay them on the terrain. Returns (owner, triangles)."""
    b = shapely.bounds(polys); cells, own = [], []
    for i, (x0, z0, x1, z1) in enumerate(b):
        for gx in range(int(math.floor(x0 / grid)), int(math.ceil(x1 / grid))):
            for gz in range(int(math.floor(z0 / grid)), int(math.ceil(z1 / grid))):
                cells.append((gx * grid, gz * grid, gx * grid + grid, gz * grid + grid)); own.append(i)
    own = np.array(own); bx = shapely.box(*np.array(cells).T); q = shapely.intersection(polys[own], bx)
    p, o = flat_parts(q, .02); ix, T = triangulate(p); f = T.reshape(-1, 2)
    P = np.stack([f[:, 0], HF(f[:, 0], f[:, 1]) + dy, f[:, 1]], 1).reshape(-1, 3, 3)
    return own[o[ix]], P, p

_GROUND_JOB = None
def _ground_job(key): return _GROUND_JOB(key)

def emit_ground(D, R, own, polys, HF, S, C, B, tiles):
    low = R["max_h"][own] < .02; solid = R["min_h"][own] < SOLID
    flat = STRtree(polys[low]); deck = STRtree(polys[solid & ~low]); fp, dp = polys[low], polys[solid & ~low]
    land = D["land_u"]; parks = [p for _, p in D["parks"]]; pt = STRtree(parks); bt = STRtree([b[0] for b in B])
    shapely.prepare(land); up = np.array([0, 1., 0]); side, green, fill, curb, basec = [], [], [], [], []
    def one(key):
        tx, tz = key; side, green, fill, curb, basec = [], [], [], [], []
        x0, z0 = tx * TILE, tz * TILE; t = box(x0, z0, x0 + TILE, z0 + TILE); wide = t.buffer(8, join_style=2)
        L = land.intersection(wide)
        if L.is_empty: return None
        a = unary_union(fp[flat.query(wide, predicate="intersects")]).buffer(.02)
        d = unary_union(dp[deck.query(wide, predicate="intersects")])
        closed = a.buffer(2.6, quad_segs=3).buffer(-2.6, quad_segs=3).union(a)
        fl = closed.difference(a).difference(d).intersection(t)
        if not fl.is_empty: fill.append(fl)
        slab = L.difference(closed).difference(d.buffer(.02)).simplify(.03)
        tl = slab.intersection(t)
        if tl.is_empty and closed.is_empty: return None
        i = bt.query(t.buffer(20), predicate="intersects"); near = unary_union([B[k][0] for k in i]).buffer(13, quad_segs=2).union(a.buffer(5, quad_segs=2))
        if not D["core"].intersects(t): near = near.union(a.buffer(46, quad_segs=2))
        pk = pt.query(t, predicate="intersects"); park = unary_union([parks[k] for k in pk])
        grn = tl.intersection(park.union(tl.difference(near))); sw = tl.difference(grn)
        side.append(sw); green.append(grn)
        # Curbs: boundary of the raised slab, except along tile cuts.
        for p in shapely.get_parts(slab):
            if p.geom_type != "Polygon" or p.area < 1: continue
            for r in [p.exterior] + list(p.interiors):
                r = np.array(shapely.segmentize(r, 10).coords); m = (r[1:] + r[:-1]) / 2
                k = (m[:, 0] >= x0) & (m[:, 0] < x0 + TILE) & (m[:, 1] >= z0) & (m[:, 1] < z0 + TILE)
                curb.append(np.concatenate([r[:-1][k], r[1:][k]], 1))
        basec.append(closed.union(d).buffer(1.0).intersection(t))
        return side, green, fill, curb, basec
    global _GROUND_JOB; _GROUND_JOB = one
    with multiprocessing.get_context("fork").Pool(min(10, os.cpu_count() or 4)) as pool:
        for r in pool.map(_ground_job, tiles, chunksize=12):
            if r is None: continue
            for a, b in zip((side, green, fill, curb, basec), r): a.extend(b)
    np_ = lambda L: flat_parts(np.array(L, object), .3)[0]
    sw, gr, fl = np_(side), np_(green), np_(fill)
    _, P, sc = drape(sw, HF, CURB, 32.0); S.add("sidewalk", P, up); C.add("ground", P, up, key=ckey(P)); D["side_polys"] = sw
    _, P, _ = drape(gr, HF, CURB, 32.0); S.add("terrain", P, up); C.add("ground", P, up, key=ckey(P)); D["green_polys"] = gr
    _, P, _ = drape(fl, HF, 0, 16.0); n = len(P); S.add("road", P, up, P[..., [0, 2]] * .5, [8., 1.], [1, 1, 0, 1.])
    e = np.concatenate(curb); a, b = e[:, :2], e[:, 2:]; d = b - a; l = np.hypot(d[:, 0], d[:, 1]); k = l > .02; a, b, d = a[k], b[k], d[k] / l[k][:, None]
    nn = np.stack([-d[:, 1], 0 * d[:, 0], d[:, 0]], 1); m = (a + b) / 2
    # Water edge gets a sea wall, street edge a curb.
    pr = nn[:, [0, 2]]; ins = np.zeros(len(a), bool)
    allslab = STRtree(np.concatenate([sw, gr])); t, _ = allslab.query(shapely.points(m + pr * .06), predicate="intersects"); ins[t] = True; nn[ins] *= -1
    q = m + nn[:, [0, 2]] * 1.0; wet = ~shapely.contains_xy(land, q[:, 0], q[:, 1])
    ha, hb = HF(a[:, 0], a[:, 1]), HF(b[:, 0], b[:, 1]); lo_a, lo_b = np.where(wet, -2.0, ha - .12), np.where(wet, -2.0, hb - .12)
    g = np.stack([np.stack([a[:, 0], lo_a, a[:, 1]], 1), np.stack([b[:, 0], lo_b, b[:, 1]], 1), np.stack([b[:, 0], hb + CURB, b[:, 1]], 1), np.stack([a[:, 0], ha + CURB, a[:, 1]], 1)], 1)
    # High banks lean out into the water as rock instead of standing as a wall.
    high = wet & (np.maximum(ha, hb) > 5.0); vn = defaultdict(lambda: np.zeros(3)); kk = lambda p: (round(p[0], 1), round(p[1], 1))
    for i in np.nonzero(high)[0]: vn[kk(a[i])] += nn[i]; vn[kk(b[i])] += nn[i]
    for i in np.nonzero(high)[0]:
        for c, p, y in ((0, a[i], ha[i]), (1, b[i], hb[i])): v = vn[kk(p)]; v = v / max(np.linalg.norm(v), 1e-6); g[i, c] += v * min(y * .8, 30)
    S.add("sidewalk", quads(g[~high]), np.concatenate([nn[~high]] * 2)); up2 = nn[high] * .75 + [0, .65, 0]; S.add("terrain", quads(g[high]), np.concatenate([up2, up2]))
    # Shore railing keeps the car out of the river; streets stay open.
    # Terrain under the roads: the exact grid the height function uses.
    from build_city import STEP, GX0, GZ0
    bs = np_(basec); bb = shapely.bounds(bs); cells = set(); pre = STRtree(bs)
    for x0, z0, x1, z1 in bb:
        for i in range(int((x0 - GX0) // STEP), int((x1 - GX0) // STEP) + 1):
            for j in range(int((z0 - GZ0) // STEP), int((z1 - GZ0) // STEP) + 1): cells.add((i, j))
    c = np.array(sorted(cells)); bx = shapely.box(GX0 + c[:, 0] * STEP, GZ0 + c[:, 1] * STEP, GX0 + c[:, 0] * STEP + STEP, GZ0 + c[:, 1] * STEP + STEP)
    k = np.unique(pre.query(bx, predicate="intersects")[0]); c = c[k]; x, z = GX0 + c[:, 0] * STEP, GZ0 + c[:, 1] * STEP; s = STEP
    v = lambda dx, dz: np.stack([x + dx, HF(x + dx, z + dz), z + dz], 1)
    tri = np.concatenate([np.stack([v(0, 0), v(s, 0), v(s, s)], 1), np.stack([v(0, 0), v(s, s), v(0, s)], 1)])
    m = tri[:, :, [0, 2]].mean(1); tri = tri[shapely.contains_xy(land.buffer(6), m[:, 0], m[:, 1])]
    C.add("ground", tri, up, key=ckey(tri))
    return len(sw), len(gr)

# ------------------------------------------------------------------ buildings
def hash01(a, b, k=0.0):
    v = np.sin(a * 12.9898 + b * 78.233 + k * 37.719) * 43758.5453; return v - np.floor(v)

def style_of(yr, h, r):
    if yr >= 1990 or (yr == 0 and h > 90): return .82 + .18 * r
    if yr >= 1946: return .42 + .35 * r + (.15 if h > 70 else 0)
    return .02 + .3 * r

TINTS = np.array([[.52, .30, .23], [.44, .27, .21], [.60, .50, .40], [.66, .60, .52], [.38, .33, .30], [.56, .42, .32], [.70, .66, .60]])
GLASS = np.array([[.30, .38, .46], [.24, .30, .38], [.36, .42, .44], [.42, .44, .48], [.20, .26, .30]])

def cut_buildings(B, R, own, polys, HF):
    """Remove road space from footprints; keep an overhead block where a road runs through a building."""
    t = STRtree([b[0] for b in B]); rb = shapely.buffer(polys, .5, quad_segs=1, join_style="mitre", mitre_limit=1.5)
    a, b = t.query(rb, predicate="intersects"); hits = defaultdict(list)
    for r, i in zip(a, b): hits[i].append(r)
    out = []; through = 0
    for i, (p, h, yr) in enumerate(B):
        base = None
        if i in hits:
            c = unary_union(rb[hits[i]]); hr = max(R["href"][own[r]] for r in hits[i]); cut = p.intersection(c)
            if cut.area > 25:
                gy = float(HF(p.centroid.x, p.centroid.y)); clear = hr + 6.2
                if h > clear + 4 and cut.area > 60:
                    through += 1
                    for q in shapely.get_parts(cut):
                        if q.geom_type == "Polygon" and q.area > 20: out.append((q, h, yr, clear))
            p = p.difference(c.buffer(.3))
        for q in shapely.get_parts(p):
            if q.geom_type == "Polygon" and q.area > 14: out.append((q.simplify(.25), h, yr, 0.0))
    return out, through

def solid_walls(polys, HF, C):
    """Collision without a mesh, for places where a hand-made model stands."""
    for p in polys:
        c = np.array(shapely.geometry.polygon.orient(p, 1).exterior.coords); g = float(HF(c[:, 0], c[:, 1]).min()); a, b = c[:-1], c[1:]; v = lambda q, y: np.stack([q[:, 0], np.full(len(q), y), q[:, 1]], 1)
        P = quads(np.stack([v(a, g - 1), v(b, g - 1), v(b, g + 24), v(a, g + 24)], 1)); d = b - a; n = np.stack([d[:, 1], 0 * d[:, 0], -d[:, 0]], 1); C.add("wall", P, np.concatenate([n, n]), key=ckey(P))

def emit_buildings(B, HF, S, C, name="facade", detail=True):
    PW, NW, UW, WW, CW, KW = [], [], [], [], [], []; CP, CN = [], []; roofs, rinfo = [], []
    for p, h, yr, under in B:
        cx, cz = p.centroid.x, p.centroid.y; r1, r2, r3 = float(hash01(cx, cz)), float(hash01(cx, cz, 1)), float(hash01(cx, cz, 2)); st = style_of(yr, h, r1)
        tint = (GLASS[int(r2 * 4.99)] if st > .8 else TINTS[int(r2 * 6.99)]) * (.85 + .3 * r3); tint = np.clip(tint, 0, 1)
        c = np.array(p.exterior.coords)[:-1]; g = HF(c[:, 0], c[:, 1]); gy = float(g.min()); tier = [(p, under, h)]
        if detail and under == 0 and h > 62 and p.area > 700:             # setbacks for tall blocks
            deep = st < .8
            f = (.32 + .2 * r1, .62 + .16 * r3) if deep else (.14 + .1 * r1,)
            q = p; y = 0.0; tier = []
            for fr in f:
                n = q.buffer(-(3.0 + 3.5 * r2) if deep else -(4.0 + 3 * r2), join_style=2).simplify(.5)
                n = max(shapely.get_parts(n), key=lambda s: s.area) if not n.is_empty else n
                if n.is_empty or n.area < max(260, .4 * q.area): break
                tier.append((q, y, h * fr)); y = h * fr; q = n
            tier.append((q, y, h))
        k = (math.floor(cx / TILE), math.floor(cz / TILE)); col = [*tint, max(r3, .01)]
        for q, y0, y1 in tier:
            rings = [q.exterior] + ([i for i in q.interiors if Polygon(i).area > 25] if detail else [])
            for ri, ring in enumerate(rings):  # 0 is the outline, the rest are courtyards (shapely makes a new object per access: never compare with `is`)
                e = np.array(ring.coords); a, b = e[:-1], e[1:]; d = b - a; l = np.hypot(d[:, 0], d[:, 1]); s = np.concatenate([[0], np.cumsum(l)]); m = l > .05; a, b, d, l, s0 = a[m], b[m], d[m], l[m], s[:-1][m]
                ccw = ring.is_ccw; o = np.stack([d[:, 1], 0 * l, -d[:, 0]], 1) / l[:, None] * (1 if ccw else -1)
                if ri > 0: o = -o
                n = len(a); lo = (gy - 1.2 if y0 == 0 else gy + y0); hi = gy + y1
                P = np.empty((n, 4, 3)); P[:, 0] = np.stack([a[:, 0], np.full(n, lo), a[:, 1]], 1); P[:, 1] = np.stack([b[:, 0], np.full(n, lo), b[:, 1]], 1); P[:, 2] = P[:, 1]; P[:, 3] = P[:, 0]; P[:, 2:, 1] = hi
                U = np.empty((n, 4, 2)); sg = -1 if ccw == (ri == 0) else 1; tot = s[-1] if sg < 0 else 0      # U grows to the viewer's right, so shop lettering reads
                U[:, 0, 0] = U[:, 3, 0] = tot + sg * s0; U[:, 1, 0] = U[:, 2, 0] = tot + sg * (s0 + l); U[:, :2, 1] = lo - gy; U[:, 2:, 1] = hi - gy
                PW.append(P); NW.append(np.repeat(o[:, None], 4, 1)); UW.append(U); WW.append(np.full((n, 4, 2), (h, st))); CW.append(np.full((n, 4, 4), col)); KW.append(np.full((n, 2), k))
                if C is not None and y0 < 12:
                    Pc = P.copy(); Pc[:, 2:, 1] = np.minimum(hi, gy + max(y0 + 6, 24)); CP.append(Pc); CN.append(o)
            roofs.append(q if detail else Polygon(q.exterior)); rinfo.append((gy + y1, y1, h, *col, *k))
            if y0 > 0 and under: roofs.append(q); rinfo.append((-(gy + y0), y0, h, *col, *k))
    PW, NW, UW, WW, CW, KW = map(np.concatenate, (PW, NW, UW, WW, CW, KW))
    tri = lambda Q: np.concatenate([Q[:, [0, 1, 2]], Q[:, [0, 2, 3]]]); S.add(name, tri(PW), tri(NW), tri(UW), tri(WW), tri(CW), key=np.concatenate([KW, KW]))
    if C is not None: Pc = quads(np.concatenate(CP)); N = np.concatenate(CN); C.add("wall", Pc, np.concatenate([N, N]), key=ckey(Pc))
    roofs = np.array(roofs, object); info = np.array(rinfo); ix, T = triangulate(roofs); I = info[ix]
    y = np.abs(I[:, 0]); P = np.stack([T[..., 0], np.repeat(y[:, None], 3, 1), T[..., 1]], 2); N = np.stack([0 * y, np.sign(I[:, 0]), 0 * y], 1)
    S.add(name, P, N, T, np.repeat(np.stack([I[:, 2], -1 + 0 * y], 1)[:, None], 3, 1), np.repeat(I[:, None, 3:7], 3, 1), key=I[:, 7:9])

def box_lod(B, HF, min_h=0.0):
    """Buildings reduced to boxes for the skyline."""
    out = []
    for p, h, yr, under in B:
        if h < min_h or p.area < 40 and h < 25: continue
        r = p.minimum_rotated_rectangle
        if r.geom_type != "Polygon": continue
        if p.area < .72 * r.area:
            q = p.simplify(4.0)
            if q.geom_type == "Polygon" and len(q.exterior.coords) < 9 and q.is_valid: r = q
            else: r = shapely.affinity.scale(r, *(2 * [math.sqrt(p.area / r.area)]))
        out.append((Polygon(r.exterior), h, yr, under))
    return out

# ------------------------------------------------------------------ stage
def far_town(D, R, polys, HF, CITY, B):
    """Invented blocks where the source has no footprints, plus distant silhouettes."""
    out, far = [], []; road = STRtree(polys); rng = np.random.default_rng(11); core = D["core"]
    for g in D["side_polys"]:
        if core.intersects(g.representative_point()) or g.area < 250: continue
        for q in shapely.get_parts(g.buffer(-3.6, join_style=2)):
            if q.geom_type != "Polygon" or q.area < 160: continue
            r = np.array(q.minimum_rotated_rectangle.exterior.coords); a, b = r[1] - r[0], r[2] - r[1]; la, lb = np.hypot(*a), np.hypot(*b)
            if min(la, lb) < 6: continue
            na, nb = max(1, round(la / 19)), max(1, round(lb / 21))
            if na * nb > 400: continue
            for i in range(na):
                for j in range(nb):
                    p = Polygon([r[0] + a * (i + u) / na + b * (j + v) / nb for u, v in ((.02, .03), (.98, .03), (.98, .9), (.02, .9))]).intersection(q)
                    if p.geom_type != "Polygon" or p.area < 90: continue
                    x, z = p.centroid.x, p.centroid.y; k = float(hash01(x, z, 9))
                    if k < .1 or not len(road.query(p, predicate="dwithin", distance=42)): continue
                    h, y = CITY.far_height(x, z, k); out.append((p.simplify(.3), h, y, 0.0))
    # Silhouettes on land with no streets.
    land = shapely.union_all([D["land_u"]] + [box(*b) for b in CITY.EXTRA_LAND]); shapely.prepare(land); mask = shapely.union_all([core.buffer(30)] + [Point(*p).buffer(160, quad_segs=3) for p in D["X"][::25]]); shapely.prepare(mask)
    x0, z0, x1, z1 = CITY.FAR_BOX; s = CITY.FAR_STEP; gx, gz = np.meshgrid(np.arange(x0, x1, s), np.arange(z0, z1, s)); p = np.stack([gx.ravel(), gz.ravel()], 1) + rng.uniform(-.35 * s, .35 * s, (gx.size, 2))
    p = p[shapely.contains_xy(land, p[:, 0], p[:, 1]) & ~shapely.contains_xy(mask, p[:, 0], p[:, 1])]
    for x, z in p:
        k = rng.uniform(); h, y = CITY.far_height(x, z, k); w, d = rng.uniform(14, 30) + h * .12, rng.uniform(14, 34) + h * .1; t = .5 if k < .5 else 1.1; c, q = math.cos(t), math.sin(t)
        far.append((Polygon([(x + c * w / 2 * a - q * d / 2 * b, z + q * w / 2 * a + c * d / 2 * b) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]), h, y, 0.0))
    return out, far

def run(bc):
    log, CITY, OUT = bc.log, bc.CITY, bc.OUT
    import city_lanes, city_props, city_bridges
    D = pickle.load(open(bc.CACHE + "/c.pkl", "rb")); HF = bc.Height(D["H"]); S, C = Soup(), Soup()
    D["core"] = shapely.box(*bc.proj(*CITY.CORE_BOX[:2]), *bc.proj(*CITY.CORE_BOX[2:])) if CITY.CORE_BOX else unary_union([D["manh"]] + D["islands"]); shapely.prepare(D["core"])
    D["shw"] = np.array([w["hw"] for w in D["ways"]])[D["sway"]]
    solid_walls(getattr(CITY, "solids", lambda p, D: [])(bc.proj, D), HF, C)
    chains, arms = build_chains(D); J, ends = junctions(D, chains); lift = Lift(D); log("chains", len(chains), "junctions", len(J))
    cols = np.array(getattr(CITY, "columns", lambda p: [])(bc.proj), float).reshape(-1, 2); log("streets fitted round pillars", fit_columns(chains, D["X"], cols)); build = lambda C: city_lanes.build_lanes(D, chains, J, ends, lift, HF, bc.SPEED, np.concatenate([l[1] for l in C.d["deck"]]))
    R = road_pieces(D, chains, J, ends); probe = Soup(); emit_roads(D, chains, R, lift, HF, Soup(), probe); extra = uncovered(build(probe), R, HF); log("lane patches", len(extra))
    R = road_pieces(D, chains, J, ends, extra); polys, own = emit_roads(D, chains, R, lift, HF, S, C); log("road pieces", len(polys))
    frames = {}; keep = []                    # suspended spans carry no columns
    for k, b in CITY.STRUCTURES.items():
        sel = np.array([bc.is_bridge(w, b["bridge"]) and w["cls"] < 5 for w in D["ways"]])[D["sway"]]; mid = np.array(bc.proj(*b["mid"])); ids = np.nonzero(sel & (np.hypot(*(D["X"] - mid).T) < b.get("reach", 500) * 2.2) & ((D["h"] > 1) | (D["order"] > 0)))[0]
        if len(ids) < 6: log("  !! structure without deck", k); continue
        F = city_bridges.Deck(D, ids, mid, b.get("reach", 500)); frames[k] = F; a, c = b.get("clear", (-b.get("span", 0) / 2, b.get("span", 0) / 2)); q = F.p([a, c, c, a], [-F.w - 3, -F.w - 3, F.w + 3, F.w + 3], 0); keep.append(Polygon(q[:, [0, 2]])); log("  %-12s width %.1f, deck at mid %.1f, gap" % (k, 2 * F.w, F.y(0)), F.gap)
    spans = unary_union(keep) if keep else None
    lanes = build(C); log("lanes", len(lanes["width"]), "points", len(lanes["points"]))
    if len(cols):                             # pillars a turning lane still clips stay without collision
        q = lanes["points"]; st = lanes["start"]; t = STRtree(np.array([LineString(q[a:b][:, [0, 2]]) for a, b in zip(st, st[1:])], object)); hit = np.zeros(len(cols), bool); hit[t.query(shapely.points(cols), predicate="dwithin", distance=1.25)[0]] = True
        P, N = boxes([(q, (1, 0), (0, 1), .3, .3, float(HF(*q)) - .5, float(HF(*q)) + 7.5) for q in cols[~hit]]); C.add("wall", P, N, key=ckey(P)); log("pillars", len(cols), "inside a lane", int(hit.sum()))
    emit_edges(D, chains, R, lift, HF, S, C, lanes); n = emit_pillars(D, chains, R, HF, S, C, spans); log("edges, pillars", n)
    B, thr = cut_buildings(D["bld"], R, own, polys, HF); log("buildings", len(B), "with a road through", thr)
    tiles = set()
    for x0, z0, x1, z1 in np.concatenate([shapely.bounds(polys)] + ([shapely.bounds(np.array([b[0] for b in B], object))] if B else [])):
        for i in range(int(x0 // TILE), int(x1 // TILE) + 1):
            for j in range(int(z0 // TILE), int(z1 // TILE) + 1): tiles.add((i, j))
    tiles = {(i + a, j + b) for i, j in tiles for a in (-1, 0, 1) for b in (-1, 0, 1)}      # margin, so the ground never ends in view of a street
    log("ground", emit_ground(D, R, own, polys, HF, S, C, B, sorted(tiles)), "tiles", len(tiles))
    town, far = far_town(D, R, polys, HF, CITY, B); town, _ = cut_buildings([b[:3] for b in town], R, own, polys, HF); B += town; log("invented buildings", len(town), "silhouettes", len(far))
    emit_buildings(B, HF, S, C); lod = box_lod(B, HF); L1, L2 = Soup(), Soup(); emit_buildings(lod, HF, L1, None, "lod", False); emit_buildings(box_lod(B, HF, 9.0) + far, HF, L2, None, "lod", False); log("facades", len(lod))
    pr, cnt = city_props.place(D, chains, J, R, own, polys, lift, HF, S, B, [(bc.proj(*z[0]), *z[1:]) for z in CITY.ZONES], tiles); log("props", cnt)
    K = city_bridges.Kit()
    decks = {k: dict(c=F.c.round(2).tolist(), u=F.u.round(6).tolist(), t=np.round(F.tt, 1).tolist(), y=np.round(F.yy, 2).tolist(), half=round(F.w, 2)) for k, F in frames.items()}
    for k, F in frames.items():
        if CITY.STRUCTURES[k].get("external"): continue      # modelled by hand in src/landmarks
        city_bridges.KIND[CITY.STRUCTURES[k]["type"]](K, F, CITY.STRUCTURES[k])
    bt = STRtree([b[0] for b in B])
    for lon, lat, kind, size, h, neon in CITY.CROWNS:
        x, z = bc.proj(lon, lat); near = bt.query(Point(x, z).buffer(45), predicate="intersects")
        if len(near): i = max(near, key=lambda i: B[i][1]); c = B[i][0].representative_point(); gy = float(HF(*np.array(B[i][0].exterior.coords)[:-1].T).min()); city_bridges.crown(K, c.x, c.y, gy + B[i][1], kind, size, h, neon)
    # ---- write
    near_names = {"facade", "signs", "paint", "neon_a", "neon_b", "neon_c", "neon_d"}; P = Pack(OUT + "/tiles"); T = S.tiles(); PT = pr.d
    for t in sorted(set(T) | set(PT)):
        org = np.array([t[0] * TILE, 0, t[1] * TILE]); g, d = {}, {}
        for nm, a in T.get(t, {}).items(): surf(d if nm in near_names else g, nm, a, org)
        for kind, rows in PT.get(t, {}).items(): (g if kind in ("lamp", "screen", "tree") else d)["mm_" + kind] = np.array(rows, "<f4")
        if g: P.put("g%d,%d" % t, g)
        if d: P.put("d%d,%d" % t, d)
    for t, s in L1.tiles().items(): a = {}; surf(a, "lod", s["lod"], np.array([t[0] * TILE, 0, t[1] * TILE])); P.put("l%d,%d" % t, a)
    big4 = {}
    for t, s in L2.tiles().items(): big4.setdefault((t[0] // 4, t[1] // 4), []).append(s["lod"])
    for t, L in big4.items(): a = {}; surf(a, "lod", [np.concatenate([l[i] for l in L]) for i in range(5)], np.array([t[0] * TILE * 4, 0, t[1] * TILE * 4])); P.put("s%d,%d" % t, a)
    cells = defaultdict(list); big = 0
    for name, L in C.d.items():
        key = np.concatenate([l[0] for l in L]); tri = np.concatenate([l[1] for l in L]); code = key[:, 0] * 100000 + key[:, 1]; o = np.argsort(code, kind="stable"); cut = np.nonzero(np.diff(code[o]))[0] + 1
        for g in np.split(o, cut): cells[tuple(key[g[0]].tolist())].append(tri[g])
    for k, L in cells.items(): a = np.concatenate(L); big = max(big, len(a)); P.put("c%d,%d" % k, {"f": np.round(a.reshape(-1, 3) - [k[0] * CELL, 0, k[1] * CELL], 4).astype("<f4")})
    log("collision cells", len(cells), "largest", big)
    KS = Soup()                               # landmarks: always loaded, one mesh per kilometre
    for mat, L in K.d.items(): Pk = np.concatenate([a for a, _ in L]); KS.add(mat, Pk, np.concatenate([b for _, b in L]), key=np.floor(Pk.mean(1)[:, [0, 2]] / 1024))
    for t, s in KS.tiles().items():
        a = {}
        for nm, v in s.items(): surf(a, nm, v, np.array([t[0] * 1024., 0, t[1] * 1024.]))
        P.put("k%d,%d" % t, a)
    # Coarse land under everything, sunk so that detailed tiles always cover it.
    land = np.array(list(D["land"]) + [box(*b) for b in CITY.EXTRA_LAND], object); _, F0, _ = drape(land, lambda x, z: np.maximum(HF(x, z) - 2.6, .4), 0, 256.0); FS = Soup(); FS.add("terrain", F0, [0, 1., 0], key=[0, 0]); a = {}; surf(a, "terrain", FS.tiles()[(0, 0)]["terrain"], np.zeros(3)); P.put("far", a)
    size = P.close()
    # Terrain on a 32 m grid, for anything placed at run time.
    st = 4; json.dump(dict(x=bc.GX0, z=bc.GZ0, step=bc.STEP * st, nx=int((bc.GNX - 1) // st + 1), nz=int((bc.GNZ - 1) // st + 1)), open(OUT + "/height.json", "w")); D["H"][::st, ::st].astype("<f4").tofile(OUT + "/height.bin")
    LP = Pack(OUT + "/lanes"); LP.put("lanes", lanes); LP.close()
    if not os.path.exists(OUT + "/signs.dat") or os.environ.get("SIGNS"): city_props.sign_atlas(OUT + "/signs.dat")
    # Meta: spawn, places and one lane on every bridge for tests.
    owner = np.repeat(np.arange(len(lanes["width"])), np.diff(lanes["start"])); br = {}
    for k, b in bc.BRIDGES.items():
        x, z = bc.proj(b[1], b[2]); ok = np.array([c >= 0 and chains[c]["br"] and any(bc.is_bridge(D["ways"][w], k) for w, _ in chains[c]["e"]) for c in lanes["chain"]]); d = np.hypot(lanes["points"][:, 0] - x, lanes["points"][:, 2] - z); d = np.where(ok[owner], d, 1e9); br[k] = int(owner[d.argmin()]) if d.min() < 1200 else -1
    json.dump(dict(origin=[bc.LON0, bc.LAT0], places={k: [*np.round(bc.proj(*v[:2]), 1).tolist(), v[2]] for k, v in CITY.PLACES.items()}, spawn=CITY.SPAWN, home=np.round(bc.proj(*CITY.HOME), 1).tolist(), bridges=br, decks=decks, attribution=CITY.ATTRIBUTION, tile=TILE, cell=CELL), open(OUT + "/meta.json", "w"), indent=1)
    log("tiles.bin MB %.1f" % (size / 1e6), "lanes.bin MB %.1f" % (os.path.getsize(OUT + "/lanes.bin") / 1e6))
