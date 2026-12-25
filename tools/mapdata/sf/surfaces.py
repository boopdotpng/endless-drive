"""Geometry stage for San Francisco: roads, tunnels, paint and lanes for the whole map, then ground, houses and street life
tile by tile in parallel (tiles.py). Writes data/sf/{tiles,lanes}.{bin,json}, height.*, meta.json in the formats real_city.gd reads."""
import json, math, os, pickle
from collections import defaultdict
from multiprocessing import get_context
import numpy as np
import shapely
from shapely import STRtree
from shapely.geometry import LineString, Point, Polygon, box
import build_city as bc, city_mesh as cm, city_lanes, city_bridges
import common as co, roads, tiles
from build import Height
from common import log
OUT = co.OUT; COVER = 6.4                    # a tunnel needs this much ground above its roadway; less than that is an open cut

def tunnels(D, chains, prof, HF, S, C):
    """Tubes with a curved ceiling line, open cuts with walls, and a portal where one becomes the other."""
    lamps = []; n = 0
    for c, (t, v) in zip(chains, prof):
        s = np.array(c["s"]); tun = D["deck"][s] < 0
        if not tun.any(): continue
        tt = np.arange(0, c["L"] + 2.9, 3.0).clip(0, c["L"]); on = np.interp(tt, c["t"], tun.astype(float)) > .4; P, hw = cm.at(c, D["X"], tt, c["hw"]); y = np.interp(tt, t, v); d = cm.at(c, D["X"], tt + 1) - cm.at(c, D["X"], tt - 1); d /= np.maximum(np.hypot(*d.T), 1e-6)[:, None]; r = np.stack([-d[:, 1], d[:, 0]], 1); g = HF(P[:, 0], P[:, 1]); deep = g - y > COVER; W = hw + .35
        V = lambda k, l, yy: np.array([P[k, 0] + r[k, 0] * l * W[k], yy, P[k, 1] + r[k, 1] * l * W[k]])
        for k in range(len(tt) - 1):
            if not (on[k] and on[k + 1]) or tt[k + 1] - tt[k] < .05: continue
            n += 1; dp = deep[k] and deep[k + 1]
            top = [y[j] + 4.3 if dp else max(float(HF(*(P[j] + r[j] * W[j] * 1.02))), float(HF(*(P[j] - r[j] * W[j] * 1.02))), y[j]) + .95 for j in (k, k + 1)]
            for sd in (-1, 1):
                q = np.array([[V(k, sd, y[k] - .3), V(k + 1, sd, y[k + 1] - .3), V(k + 1, sd, top[1]), V(k, sd, top[0])]]); nn = np.array([-r[k, 0] * sd, 0, -r[k, 1] * sd]); S.add("tile" if dp else "concrete", cm.quads(q), nn, [[[tt[k], 0], [tt[k + 1], 0], [tt[k + 1], 4]], [[tt[k], 0], [tt[k + 1], 4], [tt[k], 4]]]); C.add("wall", cm.quads(q), nn, key=cm.ckey(cm.quads(q)))
                if not dp: q2 = q.copy(); q2[..., [0, 2]] += [r[k, 0] * sd * .4, r[k, 1] * sd * .4]; S.add("concrete", cm.quads(q2), -nn); S.add("concrete", cm.quads(np.array([[q[0, 3], q[0, 2], q2[0, 2], q2[0, 3]]])), [0, 1., 0])
                else: q = np.array([[V(k, sd, top[0]), V(k + 1, sd, top[1]), V(k + 1, sd * .55, y[k + 1] + 5.7), V(k, sd * .55, y[k] + 5.7)]]); S.add("tile", cm.quads(q), [-r[k, 0] * sd * .7, -.7, -r[k, 1] * sd * .7], np.zeros((2, 3, 2)))
            if dp:
                q = np.array([[V(k, -.55, y[k] + 5.7), V(k + 1, -.55, y[k + 1] + 5.7), V(k + 1, .55, y[k + 1] + 5.7), V(k, .55, y[k] + 5.7)]]); S.add("tile", cm.quads(q), [0, -1., 0], np.zeros((2, 3, 2)))
                for sd in (-.5, .5): q = np.array([[V(k, sd - .03, y[k] + 5.62), V(k + 1, sd - .03, y[k + 1] + 5.62), V(k + 1, sd + .03, y[k + 1] + 5.62), V(k, sd + .03, y[k] + 5.62)]]); S.add("tube", cm.quads(q), [0, -1., 0])
                if k % 6 == 0: lamps.append((P[k, 0], y[k] + 5.0, P[k, 1]))
            # Portal: a wall over the mouth, on either side of a covered stretch.
            for j, a, face in ((k, dp and not (k > 0 and on[k - 1] and deep[k - 1]), -1), (k + 1, dp and not (k + 2 < len(tt) and on[k + 2] and deep[min(k + 2, len(tt) - 1)]), 1)):
                if a: q = np.array([[V(j, -1.25, y[j] + 4.7), V(j, 1.25, y[j] + 4.7), V(j, 1.25, max(g[j], y[j] + 6) + 1.1), V(j, -1.25, max(g[j], y[j] + 6) + 1.1)]]); q[..., 0] += d[j, 0] * face * .3; q[..., 2] += d[j, 1] * face * .3; S.add("concrete", cm.quads(q), [d[j, 0] * face, 0, d[j, 1] * face])
    log("tunnel pieces", n, "lamps", len(lamps)); return lamps

