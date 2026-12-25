"""Road surfaces for San Francisco: exact heights from the street profiles instead of a terrain grid."""
import math
from collections import defaultdict
import numpy as np
import shapely
from shapely import STRtree
from shapely.geometry import MultiPoint, Point
from shapely.ops import unary_union
import build_city as bc, city_mesh as cm

def thin(P, tol_xz=.03, tol_y=.004, longest=26.0):
    """Indices that keep a polyline (n,3: x, y, z) within tolerance: short pieces on crests, long ones on even grades."""
    n = len(P); keep = [0]; i = 0; s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(P[:, [0, 2]], axis=0).T))])
    while i < n - 1:
        step = 1; j = i + 1
        while True:                            # grow, then halve back
            k = min(i + step * 2, n - 1)
            if k == j or s[k] - s[i] > longest or not flat(P, s, i, k, tol_xz, tol_y): break
            j = k; step *= 2
        hi = min(i + step * 2, n - 1)
        while hi - j > 1:
            m = (hi + j) // 2
            if s[m] - s[i] <= longest and flat(P, s, i, m, tol_xz, tol_y): j = m
            else: hi = m
        keep.append(j); i = j
    return np.array(keep)

def flat(P, s, i, k, a, b):
    if k - i < 2: return True
    t = ((s[i + 1:k] - s[i]) / max(s[k] - s[i], 1e-9))[:, None]; e = np.abs(P[i + 1:k] - P[i] - t * (P[k] - P[i])); return e[:, 1].max() < b and max(e[:, 0].max(), e[:, 2].max()) < a

class Surface:
    """Height of the carriageway anywhere on it: every nearby street at the wanted level votes, the one underfoot loudest."""
    def __init__(s, D, chains, prof):
        A, B, ya, yb, hw, own = [], [], [], [], [], []; s.cuts = []
        for ci, (c, (t, v)) in enumerate(zip(chains, prof)):
            p, h = cm.at(c, D["X"], t, c["hw"]); P = np.stack([p[:, 0], v, p[:, 1]], 1); k = thin(P); s.cuts.append(t[k]); A.append(p[k[:-1]]); B.append(p[k[1:]]); ya.append(v[k[:-1]]); yb.append(v[k[1:]]); hw.append((h[k[:-1]] + h[k[1:]]) / 2); own.append(np.full(len(k) - 1, ci))
        s.A, s.B, s.ya, s.yb, s.hw, s.own = map(np.concatenate, (A, B, ya, yb, hw, own)); s.tree = STRtree(shapely.linestrings(np.stack([s.A, s.B], 1))); s.R = float(s.hw.max())
    def __call__(s, P, ref):
        P = np.asarray(P, float); ref = np.broadcast_to(np.asarray(ref, float), len(P)); out = np.empty(len(P))
        for a in range(0, len(P), 60000): out[a:a + 60000] = s.some(P[a:a + 60000], ref[a:a + 60000])
        return out
    def some(s, P, ref):
        n = len(P)
        if n == 0: return np.zeros(0)
        i, k = s.tree.query(shapely.points(P), predicate="dwithin", distance=min(s.R + 1.0, 15.0)); v = s.B[k] - s.A[k]; l2 = np.maximum((v ** 2).sum(1), 1e-9); t = np.clip(((P[i] - s.A[k]) * v).sum(1) / l2, 0, 1); q = P[i] - s.A[k] - t[:, None] * v; dd = np.hypot(q[:, 0], q[:, 1]); y = s.ya[k] + (s.yb[k] - s.ya[k]) * t
        m = (np.abs(y - ref[i]) < 2.0) & (dd < s.hw[k] * 1.6 + 2.5); i, k, dd, y = i[m], k[m], dd[m], y[m]
        o = np.lexsort((dd, s.own[k], i)); i, k, dd, y = i[o], k[o], dd[o], y[o]; f = np.ones(len(i), bool); f[1:] = (i[1:] != i[:-1]) | (s.own[k[1:]] != s.own[k[:-1]]); i, k, dd, y = i[f], k[f], dd[f], y[f]       # nearest piece of each street
        w = 1 / (dd / s.hw[k] + .35) ** 7; est = np.array(ref, float)
        for g in (2.0, 1.4):
            u = w * np.clip(1 - ((y - est[i]) / g) ** 2, 0, None) ** 2 + 1e-12; W = np.bincount(i, u, n); ok = W > 1e-10; est[ok] = np.bincount(i, u * y, n)[ok] / W[ok]
        return est

