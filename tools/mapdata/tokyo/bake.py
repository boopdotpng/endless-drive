"""Runs the shared city_mesh stage with Tokyo's own pieces hooked in. Everything here replaces or wraps a named shared function."""
import pickle, shutil
from collections import defaultdict
import shapely
from shapely import STRtree
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import unary_union
from common import *
import city_mesh as cm, city_props, city_lanes, city_bridges
from city_mesh import quads, ckey, triangulate, flat_parts, TILE
import xmesh, xlanes, rails, bridge
from xmesh import V, tri2

NEAR = {"facade", "signs", "paint", "neon_a", "neon_b", "neon_c", "neon_d", "tsign", "tlight", "tcable", "tprop"}

def clip(L, region, tree, invert=False, keep=None):
    """Cut a region out of soup entries [(key, P, N, UV, UV2, C)]; attributes are interpolated."""
    out = []
    for key, P, N, UV, UV2, Cc in L:
        g = shapely.polygons(np.concatenate([P[:, :, [0, 2]], P[:, :1, [0, 2]]], 1)); hit = np.unique(tree.query(g, predicate="intersects")[0]) if len(g) else []
        if not len(hit): out.append((key, P, N, UV, UV2, Cc)); continue
        area = shapely.area(g[hit]); m = np.ones(len(P), bool); m[hit] = False; flat = hit[area > 1e-4]; wall = hit[area <= 1e-4]
        if len(wall): w = P[wall].mean(1); inside = np.zeros(len(wall), bool); inside[tree.query(shapely.points(w[:, [0, 2]]), predicate="intersects")[0]] = True; m[wall[~inside]] = True
        if not len(flat): out.append(tuple(a[m] if a is not None else None for a in (key, P, N, UV, UV2, Cc))); continue
        a, b = tree.query(g[flat], predicate="intersects"); o = np.argsort(a, kind="stable"); a, b = a[o], b[o]; own, st = np.unique(a, return_index=True); cutters = np.array([unary_union(region[x]) if len(x) > 1 else region[x[0]] for x in np.split(b, st[1:])], object); d = shapely.difference(g[flat[own]], cutters); pp, po = flat_parts(d, .004); ix, T = triangulate(pp); src = flat[own[po[ix]]]
        keepers = [a[m] if a is not None else None for a in (key, P, N, UV, UV2, Cc)]
        if len(T):
            A = P[src][:, :, [0, 2]]; v0, v1 = A[:, 1] - A[:, 0], A[:, 2] - A[:, 0]; den = v0[:, 0] * v1[:, 1] - v1[:, 0] * v0[:, 1]; q = T - A[:, :1]; u = (q[..., 0] * v1[:, None, 1] - v1[:, None, 0] * q[..., 1]) / den[:, None]; v = (v0[:, None, 0] * q[..., 1] - q[..., 0] * v0[:, None, 1]) / den[:, None]; B = np.stack([1 - u - v, u, v], -1)
            mix = lambda a: None if a is None else np.einsum("nij,njk->nik", B, a[src]); Pn = mix(P); Pn[..., [0, 2]] = T; g2 = np.cross(Pn[:, 1] - Pn[:, 0], Pn[:, 2] - Pn[:, 0]); fl = (g2 * N[src][:, 0]).sum(1) > 0; o = np.where(fl[:, None], [0, 2, 1], [0, 1, 2]); r = np.arange(len(Pn))[:, None]
            new = [key[src]] + [None if a is None else mix(a)[r, o] for a in (P, N, UV, UV2, Cc)]; new[1] = Pn[r, o]; keepers = [None if a is None else np.concatenate([a, b]) for a, b in zip(keepers, new)]
        out.append(tuple(keepers))
    return out

def even(o_tiles):
    """Soup.tiles for entries that do not all carry the same attributes: the missing ones become zeros."""
    def tiles(s):
        for n, L in s.d.items():
            for i, w in ((3, 2), (4, 2), (5, 4)):
                if any(l[i] is not None for l in L): s.d[n] = L = [l if l[i] is not None else (*l[:i], np.zeros((len(l[0]), 3, w)), *l[i + 1:]) for l in L]
        return o_tiles(s)
    return tiles

