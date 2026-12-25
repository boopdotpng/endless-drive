"""Overrides for city_mesh.py (the "geo" stage): the engine keeps roads, decks, walls, paint, signals and lanes.
The ground is ours: cut along the exact terrain triangles, with verges, pavements, lawns, lots and hillsides.
Result: CACHE/ground.pkl {tile: arrays}, which dressing.py packs. Ground collision is rebuilt in the game from the heights."""
import os, pickle, sys
from multiprocessing import get_context
import numpy as np
import shapely
from shapely import STRtree
from shapely.geometry import box
import city_mesh as cm, city_props
import build_city as bc
import common as co
from common import log
TILE = 256.0; LIFT = .08
WILD, LAWN, WALK, LOT, CHANNEL, DIRT, FIELD, IVY = range(8)

def cells(HF, x0, z0, x1, z1, tol, top=32.0):
    """Terrain triangles covering a box: big where the ground is flat, down to the 4 m grid where it is not."""
    out = []; s = top; c = np.stack(np.meshgrid(np.arange(x0, x1, s), np.arange(z0, z1, s), indexing="ij"), -1).reshape(-1, 2)
    while len(c):
        if s > bc.STEP:
            n = int(s / bc.STEP); o = np.arange(n + 1) * bc.STEP; ox, oz = np.meshgrid(o, o, indexing="ij"); x, z = c[:, 0, None, None] + ox, c[:, 1, None, None] + oz; y = HF(x, z); u, v = ox / s, oz / s
            a, b, d, e = y[:, :1, :1], y[:, -1:, :1], y[:, :1, -1:], y[:, -1:, -1:]; flat = np.where(u >= v, a + u * (b - a) + v * (e - b), a + v * (d - a) + u * (e - d)); ok = np.abs(y - flat).max((1, 2)) < tol(c, s)
        else: ok = np.ones(len(c), bool)
        k = c[ok]; x, z = k[:, 0], k[:, 1]; p = lambda dx, dz: np.stack([x + dx, z + dz], 1)
        out.append(np.concatenate([np.stack([p(0, 0), p(s, 0), p(s, s)], 1), np.stack([p(0, 0), p(s, s), p(0, s)], 1)])); r = c[~ok]; s /= 2
        c = np.concatenate([r + [i * s, j * s] for i in (0, 1) for j in (0, 1)]) if len(r) else r
    return np.concatenate(out)

def clip(T, polys):
    """Triangles T (n,3,2) cut by polygons: (polygon index, triangles)."""
    if len(polys) == 0: return np.zeros(0, int), np.zeros((0, 3, 2))
    G = shapely.polygons(np.concatenate([T, T[:, :1]], 1)); shapely.prepare(polys); t = STRtree(G); p, g = t.query(polys, predicate="intersects"); full = shapely.contains_properly(polys[p], G[g])
    cut = shapely.intersection(G[g[~full]], polys[p[~full]]); q, o = cm.flat_parts(cut, .004); ix, C = cm.triangulate(q); return np.concatenate([p[full], p[~full][o][ix]]), np.concatenate([T[g[full]], C])

# ---- roads: the paint keeps its frame, the triangles follow the terrain grid.
_pieces = cm.road_pieces
def road_pieces(D, *a):
    R = _pieces(D, *a); HF = bc.Height(D["H"]); out = R["out"]; b = shapely.bounds(out); ok = np.isfinite(b[:, 0]) & (shapely.area(out) > .02); idx = np.nonzero(ok)[0]
    low = np.array([(R["href"][i] < .05) for i in idx]); idx = idx[low]; key = np.floor((b[idx][:, :2]) / 512).astype(int); n = 0
    for k in np.unique(key, axis=0):
        I = idx[(key == k).all(1)]; bb = shapely.total_bounds(out[I]); x0, z0 = np.floor(bb[:2] / 32) * 32; T = cells(HF, x0, z0, bb[2], bb[3], lambda c, s: .012, 16.0); G = shapely.polygons(np.concatenate([T, T[:, :1]], 1)); p, g = STRtree(G).query(out[I], predicate="intersects")
        q = shapely.intersection(G[g], out[I][p]); n += len(q); o = np.argsort(p, kind="stable"); u, s = np.unique(p[o], return_index=True)
        for j, L in zip(u, np.split(q[o], s[1:])): out[I[j]] = shapely.GeometryCollection([a for a in L if a.geom_type in ("Polygon", "MultiPolygon") and a.area > .003])
    log("road split along terrain", n); return R
