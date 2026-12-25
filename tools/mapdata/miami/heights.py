"""Building heights for a late-80s Miami: OSM footprints -> /tmp cache for the bake and data/miami/heights.json (audit).
Usage: tools/.venv/bin/python -I tools/mapdata/miami/heights.py
The 80s rule: anything mapped above LATE metres that is not in KNOWN (towers standing by 1989, from general knowledge)
counts as later. Its footprint gets a low period block instead, or stays an empty lot when it is a large podium."""
import os, pickle, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from collections import Counter, defaultdict
import numpy as np
import shapely
from shapely import STRtree
from common import *

# Preserve 1986 scale on South Beach while letting Brickell, Downtown & Edgewater rise into full modern Miami towers.
LATE = {"sofi": 24.0, "beach": 52.0, "bay": 40.0}
# Name as mapped: (roof height m, year). Heights recalled from public listings, good to a few metres.
KNOWN = {
    "Southeast Financial Center": (233, 1984), "Miami Tower": (191, 1987), "One Biscayne Tower": (150, 1974), "701 Brickell Avenue": (137, 1986),
    "Citigroup Center": (148, 1983), "SunTrust International Center": (114, 1973), "InterContinental Miami": (112, 1982), "100 Biscayne": (109, 1965),
    "Brickell Bay Office Tower": (102, 1985), "One Brickell Square": (112, 1985), "Miami-Dade County Courthouse": (110, 1928),
    "Freedom Tower at Miami Dade College": (78, 1925), "Alfred DuPont Building": (79, 1939), "The Congress Building": (74, 1926),
    "Bayfront Plaza": (78, 1950), "Interterra Building": (62, 1982), "Charter Club On Biscayne Bay": (72, 1974), "Brickell Key I": (68, 1982),
    "The Hamilton": (85, 1984), "South Pointe Tower": (82, 1987), "Nine Island Avenue": (80, 1981), "Flamingo Point": (45, 1960),
    "Club Atlantis Condominium": (62, 1973),
}
SMALL = {"garage": 3.2, "shed": 2.8, "carport": 2.8, "roof": 4.6, "garages": 3.2, "service": 3.5, "lifeguard_tower": 0}

def zone(lon, lat):
    if lon < -80.1822: return "mainland"
    if lon < -80.1485: return "islands"
    if lat < 25.7741: return "sofi"
    if lon < -80.1405 and lat < 25.7950: return "bay"
    return "beach"

def estimate(b, z):
    a, k, r = b["g"].area, b["kind"], hash01(b["id"]); lon, lat = b["ll"]
    if k in SMALL: return SMALL[k]
    if a < 45: return 3.2
    if k in ("house", "detached", "residential") or z == "islands": return (4.2 if a < 160 else 7.2) + 2.2 * r if lon > -80.175 or k == "house" else 8 + 5 * r
    if k == "parking": return 12 + 6 * r
    if z == "mainland":
        if lon > -80.1975 and 25.754 < lat < 25.7705:                                       # Brickell canyon & Brickell Key
            return (16 if a < 450 else 28) + r * (18 if a < 450 else 36)
        if lon > -80.1980 and lat < 25.7860:                                                # Downtown blocks
            return (9 if a < 400 else 15) + r * (12 if a < 400 else 28)
        if lon > -80.1930 and lat >= 25.7860:                                               # Edgewater bayfront
            return (10 if a < 450 else 18) + r * (12 if a < 450 else 26)
        if -80.2055 < lon <= -80.1930 and lat >= 25.7910:                                   # Wynwood art warehouses
            return (5.0 if a < 350 else 6.8) + 3.4 * r
        return (4.5 if a < 240 else 6.8) + 3.6 * r                                          # Little Havana & inland neighborhoods
    if lon > -80.1312 and lat > 25.7885: return 24 + 18 * r if a > 700 else 10 + 6 * r      # beachfront hotels above 16th
    if lon > -80.1335 and lat < 25.7885: return 9.6 + 3.4 * round(1.6 * r) if a > 130 else 4.2   # Deco district: 2 to 4 floors
    if z == "bay" and a > 900: return 18 + 20 * r
    return (6.6 if a < 260 else 8.4) + 3.3 * round(r)

