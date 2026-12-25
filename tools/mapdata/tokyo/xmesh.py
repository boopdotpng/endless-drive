"""Meshes, collision and paint for the expressway: decks, walls, trenches, tunnels, piers."""
import shapely
from collections import defaultdict
from shapely import STRtree
from shapely.geometry import Point, Polygon, box
from shapely.ops import unary_union
from common import *
from express import unit, right
import city_mesh as cm
from city_mesh import quads, ckey, triangulate, flat_parts, hash01

SOLID, ROOF = 2.8, 5.0                         # decks lower than SOLID stand on walls; clear height inside tunnels
V = lambda p, y: np.stack([p[..., 0], np.broadcast_to(y, p.shape[:-1]), p[..., 1]], -1)
def tri2(A): return np.concatenate([A[:, [0, 1, 2]], A[:, [0, 2, 3]]])

class Field:
    """One continuous height for every ribbon surface: exact profile where a point belongs to one ribbon, blended where ribbons meet."""
    def __init__(s, ch, HF, lift, D):
        s.ch, s.HF, s.lift = ch, HF, lift; a, b = [], []; s.c, s.k = [], []
        for i, c in enumerate(ch): n = len(c["p"]); a.append(c["p"][:-1]); b.append(c["p"][1:]); s.c.append(np.full(n - 1, i)); s.k.append(np.arange(n - 1))
        s.a, s.b = np.concatenate(a), np.concatenate(b); s.c, s.k = np.concatenate(s.c), np.concatenate(s.k); g = lambda n, o: np.concatenate([c[n][o:len(c["p"]) - 1 + o] for c in ch])
        s.ya, s.yb, s.ha, s.hb, s.ga, s.gb, s.Ta, s.Tb, s.ta, s.tb = g("y", 0), g("y", 1), g("wid", 0), g("wid", 1), g("gr", 0), g("gr", 1), g("T", 0), g("T", 1), g("t", 0), g("t", 1)
        s.tree = STRtree(shapely.linestrings(np.stack([s.a, s.b], 1))); s.L = np.array([c["t"][-1] for c in ch]); s.st = np.array([c["street"] for c in ch]); s.conn = np.array([[bool({a["a"], a["b"]} & {b["a"], b["b"]}) for b in ch] for a in ch]); near = s.conn[:, [c["t"][-1] < 170 for c in ch]].astype(int); s.conn |= near @ near.T > 0; s.hs = np.array([[D["h"][j] if j >= 0 else 0 for j in c["street"]] for c in ch])
    def __call__(s, P, ref, normal=False, who=None):
        """who: chain of every point. Only ribbons that share a junction with it take part; a neighbour carriageway never does."""
        P = np.asarray(P, float); ref = np.asarray(ref, float); n = len(P); q, j = s.tree.query(shapely.points(P), predicate="dwithin", distance=11.5); d = s.b[j] - s.a[j]; u = np.clip(((P[q] - s.a[j]) * d).sum(1) / np.maximum((d * d).sum(1), 1e-9), 0, 1); dist = np.hypot(*(P[q] - s.a[j] - d * u[:, None]).T); mix = lambda x, y: x[j] * (1 - u) + y[j] * u; y = mix(s.ya, s.yb); m = np.abs(y - ref[q]) < .9
        if who is not None: w0 = np.asarray(who)[q]; m &= (w0 < 0) | s.conn[w0, s.c[j]]
        q, j, u, dist, y = q[m], j[m], u[m], dist[m], y[m]; o = np.lexsort((dist, s.c[j], q)); q, j, u, dist, y = q[o], j[o], u[o], dist[o], y[o]; f = np.ones(len(q), bool); f[1:] = (q[1:] != q[:-1]) | (s.c[j[1:]] != s.c[j[:-1]]); q, j, u, dist, y = q[f], j[f], u[f], dist[f], y[f]
        hw = mix(s.ha, s.hb) if False else s.ha[j] * (1 - u) + s.hb[j] * u; w = np.clip((hw + .8 - dist) / (.85 * hw), 0, 1); w = w * w * (3 - 2 * w); near = np.full(n, 1e9); np.minimum.at(near, q, dist - hw); w = np.maximum(w, np.where(dist - hw <= near[q] + 1e-9, 1e-5, 0))
        W = np.bincount(q, w, n); out = np.where(W > 0, np.bincount(q, w * y, n) / np.maximum(W, 1e-12), ref)
        # Melt into the street at the foot of a ramp.
        t = s.ta[j] * (1 - u) + s.tb[j] * u
        for e in (0, 1):
            z = t if e == 0 else s.L[s.c[j]] - t; m = (s.st[s.c[j], e] >= 0) & (z < 16.0)
            if m.any(): i = q[m]; r = s.HF(P[i, 0], P[i, 1]) + s.lift(P[i], s.hs[s.c[j[m]], e]); k = np.clip(z[m] / 16.0, 0, 1); k = k * k * (3 - 2 * k); out[i] = r * (1 - k) + out[i] * k
        if not normal: return out
        g = s.ga[j] * (1 - u) + s.gb[j] * u; T = s.Ta[j] * (1 - u)[:, None] + s.Tb[j] * u[:, None]; N = np.stack([-np.bincount(q, w * g * T[:, 0], n) / np.maximum(W, 1e-12), np.ones(n), -np.bincount(q, w * g * T[:, 1], n) / np.maximum(W, 1e-12)], 1); return out, unit(N)

