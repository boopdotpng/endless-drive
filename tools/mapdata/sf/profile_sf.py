"""Street profiles for the hills. Every crossing is a nearly level shelf, every block a ramp between two shelves, every change of
grade a vertical curve. Freeways, bridges and tunnels are solved by the same code with gentler numbers.
stage() reads a.pkl (net) and writes c.pkl: samples, heights, reshaped terrain and one fine profile per chain."""
import heapq, math, os, pickle
from collections import defaultdict
from multiprocessing import get_context
import numpy as np
import shapely
from shapely import STRtree
from shapely.geometry import LineString
import build_city as bc, city_mesh as cm
from build import XS, ZS, Height
import common as co
from common import log
#            mwy   prim  sec  tert  res   mlink link
SMOOTH = [40.0, 14.0, 11.0, 10.0, 8.0, 26.0, 11.0]          # detail shorter than this along the road is ironed out, m
GRADE = [.062, .19, .30, .315, .33, .085, .16]              # steepest wanted
CREST = [900., 75.0, 55.0, 48.0, 42.0, 200., 60.0]          # smallest radius over a crest, m
SAG = [700., 75.0, 55.0, 48.0, 42.0, 160., 60.0]
SPACE, FLAT, CLEAR = 4.0, 5.0, 6.2                          # sample spacing, level margin beyond the kerb, deck above road below, m

def fit_widths(ways, btree):
    """Kerb to kerb from the real distance between the house fronts, which includes two pavements."""
    for w in ways:
        P = [bc.proj(*q) for q in w["pts"]]; h = bc.half_width(w); n = w["fw"] + w["bw"]
        if w["cls"] == 4: h = 5.7 if n > 1 else 4.3
        if w["cls"] == 6: h = max(n * 3.4 / 2 + .6, 2.6)
        if w["cls"] not in (0, 5) and not w["br"]:
            L = LineString(P); q = [L.interpolate(t) for t in np.arange(4, max(L.length - 4, 4.1), 6)]; i, d = btree.query_nearest(q, max_distance=h + 4, return_distance=True, all_matches=False); dd = np.full(len(q), h + 4.0); dd[i[0]] = d; h = min(h, max(2.7 if n > 1 else 2.2, float(np.percentile(dd, 20)) - 2.4))
        if w["name"] == "Lombard Street" and w["one"] and w["cls"] == 4: h = 2.5; w["crooked"] = True
        w["hw"] = h

def sample(D, ways):
    X, key, nb, order, sway = [], {}, defaultdict(dict), [], []; deck = []
    def add(p, w, wi): X.append(p); order.append(w["order"]); sway.append(wi); deck.append(kind(w)); return len(X) - 1
    def kind(w): return 1 if w["br"] or w["order"] > 0 and w["cls"] in (0, 5) else -1 if w["tun"] and w["order"] < 0 else 0
    for wi, w in enumerate(ways):
        P = [bc.proj(*q) for q in w["pts"]]; ids = []; step = 2.0 if w.get("crooked") else SPACE
        for k in range(len(P)):
            if k:
                a, b = P[k - 1], P[k]; n = max(1, math.ceil(math.dist(a, b) / step))
                for m in range(1, n): t = m / n; ids.append(add((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t), w, wi))
            n0 = w["n"][k]
            if n0 not in key: key[n0] = add(P[k], w, wi)
            else:
                i = key[n0]; order[i] = min(order[i], w["order"], key=abs)
                if deck[i] != kind(w): deck[i] = 0
            ids.append(key[n0])
        w["s"] = ids
        for a, b in zip(ids, ids[1:]): d = max(math.dist(X[a], X[b]), .05); nb[a][b] = d; nb[b][a] = d
    return np.array(X), np.array(order), np.array(sway), np.array(deck), nb

def edges(nb): return np.array([i for i in nb for _ in nb[i]]), np.array([j for i in nb for j in nb[i]]), np.array([nb[i][j] for i in nb for j in nb[i]])

def stretch(y, free, I, J, L):
    """Heights of the free samples as a straight line (graph-harmonic) between the fixed ones: conjugate gradients."""
    N = len(y); m = free[I]; I, J, w = I[m], J[m], 1 / L[m]; deg = np.maximum(np.bincount(I, w, N), 1e-9); A = lambda v: np.where(free, deg * v - np.bincount(I, w * np.where(free[J], v[J], 0), N), 0)
    b = np.where(free, np.bincount(I, w * np.where(free[J], 0, y[J]), N), 0); x = np.where(free, y, 0); r = b - A(x); z = r / deg; p = z.copy(); rz = r @ z
    for it in range(6000):
        q = A(p); a = rz / max(p @ q, 1e-30); x += a * p; r -= a * q; z = r / deg; n = r @ z
        if n < 1e-9 * max(free.sum(), 1): break
        p = z + n / rz * p; rz = n
    return np.where(free, x, y)

