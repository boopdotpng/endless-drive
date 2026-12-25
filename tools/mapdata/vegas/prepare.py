"""Merges the two road extracts and prepares every footprint of present-day Las Vegas.
Usage: tools/.venv/bin/python tools/mapdata/vegas/prepare.py
Writes CACHE/raw/{roads,land}.json, CACHE/solids.pkl and the account of heights in data/vegas/heights.json.
Kept: the buildings that stand today. Left out: construction, proposals, and the canopy over Fremont Street (on purpose:
here the street is open to the sky and to cars)."""
import collections, pickle, sys
sys.path.insert(0, __import__("os").path.dirname(__import__("os").path.abspath(__file__)))
from common import *
import shapely
from shapely import STRtree
from shapely.affinity import scale

CLS = {"motorway", "trunk", "primary", "secondary", "tertiary", "residential", "unclassified", "motorway_link", "trunk_link", "primary_link", "secondary_link", "tertiary_link"}
CANOPY = {1428180251}
MAIN, LVB = (-115.1463, 36.17168), (-115.14074, 36.16927)            # Fremont Street between Main Street and the Boulevard

def roads():
    out, seen = [], set()
    for src in ("roads", "desert"):
        for e in load(src):
            t = dict(e["tags"]); g = e.get("geometry") or []
            if e["id"] in seen or t.get("highway") not in CLS or len(g) < 2: continue
            if t.get("name") == "Vegas Loop" or t.get("access") in ("private", "no") or t.get("service") or t.get("motor_vehicle") == "no": continue
            # Under the runways and the railway: drawn at ground level instead, where nothing crosses them.
            if t.get("tunnel") and t.get("name") == "Airport Connector": t.pop("tunnel"); t.pop("layer", None)
            seen.add(e["id"]); run = []
            for p in g + [None]:                # cut at the southern edge of the map
                if p and p["lat"] > SOUTH: run.append(dict(lat=round(p["lat"], 7), lon=round(p["lon"], 7)))
                else:
                    if len(run) > 1: out.append(dict(type="way", id=e["id"], tags=t, geometry=run))
                    run = []
    # Fremont Street, open: a two-way street through the four blocks that are closed to cars today.
    snap = min((g for e in out for g in e["geometry"]), key=lambda g: math.hypot(g["lon"] - MAIN[0], g["lat"] - MAIN[1]))
    a, b = proj(snap["lon"], snap["lat"]), proj(*LVB); L = LineString([a, b]); pts = [(0.0, snap), (L.length, dict(lon=LVB[0], lat=LVB[1]))]
    for e in out:
        n = e["tags"].get("name", "")
        if "Casino Center" not in n and "4th Street" not in n: continue
        P = [proj(g["lon"], g["lat"]) for g in e["geometry"]]
        for i, (p, q) in enumerate(zip(P, P[1:])):
            s = LineString([p, q])
            if not s.intersects(L): continue
            x = s.intersection(L)
            if x.geom_type != "Point": continue
            d = [math.dist((x.x, x.y), k) for k in (p, q)]; lon, lat = unproj(x.x, x.y); v = dict(lat=round(lat, 7), lon=round(lon, 7))
            if min(d) < 4: v = e["geometry"][i + int(d[1] < d[0])]
            else: e["geometry"].insert(i + 1, v)
            pts.append((L.project(x), v)); break
    pts.sort(key=lambda p: p[0]); keep = [pts[0]]
    for p in pts[1:]:
        if p[0] - keep[-1][0] > 3: keep.append(p)
    log("Fremont Street reopened over", round(L.length), "m, junctions at", [round(p[0]) for p in keep])
    out.append(dict(type="way", id=-100, tags=dict(highway="secondary", name="Fremont Street", lanes="4", oneway="no"), geometry=[p[1] for p in keep]))
    os.makedirs(CACHE + "/raw", exist_ok=True); json.dump(dict(elements=out), open(CACHE + "/raw/roads.json", "w"))
    json.dump(dict(elements=[e for e in load("land") if e["type"] == "way"]), open(CACHE + "/raw/land.json", "w"))
    log("road ways", len(out))

# Published roof heights in metres for resorts whose map entry is missing or plainly wrong. Checked by hand, id -> height.
HAND = {25723909: 151, 27897921: 80, 115766969: 83, 1582512320: 183, 111380666: 189, 27831699: 164.6, 27727143: 0, 116867081: 12, 115773426: 58, 27831695: 110, 204144588: 84, 543641711: 78, 276426484: 80,
        134068317: 22, 115672893: 16, 116660358: 18, 69414: 0, 972129019: 20, 135291730: 18, 134691921: 18, 116876230: 14, 135332959: 16, 135453935: 16, 180584269: 20, 135456188: 24, 33959894: 16, 27925846: 24, 111367819: 26,
        133757429: 16, 128622185: 18, 116761428: 16, 206151446: 16, 33967431: 18, 364489406: 41, 27146787: 30, 27504103: 24, 135448016: 38, 34069: 0, 762169780: 20, 502624676: 22, 543641002: 152, 135332955: 92, 135332957: 88, 27997911: 60}