def prepare(ch, HF, B, streets):
    """Covered stretches and emergency bays."""
    T = STRtree([b[0] for b in B]); Q = STRtree([shapely.linestrings(c["p"]) for c in ch])
    for i, c in enumerate(ch):
        n = len(c["p"]); c["g"] = HF(c["p"][:, 0], c["p"][:, 1]); tun = np.array([bool(w["tun"]) and (w["lay"] or 0) < 0 for w in c["w"]]); e = right(c["T"]) * c["hw"][:, None]; low = np.minimum(np.minimum(HF(*(c["p"] + e).T), HF(*(c["p"] - e).T)), c["g"]); c["cov"] = tun & (c["y"] + ROOF + .75 < low); c["bay"] = np.zeros(n)
        k = 0
        while k < n:                             # no gaps or roofs shorter than 12 m
            j = k
            while j < n and c["cov"][j] == c["cov"][k]: j += 1
            if j - k < 4 and 0 < k and j < n: c["cov"][k:j] = not c["cov"][k]
            k = max(j, k + 1)
        if c["w"][0]["link"] or c["ghost"] or c["t"][-1] < 420: continue
        for s in np.arange(170, c["t"][-1] - 170, 460):
            k = int(np.searchsorted(c["t"], s)); r = slice(max(k - 7, 0), k + 8); L = shapely.linestrings(c["p"][r] - right(c["T"][r]) * (c["hw"][r] + 2.2)[:, None])
            if np.abs(c["k"][r]).max() > 1 / 350 or c["cov"][r].any() != c["cov"][r].all() or (c["y"][r] - c["g"][r]).min() < SOLID and not c["cov"][r].all(): continue
            if len(T.query(L, predicate="dwithin", distance=1.8)) and not c["cov"][k]: continue
            if [j for j in Q.query(L, predicate="dwithin", distance=5.0) if j != i]: continue
            z = np.abs(c["t"] - s); c["bay"] = np.maximum(c["bay"], 2.6 * np.clip((27 - z) / 11, 0, 1)); c.setdefault("bays", []).append(k)
    for c in ch: c["wid"] = c["hw"] + c["bay"]; c["lo"] = c["p"] - right(c["T"]) * c["wid"][:, None]; c["ro"] = c["p"] + right(c["T"]) * c["hw"][:, None]

