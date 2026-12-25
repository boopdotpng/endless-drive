"""Everything that is built 256 m at a time: ground, kerbs, houses with their bays and cornices, lamps, trees, parked cars, wires.
build() forks workers that return finished blobs. Tile keys: g ground and roads, l house walls, d small parts (near only), c collision."""
import json, math, os, re
import compression.zstd as zstd, struct
from collections import defaultdict
from multiprocessing import get_context
import numpy as np
import shapely
from shapely import STRtree
from shapely.geometry import LineString, Point, Polygon, box
from shapely.geometry.polygon import orient
import build_city as bc, city_mesh as cm
import common as co
from city_mesh import hash01, quads
from common import log
TILE, CURB, COVER = 256.0, .14, 6.4
WILD, LAWN, WALK, LOT, SAND, YARD, BED = range(7)
VIC, EDW, STUCCO, SUNSET, FLATS, SHED, SHOP = range(7)
G = {}

# ------------------------------------------------------------------ districts, map metres
def district(x, z):
    """(style, share of others, palette) of ordinary houses here."""
    if x < -1500 and z > 700 and x < -3050: return SUNSET, "pastel"
    if x < -2450 and z < 0: return (SUNSET if hash01(x, z, 3) < .45 else EDW), "pastel"
    if z > 3300: return SUNSET, "pastel"
    if -2100 < x < 100 and z < -3000: return STUCCO, "marina"
    if x > 700 and z < -2100: return (EDW if hash01(x, z, 3) < .7 else FLATS), "cream"
    if x < -900 and z > 900: return (SUNSET if hash01(x, z, 3) < .6 else STUCCO), "pastel"
    return (VIC if hash01(x, z, 3) < .62 else EDW), "painted"
PAL = dict(pastel=[(.86, .80, .68), (.90, .78, .70), (.74, .82, .80), (.88, .86, .74), (.80, .74, .82), (.93, .90, .84), (.72, .80, .72), (.90, .72, .62), (.78, .84, .90), (.94, .87, .66)],
           painted=[(.55, .66, .70), (.80, .72, .52), (.66, .38, .34), (.92, .89, .82), (.52, .60, .48), (.72, .60, .72), (.38, .46, .56), (.86, .66, .50), (.90, .84, .62), (.60, .74, .74), (.50, .36, .40), (.95, .93, .90)],
           marina=[(.95, .92, .85), (.93, .84, .72), (.90, .78, .66), (.96, .95, .92), (.86, .86, .80), (.92, .80, .74)], cream=[(.90, .86, .76), (.84, .76, .64), (.72, .62, .54), (.94, .91, .85), (.78, .74, .70), (.66, .52, .44), (.82, .84, .82)], grey=[(.62, .62, .60), (.70, .66, .58), (.56, .50, .46), (.74, .72, .68), (.50, .54, .58)])

def cells(HF, x0, z0, x1, z1, tol, top=32.0, low=4.0):
    """Terrain triangles covering a box: big where the ground is even, down to 4 m where it bends."""
    out = []; s = top; c = np.stack(np.meshgrid(np.arange(x0, x1, s), np.arange(z0, z1, s), indexing="ij"), -1).reshape(-1, 2)
    while len(c):
        if s > low:
            n = int(s / 4); o = np.arange(n + 1) * 4.0; ox, oz = np.meshgrid(o, o, indexing="ij"); x, z = c[:, 0, None, None] + ox, c[:, 1, None, None] + oz; y = grid(x, z); u, v = ox / s, oz / s; a, b, d, e = y[:, :1, :1], y[:, -1:, :1], y[:, :1, -1:], y[:, -1:, -1:]; plane = np.where(u >= v, a + u * (b - a) + v * (e - b), a + v * (d - a) + u * (e - d)); ok = np.abs(y - plane).max((1, 2)) < tol(c, s)
        else: ok = np.ones(len(c), bool)
        k = c[ok]; x, z = k[:, 0], k[:, 1]; p = lambda dx, dz: np.stack([x + dx, z + dz], 1); out.append(np.concatenate([np.stack([p(0, 0), p(s, 0), p(s, s)], 1), np.stack([p(0, 0), p(s, s), p(0, s)], 1)])); r = c[~ok]; s /= 2; c = np.concatenate([r + [i * s, j * s] for i in (0, 1) for j in (0, 1)]) if len(r) else r
    return np.concatenate(out)
def grid(x, z, a=None):
    a = G["HF"].g if a is None else a; return a[np.clip(np.round((z - bc.GZ0) / 4).astype(int), 0, bc.GNZ - 1), np.clip(np.round((x - bc.GX0) / 4).astype(int), 0, bc.GNX - 1)]
def clip(T, polys):
    """Triangles cut by polygons: (polygon index, triangles)."""
    if len(polys) == 0: return np.zeros(0, int), np.zeros((0, 3, 2))
    g = shapely.polygons(np.concatenate([T, T[:, :1]], 1)); shapely.prepare(polys); t = STRtree(g); p, k = t.query(polys, predicate="intersects"); full = shapely.contains_properly(polys[p], g[k]); cut = shapely.intersection(g[k[~full]], polys[p[~full]]); q, o = cm.flat_parts(cut, .004); ix, C = cm.triangulate(q); return np.concatenate([p[full], p[~full][o][ix]]), np.concatenate([T[k[full]], C])
def solid(g):
    if g.geom_type in ("Polygon", "MultiPolygon"): return g
    return shapely.MultiPolygon([q for p in shapely.get_parts(g) for q in shapely.get_parts(p) if q.geom_type == "Polygon" and q.area > .01])
def both(a, b): return solid(shapely.intersection(a, b, grid_size=.005))
def less(a, b): return solid(shapely.difference(a, b, grid_size=.005))
def pick(tree, g): return tree.geometries[tree.query(g, predicate="intersects")]