cm.road_pieces = road_pieces

# ---- decks: average absolute heights, because here the ground under a deck falls away steeply.
class Lift(cm.Lift):
    def __init__(s, D): super().__init__(D); s.H = D["HS"][s.i]; s.y = D["y"][s.i]; s.HF = bc.Height(D["H"])
    def __call__(s, P, ref):
        P = np.asarray(P, float); n = len(P); ref = np.asarray(ref)
        if n == 0: return np.zeros(0)
        a, b = s.tree.query(shapely.points(P), predicate="dwithin", distance=16.0); d2 = ((P[a] - s.X[b]) ** 2).sum(1); cost = d2 / 50 + ((s.h[b] - ref[a]) / 1.5) ** 2 + 50.0 * ((ref[a] > .4) & (s.h[b] < .02)); o = np.lexsort((cost, a)); first = o[np.unique(a[o], return_index=True)[1]]; y0 = np.zeros(n); y0[a[first]] = s.y[b[first]]
        w = np.exp(-d2 / 50) * np.clip(1 - ((s.y[b] - y0[a]) / 3.2) ** 2, 0, None) ** 2 * s.deg[b]; W = np.bincount(a, w, n); ok = W > 1e-9; W = np.where(ok, W, 1); h = np.bincount(a, w * s.h[b], n) / W; H = np.bincount(a, w * s.H[b], n) / W
        out = np.where(ok, h + np.clip(h / .3, 0, 1) * (H - s.HF(P[:, 0], P[:, 1])), ref) * np.clip(ref / .4, 0, 1); return np.maximum(out - .02 * (ref > .4), 0)
cm.Lift = Lift

# ---- ground
G = {}
def solid(g):
    """Polygons only: overlay results can carry stray lines that later overlays choke on."""
    if g.geom_type in ("Polygon", "MultiPolygon"): return g
    return shapely.MultiPolygon([q for p in shapely.get_parts(g) for q in shapely.get_parts(p) if q.geom_type == "Polygon" and q.area > .01])