def cone(y, low, nb, grade):
    """Raise y to meet the lower limits `low`, falling away from each at the road's own grade."""
    h = np.maximum(y, low); q = [(-h[i], i) for i in np.nonzero(low > y + .01)[0].tolist()]; heapq.heapify(q)
    while q:
        v, i = heapq.heappop(q); v = -v
        if v < h[i] - 1e-6: continue
        for j, l in nb[i].items():
            u = v - grade[i] * .8 * l
            if u > h[j] + .01: h[j] = u; heapq.heappush(q, (-u, j))
    return h

def within(nb, i, R):
    dist = {i: 0.0}; q = [(0.0, i)]
    while q:
        e, v = heapq.heappop(q)
        if e > dist[v]: continue
        for u, l in nb[v].items():
            f = e + l
            if f < R and f < dist.get(u, 1e9): dist[u] = f; heapq.heappush(q, (f, u))
    return dist

# ------------------------------------------------------------------ one chain
def curve(L, ds, d, w, fix, cls, soft=1.0):
    """Height on a regular grid: near the wanted heights d, exact where fix says, grade and curvature limited (ADMM)."""
    n = len(d); s = SMOOTH[cls]; free = np.isnan(fix); f = np.where(free, 0, fix); W = np.where(free, w, 3e4); lam = (s ** 4) * .35
    D1 = (np.eye(n, k=1) - np.eye(n))[:-1] / ds; D2 = (np.eye(n, k=1) - 2 * np.eye(n) + np.eye(n, k=-1))[1:-1] / ds ** 2; r1, r2 = 160.0 * soft, 3.0 * s ** 4
    M = np.linalg.inv(np.diag(W) + lam * D2.T @ D2 + r1 * D1.T @ D1 + r2 * D2.T @ D2); b = np.where(free, w * d, 3e4 * f); g = GRADE[cls]; lo, hi = -1 / CREST[cls], 1 / SAG[cls]
    z1 = z2 = u1 = u2 = 0.0; K1, K2 = r1 * D1.T, r2 * D2.T; y = M @ b
    for it in range(220):
        a, c = D1 @ y, D2 @ y; z1 = np.clip(a + u1, -g, g); z2 = np.clip(c + u2, lo, hi); u1 = u1 + a - z1; u2 = u2 + c - z2; y = M @ (b + K1 @ (z1 - u1) + K2 @ (z2 - u2))
    return y

G = {}
def solve(ci):
    c = G["chains"][ci]; X, yt, wt, plane = G["X"], G["yt"], G["wt"], G["plane"]; L = c["L"]; cls = c["cls"]; n = max(int(math.ceil(L / (2.0 if L < 1600 else 4.0))) + 1, 4); t = np.linspace(0, L, n); ds = t[1]; s = c["s"]; P = cm.at(c, X, t)
    d = np.interp(t, c["t"], yt[s]); w = np.interp(t, c["t"], wt[s]); fix = np.full(n, np.nan); T = [max(float(v), 0) for v in c["trim"]]
    if T[0] + T[1] > L - 4: k = (L - 1.0) / max(T[0] + T[1], .1) * .5; T = [T[0] * k, T[1] * k]
    pl = lambda e, q: plane[e][0] + (q - X[e]) @ plane[e][1:]
    a = t <= T[0] + .3; a[:2] = True; b = t >= L - T[1] - .3; b[-2:] = True; a &= ~b | (t < L / 2); b &= ~a
    if s[0] in plane: fix[a] = pl(s[0], P[a])
    if s[-1] in plane: fix[b] = pl(s[-1], P[b])
    return ci, t, curve(L, ds, d, w, fix, cls)