PODIUM = 14.0

def kind_of(t):
    b = t.get("building", t.get("building:part", "yes"))
    if t.get("amenity") == "fuel" or t.get("shop") == "gas": return "fuel"
    if "tourism" in t and t["tourism"] in ("hotel", "motel") or b == "hotel": return "motel" if re.search(r"motel|lodge|inn\b", t.get("name", ""), re.I) else "hotel"
    if re.search(r"\bmotel\b|motor (inn|lodge)", t.get("name", ""), re.I): return "motel"
    if t.get("amenity") == "place_of_worship" or b in ("church", "chapel") or re.search(r"wedding|chapel", t.get("name", ""), re.I): return "chapel"
    if b in ("house", "detached", "residential", "semidetached_house", "terrace"): return "house"
    if b in ("roof", "carport"): return "roof"
    if b == "parking" or t.get("amenity") == "parking" or "parking" in t: return "parking"
    return b if b != "yes" else ("shop" if t.get("shop") else "yes")

def estimate(k, area, seed):
    """A height for a footprint with neither height nor levels. A guess, counted as one."""
    if k in ("house",): return 4.4 + 1.2 * seed + (2.6 if seed > .82 else 0)
    if k == "roof": return 5.4
    if k == "motel": return 4.0 if seed < .4 else 6.8
    if k == "hotel": return 9.5 if area < 1200 else 14.0
    if k == "apartments": return 6.8 if area < 1500 else 10.0
    if k == "parking": return 12.5
    if k in ("chapel", "church"): return 6.5
    if k in ("industrial", "warehouse", "hangar"): return 8.0 + 3 * seed
    if k in ("retail", "supermarket", "commercial", "shop"): return 5.6 if area < 1500 else 8.0
    if area < 90: return 3.0
    if area < 420: return 4.2 + 1.0 * seed
    if area < 1500: return 5.2 + 2.0 * seed
    return 8.0 + 2 * seed

