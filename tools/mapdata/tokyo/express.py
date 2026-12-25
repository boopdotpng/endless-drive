"""Expressway (and railway) alignment: smooth plan curves with tangent merges, then one least-squares fit of all levels.
Unknown heights sit at knots about 28 m apart; samples between them follow a cubic, so profiles are C1 everywhere."""
import pickle
from collections import defaultdict, Counter
import shapely
from shapely import STRtree
from shapely.geometry import LineString, Point
from common import *
from streets import key

DS, KNOT = 4.0, 28.0
HW = {1: 2.75, 2: 4.0, 3: 5.65, 4: 7.3, 5: 8.95}
CLEAR = 6.3                                    # deck above deck: 4.7 m of air and 1.5 m of girder

def unit(v): return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)
def right(t): return np.stack([-t[..., 1], t[..., 0]], -1)

# ------------------------------------------------------------------ plan
def edges_of(D):
    """All expressway edges as runs of one way, marked as drivable or scenery."""
    kept = defaultdict(set)
    for w in D["xway"]:
        k = [key(p) for p in w["pts"]]; kept[w["id"]] |= set(zip(k, k[1:]))
    seen, runs = set(), []
    for w in D["xway"] + D["ghost"]:
        k = [key(p) for p in w["pts"]]; run = None
        for i in range(len(k) - 1):
            e = (w["id"], k[i], k[i + 1])
            if e in seen: run = None; continue
            seen.add(e); g = (k[i], k[i + 1]) not in kept[w["id"]]
            if run and run["ghost"] == g: run["k"].append(k[i + 1]); run["p"].append(proj(*w["pts"][i + 1])); continue
            run = dict(k=[k[i], k[i + 1]], p=[proj(*w["pts"][i]), proj(*w["pts"][i + 1])], ghost=g, w=w); runs.append(run)
    return runs

def chain_up(runs):
    outs, ins = defaultdict(list), defaultdict(list)
    cut = Counter(k for r in runs for k in (r["k"][0], r["k"][-1])); inner = {k for r in runs for k in r["k"][1:-1] if k in cut}
    if inner:                                  # split runs where another one joins mid-way
        new = []
        for r in runs:
            a = 0
            for i in range(1, len(r["k"])):
                if i == len(r["k"]) - 1 or r["k"][i] in inner: new.append({**r, "k": r["k"][a:i + 1], "p": r["p"][a:i + 1]}); a = i
        runs = new
    for i, r in enumerate(runs): outs[r["k"][0]].append(i); ins[r["k"][-1]].append(i)
    simple = lambda k: len(outs[k]) == 1 and len(ins[k]) == 1 and runs[outs[k][0]]["ghost"] == runs[ins[k][0]]["ghost"]
    used, chains = set(), []
    for start in [i for i, r in enumerate(runs) if not simple(r["k"][0])] + list(range(len(runs))):
        if start in used: continue
        i = start; seq = []
        while i not in used:
            used.add(i); seq.append(i); k = runs[i]["k"][-1]
            if not simple(k): break
            i = outs[k][0]
        P, W = [runs[seq[0]]["p"][0]], []
        for j in seq: P += runs[j]["p"][1:]; W += [runs[j]["w"]] * (len(runs[j]["p"]) - 1)
        chains.append(dict(a=runs[seq[0]]["k"][0], b=runs[seq[-1]]["k"][-1], poly=np.array(P), seg=W, ghost=runs[seq[0]]["ghost"]))
    return chains

def sample(c, default):
    P = c["poly"]; d = np.hypot(*np.diff(P, axis=0).T); ok = np.concatenate([[True], d > .05]); P = P[ok]; W = [w for w, k in zip(c["seg"], ok[1:]) if k]
    if len(P) < 2: return False
    d = np.hypot(*np.diff(P, axis=0).T); s = np.concatenate([[0], np.cumsum(d)]); n = max(2, round(s[-1] / DS)); t = np.linspace(0, s[-1], n + 1)
    c["q"] = np.stack([np.interp(t, s, P[:, 0]), np.interp(t, s, P[:, 1])], 1); c["t"] = t; seg = np.clip(np.searchsorted(s, t, side="right") - 1, 0, len(W) - 1); c["w"] = [W[i] for i in seg]
    c["n"] = np.array([w.get("lanes") or default(w) for w in c["w"]]); c["n"] = np.clip(c["n"], 1, 5)
    for i in range(1, len(c["n"])):              # no lane sections shorter than 40 m
        if c["n"][i] != c["n"][i - 1] and i + 10 > len(c["n"]) and i > 10: c["n"][i:] = c["n"][i - 1]
    r = 0
    for i in range(1, len(c["n"]) + 1):
        if i == len(c["n"]) or c["n"][i] != c["n"][r]:
            if i - r < 10 and i - r < len(c["n"]): c["n"][r:i] = c["n"][r - 1] if r else c["n"][min(i, len(c["n"]) - 1)]
            r = i
    h = np.array([HW[int(k)] for k in c["n"]]); g = np.exp(-.5 * (np.arange(-12, 13) / 4.5) ** 2); g /= g.sum(); c["hw"] = np.convolve(np.pad(h, 12, mode="edge"), g, "valid"); return True