def planes(chains, J, ends, X, yd, cap, nb):
    """A gently tilted plane for every node where chains meet; nodes a few metres apart share one."""
    par = {}
    def f(a):
        while par.setdefault(a, a) != a: a = par[a]
        return a
    for c in chains:
        a, b = c["s"][0], c["s"][-1]
        if a in J and b in J and c["L"] - c["trim"].sum() < 9 and c["L"] < 42: par[f(a)] = f(b)
    grp = defaultdict(list)
    for n in ends: grp[f(n)].append(n)
    out = {}; tilt = {}
    for g, N in grp.items():
        ids = {}
        for n in N: ids.update(within(nb, n, 13.0 if n in J else 9.0))
        i = np.array(list(ids)); c = X[N].mean(0); w = np.exp(-(np.array([ids[k] for k in i]) / 8.0) ** 2); q = X[i] - c; A = np.column_stack([np.ones(len(i)), q]) * w[:, None]; r = max(np.hypot(*(X[N] - c).T).max(), 0)
        v = np.linalg.solve(A.T @ A + np.diag([1e-6, .5, .5]), A.T @ (w * yd[i])); m = math.hypot(v[1], v[2]); cl = min(G["chains"][a["c"]]["cls"] for n in N for a in ends[n])
        if any(n in J for n in N): lim = cap.get(g, .05 if m < .10 else max(.05 - (m - .10) * .3, .022)); lim = max(lim, min(m, r * .004))
        else: lim = GRADE[cl] * .9
        if m > lim: v[1:] *= lim / m
        tilt[g] = m
        for n in N: out[n] = np.array([v[0] + (X[n] - c) @ v[1:], v[1], v[2]])
    return out, f, tilt

def solve_all(chains, pool_n=9):
    with get_context("fork").Pool(pool_n) as p: return {ci: (t, y) for ci, t, y in p.imap_unordered(solve, sorted(range(len(chains)), key=lambda i: -chains[i]["L"]), chunksize=16)}

def lengths(ways):
    return sum(LineString([bc.proj(*q) for q in w["pts"]]).length for w in ways) / 1000