def paint(D, chains, J, surf, S):
    """Crosswalks and stop lines on the level shelves."""
    X, out, ref = D["X"], [], []
    for n, A in J.items():
        st = [a for a in A if chains[a["c"]]["cls"] not in (0, 5)]
        if len(st) < 3 or abs(D["h"][n]) > .5: continue
        big = any(chains[a["c"]]["cls"] <= 3 for a in st)
        for a in st:
            c, t = chains[a["c"]], a["t"]; hw = a["hw"]; L = c["L"]
            if t < 4.5 or hw < 3.6 or L < 14: continue
            v = -a["d"]; r = np.array([-v[1], v[0]]); cp = cm.at(c, X, t - 2.1 if a["e"] == 0 else L - t + 2.1); q = lambda p, hl, w: [p - v * hl - r * w, p - v * hl + r * w, p + v * hl + r * w, p + v * hl - r * w]
            if big: m = int((2 * hw - 1.0) / 1.15); out += [q(cp + r * (k - (m - 1) / 2) * 1.15, 1.35, .29) for k in range(m)]; ref += [D["y"][n]] * m
            if not c["one"] or a["e"] == 1: s = cm.at(c, X, t + .6 if a["e"] == 0 else L - t - .6); w = hw - .5 if c["one"] else hw / 2 - .25; out.append(q(s - r * (0 if c["one"] else hw / 2), .2, w)); ref.append(D["y"][n])
    P = np.array(out); f = P.reshape(-1, 2); y = surf(f, np.repeat(ref, 4)) + .016; S.add("paint", cm.quads(np.stack([f[:, 0], y, f[:, 1]], 1).reshape(-1, 4, 3)), [0, 1., 0]); log("painted bars", len(P))

