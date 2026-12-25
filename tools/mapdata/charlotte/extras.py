"""Bakes Charlotte's own geometry: towers, venues, light rail, street oaks and the far canopy.
Usage: tools/.venv/bin/python tools/mapdata/charlotte/extras.py   (after build.py heights)
Writes data/charlotte/extras.bin/.json (Pack format of city_mesh.py) and extras_meta.json, read by src/worlds/charlotte/extras.gd."""
import json
from kit import *
from shapely.ops import linemerge
from heights import UPTOWN
import towers, venues

def rail(k):
    """The light rail line: at grade in the south, on a viaduct through the centre where it bridges streets."""
    T = [e for e in common.load("buildings") if e.get("tags", {}).get("railway") == "light_rail" and "Blue Line" in e["tags"].get("name", "")]; out = []
    lines = sorted(shapely.get_parts(linemerge([LineString(common.line(e)) for e in T])), key=lambda l: -l.length)[:2]; br = unary_union([LineString(common.line(e)).buffer(2) for e in T if "bridge" in e["tags"]]); samples = STRtree(shapely.points(D["X"]))
    for l in lines:
        l = max(shapely.get_parts(l.intersection(box(-3000, -3000, 3000, 3000))), key=lambda q: q.length); s = np.arange(0, l.length, 6.0); P = shapely.get_coordinates(l.interpolate(s)); P = P[::-1] if P[0, 0] > P[-1, 0] else P
        y = NAT(P[:, 0], P[:, 1]) + .12; need = np.full(len(s), -99.0); on = shapely.contains_xy(br, P[:, 0], P[:, 1])
        for i, j in zip(*samples.query(shapely.points(P), predicate="dwithin", distance=9.0)):
            if on[i]: need[i] = max(need[i], D["y"][j] + 6.2)
        for i in np.nonzero(need > -90)[0]: y = np.maximum(y, need[i] - np.maximum(np.abs(np.arange(len(s)) - i) * 6.0 - 18, 0) * .045)
        y = np.maximum(np.convolve(np.pad(y, 6, mode="edge"), np.ones(13) / 13, "valid"), need); G = HF(P[:, 0], P[:, 1]); y = np.maximum(y, G + .30)
        # Level crossings: rails flush with the street.
        near = samples.query_nearest(shapely.points(P), return_distance=True, all_matches=False); j = near[0][1]; flush = (near[1] < np.array([w["hw"] for w in WAYS])[D["sway"][j]] + 1.5) & (np.abs(D["y"][j] - y) < 1.2); y = np.where(flush, D["y"][j] - .06, y); up = y - G
        d = unit(np.gradient(P, axis=0)); r = np.stack([-d[:, 1], d[:, 0]], 1); at = lambda o, dy: v3(P + r * o, y + dy); rr = v3(r, 0)
        def ribbon(surf, a, b, n, col, sel=slice(None)):
            q = np.stack([a[:-1], a[1:], b[1:], b[:-1]], 1); nn = np.broadcast_to(n, a.shape)[:-1]; sel = sel if isinstance(sel, slice) else sel[:-1]; q, nn = q[sel], nn[sel]
            if len(q): S.add(surf, split(q), np.concatenate([nn, nn]), np.zeros((2 * len(q), 3, 2)), None, col, key=(k, 0))
        ribbon("solid", at(-1.9, 0), at(1.9, 0), UP, (.46, .44, .42, .95)); ribbon("solid", at(-1.9, -1.1), at(1.9, -1.1), -UP, (.3, .3, .32, .9), up > 3.2); ribbon("solid", at(-.02, 5.55), at(.02, 5.55), UP, (.1, .1, .1, .5))
        for o in (-.72, .72): ribbon("solid", at(o - .05, .10), at(o + .05, .10), UP, (.66, .68, .72, .25))
        for o in (-1.9, 1.9): ribbon("solid", at(o, np.where(up < 3.2, -up - .5, -1.1)), at(o, .35), rr * np.sign(o), (.52, .51, .50, .85), up > .6)
        for i in range(0, len(s), 6):                      # catenary masts and viaduct piers
            p = P[i] + r[i] * 2.35; steel = (.28, .29, .31, .5); block(k, p, r[i], .1, .1, G[i] if up[i] < 3 else y[i] - 1, y[i] + 6.3, col=steel); beam(k, (p[0], y[i] + 6, p[1]), (P[i][0], y[i] + 5.7, P[i][1]), .07, col=steel)
        for i in np.nonzero(up > 3.2)[0][::5]:
            if all(LINES[q].distance(Point(*P[i])) > RHW[q] + 1.2 for q in RT.query(Point(*P[i]), predicate="dwithin", distance=14)): block(k, P[i], r[i], .75, .75, G[i] - .4, y[i] - 1.0, col=(.52, .51, .50, .85), collide=True)
        out.append(v3(P, y + .12).round(3).tolist()); print("rail", round(l.length), "m, on viaduct", int((up > 3).sum() * 6), "m, steepest %.3f" % (np.abs(np.diff(y)) / 6).max())
    META["rail"] = out