def fair(q, off, ends, lam=45.0, w=None):
    """Smoothing spline through q shifted sideways by off (n,2); ends = ((position, tangent), (position, tangent))."""
    n = len(q); goal = q + off; A = np.zeros((n, n)); i = np.arange(n); ww = np.ones(n) if w is None else w; A[i, i] = ww; B = goal * ww[:, None]
    if n > 2:
        for a, x in ((0, 1.), (1, -2.), (2, 1.)):
            for b, y in ((0, 1.), (1, -2.), (2, 1.)): A[i[:-2] + a, i[:-2] + b] += lam * x * y
    ds = np.hypot(*(q[1:] - q[:-1]).T).mean(); big = 1e6
    for k, (p, t) in enumerate(ends):
        e = 0 if k == 0 else n - 1; o = 1 if k == 0 else n - 2; A[e, e] += big; B[e] += big * p
        if t is not None and n > 4: A[o, o] += big; B[o] += big * (p + t * ds * (1 if k == 0 else -1))
    return np.linalg.solve(A, B)

def plan(chains):
    outs, ins = defaultdict(list), defaultdict(list)
    for i, c in enumerate(chains): outs[c["a"]].append(i); ins[c["b"]].append(i)
    def dirn(c, end, L=14):                      # travel direction near an end of the raw line
        m = max(1, min(int(L / DS), len(c["q"]) - 1)); return unit(c["q"][m] - c["q"][0] if end == 0 else c["q"][-1] - c["q"][-1 - m])
    nodes = {}
    for k in set(outs) | set(ins):
        O, I = outs[k], ins[k]; at = chains[O[0]]["q"][0] if O else chains[I[0]]["q"][-1]
        if not O or not I: nodes[k] = dict(p=at, t=None, W=0, O=O, I=I, trunk=None); continue
        side = ("I", I, 1) if len(O) >= len(I) else ("O", O, 0); trunk = max(side[1], key=lambda i: (not chains[i]["ghost"], chains[i]["hw"][0 if side[0] == "O" else -1])); t = dirn(chains[trunk], side[2])
        other = O if side[0] == "I" else I; best = max(other, key=lambda i: float(dirn(chains[i], 0 if side[0] == "I" else 1) @ t) + .05 * chains[i]["hw"][0])
        t = unit(t + dirn(chains[best], 0 if side[0] == "I" else 1)); nodes[k] = dict(p=at, t=t, W=chains[trunk]["hw"][0 if side[0] == "O" else -1], O=O, I=I, trunk=trunk, main=best)
    for k, N in nodes.items():                   # sideways places of the branches
        N["off"] = {}
        for L, end in ((N["O"], 0), (N["I"], 1)):
            if N["t"] is None or len(L) < 2:
                for i in L: N["off"][(i, end)] = 0.0
                continue
            def ang(i): d = dirn(chains[i], end, 40); r = right(N["t"]); return float(d @ r) * (1 if end == 0 else -1)
            S = sorted(L, key=ang); W = max(N["W"], max(chains[i]["hw"][-end] for i in S))
            for j, i in enumerate(S): h = chains[i]["hw"][-end]; N["off"][(i, end)] = float(-(W - h) if j == 0 else (W - h) if j == len(S) - 1 else 0)
    push = [np.zeros_like(c["q"]) for c in chains]
    for it in range(7):
        for i, c in enumerate(chains):
            A, B = nodes[c["a"]], nodes[c["b"]]; n = len(c["q"]); off = push[i].copy(); t = c["t"]; L = t[-1]; e = []
            for N, end, s in ((A, 0, t), (B, 1, L - t)):
                o = N["off"][(i, end)]; T = N["t"]
                if T is None: T = dirn(c, end, 6); e.append((N["p"], T)); continue
                off += np.outer(o * np.exp(-(s / 26.0) ** 2), right(T)); e.append((N["p"] + right(T) * o, T))
            c["p"] = fair(c["q"], off, e)
        if it == 6: break
        # Push parallel carriageways apart until a median barrier fits between them.
        X = np.concatenate([c["p"] for c in chains]); own = np.repeat(np.arange(len(chains)), [len(c["p"]) for c in chains]); idx = np.concatenate([np.arange(len(c["p"])) for c in chains]); hw = np.concatenate([c["hw"] for c in chains]); T = np.concatenate([unit(np.gradient(c["p"], axis=0)) for c in chains]); lay = np.concatenate([[level(w) for w in c["w"]] for c in chains])
        tr = STRtree(shapely.points(X)); a, b = tr.query(shapely.points(X), predicate="dwithin", distance=14.0); d = X[a] - X[b]; al = np.abs((d * T[b]).sum(1)); cs = (T[a] * T[b]).sum(1); lat = (d * right(T[b])).sum(1)
        share = np.array([[bool({chains[i]["a"], chains[i]["b"]} & {chains[j]["a"], chains[j]["b"]})] for i, j in zip(own[a], own[b])]).ravel() if len(a) else np.zeros(0, bool)
        # Branches of one fork run side by side once they have had 90 m to part; the ramp moves, not the main road.
        tt = np.concatenate([c["t"] for c in chains]); ce = [(c["a"], c["b"]) for c in chains]; LL = [c["t"][-1] for c in chains]; grow = np.ones(len(a)); mine = np.full(len(a), .55); lnk = np.array([bool(c["w"][0].get("link")) for c in chains]); hint = np.zeros(len(a))
        for j in np.nonzero(share)[0]:
            p, q = own[a[j]], own[b[j]]; s = 1e9
            for e in (0, 1):
                if ce[p][e] == ce[q][e]: u = max(tt[a[j]] if e == 0 else LL[p] - tt[a[j]], 0); s = min(s, u); hint[j] = nodes[ce[p][e]]["off"][(p, e)] - nodes[ce[p][e]]["off"][(q, e)]
            grow[j] = 0 if s > 1e8 else np.clip((s - 24) / 66, 0, 1); mine[j] = .55 if lnk[p] == lnk[q] else 1.1 if lnk[p] else 0.0
        lat = np.where((np.abs(lat) < 1.0) & (hint != 0), np.sign(hint) * .5, lat); need = (hw[a] + hw[b] + .55) * grow - np.abs(lat); m = (own[a] != own[b]) & (al < 2.2) & (np.abs(cs) > .93) & (need > 0) & ((np.abs(lay[a] - lay[b]) < .9) | (np.abs(lat) > .62 * (hw[a] + hw[b]))) ; mv = np.zeros((len(X), 2)); 
        for j in np.nonzero(m)[0]: v = np.sign(lat[j]) * min(need[j], 3.0) * .55 * right(T[b[j]]) * mine[j] / .55; mv[a[j]] = v if np.hypot(*v) > np.hypot(*mv[a[j]]) else mv[a[j]]
        s = 0; g = np.exp(-.5 * (np.arange(-9, 10) / 3.5) ** 2); g /= g.sum()
        for i, c in enumerate(chains): n = len(c["p"]); v = mv[s:s + n]; s += n; push[i] += np.stack([np.convolve(np.pad(v[:, k], 9, mode="edge"), g, "valid") for k in (0, 1)], 1)
        log("  parallel samples too close", int(m.sum()))
    return nodes

