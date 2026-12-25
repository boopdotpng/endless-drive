"""Building heights: checks the tags, fixes the absurd, estimates the rest. Writes the cache for city_dubai.py and data/dubai/heights.json.
Usage: tools/.venv/bin/python tools/mapdata/dubai/heights.py"""
import collections, json, os, pickle, sys
import numpy as np, shapely
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *
from shapely import STRtree
from common import Point, LineString, Polygon

HOME_USE = {"apartments", "residential", "hotel", "house", "terrace", "detached", "villa", "dormitory"}
LOW = {"house": 8.5, "villa": 9, "terrace": 8, "detached": 8.5, "garage": 3.2, "garages": 3.2, "carport": 3, "shed": 3, "service": 4, "kiosk": 3.2, "guardhouse": 3.2, "tent": 7, "warehouse": 10, "industrial": 9.5,
       "stable": 5, "roof": 5, "school": 12, "mosque": 11, "kindergarten": 6, "hospital": 20, "supermarket": 8, "retail": 9, "mall": 22, "hangar": 12, "utility": 5, "toilets": 3}
# Built towers whose own tags are silent or stale: name pattern -> height m.
KNOWN = [(r"^Ciel", 377), (r"^Burj Al Arab|Jumeirah Burj Al Arab", 321)]

UNBUILT = r"^(Aeternitas|City Tower 1|Mr\. C Residences|Safa Two|Al Habtoor Tower|Mercedes|Bugatti|Burj Azizi)"     # rising now, but not tagged so everywhere

def streets():
    L = [LineString(line(e)) for e in load("roads") if e["tags"]["highway"] in ("motorway", "primary", "secondary", "tertiary", "residential") and len(e["geometry"]) > 1]; return L, STRtree(L)

def from_bounds(e, S):
    """Relations came without their outlines, only a bounding box: the rectangle, square to the nearest street, that has this box."""
    b = e.get("bounds"); L, T = S
    if not b: return None
    (x0, z1), (x1, z0) = proj(b["minlon"], b["minlat"]), proj(b["maxlon"], b["maxlat"]); W, H = x1 - x0, z1 - z0; c = Point((x0 + x1) / 2, (z0 + z1) / 2); r = L[int(T.nearest(c))]; t = r.project(c); p, q = r.interpolate(max(t - 5, 0)), r.interpolate(t + 5); a = math.atan2(q.y - p.y, q.x - p.x)
    k, s = abs(math.cos(a)), abs(math.sin(a)); d = k * k - s * s; u, v = ((W * k - H * s) / d, (H * k - W * s) / d) if abs(d) > .12 else (0, 0)
    if min(u, v) < .3 * max(u, v): u = v = (W + H) / 2 / (k + s)
    u, v = u * .47, v * .47; C, D = math.cos(a), math.sin(a); return Polygon([(c.x + u * i * C - v * j * D, c.y + u * i * D + v * j * C) for i, j in ((-1, -1), (1, -1), (1, 1), (-1, 1))])