def oaks():
    """Willow oaks that arch over the streets: rows of x, y, z, scale, tint, phase."""
    rng = np.random.default_rng(3); out = []
    for w, l in zip(WAYS, LINES):
        if w["cls"] in (0, 5, 6) or w["br"]: continue
        inner = UPTOWN.contains(l.interpolate(.5, normalized=True)); dense = w["cls"] == 4 and not inner; gap = 13.0 if dense else 30.0 if inner else 24.0
        for side in (-1, 1):
            t = rng.uniform(5, 12)
            while t < l.length - 5:
                p, q = shapely.get_coordinates(l.interpolate([t, t + .5])); d = unit(q - p); t += gap * rng.uniform(.7, 1.35)
                if rng.uniform() < (.86 if dense else .6): out.append((*(p + np.array([-d[1], d[0]]) * side * (w["hw"] + 1.7 + rng.uniform(0, 1.6))), (.85 if dense else .55) + rng.uniform(0, .45)))
    P = np.array(out); pt = shapely.points(P[:, :2]); bad = np.zeros(len(P), bool); bad[STRtree([b["g"] for b in SOL]).query(pt, predicate="dwithin", distance=1.2)[0]] = True
    bad[STRtree([LineString(np.array(q)[:, [0, 2]]) for q in META["rail"]]).query(pt, predicate="dwithin", distance=4)[0]] = True
    a, b = RT.query(pt, predicate="dwithin", distance=14); bad[a[shapely.distance(pt[a], RT.geometries[b]) < RHW[b] + 1.25]] = True; P = P[~bad]; drop = np.zeros(len(P), bool)
    for i, j in zip(*STRtree(shapely.points(P[:, :2])).query(shapely.points(P[:, :2]), predicate="dwithin", distance=5.5)):
        if i < j and not drop[i]: drop[j] = True
    P = P[~drop]; print("oaks", len(P)); return np.column_stack([P[:, 0], HF(P[:, 0], P[:, 1]) + .1, P[:, 1], P[:, 2], rng.uniform(size=len(P)), rng.uniform(size=len(P))]).astype("<f4")

def homes():
    """Footprints and streets for the house kit: rows of x, z, ground, slope, height, year, kind, id, first point, points."""
    rows, pts = [], []
    for b in SOL:
        if not b["home"] or b["mine"] or b["g"].geom_type != "Polygon": continue
        c = np.array(shapely.geometry.polygon.orient(b["g"].simplify(.25), 1).exterior.coords)[:-1]
        if len(c) < 3: continue
        h = HF(c[:, 0], c[:, 1]); m = c.mean(0); kind = 2 if b["kind"] in ("garage", "shed") or b["g"].area <= 45 else 1 if b["kind"] == "terrace" else 0
        rows.append((*m, h.max() + .14, h.max() - h.min(), b["h"], common.look(b), kind, b["id"] % 1000003, len(pts), len(c))); pts += c.tolist()
    st, way = [], []
    for w, l in zip(WAYS, LINES):
        if w["cls"] in (0, 5) or w["br"]: continue
        c = np.array(l.simplify(.4).coords); way.append((len(st), len(c), w["hw"], w["id"] % 1000003)); st += c.tolist()
    g = D["H"][::1, ::1].astype("<f4"); print("homes", len(rows), "streets", len(way))
    return {"homes.v": np.array(rows, "<f4"), "poly.v": np.array(pts, "<f4"), "way.v": np.array(way, "<f4"), "street.v": np.array(st, "<f4"), "ground.v": g}