def main():
    outs, parts = [], []; src, late = Counter(), []
    for e in load("buildings"):
        t = e.get("tags", {}); k = t.get("building", "part")
        if k in ("construction", "demolished", "no", "train_station") or not ("building" in t or "building:part" in t): src["skipped"] += 1; continue
        g = polygon(e)
        if e["bounds"]["maxlat"] > 25.8152 or e["bounds"]["minlat"] < 25.7348 or e["bounds"]["minlon"] < -80.2352: continue
        if g is None or g.area < 8: src["skipped"] += 1; continue
        c = g.centroid; ll = unproj(c.x, c.y)
        if ll[0] < -80.203 and g.area < 38: src["skipped"] += 1; continue                    # keep outer residential sheds lean
        b = dict(id=e["id"], t=t, g=g, kind=k, ll=ll, part="building" not in t, y0=number(t.get("min_height")) or 0.0, zone=zone(*ll), name=t.get("name", ""))
        h, lv = number(t.get("height")), number(t.get("building:levels"))
        if h and "'" in t["height"]: h *= .3048
        residential = k in ("house", "detached", "apartments", "hotel", "residential"); per = 3.2 if residential else 3.9
        b["h"], b["src"] = (h, "osm height") if h else (lv * per + 1.2, "osm levels") if lv else (None, "estimated")
        if b["h"] and lv and h and h > 30 and not lv * 2.3 < h < lv * 6.5: b["h"], b["src"] = lv * per + 1.2, "corrected"
        if b["h"] and k in ("house", "detached") and b["h"] > 16: b["h"], b["src"] = 9.0, "corrected"
        if b["h"] and b["h"] < 2.4: b["h"], b["src"] = None, "estimated"
        (parts if b["part"] else outs).append(b)
    tree = STRtree([b["g"] for b in outs]); own = defaultdict(list); solids = []
    for p in parts:
        q = tree.query(p["g"].representative_point(), predicate="within")
        if len(q): own[int(q[0])].append(p)
        else: src["loose parts skipped"] += 1
    for i, b in enumerate(outs):
        ps = [p for p in own[i] if p["h"]]; top = max([p["h"] for p in ps] + [b["h"] or 0]); g = b["g"]; a = g.area; r = hash01(b["id"], 7)
        if b["name"] in KNOWN and KNOWN[b["name"]][0]:
            hk, yr = KNOWN[b["name"]]; src["known by 1989"] += 1
            if top and abs(hk - top) > 8 or len(ps) < 2:
                f = hk / max(top, 1); keep = [p for p in ps if p["g"].area > 60]
                if len(keep) > 1: solids += [{**p, "h": p["h"] * f, "y0": p["y0"] * f, "yr": yr} for p in keep]
                else: solids.append({**b, "h": hk, "yr": yr})
            else: solids += [{**p, "yr": yr} for p in ps]
            continue
        if top > LATE.get(b["zone"], 40.0) and b["zone"] in LATE:
            fate = "vacant lot" if a > 5200 or r < .16 else "low block"
            late.append(dict(id=b["id"], name=b["name"], mapped=round(top), became=fate)); src["later than 1989"] += 1
            if fate == "low block":
                h = {"sofi": 6.6 + 3.3 * round(2 * r)}.get(b["zone"], 10 + 14 * r)
                solids.append({**b, "h": h, "yr": 1938 + int(r * 40), "g": g if a < 2500 else g.buffer(-6).buffer(0)})
            continue
        if b["h"] is None and ps: b["h"], b["src"] = min(p["h"] for p in ps), "osm height"
        src[b["src"]] += 1
        if b["h"] is None: b["h"] = estimate(b, b["zone"])
        if b["h"] < 2: continue
        # Modern glass towers in Brickell, Downtown & Edgewater get yr=2005 for curtain-wall glass style.
        yr = 2005 if (b["zone"] == "mainland" and max(top, b["h"]) > 48) else (1970 if b["h"] > 40 else 1938)
        ps = [p for p in ps if p["h"] > p["y0"] + 1 and p["g"].area > 30]
        if len(ps) > 1 and sum(p["g"].area for p in ps) > .7 * a: solids += [{**p, "yr": yr} for p in ps]
        else: solids.append({**b, "yr": yr})
    out = []
    for s in solids:
        for q in shapely.get_parts(s["g"]):
            if q.geom_type == "Polygon" and q.area > 12: out.append({**s, "g": q})
    os.makedirs(CACHE, exist_ok=True); os.makedirs(OUT, exist_ok=True); pickle.dump(out, open(CACHE + "/solids.pkl", "wb"))
    audit = dict(rule="Mapped taller than %s m and not on the list of towers standing by 1989: replaced by a low block, or left empty" % LATE,
                 counts=dict(src), later=late)
    json.dump(audit, open(OUT + "/heights.json", "w"), indent=0)
    print(dict(src), "solids", len(out), "fates", Counter(l["became"] for l in late))
    print("tallest", [(s["name"], s["zone"], round(s["h"])) for s in sorted(out, key=lambda s: -s["h"])[:40]])

if __name__ == "__main__": main()
