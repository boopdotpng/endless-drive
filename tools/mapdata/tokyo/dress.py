"""Street dressing for Tokyo: poles and cables, signals, crossings, shop signs, vending machines, lanterns, roofs, and the expressway's own signs."""
from collections import defaultdict
import shapely, shapely.ops
from shapely import STRtree
from shapely.geometry import Point
from common import *
from city_mesh import TILE, CURB, at, hash01, quads
from city_props import Props, yaw_of
from express import unit, right
from xmesh import V, tri2
import signs

# lon, lat, radius, sign density, screens
ZONES = [(139.7030, 35.6945, 420, 1.0, .06), (139.7015, 35.6910, 330, .9, .05), (139.7003, 35.6598, 380, 1.0, .10), (139.6985, 35.6580, 300, .8, .01), (139.7725, 35.6985, 420, .95, .03), (139.7640, 35.6715, 520, .75, .012), (139.7580, 35.6665, 380, .85, .004), (139.7318, 35.6628, 420, .85, .01), (139.7710, 35.6925, 380, .65, .002),
         (139.7370, 35.6745, 300, .7, .004), (139.7100, 35.6470, 350, .6, 0), (139.7250, 35.6265, 350, .6, 0), (139.7570, 35.6480, 350, .4, 0), (139.7280, 35.6480, 300, .4, 0), (139.7770, 35.6840, 420, .4, 0), (139.7030, 35.6710, 320, .55, .002), (139.7360, 35.6560, 300, .5, 0), (139.7830, 35.6640, 400, .35, 0)]
QUIET = [(139.7528, 35.6850, 900), (139.6993, 35.6765, 650), (139.7280, 35.6780, 380)]       # palace, shrine and imperial grounds
SCRAMBLE = (139.70055, 35.65952)

class Board:
    """Textured quads for one surface."""
    def __init__(s): s.P, s.N, s.U, s.C = [], [], [], []
    def add(s, a, b, y0, y1, n, cell, glow=1.0, two=False, dy=0.0):
        """a, b: ends of the lower edge in map xz. Text reads correctly from the side n points to."""
        rt = np.array([n[1], -n[0]]); a, b = (np.asarray(a, float), np.asarray(b, float))
        if (b - a) @ rt < 0: a, b = b, a
        u0, v0, u1, v1 = signs.CELL[cell]; f = float(hash01(a[0], a[1], y0))
        s.P.append([[a[0], y0, a[1]], [b[0], y0, b[1]], [b[0], y1, b[1]], [a[0], y1, a[1]]]); s.N.append([n[0], 0, n[1]]); s.U.append([[u0, v1], [u1, v1], [u1, v0], [u0, v0]]); s.C.append([glow, f, 0, 1])
        if two: s.add(b, a, y0, y1, -np.asarray(n), cell, glow)
    def flush(s, S, name):
        if not s.P: return
        P, N, U, C = map(np.array, (s.P, s.N, s.U, s.C)); S.add(name, tri2(P), np.concatenate([N, N]), tri2(U), None, np.concatenate([C, C])[:, None])