def solids():
    st = collections.Counter(); big = []; S = []; E = load("buildings"); rel = []
    lake = [polygon(e) for e in load("land") if e["type"] == "way" and e["tags"].get("natural") == "water"]; lake = shapely.union_all([g for g in lake if g is not None])
    for e in E:
        t = e["tags"]; b = t.get("building", ""); p = t.get("building:part", "")
        if "construction" in (b, p) or "proposed" in (b, p) or e["id"] in (1468590525,) or any(k.startswith("proposed:building") for k in t): st["left out: construction or proposed"] += 1; continue
        if b == "no" and not p: st["left out: tagged as no building"] += 1; continue
        if e["id"] in CANOPY or "Fremont Street Experience" in t.get("name", "") and b == "roof": st["left out: Fremont canopy"] += 1; continue
        if t.get("layer", "0").startswith("-") or t.get("location") == "underground": st["left out: underground"] += 1; continue
        if e["type"] == "relation": rel.append(e); continue
        g = polygon(e)
        if g is None or g.area < 14: st["left out: under 14 m2"] += 1; continue
        add(S, st, big, e["id"], t, g.simplify(.3), bool(p) and not b, "")
    tree = STRtree([s["g"] for s in S])
    for e in rel:                               # the extract carries only the bounding box of multipolygons
        t, b = e["tags"], e["bounds"]; x0, z1 = proj(b["minlon"], b["minlat"]); x1, z0 = proj(b["maxlon"], b["maxlat"]); r = box(x0, z0, x1, z1); near = shapely.union_all(tree.geometries[tree.query(r, predicate="intersects")])
        g = scale(r, .86, .86).difference(lake.buffer(6)); g = g.difference(near.buffer(1.5)) if near.intersection(g).area < .55 * g.area else Polygon()
        g = max(shapely.get_parts(g), key=lambda q: q.area) if not g.is_empty else g
        if g.is_empty or g.area < 60 or g.area > 90000: st["multipolygon without outline, already covered"] += 1; continue
        st["multipolygon without outline, block from its bounds"] += 1; add(S, st, big, e["id"], t, Polygon(g.exterior).simplify(.5), False, "bounds")
    # Outlines whose own tagged parts carry the height become podiums; parts start above them.
    out = [s for s in S if not s["part"]]; parts = [s for s in S if s["part"]]; pt = STRtree([p["g"].representative_point() for p in parts])
    for s in out:
        i = pt.query(s["g"], predicate="contains"); 
        if len(i) == 0: continue
        P = [parts[k] for k in i]; a = shapely.union_all([p["g"] for p in P]).area; top = max(p["h"] for p in P)
        if a > .85 * s["g"].area: s["h"] = min(p["h"] for p in P) if min(p["h"] for p in P) < 6 else 0.0; s["src"] = "drawn by its parts"; st["outline replaced by its parts"] += 1
        elif s["h"] > PODIUM + 6 and s["g"].area > 4000 and top > .7 * s["h"]: s["h"] = PODIUM; s["src"] = "podium"; st["outline turned into a podium"] += 1
        for p in P:
            if s["h"] > 1 and p["y0"] == 0 and p["h"] > s["h"] + 2: p["y0"] = s["h"] - .4
    # Towers drawn inside a podium start on its roof.
    T = STRtree([s["g"] for s in out])
    for s in out:
        if s["g"].area < 2500 or s["h"] < 3: continue
        for k in T.query(s["g"].buffer(1), predicate="contains"):
            q = out[k]
            if q is not s and q["y0"] == 0 and q["g"].area < .9 * s["g"].area:
                if q["h"] > s["h"] + 2: q["y0"] = s["h"] - .4
                elif q["g"].area > 30: q["h"] = 0.0; st["left out: lower than the block it sits in"] += 1
    S = [s for s in S if s["h"] > 1.5]
    S = shapes(S); src = collections.Counter(s["src"] for s in S); tall = [s for s in S if s["h"] >= 45 and s["src"] != "stack"]; ts = collections.Counter(s["src"] for s in tall)
    info = dict(rule="Height tag first, then levels x 3.3 m, then a hand-checked list of resorts, else an estimate from use and size.", footprints_in=len(E), kept=len(S), by_source=dict(src), towers_45m_and_over=dict(ts), notes=dict(st),
                hand_checked=sorted([[s["name"], s["h"]] for s in S if s["src"] == "hand"], key=str), estimated_over_9000_m2=sorted([[s["name"], round(s["g"].area), round(s["h"], 1)] for s in S if s["src"] == "estimate" and s["g"].area > 9000], key=lambda r: -r[1]))
    json.dump(info, open(OUT + "/heights.json", "w"), indent=1); pickle.dump(S, open(CACHE + "/solids.pkl", "wb")); log({k: v for k, v in info.items() if k not in ("hand_checked", "estimated_over_9000_m2")}); log("kinds", collections.Counter(s["kind"] for s in S).most_common(24))

def add(S, st, big, i, t, g, part, how):
    k = kind_of(t); seed = (i * 7919 % 9973) / 9973; h, src = number(t.get("height")), "height tag"
    if 0 < h < 2.4 and g.area > 200: h = 0
    if not h and t.get("building:levels"): h, src = number(t["building:levels"]) * 3.3 + .8, "levels"
    if HAND.get(i): h, src = float(HAND[i]), "hand"
    if not h: h, src = estimate(k, g.area, seed), "estimate"
    y = number(t.get("start_date")); c = g.centroid
    y0 = number(t.get("min_height")) or number(t.get("building:min_level")) * 3.3
    if k == "roof": y0 = max(y0, min(h - .7, 4.7) if h > 4 else h - .4)
    S.append(dict(id=i, g=g, h=round(h, 2), y0=y0 if y0 < h - .3 else 0.0, src=src + (", outline from bounds" if how else ""), kind=k, name=t.get("name", ""), year=int(y) if 1900 < y < 2030 else 0, part=part, seed=seed, x=c.x, z=c.y))

def shapes(S):
    """Three silhouettes no box can stand in for, stacked from slices until their hand-made models replace them."""
    out = []
    for s in S:
        c = s["g"].centroid; f = None
        if s["id"] == 27858544: f = [(y / 22, 1 - y / 22) for y in range(22)]
        elif s["id"] == 976405284: f = [((1 - math.cos(math.pi * k / 24)) / 2, max(.3, math.sin(math.pi * (k + .5) / 24) ** .8)) for k in range(4, 24)]
        elif s["id"] == 135457469: f = [(0, .55), (.12, .36), (.72, .9), (.76, 1.35), (.82, 1.1), (.86, .4), (.9, .12)]
        if f is None: out.append(s); continue
        for k, (a, w) in enumerate(f):
            b = f[k + 1][0] if k + 1 < len(f) else 1.0; out.append({**s, "g": scale(s["g"], w, w, origin=c), "y0": a * s["h"] - (.2 if k else 0), "h": b * s["h"], "src": "stack"})
    return out

if __name__ == "__main__": roads(); solids()