class Lift:
    """What the shared code calls: height above the terrain."""
    def __init__(s, surf, HF): s.f, s.HF = surf, HF
    def __call__(s, P, ref):
        P = np.asarray(P, float).reshape(-1, 2); g = s.HF(P[:, 0], P[:, 1]); return s.f(P, g + ref) - g if len(P) else np.zeros(0)

def road_pieces(D, chains, J, ends, cuts, patches=()):
    """cm.road_pieces with cuts where the street profile bends, and cul-de-sacs as wide as their street."""
    X, h = D["X"], D["h"]; Q = []
    for ci, c in enumerate(chains):
        t0, t1 = c["trim"][0], c["L"] - c["trim"][1]; hs = h[c["s"]]; T = np.unique(np.round(np.concatenate([cuts[ci], c["t"][1:-1][np.abs(np.diff(c["hw"], 2)) > .05]]), 2)); cut = [t0]
        for t in T:
            if t - cut[-1] > .7 and t < t1 - .7: cut.append(t)
        cut = np.array(cut + [t1]); P, hq = cm.at(c, X, cut, hs); hw = np.interp(cut, c["t"], c["hw"]); e = .6 if c["hw"].max() < 3 else 1.5; a, b = cm.at(c, X, cut - e), cm.at(c, X, cut + e); Tn = b - a; Tn /= np.maximum(np.hypot(*Tn.T), 1e-6)[:, None]; R = np.stack([-Tn[:, 1], Tn[:, 0]], 1); Lp, Rp = P - R * hw[:, None], P + R * hw[:, None]; mid = np.clip(np.searchsorted(c["t"], (cut[1:] + cut[:-1]) / 2) - 1, 0, len(c["n"]) - 1)
        for k in range(len(cut) - 1): Q.append((c["cls"] * 1000 - int(hw[k] * 10), ci, int(mid[k]), (Lp[k], Rp[k], Rp[k + 1], Lp[k + 1]), (P[k], P[k + 1]), (cut[k], cut[k + 1]), (hw[k], hw[k + 1]), (hq[k], hq[k + 1])))
    Q.sort(key=lambda q: q[0]); Gq = np.array([q[3] for q in Q]); polys = shapely.polygons(np.concatenate([Gq, Gq[:, :1]], 1)); inv = ~shapely.is_valid(polys); polys[inv] = shapely.convex_hull(polys[inv]); jp, jh, jn, gp, gh = [], [], [], [], []
    def arm(a, t, cutback=0.0):
        c = chains[a["c"]]; t = t if a["e"] == 0 else c["L"] - t; p = cm.at(c, X, t); d = cm.at(c, X, t + 1.5) - cm.at(c, X, t - 1.5); d /= max(np.hypot(*d), 1e-6); r = np.array([-d[1], d[0]]); hw = float(np.interp(t, c["t"], c["hw"])) - cutback; return [p + r * hw, p - r * hw]
    for n, A in J.items():
        pts = [X[n]]
        for a in A: pts += arm(a, a["t"])
        q = MultiPoint(pts).convex_hull; jp.append(q.buffer(1.2, quad_segs=2) if abs(h[n]) > .3 else q); jh.append(h[n]); jn.append(n)
    for n, A in ends.items():
        if len(A) == 1: c = chains[A[0]["c"]]; t = min(2.0, c["L"] / 2); gp.append(Point(*cm.at(c, X, t if A[0]["e"] == 0 else c["L"] - t)).buffer(min(A[0]["hw"] + 1.0, 8.0), quad_segs=4)); gh.append(h[n])
        if n in J or len(A) < 3: continue
        for i, a in enumerate(A):
            for b in A[i + 1:]:
                if abs(a["d"] @ b["d"]) < .7: continue
                pts = [p for q in (a, b) for t in (1.0, min(13.0, chains[q["c"]]["L"] * .6)) for p in arm(q, t, .1)]; g = MultiPoint(pts).convex_hull
                if g.geom_type == "Polygon": gp.append(g); gh.append(h[n])
    for g, hh in patches: gp.append(g); gh.append(hh)
    j = len(jp); allp = np.concatenate([np.array(jp, object), polys, np.array(gp, object)]); href = np.concatenate([np.array(jh), [sum(q[7]) / 2 for q in Q], gh]); t = STRtree(allp); a, b = t.query(allp, predicate="intersects"); m = (b < a) & (np.abs(href[a] - href[b]) < 1.7); a, b = a[m], b[m]; ar = shapely.area(shapely.intersection(allp[a], allp[b])); m = ar > .02; a, b = a[m], b[m]; o = np.argsort(a, kind="stable"); a, b = a[o], b[o]; own, st = np.unique(a, return_index=True)
    out = allp.copy(); out[own] = shapely.difference(allp[own], np.array([unary_union(allp[g]) for g in np.split(b, st[1:])], object)); touched = np.zeros(len(allp), bool); touched[own] = True; touched[:j] = True
    return dict(Q=Q, polys=allp, out=out, touched=touched, href=href, nj=j, ng=len(gp), jn=jn, tree=t)

