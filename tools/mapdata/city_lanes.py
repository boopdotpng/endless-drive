"""Traffic lanes for build_city.py: centrelines, neighbours and links through intersections."""
import math
from collections import defaultdict
import numpy as np
import shapely
from city_mesh import at

def build_lanes(D, chains, J, ends, lift, HF, speeds, deck):
    X, h, ways = D["X"], D["h"], D["ways"]
    lanes = []                                # dict(p (n,2), ref (n,), w, v, next, left, right, chain)
    groups_in, groups_out = defaultdict(list), defaultdict(list)   # node -> [(chain, lane ids left to right)]
    def add(p, ref, w, v, ci): lanes.append(dict(p=p, ref=ref, w=w, v=v, next=[], left=-1, right=-1, c=ci)); return len(lanes) - 1
    def match(src, dst):
        """Link lane ends to lane starts by position; every lane on both sides gets a partner."""
        a = np.array([lanes[i]["p"][-1] for i in src]); b = np.array([lanes[i]["p"][0] for i in dst]); d = np.hypot(*(a[:, None] - b[None]).transpose(2, 0, 1))
        for i, s in enumerate(src): link(s, dst[int(d[i].argmin())])
        for j, t in enumerate(dst): link(src[int(d[:, j].argmin())], t)
    def link(s, t, speed=None):
        if any(lanes[n]["next"] == [t] or n == t for n in lanes[s]["next"]): return
        a, b = lanes[s], lanes[t]; p0, p3 = a["p"][-1], b["p"][0]; g = math.dist(p0, p3)
        if g < .6: a["next"].append(t); return
        d0 = p0 - a["p"][-2]; d0 /= max(np.hypot(*d0), 1e-6); d1 = b["p"][1] - p3; d1 /= max(np.hypot(*d1), 1e-6)
        cosv = float(d0 @ d1); k = g * (.36 if cosv > .5 else .52 if cosv > -.5 else .9); n = max(3, int(g / 2.2) + 1); u = np.linspace(0, 1, n + 1)[:, None]
        p = (1 - u) ** 3 * p0 + 3 * u * (1 - u) ** 2 * (p0 + d0 * k) + 3 * u * u * (1 - u) * (p3 - d1 * k) + u ** 3 * p3
        v = min(a["v"], b["v"]) if cosv > .9 else 6.5 if cosv > -.5 else 3.5
        c = add(p, a["ref"][-1] + (b["ref"][0] - a["ref"][-1]) * u[:, 0], min(a["w"], b["w"]), v, -1); a["next"].append(c); lanes[c]["next"].append(t)
    for ci, c in enumerate(chains):
        t0, t1 = c["trim"][0], c["L"] - c["trim"][1]
        # Sections of constant lane count; slivers take their neighbour's count.
        n = list(c["n"]); T = c["t"]; sec = []
        for k in range(len(n)):
            a, b = max(T[k], t0), min(T[k + 1], t1)
            if b <= a: continue
            if sec and sec[-1][2] == n[k]: sec[-1][1] = b; sec[-1][3] = min(sec[-1][3], speeds[ways[c["e"][k][0]]["cls"]])
            else: sec.append([a, b, n[k], speeds[ways[c["e"][k][0]]["cls"]]])
        i = 0
        while len(sec) > 1 and i < len(sec):
            if sec[i][1] - sec[i][0] < 18:
                j = i - 1 if i else 1
                sec[j] = [min(sec[i][0], sec[j][0]), max(sec[i][1], sec[j][1]), sec[j][2], sec[j][3]]; sec.pop(i); i = 0
            else: i += 1
        if not sec: sec = [[t0, max(t1, t0 + .5), n[0], 9.0]]
        gap = [2.0 if c["trim"][0] > 3 and t1 - t0 > 12 else 0, 2.0 if c["trim"][1] > 3 and t1 - t0 > 12 else 0]
        # Room for smooth lane changes where the lane count changes, and where ramps join without an intersection.
        for q in sec[1:]: q[0] += min(16.0, .4 * (q[1] - q[0]))
        if c["s"][0] not in J and len(ends[c["s"][0]]) > 1: gap[0] = min(9.0, .3 * (sec[0][1] - sec[0][0]))
        if c["s"][-1] not in J and len(ends[c["s"][-1]]) > 1: gap[1] = min(9.0, .3 * (sec[-1][1] - sec[-1][0]))
        if len(ends[c["s"][0]]) == 1: gap[0] = min(8.0, .4 * (sec[0][1] - sec[0][0]))
        if len(ends[c["s"][-1]]) == 1: gap[1] = min(8.0, .4 * (sec[-1][1] - sec[-1][0]))
        sec[0][0] += gap[0]; sec[-1][1] -= gap[1]; prev = None
        for a, b, m, v in sec:
            q = np.unique(np.concatenate([[a, b], T[(T > a + 1.2) & (T < b - 1.2)]])); P, hw = at(c, X, q, c["hw"]); ref = np.interp(q, T, h[c["s"]])
            d = at(c, X, q + 1.2) - at(c, X, q - 1.2); d /= np.maximum(np.hypot(d[:, 0], d[:, 1]), 1e-6)[:, None]; R = np.stack([-d[:, 1], d[:, 0]], 1); lw = np.minimum(3.75, 2 * hw / m)
            ids = [add(P + R * ((i + .5 - m / 2) * lw)[:, None], ref, float(lw.mean()), v, ci) for i in range(m)]
            if c["one"]: f, r = ids, []
            else:
                f, r = ids[m // 2:], ids[:m // 2][::-1]
                for i in r: lanes[i]["p"] = lanes[i]["p"][::-1]; lanes[i]["ref"] = ref[::-1]
            for g in (f, r):
                for x, y in zip(g, g[1:]): lanes[x]["right"] = y; lanes[y]["left"] = x
            if prev: match(prev[0], f); (r and match(r, prev[1]))
            else:
                groups_out[c["s"][0]].append((ci, f)); r and groups_in[c["s"][0]].append((ci, r))
            prev = (f, r)
        groups_in[c["s"][-1]].append((ci, prev[0])); prev[1] and groups_out[c["s"][-1]].append((ci, prev[1]))
    def dirs(g, end):
        p = lanes[g[len(g) // 2]]["p"]; d = p[-1] - p[-2] if end else p[1] - p[0]; return d / max(np.hypot(*d), 1e-6)
    for n, G in groups_in.items():
        O = groups_out.get(n, []); st_in, st_out = defaultdict(list), []
        for ci, g in G:
            d = dirs(g, True); opts = [(c2, o) for c2, o in O if c2 != ci or (chains[ci]["s"][0] == chains[ci]["s"][-1] and g[0] != o[0])]
            if not opts: opts = [(c2, o) for c2, o in O if c2 == ci]
            done = False
            for c2, o in opts:
                e = dirs(o, False); cr = float(d[0] * e[1] - d[1] * e[0]); co = float(d @ e)     # cr > 0 turns right (z points south)
                if co > .72: st_in[n].append((g, o))
                elif len(opts) > 1 and co < -.85 and n in J: continue          # no U-turn over a median
                elif cr > 0: link(g[-1], o[-1]); done = True
                else: link(g[0], o[0]); done = True
        S = st_in.get(n, [])
        if n in J:
            for g, o in S:
                for i, s in enumerate(g): link(s, o[min(int((i + .5) * len(o) / len(g)), len(o) - 1)])
        elif S:                               # merges and forks: match all lanes by position
            src = sorted({i for g, _ in S for i in g}); dst = sorted({i for _, o in S for i in o}); match(src, dst)
    # Anything left without an exit takes the nearest outgoing lane at its node.
    for n, G in groups_in.items():
        for ci, g in G:
            for i in g:
                if not lanes[i]["next"]:
                    if any(lanes[k]["next"] for k in g): continue        # turn lanes: neighbours carry on
                    O = [x for _, o in groups_out.get(n, []) for x in o]
                    if O: link(i, min(O, key=lambda x: math.dist(lanes[x]["p"][0], lanes[i]["p"][-1])))
    # A lane that still ends (drop lane) joins its neighbour's successor.
    for l in lanes:
        if not l["next"]:
            for s in ("left", "right"):
                k = l[s]
                if k >= 0 and lanes[k]["next"]: l["next"] = [lanes[k]["next"][0]]; break
    P = np.concatenate([l["p"] for l in lanes]); ref = np.concatenate([l["ref"] for l in lanes]); y = HF(P[:, 0], P[:, 1]) + lift(P, ref)
    # Take the exact driving surface where the lane runs on a deck.
    tree = shapely.STRtree(shapely.polygons(deck[:, [0, 1, 2, 0]][..., [0, 2]])); a, b = tree.query(shapely.points(P), predicate="intersects"); T = deck[b]
    e1, e2, q = T[:, 1] - T[:, 0], T[:, 2] - T[:, 0], P[a] - T[:, 0][:, [0, 2]]; det = e1[:, 0] * e2[:, 2] - e2[:, 0] * e1[:, 2]; det = np.where(np.abs(det) < 1e-9, 1e-9, det)
    u = (q[:, 0] * e2[:, 2] - e2[:, 0] * q[:, 1]) / det; v = (e1[:, 0] * q[:, 1] - q[:, 0] * e1[:, 2]) / det; yy = T[:, 0, 1] + u * e1[:, 1] + v * e2[:, 1]; err = np.abs(yy - y[a])
    o = np.lexsort((err, a)); a, yy, err = a[o], yy[o], err[o]; first = np.unique(a, return_index=True)[1]; k = first[err[first] < 1.6]; y[a[k]] = yy[k]
    cnt = np.array([len(l["p"]) for l in lanes]); st = np.concatenate([[0], np.cumsum(cnt)])
    nx = [n for l in lanes for n in l["next"]]; ns = np.concatenate([[0], np.cumsum([len(l["next"]) for l in lanes])])
    pts = np.stack([P[:, 0], y, P[:, 1]], 1); owner = np.repeat(np.arange(len(lanes)), cnt)
    key = np.stack([np.floor(P[:, 0] / 128), np.floor(P[:, 1] / 128)], 1).astype(int); code = np.unique(np.stack([key[:, 0], key[:, 1], owner], 1), axis=0)
    ck, cs = np.unique(code[:, :2], axis=0, return_index=True)
    return dict(start=st.astype("<i4"), points=pts.astype("<f4"), width=np.array([l["w"] for l in lanes], "<f4"), speed=np.array([l["v"] for l in lanes], "<f4"),
                left=np.array([l["left"] for l in lanes], "<i4"), right=np.array([l["right"] for l in lanes], "<i4"), next_start=ns.astype("<i4"), next=np.array(nx, "<i4"),
                chain=np.array([l["c"] for l in lanes], "<i4"), cell_key=ck.astype("<i4"), cell_start=np.append(cs, len(code)).astype("<i4"), cell_lane=code[:, 2].astype("<i4"))
