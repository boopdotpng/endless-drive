"""Surface railways: track beds, brick viaducts with bars in the arches, girders over the streets, and paths for the trains."""
import struct
from collections import defaultdict
import shapely
from shapely import STRtree
from common import *
from express import unit, right
from city_mesh import ckey, hash01
from xmesh import V, tri2

def narrow(D, ch, bc):
    """Streets that run beside a ramp or an open cutting give it room."""
    P = np.concatenate([c["p"] for c in ch]); T = np.concatenate([c["T"] for c in ch]); hw = np.concatenate([c["hw"] for c in ch]); y = np.concatenate([c["y"] for c in ch]); g = np.concatenate([c["g"] for c in ch]); foot = np.concatenate([np.minimum(np.where(c["street"][0] >= 0, c["t"], 1e9), np.where(c["street"][1] >= 0, c["t"][-1] - c["t"], 1e9)) for c in ch]); m = (y - g < 3.2) & (y - g > -6.5) & (foot > 10); P, T, hw = P[m], T[m], hw[m]; tr = STRtree(shapely.points(P)); n = 0
    for w in D["ways"]:
        if w.get("ramp"): continue
        X = D["X"][w["s"]]; t = D["T"][w["s"]]; a, b = tr.query(shapely.points(X), predicate="dwithin", distance=w["hw"] + 6)
        if len(a) < 2: continue
        k = np.abs((t[a] * T[b]).sum(1)) > .93; lat = np.abs(((X[a] - P[b]) * right(T[b])).sum(1))[k] - hw[b[k]] - .75
        if len(lat) > 1 and np.percentile(lat, 20) < w["hw"]: w["hw"] = max(min(w["hw"], float(np.percentile(lat, 20))), (w["fw"] + w["bw"]) * 1.45); n += 1
    log("streets narrowed beside ramps and cuttings", n)