def level(w):
    """Storey of a way as one number, below zero for tunnels and cuttings."""
    l = w.get("lay") or 0
    if w.get("tun") and l < 0: return float(l)
    if w.get("cut"): return -.6
    if w.get("br") or w.get("tun") and l > 0: return float(max(l, 1))
    return float(l) if l else 0.0

# ------------------------------------------------------------------ levels
class Fit:
    def __init__(s, chains, nodes, HF):
        s.ch = chains; s.nodes = nodes; ids = {}; N = 0
        def node(k):
            nonlocal N
            if k not in ids: ids[k] = N; N += 1
            return ids[k]
        for c in chains:
            m = max(1, round(c["t"][-1] / KNOT)); c["kt"] = np.linspace(0, c["t"][-1], m + 1); mid = list(range(N, N + m - 1)); N += m - 1; c["kid"] = [node(c["a"])] + mid + [node(c["b"])]
        s.N = N; s.X = np.concatenate([c["p"] for c in chains]); s.own = np.repeat(np.arange(len(chains)), [len(c["p"]) for c in chains]); s.first = np.concatenate([[0], np.cumsum([len(c["p"]) for c in chains])]); s.hw = np.concatenate([c["hw"] for c in chains]); s.g = HF(s.X[:, 0], s.X[:, 1]); s.T = np.concatenate([unit(np.gradient(c["p"], axis=0)) for c in chains]); s.lv = np.concatenate([[level(w) for w in c["w"]] for c in chains]); s.t = np.concatenate([c["t"] for c in chains])
        s.I = np.zeros((len(s.X), 4), int); s.W = np.zeros((len(s.X), 4)); s.curv = []; s.seg = []
        for i, c in enumerate(chains):
            k, kt = c["kid"], c["kt"]; A, B = nodes[c["a"]], nodes[c["b"]]; pre = post = None
            if A["I"] and A["t"] is not None: j = A["trunk"] if A["trunk"] in A["I"] else A.get("main") if A.get("main") in A["I"] else A["I"][0]; q = chains[j]; pre = (q["kid"][-2], q["kt"][-1] - q["kt"][-2])
            if B["O"] and B["t"] is not None: j = B["trunk"] if B["trunk"] in B["O"] else B.get("main") if B.get("main") in B["O"] else B["O"][0]; q = chains[j]; post = (q["kid"][1], q["kt"][1] - q["kt"][0])
            K = [pre[0] if pre else k[0]] + k + [post[0] if post else k[-1]]; Q = np.concatenate([[-(pre[1] if pre else 0)], kt, [kt[-1] + (post[1] if post else 0)]])
            u = c["t"]; j = np.clip(np.searchsorted(kt, u, side="right") - 1, 0, len(kt) - 2); l = kt[j + 1] - kt[j]; f = (u - kt[j]) / l; h01 = f * f * (3 - 2 * f); h10 = f * (1 - f) ** 2 * l; h11 = -f * f * (1 - f) * l; m0 = Q[j + 2] - Q[j]; m1 = Q[j + 3] - Q[j + 1]; r = slice(s.first[i], s.first[i + 1])
            s.I[r] = np.array(K)[np.stack([j, j + 1, j + 2, j + 3], 1)]; s.W[r] = np.stack([-h10 / m0, 1 - h01 - h11 / m1, h01 + h10 / m0, h11 / m1], 1)
            for z in range(len(K) - 2):
                if K[z] != K[z + 1] and K[z + 1] != K[z + 2]: s.curv.append((K[z], K[z + 1], K[z + 2], Q[z + 1] - Q[z], Q[z + 2] - Q[z + 1]))
            s.seg += [(k[z], k[z + 1], kt[z + 1] - kt[z], .092 if c["w"][0].get("link") else c.get("grade", .07)) for z in range(len(k) - 1)]
        s.curv, s.seg = np.array(s.curv), np.array(s.seg)
    def add(s, M, R, I, W, target, w):
        """sum w (W.y[I] - target)^2"""
        I, W = np.atleast_2d(I), np.atleast_2d(W); w = np.broadcast_to(w, len(I)); k = I.shape[1]
        np.add.at(R, I.ravel(), (W * (w * target)[:, None]).ravel()); np.add.at(M, (np.repeat(I, k, 1).ravel(), np.tile(I, (1, k)).ravel()), (W[:, :, None] * W[:, None, :] * w[:, None, None]).ravel())
    def solve(s, goal, wgoal, hard, same, above, rounds=16, ws=60.0, wg=45.0):
        """goal per sample; hard = (samples, heights); same = pairs; above = [(hi, lo or -1, bound)] with bound the needed gap or level."""
        M0 = np.zeros((s.N, s.N)); R0 = np.zeros(s.N); s.add(M0, R0, s.I, s.W, goal, wgoal)
        a, b, c, l0, l1 = s.curv.T; m = 2 / (l0 + l1); s.add(M0, R0, np.stack([a, b, c], 1).astype(int), np.stack([m / l0, -m / l0 - m / l1, m / l1], 1), 0 * a, 2e6)
        if len(hard[0]): s.add(M0, R0, s.I[hard[0]], s.W[hard[0]], np.asarray(hard[1], float), 3e3)
        if len(same): s.add(M0, R0, np.concatenate([s.I[same[:, 0]], s.I[same[:, 1]]], 1), np.concatenate([s.W[same[:, 0]], -s.W[same[:, 1]]], 1), np.zeros(len(same)), ws)
        y = np.linalg.solve(M0, R0); hi, lo, gap = above; act = np.zeros(len(hi), bool); gact = np.zeros(len(s.seg), bool); p, q = s.seg[:, 0].astype(int), s.seg[:, 1].astype(int); two = lo >= 0
        for it in range(rounds):
            f = (s.W * y[s.I]).sum(1); have = f[hi] - np.where(two, f[lo], 0); sign = np.sign(gap[:, 0]); bad = (have - gap[:, 1]) * sign < 0; dy = y[q] - y[p]; gb = np.abs(dy) > s.seg[:, 2] * s.seg[:, 3]
            worst = float(np.max((gap[:, 1] - have) * sign, initial=0)); new = int((bad & ~act).sum()); act = act * (((have - gap[:, 1]) * sign) < .25) | bad; gact = (gact & (np.abs(dy) > .93 * s.seg[:, 2] * s.seg[:, 3])) | gb
            if it % 5 == 0 or it == rounds - 1: log("   round", it, "short of clearance", int(bad.sum()), "worst %.2f" % worst, "new", new, "steep", int(gb.sum()))
            M, R = M0.copy(), R0.copy(); x = act & two
            if x.any(): s.add(M, R, np.concatenate([s.I[hi[x]], s.I[lo[x]]], 1), np.concatenate([s.W[hi[x]], -s.W[lo[x]]], 1), gap[x, 1] + .08 * sign[x], 60.0)
            x = act & ~two
            if x.any(): s.add(M, R, s.I[hi[x]], s.W[hi[x]], gap[x, 1] + .08 * sign[x], 60.0)
            if gact.any(): s.add(M, R, np.stack([p, q], 1)[gact], np.broadcast_to([-1., 1.], (int(gact.sum()), 2)), (np.sign(dy) * s.seg[:, 2] * s.seg[:, 3])[gact], wg)
            y = np.linalg.solve(M, R)
        return (s.W * y[s.I]).sum(1)