# ------------------------------------------------------------------ ground
def ground(t, S, C):
    HF = G["HF"]; x0, z0 = t[0] * TILE, t[1] * TILE; b = box(x0, z0, x0 + TILE, z0 + TILE); w = b.buffer(24, join_style=2); U = shapely.union_all; land = both(G["land"], b)
    if land.is_empty: return
    i = G["rt"].query(w, predicate="intersects"); rp, rc = G["rt"].geometries[i], G["rc"][i]; hole = U(rp).buffer(.01) if len(i) else Polygon(); closed = hole.buffer(1.0, quad_segs=2).buffer(-1.0, quad_segs=2).union(hole) if len(i) else hole; gap = both(less(closed, hole), land); land = less(land, closed); bi = G["bt"].query(w.buffer(20), predicate="intersects"); near = U(G["bt"].geometries[bi]).buffer(26, quad_segs=2) if len(bi) else Polygon(); L = []; rest = land
    st = U(rp[(rc != 0) & (rc != 5)]) if len(i) else Polygon(); ar = shapely.area(G["bt"].geometries[bi]) if len(bi) else np.zeros(0)
    down = x0 > 900 and z0 < -200 or x0 > 1300 and z0 < 1500 or x0 > 3300
    for kind, g in ((WALK, both(solid(st.buffer(3.5, quad_segs=2)), near) if not st.is_empty and not near.is_empty else Polygon()), (BED, G["bed"]), (SAND, U(pick(G["beach"], b))), (LAWN, U(pick(G["park"], b))), (LOT, U(G["bt"].geometries[bi][ar > (260 if down else 900)]).buffer(16, quad_segs=1) if len(bi) else Polygon()), (YARD, near)):
        if g.is_empty: continue
        g = both(solid(g), rest)
        if not g.is_empty: rest = less(rest, g); L.append((kind, g))
    if not rest.is_empty: L.append((WILD, rest))
    P, k = [], []
    for kind, g in L:
        for p in shapely.get_parts(g):
            if p.geom_type == "Polygon" and p.area > .05: P.append(p); k.append(kind)
    if not gap.is_empty:                       # slivers between carriageways are paved level with them
        for p in shapely.get_parts(gap):
            if p.geom_type == "Polygon" and p.area > .02: P.append(p); k.append(-1)
    if not P: return
    P, k = np.array(P, object), np.array(k); tol = lambda c, s: np.where(grid(c[:, 0] + s / 2, c[:, 1] + s / 2, G["near"]) < s * .7 + 5, .06, np.where(s <= 8, .8, .35)); T = cells(HF, x0, z0, x0 + TILE, z0 + TILE, tol); o, F = clip(T, P); f = F.reshape(-1, 2); y = HF(f[:, 0], f[:, 1]); K = k[o]
    e = 1.0; nx, nz = [(HF(f[:, 0] + dx * e, f[:, 1] + dz * e) - HF(f[:, 0] - dx * e, f[:, 1] - dz * e)) / 2 for dx, dz in ((1, 0), (0, 1))]; N = np.stack([-nx, np.ones(len(nx)), -nz], 1); N /= np.linalg.norm(N, axis=1)[:, None]; N = N.reshape(-1, 3, 3); up = np.where(K < 0, 0.0, CURB); A = np.stack([f[:, 0], y + np.repeat(up, 3), f[:, 1]], 1).reshape(-1, 3, 3)
    W2 = np.repeat(np.stack([np.maximum(K, 0), 0 * K], 1)[:, None], 3, 1).astype(float); W2[..., 1] = np.clip(grid(f[:, 0], f[:, 1], G["near"]).reshape(-1, 3), 0, 40); m = K < 0
    if (~m).any(): S.add("ground", A[~m], N[~m], None, W2[~m], None, key=t)
    if m.any(): S.add("road", A[m], N[m], A[m][..., [0, 2]] * .5, [8., 1.], [1, 1, 0, 1.], key=t)
    C.append(A); r = []
    for p in shapely.get_parts(land):
        if p.geom_type != "Polygon": continue
        for ring in [p.exterior, *p.interiors]: s = np.array(shapely.segmentize(ring, 3.0).coords); r.append(np.concatenate([s[:-1], s[1:]], 1))
    if not r: return
    r = np.concatenate(r); mid = (r[:, :2] + r[:, 2:]) / 2; k = (np.abs(mid[:, 0] - x0) > .01) & (np.abs(mid[:, 0] - x0 - TILE) > .01) & (np.abs(mid[:, 1] - z0) > .01) & (np.abs(mid[:, 1] - z0 - TILE) > .01) & (np.hypot(*(r[:, 2:] - r[:, :2]).T) > .01); r = r[k]
    if not len(r): return
    a, b_ = r[:, :2], r[:, 2:]; d = b_ - a; d /= np.maximum(np.hypot(*d.T), 1e-6)[:, None]; n = np.stack([-d[:, 1], d[:, 0]], 1); mid = (a + b_) / 2; n[shapely.contains_xy(land, *(mid + n * .05).T)] *= -1; q = mid + n * 1.5; wet = ~shapely.contains_xy(G["land"], *q.T); ya, yb = HF(*a.T), HF(*b_.T); v = lambda p, y: np.stack([p[:, 0], y, p[:, 1]], 1)
    la, lb = np.where(wet, -2.5, G["surf"](a, ya) - .12), np.where(wet, -2.5, G["surf"](b_, yb) - .12); la, lb = np.minimum(la, ya - .1), np.minimum(lb, yb - .1); q4 = np.stack([v(a, la), v(b_, lb), v(b_, yb + CURB), v(a, ya + CURB)], 1); n3 = np.stack([n[:, 0], 0 * n[:, 0], n[:, 1]], 1); S.add("ground", quads(q4), np.concatenate([n3, n3]), None, np.tile([[[float(WALK), 0.0]]], (2 * len(q4), 3, 1)), None, key=t)
    C.append(quads(q4)[np.tile((ya + CURB - la > .25) | (yb + CURB - lb > .25), 2)])

