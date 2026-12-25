"""Buildings rolled back to 1988 -> CACHE/era.pkl and data/valley/era.json (the counts).
Usage: tools/.venv/bin/python tools/mapdata/valley/era.py
Each entry: g footprint, h height m, yr year, use, act (keep, smaller, split, lot) and seed 0..1."""
import collections, os, pickle, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *
import shapely
from shapely import STRtree
from shapely.affinity import scale, rotate
YEAR = 1988
# Opened after 1988 but carry no year in the data.
LATE = {"Skirball Cultural Center"}
SHOPS = {"retail", "commercial", "industrial", "warehouse", "hotel", "office", "supermarket"}

def use_of(t, area, h):
    b, a = t.get("building", ""), t.get("amenity", "")
    if a == "fuel": return "fuel"
    if a == "car_wash": return "carwash"
    if a == "fire_station": return "civic"
    if a == "cinema": return "cinema"
    if a == "place_of_worship" or b == "church": return "church"
    if a in ("school", "library", "community_centre") or b in ("school", "college", "library"): return "school"
    if b == "hospital": return "office"
    if a == "parking" or b == "parking": return "parking"
    if a == "shelter" or b in ("carport", "garages", "garage", "shed", "greenhouse", "roof", "guardhouse", "shelter"): return "outbuilding"
    if a in ("restaurant", "fast_food", "cafe", "bar", "ice_cream"): return "diner"
    if b in SHOPS or t.get("shop") or t.get("office"): return "tower" if h > 24 else ("office" if h > 10 else "shop")
    if b == "apartments": return "apartments" if area > 90 else "outbuilding"
    if b in ("house", "detached", "residential", "terrace"): return "house" if area > 62 else "outbuilding"
    if h > 24: return "tower"
    return "other" if area > 90 else "outbuilding"

def main():
    rng = np.random.default_rng(1988); R = []; stat = collections.Counter()
    for e in load("buildings"):
        t = e.get("tags", {})
        if t.get("building") in ("no", "construction") or t.get("layer") == "-1": continue
        g = polygon(e)
        if g is None: continue
        s = t.get("start_date", "")[:4]; yr = int(s) if s.isdigit() else 0
        h = number(t.get("height"), number(t.get("building:levels")) * 3.2)
        for p in shapely.get_parts(g):
            if p.geom_type != "Polygon" or p.area < 12: continue
            p = Polygon(p.exterior, [i for i in p.interiors if Polygon(i).area > 20]).simplify(.35)
            if p.geom_type != "Polygon" or p.area < 12: continue
            use = use_of(t, p.area, h)
            R.append(dict(id=e["id"], g=p, h=h or (4.5 if p.area < 400 else 6.5), yr=yr, use=use, name=t.get("name", ""), late=t.get("name") in LATE))
    old = [r for r in R if 1900 < r["yr"] <= YEAR and r["use"] in ("house", "apartments", "shop")]
    tree = STRtree([r["g"].centroid for r in old]); oy = np.array([r["yr"] for r in old])
    stat["footprints"] = len(R); by = collections.Counter(); out = []
    for r in R:
        p, use, h, area = r["g"], r["use"], r["h"], r["g"].area; r["seed"] = float(rng.random()); q = rng.random()
        near = oy[tree.query(p.centroid.buffer(90))]; nyr = int(rng.choice(near)) if len(near) else 1955
        r["src"] = r["yr"]
        if r["yr"] == 0 and not r["late"]:
            stat["no year, kept with a neighbour's year"] += 1; r["yr"] = nyr; r["act"] = "keep"; out.append(r); continue
        if r["yr"] <= YEAR and not r["late"]: stat["kept"] += 1; r["act"] = "keep"; out.append(r); continue
        stat["newer than 1988"] += 1; by[use] += 1; r["yr"] = nyr
        def shrink(target, hh, act):
            k = min(1.0, (target / area) ** .5); r.update(g=scale(p, k, k, origin=p.centroid).simplify(.3), h=hh, act=act); out.append(r); stat["-> " + act + " " + r["use"]] += 1
        def lot(kind): r.update(use=kind, act="lot", h=0.0); out.append(r); stat["-> " + kind] += 1
        if r["late"] or use == "outbuilding":
            if r["late"]: lot("vacant")
            else: stat["-> outbuilding left out"] += 1
        elif use == "house":
            if q < .84: shrink(rng.uniform(135, 235), rng.uniform(4.2, 5.2) if q < .7 else 7.0, "smaller")
            else: lot("vacant")
        elif use == "apartments":
            if q < .5 or area < 260: shrink(min(area * .62, 620), 6.6, "smaller")
            elif q < .85:
                m = p.minimum_rotated_rectangle; c = np.array(m.exterior.coords)[:4]; u, v = c[1] - c[0], c[2] - c[1]
                if np.hypot(*u) < np.hypot(*v): c = np.roll(c, -1, 0); u, v = c[1] - c[0], c[2] - c[1]
                n = int(np.clip(np.hypot(*u) // 17, 2, 4)); lu, lv = np.hypot(*u), np.hypot(*v); u, v = u / lu, v / lv; o = c[0]
                for i in range(n):
                    w, d = min(lu / n - 4, 14), min(lv * .8, 11.5); k = o + u * ((i + .5) * lu / n) + v * lv / 2
                    f = Polygon([k - u * w / 2 - v * d / 2, k + u * w / 2 - v * d / 2, k + u * w / 2 + v * d / 2, k - u * w / 2 + v * d / 2])
                    out.append({**r, "g": f, "h": float(rng.uniform(4.0, 4.9)), "use": "house", "act": "split", "seed": float(rng.random()), "yr": int(rng.integers(1938, 1956))})
                stat["-> split into small houses"] += 1
            else: lot("vacant")
        elif use in ("shop", "office", "tower", "diner", "parking", "fuel", "carwash", "cinema"):
            if q < .72: r["use"] = "shop" if use in ("office", "tower", "parking") else use; shrink(min(area * .7, 1100), 5.2, "smaller")
            else: lot("carpark")
        else: shrink(area * .6, min(h, 5.0), "smaller")
    info = dict(cutoff=YEAR, counts=dict(stat), newer_by_use=dict(by), years={str(k): v for k, v in sorted(collections.Counter(r["src"] // 10 * 10 for r in R).items())}, final_use=dict(collections.Counter(r["use"] for r in out)))
    pickle.dump(out, open(CACHE + "/era.pkl", "wb")); json.dump(info, open(OUT + "/era.json", "w"), indent=1); log(json.dumps(info, indent=1))

if __name__ == "__main__": main()