def build(ch, F, HF, S, C, R):
    """Adds everything to the soups S (visual) and C (collision). Returns regions for the ground: see the end."""
    Q = []
    for i, c in enumerate(ch):
        for k in range(len(c["p"]) - 1): Q.append((c["ghost"] * 1000 - c["hw"][k], i, k))
    Q.sort(); ci = np.array([q[1] for q in Q]); ki = np.array([q[2] for q in Q]); off = np.concatenate([[0], np.cumsum([len(c["p"]) for c in ch])]); cat = lambda n: np.concatenate([np.asarray(c[n]) for c in ch]); f = off[ci] + ki; P, LO, RO, Y, G, HWs, T, tt, cov, bay = map(cat, ("p", "lo", "ro", "y", "g", "hw", "T", "t", "cov", "bay")); nl = cat("n")
    corners = np.stack([LO[f], RO[f], RO[f + 1], LO[f + 1]], 1); polys = shapely.polygons(np.concatenate([corners, corners[:, :1]], 1)); bad = ~shapely.is_valid(polys); polys[bad] = shapely.convex_hull(polys[bad]); ym = (Y[f] + Y[f + 1]) / 2; tree = STRtree(polys); covq = cov[f] & cov[f + 1]; gm = (G[f] + G[f + 1]) / 2
    a, b = tree.query(polys, predicate="intersects"); m = (b < a) & (np.abs(ym[a] - ym[b]) < 1.0) & F.conn[ci[a], ci[b]]; a, b = a[m], b[m]; ar = shapely.area(shapely.intersection(polys[a], polys[b])); m = ar > .004; a, b = a[m], b[m]; o = np.argsort(a, kind="stable"); a, b = a[o], b[o]; own, st = np.unique(a, return_index=True); out = polys.copy(); out[own] = shapely.difference(polys[own], np.array([unary_union(polys[g]) for g in np.split(b, st[1:])], object))
    pc, po = flat_parts(out, .01); ix, tr = triangulate(pc); w = po[ix]; q = tr.reshape(-1, 2); o3 = np.repeat(w, 3); ff = f[o3]; d = P[ff + 1] - P[ff]; l = np.maximum(np.hypot(*d.T), 1e-6); d /= l[:, None]; r = q - P[ff]; al = (r * d).sum(1); ac = r[:, 1] * d[:, 0] - r[:, 0] * d[:, 1]; u = np.clip(al / l, 0, 1); ref = Y[ff] * (1 - u) + Y[ff + 1] * u
    y, N = F(q, ref, True, ci[o3]); A = V(q, y).reshape(-1, 3, 3); N = N.reshape(-1, 3, 3); cv = cov[ff] * (1 - u) + cov[ff + 1] * u
    S.add("xroad", A, N, np.stack([ac, tt[ff] + al], 1).reshape(-1, 3, 2), np.stack([HWs[ff], nl[ff]], 1).reshape(-1, 3, 2), np.stack([1 + 0 * cv, 1 + 0 * cv, cv, 1 + 0 * cv], 1).reshape(-1, 3, 4)); C.add("xdeck", A, [0, 1., 0], key=ckey(A)); yc = F(corners.reshape(-1, 2), np.repeat((Y[f] + Y[f + 1]) / 2, 4), who=np.repeat(ci, 4)).reshape(-1, 4); A4 = tri2(np.stack([corners[..., 0], yc - .025, corners[..., 1]], -1)); C.add("xdeck", A4, [0, 1., 0], key=ckey(A4)); log("expressway surface triangles", len(A), "max facet drop vs profile %.3f" % np.abs(y - ref).max(), "at", [(np.round(q[i]).tolist(), round(float(y[i] - ref[i]), 2)) for i in np.argsort(-np.abs(y - ref))[::400][:12]])
    # Lap joints under the feet of the ramps, so no hairline is left between ramp and street.
    lap = []
    for c in ch:
        for e, k, sg in ((0, 0, -1), (1, -1, 1)):
            if c["street"][e] >= 0: t = c["T"][k] * sg; l, r2 = c["lo"][k], c["ro"][k]; q = np.array([l - t * .7, r2 - t * .7, r2 + t * .7, l + t * .7]); lap.append(np.stack([q[:, 0], HF(*q.T) + F.lift(q, np.full(4, F.hs[[id(x) for x in ch].index(id(c)), e])) - .004, q[:, 1]], 1))
    if lap: A3 = tri2(np.array(lap)); C.add("xdeck", A3, [0, 1., 0], key=ckey(A3))
    # ---- edges
    E = defaultdict(list)
    for sd, line in ((-1, "lo"), (1, "ro")):
        for i, c in enumerate(ch):
            e = c[line]; n = len(e) - 1; r = right(c["T"]) * sd; E["a"].append(e[:-1]); E["b"].append(e[1:]); E["o"].append(unit(r[:-1] + r[1:])); E["f"].append(off[i] + np.arange(n)); E["s"].append(np.full(n, sd)); E["c"].append(np.full(n, i))
    E = {k: np.concatenate(v) for k, v in E.items()}; M = (E["a"] + E["b"]) / 2; ey = (Y[E["f"]] + Y[E["f"] + 1]) / 2; hide = np.zeros(len(M), bool)
    for dd in (.3, .9):
        t, p = tree.query(shapely.points(M + E["o"] * dd), predicate="intersects"); hide[t[(ci[p] != E["c"][t]) & F.conn[ci[p], E["c"][t]] & (np.abs(ym[p] - ey[t]) < 1.1)]] = True
    # No parapet where the foot of a ramp lies against a street.
    t, p = R["tree"].query(shapely.points(M + E["o"] * .45), predicate="intersects"); gy = HF(*M[t].T) + R["href"][p]; hide[t[np.abs(gy - ey[t]) < .35]] = True
    merge = E["f"][hide & (E["s"] != 0)]; mside = E["s"][hide]; k = ~hide; E = {n: v[k] for n, v in E.items()}; a, b, o, fi, sd, cc = E["a"], E["b"], E["o"], E["f"], E["s"], E["c"]; ya, yb = F(a - o * .02, Y[fi], who=cc), F(b - o * .02, Y[fi + 1], who=cc); ga, gb = HF(*a.T), HF(*b.T); ha, hb = ya - ga, yb - gb; cvd = cov[fi] & cov[fi + 1]; h = np.minimum(ha, hb); ghost = np.array([c["ghost"] for c in ch])[cc]; n3 = V(o, 0.0); up = np.array([0, 1., 0]); st = tt[fi]; L = np.hypot(*(b - a).T)
    foot = np.minimum(np.array([1e9 if c["street"][0] < 0 else 0 for c in ch])[cc] + st, np.array([1e9 if c["street"][1] < 0 else 0 for c in ch])[cc] + np.array([c["t"][-1] for c in ch])[cc] - st); low = np.clip((foot - 7) / 14, 0, 1)
    Q4 = lambda *c: np.stack(c, 1); uv = lambda y0, y1, y2, y3: np.stack([np.stack([st, y0], 1), np.stack([st + L, y1], 1), np.stack([st + L, y2], 1), np.stack([st, y3], 1)], 1)
    def put(name, m, A, n, U=None, col=(0, 0, 0, 1), hit=False):
        if not m.any(): return
        A, n = A[m], np.broadcast_to(n, (len(m), 3))[m]; U = None if U is None else tri2(U[m]); S.add(name, tri2(A), np.concatenate([n, n]), U, None, np.broadcast_to(np.asarray(col, float), (len(A) * 2, 3, 4)) if np.ndim(col) == 1 else np.concatenate([col[m]] * 2)[:, None])
        if hit: C.add("xwall", tri2(A), np.concatenate([n, n]), key=ckey(tri2(A)))
    ra, rb = np.minimum(.9, np.abs(ha) * 2) * low, np.minimum(.9, np.abs(hb) * 2) * low; ra, rb = np.maximum(ra, .02), np.maximum(rb, .02); ta, tb = np.maximum(ya, np.where(h < 0, ga, ya)) + ra, np.maximum(yb, np.where(h < 0, gb, yb)) + rb; W = .32; ao, bo = a + o * W, b + o * W; z0 = 0 * ta
    op = ~cvd; el = op & (h >= SOLID); so = op & ~el; dep = np.stack([z0, z0, z0, 1 + z0], 1)
    put("xconc", op, Q4(V(a, ya - .06), V(b, yb - .06), V(b, tb), V(a, ta)), -n3, uv(z0, z0, tb - yb, ta - ya)); put("xconc", op, Q4(V(a, ta), V(b, tb), V(bo, tb), V(ao, ta)), up, uv(ta - ya, tb - yb, tb - yb + .3, ta - ya + .3))
    put("xconc", so, Q4(V(ao, np.minimum(ga, ya) - .5), V(bo, np.minimum(gb, yb) - .5), V(bo, tb), V(ao, ta)), n3, uv(z0, z0, tb - gb, ta - ga)); put("xsteel", el, Q4(V(ao, ya - .6), V(bo, yb - .6), V(bo, tb), V(ao, ta)), n3, uv(z0, z0, z0 + 1.5, z0 + 1.5))
    hi = op & (np.maximum(ra, rb) > .25); PH = Q4(V(a, ya - .4), V(b, yb - .4), V(b, tb + .9), V(a, ta + .9)); C.add("xwall", tri2(PH[hi]), np.concatenate([-n3[hi]] * 2), key=ckey(tri2(PH[hi]))); lo = so & (np.minimum(ga, gb) - np.minimum(ya, yb) < 1.5) & hi; PH = Q4(V(ao, ga - .5), V(bo, gb - .5), V(bo, tb), V(ao, ta)); C.add("xwall", tri2(PH[lo]), np.concatenate([n3[lo]] * 2), key=ckey(tri2(PH[lo])))
    # Barriers on top: solid panels, slats, or an open rail with the city behind it.
    axr = AXIS; rel = a - RAINBOW; bridge = (np.abs(rel @ axr) < 420) & (np.abs(rel @ right(axr)) < 60); u = hash01(cc * 3.1 + sd, np.floor(st / 76.0) + 7.7); tower = np.hypot(*(a - [470., 80.]).T) < 520; kind = np.where(bridge | tower | (ghost & (u < .3)), 0, np.where(u < .20, 1, np.where(u < .38, 2, 0))); kind = np.where(np.minimum(ra, rb) < .8, 0, kind); ai, bi = a - o * .25, b - o * .25
    for kd, top in ((1, 2.0), (2, 1.7)):
        m = el & (kind == kd) & ~ghost; c0 = np.stack([z0 + (.25 if kd == 1 else .75), hash01(np.floor(st / 76.0), cc), z0, 1 + z0], 1); mid = a + o * .16, b + o * .16; put("xpanel", m, Q4(V(mid[0], ta), V(mid[1], tb), V(mid[1], tb + top), V(mid[0], ta + top)), -n3, uv(z0, z0, z0 + top, z0 + top), c0); put("xpanel", m, Q4(V(mid[0], ta + top), V(mid[1], tb + top), V(bi, tb + top + .75), V(ai, ta + top + .75)), -n3 * .8 + up * -.6, uv(z0 + top, z0 + top, z0 + top + .85, z0 + top + .85), c0)
    m = op & (kind == 0) & (np.minimum(ra, rb) > .8); mid = a + o * .16, b + o * .16
    for y0 in (.28, .5): put("steel_grey", m, Q4(V(mid[0], ta + y0), V(mid[1], tb + y0), V(mid[1], tb + y0 + .07), V(mid[0], ta + y0 + .07)), -n3); put("steel_grey", m, Q4(V(mid[0], ta + y0), V(mid[1], tb + y0), V(mid[1], tb + y0 + .07), V(mid[0], ta + y0 + .07)), n3)
    e = unit(b - a); put("steel_grey", m, Q4(V(mid[0], ta), V(mid[0] + e * .09, ta), V(mid[0] + e * .09, ta + .56), V(mid[0], ta + .56)), -n3)
    m = op & (np.minimum(ra, rb) > .5) & (np.floor(st / 4.0) % 3 == 0); q = a - o * .02; col = np.where(sd[:, None] < 0, [[1., .95, .85, .16]], [[1., .5, .08, .16]]); put("xlight", m, Q4(V(q, ya + .62), V(q + e * .12, ya + .62), V(q + e * .12, ya + .74), V(q, ya + .74)), -n3, None, col)
    # Tunnels.
    put("xtile", cvd, Q4(V(a, ya - .06), V(b, yb - .06), V(b, yb + ROOF), V(a, ta * 0 + ya + ROOF)), -n3, uv(z0, z0, z0 + ROOF, z0 + ROOF), dep, True)
    m = cvd & (np.floor(st / 4.0) % 2 == 0); q0, q1 = a - o * .28 + e * .6, a - o * .28 + e * 2.3; put("xlight", m, Q4(V(q0, ya + 4.42), V(q1, ya + 4.42), V(q1 + o * .2, ya + 4.62), V(q0 + o * .2, ya + 4.62)), -n3 * .6 - up * .8, None, np.tile([1., .5, .13, .62], (len(a), 1)))
    m = op & (h < -3.4) & (np.floor(st / 4.0) % 4 == 0); put("xlight", m, Q4(V(q0, ya + 3.32), V(q1, ya + 3.32), V(q1 + o * .22, ya + 3.55), V(q0 + o * .22, ya + 3.55)), -n3 * .6 - up * .8, None, np.tile([1., .5, .13, .5], (len(a), 1)))
    lamps = np.concatenate([V(a - o * .9, ya + 4.3)[(cvd | (op & (h < -3.4))) & ((np.floor(st / 4.0) + (sd > 0) * 2) % 4 == 0)]])
    for z, col in ((1.05, [.05, 1., .45, .3]),): m = cvd & (np.floor(st / 4.0) % 25 == 3) & (sd < 0); put("xlight", m, Q4(V(q0, ya + 2.3), V(q0 + e * 1.1, ya + 2.3), V(q0 + e * 1.1, ya + 2.75), V(q0, ya + 2.75)), -n3, None, np.tile(col, (len(a), 1)))
    # Ceilings follow the clipped road surface so they never overlap.
    m = (cv.reshape(-1, 3).min(1) > .5); U = np.stack([tt[ff] + al, 20 + ac], 1).reshape(-1, 3, 2); A2 = A[m] + [0, ROOF, 0]; S.add("xtile", A2, [0, -1., 0], U[m], None, np.broadcast_to([0, 1., 0, 1.], (len(A2), 3, 4))); C.add("xwall", A2, [0, -1., 0], key=ckey(A2))
    # Portals, end caps, dead ends.
    for i, c in enumerate(ch):
        cvv = c["cov"]; r = right(c["T"]); hx = c["y"] - c["g"]; n = len(cvv)
        for k in np.nonzero(cvv[1:] != cvv[:-1])[0]:
            j = k + 1 if cvv[k + 1] else k; face = -1 if cvv[k + 1] else 1; l, rr = c["lo"][j] - r[j] * .5, c["ro"][j] + r[j] * .5; yb0 = c["y"][j] + ROOF - .05; top = max(HF(*l), HF(*rr)) + 1.1; q = np.array([[V(l, yb0), V(rr, yb0), V(rr, top), V(l, top)]]); nn = V(c["T"][j] * face, 0.); S.add("xconc", tri2(q), nn, tri2(np.array([[[0, .5], [9, .5], [9, 2], [0, 2]]])), None, np.broadcast_to([0, 0, 0, 1.], (2, 3, 4))); C.add("xwall", tri2(q), nn, key=ckey(tri2(q))); q2 = q[:, :, :] + nn * .06; q2[:, 2:, 1] = q2[:, :2, 1] + .16; S.add("xlight", tri2(q2), nn, None, None, np.broadcast_to([1., .85, .6, .35], (2, 3, 4))); c.setdefault("portals", []).append((j, face))
        for k in np.nonzero((hx[1:] >= SOLID) != (hx[:-1] >= SOLID))[0]:
            up1 = hx[k + 1] >= SOLID; j = k + 1 if up1 else k; g = min(HF(*c["lo"][j]), HF(*c["ro"][j])) - .5; q = np.array([[V(c["lo"][j], g), V(c["ro"][j], g), V(c["ro"][j], c["y"][j] - .1), V(c["lo"][j], c["y"][j] - .1)]]); nn = V(c["T"][j] * (1 if up1 else -1), 0.); S.add("xconc", tri2(q), nn, tri2(np.array([[[0, 0], [8, 0], [8, 3], [0, 3.]]])), None, np.broadcast_to([0, 0, 0, 1.], (2, 3, 4))); C.add("xwall", tri2(q), nn, key=ckey(tri2(q)))
    ends = defaultdict(lambda: [0, 0])
    for c in ch: ends[c["a"]][0] += 1; ends[c["b"]][1] += 1
    for c in ch:
        for k, j, fc in ((c["a"], 0, 1), (c["b"], -1, -1)):
            if sum(ends[k]) == 1 and c["street"][0 if j == 0 else 1] < 0:
                q = np.array([[V(c["lo"][j], c["y"][j] - .1), V(c["ro"][j], c["y"][j] - .1), V(c["ro"][j], c["y"][j] + 1.3), V(c["lo"][j], c["y"][j] + 1.3)]]); nn = V(c["T"][j] * fc, 0.); U = np.array([[[0, 0], [8, 0], [8, 1.4], [0, 1.4]]], float)
                for s in (1, -1): S.add("xpanel", tri2(q), nn * s, tri2(U), None, np.broadcast_to([1., 0, 0, 1.], (2, 3, 4)))
                C.add("xwall", tri2(q), nn, key=ckey(tri2(q)))
    # ---- girders
    m = (np.minimum(Y[f] - G[f], Y[f + 1] - G[f + 1]) >= SOLID) & ~covq & ~((np.abs((P[f] - RAINBOW) @ AXIS) < 402) & (np.hypot(*(P[f] - RAINBOW).T) < 410)); k = f[m]; c0 = lambda t, u, dy: V(P[k + t] + right(T[k + t]) * u[k + t][:, None], Y[k + t] + dy); wl, wr = -(HWs + bay) - .32, HWs + .32; il, ir = wl * .62, wr * .62; nr = right(T[k]); grey = None
    def soft(u0, d0, u1, d1, nn): g = Q4(c0(0, u0, d0), c0(1, u0, d0), c0(1, u1, d1), c0(0, u1, d1)); U = np.stack([np.stack([tt[k], 0 * k + d0], 1), np.stack([tt[k + 1], 0 * k + d0], 1), np.stack([tt[k + 1], 0 * k + d1], 1), np.stack([tt[k], 0 * k + d1], 1)], 1); S.add("xsteel", tri2(g), np.concatenate([nn, nn]), tri2(U))
    soft(wl, -.6, il, -.75, V(0 * nr, -1.)); soft(wr, -.6, ir, -.75, V(0 * nr, -1.)); soft(il, -.75, il * .94, -1.6, V(-nr, -.15)); soft(ir, -.75, ir * .94, -1.6, V(nr, -.15)); soft(il * .94, -1.6, ir * .94, -1.6, V(0 * nr, -1.))
    paint(ch, S, F, tree, ci, ym, merge, P, Y, HWs, T, tt, nl, cov, off)
    piers(ch, S, C, HF, R, tree, ci, ym, polys)
    # ---- what the ground must make room for
    open_ = ~covq & (np.minimum(Y[f], Y[f + 1]) < gm + .45); deep = open_ & (np.maximum(Y[f], Y[f + 1]) < gm - 4.3)
    grow = lambda m, e: unary_union(shapely.buffer(polys[m], e, quad_segs=1, join_style="mitre", mitre_limit=1.6)) if m.any() else Polygon()
    under = np.minimum(Y[f], Y[f + 1]) < gm + .45; near = (Y[f] - gm > -1.2) & (Y[f] - gm < 9); return dict(cut=grow(open_, .3), deep=grow(deep, .34), below=grow(under, 1.5), polys=polys, ym=ym, gm=gm, cov=covq, lamps=lamps, tree=tree, ci=ci, f=f, solid=grow(~covq & (np.minimum(Y[f], Y[f + 1]) - gm < SOLID), .4))