# ------------------------------------------------------------------ houses
def houses(t, S, C, F, mm):
    HF = G["HF"]; bt, B = G["bt"], G["B"]; x0, z0 = t[0] * TILE, t[1] * TILE; ids = G["btile"].get(t, []); W = defaultdict(list); roofs, ri = [], []; cars = []
    for i in ids:
        b = B[i]; p = orient(b["g"], 1); h = b["h"]; c = np.array(p.exterior.coords); cx, cz = b["c"]; r = [float(hash01(cx, cz, k)) for k in range(6)]; a, e = c[:-1], c[1:]; d = e - a; l = np.hypot(*d.T); k = l > .25; a, e, d, l = a[k], e[k], d[k] / l[k][:, None], l[k]; n = np.stack([d[:, 1], -d[:, 0]], 1); m = (a + e) / 2
        if len(a) < 3: continue
        area = p.area; gy = HF(c[:, 0], c[:, 1]); low = float(gy.min()); other = np.full(len(a), -1e9); q, j = bt.query(shapely.points(m + n * .7), predicate="intersects")
        for u, w in zip(q, j):
            if w != i: other[u] = max(other[u], B[w]["top"])
        # Fronts: walls that look at a street with nothing in between.
        front = np.zeros(len(a), bool); far = np.full(len(a), 99.0); cand = np.nonzero((l > 3.0) & (other < low))[0]
        if len(cand):
            ray = shapely.linestrings(np.stack([m[cand] + n[cand] * .5, m[cand] + n[cand] * 15.0], 1)); q, j = G["rt"].query(ray, predicate="intersects"); dd = shapely.distance(shapely.points(m[cand][q]), G["rt"].geometries[j]); np.minimum.at(far, cand[q], dd)
            for u in cand[far[cand] < 15]: s = LineString([m[u] + n[u] * .5, m[u] + n[u] * max(far[u] - .5, .7)]); front[u] = not any(w != i for w in bt.query(s, predicate="intersects"))
        best = int(np.where(front, l - far * .4, -99).argmax()) if front.any() else -1
        for u in np.nonzero(front)[0]:
            if abs(float(d[u] @ d[best])) > .5 and u != best and l[u] < l[best] * .5: front[u] = False
        base = float(HF(*(m[best] + n[best] * .4))) + CURB if best >= 0 else low + .2; top = b["top"]; H = top - base; key = "house"; st, pal = district(cx, cz); wf = l[best] if best >= 0 else 8.0; street = G["cls_at"](m[best] + n[best] * (far[best] + 1.5)) if best >= 0 else 4
        big = h > 21 or area > 900 and h > 9
        if big: key = "facade"; st = cm.style_of(b["yr"], h, r[0]); tint = (cm.GLASS[int(r[1] * 4.99)] if st > .8 else np.array(PAL["cream" if r[2] < .6 else "grey"][int(r[1] * 4.99)]) * .85) * (.85 + .25 * r[2])
        else:
            if area > 650 or b["tag"] in ("industrial", "warehouse", "garage", "garages", "service", "shed") or best < 0 and area > 300: st, pal = SHED, "grey"
            elif wf > 11 or area > 330: st = FLATS if st != VIC or r[4] < .5 else EDW
            if street <= 3 and best >= 0 and h > 5 and r[5] < (.62 if street < 3 else .4) and st != SHED and cz < 3000: st = SHOP
            P_ = PAL[pal]; tint = np.array(P_[int(r[1] * (len(P_) - .01))]) * (.88 + .2 * r[2])
        tint = np.clip(tint, 0, 1); col = [*tint, max(r[3], .01)]; show = (other < top - .4) & (l > .3); bot = low - .9 if not big else low - 1.2
        for u in np.nonzero(show)[0]:
            w2 = (h, st) if big else (math.floor(H * 10) + min(l[u], 60) / 64, st + (10 if front[u] else 0)); yb = max(bot, other[u] - .3) if other[u] > -1e8 else bot; g0 = low if big else base; W[key].append(([[e[u, 0], yb, e[u, 1]], [a[u, 0], yb, a[u, 1]], [a[u, 0], top, a[u, 1]], [e[u, 0], top, e[u, 1]]], [n[u, 0], 0, n[u, 1]], [[0, yb - g0], [l[u], yb - g0], [l[u], top - g0], [0, top - g0]], w2, col))
            if yb < low + 1: C.append(np.array(W[key][-1][0])[[[0, 1, 2], [0, 2, 3]]] - [[[0, max(top - low - 14, 0) * z, 0] for z in zz] for zz in ((0, 0, 1), (0, 1, 1))])
        roofs.append(p); ri.append((top, *col, H, key == "house"))
        if best >= 0 and not big and st != SHED: dress(mm, t, st, b, m[best], d[best], n[best], l[best], base, H, far[best], tint, r)
        elif area > 250 and h > 9 and r[4] < .7:                 # roof huts
            q = p.representative_point(); mm(t, "hut", (q.x, top, q.y), n[max(best, 0)], (3 + 3 * r[1], 2.2 + r[2], 3 + 4 * r[3]), (*tint * .8, r[0]))
        far_box(F, b, tint, st, h, r, big, base, top, m, n, l, other, a, e)
    for key, L in W.items():
        P = np.array([w[0] for w in L], float); N = np.array([w[1] for w in L], float); U = np.array([w[2] for w in L], float); W2 = np.repeat(np.array([w[3] for w in L], float)[:, None], 3, 1); Q = np.repeat(np.array([w[4] for w in L], float)[:, None], 3, 1); S.add(key, quads(P), np.concatenate([N, N]), np.concatenate([U[:, [0, 1, 2]], U[:, [0, 2, 3]]]), np.concatenate([W2, W2]), np.concatenate([Q, Q]), key=t)
    if roofs:
        ix, T = cm.triangulate(np.array(roofs, object)); I = np.array(ri, float)[ix]
        for hs, key in ((1, "house"), (0, "facade")):
            k = I[:, 6] == hs
            if k.any(): f, J = T[k], I[k]; S.add(key, np.stack([f[..., 0], np.repeat(J[:, :1], 3, 1), f[..., 1]], 2), [0, 1., 0], f, np.repeat(np.stack([J[:, 5], -1 + 0 * J[:, 0]], 1)[:, None], 3, 1), np.repeat(J[:, None, 1:5], 3, 1), key=t)