def build(rail, HF, S, C, R, X, D, bc):
    a, b, ya, yb, ca, ka, lv, mono, ta = [], [], [], [], [], [], [], [], []; bridge = lambda p: (abs((p - RAINBOW) @ AXIS) < 410) and np.hypot(*(p - RAINBOW)) < 430
    for i, c in enumerate(rail): n = len(c["p"]) - 1; a.append(c["p"][:-1]); b.append(c["p"][1:]); ya.append(c["y"][:-1]); yb.append(c["y"][1:]); ca.append(np.full(n, i)); lv.append(c["lv"][:-1]); mono.append(np.full(n, c["w"][0]["kind"] != "rail")); ta.append(c["t"][:-1])
    a, b, ya, yb, ca, lv, mono, ta = map(np.concatenate, (a, b, ya, yb, ca, lv, mono, ta)); T = unit(b - a); W = 1.95; r = right(T); L = np.hypot(*(b - a).T); q = np.stack([a - r * W, a + r * W, b + r * W, b - r * W], 1); polys = shapely.polygons(np.concatenate([q, q[:, :1]], 1)); bad = ~shapely.is_valid(polys); polys[bad] = shapely.convex_hull(polys[bad]); ga, gb = HF(*a.T), HF(*b.T); h = (ya - ga + yb - gb) / 2; hi = h > 2.4; ya, yb = np.maximum(ya, ga + .32), np.maximum(yb, gb + .32); ym = (ya + yb) / 2; tree = STRtree(polys)
    y4 = np.stack([ya, ya, yb, yb], 1); A = np.stack([q[..., 0], y4, q[..., 1]], -1); U = np.stack([np.stack([-W + 0 * L, ta], 1), np.stack([W + 0 * L, ta], 1), np.stack([W + 0 * L, ta + L], 1), np.stack([-W + 0 * L, ta + L], 1)], 1); S.add("xrail", tri2(A), [0, 1., 0], tri2(U), None, np.broadcast_to([0, 0, 0, 1.], (len(A) * 2, 3, 4))); C.add("xdeck", tri2(A), [0, 1., 0], key=ckey(tri2(A)))
    m = hi & (h > 3.2); D2 = A[m] - [0, 1.1, 0]; S.add("xsteel", tri2(D2), [0, -1., 0], tri2(U[m]))
    street = STRtree(R["polys"]); sy = R["href"] + HF(*shapely.get_coordinates(shapely.centroid(R["polys"])).T); land = D["land_u"]; shapely.prepare(land)
    for sd in (-1, 1):
        o = r * sd; e0, e1 = a + o * W, b + o * W; M = (e0 + e1) / 2 + o * .9; hide = np.zeros(len(a), bool); t, p = tree.query(shapely.points(M), predicate="intersects"); hide[t[(np.abs(ym[p] - ym[t]) < 1.6) & (p != t)]] = True; t, p = street.query(shapely.linestrings(np.stack([e0 + o * .5, e1 + o * .5], 1)), predicate="dwithin", distance=.4); over = np.zeros(len(a), bool); over[t[(R["max_h"][p] < 1.5) | (sy[p] < ym[t] - 2.5)]] = True; over |= ~shapely.contains_xy(land, *M.T); k = ~hide; n = V(o, 0.); up = np.array([0, 1., 0])
        t, p = X["tree"].query(shapely.points(M), predicate="intersects"); xx = np.zeros(len(a), bool); xx[t[np.abs(X["ym"][p] - ym[t]) < 3]] = True
        def put(name, m, y0a, y0b, y1a, y1b, off=0., hit=False, inner=False, col=None):
            if not m.any(): return
            p0, p1 = (e0 + o * off)[m], (e1 + o * off)[m]; A = np.stack([V(p0, y0a[m]), V(p1, y0b[m]), V(p1, y1a[m] if y1b is None else y1b[m]), V(p0, y1a[m])], 1); z = np.zeros(m.sum()); U = np.stack([np.stack([ta[m], z], 1), np.stack([(ta + L)[m], z], 1), np.stack([(ta + L)[m], (y1a - y0a)[m]], 1), np.stack([ta[m], (y1a - y0a)[m]], 1)], 1); u = np.stack([h[m], hash01(ca[m], np.floor(ta[m] / 8.0))], 1); nn = n[m] * (-1 if inner else 1); S.add(name, tri2(A), np.concatenate([nn, nn]), tri2(U), np.concatenate([u, u])[:, None], None if col is None else np.broadcast_to(col, (len(A) * 2, 3, 4)))
            if hit: C.add("xwall", tri2(A), np.concatenate([nn, nn]), key=ckey(tri2(A)))
        arch = k & hi & ~over & ~mono & (h < 11) & (lv < 2.5) & ~xx; put("xarch", arch, ga - .4, gb - .4, ya - .9, yb - .9, .25, True)
        el = k & hi; put("xsteel", el & over & ~mono, ya - 1.9, yb - 1.9, ya + .25, yb + .25, .25); put("xsteel", el & (~over | mono), ya - 1.1, yb - 1.1, ya + .25, yb + .25, .25); put("xconc", el, ya + .25, yb + .25, ya + 1.15, yb + 1.15, .25); put("xconc", el, ya - .1, yb - .1, ya + 1.15, yb + 1.15, .12, True, True)
        fence = k & ~hi & ~over & ~xx; put("xpanel", fence, ga - .1, gb - .1, ga + 1.9, gb + 1.9, .5, True, False, (.5, .5, 0, 1.)); put("xpanel", fence, ga - .1, gb - .1, ga + 1.9, gb + 1.9, .5, False, True, (.5, .5, 0, 1.))
    # Masts with wires, and columns under the high lines.
    masts, bx = [], []
    import city_mesh as cm
    for i, c in enumerate(rail):
        for k in range(6, len(c["p"]) - 2, 11):
            p, t, y = c["p"][k], c["T"][k] if "T" in c else unit(c["p"][k + 1] - c["p"][k - 1]), c["y"][k]; rr = np.array([-t[1], t[0]]); g = float(HF(*p)); free = not len(tree.query(shapely.Point(*(p + rr * 3.4)), predicate="intersects"))
            if c["w"][0]["kind"] == "rail" and free: masts.append((p + rr * 2.6, t, rr, .12, .12, max(y, g) - .3, max(y, g) + 6.4)); masts.append((p + rr * .9, t, rr, .06, 1.8, max(y, g) + 5.9, max(y, g) + 6.05))
            if y - g > 4 and (c["w"][0]["kind"] != "rail" or c["lv"][k] > 2.5 or y - g > 11) and not bridge(p):
                q = shapely.Point(*p).buffer(1.0)
                if not (sy[street.query(q, predicate="intersects")] < y - 2.0).any() and not any(X["ym"][z] < y - 2 for z in X["tree"].query(q, predicate="intersects")): bx.append((p, t, rr, .7, .8, g - 1 if g > 2.6 else -4., y - 1.0))
    P, N = cm.boxes(masts); S.add("xsteel", P, N, P[..., [0, 1]]); P, N = cm.boxes(bx); S.add("xsteel", P, N, P[..., [0, 1]]); C.add("xwall", P, N, key=ckey(P)); wires = [i for i in range(len(a)) if not mono[i]]; k = np.array(wires); w = np.stack([V(a[k] - r[k] * .02, np.maximum(ya, ga)[k] + 5.3), V(b[k] - r[k] * .02, np.maximum(yb, gb)[k] + 5.3), V(b[k] + r[k] * .02, np.maximum(yb, gb)[k] + 5.33), V(a[k] + r[k] * .02, np.maximum(ya, ga)[k] + 5.33)], 1); S.add("tcable", tri2(w), [0, 1., 0])
    log("railway quads", len(a), "on viaducts", int(hi.sum())); m = h > -2; return dict(polys=shapely.buffer(polys[m], 1.0, quad_segs=1), y=ym[m], all=polys)