def paint(ch, S, F, tree, ci, ym, merge, P, Y, HWs, T, tt, nl, cov, off):
    pos = []                                     # (sample index, u0, u1, offset0, offset1, width, colour)
    n = len(P); last = np.zeros(n, bool); last[off[1:] - 1] = True; i = np.nonzero(~last)[0]; R = right(T)
    def strips(i, u0, u1, o0, o1, w, col, keep_inside=False):
        a = P[i] + (P[i + 1] - P[i]) * u0[:, None]; b = P[i] + (P[i + 1] - P[i]) * u1[:, None]; r0 = unit(R[i] * (1 - u0)[:, None] + R[i + 1] * u0[:, None]); r1 = unit(R[i] * (1 - u1)[:, None] + R[i + 1] * u1[:, None]); a, b = a + r0 * o0[:, None], b + r1 * o1[:, None]; ra, rb = Y[i] * (1 - u0) + Y[i + 1] * u0, Y[i] * (1 - u1) + Y[i + 1] * u1; own = np.searchsorted(off, i, side="right") - 1; keep = np.ones(len(i), bool)
        if not keep_inside:
            t, p = tree.query(shapely.points((a + b) / 2), predicate="intersects"); m = (ci[p] != own[t]) & F.conn[ci[p], own[t]] & (np.abs(ym[p] - (ra + rb)[t] / 2) < 1.1); keep[t[m]] = False
        a, b, r0, r1, ra, rb, cc = a[keep], b[keep], r0[keep], r1[keep], ra[keep], rb[keep], cov[i][keep]; w = w / 2; q = np.stack([a - r0 * w, a + r0 * w, b + r1 * w, b - r1 * w], 1); y = F(q.reshape(-1, 2), np.stack([ra, ra, rb, rb], 1).ravel(), who=np.repeat(own[keep], 4)).reshape(-1, 4) + .014; A = np.stack([q[..., 0], y, q[..., 1]], -1); c = np.concatenate([np.broadcast_to(col, (len(a), 3)), cc[:, None]], 1); S.add("xpaint", tri2(A), [0, 1., 0], None, None, np.concatenate([c, c])[:, None])
    z = np.zeros(len(i)); e0, e1 = HWs[i] - .42, HWs[i + 1] - .42; white = (.62, .63, .62)
    for s in (-1, 1): strips(i, z, z + 1, s * e0, s * e1, .16, white)
    ln = nl[i]; k = np.floor(tt[i] / 4.0).astype(int)
    for m in range(1, 5):
        g = (ln > m) & (k % 4 < 2); tight = np.zeros(len(i), bool); o = (m - ln / 2.0) * 3.25; strips(i[g], z[g], z[g] + 1, o[g], o[g], .14, white, True)
    if len(merge): k = merge[np.floor(tt[merge] / 4.0) % 2 == 0]; w = np.minimum(HWs[k], HWs[k + 1]) - .42; one = nl[k] >= 2; k, w = k[one], w[one]; z = np.zeros(len(k)); [strips(k, z, z + .8, s * w, s * w, .3, white, True) for s in ()]
    j = i[(np.floor(tt[i] / 4.0) % 10 == 0) & ~cov[i]]; z = np.zeros(len(j)); q = P[j]; r = R[j] * (HWs[j] - .1)[:, None]; d = T[j] * .11; A = np.stack([q - r - d, q + r - d, q + r + d, q - r + d], 1); y = F(A.reshape(-1, 2), np.repeat(Y[j], 4), who=np.repeat(np.searchsorted(off, j, side="right") - 1, 4)).reshape(-1, 4) + .008; S.add("xpaint", tri2(np.stack([A[..., 0], y, A[..., 1]], -1)), [0, 1., 0], None, None, np.broadcast_to([.045, .045, .05, 0.], (2 * len(j), 3, 4)))