def dress(mm, t, st, b, m, d, n, w, base, H, far, tint, r):
    """Bays, cornices, gables, stoops and garage hoods for one front. d runs with the wall, the viewer's left is +d."""
    if H < 5.2 or w < 3.6: 
        if st != SHOP and w > 3.6: mm(t, "cornice", (m[0], base + H - .1, m[1]), n, (w * .98, .35, .25), (*tint, st + .99 * r[3]))
        return
    f0 = 2.95 if st != SHOP else 3.9; up = H - f0; fl = max(round(up / 3.1), 1); trim = np.clip(tint * .35 + .62, 0, 1) if r[4] < .7 else tint * .55; side = 1 if r[0] < .5 else -1; put = lambda kind, along, y, s, c, out=0.0: mm(t, kind, (m[0] + d[0] * along + n[0] * out, base + y, m[1] + d[1] * along + n[1] * out), n, s, (*c, st + .99 * r[3]))
    ch = {VIC: .75, EDW: .7, STUCCO: .4, SUNSET: .4, FLATS: .5, SHOP: .6}[st]; put("cornice", 0, H - ch + .12, (w + .06, ch, .55 if st in (VIC, EDW, SHOP) else .28), trim)
    bw = min(max(w * .42, 2.2), 3.2); nb = 1 if w < 8.2 else 2 if w < 13.5 else int(w / 5.5); hb = up - ch - .15; deep = .85 if far > 2.6 else .45
    if st == SUNSET: put("bay" if r[2] < .55 else "box", side * w * .16, f0, (min(w * .52, 4.2), min(hb, 2.6), .55), tint)
    elif st == STUCCO: put("round" if r[2] < .6 else "bay", side * w * .17 if nb == 1 else 0, f0, (min(w * .5, 3.8), hb, .8), tint)
    elif nb == 1: put("bay" if r[2] < .8 else "box", side * w * .2, f0, (bw, hb + (.0 if st != VIC else .0), deep), tint)
    else:
        for k in range(nb): put("bay", ((k + .5) / nb - .5) * w * .92, f0, (min(w / nb * .5, 3.0), hb, deep), tint)
    if st == VIC and nb == 1 and r[1] < .5: put("gable", 0, H, (w * .98, 1.5 + w * .16, 8.0), tint)
    elif st in (SUNSET, STUCCO) and r[1] < .5: put("hood", 0, H - .02, (w * .9, .9, .9), (.52, .27, .18))      # a strip of clay tiles
    if far > 5.4 and st in (VIC, EDW): put("stoop", -side * w * .3, 0, (1.5, 1.35, 2.3), (.60, .56, .52))

def far_box(F, b, tint, st, h, r, big, base, top, m, n, l, other, a, e):
    """Skyline version: the walls that show and a flat roof."""
    q = b["g"].minimum_rotated_rectangle
    if q.geom_type != "Polygon" or b["g"].area < 45 or h < 5: return
    if b["g"].area < .7 * q.area: q = shapely.affinity.scale(q, *(2 * [math.sqrt(b["g"].area / q.area)]))
    c = np.array(orient(q, 1).exterior.coords)[:4]; k = (math.floor(b["c"][0] / 1024), math.floor(b["c"][1] / 1024)); w2 = (h, st) if big else (math.floor((top - base) * 10) + .12, st); col = [*tint, max(r[3], .01)]; name = "facade" if big else "house"; g0 = base; o = other[(np.abs(l) > 0)]
    for i in range(4):
        p, s = c[i], c[(i + 1) % 4]; w = s - p; L = math.hypot(*w)
        if L < .5: continue
        v = np.array([w[1], -w[0]]) / L; j = int(((n @ v) * l).argmax())
        if n[j] @ v > .7 and other[j] > top - .8: continue
        F[name].append((k, [[s[0], base - 7, s[1]], [p[0], base - 7, p[1]], [p[0], top, p[1]], [s[0], top, s[1]]], [v[0], 0, v[1]], [[0, -7], [L, -7], [L, top - g0], [0, top - g0]], w2, col))
    F[name].append((k, [[c[0, 0], top, c[0, 1]], [c[1, 0], top, c[1, 1]], [c[2, 0], top, c[2, 1]], [c[3, 0], top, c[3, 1]]], [0, 1., 0], c.tolist(), (w2[0], -1), col))