def place(D, chains, J, R, own, polys, lift, HF, S, B, G, ch, nodes, bc):
    X, h, ways = D["X"], D["h"], D["ways"]; pr = Props(); road = STRtree(polys); href = R["href"][own]; bt = STRtree([b[0] for b in B]); cnt = defaultdict(int); rng = np.random.default_rng(7); near, far = Board(), Board(); xt = G["x"]["tree"]; xym = G["x"]["ym"]; xcov = G["x"]["cov"]; rail = STRtree(G["rail"]["all"]); cut = G["x"]["cut"]; shapely.prepare(cut)
    zc = np.array([(*proj(z[0], z[1]), z[2], z[3], z[4]) for z in ZONES]); qz = np.array([(*proj(z[0], z[1]), z[2]) for z in QUIET])
    def dens(p):
        f = np.clip(1.6 * (1 - np.hypot(zc[:, 0] - p[0], zc[:, 1] - p[1]) / zc[:, 2]), 0, 1); q = (np.hypot(qz[:, 0] - p[0], qz[:, 1] - p[1]) < qz[:, 2]).any(); return (0., 0.) if q else (float((zc[:, 3] * f).max()), float((zc[:, 4] * f).max()))
    def on_road(p, hh, pad=.3): return any(abs(href[i] - hh) < 2.5 for i in road.query(Point(*p).buffer(pad, quad_segs=1), predicate="intersects"))
    def blocked(p, y, r=.4):
        q = Point(*p).buffer(r, quad_segs=1); return len(rail.query(q, predicate="intersects")) > 0 or shapely.intersects(cut, q) or any(abs(xym[i] - y) < 3.5 and not xcov[i] for i in xt.query(q, predicate="intersects"))
    def y_at(p, ref): return float(HF(*p)) + float(lift(np.array([p]), np.array([ref]))[0])
    cab = []                                     # cables: (p0 xyz, p1 xyz, sag, width)
    for ci, c in enumerate(chains):
        cls = c["cls"]; w0 = ways[c["e"][0][0]]; L = c["L"]; t0, t1 = c["trim"][0], L - c["trim"][1]; hs = h[c["s"]]
        if w0.get("ramp") or t1 - t0 < 8: continue
        mid = at(c, X, L / 2); z, _ = dens(mid)
        if cls <= 2 or cls in (5, 6):            # sodium lamps along the avenues
            for k, t in enumerate(np.arange(t0 + 6, t1 - 4, 32.0)):
                p, hw = at(c, X, t, c["hw"]); hh = float(np.interp(t, c["t"], hs)); d = unit(at(c, X, t + 1) - at(c, X, t - 1)); r = np.array([-d[1], d[0]])
                for sd in ((1, -1) if (k + ci) % 2 else (-1, 1)):
                    q = p + r * sd * (hw + (.14 if hh > .4 else .7)); y = y_at(p, hh) if hh > .05 else float(HF(*q)) + CURB
                    if on_road(q, hh, .2) or blocked(q, y): continue
                    pr.add("lamp", (q[0], y, q[1]), yaw_of(-r * sd), extra=(0.0 if cls < 2 or hash01(q[0], q[1], 4) < .7 else 1.0, float(hash01(q[0], q[1])), 0, 0)); cnt["lamp"] += 1; break
                if hh == 0 and k % 2 == 0 and z < .75:
                    for dt in (8.0, 20.0):
                        for sd in (1, -1):
                            q = at(c, X, min(t + dt, t1)) + r * sd * (hw + 1.1)
                            if hash01(q[0], q[1]) < .4 and not on_road(q, 0, .5) and not blocked(q, HF(*q)) and not len(bt.query(Point(*q).buffer(1.0), predicate="intersects")): pr.add("tree", (q[0], float(HF(*q)) + CURB, q[1]), float(rng.uniform(0, 6.28)), *(3 * [float(rng.uniform(.5, .8))]), extra=(float(rng.uniform()), 0, 0, 0)); cnt["tree"] += 1
        if cls >= 3 and hs.max() < .1:           # utility poles and their cables
            sd = 1 if hash01(mid[0], mid[1]) < .5 else -1; prev = None
            for t in np.arange(t0 + 4, t1 - 1, 27.0 if cls == 3 else 24.0):
                p, hw = at(c, X, t, c["hw"]); d = unit(at(c, X, t + 1) - at(c, X, t - 1)); r = np.array([-d[1], d[0]]); q = None
                for o in (.35, .05, -.2):
                    e = p + r * sd * (hw + o)
                    if o < .2 or not on_road(e, 0, .1):
                        if not len(bt.query(Point(*e).buffer(.12), predicate="intersects")): q = e; break
                if q is None or blocked(q, float(HF(*q)) + 8): prev = None; continue
                y = float(HF(*q)) + (CURB if o > 0 else 0); f = float(hash01(q[0], q[1])); pr.add("pole", (q[0], y, q[1]), yaw_of(-r * sd), extra=(1.0, f, 0, 0)); cnt["pole"] += 1; top = np.array([q[0], y, q[1]])
                if prev is not None and np.hypot(*(prev - top)[[0, 2]]) < 34:
                    a3, b3 = prev, top; s3 = np.array([d[1] * .0 + r[0], 0, r[1]])
                    for o, y1, w, sag in ((-.7, 9.1, .035, .45), (0, 9.2, .035, .5), (.7, 9.1, .035, .55), (.18, 7.4, .05, .6), (.2, 6.5, .07, .5), (.12, 6.1, .09, .7)): cab.append((a3 + s3 * o + [0, y1, 0], b3 + s3 * o + [0, y1, 0], sag, w))
                prev = top
                i = bt.query_nearest(Point(*(q + r * sd * .1)), max_distance=9, all_matches=False)
                for i in i[:1]:
                    n = shapely.ops.nearest_points(B[int(i)][0], Point(*q))[0]
                    if B[int(i)][1] > 6: cab.append((top + [0, 7.4, 0], np.array([n.x, y + 5.6, n.y]), .3, .03))
                j = q - r * sd * (2 * hw + 1.2); i = bt.query_nearest(Point(*j), max_distance=6, all_matches=False)
                for i in i[:1]:
                    n = shapely.ops.nearest_points(B[int(i)][0], Point(*q))[0]
                    if B[int(i)][1] > 6 and f < .7: cab.append((top + [0, 7.4, 0], np.array([n.x, y + 5.8, n.y]), .35, .03))
    if cab:
        a, b = np.array([c[0] for c in cab]), np.array([c[1] for c in cab]); sag = np.array([c[2] for c in cab]); w = np.array([c[3] for c in cab]); n = 5; u = np.linspace(0, 1, n + 1); K = a[:, None] + (b - a)[:, None] * u[None, :, None]; K[..., 1] -= sag[:, None] * 4 * u * (1 - u); A = np.stack([K[:, :-1], K[:, 1:], K[:, 1:], K[:, :-1]], 2).reshape(-1, 4, 3); A[:, 2:, 1] += np.repeat(w, n)[:, None]; d = b - a; nn = unit(np.stack([-d[:, 2], 0 * d[:, 0], d[:, 0]], 1)); nn = np.repeat(nn, n, 0); S.add("tcable", tri2(A), np.concatenate([nn, nn])); cnt["cable"] = len(cab)
    # Junctions.
    paint = []
    def rect(c0, d, r, hl, hw): return [c0 - d * hl - r * hw, c0 - d * hl + r * hw, c0 + d * hl + r * hw, c0 + d * hl - r * hw]
    sc = np.array(proj(*SCRAMBLE))
    for n, A in J.items():
        street = [a for a in A if chains[a["c"]]["cls"] not in (0, 5)]
        if len(street) < 3: continue
        big = min(chains[a["c"]]["cls"] for a in street); ref = float(h[n])
        for a in street:
            c = chains[a["c"]]; t = a["t"]; hw = a["hw"]
            if t < 4.5 or ways[c["e"][0][0]].get("ramp"): continue
            v = -a["d"]; r = np.array([-v[1], v[0]]); inc = not c["one"] or a["e"] == 1; L = c["L"]; pos = lambda o: at(c, X, t + o if a["e"] == 0 else L - t - o)
            if big <= 3 and hw > 3.3:
                cp = pos(-2.1); m = int((2 * hw - .6) / .9)
                for k in range(m): paint.append((rect(cp + r * (k - (m - 1) / 2) * .9, v, r, 1.6 if c["cls"] < 3 else 1.25, .225), ref))
                cnt["crossing"] += 1
            if inc and hw > 2.6: s = pos(.7); w = hw - .45 if c["one"] else hw / 2 - .2; paint.append((rect(s - r * (0 if c["one"] else hw / 2), v, r, .22, w), ref))
            if inc and big <= 3 and c["cls"] <= 4 and hw > 3.2:
                far_t = max(b["t"] for b in A)
                for q in (X[n] + v * far_t * .85 - r * (hw + .8), X[n] + v * far_t * .6 - r * (hw + 2.0), X[n] - v * (t + .5) - r * (hw + .7)):
                    y = y_at(q, ref) + (CURB if ref < .05 else 0)
                    if not on_road(q, ref, .25) and not blocked(q, y): ang = math.atan2(v[1], v[0]) + .5; pr.add("jsignal", (q[0], y, q[1]), yaw_of(v), extra=(float(int(ang / (math.pi / 2)) % 2), float(hash01(*X[n])), 0, 0)); cnt["signal"] += 1; break
            if inc and big <= 1 and c["cls"] <= 1 and L > 130 and hash01(a["c"], n) < .6:      # blue guide sign over the left lane
                tt = t + 60; p = at(c, X, tt if a["e"] == 0 else L - tt); q = p - r * (hw + .7); y = float(HF(*q)) + CURB
                if not on_road(q, 0, .2) and not blocked(q, y + 5) and float(np.interp(tt if a["e"] == 0 else L - tt, c["t"], h[c["s"]])) < .1: e = p - r * (hw - 4.4); o = p - r * (hw - .2); far.add(o, e, y + 5.2, y + 7.4, -v, "blue%d" % (int(hash01(p[0], p[1]) * 8) % 8), .8); steel(S, [(q, v, r, .12, .12, y, y + 7.6), ((q + e) / 2 + v * .12, v, r, .06, 2.6, y + 6.2, y + 6.4)]); back(S, o, e, y + 5.2, y + 7.4, v, .06); cnt["blue"] += 1
    ax = unit(np.array([.55, .83])); vx = np.array([-ax[1], ax[0]])      # the scramble: one long diagonal across the middle
    dg = unit(ax + vx); pd = np.array([-dg[1], dg[0]])
    for k in range(-24, 25):
        q = sc + dg * k * .95
        if on_road(q, 0, .1) and on_road(q + dg * 2, 0, .1): paint.append((rect(q, pd, dg, 2.6, .24), 0.0)); cnt["scramble bars"] += 1
    P = np.array([p for p, _ in paint]); ref = np.repeat([r for _, r in paint], 4); f = P.reshape(-1, 2); y = HF(f[:, 0], f[:, 1]) + lift(f, ref) + .02; S.add("xpaint", tri2(np.stack([f[:, 0], y, f[:, 1]], 1).reshape(-1, 4, 3)), [0, 1., 0], None, None, np.broadcast_to([.6, .6, .58, 0.], (len(P) * 2, 3, 4)))
    # Park trees.
    for g in D["green_polys"]:
        if g.area < 200: continue
        x0, z0, x1, z1 = g.bounds; s = 10.5; gx, gz = np.meshgrid(np.arange(x0, x1 + s, s), np.arange(z0, z1 + s, s)); q = np.stack([gx.ravel(), gz.ravel()], 1); q = q + rng.uniform(-s * .45, s * .45, q.shape); q = q[shapely.contains_xy(g, q[:, 0], q[:, 1]) & (hash01(np.floor(q[:, 0] / 45), np.floor(q[:, 1] / 45)) > .15)]
        if not len(q): continue
        bad = np.zeros(len(q), bool)
        for T, rr in ((road, 3.2), (bt, 3.5), (rail, 2.5)): bad[T.query(shapely.points(q), predicate="dwithin", distance=rr)[0]] = True
        bad[[i for i, j in zip(*xt.query(shapely.points(q), predicate="dwithin", distance=4.0)) if not xcov[j]]] = True
        for p, y in zip(q[~bad], HF(q[~bad][:, 0], q[~bad][:, 1])): u = rng.uniform(size=3); k = .8 + .6 * u[0]; pr.add("tree", (p[0], float(y) + CURB, p[1]), float(u[1] * 6.28), k, k * (.9 + .3 * u[2]), k, extra=(float(u[2]), 0, 0, 0)); cnt["tree"] += 1
    shops(B, polys, R, own, bt, HF, S, pr, near, far, dens, on_road, blocked, cnt, G)
    expressway(ch, nodes, S, C=None, G=G, pr=pr, B=far, cnt=cnt)
    near.flush(S, "tsign"); far.flush(S, "xsign"); return pr, dict(cnt)

