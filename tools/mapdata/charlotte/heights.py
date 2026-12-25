"""Cleans Charlotte building heights. OSM footprints -> data/charlotte/heights.json (audit) and /tmp cache for the bake.
Usage: tools/.venv/bin/python -I tools/mapdata/charlotte/heights.py
Every solid carries a source: "osm" (height tag as mapped), "osm_levels" (from a mapped floor count),
"corrected" (OVERRIDES or a unit/typo fix below) or "estimated" (rules below, not data)."""
import os, pickle, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from collections import Counter, defaultdict
import numpy as np
import shapely
from shapely import STRtree
from common import *

CACHE = "/tmp/endless-drive-charlotte"
TALL = 70.0
# OSM id: (height m, reason). Roof heights are recalled from public listings, to about 3 m; they are not survey data.
OVERRIDES = {
    380092606: (179.0, "One Wells Fargo Center is 588 ft; mapped as 192"),
    498311840: (176.0, "The VUE is about 576 ft; mapped as 180"),
    90480712: (153.0, "40-floor tower of about 503 ft; mapped as 78"),
    397369786: (141.0, "32-floor tower of about 462 ft; mapped as 75"),
    766641154: (141.0, "upper part of the same tower; mapped as 90"),
    500997295: (97.5, "23-floor tower of about 320 ft; mapped as 126"),
    397372121: (66.0, "1924 building of 17 floors; mapped as 136 with 10 floors"),
    90480711: (99.0, "28-floor residential tower; mapped as 135"),
    90480703: (110.0, "24 floors, about 394 ft with its spire; mapped as 130"),
    380092603: (24.0, "low retail atrium with 3 mapped floors; mapped as 65"),
    500736208: (53.0, "16 mapped floors; mapped as 17"),
    500727932: (32.0, "9 mapped floors; mapped as 13"),
    398591562: (12.0, "3 mapped floors; mapped as 27"),
    324608373: (6.0, "single-storey building; mapped as 21"),
}
HOUSES = {"house", "detached", "semidetached_house", "terrace", "residential", "bungalow"}
SMALL = {"garage": 3.2, "shed": 2.8, "carport": 2.8, "container": 2.7, "roof": 5.2, "garages": 3.2, "service": 3.5}
SKIP = {"demolished", "construction", "no"}
# Ring of I-277 and I-77, map metres.
UPTOWN = Polygon([(-1500, -560), (-1180, -990), (-500, -1890), (300, -1000), (1040, -340), (1320, 260), (1020, 750), (400, 1345), (100, 1270),
                  (-330, 860), (-660, 590), (-1100, 280), (-1600, 230)])

def parse_height(t):
    """(height or None, was it a unit or typo fix)"""
    v = t.get("height")
    if not v: return None, False
    if re.fullmatch(r"\s*[\d.]+\s*m?\s*", v): return float(v.strip(" m")), False
    if m := re.fullmatch(r"([\d.]+)\s*('|ft|feet)", v): return float(m[1]) * .3048, True    # 19' is feet
    if ";" in v: return min(float(q) for q in re.findall(r"[\d.]+", v)), True               # "11;18" is a list, not 1118
    m = re.match(r"[\d.]+", v)                                                              # "88w"
    return (float(m[0]), True) if m else (None, False)

def floors_to_m(n, kind): return n * (3.2 if kind in HOUSES | {"apartments", "hotel", "dormitory"} else 3.0 if kind == "parking" else 3.8) + 1.2

def jitter(i, a, b): return a + (b - a) * ((i * 2654435761 % 2 ** 32) / 2 ** 32)