def both(a, b): return solid(shapely.intersection(a, b, grid_size=.005))
def less(a, b): return solid(shapely.difference(a, b, grid_size=.005))
def one(t):
    HF, near, roads, rcls, hill, decks, houses, shops, chan, field, park, dirt, lots, ivy = (G[k] for k in ("HF", "near", "roads", "rcls", "hill", "decks", "houses", "shops", "chan", "field", "park", "dirt", "lots", "ivy"))
    x0, z0 = t[0] * TILE, t[1] * TILE; b = box(x0, z0, x0 + TILE, z0 + TILE); w = b.buffer(24, join_style=2); q = lambda T: T.geometries[T.query(w, predicate="intersects")]; U = shapely.union_all
    ri = roads.query(w, predicate="intersects"); rp = roads.geometries[ri]; c = rcls[ri]; h = hill[ri]; a = U(rp).buffer(.02); closed = a.buffer(1.2, quad_segs=2).buffer(-1.2, quad_segs=2).union(a); land = less(b, closed)
    big = U(rp[(c >= 1) & (c <= 3) & ~h]); small = U(rp[(c == 4) & ~h]); walk = U([big.buffer(3.0, quad_segs=3), less(small.buffer(3.2, quad_segs=3), small.buffer(1.7, quad_segs=3))]); walk = both(walk, land); rest = less(land, walk); L = []
    if not walk.is_empty: L.append((WALK, walk))
    for kind, g in ((CHANNEL, U(q(chan))), (FIELD, U(q(field))), (DIRT, U(q(dirt)).buffer(5)), (LOT, U([U(q(shops)).buffer(15, quad_segs=2), U(q(lots)).buffer(8)])), (IVY, U(q(ivy)).buffer(13, quad_segs=2)), (LAWN, U([U(q(houses)).buffer(14, quad_segs=2), U(q(park))]))):
        g = both(solid(g), rest)
        if g.is_empty: continue
        rest = less(rest, g); L.append((kind, g))
    if not rest.is_empty: L.append((-1, rest))
    P, k = [], []
    for kind, g in L:
        for p in shapely.get_parts(g):
            if p.geom_type == "Polygon" and p.area > .05: P.append(p); k.append(kind)
    if not P: return t, None
    P, k = np.array(P, object), np.array(k); tol = lambda c, s: np.where(bc_near(near, c[:, 0] + s / 2, c[:, 1] + s / 2) < s + 3, .05, .3 if s <= 8 else .16); T = cells(HF, x0, z0, x0 + TILE, z0 + TILE, tol)
    o, F = clip(T, P); f = F.reshape(-1, 2); y = HF(f[:, 0], f[:, 1]).reshape(-1, 3); K = k[o]; m = y.mean(1); K = np.where(K < 0, np.where((m > 58) | ((F[:, :, 0].mean(1) < -760) & (F[:, :, 1].mean(1) < -1500)), WILD, LAWN), K)
    e = 1.0; nx, nz = [(HF(f[:, 0] + dx * e, f[:, 1] + dz * e) - HF(f[:, 0] - dx * e, f[:, 1] - dz * e)) / 2 for dx, dz in ((1, 0), (0, 1))]; N = np.stack([-nx, np.ones(len(nx)), -nz], 1); N /= np.linalg.norm(N, axis=1)[:, None]
    A = np.stack([f[:, 0], y.ravel() + LIFT, f[:, 1]], 1).reshape(-1, 3, 3); UV2 = np.repeat(np.stack([K, 0 * K], 1)[:, None], 3, 1).astype(float); UV2[..., 1] = np.clip(bc_near(near, f[:, 0], f[:, 1]).reshape(-1, 3), 0, 30)
    c4 = K == CHANNEL; UV2[c4, :, 1] = np.clip(y[c4] - bc_near(G["bed"], f[:, 0], f[:, 1]).reshape(-1, 3)[c4], 0, 30)     # river: height above the bed
    # Kerb: along every edge between road and ground.
    r = []; parts = shapely.get_parts(land)
    for p in parts:
        if p.geom_type != "Polygon": continue
        for ring in [p.exterior, *p.interiors]: s = np.array(shapely.segmentize(ring, 4.0).coords); r.append(np.concatenate([s[:-1], s[1:]], 1))
    if r:
        r = np.concatenate(r); mid = (r[:, :2] + r[:, 2:]) / 2; k = (np.abs(mid[:, 0] - x0) > .01) & (np.abs(mid[:, 0] - x0 - TILE) > .01) & (np.abs(mid[:, 1] - z0) > .01) & (np.abs(mid[:, 1] - z0 - TILE) > .01); r = r[k]
        if len(r):
            a0, b0 = r[:, :2], r[:, 2:]; d = b0 - a0; d /= np.maximum(np.hypot(*d.T), 1e-6)[:, None]; n = np.stack([-d[:, 1], d[:, 0]], 1); mid = (a0 + b0) / 2; n[shapely.contains_xy(land, *(mid + n * .05).T)] *= -1; ya, yb = HF(*a0.T), HF(*b0.T); v = lambda p, y: np.stack([p[:, 0], y, p[:, 1]], 1)
            q4 = np.stack([v(a0, ya - .5), v(b0, yb - .5), v(b0, yb + LIFT), v(a0, ya + LIFT)], 1); A = np.concatenate([A, cm.quads(q4)]); n3 = np.stack([n[:, 0], 0 * n[:, 0], n[:, 1]], 1); N = np.concatenate([N, np.repeat(np.concatenate([n3, n3]), 3, 0)]); UV2 = np.concatenate([UV2, np.tile([[[float(WALK), 0.0]]], (2 * len(q4), 3, 1))])
    S = cm.Soup(); S.add("ground", A, N.reshape(-1, 3, 3), None, UV2, None, key=t); s = S.tiles()[t]["ground"]; out = {}; cm.surf(out, "ground", s, np.array([x0, 0, z0])); return t, out