def steel(S, L):
    import city_mesh as cm
    P, N = cm.boxes(L); S.add("xsteel", P, N, P[..., [0, 1]])
def back(S, a, b, y0, y1, n, off):
    """Dark sheet behind a sign, facing n."""
    a, b = np.asarray(a) + np.asarray(n) * off, np.asarray(b) + np.asarray(n) * off; q = np.array([[V(a, y0), V(b, y0), V(b, y1), V(a, y1)]]); S.add("steel_grey", tri2(q), [n[0], 0, n[1]])

def shops(B, polys, R, own, bt, HF, S, pr, near, far, dens, on_road, blocked, cnt, G):
    E = []; G["beacons"] = []
    for bi, b in enumerate(B):
        p, hh, under = b[0], b[1], b[3]
        if hh > 90 and under < hh - 20:
            m = np.array(p.minimum_rotated_rectangle.exterior.coords)[:4]; y = float(HF(*m.mean(0))) + hh + 1.2; G["beacons"] += [((m[0] * .9 + m[2] * .1)[0], y, (m[0] * .9 + m[2] * .1)[1]), ((m[2] * .9 + m[0] * .1)[0], y, (m[2] * .9 + m[0] * .1)[1])]
        if under or hh < 4.5: continue
        e = np.array(shapely.geometry.polygon.orient(p, 1).exterior.coords); d = np.diff(e, axis=0); l = np.hypot(d[:, 0], d[:, 1]); k = l > 2.6
        if k.any(): n = int(k.sum()); E.append(np.column_stack([e[:-1][k], d[k] / l[k][:, None], l[k], np.full(n, hh), np.full(n, bi)]))
        c = None
        if 9 < hh < 58 and p.area > 90 and hash01(p.centroid.x, p.centroid.y, 5) < .42: c = p.representative_point(); gy = float(HF(*np.array(p.exterior.coords)[:-1].T).min()); k = .75 + .4 * float(hash01(c.x, c.y, 6)); pr.add("jtank", (c.x, gy + hh, c.y), float(hash01(c.x, c.y, 7)) * 6, k, k, k, extra=(float(hash01(c.x, c.y, 8)), 0, 0, 0)); cnt["roof tank"] += 1
    E = np.concatenate(E); nn = np.stack([E[:, 3], -E[:, 2]], 1); m = E[:, :2] + E[:, 2:4] * E[:, 4:5] / 2; flat = STRtree(polys[R["max_h"][own] < .02]); q = m + nn * 4.0; face = np.zeros(len(E), bool); face[flat.query(shapely.points(q), predicate="dwithin", distance=3.6)[0]] = True; clear = np.ones(len(E), bool); clear[bt.query(shapely.points(m + nn * 1.6), predicate="intersects")[0]] = False; k = face & clear; E, nn, m = E[k], nn[k], m[k]; gy = HF(m[:, 0], m[:, 1]) + CURB; log("shop fronts", len(E)); q, r = flat.query(shapely.points(m + nn * 4.0), predicate="dwithin", distance=3.6); wide = np.zeros(len(E)); hw = R["max_h"][own]; area = shapely.area(polys[R["max_h"][own] < .02]); np.maximum.at(wide, q, area[r])
    U = np.stack([hash01(m[:, 0], m[:, 1], i) for i in range(12)], 1); lights = []
    def glow(a, b, y0, y1, n, col): lights.append(([V(a, y0), V(b, y0), V(b, y1), V(a, y1)], [n[0], 0, n[1]], col))
    for i in range(len(E)):
        x, z, dx, dz, l, hh, bi = E[i]; nv, mid, u, g = nn[i], m[i], U[i], float(gy[i]); d = np.array([dx, dz]); zz, scr = dens(mid)
        if zz <= 0 and u[0] < .98: continue
        dn = max(.10, zz)
        if u[0] < .05 + .09 * zz and not on_road(mid + nv * .55, 0, .05):       # vending machines, alone or in rows
            for k in range(1 + int(u[1] * 2.6 * (l > 4))): o = mid + nv * .5 + d * (k * 1.15 - .6); pr.add("vend", (o[0], g, o[1]), yaw_of(-nv), extra=(float(int(u[2] * 2.99 + k) % 3), float(u[3]), 0, 0)); cnt["vend"] += 1
        if on_road(mid + nv * .45, 0, .05): continue
        if l > 7 and hh < 40 and u[4] < .028 + .04 * zz:                          # convenience store
            w = min(l * .94, 11.0); c = "conv%d" % (int(u[5] * 3) % 3); a, b = mid - d * w / 2 + nv * .25, mid + d * w / 2 + nv * .25; near.add(a, b, g + 2.9, g + 2.9 + w / 8, nv, c, 1.0); glow(a - nv * .1, b - nv * .1, g + .25, g + 2.75, nv, (.92, 1., .95, .15)); cnt["conv"] += 1; continue
        if u[6] < scr and hh > 18 and l > 8:
            w = min(l * .85, 11 + 8 * u[7]); hs = w * (.6 + .5 * u[8]); y = 8.5 + 4 * u[9]
            if y + hs < hh + 3: o = mid + nv * .4; pr.add("screen", (o[0], g + y + hs / 2, o[1]), yaw_of(-nv), w, hs, 1.0); cnt["screen"] += 1; continue
        if zz > .6 and l > 9 and hh > 11 and u[10] < .05: w = min(l * .8, 9.0); near.add(mid - d * w / 2 + nv * .3, mid + d * w / 2 + nv * .3, g + 3.2, g + 3.2 + w, nv, "pach%d" % (int(u[5] * 4) % 4)); glow(mid - d * w / 2 + nv * .1, mid + d * w / 2 + nv * .1, g + .2, g + 3.0, nv, (1., .85, .6, .2)); cnt["pach"] += 1; continue
        if u[1] < dn * .85 and l > 3:              # sign over the shop, with a lit front below it
            w = min(l * .84, 3.2 + 3 * u[2]); y0 = g + 2.95; near.add(mid - d * w / 2 + nv * .2, mid + d * w / 2 + nv * .2, y0, y0 + w / 4, nv, "w%d" % (int(u[3] * 32) % 32), .55 + .45 * u[4]); cnt["wide"] += 1
            if u[5] < .8: warm = u[7] < .62; glow(mid - d * l * .4 + nv * .07, mid + d * l * .4 + nv * .07, g + .3, g + 2.6, nv, (1., .72, .4, .06 + .07 * u[8]) if warm else (.85, 1., .92, .05 + .07 * u[8]))
            if u[9] < .3 * dn + .06:
                for k in range(2 + int(u[10] * 4)): o = mid + nv * .55 + d * ((k - 1.5) * .8); pr.add("lantern", (o[0], g + 2.3, o[1]), yaw_of(-nv), extra=(float(int(u[11] * 4) % 4), float(u[6]), 0, 0)); cnt["lantern"] += 1
        if hh > 7 and u[8] < dn * 1.05:             # blades: storey columns stacked up the corner
            s = .4 if u[9] < .5 else l - .4; o = np.array([x, z]) + d * s; w = 1.0 + .45 * u[2]; hg = w * 4; n = max(1, min(int((hh - 3.4) / (hg + .15)), 1 + int(zz * 3.4 * u[3] + .5))); y = g + 3.6 + .8 * u[7]
            for k in range(n):
                if y + hg > g + hh + 2.5: break
                f = float(hash01(o[0], o[1], 20 + k)); name = "s%d" % int(f * 15.99) if f * 7 % 1 < .5 and hh > 11 else "v%d" % int(f * (len(signs.WORDS) - .01)); a, b = o + nv * .2, o + nv * (.2 + w)
                for sg in (1, -1): near.add(a + d * .09 * sg, b + d * .09 * sg, y, y + hg, d * sg, name, .6 + .4 * u[4])
                q = np.array([[V(b - d * .09, y), V(b + d * .09, y), V(b + d * .09, y + hg), V(b - d * .09, y + hg)]]); S.add("tprop", tri2(q), [nv[0], 0, nv[1]]); y += hg + .12; cnt["blade"] += 1
        if 13 < hh < 48 and l > 9 and u[11] < .05 + .22 * zz: w = min(l * .95, 13.0); a, b = mid - d * w / 2 - nv * .6, mid + d * w / 2 - nv * .6; y = g + hh + .9; far.add(a, b, y, y + w / 2, nv, "bill%d" % (int(u[5] * 4) % 4), .9); back(S, a, b, y, y + w / 2, -nv, .3); steel(S, [(a + d * w * f - nv * .9, d, nv, .08, .8, y - 1, y + w * .4) for f in (.1, .5, .9)]); cnt["billboard"] += 1
        elif zz > .5 and l > 6 and u[10] > .86: y0 = g + hh - .7; a, b = mid - d * l * .47 + nv * .12, mid + d * l * .47 + nv * .12; q = np.array([[V(a, y0), V(b, y0), V(b, y0 + .12), V(a, y0 + .12)]]); S.add("neon_" + "abcd"[int(u[7] * 4) % 4], tri2(q), [nv[0], 0, nv[1]]); cnt["tube"] += 1
    if lights: P = np.array([a for a, _, _ in lights]); N = np.array([b for _, b, _ in lights], float); K = np.array([c for _, _, c in lights]); S.add("tlight", tri2(P), np.concatenate([N, N]), tri2(np.tile([[[0, 0], [1, 0], [1, 1], [0, 1.]]], (len(P), 1, 1))), None, np.concatenate([K, K])[:, None])

