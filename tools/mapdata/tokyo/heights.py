"""Building footprints with checked heights -> bld.pkl; statistics -> data/tokyo/heights.json.
Order of trust: height tag, building parts, storeys, then an estimate from footprint, use, street and neighbourhood."""
import pickle
from collections import Counter
import shapely
from shapely import STRtree
from shapely.geometry import LineString, Point, Polygon
from common import *

STOREY = dict(house=2.9, detached=2.9, residential=3.0, apartments=3.0, office=4.0, commercial=3.8, hotel=3.4, retail=4.2, train_station=5.0, industrial=5.0, warehouse=5.0)
LOW = {"house", "detached", "terrace", "hut", "shed", "garage", "carport", "allotment_house", "greenhouse", "toilets", "guardhouse", "shrine", "temple", "kindergarten"}
SKIP = {"construction", "proposed", "no", "roof", "bridge", "carport", "greenhouse", "ruins", "mechanical_lifts"}
CENTRES = [(139.7005, 35.6595, 700, 1.0), (139.7010, 35.6925, 900, 1.15), (139.7315, 35.6625, 600, .8), (139.7650, 35.6715, 900, 1.0), (139.7655, 35.6815, 900, 1.35), (139.7730, 35.6985, 500, .95),
           (139.7585, 35.6660, 600, 1.0), (139.7480, 35.6680, 700, 1.0), (139.7370, 35.6770, 500, .9), (139.7770, 35.6830, 900, .9), (139.7100, 35.6470, 500, .7), (139.7200, 35.6710, 600, .7), (139.7400, 35.6285, 600, 1.0), (139.7560, 35.6500, 700, .7), (139.6930, 35.6895, 600, 1.4)]