def tracks(D, surf, HF, S):
    """Cable car rails with their slot, streetcar rails, and the lines themselves for whatever runs on them."""
    lines = []; road = STRtree(shapely.linestrings(np.stack([surf.A, surf.B], 1)))
    for e in co.load("land"):
        t = e.get("tags", {}); k = t.get("railway")
        if e["type"] != "way" or k not in ("tram", "light_rail") or t.get("tunnel") or (t.get("layer") or "").startswith("-") or t.get("service") in ("yard", "siding"): continue
        P = np.array(co.line(e)); cable = "able" in t.get("name", "") + t.get("ref", "") + t.get("operator", "") + t.get("network", "") or t.get("cable_car") == "yes" or t.get("gauge") == "1067"
        if len(P) < 2: continue
        q = np.array(shapely.segmentize(LineString(P), 1.6).coords); g = HF(q[:, 0], q[:, 1]); y = surf(q, g); near = np.zeros(len(q), bool); near[road.query(shapely.points(q), predicate="dwithin", distance=9.0)[0]] = True; y = np.where(near, y, g + .1); V = np.stack([q[:, 0], y, q[:, 1]], 1); k2 = roads.thin(V, .02, .004); V = V[k2]; lines.append(dict(id=e["id"], cable=bool(cable), name=t.get("name", ""), p=V, one=t.get("oneway", ""), wire=t.get("electrified") == "contact_line" or not cable))
        if len(V) < 2: continue
        d = np.gradient(V[:, [0, 2]], axis=0); d /= np.maximum(np.hypot(*d.T), 1e-9)[:, None]; r = np.stack([-d[:, 1], d[:, 0]], 1); g2 = .535 if cable else .72
        for o, w in ((-g2, .045), (g2, .045)) + (((0.0, .03),) if cable else ()):
            a = V + np.stack([r[:, 0] * (o - w), 0 * o + .012 + 0 * r[:, 0], r[:, 1] * (o - w)], 1); b = V + np.stack([r[:, 0] * (o + w), .012 + 0 * r[:, 0], r[:, 1] * (o + w)], 1); Q = np.stack([a[:-1], a[1:], b[1:], b[:-1]], 1); S.add("rail" if o else "slot", cm.quads(Q), [0, 1., 0])
        if cable:                              # the pavers between and beside the rails
            a = V + np.stack([r[:, 0] * -1.0, .006 + 0 * r[:, 0], r[:, 1] * -1.0], 1); b = V + np.stack([r[:, 0], .006 + 0 * r[:, 0], r[:, 1]], 1); s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(V[:, [0, 2]], axis=0).T))]); Q = np.stack([a[:-1], a[1:], b[1:], b[:-1]], 1); U = np.stack([np.stack([0 * s[1:] - 1, s[:-1]], 1), np.stack([0 * s[1:] - 1, s[1:]], 1), np.stack([0 * s[1:] + 1, s[1:]], 1), np.stack([0 * s[1:] + 1, s[:-1]], 1)], 1); S.add("setts", cm.quads(Q), [0, 1., 0], np.concatenate([U[:, [0, 1, 2]], U[:, [0, 2, 3]]]))
    log("track pieces", len(lines), "cable", sum(l["cable"] for l in lines), "km %.1f" % (sum(LineString(l["p"][:, [0, 2]]).length for l in lines) / 1000)); return lines

def solid_roads(D, R, polys, own, surf, HF, C):
    """Collision for every carriageway, grown by a few centimetres so no wheel finds a slit between two pieces."""
    C.d.pop("deck", None); n = len(R["polys"]); nj = R["nj"]; A = np.zeros((n, 2)); V = np.zeros((n, 2)); Ln = np.ones(n)
    for k, q in enumerate(R["Q"]): d = q[4][1] - q[4][0]; l = max(np.hypot(*d), 1e-6); A[nj + k] = q[4][0]; V[nj + k] = d / l; Ln[nj + k] = l
    g, o = cm.flat_parts(shapely.buffer(polys, .05, join_style="mitre", mitre_limit=2, quad_segs=1), .01); ix, T = cm.triangulate(g); f = T.reshape(-1, 2); w = np.repeat(own[o[ix]], 3); Hr = R["Hr"]; ref = Hr[w, 0] + (Hr[w, 1] - Hr[w, 0]) * np.clip(((f - A[w]) * V[w]).sum(1) / Ln[w], 0, 1)
    P = np.stack([f[:, 0], surf(f, HF(f[:, 0], f[:, 1]) + ref), f[:, 1]], 1).reshape(-1, 3, 3); C.add("deck", P, [0, 1., 0], key=cm.ckey(P))

def run():
    CITY = bc.CITY; D = pickle.load(open(bc.CACHE + "/c.pkl", "rb")); HF = Height(D["H"]); S, C = cm.Soup(), cm.Soup(); D["land_u"] = shapely.union_all(D["land"]); D["core"] = box(-1e5, -1e5, 1e5, 1e5); D["shw"] = np.array([w["hw"] for w in D["ways"]])[D["sway"]]
    chains, J, ends, prof = D["chains"], D["J"], D["ends"], D["prof"]; surf = roads.Surface(D, chains, prof); lift = roads.Lift(surf, HF); log("profile pieces", len(surf.ya))
    dead = roads.dead_ends(chains, ends); log("streets that go nowhere: %d chains, %.1f km" % (len(dead), sum(chains[i]["L"] for i in dead) / 1000))
    lanes_of = lambda C: city_lanes.build_lanes(D, chains, J, ends, lift, HF, bc.SPEED, np.concatenate([l[1] for l in C.d["deck"]]))
    keepf = co.CACHE + "/serial.pkl"; fresh = "SF_TILES" not in os.environ      # SF_TILES=1: reuse the roads of the last run, redo the tiles
    if not fresh: S, C, R, polys, own, lanes, frames, lamps, rails = pickle.load(open(keepf, "rb"))
    else: S, C, R, polys, own, lanes, frames, lamps, rails = serial(D, HF, S, C, surf, lift, dead, lanes_of); pickle.dump((S, C, R, polys, own, lanes, frames, lamps, rails), open(keepf, "wb"))
    finish(D, HF, S, C, R, polys, own, lanes, frames, lamps, rails, surf, dead)

