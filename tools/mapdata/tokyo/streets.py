"""Street network: cut the ends of expressway ramps off as ordinary streets, keep one connected graph, solve street levels."""
import pickle
from collections import defaultdict
import shapely
from shapely import STRtree
from shapely.geometry import LineString, Point
from shapely.ops import unary_union
from common import *

def key(p): return (round(p[0], 7), round(p[1], 7))
def unproj(x, z): return (LON0 + x / KX, LAT0 - z / KZ)

def left_out(w):
    """Junctions that cannot be given clean levels from this data: the deep Central Circular tunnel with its Ohashi spiral at the
    western edge, the ramps at Shinjuku that touch it, and the Nishi-Kanda ramps under the railway."""
    x = np.mean([proj(*p)[0] for p in w["pts"]]); return "C2" in w["ref"].split(";") or "中央環状線" in w["name"] or "西神田" in w["name"] or (w["link"] and x < -4350)

def hand_over(street, xway, piece=24.0):
    """The last metres of every ramp become a street, so ramp and street share one junction."""
    on = {key(p) for w in street for p in w["pts"]}; out = []; new = []; n = 0; short = 0
    deg = defaultdict(int)
    for w in xway: deg[key(w["pts"][0])] += 1; deg[key(w["pts"][-1])] += 1
    for w in xway:
        for end in (0, -1):
            if key(w["pts"][end]) not in on: continue
            P = w["pts"] if end == 0 else w["pts"][::-1]; q = [proj(*p) for p in P]; L = LineString(q).length; d = min(piece, L * .3 if L > 30 else L)
            if L < 30: short += 1
            acc, k = 0.0, 1
            while k < len(q) - 1 and acc + math.dist(q[k - 1], q[k]) < d - 1.0: acc += math.dist(q[k - 1], q[k]); k += 1
            l = math.dist(q[k - 1], q[k]); f = min((d - acc) / max(l, .01), 1.0)
            if L < 30: head, rest = P, None
            else: c = tuple(np.array(P[k - 1]) + (np.array(P[k]) - P[k - 1]) * f); head, rest = P[:k] + [c], [c] + P[k:]
            lanes = min(w["lanes"] or 1, 2); s = head if end == 0 else head[::-1]; n += 1
            new.append(dict(id=w["id"] * 10 + (1 if end else 0), pts=s, cls=5, fw=lanes, bw=0, one=True, br=False, order=0, name="", nm="|", hw="ramp", core=True, tun=False, lay=0, en="", ramp=True))
            if rest is None: w["pts"] = None; break
            w["pts"] = rest if end == 0 else rest[::-1]
        if w["pts"]: out.append(w)
    log("ramp ends handed to the streets", n, "whole short ones", short); return street + new, out

def solve(bc):
    D = pickle.load(open(CACHE + "/a.pkl", "rb")); drop = set(json.load(open(HERE + "/drop.json"))) if os.path.exists(HERE + "/drop.json") else set(); D["xway"] = [w for w in D["xway"] if w["id"] not in drop and not left_out(w)]
    if os.path.exists(HERE + "/hills.json"):     # low hills the elevation data misses: a tunnel needs ground above it
        q = np.array(json.load(open(HERE + "/hills.json"))); XX, ZZ = np.meshgrid(bc.GX0 + bc.STEP * np.arange(bc.GNX), bc.GZ0 + bc.STEP * np.arange(bc.GNZ)); up = np.zeros_like(D["H"])
        dn = np.zeros_like(up)
        for x, z, h in q: i = (np.abs(XX[0] - x) < 180); j = (np.abs(ZZ[:, 0] - z) < 180); w = np.ix_(j, i); v = abs(h) * np.exp(-((XX[w] - x) ** 2 + (ZZ[w] - z) ** 2) / (2 * 48.0 ** 2)); t = up if h > 0 else dn; t[w] = np.maximum(t[w], v)
        up = up - dn
        D["H"] = np.maximum(D["H"] + bc.gauss(up, 2), 1.6)
    street, xway = hand_over(D["ways"], D["xway"])
    for w in xway: w["one"] = True; w["x"] = True
    both = bc.main_component(street + xway); st = [w for w in both if not w.get("x")]; xw = [w for w in both if w.get("x")]
    kept = defaultdict(set)
    for w in xw: kept[w["id"]] |= {key(p) for p in w["pts"]}
    ghost = [w for w in xway if len(kept.get(w["id"], ())) < len({key(p) for p in w["pts"]})]      # scenery beyond the last exits
    log("connected: streets", len(st), "of", len(street), "expressway", len(xw), "of", len(xway), "scenery only", len(ghost))
    rb = Point(*RAINBOW)
    for w in st:
        L = LineString([proj(*p) for p in w["pts"]])
        if w["cls"] == 3 and L.length > 900 and L.distance(rb) < 60: w["nm"] = "Rainbow Lower Bridge|"; w["br"] = True; w["order"] = 3; log("lower deck", w["id"], round(L.length))
    bc.BRIDGES.clear(); bc.BRIDGES["rainbow_lower"] = (r"^Rainbow Lower", *unproj(*RAINBOW), 55.6, 330)
    D["land_u"] = unary_union(D["land"]); B = pickle.load(open(CACHE + "/bld.pkl", "rb")); D["bld"] = B
    bc.fit_widths(st, STRtree([b[0] for b in B]))
    for w in st:
        n = w["fw"] + w["bw"]
        if w["cls"] == 4: w["hw"] = min(w["hw"], 2.9 if w["one"] else 3.6)       # lanes without sidewalks
        elif w["cls"] == 3: w["hw"] = min(w["hw"], n * 1.6 + .9)
        elif w["cls"] in (1, 2, 0): w["hw"] = min(w["hw"], n * 1.62 + 1.0)
        if w.get("ramp"): w["hw"] = 2.75 if w["fw"] == 1 else 4.0
    R = bc.solve_heights(D, st); bad = [(st[R["sway"][i]]["name"] or st[R["sway"][i]]["hw"], st[R["sway"][j]]["name"] or st[R["sway"][j]]["hw"]) for i, j in R["bad"]]
    from collections import Counter
    log("street samples fighting for a level", len(bad), Counter(tuple(sorted(map(str, b))) for b in bad).most_common(12)); D.update(R); D["ways"] = st; D["xway"] = xw; D["ghost"] = ghost
    pickle.dump(D, open(CACHE + "/b.pkl", "wb"))
