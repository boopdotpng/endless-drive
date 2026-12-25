"""Traffic lanes: the shared street lanes turned to left-hand driving, plus the expressway, joined at the ramps."""
import inspect, math
from collections import defaultdict
from common import *
from express import unit, right
import city_lanes

SRC = "f, r = ids[m // 2:], ids[:m // 2][::-1]"; LEFT = "f, r = ids[:m // 2], ids[m // 2:][::-1]"
def left_hand():
    """city_lanes.build_lanes for a country that drives on the left. Fails loudly if the shared line ever changes."""
    s = inspect.getsource(city_lanes.build_lanes); assert s.count(SRC) == 1, "city_lanes.build_lanes changed: check the side of travel"
    g = dict(vars(city_lanes)); exec(s.replace(SRC, LEFT), g); return g["build_lanes"]

LW, V_MAIN, V_LINK = 3.25, 21.0, 13.5
def express(ch, nodes, F):
    L = []; into, out = defaultdict(list), defaultdict(list)
    def add(p, y, v, c): L.append(dict(p=np.asarray(p), y=np.asarray(y), w=LW, v=v, next=[], left=-1, right=-1, c=c)); return len(L) - 1
    def bridge(i, j):
        a, b = L[i], L[j]; p0, p3 = a["p"][-1], b["p"][0]; g = math.dist(p0, p3); d0, d1 = unit(a["p"][-1] - a["p"][-2]), unit(b["p"][1] - b["p"][0]); n = max(3, int(g / 4)); u = np.linspace(0, 1, n + 1)[:, None]; k = g * .4
        p = (1 - u) ** 3 * p0 + 3 * u * (1 - u) ** 2 * (p0 + d0 * k) + 3 * u * u * (1 - u) * (p3 - d1 * k) + u ** 3 * p3; q = add(p, a["y"][-1] + (b["y"][0] - a["y"][-1]) * u[:, 0], min(a["v"], b["v"]), -1); a["next"].append(q); L[q]["next"].append(j)
    for ci, c in enumerate(ch):
        if c["ghost"]: continue
        n = c["n"]; cut = [0] + (np.nonzero(np.diff(n))[0] + 1).tolist() + [len(n)]; r = right(c["T"]); prev = None; vmax = V_LINK if c["w"][0]["link"] else V_MAIN
        for z in range(len(cut) - 1):
            i0, i1 = cut[z] + (5 if z else 0), cut[z + 1] - (6 if z < len(cut) - 2 else 1); i1 = max(i1, i0 + 1); i1 = min(i1, len(n) - 1); i0 = min(i0, i1 - 1); m = int(n[cut[z]]); s = slice(i0, i1 + 1); k = np.abs(c["k"][s]); v = float(np.clip(math.sqrt(4.2 / max(np.percentile(k, 85), 1e-4)), 9, vmax)); g = [add(c["p"][s] + r[s] * (j + .5 - m / 2) * LW, c["y"][s], v, ci) for j in range(m)]
            for x, w in zip(g, g[1:]): L[x]["right"] = w; L[w]["left"] = x
            if prev:
                d = np.array([[math.dist(L[x]["p"][-1], L[w]["p"][0]) for w in g] for x in prev]); done = set()
                for x in range(len(prev)): done.add((x, int(d[x].argmin())))
                for w in range(len(g)): done.add((int(d[:, w].argmin()), w))
                for x, w in sorted(done): bridge(prev[x], g[w])
            else: out[c["a"]].append((ci, g))
            prev = g
        into[c["b"]].append((ci, prev))
    drop = 0
    for k, I in into.items():
        O = [w for _, g in out.get(k, []) for w in g]; I = [x for _, g in I for x in g]
        if not O: continue
        for w in O:                              # slide branch lanes onto the trunk lane they grow from
            d = [math.dist(L[x]["p"][-1], L[w]["p"][0]) for x in I]; x = int(np.argmin(d)); p = L[w]["p"]
            if d[x] < 1.4 and len(O) > len(I) or d[x] < 1.4 and len(I) == len(O): t = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(p, axis=0).T))]); L[w]["p"] = p + (L[I[x]]["p"][-1] - p[0]) * np.exp(-(t / 14) ** 2)[:, None]
        for x in I:
            d = [math.dist(L[x]["p"][-1], L[w]["p"][0]) for w in O]; w = int(np.argmin(d))
            if .02 < d[w] < 1.4: p = L[x]["p"]; t = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(p[::-1], axis=0).T))])[::-1]; L[x]["p"] = p + (L[O[w]]["p"][0] - p[-1]) * np.exp(-(t / 14) ** 2)[:, None]; d[w] = 0
            hit = [j for j, e in enumerate(d) if e < 1.4]
            if hit: L[x]["next"] += [O[j] for j in hit]
            else:
                q = min(12, len(L[x]["p"]) - 2); drop += 1
                if q > 1: L[x]["p"], L[x]["y"] = L[x]["p"][:-q], L[x]["y"][:-q]
                bridge(x, O[w])
        for w in O:
            if not any(w in L[x]["next"] for x in I): d = [math.dist(L[x]["p"][-1], L[w]["p"][0]) for x in I]; (min(d) < 2.4 and L[I[int(np.argmin(d))]]["next"].append(w))
    log("expressway lanes", len(L), "lane drops", drop); return L