def bc_near(g, x, z):
    i = np.clip(np.round((x - bc.GX0) / bc.STEP).astype(int), 0, bc.GNX - 1); j = np.clip(np.round((z - bc.GZ0) / bc.STEP).astype(int), 0, bc.GNZ - 1); return g[j, i]

def emit_ground(D, R, own, polys, HF, S, C, B, tiles):
    era = pickle.load(open(co.CACHE + "/era.pkl", "rb")); low = R["max_h"][own] < .02; rp = polys[low]; ro = own[low]; nj = R["nj"]; cls = np.array([D["chains"][R["Q"][i - nj][1]]["cls"] if nj <= i < nj + len(R["Q"]) else 1 for i in ro]); y = HF(*shapely.get_coordinates(shapely.point_on_surface(rp)).T)
    jc = {i: min(D["chains"][a["c"]]["cls"] for a in A) for i, A in enumerate(D["J"].values())}; cls = np.array([jc[i] if i < nj else c for i, c in zip(ro, cls)])
    T = lambda f: STRtree(np.array([b["g"] for b in era if f(b)], object)); land = [(e.get("tags", {}), co.polygon(e)) for e in co.load("land") if e["type"] != "node" and "geometry" in e or "members" in e]; L = lambda f: STRtree(np.array([g for t, g in land if g is not None and f(t)], object))
    bed = D["H"].copy()
    for ax in (0, 1):
        for sft in (1, 2, 3): bed = np.minimum(bed, np.minimum(np.roll(bed, sft, ax), np.roll(bed, -sft, ax)))
    G.update(HF=HF, bed=bed, near=np.load(co.CACHE + "/near.npy"), roads=STRtree(rp), rcls=cls, hill=y > 62, decks=None, houses=T(lambda b: b["use"] in ("house", "apartments", "outbuilding", "school", "church", "other") and b["h"] > 0), shops=T(lambda b: b["use"] in ("shop", "diner", "office", "tower", "fuel", "carwash", "cinema", "parking", "civic")),
             lots=T(lambda b: b["use"] == "carpark"), dirt=T(lambda b: b["use"] == "vacant"), chan=L(lambda t: t.get("riverbed") == "concrete"), field=L(lambda t: t.get("leisure") == "pitch"), park=L(lambda t: t.get("leisure") in ("park", "golf_course") and "Recreational" not in t.get("name", "")), ivy=STRtree(rp[(cls == 0) | (cls == 5)]))
    tl = [(i, j) for i in range(-13, 13) for j in range(-11, 11)]
    with get_context("fork").Pool(9) as p: out = dict(p.imap_unordered(one, tl, chunksize=4))
    pickle.dump({k: v for k, v in out.items() if v}, open(co.CACHE + "/ground.pkl", "wb")); D["side_polys"] = D["green_polys"] = np.zeros(0, object)
    C.add("ground", np.array([[[0, 0, 0], [0, 0, 1], [1, 0, 0]]]) + [3400.0, -50, 2900], [0, 1.0, 0]); return sum(len(v["ground.i"]) // 3 for v in out.values() if v), "ground triangles"
cm.emit_ground = emit_ground
_chains, _junc = cm.build_chains, cm.junctions
def build_chains(D): r = _chains(D); D["chains"] = r[0]; return r
def junctions(D, chains): r = _junc(D, chains); D["J"] = r[0]; return r
cm.build_chains, cm.junctions = build_chains, junctions

# ---- buildings are ours; the engine gets one buried stub so its empty cases never arise.
STUB = [(box(3318, 2806, 3326, 2814), 9.5, 1950, 0.0)]
cm.cut_buildings = lambda B, R, own, polys, HF: ((list(STUB) if B is not None and len(B) else []), 0)
cm.far_town = lambda *a: ([], [])
_place = city_props.place
def place(*a, **k):
    pr, n = _place(*a, **k)
    for t in pr.d.values():
        for kind in ("lamp", "tree", "tank", "screen"): t.pop(kind, None)
    return pr, n
city_props.place = place