def main():
    B = load("buildings"); outs, parts = [], []
    for e in B:
        t = e.get("tags", {})
        if t.get("building") in SKIP or not ("building" in t or "building:part" in t): continue
        g = polygon(e)
        if g is None or g.area < 8: continue
        (parts if "building:part" in t and "building" not in t else outs).append(dict(id=e["id"], t=t, g=g))
    for b in outs + parts:
        t = b["t"]; b["kind"] = t.get("building", "part")
        if t.get("parking") in ("multi-storey",) or t.get("amenity") == "parking": b["kind"] = "parking"
        h, fix = parse_height(t); lv = number(t.get("building:levels"))
        b["raw"] = t.get("height")
        if b["id"] in OVERRIDES: b["h"], b["why"] = OVERRIDES[b["id"]]; b["src"] = "corrected"
        elif h: b["h"], b["src"] = h, "corrected" if fix else "osm"; b["why"] = "unit or typo in the tag" if fix else ""
        elif lv: b["h"], b["src"] = floors_to_m(lv, b["kind"]), "osm_levels"
        b["y0"] = number(t.get("min_height")) or 0.0
        b["part"] = "building" not in t
        b["home"] = b["kind"] in HOUSES and b.get("h", 7) < 13 and b["g"].area < 700
    # Estimates: nearby known heights of similar footprint, bounded by kind, area and zone.
    known = [b for b in outs if "h" in b and 40 < b["g"].area < 9000]; kt = STRtree([b["g"].centroid for b in known])
    alltree = STRtree([b["g"].centroid for b in outs]); area = np.array([b["g"].area for b in outs])
    for b in outs:
        if "h" in b: continue
        a, c, k = b["g"].area, b["g"].centroid, b["kind"]; up = UPTOWN.contains(c); r = jitter(b["id"], 0, 1); b["src"] = "estimated"
        small = np.median(area[alltree.query(c, "dwithin", 90)]) < 330
        if k in SMALL: h = SMALL[k]
        elif k == "parking": h = 10 + 9 * r + (4 if up else 0)
        elif k in HOUSES or (k == "yes" and 45 < a < 330 and small): b["home"] = True; h = (5.4 if a < 130 else 7.0) + 2.4 * r
        elif a < 45: h = 3.0
        elif k in ("church", "school"): h = 9 + 4 * r
        else:
            near = [known[i]["h"] for i in kt.query(c, "dwithin", 140) if .35 < known[i]["g"].area / a < 2.8]
            base = min(float(np.median(near)), 24 if up else 14) if len(near) > 2 else (13 if up else 6.5) * (1 if a > 250 else .75)
            if k in ("apartments", "dormitory", "hotel"): base = max(base, 13)
            if k in ("industrial", "retail", "warehouse") or (a > 3500 and not up): base = min(base, 9)
            h = base * (.85 + .3 * r)
        b["h"] = round(h, 1)
    # OSM simple 3D: parts replace the outline they cover.
    tree = STRtree([b["g"] for b in outs]); own = defaultdict(list)
    for p in parts:
        q = [i for i in tree.query(p["g"].representative_point(), predicate="within")]
        p["own"] = outs[q[0]]["id"] if q else 0
        if q: own[q[0]].append(p)
    solids = []
    for i, b in enumerate(outs):
        b["n_parts"] = 0
        ps = [p for p in own[i] if "h" in p]
        if ps:
            b["n_parts"] = len(ps); ground = [p for p in ps if p["y0"] < 3]
            rest = b["g"].difference(unary_union([p["g"].buffer(.3) for p in ground])).buffer(-.6).buffer(.6) if ground else b["g"]
            # Uncovered outline keeps the lowest mapped roof, since its own tag describes the summit.
            low = min([p["h"] for p in ground] + [b["h"]])
            for q in shapely.get_parts(rest):
                if q.geom_type == "Polygon" and q.area > 25: solids.append({**b, "g": q, "h": low, "y0": 0.0, "rest": True})
        else: solids.append(b)
    for p in parts:
        if "h" in p and p["h"] > p["y0"] + .4: solids.append(p)
    # Towers and venues get their own meshes in extras.py; the shared bake leaves them out.
    tall = {b["id"] for b in outs if b["h"] >= TALL} | {p["own"] for p in parts if p.get("h", 0) >= TALL and p["own"]}
    for b in solids:
        o = b["own"] if b["part"] and b["own"] else b["id"]; b["root"] = o
        # Homes, and the sheds and garages beside them, come from the house kit.
        b["home"] = bool(b.get("home")) or b["kind"] in ("garage", "shed") or (b["kind"] == "yes" and b["src"] == "estimated" and b["g"].area <= 45)
        b["mine"] = o in tall or b["id"] in VENUE_PARTS or o in VENUES or b["h"] >= TALL
    os.makedirs(CACHE, exist_ok=True); pickle.dump(dict(solids=solids, outs=outs, parts=parts), open(CACHE + "/solids.pkl", "wb"))
    cnt = Counter(b["src"] for b in outs); pc = Counter(p.get("src", "no height, not drawn") for p in parts)
    audit = dict(note="Heights in metres. 'estimated' values are guesses from footprint, use and neighbours, not data.",
                 buildings=dict(cnt), building_parts=dict(pc),
                 corrected=[dict(id=b["id"], name=b["t"].get("name", ""), mapped=b["raw"], used=round(b["h"], 1), why=b["why"]) for b in outs + parts if b.get("src") == "corrected"])
    json.dump(audit, open(OUT + "/heights.json", "w"), indent=1)
    print(json.dumps({k: audit[k] for k in ("buildings", "building_parts")}), "solids", len(solids), "homes", sum(b["home"] for b in solids), "corrected", len(audit["corrected"]))
    hs = np.array([b["h"] for b in outs if b["src"] == "estimated"]); print("estimated percentiles", np.percentile(hs, [1, 25, 50, 75, 99, 100]))
    print("tallest", [(b["t"].get("name"), b["h"], b["src"]) for b in sorted(outs, key=lambda b: -b["h"])[:16]])

if __name__ == "__main__": main()