def main():
    S = streets(); stat = collections.Counter(); B = []; plots = []; fixes = []; rebuilt = set()
    for e in load("buildings"):
        t = e["tags"]; kind = t.get("building", "")
        g = polygon(e)
        if g is None and e["type"] == "relation" and "building:part" not in t:
            g = from_bounds(e, S)
            if g is not None: stat["outline rebuilt from bounding box"] += 1; rebuilt.add(e["id"])
        if g is None or kind in ("no", "ruins", "bridge", "roof", "greenhouse"): stat["no footprint or not a building"] += 1; continue
        g = max(shapely.get_parts(g), key=lambda p: p.area)
        if g.geom_type != "Polygon": stat["no footprint or not a building"] += 1; continue
        if kind == "construction" or t.get("construction") or re.search(UNBUILT, name(t)) or any(k.startswith("proposed") for k in t):
            plots.append(g); stat["left out: under construction or proposed"] += 1; continue
        lv = number(t.get("building:levels")); lv = lv if lv and lv < 170 else None; hx = number(t.get("height") or t.get("building:height"))
        fl = 3.35 if kind in HOME_USE else 3.9; src = None; h = None; nm = name(t)
        for pat, k in KNOWN:
            if re.search(pat, nm): h, src = k, "known"
        if h is None and hx is not None and 2.5 <= hx <= 830:
            r = hx / lv if lv else None
            if r and lv >= 6 and not 2.4 <= r <= 7.0 and "building:part" not in t: fixes.append((nm or e["id"], hx, lv, round(lv * fl + 5, 1))); h, src = lv * fl + 5, "tag contradicted by levels"
            else: h, src = hx, "height tag"
        if h is None and lv: h, src = lv * fl + (5 if lv > 8 else 1.2), "levels"
        B.append(dict(id=e["id"], g=g, h=h, src=src, kind=kind, part="building:part" in t, low=number(t.get("min_height")) or 3.6 * (number(t.get("building:min_level")) or 0), nm=nm, mosque=kind == "mosque" or t.get("religion") == "muslim"))
    T = STRtree(plots); n = len(B); B = [b for b in B if not (b["part"] and len(T.query(b["g"].representative_point(), predicate="within")))]; stat["left out: parts of unfinished towers"] = n - len(B)
    # Hand-made towers stand here instead: drop their footprints, everything built on them, and what lies within the given radius.
    H0 = [l for l in landmarks() if l[0] != "metro_station"]; ids = {i for l in H0 for i in l[6]}; gone = STRtree([b["g"].buffer(1) for b in B if b["id"] in ids]); n = len(B)
    def hero(g):
        c = g.representative_point(); q = g.centroid
        return len(gone.query(c, predicate="within")) > 0 or any(math.dist((q.x, q.y), (x, z)) < r for _, x, z, _, r, _, _ in H0)
    walls = {i for l in H0 if l[0] not in ("gate", "museum", "frame") for i in l[6]}; pickle.dump([b["g"].simplify(.5) for b in B if b["id"] in walls], open(CACHE + "/hero_walls.pkl", "wb"))
    B = [b for b in B if b["id"] not in ids and not hero(b["g"])]; plots = [g for g in plots if not hero(g)]; stat["replaced by hand-made towers"] = n - len(B)
    # Buildings described by parts: the parts replace the outline; floating parts are carried down only where something stands below them.
    parts = [b for b in B if b["part"] and b["h"]]; whole = [b for b in B if not b["part"]]; T = STRtree([b["g"] for b in whole]); sets = collections.defaultdict(list)
    for p in parts:
        hit = [i for i in T.query(p["g"].representative_point(), predicate="within")]
        p["own"] = min(hit, key=lambda i: whole[i]["g"].area) if hit else None
        sets[p["own"]].append(p)
    out = []
    for i, b in enumerate(whole):
        L = sets.get(i)
        if L and sum(p["g"].area for p in L if p["low"] < 5) > .55 * b["g"].area: stat["outlines replaced by parts"] += 1; continue
        out.append(b)
    for i, L in sets.items():
        base = shapely.union_all([p["g"] for p in L if p["low"] < 5] + ([whole[i]["g"]] if i is not None else []))
        for p in L:
            g = p["g"] if p["low"] < 5 else p["g"].intersection(base)
            if g.area > 12 and g.area > .5 * p["g"].area: out.append({**p, "g": max(shapely.get_parts(g), key=lambda q: q.area)})
            else: stat["overhanging parts dropped"] += 1
    B = [b for b in out if b["g"].geom_type == "Polygon" and b["g"].area > 14]
    ways = [b for b in B if b["g"].area < 60000]; T = STRtree([b["g"] for b in ways])     # rebuilt outlines give way to surveyed ones
    for b in B:
        if b["id"] in rebuilt:
            o = [ways[i]["g"] for i in T.query(b["g"], predicate="intersects") if ways[i] is not b]; g = b["g"].difference(unary_union(o).buffer(1)) if o else b["g"]; b["g"] = max(shapely.get_parts(g), key=lambda q: q.area, default=b["g"])
    B = [b for b in B if b["g"].geom_type == "Polygon" and b["g"].area > 14]
    # Too slender to be true, unless it is a part of something.
    for b in B:
        if b["h"] and b["h"] > 60 and not b["part"] and b["h"] / math.sqrt(b["g"].area) > 16: fixes.append((b["nm"] or b["id"], b["h"], "area %d" % b["g"].area, "x")); b["h"] = 9 * math.sqrt(b["g"].area); b["src"] = "too slender"
    known = [b for b in B if b["h"] and not b["part"]]; T = STRtree([b["g"].centroid for b in known]); H = np.array([b["h"] for b in known])
    for b in B:
        if b["h"]: continue
        a = b["g"].area; r = hash01(b["id"]); c = b["g"].centroid
        if b["mosque"]: b["h"] = min(16, 6 + a / 160); b["src"] = "estimated from use"; continue
        if b["kind"] in LOW: b["h"] = LOW[b["kind"]] * (.85 + .3 * r); b["src"] = "estimated from use"; continue
        if a < 70: b["h"] = 3.2 + r; b["src"] = "estimated from footprint"; continue
        q = T.query(c, predicate="dwithin", distance=260.0) if a > 480 else []
        tall = [H[i] for i in q if H[i] > 24]
        if len(tall) >= 4 and len(tall) > .35 * len(q) and a < 5200: b["h"] = min(130.0, float(np.percentile(tall, 15 + 45 * r))); b["src"] = "estimated from neighbours"
        elif a < 900: b["h"] = 7.2 + 2.6 * r; b["src"] = "estimated from footprint"
        else: b["h"] = 8.5 + 5 * r + min(6, a / 3000); b["src"] = "estimated from footprint"
    for b in B:
        b["g"] = b["g"].simplify(.4 if b["h"] > 20 else .8); b["yr"] = 2005 if b["h"] > 38 or (b["h"] > 16 and hash01(b["id"], 3) < .55) else 1960 if b["h"] > 16 or hash01(b["id"], 5) < .15 else 1930
        stat[b["src"]] += 1
    data = sum(stat[k] for k in ("height tag", "levels", "known")); est = len(B) - data
    pickle.dump(B, open(CACHE + "/all.pkl", "wb")); pickle.dump(plots, open(CACHE + "/plots.pkl", "wb"))
    rep = dict(buildings=len(B), from_data=data, estimated=est, counts=dict(stat), taller_than_100=sum(b["h"] > 100 for b in B), taller_than_100_estimated=sum(b["h"] > 100 and b["src"].startswith("est") for b in B),
               tallest=[[b["nm"], round(b["h"]), b["src"]] for b in sorted(B, key=lambda b: -b["h"])[:40]], fixes=fixes)
    json.dump(rep, open(OUT + "/heights.json", "w"), indent=1); print(json.dumps({k: v for k, v in rep.items() if k != "fixes"})); print(len(fixes), fixes[:40])

os.makedirs(CACHE, exist_ok=True); os.makedirs(OUT, exist_ok=True)
if __name__ == "__main__": main()