def serial(D, HF, S, C, surf, lift, dead, lanes_of):
    CITY = bc.CITY; chains, J, ends, prof = D["chains"], D["J"], D["ends"], D["prof"]
    R = roads.road_pieces(D, chains, J, ends, surf.cuts); probe = cm.Soup(); pp, oo = cm.emit_roads(D, chains, R, lift, HF, cm.Soup(), probe); solid_roads(D, R, pp, oo, surf, HF, probe); extra = cm.uncovered(lanes_of(probe), R, HF); extra = [e for e in extra if e[0].area < 60]; log("lane patches", len(extra))
    R = roads.road_pieces(D, chains, J, ends, surf.cuts, extra); polys, own = cm.emit_roads(D, chains, R, lift, HF, S, C); solid_roads(D, R, polys, own, surf, HF, C); log("road pieces", len(polys))
    full = lanes_of(C); lanes = roads.prune(full, dead); log("lanes", len(full["width"]), "after pruning", len(lanes["width"]), "points", len(lanes["points"]))
    frames, keep = {}, []
    for k, b in CITY.STRUCTURES.items():
        sel = np.array([bc.is_bridge(w, b["bridge"]) and w["cls"] < 5 for w in D["ways"]])[D["sway"]]; mid = np.array(bc.proj(*b["mid"])); ids = np.nonzero(sel & (np.hypot(*(D["X"] - mid).T) < b["reach"] * 2.2) & (D["deck"] > 0))[0]
        if len(ids) < 6: log("  !! structure without deck", k); continue
        F = city_bridges.Deck(D, ids, mid, b["reach"]); frames[k] = F; a, c = b["clear"]; q = F.p([a, c, c, a], [-F.w - 3, -F.w - 3, F.w + 3, F.w + 3], 0); keep.append(Polygon(q[:, [0, 2]])); log("  %-12s width %.1f, deck at mid %.1f" % (k, 2 * F.w, F.y(0)))
    cm.emit_edges(D, chains, R, lift, HF, S, C, full); log("pillars", cm.emit_pillars(D, chains, R, HF, S, C, shapely.union_all(keep) if keep else None)); lamps = tunnels(D, chains, prof, HF, S, C); paint(D, chains, J, surf, S); rails = tracks(D, surf, HF, S); R = {k: v for k, v in R.items() if k != "tree"}
    return S, C, R, polys, own, lanes, frames, lamps, rails