def main():
    E = load("buildings"); geom, meta, parts = [], [], []; why = Counter()
    for e in E:
        t = e["tags"]; b = t.get("building")
        if b in SKIP or t.get("construction") or t.get("proposed") or "construction" in t.get("building:part", ""): why["left out: " + str(b)] += 1; continue
        if t.get("location") == "underground" or (t.get("layer") or "0").startswith("-"): why["left out: underground"] += 1; continue
        if b is None and "building:part" not in t: continue
        outer, inner = rings(e)
        h, lv, mn = fnum(t.get("height")), fnum(t.get("building:levels")), fnum(t.get("min_height")) or 0.0
        if not mn and t.get("building:min_level"): mn = 3.6 * (fnum(t["building:min_level"]) or 0)
        yr = int(fnum((t.get("start_date") or "0").replace("C", "")) or 0)
        if not 1600 < yr < 2030: yr = 0
        for r in outer:
            p = Polygon(r, [i for i in inner if len(i) > 3 and Polygon(r).contains(Point(i[0]))]).buffer(0)
            for q in shapely.get_parts(p):
                if q.geom_type != "Polygon" or q.area < 9: continue
                (parts if b is None else geom).append(q) if b is None else (geom.append(q), meta.append((b, h, lv, yr, t.get("name", ""), mn, e["id"])))
                if b is None: parts[-1] = (q, h, lv, mn, yr, t.get("name", ""))
    n = len(geom); G = np.array(geom, object); area = shapely.area(G); cen = shapely.get_coordinates(shapely.centroid(G)); log("footprints", n, dict(why))
    H = np.zeros(n); how = np.array([""] * n, object); bad = []
    for i, (b, h, lv, yr, nm, mn, oid) in enumerate(meta):
        s = STOREY.get(b, 3.5)
        if h and lv and lv >= 3 and not 2.0 < h / lv < 9.0: bad.append((nm, h, lv)); h = None
        if h and h > 45 and h > 9 * math.sqrt(area[i]) + 25: bad.append((nm, h, lv, "slender")); h = None      # masts and typos
        if h and 2.2 < h < 340: H[i] = h; how[i] = "height"
        elif lv and 0 < lv < 70: H[i] = lv * s + 1.2; how[i] = "levels"
    # Parts describe towers better than their outline does.
    PT = STRtree([p[0] for p in parts]); use = {}; inside = []
    for i, k in zip(*PT.query(G, predicate="intersects")):
        if parts[k][0].representative_point().within(G[i]): use.setdefault(i, []).append(k)
    for i, L in use.items():
        ok = [k for k in L if (parts[k][1] or parts[k][2]) and not (parts[k][1] and parts[k][0].area < 30 and parts[k][1] > 60)]
        if not ok: continue
        cover = shapely.area(shapely.union_all([parts[k][0] for k in ok if parts[k][3] < 5])) / area[i]
        hs = [parts[k][1] or parts[k][2] * 3.7 for k in ok]
        if cover > .6:
            how[i] = "parts"; H[i] = max(hs); base = min(12.0, min(hs))
            inside += [(parts[k][0], hh, meta[i][3] or parts[k][4], parts[k][3], meta[i][6]) for k, hh in zip(ok, hs) if hh > parts[k][3] + 1]
            if cover < .97: inside.append((G[i], base, meta[i][3], 0.0, meta[i][6]))
        elif H[i] == 0 and cover > .25: H[i] = max(hs); how[i] = "parts"
    log("implausible tags", len(bad), bad[:12])
    # Estimates.
    roads = load("roads"); big = STRtree([LineString(pts(e)) for e in roads if e["tags"]["highway"] in ("trunk", "primary", "secondary")]); mid = STRtree([LineString(pts(e)) for e in roads if e["tags"]["highway"] == "tertiary"])
    def near(T, r): i, d = T.query_nearest(G, max_distance=r, return_distance=True, all_matches=False); o = np.full(n, r); o[i[0]] = d; return o
    dm, dt = near(big, 60.0), near(mid, 40.0)
    z = np.zeros(n)
    for lo, la, r, k in CENTRES: x, y = proj(lo, la); z = np.maximum(z, k * np.exp(-((cen[:, 0] - x) ** 2 + (cen[:, 1] - y) ** 2) / (2 * (r * .75) ** 2)))
    east = np.clip((cen[:, 0] - 1700) / 1200, 0, 1) * np.clip((3200 - cen[:, 1]) / 800, 0, 1); z = np.maximum(z, .45 * east)       # the low city is mid-rise nearly everywhere
    u = np.sin(cen[:, 0] * 12.9898 + cen[:, 1] * 78.233) * 43758.5453; u -= np.floor(u)
    front = np.where(dm < 34, 1.0, np.where(dt < 22, .5, 0)); a = np.clip(np.log2(np.maximum(area, 30) / 60), -1, 5)
    fl = 2.1 + .55 * np.clip(a, 0, 3) + front * (1.6 + 1.1 * np.clip(a, 0, 3)) + z * (2.2 + 1.7 * np.clip(a, 0, 4)) + 1.6 * np.clip(a - 3, 0, 2) * (z + front * .5)
    fl *= .72 + .56 * u; est = np.maximum(np.round(fl), 1) * 3.3 + 1.0
    kinds = np.array([m[0] for m in meta], object); low = np.isin(kinds, list(LOW)); est = np.where(low, np.where(area < 160, 4.0 + 3.2 * (u > .35) + 2.6 * (u > .9), 8.0), est)
    est = np.where(kinds == "school", 14.0, est); est = np.where((area > 3500) & (kinds == "yes"), np.minimum(est, 34), est)
    # Neighbours with real data pull the estimate towards local reality.
    known = np.nonzero((H > 0) & (how != "parts"))[0]; KT = STRtree(shapely.points(cen[known])); s = np.zeros(n); w = np.zeros(n)
    q, k = KT.query(shapely.points(cen), predicate="dwithin", distance=140.0); same = known[k] != q; q, k = q[same], known[k[same]]
    ww = np.exp(-((cen[q] - cen[k]) ** 2).sum(1) / (2 * 55 ** 2)) * np.exp(-(np.log2(area[q] / area[k])) ** 2 / 1.2); np.add.at(s, q, ww * np.log(np.clip(H[k], 3, 60) / est[k])); np.add.at(w, q, ww)
    est2 = est * np.exp(np.clip(s / (w + 1.5), -.6, .6)); est2 = np.minimum(est2, 62)
    err = est2[known] / H[known]; lowk = H[known] < 60
    rep = dict(footprints=n, tagged_height=int((how == "height").sum()), from_levels=int((how == "levels").sum()), from_parts=int((how == "parts").sum()), estimated=int((how == "").sum()), left_out=dict(why), implausible_tags=len(bad),
               check_on_tagged_below_60m=dict(n=int(lowk.sum()), median_ratio=round(float(np.median(err[lowk])), 2), within_30pct=round(float(np.mean(np.abs(np.log(err[lowk])) < math.log(1.3))), 2), median_abs_error_m=round(float(np.median(np.abs(est2[known] - H[known])[lowk])), 1)),
               median_m=dict(tagged=round(float(np.median(H[known])), 1), estimated=round(float(np.median(est2[how == ""])), 1)), over_100m=int((H > 100).sum()), over_200m=int((H > 200).sum()))
    H = np.where(how == "", est2, H); json.dump(rep, open(OUT + "/heights.json", "w"), indent=1, ensure_ascii=False); log(json.dumps(rep, ensure_ascii=False))
    out = [(shapely.simplify(G[i], .35), float(H[i]), meta[i][3], 0.0, meta[i][6]) for i in range(n)]
    drop = {i for i in use if how[i] == "parts" and shapely.area(shapely.union_all([parts[k][0] for k in use[i] if (parts[k][1] or parts[k][2]) and parts[k][3] < 5])) / area[i] > .6}
    out = [b for i, b in enumerate(out) if i not in drop] + [(shapely.simplify(p, .35), float(h), y, float(m), o) for p, h, y, m, o in inside]
    out = [(max(shapely.get_parts(b[0]), key=lambda q: q.area), *b[1:]) for b in out if not b[0].is_empty]
    pickle.dump([(p, h, y) for p, h, y, m, nm in out if m == 0 and p.geom_type == "Polygon"], open(CACHE + "/bld.pkl", "wb"))
    pickle.dump([b for b in out if b[0].geom_type == "Polygon"], open(CACHE + "/bld_full.pkl", "wb")); log("written", len(out), "with raised base", sum(b[3] > 0 for b in out))
main()