def piers(ch, S, C, HF, R, tree, ci, ym, polys):
    """Single columns with a crosshead where there is room, portal frames over streets where there is not."""
    low = R["low"]; sy = R["href"] + HF(*shapely.get_coordinates(shapely.centroid(R["polys"])).T); bx, beams, skipped, n1, n2 = [], [], 0, 0, 0; lights = []; placed = []
    def free(q, y, i, rad=1.3):
        c = Point(*q).buffer(rad)
        if len(low.query(c, predicate="intersects")) or (sy[R["tree"].query(c, predicate="intersects")] < y - 2).any(): return False
        return not any(ym[p] < y - 2 for p in tree.query(c, predicate="intersects"))
    for i, c in enumerate(ch):
        hx = c["y"] - c["g"]; k = 5
        while k < len(hx) - 3:
            p, T = c["p"][k], c["T"][k]; r = np.array([-T[1], T[0]]); w = c["hw"][k]; y = c["y"][k] - 1.6
            if hx[k] < SOLID + 2.0: k += 2; continue
            if abs((p - RAINBOW) @ AXIS) < 400 and np.hypot(*(p - RAINBOW)) < 420: k += 2; continue
            if any(abs(p[0] - q[0]) + abs(p[1] - q[1]) < 11 and abs(q[2] - y) < 2.5 for q in placed[-400:]): k += 3; continue
            g = float(HF(*p)); base = g - 1.0 if g > 2.6 else -4.0; done = False
            for o in (0, .35, -.35, .7, -.7, 1.05, -1.05, 1.6, -1.6):
                q = p + r * w * o
                if free(q, c["y"][k], i): bx.append((q, T, r, .85, .85 if w < 5 else 1.2, base, y - 1.0)); a, b = min(-w * .7, w * o - .8), max(w * .7, w * o + .8); beams.append((p + r * (a + b) / 2, T, r, .8, (b - a) / 2, y - 1.3, y)); done = True; n1 += 1; break
            if not done:
                leg = []
                for s in (-1, 1):
                    for d in np.arange(w + .5, w + 15, 1.0):
                        q = p + r * s * d
                        if free(q, c["y"][k], i, 1.0): leg.append(s * d); break
                if len(leg) == 2 and leg[1] - leg[0] < 30:
                    for d in leg: bx.append((p + r * d, T, r, .75, .75, base, y - .2))
                    beams.append((p + r * sum(leg) / 2, T, r, .85, (leg[1] - leg[0]) / 2 + .7, y - 1.7, y)); done = True; n2 += 1
            if done: placed.append((p[0], p[1], y)); k += 8
            else: skipped += 1; k += 1
    A, N = cm.boxes(bx); S.add("xsteel", A, N, A[..., [0, 1]] * 1.0); C.add("xwall", A, N, key=ckey(A)); A, N = cm.boxes(beams); S.add("xsteel", A, N, A[..., [0, 1]]); g = A.copy(); g[..., 1] = np.where(A[..., 1] < A[..., 1].mean(), A[..., 1], A[..., 1]); log("piers single", n1, "portals", n2, "no room", skipped)