def smooth_along(c, v, sig):
    r = int(3 * sig / DS); g = np.exp(-.5 * (np.arange(-r, r + 1) * DS / sig) ** 2); g /= g.sum(); return np.convolve(np.pad(v, r, mode="edge"), g, "valid")

def pairs(P, Q, reach):
    a, b = STRtree(shapely.points(Q)).query(shapely.points(P), predicate="dwithin", distance=reach); return a, b

def setup(bc):
    D = pickle.load(open(CACHE + "/b.pkl", "rb")); return D, bc.Height(D["H"]), D["X"], D["y"], np.array([w["hw"] for w in D["ways"]])[D["sway"]], np.array([max(w["lay"], 1) if w["br"] else 0 for w in D["ways"]])[D["sway"]]

def solve_rail(bc):
    D, HF, SX, SY, shw, slay = setup(bc); XP, XL = [], []
    for w in D["xway"] + D["ghost"]: L = LineString([proj(*p) for p in w["pts"]]); m = max(2, int(L.length / 5)); XP += [(q.x, q.y) for q in shapely.line_interpolate_point(L, np.linspace(0, L.length, m))]; XL += [level(w)] * m
    XP, XL = np.array(XP), np.array(XL)
    # ---- railways first: they give the expressway its obstacles
    rail = []; seen = set()
    for r in D["rail"]:
        P = np.array(r["p"]); W = dict(lay=r["lay"], br=r["br"], cut=r["cut"], emb=r["emb"], kind=r["kind"]); rail.append(dict(a=tuple(np.round(P[0], 2)), b=tuple(np.round(P[-1], 2)), poly=P, seg=[W] * (len(P) - 1), ghost=False, id=r["id"], name=r["name"]))
    rail = [c for c in rail if sample(c, lambda w: 1)]
    for c in rail: c["hw"] = np.full(len(c["q"]), 1.9); c["grade"] = .025
    outs, ins = defaultdict(list), defaultdict(list)
    for i, c in enumerate(rail): outs[c["a"]].append(i); ins[c["b"]].append(i)
    nodes = {}
    for k in set(outs) | set(ins):
        O, I = outs[k], ins[k]; t = unit(sum(unit(rail[i]["q"][1] - rail[i]["q"][0]) for i in O) + sum(unit(rail[i]["q"][-1] - rail[i]["q"][-2]) for i in I)) if O and I else None
        nodes[k] = dict(p=rail[O[0]]["q"][0] if O else rail[I[0]]["q"][-1], t=t, O=O, I=I, trunk=I[0] if I else None, main=O[0] if O else None)
    for c in rail: c["p"] = fair(c["q"], 0 * c["q"], [(nodes[c[e]]["p"], nodes[c[e]]["t"]) for e in "ab"], 25.0)
    F = Fit(rail, nodes, HF); mono = np.concatenate([[w["kind"] != "rail" for w in c["w"]] for c in rail]); emb = np.concatenate([[bool(w["emb"]) for w in c["w"]] for c in rail]); g = np.concatenate([smooth_along(c, F.g[F.first[i]:F.first[i + 1]], 90) for i, c in enumerate(rail)])
    goal = g + np.where(F.lv > 0, np.where(mono, 11.0, 7.0), np.where(emb, 3.0, np.where(F.lv < 0, -4.0, .4))); t = (F.X - RAINBOW) @ AXIS; rb = (np.abs(t) < 430) & (np.hypot(*(F.X - RAINBOW).T) < 440); w = np.where(mono & rb, 8.0, .02); goal = np.where(mono & rb, upper_road(t) - 8.6, goal)
    a, b = pairs(F.X, F.X, 6.5); al = np.abs(((F.X[a] - F.X[b]) * F.T[b]).sum(1)); m = (F.own[a] < F.own[b]) & (al < 2.2) & (np.abs((F.T[a] * F.T[b]).sum(1)) > .95) & (np.abs(F.lv[a] - F.lv[b]) < .7) & (mono[a] == mono[b]); same = np.stack([a[m], b[m]], 1)
    hi, lo, gap = [], [], []
    a, b = pairs(F.X, SX, 16.0); m = np.hypot(*(F.X[a] - SX[b]).T) < 1.9 + shw[b]; a, b = a[m], b[m]; up = (F.lv[a] > slay[b]) & (F.lv[a] > 0); dn = (F.lv[a] < slay[b]) & (F.lv[a] <= 0)
    for i, j in zip(a[up], b[up]): hi.append(i); lo.append(-1); gap.append((1, SY[j] + 5.9))
    for i, j in zip(a[dn], b[dn]): hi.append(i); lo.append(-1); gap.append((-1, SY[j] - 6.0))
    a, b = pairs(F.X, XP, 6.0); m = (F.lv[a] > XL[b]) & (XL[b] > 0); up = set(a[m])
    for i in up: hi.append(i); lo.append(-1); gap.append((1, g[i] + 13.6))          # over an expressway that is itself over streets
    a, b = pairs(F.X, F.X, 4.0); m = (F.lv[a] > F.lv[b] + .5) & (np.abs((F.T[a] * F.T[b]).sum(1)) < .9)
    for i, j in zip(a[m], b[m]): hi.append(i); lo.append(j); gap.append((1, 6.4))
    log("railway samples", len(F.X), "knots", F.N, "level constraints", len(hi)); y = F.solve(goal, w, ([], []), same, (np.array(hi), np.array(lo), np.array(gap, float)), 10)
    for i, c in enumerate(rail): c["y"] = y[F.first[i]:F.first[i + 1]]; c["lv"] = F.lv[F.first[i]:F.first[i + 1]]
    for c in rail: [c.pop(k, None) for k in ("seg", "poly", "q", "kid", "kt")]
    pickle.dump((rail, F.X, y, F.lv), open(CACHE + "/rail.pkl", "wb"))