# ------------------------------------------------------------------ street life
def street(t, mm, C):
    HF, surf, X = G["HF"], G["surf"], G["X"]; b = box(t[0] * TILE, t[1] * TILE, t[0] * TILE + TILE, t[1] * TILE + TILE); inside = lambda p: t[0] * TILE <= p[0] < (t[0] + 1) * TILE and t[1] * TILE <= p[1] < (t[1] + 1) * TILE; clear = lambda p, r, tree: not len(tree.query(Point(*p), predicate="dwithin", distance=r)); lamps, trees, cars = [], [], []
    for ci in G["ct"].query(b.buffer(12), predicate="intersects"):
        c = G["chains"][ci]; hs = G["h"][c["s"]]; cls = c["cls"]; a0, a1 = c["trim"][0] + 3, c["L"] - c["trim"][1] - 3
        if a1 - a0 < 4 or (G["deck"][c["s"]] < 0).all(): continue
        tt, v = G["prof"][ci]; m0 = max(c["n"]); lw = min(3.75, 2 * float(c["hw"].min()) / m0); road_y = lambda s: float(np.interp(s, tt, v))
        def frame(s): p, hw = cm.at(c, X, s, c["hw"]); d = cm.at(c, X, s + 1) - cm.at(c, X, s - 1); d /= max(np.hypot(*d), 1e-6); return p, float(hw), d, np.array([-d[1], d[0]])
        for k, s in enumerate(np.arange(a0 + 3, a1, 34.0)):
            p, hw, d, r = frame(s); hh = float(np.interp(s, c["t"], hs)); tun = np.interp(s, c["t"], (G["deck"][c["s"]] < 0).astype(float)) > .1
            if tun: continue
            for sd in ((1, -1) if (k + ci) % 2 else (-1, 1)):
                q = p + r * sd * (hw + (.14 if abs(hh) > .4 else .7))
                if inside(q) and clear(q, .2, G["rt"]) or inside(q) and hh > 1: mm(t, "lamp", (q[0], road_y(s) + (CURB if abs(hh) < .4 else 0), q[1]), r * sd, (1, 1, 1), (0.0 if cls < 3 or cls == 5 else 1.0, float(hash01(q[0], q[1])), 0, 0)); break
        if cls in (0, 5) or np.abs(hs).max() > .4: continue
        park = c["hw"].min() - 2.0 >= (m0 / 2 - .5) * lw + 1.2 and c["hw"].min() > 3.3 and cls >= 1
        if c["one"] and m0 == 1 and c["hw"].min() > 3.7: park = True
        built = G["busy"](cm.at(c, X, c["L"] / 2))
        if park and built and not c.get("crooked"):
            for sd in (1, -1):
                for s in np.arange(a0 + 2 + 2 * hash01(ci, sd), a1 - 2.6, 6.1):
                    s += .5 * float(hash01(s, ci, sd)); u = float(hash01(s * 1.7, ci + .3, sd))
                    if u > .56: continue
                    p, hw, d, r = frame(s); q = p + r * sd * (hw - 1.02)
                    if not inside(q): continue
                    ya, yb = road_y(s + 1.3), road_y(s - 1.3); fw = d if sd > 0 or c["one"] else -d; gr = (ya - yb) / 2.6 * (1 if sd > 0 or c["one"] else -1); kind = "sedan" if u < .30 else "van" if u < .35 else "hatch"; pal = CARS[int(u * 997) % len(CARS)]
                    # Wheels to the kerb: facing downhill turned towards it, uphill away from it.
                    turn = 0.0 if abs(gr) < .05 else (.55 if gr < 0 else -.55) * (1 if (sd > 0) else -1 if c["one"] else 1); car(mm, t, kind, (q[0], (ya + yb) / 2 + .01, q[1]), fw, gr, (*pal, 2 + turn)); solid_car(C, (q[0], (ya + yb) / 2, q[1]), fw, gr)
        if built and cls >= 1 and c["hw"].min() > 3.4:
            palms = c["name"] in ("The Embarcadero", "Dolores Street") or c["name"] == "Market Street" and hash01(ci, 3) < .6
            for sd in (1, -1):
                for s in np.arange(a0 + 5, a1 - 3, 9.0):
                    if hash01(s, ci + .7, sd) > (.55 if palms else .22): continue
                    p, hw, d, r = frame(s); q = p + r * sd * (hw + .95)
                    if inside(q) and clear(q, .5, G["rt"]) and clear(q, .9, G["bt"]): k = .5 + .3 * float(hash01(q[0], q[1], 4)); mm(t, "palm" if palms else "tree", (q[0], float(HF(*q)) + CURB, q[1]), d, (k * 1.3,) * 3 if palms else (k,) * 3, (float(hash01(*q)), float(hash01(*q, 2)), 0, 0))
    # Woods, parks and the trees OSM knows one by one.
    x, z = np.meshgrid(np.arange(t[0] * TILE + 4, t[0] * TILE + TILE, 9.5), np.arange(t[1] * TILE + 4, t[1] * TILE + TILE, 9.5)); q = np.stack([x.ravel(), z.ravel()], 1); q = q + np.stack([hash01(q[:, 0], q[:, 1]) - .5, hash01(q[:, 1], q[:, 0], 2) - .5], 1) * 7; w = np.zeros(len(q), bool); w[G["wood"].query(shapely.points(q), predicate="intersects")[0]] = True; pk = np.zeros(len(q), bool); pk[G["park"].query(shapely.points(q), predicate="intersects")[0]] = True; y = HF(q[:, 0], q[:, 1]); clump = hash01(np.floor(q[:, 0] / 38), np.floor(q[:, 1] / 38)); u = hash01(q[:, 0], q[:, 1], 7); hill = y > 150; keep = (w & (u < .8)) | (pk & ~hill & (clump > .5) & (u < .55)); extra = G["osm_trees"].get(t, np.zeros((0, 2))); q = np.concatenate([q[keep], extra]); y = HF(q[:, 0], q[:, 1]); bad = np.zeros(len(q), bool)
    for tree, r in ((G["rt"], 2.6), (G["bt"], 2.2), (G["pitch"], .5)): bad[tree.query(shapely.points(q), predicate="dwithin", distance=r)[0]] = True
    w = np.zeros(len(q), bool); w[G["wood"].query(shapely.points(q), predicate="intersects")[0]] = True
    for p, yy, ww in zip(q[~bad], y[~bad], w[~bad]):
        if not shapely.contains_xy(G["land"], *p): continue
        u = [float(hash01(*p, k)) for k in range(3)]; k = .75 + .6 * u[0]; mm(t, ("pine" if u[1] < .72 else "tree") if ww or p[0] < -1500 else "tree" if u[1] < .8 else "pine", (p[0], float(yy) + .05, p[1]), (math.cos(u[2] * 6.3), math.sin(u[2] * 6.3)), (k, k * (.9 + .35 * u[1]), k), (u[2], u[1], 0, 0))