def dead_ends(chains, ends):
    """Chains of streets that only lead to dead ends. They stay on the map and out of the lane graph."""
    deg = {n: len(A) for n, A in ends.items()}; at = defaultdict(list); gone = set()
    for ci, c in enumerate(chains): at[c["s"][0]].append(ci); at[c["s"][-1]].append(ci)
    todo = [n for n, d in deg.items() if d == 1]
    while todo:
        n = todo.pop()
        for ci in at[n]:
            if ci in gone: continue
            gone.add(ci); c = chains[ci]; m = c["s"][-1] if c["s"][0] == n else c["s"][0]; deg[n] -= 1; deg[m] -= 1
            if deg[m] == 1: todo.append(m)
    return gone

def prune(L, bad_chains):
    """Lane graph without dead ends: only lanes from which every other lane can be reached."""
    n = len(L["width"]); ns, nx = L["next_start"], L["next"]; ok = ~np.isin(L["chain"], list(bad_chains)); adj = [[int(k) for k in nx[ns[i]:ns[i + 1]] if ok[k]] if ok[i] else [] for i in range(n)]; comp = np.array(bc.scc(n, adj)); u, c = np.unique(comp[ok], return_counts=True); keep = ok & (comp == u[c.argmax()]); new = np.cumsum(keep) - 1; idx = np.nonzero(keep)[0]; st = L["start"]
    pts = [L["points"][st[i]:st[i + 1]] for i in idx]; nxt = [[int(new[k]) for k in adj[i] if keep[k]] for i in idx]; ref = lambda a: np.array([new[a[i]] if a[i] >= 0 and keep[a[i]] else -1 for i in idx], "<i4"); P = np.concatenate(pts); own = np.repeat(np.arange(len(idx)), [len(p) for p in pts]); key = np.floor(P[:, [0, 2]] / 128).astype(int); code = np.unique(np.column_stack([key, own]), axis=0); ck, cs = np.unique(code[:, :2], axis=0, return_index=True)
    return dict(start=np.concatenate([[0], np.cumsum([len(p) for p in pts])]).astype("<i4"), points=P.astype("<f4"), width=L["width"][idx], speed=L["speed"][idx], left=ref(L["left"]), right=ref(L["right"]), next_start=np.concatenate([[0], np.cumsum([len(a) for a in nxt])]).astype("<i4"), next=np.array([k for a in nxt for k in a], "<i4"), chain=L["chain"][idx], cell_key=ck.astype("<i4"), cell_start=np.append(cs, len(code)).astype("<i4"), cell_lane=code[:, 2].astype("<i4"))