def finish(D, HF, S, C, R, polys, own, lanes, frames, lamps, rails, surf, dead):
    CITY = bc.CITY; chains, J = D["chains"], D["J"]
    # --- tiles
    P = cm.Pack(OUT + "/tiles"); cells = defaultdict(list)
    for name, L in C.d.items():
        key = np.concatenate([l[0] for l in L]); tri = np.concatenate([l[1] for l in L]); code = key[:, 0] * 100000 + key[:, 1]; o = np.argsort(code, kind="stable"); cut = np.nonzero(np.diff(code[o]))[0] + 1
        for g in np.split(o, cut): cells[tuple(key[g[0]].tolist())].append(tri[g])
    stats = tiles.build(D, R, polys, own, chains, J, surf, HF, S.tiles(), cells, rails, dead, P)
    K = city_bridges.Kit(); external = set(os.environ.get("SF_EXTERNAL", "").split(","))
    for k, F in frames.items():
        if k not in external: city_bridges.KIND[CITY.STRUCTURES[k]["type"]](K, F, CITY.STRUCTURES[k])
    KS = cm.Soup()
    for mat, L in K.d.items(): Pk = np.concatenate([a for a, _ in L]); KS.add(mat, Pk, np.concatenate([b for _, b in L]), key=np.floor(Pk.mean(1)[:, [0, 2]] / 1024))
    for t, s in KS.tiles().items():
        a = {}
        for nm, v in s.items(): cm.surf(a, nm, v, np.array([t[0] * 1024., 0, t[1] * 1024.]))
        P.put("k%d,%d" % t, a)
    size = P.close(); st = 8; json.dump(dict(x=bc.GX0, z=bc.GZ0, step=4 * st, nx=(bc.GNX - 1) // st + 1, nz=(bc.GNZ - 1) // st + 1), open(OUT + "/height.json", "w")); D["H"][::st, ::st].astype("<f4").tofile(OUT + "/height.bin")
    LP = cm.Pack(OUT + "/lanes"); LP.put("lanes", lanes); LP.close(); owner = np.repeat(np.arange(len(lanes["width"])), np.diff(lanes["start"])); br = {}
    for k, b in CITY.BRIDGES.items():
        x, z = bc.proj(b[1], b[2]); ok = np.array([c >= 0 and chains[c]["br"] and any(bc.is_bridge(D["ways"][w], k) for w, _ in chains[c]["e"]) for c in lanes["chain"]]); d = np.hypot(lanes["points"][:, 0] - x, lanes["points"][:, 2] - z); d = np.where(ok[owner], d, 1e9); br[k] = int(owner[d.argmin()]) if d.min() < 1200 else -1
    decks = {k: dict(c=F.c.round(2).tolist(), u=F.u.round(6).tolist(), t=np.round(F.tt, 1).tolist(), y=np.round(F.yy, 2).tolist(), half=round(F.w, 2)) for k, F in frames.items()}
    pl = {}
    for k, v in CITY.PLACES.items(): x, z = bc.proj(*v[:2]); pl[k] = [round(x, 1), round(z, 1), v[2]]
    pickle.dump(rails, open(co.CACHE + "/rails.pkl", "wb"))
    export_rails(rails, OUT + "/rails.json")
    json.dump(dict(origin=[bc.LON0, bc.LAT0], places=pl, spawn=CITY.SPAWN, home=np.round(bc.proj(*CITY.HOME), 1).tolist(), bridges=br, decks=decks, tunnel_lamps=np.round(lamps, 1).tolist(), attribution=CITY.ATTRIBUTION, tile=256, cell=128, steepest=[[round(float(q[0]), 3), q[1], q[2], q[3]] for q in D["steep"]]), open(OUT + "/meta.json", "w"), indent=1)
    log("tiles.bin MB %.1f" % (size / 1e6), "lanes MB %.1f" % (os.path.getsize(OUT + "/lanes.bin") / 1e6), stats)

def export_rails(rails, path):
    """Stitch nearby rail segments of the same kind into long drivable polylines for animated cable cars and streetcars."""
    out = []
    for is_cable in (True, False):
        segs = [r["p"] for r in rails if bool(r["cable"]) == is_cable and len(r["p"]) >= 2]
        # Keep streetcars in the central/waterfront core (Market, Embarcadero, Church, Castro)
        if not is_cable:
            segs = [p for p in segs if -2200 < p[:, 0].mean() < 4200 and -4500 < p[:, 2].mean() < 1500]
        used = [False] * len(segs)
        chains = []
        for i in range(len(segs)):
            if used[i]: continue
            used[i] = True
            cur = segs[i].copy()
            for side in (1, 0):
                while True:
                    end = cur[-1] if side == 1 else cur[0]
                    best_j, best_rev, best_d = -1, False, 4.5
                    for j in range(len(segs)):
                        if used[j]: continue
                        p = segs[j]
                        d0 = float(np.linalg.norm(p[0] - end))
                        d1 = float(np.linalg.norm(p[-1] - end))
                        if d0 < best_d: best_j, best_rev, best_d = j, (side == 0), d0
                        if d1 < best_d: best_j, best_rev, best_d = j, (side == 1), d1
                    if best_j < 0: break
                    used[best_j] = True
                    nxt = segs[best_j][::-1] if best_rev else segs[best_j]
                    cur = np.concatenate([cur, nxt[1:]]) if side == 1 else np.concatenate([nxt[:-1], cur])
            L = float(np.hypot(*np.diff(cur[:, [0, 2]], axis=0).T).sum())
            if L >= (220.0 if is_cable else 450.0):
                chains.append((L, cur))
        chains.sort(key=lambda x: -x[0])
        for L, cur in chains[:(8 if is_cable else 10)]:
            out.append(dict(cable=is_cable, length=round(L, 1), pts=np.round(cur, 2).tolist()))
    json.dump(out, open(path, "w"), separators=(",", ":"))
    log("exported rails.json:", len(out), "lines, cable:", sum(1 for r in out if r["cable"]))