CARS = [(.62, .10, .08), (.75, .72, .62), (.16, .22, .36), (.52, .42, .28), (.86, .85, .82), (.10, .10, .11), (.34, .42, .34), (.60, .62, .64), (.44, .16, .12), (.80, .66, .30), (.26, .40, .52), (.40, .30, .22), (.70, .72, .74)]
def car(mm, t, kind, p, f, gr, custom):
    k = 1 / math.sqrt(1 + gr * gr); fw = np.array([f[0] * k, gr * k, f[1] * k]); r = np.array([-f[1], 0, f[0]]); u = np.cross(r, fw); G["raw"](t, kind, p, r, u, -fw, custom)
def solid_car(C, p, f, gr):
    r = np.array([-f[1], f[0]]) * .82; a = np.array(p); q = [a + [f[0] * s * 2.1 + r[0] * o, gr * s * 2.1, f[1] * s * 2.1 + r[1] * o] for s, o in ((1, 1), (1, -1), (-1, -1), (-1, 1))]; P = np.array([[q[i] + np.array([0, .25, 0]), q[(i + 1) % 4] + np.array([0, .25, 0]), q[(i + 1) % 4] + np.array([0, 1.25, 0]), q[i] + np.array([0, 1.25, 0])] for i in range(4)]); C.append(quads(P))

def wires(t):
    """Contact wires over the streetcar lines with a span wire and two poles every thirty metres."""
    out = []; b = box(t[0] * TILE, t[1] * TILE, t[0] * TILE + TILE, t[1] * TILE + TILE); o = np.array([t[0] * TILE, 0, t[1] * TILE])
    for i in G["wt"].query(b, predicate="intersects"):
        p = G["wl"][i]; L = LineString(p[:, [0, 2]]); s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(p[:, [0, 2]], axis=0).T))]); q = np.append(np.arange(0, s[-1], 30.0), s[-1]); P = np.stack([np.interp(q, s, p[:, k]) for k in range(3)], 1)
        for a, e, u in zip(P, P[1:], range(len(P))):
            m = (a + e) / 2
            if not (b.bounds[0] <= m[0] < b.bounds[2] and b.bounds[1] <= m[2] < b.bounds[3]): continue
            out.append([*(a + [0, 5.9, 0] - o), *(e + [0, 5.9, 0] - o), .12]); d = (e - a)[[0, 2]]; d /= max(np.hypot(*d), 1e-6); r = np.array([-d[1], d[0]]); out.append([*(a + [r[0] * 8, 6.6, r[1] * 8] - o), *(a + [-r[0] * 8, 6.6, -r[1] * 8] - o), .6])
    return out

# ------------------------------------------------------------------ one tile
def pack(arrays):
    b = bytearray(struct.pack("<I", len(arrays)))
    for name, a in arrays.items(): raw = np.ascontiguousarray(a).tobytes(); nb = name.encode(); b += struct.pack("<I", len(nb)) + nb + b"\0" * (-len(nb) % 4) + struct.pack("<I", len(raw)) + raw + b"\0" * (-len(raw) % 4)
    return zstd.compress(bytes(b), 9), len(b)