def trains(rail, out):
    """The longest through tracks as point lists for trains.gd."""
    st = defaultdict(list); en = defaultdict(list)
    for i, c in enumerate(rail): st[c["a"]].append(i); en[c["b"]].append(i)
    best = []; T0 = [unit(c["p"][1] - c["p"][0]) for c in rail]; T1 = [unit(c["p"][-1] - c["p"][-2]) for c in rail]; used = set()
    for s in sorted(range(len(rail)), key=lambda i: -rail[i]["t"][-1]):
        if s in used or rail[s]["t"][-1] < 60: continue
        path = [(s, 1)]; seen = {s}
        for side in (1, 0):
            while True:
                i, d = path[-1] if side else path[0]; c = rail[i]; fwd = (d == 1) == bool(side); k = c["b"] if fwd else c["a"]; t = T1[i] if fwd else -T0[i]; opt = [(float(t @ T0[j]), j, 1) for j in st[k] if j not in seen and j not in used] + [(float(-(t @ T1[j])), j, -1) for j in en[k] if j not in seen and j not in used]
                if not opt or max(opt)[0] < .96: break
                _, j, e = max(opt); seen.add(j); path.append((j, e)) if side else path.insert(0, (j, -e))
        L = sum(rail[i]["t"][-1] for i, _ in path)
        if L < 900: continue
        used |= seen; P = []
        for i, d in path: c = rail[i]; q = np.stack([c["p"][:, 0], c["y"], c["p"][:, 1]], 1); P.append((q if d == 1 else q[::-1])[:-1])
        P = np.concatenate(P)[::3]; best.append((L, rail[s]["w"][0]["kind"] != "rail", rail[s]["name"], P))
    best.sort(key=lambda b: -b[0]); best = best[:26]; json.dump([dict(length=round(L), light=bool(m), points=np.round(P, 2).ravel().tolist()) for L, m, nm, P in best], open(out + "/trains.json", "w"), separators=(",", ":")); log("train paths", [(round(b[0]), b[2]) for b in best])