def merge(base, L, ch, F, D):
    """Append expressway lanes to the shared arrays and join them to the street stubs at the ramps."""
    n0 = len(base["width"]); st = base["start"]; pts = base["points"]; nx = [list(base["next"][base["next_start"][i]:base["next_start"][i + 1]]) for i in range(n0)]; ends, starts = pts[st[1:] - 1], pts[st[:-1]]; d1 = pts[st[1:] - 1] - pts[st[1:] - 2]; d0 = pts[st[:-1] + 1] - pts[st[:-1]]; used = 0; lost = []
    first, last = {}, {}
    for i, l in enumerate(L):
        if l["c"] >= 0: first.setdefault(l["c"], []).append(i); last.setdefault(l["c"], []).append(i)
    for ci, c in enumerate(ch):
        if c["ghost"]: continue
        for e in (0, 1):
            j = c["street"][e]
            if j < 0: continue
            q = c["p"][0 if e == 0 else -1]; T = c["T"][0 if e == 0 else -1]; mine = [i for i in first.get(ci, []) if math.dist(L[i]["p"][0 if e == 0 else -1], q) < 5]; E, dd = (ends, d1) if e == 0 else (starts, d0); rel = E[:, [0, 2]] - q; near = np.nonzero((np.abs(rel @ T) < 12.0) & (np.abs(rel @ right(T)) < 4.5) & (np.abs(E[:, 1] - (c["y"][0 if e == 0 else -1])) < 1.9) & ((dd[:, 0] * T[0] + dd[:, 2] * T[1]) > 0))[0]
            if not mine or not len(near): lost.append(np.round(q).tolist()); continue
            used += 1; P = np.array([L[i]["p"][0 if e == 0 else -1] for i in mine]); M = np.hypot(P[:, None, 0] - E[near][None, :, 0], P[:, None, 1] - E[near][None, :, 2])
            for x, i in enumerate(mine):
                s = int(near[int(M[x].argmin())]); w = E[s][[0, 2]]; at = E[s][1]
                if M[x].min() > 1.0:     # the shared code stops short of dead ends: reach over to its lane
                    if e == 0: L[i]["p"] = np.concatenate([w[None], L[i]["p"][1:]]); L[i]["y"] = np.concatenate([[at], L[i]["y"][1:]])
                    else: L[i]["p"] = np.concatenate([L[i]["p"][:-1], w[None]]); L[i]["y"] = np.concatenate([L[i]["y"][:-1], [at]])
                (nx[s] if e == 0 else L[i]["next"]).append(n0 + i if e == 0 else -1 - s)
            for z, s in enumerate(near):
                i = mine[int(M[:, z].argmin())]
                if e == 0 and n0 + i not in nx[s]: nx[s].append(n0 + i)
    log("ramp joints", used, "failed", lost)
    cnt = np.array([len(l["p"]) for l in L]); P = np.concatenate([l["p"] for l in L]); y0 = np.concatenate([l["y"] for l in L]); y = F(P, y0, who=np.repeat([l["c"] for l in L], cnt)); A = np.stack([P[:, 0], y, P[:, 1]], 1); points = np.concatenate([pts, A]); start = np.concatenate([st, st[-1] + np.cumsum(cnt)])
    nx += [[(n0 + k if k >= 0 else -1 - k) for k in l["next"]] for l in L]; off = lambda k: np.array([l[k] + n0 if l[k] >= 0 else -1 for l in L]); owner = np.repeat(np.arange(len(start) - 1), np.diff(start)); key = np.floor(points[:, [0, 2]] / 128).astype(int); code = np.unique(np.stack([key[:, 0], key[:, 1], owner], 1), axis=0); ck, cs = np.unique(code[:, :2], axis=0, return_index=True)
    dead = [i for i in range(n0, len(nx)) if not nx[i]]; log("expressway lanes without an exit", len(dead), [np.round(points[start[i + 1] - 1]).tolist() for i in dead[:8]])
    cat = lambda k, v, t: np.concatenate([base[k], np.asarray(v)]).astype(t)
    return dict(start=start.astype("<i4"), points=points.astype("<f4"), width=cat("width", [l["w"] for l in L], "<f4"), speed=cat("speed", [l["v"] for l in L], "<f4"), left=cat("left", off("left"), "<i4"), right=cat("right", off("right"), "<i4"), next_start=np.concatenate([[0], np.cumsum([len(n) for n in nx])]).astype("<i4"), next=np.array([k for n in nx for k in n], "<i4"),
                chain=cat("chain", [0 if l["c"] >= 0 else -1 for l in L], "<i4"), cell_key=ck.astype("<i4"), cell_start=np.append(cs, len(code)).astype("<i4"), cell_lane=code[:, 2].astype("<i4"))