def expressway(ch, nodes, S, C, G, pr, B, cnt):
    F = G["F"]; HFx = lambda p, y: float(F(np.array([p]), np.array([y]))[0])
    for i, c in enumerate(ch):                   # lamps on the parapets
        r = right(c["T"]); n = len(c["p"])
        for j, k in enumerate(range(5, n - 4, 9)):
            if c["cov"][k] or c["y"][k] - c["g"][k] < 1.2: continue
            for sd in ((1, -1) if (j + i) % 2 else (-1, 1)):
                q = (c["ro"][k] + r[k] * .16) if sd > 0 else (c["lo"][k] - r[k] * .16); t = G["x"]["tree"].query(Point(*q), predicate="intersects")
                if any(G["x"]["ci"][z] != i and abs(G["x"]["ym"][z] - c["y"][k]) < 2 for z in t): continue
                if any(1 < G["x"]["ym"][z] - c["y"][k] < 11 for z in t): continue
                pr.add("lamp", (q[0], c["y"][k] + .85, q[1]), yaw_of(-r[k] * sd), 1, .9, 1, extra=(0.0, float(hash01(q[0], q[1])), 0, 0)); cnt["deck lamp"] += 1; G.setdefault("dots", []).append((q[0] - r[k][0] * sd * 2.4, c["y"][k] + 8.32, q[1] - r[k][1] * sd * 2.4)); break
    def gantry(c, k, panels):
        """panels: [(centre offset from the middle, sign name)]"""
        p, T, r, y = c["p"][k], c["T"][k], right(c["T"][k]), c["y"][k]; w = c["wid"][k] + .5; L = []
        for s in (-1, 1): L.append((p + r * s * w, T, r, .16, .16, y + .4, y + 7.7))
        for yy in (5.6, 7.3): L.append((p, T, r, .1, w, y + yy, y + yy + .16))
        steel(S, L)
        for o, name in panels: a, b = p + r * (o - 2.15) - T * .3, p + r * (o + 2.15) - T * .3; B.add(a, b, y + 5.45, y + 7.6, -T, name, .9); back(S, a, b, y + 5.45, y + 7.6, T, .08); cnt["guide"] += 1
    labels = G["labels"] if "labels" in G else signs.atlas_labels
    for kk, N in nodes.items():
        O = [i for i in N["O"] if not ch[i]["ghost"]]; I = [i for i in N["I"] if not ch[i]["ghost"]]
        if len(O) > 1 and I and N["trunk"] in I:
            c = ch[N["trunk"]]; m = len(c["p"]) - 1; S2 = sorted(O, key=lambda i: N["off"].get((i, 0), 0) + .01 * i); lab = ["g:" + labels.get(i, ("",))[0] for i in S2]; ok = [(j, l) for j, l in enumerate(lab) if l in signs.CELL]
            if ok and m > 14:
                spread = 2.35; pan = [((j - (len(S2) - 1) / 2) * 2 * spread, l) for j, l in ok]
                for back_k in (4, min(50, int(m * .7))):
                    k = m - back_k
                    if k > 3 and not c["cov"][k]: gantry(c, k, pan)
                    if m < 34: break
            a = ch[S2[0]]; b = ch[S2[-1]]; q = None      # striped nose where the two roads part
            for j in range(4, min(len(a["p"]), len(b["p"]), 60)):
                d = b["p"][j] - a["p"][j]
                if np.hypot(*d) > a["hw"][j] + b["hw"][j] + .5: q = (a["ro"][j] + b["lo"][j]) / 2; T = a["T"][j]; break
            if q is not None: r = right(T); y = (a["y"][j] + b["y"][j]) / 2; [B.add(q - r * .55 - T * (.9), q + r * .55 - T * .9, y + .15 + z, y + 1.2 + z, -T, "chev", 1.0) for z in (0, 1.1)]; steel(S, [(q, T, r, .8, .5, y - .1, y + 1.3)]); cnt["nose"] += 1
        if len(I) > 1:
            for i in I:
                c = ch[i]; k = len(c["p"]) - 30
                if k > 4 and not c["cov"][k]: r, T, y = right(c["T"][k]), c["T"][k], c["y"][k]; q = c["lo"][k] - r * .2; B.add(q - r * .75, q + r * .75, y + 1.6, y + 3.1, -T, "merge", .9); steel(S, [(q, T, r, .05, .05, y + .8, y + 3.0)]); cnt["merge sign"] += 1
    for i, c in enumerate(ch):
        n = len(c["p"]); r = right(c["T"]); last = -99
        for k in range(3, n - 3, 2):             # chevrons round tight bends, on the outside
            cv = c["k"][k]
            if abs(cv) < 1 / 135: continue
            sd = -1 if cv > 0 else 1; T = c["T"][k]; q = (c["ro"][k] if sd > 0 else c["lo"][k]); t = G["x"]["tree"].query(Point(*(q + r[k] * sd * .4)), predicate="intersects")
            if any(G["x"]["ci"][z] != i and abs(G["x"]["ym"][z] - c["y"][k]) < 2 for z in t): continue
            nn = -T * .82 - r[k] * sd * .57; e = np.array([-nn[1], nn[0]]); q = q - r[k] * sd * .12; y = c["y"][k] + (1.05 if not c["cov"][k] else 1.1)
            u0 = signs.CELL["chev"]; B.add(q - e * .42, q + e * .42, y, y + .84, nn, "chev" if cv > 0 else "chevl", 1.0); cnt["chevron"] += 1
            if k - last > 40 and k > 22 and not c["cov"][k - 20]: j = k - 20; p2 = c["lo"][j] - r[j] * .2; B.add(p2 - r[j] * .85, p2 + r[j] * .85, c["y"][j] + 1.6, c["y"][j] + 3.3, -c["T"][j], "slow", .9); steel(S, [(p2, c["T"][j], r[j], .05, .05, c["y"][j] + .8, c["y"][j] + 3.2)])
            last = k
        for k in range(20, n - 20, 90):
            p2 = c["lo"][k] - r[k] * .1; hi = 1.9 if not c["cov"][k] else 2.1; s2 = p2 + r[k] * (.75 if c["cov"][k] else 0.); B.add(s2 - r[k] * .55, s2 + r[k] * .55, c["y"][k] + hi, c["y"][k] + hi + 1.1, -c["T"][k], "speed60" if not c["w"][0]["link"] else "speed50", .9)
            if not c["cov"][k]: steel(S, [(p2, c["T"][k], r[k], .04, .04, c["y"][k] + .8, c["y"][k] + 3.0)])
        for k in range(12, n - 12, 60):
            if c["cov"][k]: q = c["lo"][k] + r[k] * .06; T = c["T"][k]; nm = "tel" if (k // 60) % 2 else "exit"; B.add(q - T * .7, q + T * .7, c["y"][k] + 1.5, c["y"][k] + 2.5, r[k], nm, 1.0)
        for k in c.get("bays", []):
            T = c["T"][k]; q = c["lo"][k] + r[k] * (.06 if c["cov"][k] else -.1); y = c["y"][k] + (1.6 if c["cov"][k] else 1.3); B.add(q - T * .9, q + T * .9, y, y + 1.5, r[k], "bay", 1.0); q2 = q + T * 2.2; B.add(q2 - T * .5, q2 + T * .5, y, y + 1.0, r[k], "tel", 1.0); cnt["bay"] += 1