def stage():
    D = pickle.load(open(bc.CACHE + "/a.pkl", "rb")); D["land_u"] = shapely.union_all(D["land"]); allw = D["ways"]; ways = bc.main_component(allw); kept = {(w["id"], tuple(w["pts"][0])) for w in ways}; log("km of road %.0f, kept %.0f" % (lengths(allw), lengths(ways)))
    D["bld"] = bc.CITY.load_buildings(bc.proj, bc.RAW); fit_widths(ways, STRtree([b[0] for b in D["bld"]])); D["ways"] = ways
    X, order, sway, deck, nb = sample(D, ways); N = len(X); hw = np.array([w["hw"] for w in ways])[sway]; cls = np.array([w["cls"] for w in ways])[sway]; I, J_, L = edges(nb); log("samples", N, "on decks", (deck > 0).sum(), "in tunnels", (deck < 0).sum())
    # Carriageways side by side share the gap between them.
    T = np.zeros((N, 2))
    for w in ways: q = X[w["s"]]; t = np.gradient(q, axis=0); T[w["s"]] = t / np.maximum(np.hypot(*t.T), 1e-9)[:, None]
    tree = STRtree(shapely.points(X)); A, B = tree.query(shapely.points(X), predicate="dwithin", distance=18.0); m = A != B; A, B = A[m], B[m]; d = np.hypot(*(X[A] - X[B]).T); tt = np.abs((T[A] * T[B]).sum(1)); lim = defaultdict(list)
    side = (order[A] == order[B]) & (tt > .93) & (sway[A] != sway[B]) & (d < hw[A] + hw[B]) & (np.abs(((X[B] - X[A]) * T[A]).sum(1)) < 2.2)
    for i, j, e in zip(A[side].tolist(), B[side].tolist(), d[side].tolist()): lim[sway[i]].append(e * hw[i] / (hw[i] + hw[j]))
    for wi, v in lim.items():
        w = ways[wi]
        if len(v) > 3: w["hw"] = max(min(w["hw"], float(np.percentile(v, 25))), (w["fw"] + w["bw"]) * 3.0 / 2 + .2)
    hw = np.array([w["hw"] for w in ways])[sway]
    # Wanted heights: the ground, straight lines over gaps, and air above whatever a deck crosses.
    dem = bc.gauss(np.where(D["H"] < 0, 1.6, D["H"]).astype(float), .8); base = Height(dem)(X[:, 0], X[:, 1]); wet = ~shapely.contains_xy(D["land_u"], X[:, 0], X[:, 1]); deck[wet & (deck == 0)] = 1
    pin = np.zeros(N, bool); y = base.copy()
    for k, b in bc.CITY.BRIDGES.items():
        x, z = bc.proj(b[1], b[2]); e = np.hypot(X[:, 0] - x, X[:, 1] - z); sel = np.array([bc.is_bridge(ways[s], k) for s in sway]) & (e < b[4]) & (deck > 0)
        lift = np.where(order >= 2, 7.0, 0.0) if k == "bay" else 0.0; y = np.where(sel, b[3] + lift - (e / b[4]) ** 2 * 2.0, y); pin |= sel; log("  pinned", k, sel.sum())
    y = stretch(y, (deck != 0) & ~pin, I, J_, L); y0 = y.copy(); up = (order[A] > order[B]) & (d < hw[A] + hw[B] + 1.0) & ((tt < .93) | (order[A] >= 2)); near = {}; cons = []
    for i, j in zip(A[up].tolist(), B[up].tolist()):
        if i not in near: near[i] = within(nb, i, 90.0)
        if j not in near[i]: cons.append((i, j))
    cons = np.array(cons).reshape(-1, 2); under = deck[cons[:, 0]] <= 0; dig = cons[under & (deck[cons[:, 1]] < 0)]; cons = cons[~under]; grade = np.array([GRADE[c] for c in cls]); extra = np.zeros(len(cons)); log("crossings", len(cons))
    chains, arms = cm.build_chains(D | dict(X=X)); Jn, ends = cm.junctions(D | dict(X=X), chains); log("chains", len(chains), "junctions", len(Jn))
    owner = [None] * N; cap = {}
    for rnd in range(5):
        for level in sorted(set(order[cons[:, 0]].tolist())):
            k = order[cons[:, 0]] == level; low = np.full(N, -1e9); np.maximum.at(low, cons[k, 0], y[cons[k, 1]] + CLEAR + extra[k]); y = cone(y, low, nb, grade)
        for i, j in dig: y[j] = min(y[j], y[i] - CLEAR - 1.0)            # a tunnel ducks under the street, never the other way round
        wt = np.where((y > base + .3) | (deck != 0), 3.0, 1.0); G.update(chains=chains, X=X, yt=y, wt=wt); pl, find, tilt = planes(chains, Jn, ends, X, y, cap, nb); G["plane"] = pl; prof = solve_all(chains)
        ys = np.zeros(N); cnt = np.zeros(N); worst = []
        for ci, c in enumerate(chains):
            t, v = prof[ci]; q = np.interp(c["t"], t, v); np.add.at(ys, c["s"], q); np.add.at(cnt, c["s"], 1); g = np.abs(np.diff(v) / t[1]).max(); worst.append(g); lim_ = GRADE[c["cls"]] + .012
            if g > lim_ and rnd < 4 and c["cls"] not in (0, 5):
                for e in (c["s"][0], c["s"][-1]):
                    if e in pl: r = find(e); cap[r] = min(cap.get(r, .04) * 1.5, max(tilt[r], .03), .24)
        ys = np.where(cnt > 0, ys / np.maximum(cnt, 1), y); lack = np.maximum(ys[cons[:, 1]] + CLEAR - .6 - ys[cons[:, 0]], 0); extra = np.minimum(extra + lack, 2.5); worst = np.array(worst); log("round", rnd, "steepest", np.sort(worst)[-6:].round(3), "over 0.34:", (worst > .34).sum(), "crossings short by", lack.max().round(2), "over .5:", (lack > .5).sum())
    y = ys; seen = []
    for k in np.argsort(-lack):
        if lack[k] < .4: break
        p = X[cons[k, 0]]
        if all(np.hypot(*(p - q)) > 60 for q in seen): seen.append(p); log("   low crossing %.2f at" % lack[k], p.round().tolist(), ways[sway[cons[k, 0]]]["name"], order[cons[k]], "over", ways[sway[cons[k, 1]]]["name"])
    prof = [prof[i] for i in range(len(chains))]
    # What stands on structure, what the ground follows.
    lifted = deck != 0; hot = np.nonzero(deck != 0)[0]; reach = {int(i): 0.0 for i in hot}; q = [(0.0, i) for i in reach]
    while q:
        e, v = heapq.heappop(q)
        if e > reach[v]: continue
        for u, l in nb[v].items():
            if e + l < 160 and e + l < reach.get(u, 1e9) and abs(y[u] - base[u]) > 1.3: reach[u] = e + l; heapq.heappush(q, (e + l, u))
    lifted[list(reach)] = True; log("lifted samples", lifted.sum())
    D["DEM"] = D["H"]; D["H"], near_ = stamp(np.where(D["H"] < 0, D["H"], dem), chains, X, prof, lifted); HS = Height(D["H"])(X[:, 0], X[:, 1]); h = np.where(lifted, y - HS, 0.0); np.save(bc.CACHE + "/near.npy", near_)
    off = np.abs(HS - y)[~lifted]; log("ground under the road, off by p99 %.2f max %.2f" % (np.percentile(off, 99), off.max()))
    steep = sorted(((worst[ci], ways[c["e"][len(c["e"]) // 2][0]]["name"], X[c["s"][len(c["s"]) // 2]].round().tolist(), round(c["L"])) for ci, c in enumerate(chains) if c["L"] > 40), key=lambda q: -q[0])[:40]; log("steepest:"); [print("   %.3f %s %s %d m" % q) for q in steep]
    D.update(X=X, y=y, h=h, HS=HS, order=order, sway=sway, deck=deck, nb=dict(nb), wet=wet, T=T, chains=chains, arms=dict(arms), J=Jn, ends=dict(ends), prof=prof, bad=[], lifted=lifted, base=base, steep=steep)
    pickle.dump(D, open(bc.CACHE + "/c.pkl", "wb"))

def stamp(dem, chains, X, prof, lifted):
    """Cut and fill: the ground takes the height of the nearest road, and returns to nature on a slope beyond."""
    P, Q, ya, yb, hw = [], [], [], [], []
    for c, (t, v) in zip(chains, prof):
        s = np.array(c["s"]); k = ~lifted[s[:-1]] & ~lifted[s[1:]]
        if not k.any(): continue
        p, h = cm.at(c, X, t, c["hw"]); m = (t[1:] + t[:-1]) / 2; o = k[np.clip(np.searchsorted(c["t"], m) - 1, 0, len(k) - 1)]; P.append(p[:-1][o]); Q.append(p[1:][o]); ya.append(v[:-1][o]); yb.append(v[1:][o]); hw.append(((h[1:] + h[:-1]) / 2)[o])
    P, Q, ya, yb, hw = map(np.concatenate, (P, Q, ya, yb, hw)); num = np.zeros(dem.size); den = np.zeros(dem.size); near = np.full(dem.size, 1e9); M = (P + Q) / 2; FAR = 26.0
    for r0 in range(0, len(P), 6000):
        e = slice(r0, r0 + 6000); w = hw[e][:, None]; R = float(w.max()) + FLAT + FAR; n = int(math.ceil(R / 4)) + 1; o = np.arange(-n, n + 1); ox, oz = [q.ravel() for q in np.meshgrid(o, o)]; ok = ox ** 2 + oz ** 2 <= (n + 1) ** 2; ox, oz = ox[ok], oz[ok]
        i = np.round((M[e, 0] - bc.GX0) / 4).astype(int)[:, None] + ox; j = np.round((M[e, 1] - bc.GZ0) / 4).astype(int)[:, None] + oz; ok = (i >= 0) & (i < bc.GNX) & (j >= 0) & (j < bc.GNZ); px, pz = bc.GX0 + i * 4.0, bc.GZ0 + j * 4.0
        p, v = P[e], (Q - P)[e]; l2 = np.maximum((v ** 2).sum(1), 1e-6)[:, None]; t = np.clip(((px - p[:, :1]) * v[:, :1] + (pz - p[:, 1:]) * v[:, 1:]) / l2, 0, 1); dd = np.hypot(px - p[:, :1] - t * v[:, :1], pz - p[:, 1:] - t * v[:, 1:]); ok &= dd < w + FLAT + FAR
        g = 1 / (dd / w + .35) ** 7 * np.sqrt(l2); yy = ya[e][:, None] * (1 - t) + yb[e][:, None] * t; ix = (j * bc.GNX + i)[ok]; u, inv = np.unique(ix, return_inverse=True); num[u] += np.bincount(inv, (g * yy)[ok]); den[u] += np.bincount(inv, g[ok]); np.minimum.at(near, ix, (dd - w)[ok])
    r = (num / np.maximum(den, 1e-30)).reshape(dem.shape); near = near.reshape(dem.shape); has = near < FLAT + FAR - 1; diff = dem - r; width = np.clip(np.abs(diff) * 1.2, 5.0, FAR - 3); t = np.clip((near - FLAT) / width, 0, 1); t = t * t * (3 - 2 * t)
    out = np.where(has & (dem > -.5), r + diff * t, dem); return out.astype(np.float32), near.astype(np.float32)