NEAR = {"paint", "rail", "slot"}
def one(t):
    S, C, F, out = cm.Soup(), [], defaultdict(list), {}; M = defaultdict(list); org = np.array([t[0] * TILE, 0, t[1] * TILE])
    def raw(t, kind, p, x, y, z, custom): M[kind].append([x[0], y[0], z[0], p[0] - org[0], x[1], y[1], z[1], p[1], x[2], y[2], z[2], p[2] - org[2], *custom])
    def mm(t, kind, p, n, s, custom):          # local +z looks along n, x to the viewer's right
        raw(t, kind, p, (n[1] * s[0], 0, -n[0] * s[0]), (0, s[1], 0), (n[0] * s[2], 0, n[1] * s[2]), custom)
    G["raw"] = raw; ground(t, S, C); houses(t, S, C, F, mm); street(t, mm, C); T = S.tiles().get(t, {}); base = G["S"].get(t, {}); g, l, d = {}, {}, {}
    for nm in set(T) | set(base):
        parts = [q[nm] for q in (T, base) if nm in q]; a = [None if parts[0][i] is None else np.concatenate([p[i] for p in parts]) for i in range(5)]; cm.surf(d if nm in NEAR else l if nm in ("house", "facade") else g, nm, a, org)
    for k, v in M.items(): (g if k in ("lamp", "tree", "pine", "palm") else d)["mm_" + k] = np.array(v, "<f4")
    w = wires(t)
    if w: d["wire"] = np.array(w, "<f4")
    for k, a in (("g", g), ("l", l), ("d", d)):
        if a: out["%s%d,%d" % (k, *t)] = pack(a)
    A = np.concatenate([a for a in C if len(a)]) if any(len(a) for a in C) else np.zeros((0, 3, 3)); K = cm.ckey(A) if len(A) else np.zeros((0, 2))
    for i in (0, 1):
        for j in (0, 1):
            c = (t[0] * 2 + i, t[1] * 2 + j); mine = A[np.clip(K[:, 0], t[0] * 2, t[0] * 2 + 1).astype(int) * 0 + ((np.clip(K[:, 0], t[0] * 2, t[0] * 2 + 1) == c[0]) & (np.clip(K[:, 1], t[1] * 2, t[1] * 2 + 1) == c[1])) > 0] if len(A) else A; L = G["C"].get(c, []) + ([mine] if len(mine) else [])
            if L: q = np.concatenate(L); g_ = np.cross(q[:, 1] - q[:, 0], q[:, 2] - q[:, 0]); q = q[(g_ ** 2).sum(1) > 1e-8]; out["c%d,%d" % c] = pack({"f": np.round(q.reshape(-1, 3) - [c[0] * 128.0, 0, c[1] * 128.0], 3).astype("<f4")})
    tri = {k: len(v) // 3 for q in (g, l, d) for k, v in q.items() if k.endswith(".i")}; return t, out, dict(F), tri, {k: len(v) for k, v in M.items()}

def build(D, R, polys, own, chains, J, surf, HF, S, cells_, rails, dead, P):
    n0 = R["nj"]; Q = R["Q"]; jc = [min(chains[a["c"]]["cls"] for a in A) for A in J.values()]; cls = np.array([jc[i] if i < n0 else chains[Q[i - n0][1]]["cls"] if i < n0 + len(Q) else 4 for i in own]); hmin, hmax = R["min_h"][own], R["max_h"][own]; low = (hmin < 1.0) & (hmax > -COVER); G["rt"] = STRtree(polys[low]); G["rc"] = cls[low]; high = STRtree(polys[hmin >= 1.0]); hh = hmin[hmin >= 1.0]
    # Footprints: clear of the streets, low enough for the decks above.
    B = []; bl = pickle_load(co.CACHE + "/bld.pkl"); gone = replaced(); geo = np.array([b["g"] for b in bl], object); grown = shapely.buffer(polys[low], .45, quad_segs=1, join_style="mitre", mitre_limit=1.5); a, b = STRtree(geo).query(grown, predicate="intersects"); hit = defaultdict(list); [hit[j].append(i) for i, j in zip(a, b)]; a, b = STRtree(geo).query(polys[hmin >= 1.0], predicate="intersects"); over = defaultdict(lambda: 1e9)
    for i, j in zip(a, b): over[j] = min(over[j], hh[i])
    for j, q in enumerate(bl):
        if q["id"] in gone: continue
        gs = [q["g"]]; h = q["h"]
        if j in hit: gs = [p for p in shapely.get_parts(q["g"].difference(shapely.union_all(grown[hit[j]])))]
        if over[j] < h + 1.6: h = over[j] - 1.8
        if h < 2.2: continue
        for p in gs:
            if p.geom_type == "Polygon" and p.area > 14: p = p.simplify(.1); c = p.representative_point(); B.append({**q, "g": p, "h": h, "c": (c.x, c.y)})
    ring = [np.array(b["g"].exterior.coords) for b in B]; y = HF(*np.concatenate(ring).T); o = np.concatenate([[0], np.cumsum([len(r) for r in ring])]); tile = defaultdict(list)
    for i, b in enumerate(B): g = y[o[i]:o[i + 1]]; b["top"] = float(np.median(g)) + b["h"]; b["top"] = max(b["top"], float(g.max()) + min(b["h"], 2.6)); tile[(math.floor(b["c"][0] / TILE), math.floor(b["c"][1] / TILE))].append(i)
    log("footprints", len(B)); lay = [(e.get("tags", {}), co.polygon(e)) for e in co.load("land") if e["type"] != "node" and ("geometry" in e or "members" in e) and "highway" not in e.get("tags", {}) and "railway" not in e.get("tags", {})]; T = lambda f: STRtree(np.array([g for k, g in lay if g is not None and f(k)], object)); flat_ = lambda f: G.__setitem__
    G.update(HF=HF, surf=surf, land=D["land_u"], bt=STRtree(np.array([b["g"] for b in B], object)), B=B, btile=tile, near=np.load(bc.CACHE + "/near.npy"), chains=chains, X=D["X"], h=D["h"], deck=D["deck"], prof=D["prof"], S=S, C=cells_, beach=T(lambda k: k.get("natural") == "beach"), park=T(lambda k: k.get("leisure") in ("park", "golf_course", "pitch", "garden") or k.get("landuse") in ("grass", "recreation_ground", "garden")), wood=T(lambda k: k.get("natural") == "wood" or k.get("landuse") == "forest"), pitch=T(lambda k: k.get("leisure") == "pitch"))
    for c in chains: c["name"] = D["ways"][c["e"][0][0]]["name"]; c["crooked"] = D["ways"][c["e"][0][0]].get("crooked", False)
    crooked = [LineString(D["X"][c["s"]]) for c in chains if c["crooked"]]; G["bed"] = shapely.union_all(crooked).convex_hull.buffer(3.5) if crooked else Polygon(); G["ct"] = STRtree(np.array([LineString(D["X"][c["s"]]) for c in chains], object)); shapely.prepare(G["land"]); bt = G["bt"]
    G["busy"] = lambda p: len(bt.query(Point(*p), predicate="dwithin", distance=30)) >= 2
    rt, rc = G["rt"], G["rc"]; G["cls_at"] = lambda p: (lambda i: int(rc[i].min()) if len(i) else 4)(rt.query(Point(*p), predicate="dwithin", distance=1.0)); G["wl"] = [r["p"] for r in rails if r["wire"] and len(r["p"]) > 1]; G["wt"] = STRtree([LineString(p[:, [0, 2]]) for p in G["wl"]]); trees = defaultdict(list)
    for e in co.load("controls"):
        if e.get("tags", {}).get("natural") == "tree": p = co.proj(e["lon"], e["lat"]); trees[(math.floor(p[0] / TILE), math.floor(p[1] / TILE))].append(p)
    G["osm_trees"] = {k: np.array(v) for k, v in trees.items()}; bb = shapely.bounds(G["land"]); c2t = {(cx // 2, cz // 2) for cx, cz in cells_}; todo = [(i, j) for i in range(int(bc.GX0 // TILE), int((bc.GX0 + bc.CITY.GRID[2]) // TILE)) for j in range(int(bc.GZ0 // TILE), int((bc.GZ0 + bc.CITY.GRID[3]) // TILE)) if G["land"].intersects(box(i * TILE, j * TILE, i * TILE + TILE, j * TILE + TILE)) or (i, j) in S or (i, j) in c2t]
    only = os.environ.get("SF_ONLY")           # x,z,radius: a quick bake of one neighbourhood
    if only: ox, oz, r = map(float, only.split(",")); todo = [t for t in todo if math.hypot(t[0] * TILE + 128 - ox, t[1] * TILE + 128 - oz) < r]
    todo.sort(key=lambda t: -len(tile.get(t, []))); log("tiles", len(todo)); far = defaultdict(lambda: defaultdict(list)); tri, cnt = defaultdict(int), defaultdict(int); most = []
    with get_context("fork").Pool(10) as pool:
        for t, out, F, tr, mm in pool.imap_unordered(one, todo, chunksize=2):
            for k, (z, n) in out.items(): P.idx[k] = [P.f.tell(), len(z), n]; P.f.write(z)
            for nm, L in F.items():
                for q in L: far[q[0]][nm].append(q[1:])
            for k, v in tr.items(): tri[k] += v
            for k, v in mm.items(): cnt[k] += v
            most.append((sum(tr.values()), t))
    most.sort(reverse=True); log("triangles", dict(tri)); log("props", dict(cnt)); log("heaviest tiles", most[:4])
    for t, L in far.items():
        a = {}
        for nm, q in L.items(): Pq = np.array([v[0] for v in q], float); N = np.array([v[1] for v in q], float); U = np.array([v[2] for v in q], float); W2 = np.repeat(np.array([v[3] for v in q], float)[:, None], 3, 1); K = np.repeat(np.array([v[4] for v in q], float)[:, None], 3, 1); s = cm.Soup(); s.add(nm, quads(Pq), np.concatenate([N, N]), np.concatenate([U[:, [0, 1, 2]], U[:, [0, 2, 3]]]), np.concatenate([W2, W2]), np.concatenate([K, K]), key=t); cm.surf(a, nm, s.tiles()[t][nm], np.array([t[0] * 1024., 0, t[1] * 1024.]))
        P.put("s%d,%d" % t, a)
    # The land from afar: 32 m triangles that stay under the fine ground.
    H = D["H"]; m = H.copy()
    for ax in (0, 1):
        for s in (1, 2, 4): m = np.minimum(m, np.minimum(np.roll(m, s, ax), np.roll(m, -s, ax)))
    f = (m - 1.6)[::8, ::8]; nz, nx = f.shape; ii, jj = np.meshgrid(np.arange(nx - 1), np.arange(nz - 1)); ii, jj = ii.ravel(), jj.ravel(); cx, cz = bc.GX0 + ii * 32 + 16, bc.GZ0 + jj * 32 + 16; k = f[jj, ii] + f[jj + 1, ii + 1] > -4.5; ii, jj, cx, cz = ii[k], jj[k], cx[k], cz[k]; kind = np.full(len(ii), WILD); pts = shapely.points(cx, cz); kind[np.unique(G["bt"].query(pts, predicate="dwithin", distance=40)[0])] = LOT; kind[np.unique(G["park"].query(pts, predicate="intersects")[0])] = LAWN; kind[np.unique(G["wood"].query(pts, predicate="intersects")[0])] = 7; kind[np.unique(G["beach"].query(pts, predicate="dwithin", distance=8)[0])] = SAND; kind[(kind == LAWN) & (H[jj * 8 + 4, ii * 8 + 4] > 150)] = WILD
    gz, gx = np.gradient(f, 32.0); nn = np.stack([-gx, np.ones_like(gx), -gz], -1); nn /= np.linalg.norm(nn, axis=-1)[..., None]; v = lambda a, b: np.stack([bc.GX0 + (ii + a) * 32.0, f[jj + b, ii + a], bc.GZ0 + (jj + b) * 32.0], 1); w = lambda a, b: nn[jj + b, ii + a]; A = np.concatenate([np.stack([v(0, 0), v(1, 0), v(1, 1)], 1), np.stack([v(0, 0), v(1, 1), v(0, 1)], 1)]); N = np.concatenate([np.stack([w(0, 0), w(1, 0), w(1, 1)], 1), np.stack([w(0, 0), w(1, 1), w(0, 1)], 1)]); s = cm.Soup(); s.add("ground", A, N, None, np.repeat(np.stack([np.tile(kind, 2), np.full(2 * len(kind), 40.0)], 1)[:, None], 3, 1), None, key=np.floor(A.mean(1)[:, [0, 2]] / 1024))
    for t, q in s.tiles().items(): a = {}; cm.surf(a, "ground", q["ground"], np.array([t[0] * 1024., 0, t[1] * 1024.])); P.put("f%d,%d" % t, a)
    return dict(tri)

def pickle_load(f):
    import pickle; return pickle.load(open(f, "rb"))
def replaced():
    """OSM ids that src/landmarks/sf models by hand."""
    f = os.path.join(co.HERE, "..", "..", "..", "src", "landmarks", "sf", "replaced.json")
    return set(json.load(open(f))) if os.path.exists(f) else set()