def solve(bc):
    D, HF, SX, SY, shw, slay = setup(bc); rail, RX, RY, RL = pickle.load(open(CACHE + "/rail.pkl", "rb")); skey = {k: i for w in D["ways"] for k, i in ((key(w["pts"][0]), w["s"][0]), (key(w["pts"][-1]), w["s"][-1]))}
    skip = set()
    for go in range(4):
        out = fit_express(bc, D, HF, SX, SY, shw, slay, rail, RX, RY, RL, skey, skip)
        if not (out - skip): break
        skip |= out; log("scenery left out after a clash", len(skip))

def fit_express(bc, D, HF, SX, SY, shw, slay, rail, RX, RY, RL, skey, skip):
    ch = [c for c in chain_up([r for r in edges_of(D) if not (r["ghost"] and r["w"]["id"] in skip)]) if sample(c, lambda w: 1 if w["link"] else 2)]; nodes = plan(ch); F = Fit(ch, nodes, HF); lv = F.lv; lean = lean_of(ch, nodes, F); log("expressway chains", len(ch), "samples", len(F.X), "knots", F.N, "km %.1f" % (sum(c["t"][-1] for c in ch) / 1e3))
    g = np.concatenate([smooth_along(c, F.g[F.first[i]:F.first[i + 1]], 110) for i, c in enumerate(ch)]); goal = g + np.where(lv > 0, 10.0 + 2.0 * np.minimum(lv - 1, 3), np.where(lv < 0, np.where(lv > -.9, -6.8, -2.5 - 6.0 * -lv), np.where(lean > 0, 8.0, np.where(lean < 0, -5.5, 0)))); w = np.where(lv == 0, .004, .012)
    ax = AXIS; rel = F.X - RAINBOW; rb = (np.abs(rel @ ax) < 430) & (np.abs(rel @ right(ax)) < 60); goal[rb] = upper_road(rel[rb] @ ax); w[rb] = 9.0
    hs, hy = [], []; ramp_end = np.full(len(F.X), 1e9)
    for i, c in enumerate(ch):
        n = len(c["p"]); r = np.arange(F.first[i], F.first[i + 1])
        for k, e, q, t in ((c["a"], 0, r, c["t"]), (c["b"], -1, r[::-1], c["t"][-1] - c["t"][::-1])):
            if k in skey: j = skey[k]; hs += [q[0], q[1]]; hy += [SY[j], F.g[q[1]] + SY[j] - F.g[q[0]]]; ramp_end[q] = np.minimum(ramp_end[q], t)
    log("ramp ends on streets", len(hs) // 2)
    same = []                                    # branches share a surface until they have parted
    done = np.zeros(len(F.X), bool); gore = set()
    for N in nodes.values():
        for L, e in ((N["O"], 0), (N["I"], 1)):
            for x in range(len(L)):
                for z in range(x + 1, len(L)):
                    i, j = L[x], L[z]; a = np.arange(F.first[i], F.first[i + 1]); b = np.arange(F.first[j], F.first[j + 1]); a, b = (a[::-1], b[::-1]) if e else (a, b); m = 0
                    while m < min(len(a), 46):
                        d = np.hypot(*(F.X[b[:min(len(b), m + 6)]] - F.X[a[m]]).T); k = int(d.argmin())
                        if d[k] > F.hw[a[m]] + F.hw[b[k]] + .4: break
                        same.append((a[m], b[k])); gore.add((i, j)); m += 1
    X = F.X; a, b = pairs(X, X, 18.5); m = F.own[a] != F.own[b]; a, b = a[m], b[m]; d = np.hypot(*(X[a] - X[b]).T); linked = np.array([(min(i, j), max(i, j)) in {(min(p), max(p)) for p in gore} for i, j in zip(F.own[a], F.own[b])]) if len(a) < 2000 else None
    gs = {(min(p), max(p)) for p in gore}; pk = np.minimum(F.own[a], F.own[b]) * 100000 + np.maximum(F.own[a], F.own[b]); linked = np.isin(pk, [p * 100000 + q for p, q in gs]); joined = {tuple(p) for p in same} | {tuple(p[::-1]) for p in same}; coup = defaultdict(float)
    for p, q in same: coup[(F.own[p], F.own[q], 0)] = 0
    tch = np.array([bool({ch[i]["a"], ch[i]["b"]} & {ch[j]["a"], ch[j]["b"]}) for i, j in zip(F.own[a], F.own[b])]); coupled = np.zeros(len(X), bool); coupled[[p for q in same for p in q]] = True
    par = (np.abs((F.T[a] * F.T[b]).sum(1)) > .95) & (np.abs(((X[a] - X[b]) * F.T[b]).sum(1)) < 2.2) & (np.abs(lv[a] - lv[b]) < .5) & (d < F.hw[a] + F.hw[b] + 2.5) & ~linked & (a < b); nb = len(same); same = np.array(same + list(zip(a[par], b[par]))); ws = np.r_[np.full(nb, 3000.0), np.full(len(same) - nb, 25.0)]; log("coupled samples", len(same), "of them parallel carriageways", int(par.sum()))
    par_a, par_b = a[par], b[par]; hi, lo, gap = [], [], []; over = (d < F.hw[a] + F.hw[b] - .2) & (a < b) & (np.abs(lv[a] - lv[b]) >= .5) & ~(tch & ~linked & (np.minimum(F.t[a], [ch[i]["t"][-1] for i in F.own[a]] - F.t[a]) < 30)); near = coupled[a] & coupled[b] & linked; end = np.minimum(F.t, np.array([c["t"][-1] for c in ch])[F.own] - F.t); al = np.abs(((X[a] - X[b]) * F.T[b]).sum(1)); over &= ~near & ~((np.abs((F.T[a] * F.T[b]).sum(1)) > .9) & (al > 2.2)) & ~(tch & (np.minimum(end[a], end[b]) < 45)) & ~(((lv[a] == 0) | (lv[b] == 0)) & (np.abs((F.T[a] * F.T[b]).sum(1)) > .9) & (lean[a] * lean[b] > 0)) & ~((np.abs((F.T[a] * F.T[b]).sum(1)) > .9) & (d > .62 * (F.hw[a] + F.hw[b])))
    amb = (d < F.hw[a] + F.hw[b] - 1.0) & (a < b) & (np.abs(lv[a] - lv[b]) < .5) & ~par & ~near & ~tch; log("overlaps with no level difference in the data", int(amb.sum()))
    busy = X[np.unique(np.concatenate([a[over], b[over]]))]; bq, _ = pairs(X, busy, 190.0) if len(busy) else (np.zeros(0, int), 0); isb = np.zeros(len(X), bool); isb[bq] = True; k = np.r_[np.ones(nb, bool), ~(isb[par_a] & isb[par_b])]; same, ws = same[k], ws[k]; log("parallel couplings kept", int(k[nb:].sum()))
    flip = np.zeros(len(X), bool)                # the first metres after a fork where the branch tag jumps from below to above
    for N in nodes.values():
        if N["trunk"] is None or N["t"] is None or len(N["O"]) + len(N["I"]) < 3: continue
        q = N["trunk"]; e = lean[F.first[q + 1] - 1] if q in N["I"] else lean[F.first[q]]; raw = lv[F.first[q + 1] - 1] if q in N["I"] else lv[F.first[q]]
        for L, en in ((N["O"], 0), (N["I"], 1)):
            for i in L: rr = np.arange(F.first[i], F.first[i + 1]); t = F.t[rr] if en == 0 else F.t[rr[-1]] - F.t[rr]; flip[rr[(t < 90) & ((np.sign(lean[rr]) != np.sign(e)) | ((raw <= 0) & (lv[rr] > 0)))]] = True
    for i, j in zip(a[over], b[over]):
        if lv[i] < lv[j]: i, j = j, i
        hi.append(i); lo.append(j); gap.append((1, CLEAR))
    a, b = pairs(X, SX, 20.0); d = np.hypot(*(X[a] - SX[b]).T); m = d < F.hw[a] + shw[b]; a, b, d = a[m], b[m], d[m]; pl = np.abs((F.T[a] * D["T"][b]).sum(1)) > .85; m = ~(pl & ((ramp_end[a] < 220) | (lv[a] == 0))) & (ramp_end[a] > 30) & ~flip[a]; a, b = a[m], b[m]
    under = (lean[a] < slay[b]) & ((lean[a] < 0) | (slay[b] > 0)); 
    q0 = len(hi)
    for i, j, u in zip(a, b, under): hi.append(i); lo.append(-1); gap.append((-1, SY[j] - 6.0) if u else (1, SY[j] + 5.9))
    q1 = len(hi); a, b = pairs(X, RX, 9.5); m = np.hypot(*(X[a] - RX[b]).T) < F.hw[a] + 1.9; a, b = a[m], b[m]
    for i, j in zip(a, b):
        if ramp_end[i] < 40 or flip[i]: continue
        if lean[i] > RL[j] or (lean[i] == RL[j] and lean[i] > 0): hi.append(i); lo.append(-1); gap.append((1, RY[j] + 7.2))
        elif lean[i] < RL[j]: hi.append(i); lo.append(-1); gap.append((-1, RY[j] - 6.4))
    water = np.zeros(len(X), bool)               # decks over canals and tunnels under them
    for p, l in D["water"]:
        shapely.prepare(p); k = shapely.contains_xy(p, X[:, 0], X[:, 1])
        for i in np.nonzero(k)[0]: hi.append(i); lo.append(-1); gap.append((-1, l - 9.0) if lean[i] < -.7 else (1, l + (5.5 if lean[i] > 0 else -1.5)))
    for i in np.nonzero((lv <= -1) & (ramp_end > 90) & ~flip)[0]: hi.append(i); lo.append(-1); gap.append((-1, F.g[i] - 6.1))
    log("level constraints", len(hi)); y = F.solve(goal, w, (hs, hy), same, (np.array(hi), np.array(lo), np.array(gap, float)), 22, ws, 500.0)
    hi, lo, gap = np.array(hi), np.array(lo), np.array(gap); f = y[hi] - np.where(lo >= 0, y[lo], 0); short = (gap[:, 1] - f) * np.sign(gap[:, 0]); st_bound = np.zeros(len(hi), bool); st_bound[q0:q1] = True; log("clearance short by over 0.5 m:", int((short > .5).sum()), "over 1.5 m:", int((short > 1.5).sum()))
    tab = {}                                     # worst shortage per pair of chains
    for k in np.nonzero(short > .5)[0]:
        i = F.own[hi[k]]; j = F.own[lo[k]] if lo[k] >= 0 else -1; q = tab.setdefault((i, j), [0, 0, k]); q[0] += 1
        if short[k] > q[1]: q[1], q[2] = short[k], k
    say = lambda i, s: "%s%d %s%s x%d L%d" % ("ghost " if ch[i]["ghost"] else "", i, ch[i]["w"][0]["name"] or ch[i]["w"][0]["ref"] or "ramp", " link" if ch[i]["w"][0]["link"] else "", ch[i]["n"][0], ch[i]["t"][-1])
    for (i, j), (n, w0, k) in sorted(tab.items(), key=lambda t: -t[1][1])[:45]: log("    %.1f m x%d at" % (w0, n), np.round(X[hi[k]]).astype(int).tolist(), say(i, 0), "lv %.1f" % lv[hi[k]], "| " + (say(j, 0) + " lv %.1f" % lv[lo[k]] if j >= 0 else "bound %.1f, ground %.1f, ramp end %d" % (gap[k, 1], F.g[hi[k]], min(ramp_end[hi[k]], 9999))))
    for i, c in enumerate(ch):
        r = slice(F.first[i], F.first[i + 1]); c["y"] = y[r]; c["g"] = F.g[r]; c["lv"] = lv[r]; c["street"] = (skey.get(c["a"], -1), skey.get(c["b"], -1)); gr = np.gradient(c["y"], c["t"]); c["gr"] = gr; T = unit(np.gradient(c["p"], axis=0)); c["T"] = T
        c["k"] = np.gradient(np.unwrap(np.arctan2(T[:, 1], T[:, 0])), c["t"])
    gr = np.concatenate([c["gr"] for c in ch]); cv = np.concatenate([np.abs(np.gradient(c["gr"], c["t"])) for c in ch if len(c["t"]) > 3]); k = np.concatenate([np.abs(c["k"]) for c in ch]); sd = np.abs(y[same[:nb, 0]] - y[same[:nb, 1]])
    log("grade p99 %.3f max %.3f" % (np.percentile(np.abs(gr), 99), np.abs(gr).max()), "vertical radius p1 %.0f m" % (1 / np.percentile(cv, 99)), "plan radius p1 %.0f m" % (1 / np.percentile(k, 99)), "shared surface mismatch p99 %.3f max %.3f" % (np.percentile(sd, 99), sd.max()))
    for c in ch:
        for k in ("seg", "poly", "q", "kid", "kt"): c.pop(k, None)
    pickle.dump(dict(ch=ch, nodes=nodes, rail=rail, same=same[:nb]), open(CACHE + "/x.pkl", "wb"))
    bad = set(); f = y; k = np.nonzero((lv <= -1) & (y > F.g - 6.1 + .4) & (ramp_end > 90) & ~flip)[0]
    hills = [[*np.round(X[i], 1).tolist(), round(float(min(y[i] - F.g[i] + 6.1, 5.0)), 2)] for i in k] + [[*np.round(X[hi[q]], 1).tolist(), round(float(-gap[q, 0] * min(short[q] + .3, 5.0)), 2)] for q in np.nonzero((short > .4) & (lo < 0) & st_bound)[0]]; json.dump(hills, open(CACHE + "/bump.json", "w")); log("tunnel samples too shallow", len(k))
    json.dump(sorted({int(w["id"]) for (i, j), (n, w0, k) in tab.items() if w0 > 2.0 and n > 2 for q in [q for q in (i, j) if q >= 0 and ch[q]["w"][0]["link"] and not ch[q]["ghost"]][:1] for w in ch[q]["w"]}), open(CACHE + "/clash.json", "w"))
    for (i, j), (n, w0, k) in tab.items():
        if w0 > 1.0:
            for q in (i, j):
                if q >= 0 and ch[q]["ghost"]: bad |= {w["id"] for w in ch[q]["w"]}; break
    return bad

def lean_of(ch, nodes, F):
    """Sign of every untagged sample from the nearest tagged one, through junctions if needed."""
    at = defaultdict(lambda: (1e9, 0.0)); out = np.zeros(len(F.X)); val = [F.lv[F.first[i]:F.first[i + 1]] for i in range(len(ch))]
    for it in range(8):
        for i, c in enumerate(ch):
            v = val[i]; nz = np.nonzero(v)[0]; t = c["t"]; n = len(t); d = np.full(n, 1e9); s = np.zeros(n)
            if len(nz): k = np.abs(np.arange(n)[:, None] - nz[None]).argmin(1); d = np.abs(t - t[nz[k]]); s = np.sign(v[nz[k]])
            for q, u in ((c["a"], t), (c["b"], t[-1] - t)): e, g = at[q]; m = e + u < d; d = np.where(m, e + u, d); s = np.where(m, g, s)
            for q, k in ((c["a"], 0), (c["b"], -1)):
                if d[k] < at[q][0]: at[q] = (d[k], s[k])
            out[F.first[i]:F.first[i + 1]] = np.where(v == 0, s * .4 * (d < 900), v)
    return out