def canopy(k):
    """Rolling tree cover past the edge of the extract, out to the haze."""
    e = 3056.0; rng = np.random.default_rng(1); s = np.linspace(-1, 1, 64, endpoint=False); o = 0 * s + 1; q = np.concatenate([np.stack(p, 1) for p in ((s, -o), (o, s), (-s, o), (-o, -s))]); q = np.vstack([q, q[:1]]); rows = []
    for i, d in enumerate([0, 24, 70, *(160 * 1.32 ** np.arange(12))]):
        p = q * (e + d); c = np.clip(p, -e, e); y = HF(c[:, 0], c[:, 1])
        if i: y = y * max(1 - d / 6000, .5) + 38 * min(d / 6000, .5) + 14 + rng.uniform(-3, 5, len(p)) * (1 + d / 900)
        y[-1] = y[0]; rows.append(v3(p, y))
    for A, B in zip(rows, rows[1:]): c = np.array([[.25, .33, .20, .95]]) * rng.uniform(.8, 1.15, (len(A) - 1, 1)); c[:, 3] = .95; loft(k, A, B, "solid", c)

def main():
    roots, names, k = {}, {}, 0
    for b in SOL:
        if b["mine"] and b["root"] not in common.VENUES and b["id"] not in common.VENUE_PARTS: roots.setdefault(b["root"], []).append(b)
    for root, bs in roots.items():
        g, h = towers.tower(k, root, bs); c = unary_union([b["g"] for b in bs]).centroid; names[k] = dict(id=root, x=round(c.x, 1), y=round(g, 1), z=round(c.y, 1), h=h); k += 1
    for fn in (venues.stadium, venues.arena, venues.ballpark, venues.deck): names[k] = dict(id=fn.__name__, y=fn(k)); k += 1
    for fn in (rail, canopy): fn(k); names[k] = dict(id=fn.__name__); k += 1
    # Heights of the named places, so a start on the freeway is not mistaken for the street below it.
    META["place_y"] = {}
    for nm, (lon, lat, _) in bc.CITY.PLACES.items():
        x, z = bc.proj(lon, lat); fw = nm in ("belk_freeway", "brookshire", "i77", "independence"); ok = np.array([(w["cls"] == 0) == fw for w in WAYS])[D["sway"]]; d = np.hypot(D["X"][:, 0] - x, D["X"][:, 1] - z); i = np.where(ok, d, 1e9).argmin(); META["place_y"][nm] = [float(v) for v in (D["X"][i, 0], D["y"][i], D["X"][i, 1])]
    pack = cm.Pack(bc.OUT + "/extras"); tris = 0; hits = 0
    for (kk, _), surfs in sorted(S.tiles().items()):
        A = {}; org = np.array([names[kk].get("x", 0), 0, names[kk].get("z", 0)], float)
        for nm, arr in surfs.items(): cm.surf(A, nm, arr, org); tris += len(arr[0])
        if kk in COL:
            T = np.concatenate([t for t, _ in COL[kk]]); N = np.concatenate([n for _, n in COL[kk]]); f = (np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]) * N).sum(1) > 0; T[f] = T[f][:, [0, 2, 1]]; A["col.v"] = (T - org).astype("<f4"); hits += len(T)
        pack.put(str(kk), A)
    pack.put("oaks", {"rows.v": oaks()}); pack.put("homes", homes()); META["ground"] = [bc.GX0, bc.GZ0, bc.STEP, bc.GNX]; size = pack.close(); json.dump(dict(objects={str(a): b for a, b in names.items()}, **META), open(bc.OUT + "/extras_meta.json", "w"), separators=(",", ":"))
    print("objects", k, "triangles", tris, "collision", hits, "bytes", size)

if __name__ == "__main__": main()
