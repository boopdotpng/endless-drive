"""Bakes Las Vegas and its desert approach through the shared build_city.py.
Usage: tools/.venv/bin/python tools/mapdata/vegas/build.py [net] [heights] [geo] ...
Order for a clean build: prepare.py, build.py net heights, sites.py, build.py geo, horizon.py, dress.py. Stages are those of build_city.py.
Local changes to the pipeline: high ground (y is metres above DATUM), one height grid from the city to Jean, loops at the
map edge, desert instead of lawns, asphalt lots round shops and resorts, low kerbs out of town, and lamps only where
there are some."""
import math, os, pickle, re, sys
from collections import defaultdict
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [HERE, os.path.join(HERE, "..")]
os.environ["CITY"] = "vegas"
import numpy as np
import shapely
from shapely import STRtree
import build_city as bc
import common as co
from common import log
bc.RAW = co.CACHE + "/raw"
TOWN = 14000.0                                   # map z south of which the desert is dark

def build_heights(land):
    C = 32.0; k = int(C / bc.STEP); x0, z0, w, d = co.GRID
    xs = x0 + C * np.arange((bc.GNX - 1) // k + 1); zs = z0 + C * np.arange((bc.GNZ - 1) // k + 1)
    h = bc.gauss(co.Dem(12, x0, z0, x0 + w, z0 + d)(*np.meshgrid(xs, zs)), 1.4)
    return bc.gauss(bc.upsample(h, k), 2.5)
bc.build_heights = build_heights

def turnarounds():
    """Loops at the map edge joining each freeway's way out to its way in, so the through routes stay drivable."""
    f = bc.CACHE + "/a.pkl"; D = pickle.load(open(f, "rb")); W = D["ways"]; k = lambda p: (round(p[0], 7), round(p[1], 7)); P = lambda p: np.array(bc.proj(*p))
    outs, ins = defaultdict(int), defaultdict(int)
    for w in W:
        for a, b in zip(w["pts"], w["pts"][1:]):
            outs[k(a)] += 1; ins[k(b)] += 1
            if not w["one"]: outs[k(b)] += 1; ins[k(a)] += 1
    rim = lambda p: not co.in_city(*P(p), -260) and (P(p)[1] < 5000 or P(p)[1] > 37600)
    hwy = [w for w in W if w["one"] and w["cls"] in (0, 1, 2, 5)]; ends = [w for w in hwy if not outs[k(w["pts"][-1])] and rim(w["pts"][-1])]; starts = [w for w in hwy if not ins[k(w["pts"][0])] and rim(w["pts"][0])]
    pair = sorted((math.dist(P(a["pts"][-1]), P(b["pts"][0])), i, j) for i, a in enumerate(ends) for j, b in enumerate(starts)); ue, us, n = set(), set(), 0
    for d, i, j in pair:
        if d > 420 or (i in ue and j in us): continue
        ue.add(i); us.add(j); a, b = ends[i], starts[j]; p, q = P(a["pts"][-1]), P(b["pts"][0]); u = p - P(a["pts"][-2]); v = P(b["pts"][1]) - q; u /= max(np.hypot(*u), 1e-6); v /= max(np.hypot(*v), 1e-6)
        if u @ v > -.2: continue                # opposite carriageways only
        r = max(170 if a["cls"] == 0 else 60, d * 1.4); u, v = u * r, v * r; t = np.linspace(0, 1, 28)[:, None]; c = (2*t**3 - 3*t**2 + 1) * p + (t**3 - 2*t**2 + t) * u + (3*t**2 - 2*t**3) * q + (t**3 - t**2) * v
        pts = [co.unproj(x, z) for x, z in c]; pts[0], pts[-1] = a["pts"][-1], b["pts"][0]
        W.append({**a, "id": -1 - n, "pts": pts, "cls": 5, "fw": 1, "bw": 0, "br": False, "order": 0, "name": "", "nm": ""}); n += 1
    pickle.dump(D, open(f, "wb")); log("turnarounds", n)

# ---------------------------------------------------------------- geo
def suppressed():
    """Building ids that src/landmarks/vegas models by hand."""
    d = os.path.join(HERE, "..", "..", "..", "src", "landmarks", "vegas")
    if not os.path.exists(d + "/vegas_landmarks.gd"): return set()
    return {int(n) for m in re.findall(r'"osm": \[([\d, ]*)\]', open(d + "/vg_sites.gd").read()) for n in m.split(",") if n.strip()}

def look(b):
    """A year that gives the facade shader the right sort of wall. For styling only."""
    if b["h"] > 45: return 1995 if b["seed"] < .6 or b["year"] > 1995 else 1974
    if b["kind"] in ("office", "commercial") and b["h"] > 9: return 1978
    return 1935

def patch():
    import city_mesh as cm, city_props
    solids = pickle.load(open(co.CACHE + "/solids.pkl", "rb")); ids = suppressed(); every = solids
    P = pickle.load(open(co.CACHE + "/sites.pkl", "rb")); gone = set(P["remove"]); trim = P["trim"]      # room made by sites.py
    solids = [{**b, "g": trim.get(i, b["g"])} for i, b in enumerate(every) if int(b["id"]) not in ids and i not in gone]; every = [b for b in every if int(b["id"]) in ids]
    log("hand-made models replace", len(every), "footprints; roadside lots replace", len(gone))
    pickle.dump(solids, open(co.CACHE + "/standing.pkl", "wb")); pickle.dump([b["g"] for b in every if b["y0"] < 3 and b["kind"] != "roof"], open(co.CACHE + "/replaced.pkl", "wb"))
    cm.TINTS = np.array([[.86, .78, .66], [.80, .70, .58], [.74, .62, .50], [.90, .86, .78], [.70, .56, .46], [.82, .68, .60], [.66, .62, .58]])     # stucco
    cm.GLASS = np.array([[.46, .36, .22], [.40, .28, .20], [.30, .36, .42], [.52, .44, .30], [.26, .28, .32]])                                     # bronze, gold and grey glass
    city_props.SIGN_WORDS = ["LUCKY STAR", "HOTEL ORBIT", "SLOTS", "CASINO", "PAWN 24 HRS", "WEDDINGS", "STEAK & EGGS", "LIQUOR", "KENO", "BINGO", "LOOSE SLOTS", "COCKTAILS", "POKER", "BUFFET", "TATTOO", "OPEN",
                             "VACANCY", "GOLD DUST", "ACES HIGH", "SHOWGIRLS", "JACKPOT", "DESERT ROSE", "BAIL BONDS", "SOUVENIRS", "LOANS", "ELVIRA'S", "DINER", "CHECKS CASHED", "RED DICE", "MOTEL", "BLACKJACK", "21 CLUB"]
    calls = []; cut = cm.cut_buildings
    def cut_buildings(B, R, own, polys, HF):
        if calls: return cut(B, R, own, polys, HF)
        calls.append(1); out, n = cut([(b["g"], b["h"], look(b)) for b in solids if b["y0"] < 3 and b["kind"] != "roof"], R, own, polys, HF)
        out = [(p, h, y, u if u or h < 60 else -1.5) for p, h, y, u in out]          # mapped shapes keep their outline
        return out + [(b["g"], b["h"], look(b), b["y0"]) for b in solids if b["y0"] >= 3 or b["kind"] == "roof"], n
    cm.cut_buildings = cut_buildings; cm.far_town = lambda *a: ([], [])
    drape, ground = cm.drape, cm.emit_ground; state = dict(todo=None, town=True)
    shops = STRtree([b["g"] for b in solids if b["kind"] not in ("house", "roof") and (b["g"].area > 260 or b["kind"] in ("motel", "chapel", "fuel", "shop", "retail"))])
    def flat(g):
        """Polygons only: overlay results can carry stray lines that later overlays choke on."""
        return g if g.geom_type in ("Polygon", "MultiPolygon") else shapely.MultiPolygon([q for p in shapely.get_parts(g) for q in shapely.get_parts(p) if q.geom_type == "Polygon" and q.area > .01])
    both = lambda a, b: flat(shapely.intersection(flat(a), flat(b), grid_size=.005)); less = lambda a, b: flat(shapely.difference(flat(a), flat(b), grid_size=.005))
    def lay(polys, HF, dy, grid):
        if grid == 256.0: return drape(np.array([shapely.box(0, 0, 8, 8)], object), lambda x, z: x * 0 - 60.0, 0, grid)     # the horizon mesh does this job
        if grid != 32.0: return drape(polys, HF, dy, grid)
        parts = dict(sidewalk=[], lot=[], terrain=[])
        if not state["town"]: parts["terrain"] = list(polys)
        else:
            roads = state["roads"]
            for p in polys:
                a = shapely.union_all(roads.geometries[roads.query(p.buffer(4), predicate="intersects")]); walk = both(p, a.buffer(3.2, quad_segs=2)); rest = less(p, walk)
                s = shapely.union_all(shops.geometries[shops.query(p.buffer(34), predicate="intersects")]); lot = both(rest, s.buffer(34, quad_segs=2)); parts["sidewalk"].append(walk); parts["lot"].append(lot); parts["terrain"].append(less(rest, lot))
        out = []; state["todo"] = []; ox = []
        for name, L in parts.items():
            L = cm.flat_parts(np.array(L, object), .3)[0] if L else np.zeros(0, object)
            if len(L) == 0: continue
            o, P, c = drape(L, HF, dy, grid); state["todo"].append((name, P)); out.append(P); ox.append(o)
        P = np.concatenate(out) if out else np.zeros((0, 3, 3)); return (np.concatenate(ox) if ox else np.zeros(0, int)), P, polys
    class Sorter:
        """Passes triangles on to the real soup, with draped ground under the name of its own surface."""
        def __init__(s, S): s.S = S
        def add(s, name, P, N, *a, **k):
            if name in ("sidewalk", "terrain") and state["todo"] and not a and not k and len(P) == sum(len(t[1]) for t in state["todo"]):
                for nm, T in state["todo"]: s.S.add(nm, T, N)
                state["todo"] = None; return
            s.S.add(name, P, N, *a, **k)
    def close_deck(D, R, own, polys, HF, S, C, x, z, r=34.0, gap=9.0):
        """Fills the hole between ramps that cross high up without a common junction."""
        c = shapely.Point(x, z); i = [k for k in STRtree(polys).query(c.buffer(r + 20), predicate="intersects") if R["min_h"][own[k]] > 3]; U = shapely.union_all(polys[i]).buffer(.03)
        G = flat(U.buffer(gap).buffer(-gap).difference(U).intersection(c.buffer(r))); d = np.hypot(D["X"][:, 0] - x, D["X"][:, 1] - z); k = (d < r + 10) & (D["h"] > 3); A = np.column_stack([D["X"][k], np.ones(k.sum())]); f = np.linalg.lstsq(A, D["y"][k], rcond=None)[0]
        P = cm.flat_parts(np.array([G], object), .2)[0]
        if len(P) == 0: return
        T = cm.triangulate(P)[1]; q = T.reshape(-1, 2); V = np.stack([q[:, 0], np.column_stack([q, np.ones(len(q))]) @ f - .01, q[:, 1]], 1).reshape(-1, 3, 3); up = np.array([0, 1., 0])
        S.add("road", V, up, V[..., [0, 2]] * .5, [8., 1.], [1, 1, 0, 1.]); C.add("deck", V, up, key=cm.ckey(V)); log("deck gap closed at", x, z, "m2", round(G.area), "fit error %.2f" % np.abs(A @ f - D["y"][k]).max())
    def emit_ground(D, R, own, polys, HF, S, C, B, tiles):
        close_deck(D, R, own, polys, HF, S, C, -794, 16960)
        state["roads"] = STRtree(polys[R["max_h"][own] < .02]); near = [t for t in tiles if t[1] * cm.TILE < 5200]; far = [t for t in tiles if t[1] * cm.TILE >= 5200]; kerb = cm.CURB; keep = ([], [])
        for town, T in ((True, near), (False, far)):
            state["town"] = town; cm.CURB = kerb if town else .03; ground(D, R, own, polys, HF, Sorter(S), C, B, T); keep[0].append(D["side_polys"]); keep[1].append(D["green_polys"]); log("ground", "town" if town else "desert", len(T), "tiles")
        cm.CURB = kerb; D["side_polys"], D["green_polys"] = np.concatenate(keep[0]), np.zeros(0, object); return len(near), len(far)
    cm.drape, cm.emit_ground = lay, emit_ground
    chains = cm.build_chains
    def build_chains(D):
        """The freeway runs 40 km without a junction: cut such chains, so lanes stay short enough to search and shift."""
        C, arms = chains(D); out = []
        for c in C:
            m = max(1, round(c["L"] / 450)) if c["L"] > 650 else 1; k = np.unique(np.searchsorted(c["t"], np.linspace(0, c["L"], m + 1)[1:-1])); k = [0, *[int(i) for i in k if 2 < i < len(c["s"]) - 3], len(c["s"]) - 1]
            for a, b in zip(k, k[1:]):
                t = c["t"][a:b + 1] - c["t"][a]; e = c["e"][a:b]; out.append({**c, "s": c["s"][a:b + 1], "e": e, "t": t, "L": t[-1], "hw": c["hw"][a:b + 1], "n": c["n"][a:b], "br": any(D["ways"][w]["br"] for w, _ in e)})
        log("long chains cut", len(C), "->", len(out)); return out, arms
    cm.build_chains = build_chains
    place = city_props.place
    def dressed(D, chains, J, R, own, polys, lift, HF, S, B, zones, tiles):
        pr, n = place(D, chains, J, R, own, polys, lift, HF, S, B, zones, tiles)
        ramps = STRtree(shapely.points(np.concatenate([D["X"][w["s"]] for w in D["ways"] if w["cls"] == 5]))); drop = 0
        for (tx, tz), kinds in pr.d.items():
            kinds.pop("tree", None); kinds.pop("tank", None); L = kinds.get("lamp")
            if not L or (tz + 1) * cm.TILE < TOWN: continue
            p = shapely.points([[r[3] + tx * cm.TILE, r[11] + tz * cm.TILE] for r in L]); ok = np.zeros(len(L), bool); ok[ramps.query(p, predicate="dwithin", distance=22)[0]] = True
            ok &= np.array([r[13] < .55 for r in L]); kinds["lamp"] = [r for r, k in zip(L, ok) if k]; drop += int((~ok).sum())
            if not kinds["lamp"]: kinds.pop("lamp")
        n["lamps left out in the desert"] = drop; return pr, n
    city_props.place = dressed

if __name__ == "__main__":
    os.makedirs(bc.CACHE, exist_ok=True)
    for s in sys.argv[1:] or ["net", "heights", "geo"]:
        if s == "geo": patch()
        getattr(bc, "stage_" + s)()
        if s == "net": turnarounds()
        bc.log("done", s)