def cells(g, size=48.0):
    """A big region as many small polygons with a tree."""
    if g.is_empty: p = np.array([box(9e5, 9e5, 9e5 + 1, 9e5 + 1)], object); return p, STRtree(p)
    parts, _ = flat_parts(np.array([g], object), 0); T = []
    for p in parts:
        x0, z0, x1, z1 = p.bounds; i, j = np.meshgrid(np.arange(x0 // size, x1 // size + 1), np.arange(z0 // size, z1 // size + 1)); b = shapely.box(i.ravel() * size, j.ravel() * size, i.ravel() * size + size, j.ravel() * size + size); q = shapely.intersection(p, b); T.append(flat_parts(q, 0)[0])
    p = np.concatenate(T); return p, STRtree(p)

def run(bc):
    X = pickle.load(open(CACHE + "/x.pkl", "rb")); ch, nodes = X["ch"], X["nodes"]; full = pickle.load(open(CACHE + "/bld_full.pkl", "rb")); D0 = pickle.load(open(CACHE + "/b.pkl", "rb")); LM = [m for m in landmarks() if m[0] not in ("fuji", "rainbow_bridge", "rainbow_loop", "hamarikyu")]; ids = set().union(*(m[4] for m in LM)); q = np.array([(m[1], m[2], m[3]) for m in LM]); cen = shapely.get_coordinates(shapely.centroid(np.array([b[0] for b in full], object))); near = (np.hypot(cen[:, None, 0] - q[None, :, 0], cen[:, None, 1] - q[None, :, 1]) < q[None, :, 2]).any(1) | np.array([b[4] in ids for b in full]); D0["solid_models"] = [p for p in shapely.get_parts(unary_union([b[0] for b, k in zip(full, near) if k])) if p.geom_type == "Polygon"]; full = [b for b, k in zip(full, near) if not k]; log("landmarks", len(LM), "replace footprints", int(near.sum())); D0["bld"] = [b[:3] for b in full if b[3] == 0]; raised = [b for b in full if b[3] > 0]
    rails.narrow(D0, ch, bc); pickle.dump(D0, open(CACHE + "/c.pkl", "wb")); G = {}; HF = bc.Height(D0["H"])
    street_lanes = xlanes.left_hand(); o_edges, o_roads, o_ground, o_cut, o_build, o_box = cm.emit_edges, cm.emit_roads, cm.emit_ground, cm.cut_buildings, cm.emit_buildings, cm.box_lod

    size = defaultdict(int)
    def emit_roads(D, chains, R, lift, HF, S, C):
        r = o_roads(D, chains, R, lift, HF, S, C); G["probe"] = not C.d.get("wall")
        if G["probe"]: return r                  # the shared code lays the streets twice: first only to see where lanes leave the asphalt
        G["R"] = R; R["low"] = STRtree(R["polys"][R["max_h"] < cm.SOLID + 1.5]); xmesh.prepare(ch, HF, full, None); F = xmesh.Field(ch, HF, lift, D); G["F"] = F; G["x"] = xmesh.build(ch, F, HF, S, C, R); G["rail"] = rails.build(X["rail"], HF, S, C, R, G["x"], D, bc)
        # Flat streets over water still need something to drive on, and an underside.
        P, N = S.d["road"][-1][1], S.d["road"][-1][2]; m = ~shapely.contains_xy(D["land_u"], P[..., 0].mean(1), P[..., 2].mean(1)); w = P[m]; C.add("xdeck", w, [0, 1., 0], key=ckey(w)); w = w - [0, .7, 0]; S.add("concrete", w, [0, -1., 0]); return r

    def emit_ground(D, R, own, polys, HF, S, C, B, tiles):
        # Everything but parks, the palace and the shrine woods is paved: tell the shared code there is a building everywhere else.
        import dress
        paved = D["bb"].buffer(600).difference(unary_union([Point(*proj(a, b)).buffer(q) for a, b, q in dress.QUIET])); r = o_ground(D, R, own, polys, HF, S, C, B + [(paved, 1.0, 0, 0.0)], tiles); g = G["x"]; keep = g["cut"].difference(g["deep"]); pc, tc = cells(g["cut"]); pk, tk = cells(keep); pd, td = cells(g["deep"])
        for n in ("sidewalk", "terrain"): S.d[n] = clip(S.d[n], pc, tc)
        C.d["deck"] = clip(C.d["deck"], pk, tk)
        # Streets bridge deep trenches: keep their surface there and give it a body.
        P, N = S.d["road"][0][1], S.d["road"][0][2]; q = shapely.polygons(np.concatenate([P[:, :, [0, 2]], P[:, :1, [0, 2]]], 1)); hit = np.unique(td.query(q, predicate="intersects")[0]); w = P[hit]; C.add("xdeck", w, [0, 1., 0], key=ckey(w)); u = w - [0, .8, 0]; S.add("concrete", u, [0, -1., 0]); st = unary_union(shapely.polygons(np.concatenate([w[:, :, [0, 2]], w[:, :1, [0, 2]]], 1))).buffer(.02); rim = st.intersection(g["deep"].buffer(.5)); L = []
        for p in shapely.get_parts(rim):
            if p.geom_type == "Polygon": e = np.array(shapely.segmentize(p.exterior, 6.0).coords); L.append(np.concatenate([e[:-1], e[1:]], 1))
        if L:
            e = np.concatenate(L); q = (e[:, :2] + e[:, 2:]) / 2; feet = np.array([c["p"][k] for c in ch for j, k in ((0, 0), (1, -1)) if c["street"][j] >= 0]); e = e[shapely.contains_xy(g["deep"], *q.T) & (np.hypot(q[:, None, 0] - feet[None, :, 0], q[:, None, 1] - feet[None, :, 1]).min(1) > 3.4)]; q = (e[:, :2] + e[:, 2:]) / 2; t, p = g["tree"].query(shapely.points(q), predicate="intersects"); ok = np.ones(len(e), bool); ok[t[np.abs(g["ym"][p] - HF(*q[t].T)) < 1.7]] = False; e = e[ok]; a, b = e[:, :2], e[:, 2:]; d = b - a; d /= np.maximum(np.hypot(*d.T), 1e-6)[:, None]; n = V(np.stack([-d[:, 1], d[:, 0]], 1), 0.); ya, yb = HF(*a.T), HF(*b.T); q = np.stack([V(a, ya - .8), V(b, yb - .8), V(b, yb + 1.0), V(a, ya + 1.0)], 1)
            for s in (1, -1): S.add("concrete", tri2(q), np.concatenate([n, n]) * s)
            C.add("xwall", tri2(q), np.concatenate([n, n]), key=ckey(tri2(q)))
        S.d["road"] = clip(S.d["road"], pk, tk); C.d["ground"] = clip(C.d["ground"], pc, tc); log("ground opened for trenches, m2", round(g["cut"].area), "bridged", round(g["deep"].area)); G["HF"] = HF; return r

    def cut_buildings(B, R, own, polys, HF):
        if not B: return [], 0
        out, thr = o_cut(B, R, own, polys, HF); out += [(b[0], b[1], b[2], b[3]) for b in raised]; g = G["x"]
        top = np.array([HF(b[0].centroid.x, b[0].centroid.y) + b[1] for b in out]); T = STRtree([b[0] for b in out]); m = ~g["cov"]; q = shapely.buffer(g["polys"][m], 1.1, quad_segs=1); ym = g["ym"][m]; a, k = T.query(q, predicate="intersects"); ok = top[k] > ym[a] - 2.2; a, k = a[ok], k[ok]
        rq, ry = G["rail"]["polys"], G["rail"]["y"]; ra, rk = T.query(rq, predicate="intersects"); ok = top[rk] > ry[ra] - 1.5; hits = defaultdict(list)
        for i, j in zip(k, a): hits[i].append(q[j])
        for i, j in zip(rk[ok], ra[ok]): hits[i].append(rq[j])
        new = []; n = 0
        for i, b in enumerate(out):
            if i not in hits: new.append(b); continue
            n += 1; p = b[0].difference(unary_union(hits[i])).buffer(-.4, join_style=2).buffer(.4, join_style=2)
            for s in shapely.get_parts(p):
                if s.geom_type == "Polygon" and s.area > max(20, .06 * b[0].area): new.append((s.simplify(.3), *b[1:]))
        log("buildings trimmed for the expressway and railways", n); G["B"] = new; return new, thr

    def box_lod(B, HF, min_h=0.0):
        if min_h > 0: B = [b for b in B if b[1] - b[3] > 13 and (b[0].area > 90 or b[1] > 24)]
        else: B = [b for b in B if b[0].area > 45 or b[1] > 12]
        return o_box(B, HF, min_h)

    def place(D, chains, J, R, own, polys, lift, HF, S, B, zones, tiles):
        import dress; return dress.place(D, chains, J, R, own, polys, lift, HF, S, B, G, ch, nodes, bc)

    def lanes(*a):
        G["street lanes"] = street_lanes(*a)
        if G["probe"]: return G["street lanes"]
        G["lanes"] = xlanes.merge(G["street lanes"], xlanes.express(ch, nodes, G["F"]), ch, G["F"], a[0]); return G["lanes"]

    def emit_edges(*a):
        """The shared parapets, minus the pieces that would stand across the foot of a ramp."""
        S, C = a[5], a[6]; n0 = len(S.d["concrete"]), len(C.d["wall"]); r = o_edges(*a[:-1], G["street lanes"]); g = G["x"]
        for d, n in ((S.d["concrete"], n0[0]), (C.d["wall"], n0[1])):
            for i in range(n, len(d)):
                P = d[i][1]; t, p = g["tree"].query(shapely.points(P[..., [0, 2]].mean(1)), predicate="intersects"); k = np.ones(len(P), bool); k[t[np.abs(P[t, :, 1].max(1) - g["ym"][p]) < 2.0]] = False; d[i] = tuple(None if v is None else v[k] for v in d[i])
        return r

    class Pack(cm.Pack):
        """Moves this folder's small things to the near tiles and opens the coarse land over trenches and tunnels."""
        def put(s, key, a):
            if key[0] == "g" and s.path.endswith("tiles"):
                t = key[1:]; d = {k: a.pop(k) for k in list(a) if k.split(".")[0] in NEAR}
                for k in [k for k in a if k[:3] == "mm_" and k[3:] not in ("lamp", "screen", "tree")]: d[k] = a.pop(k)
                if d: s.hold = getattr(s, "hold", {}); s.hold[t] = d
                if not a: return
            if key[0] == "d" and key[1:] in getattr(s, "hold", {}): a.update(s.hold.pop(key[1:]))
            if key == "far": a = far(G, D0, bc)
            for k, v in a.items(): size[key[0], k.split(".")[0]] += v.nbytes
            super().put(key, a)
        def close(s):
            for t in list(getattr(s, "hold", {})): super().put("d" + t, s.hold.pop(t))
            return super().close()

    class Kit(city_bridges.Kit):
        def __init__(s): super().__init__(); bridge.ribbons(s, ch, G)

    cm.emit_edges, cm.emit_roads, cm.emit_ground, cm.cut_buildings, cm.box_lod, cm.Pack = emit_edges, emit_roads, emit_ground, cut_buildings, box_lod, Pack
    cm.far_town = lambda *a: ([], []); city_props.place = place; city_lanes.build_lanes = lanes; city_bridges.Kit = Kit
    cm.style_of = lambda yr, h, r: (.82 + .18 * r) if (h > 58 or (yr >= 1990 and h > 30)) else (.42 + .3 * r) if h > 16 else (.12 + .45 * r)
    cm.TINTS = np.array([[.66, .64, .60], [.72, .69, .62], [.55, .54, .53], [.60, .52, .44], [.47, .40, .35], [.74, .73, .71], [.50, .52, .52]]); cm.GLASS = np.array([[.30, .38, .46], [.26, .32, .38], [.42, .44, .46], [.52, .52, .50], [.20, .26, .30]])
    cm.Soup.tiles = even(cm.Soup.tiles)
    import signs; signs.atlas(OUT + "/signs.dat", ch, nodes)
    cm.run(bc)
    log("raw MB", sorted(((*k, round(v / 1e6)) for k, v in size.items() if v > 4e6), key=lambda t: -t[2])); water(D0, bc); rails.trains(X["rail"], OUT); extra(ch, G, bc)
    for f in ("tiles.bin", "lanes.bin", "water.bin"): log(f, "MB %.1f" % (os.path.getsize(OUT + "/" + f) / 1e6))

def far(G, D, bc):
    """Coarse land below the detailed tiles, with holes over everything that runs below ground."""
    below = G["x"]["below"]; HF = bc.Height(D["H"]); bb = box(*D["bb"].bounds).buffer(900); land = unary_union(list(D["land"]) + [bb.difference(D["bb"]).difference(box(1700, 0, 9000, 9000))]); g = land.difference(below); L = []
    x0, z0, x1, z1 = g.bounds; i, j = np.meshgrid(np.arange(x0 // 256, x1 // 256 + 1), np.arange(z0 // 256, z1 // 256 + 1)); q = shapely.intersection(g, shapely.box(i.ravel() * 256, j.ravel() * 256, i.ravel() * 256 + 256, j.ravel() * 256 + 256)); p, _ = flat_parts(q, 2); _, T = triangulate(p); f = T.reshape(-1, 2); P = np.stack([f[:, 0], np.maximum(HF(f[:, 0], f[:, 1]) - 2.6, .4), f[:, 1]], 1).reshape(-1, 3, 3); s = cm.Soup(); s.add("terrain", P, [0, 1., 0], key=[0, 0]); a = {}; cm.surf(a, "terrain", s.tiles()[(0, 0)]["terrain"], np.zeros(3)); return a

def water(D, bc):
    P = []
    for g, y in D["water"]:
        p, _ = flat_parts(np.array([g.buffer(.6)], object), 1)
        for q in p:
            x0, z0, x1, z1 = q.bounds; s = 200.0; i, j = np.meshgrid(np.arange(x0 // s, x1 // s + 1), np.arange(z0 // s, z1 // s + 1)); r, _ = flat_parts(shapely.intersection(q, shapely.box(i.ravel() * s, j.ravel() * s, i.ravel() * s + s, j.ravel() * s + s)), .1); _, T = triangulate(r); P.append(np.stack([T[..., 0], np.full(T.shape[:2], y), T[..., 1]], -1))
    s = 1500.0; x0, z0, x1, z1 = D["bb"].bounds                                # open bay past the south-east of the map
    for a, b in [(i, j) for i in range(0, 8) for j in range(0, 8)]:
        r = box(x0 + 6500 + a * s, z0 + 5000 + b * s, x0 + 6500 + a * s + s, z0 + 5000 + b * s + s).difference(D["bb"])
        for q in shapely.get_parts(r):
            if q.geom_type == "Polygon" and q.area > 1: _, T = triangulate(np.array([q], object)); P.append(np.stack([T[..., 0], np.zeros(T.shape[:2]), T[..., 1]], -1))
    S = cm.Soup(); S.add("water", np.concatenate(P), [0, 1., 0], key=[0, 0]); W = cm.Pack.__mro__[1](OUT + "/water"); a = {}; cm.surf(a, "water", S.tiles()[(0, 0)]["water"], np.zeros(3)); W.put("water", a); W.close()

def extra(ch, G, bc):
    """Tunnel lamps for the near lights, by 256 m tile."""
    L = defaultdict(list)
    for x, y, z in G["x"]["lamps"]: L["%d,%d" % (x // TILE, z // TILE)] += [round(float(x), 1), round(float(y), 1), round(float(z), 1)]
    json.dump(dict(first_x_lane=len(G["street lanes"]["width"]), tunnel_lamps=L), open(OUT + "/extra.json", "w"), separators=(",", ":"))
