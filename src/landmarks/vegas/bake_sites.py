#!/usr/bin/env python3
"""Bakes the real footprints of the Vegas landmarks out of tools/mapdata/raw/vegas/{buildings,land}.json into vg_sites.gd.
Run: tools/.venv/bin/python src/landmarks/vegas/bake_sites.py
Rings are metres (x east, z south) from each site's anchor, so every model is built in true orientation with heading 0."""
import json, math, os
from shapely.geometry import Polygon, Point
from shapely.ops import unary_union
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "../../.."))
RAW = ROOT + "/tools/mapdata/raw/vegas/"
O = (36.1147, -115.1728)  # only a working origin
A = math.radians(O[0])
KY = 111132.95 - 559.85 * math.cos(2 * A)
KX = 111412.84 * math.cos(A) - 93.5 * math.cos(3 * A)
# site: (anchor way or (lat, lon), {ring: way id}, extra suppression radius, height of the model)
S = {
 "black_pyramid": (27858544, {"base": 27858544, "tw": 136520124, "te": 136516669, "link": "520122"}, 0),
 "obelisk": (399368723, {"base": 399368723}, 0),
 "castle": (( -240, 1750), {"tw": "859870", "te": "857390"}, 0),
 "skyline": (115661796, {"podium": 115661793, "p28": 115661802, "empire": 115661796, "p35a": 115661805, "p40a": 115661798, "p35b": 115661801,
   "p23": 115661797, "p35c": 115661795, "p40b": 115661799, "p32": 115661791, "p38": 115661792, "chry": 115661807, "p28b": 115661800}, 0),
 "green_cross": (115093734, {"cross": 115093734, "wing": 115095161, "s22": 115095166, "s20": 115095173, "s18": 115095160, "s24": 115095174,
   "s26": 115095167, "s28": 115095172, "s30": 115095169, "podium": 116770006, "corner": "095164"}, 0),
 "gold_y": (27858550, {"tower": 27858550, "podium": 116660358}, 0),
 "gold_annex": (118347176, {"tower": 118347176}, 0),
 "half_eiffel": (27831699, {"legs": 27831699}, 0),
 "paris_hotel": (27831697, {"tower": 27831697, "podium": 33974140, "arc": 114697074, "balloon": 364846544}, 0),
 "chevron": (134921373, {"tower": 134921373, "wa": 134921371, "wb": 134921379}, 0),
 "lake_hotel": (25723909, {"tower": 25723909, "cupola": 114703388, "spa": 25723910}, 0),
 "lake_show": ("w22971030", {"lake": "w22971030"}, 0),
 "twin_slabs": (134795273, {"east": 134795273, "west": 27897905, "podium": "669744", "mid": "809711"}, 0),
 "glass_arcs": (134930092, {"a": 134930092, "b": 134930091, "c": 134930089, "d": 134930090, "e": 134930088, "podium": 52175576}, 0),
 "leaning_pair": (52134834, {"east": 52134834, "west": 52134835}, 0),
 "shard_mall": (52134608, {"base": 52134608, "s1": "113647", "s2": "113646", "s3": "481100"}, 0),
 "slate_tower": (52194829, {"tower": 52194829}, 0),
 "triple_arc": (52175577, {"a": 134932948, "b": 52175577, "c": 134932949}, 0),
 "roman_palace": (134944648, {"palace": 134944648, "aug": 1176928048, "oct": 126267789, "forum": 134949102, "c1": "949101", "c2": "949098", "podium": 115672893}, 0),
 "gold_white_y": (27727143, {"tower": 27727143, "podium": 33957359, "dome": "524187"}, 0),
 "coral_y": (27727145, {"tower": 27727145, "podium": 33959894}, 0),
 "campanile": (43875964, {"tower": 43875964, "palace": "282568"}, 0),
 "canal_y": (30618090, {"tower": 30618090, "u": 111322067}, 0),
 "north_y": (30424125, {"tower": 30424125, "podium": 180584269}, 0),
 "wheel": ((36.117640, -115.168230), {}, 0),
 "bronze_south": (205501268, {"tower": 205501268, "podium": "322055"}, 0),
 "bronze_north": (27910891, {"tower": 27910891, "podium": 135291730}, 0),
 "gold_mirror": (111380664, {"tower": 111380664, "base": 111380666}, 0),
 "crimson": (316303708, {"tower": 316303708, "podium": 972129019}, 0),
 "blue_arc": (134068318, {"tower": 134068318, "podium": 134068317}, 0),
 "led_sphere": (976405284, {"base": 976405284}, 0),
 "big_top": ("448025", {"top": "448025", "base": 135332959, "t1": 135332955, "t2": 135332957, "t3": "332956", "dome": 135448016}, 0),
 "north_needle": (135457469, {"base": 135457469, "hotel": 543641711, "podium": 135456188}, 0),
 "pink_plume": (115766962, {"a": 115766962, "b": 115766957, "podium": 116761428}, 0),
 "black_stadium": (691478555, {"base": 691478555}, 0),
}
def xy(p): return ((p["lon"] - O[1]) * KX, -(p["lat"] - O[0]) * KY)
B, W = {}, {}
for e in json.load(open(RAW + "buildings.json"))["elements"]:
    if e["type"] == "way": g = [e.get("geometry") or []]
    elif e["type"] == "relation": g = [m["geometry"] for m in e.get("members", []) if m.get("role") == "outer" and m.get("geometry")]
    else: continue
    g = [[xy(p) for p in q if p] for q in g if len(q) > 3]
    if g: B[e["id"]] = (max((Polygon(q).buffer(0) for q in g), key=lambda q: q.area), e.get("tags", {}))
for e in json.load(open(RAW + "land.json"))["elements"]:
    if e.get("geometry") and len(e["geometry"]) > 3: W[e["id"]] = Polygon([xy(p) for p in e["geometry"] if p]).buffer(0)
def find(k, near=None):
    if isinstance(k, int) and k in B: return k
    c = [i for i in B if str(i).endswith(str(k)) and -1500 < B[i][0].centroid.x < 1800 and -4000 < B[i][0].centroid.y < 3100]
    assert len(c) == 1, (k, c)
    return c[0]
def poly(k): return W[int(k[1:])] if isinstance(k, str) and k[0] == "w" else B[find(k)][0]
out = ["extends RefCounted", "## Written by bake_sites.py from OpenStreetMap (ODbL). Do not edit. [lat, lon], building ids replaced, rings (x east, z south) from the anchor.", "const SITES := {"]
rep = []
for sid, (an, rings, rad) in S.items():
    if isinstance(an, tuple): ax, ay = an if abs(an[0]) > 90 and an[1] > 0 else xy({"lat": an[0], "lon": an[1]})
    else:
        x0, y0, x1, y1 = poly(an).bounds
        ax, ay = (x0 + x1) / 2, (y0 + y1) / 2
    if sid == "leaning_pair": ax, ay = -169.0, 809.0
    lat, lon = O[0] - ay / KY, O[1] + ax / KX
    rr, polys = {}, []
    for n, k in rings.items():
        p = poly(k)
        polys.append(p) if not (isinstance(k, str) and k[0] == "w") else None
        p = p if p.geom_type == "Polygon" else max(p.geoms, key=lambda q: q.area)
        q = p.simplify(1.2 if p.area > 9000 else 0.5)
        rr[n] = [round(v, 1) for c in list(q.exterior.coords)[:-1] for v in (c[0] - ax, c[1] - ay)]
    u = unary_union(polys).buffer(1.0) if polys else Polygon()
    ids = sorted(i for i, (p, t) in B.items() if u.contains(p.representative_point()) and p.intersection(u).area > 0.6 * p.area)
    out.append('\t"%s": {"at": [%.6f, %.6f], "osm": %s, "rings": {' % (sid, lat, lon, ids))
    out += ['\t\t"%s": %s,' % (n, r) for n, r in rr.items()]
    out.append("\t}},")
    rep.append("%-14s x %6.0f z %6.0f  ids %3d  rings %s" % (sid, ax, ay, len(ids), {n: len(r) // 2 for n, r in rr.items()}))
out.append("}")
# --- spots for signs, chapels, motels and the downtown fronts
from shapely.geometry import LineString, box
from shapely.affinity import rotate, translate
from shapely.strtree import STRtree
roads, blvd = [], []
for e in json.load(open(RAW + "roads.json"))["elements"]:
    if e.get("geometry") and e.get("tags", {}).get("highway"):
        q = [xy(p) for p in e["geometry"] if p]
        if len(q) > 1:
            roads.append(LineString(q))
            if "Las Vegas Boulevard" in e["tags"].get("name", ""): blvd.append(LineString(q))
RT, bl = STRtree(roads), list(B)
BT = STRtree([B[i][0] for i in bl])
gone = {i for l in out if '"osm"' in l for i in json.loads(l.split('"osm": ')[1].split("]")[0] + "]")}
PLACES = []
def ll(x, y): return round(O[0] - y / KY, 6), round(O[1] + x / KX, 6)
def rect(x, y, w, d0, d1, h):  # w wide; d0 in front (+z), d1 behind; heading h
    return translate(rotate(box(-w / 2, -d1, w / 2, d0), h, origin=(0, 0)), x, y)
def free(p, gap):
    if any(roads[i].distance(p) < gap for i in RT.query(p.buffer(gap))): return False
    return not any(BT.geometries[i].intersects(p) for i in BT.query(p)) and all(abs(q[1] - p.centroid.x) + abs(q[2] - p.centroid.y) > 60 for q in PLACES)
def along(y):  # boulevard point and direction (northbound) at a given z
    best = None
    for l in blvd:
        c = l.coords
        for a, b in zip(c, c[1:]):
            if min(a[1], b[1]) <= y <= max(a[1], b[1]) and abs(a[1] - b[1]) > 1:
                t = (y - a[1]) / (b[1] - a[1]); x = a[0] + t * (b[0] - a[0])
                d = (b[0] - a[0], b[1] - a[1]); n = math.hypot(*d); d = (d[0] / n, d[1] / n)
                if d[1] > 0: d = (-d[0], -d[1])
                if best is None or x < best[0]: best = (x, d)
    return best
def spot(pid, y0, side, w, front, back, facing, step=6):
    """facing 'road': front to the boulevard; 'along': faces up and down it."""
    for k in range(120):
        y = y0 - (k + 1) // 2 * step * (1 if k % 2 else -1)
        a = along(y)
        if not a: continue
        x, d = a
        r = (-d[1] * side, d[0] * side)
        for off in range(16, 74, 3):
            px, py = x + r[0] * off, y + r[1] * off
            h = math.degrees(math.atan2(d[0], -d[1])) if facing == "along" else math.degrees(math.atan2(r[0], -r[1]))
            if free(rect(px, py, w, front, back, h), 11.0):
                PLACES.append([pid, px, py, h % 360]); return
    print("no room for", pid)
u = (0.8837, 0.4681)
taken = []
for row, ids, sx in (("A", ["f_nugget_rush", "f_silver_mule", "f_gold_pan", "f_comet_club", "f_queen_of_night"], 1), ("B", ["f_prairie_star", "f_mint_julep", "f_lucky_lantern", "f_boxcar", "f_four_aces"], -1)):
    W = {"f_nugget_rush": 40, "f_silver_mule": 30, "f_gold_pan": 36, "f_comet_club": 32, "f_queen_of_night": 36, "f_prairie_star": 34, "f_mint_julep": 34, "f_lucky_lantern": 28, "f_boxcar": 38, "f_four_aces": 32}
    s0 = 34.0
    for pid in ids:
        c = s0 + W[pid] / 2; s0 += W[pid] + 0.6
        n = (u[1] * sx, -u[0] * sx)
        px, py = 2886 - u[0] * c + n[0] * 14, -6054 - u[1] * c + n[1] * 14
        h = math.degrees(math.atan2(n[0], -n[1])) % 360
        PLACES.append([pid, px, py, h])
        p = rect(px, py, W[pid], 5, 34, h)
        taken += [bl[i] for i in BT.query(p) if BT.geometries[i].intersection(p).area > 0.12 * min(p.area, BT.geometries[i].area)]
PLACES.append(["neon_figure", 2886 - u[0] * 224 + u[1] * 7.5, -6054 - u[1] * 224 - u[0] * 7.5, 298.0])
PLACES.append(["welcome", -4.0, (O[0] - 36.08205) * KY, 0.0])
spot("pylon_starburst", -2330, 1, 26, 2, 2, "along"); spot("pylon_domes", -1960, -1, 24, 2, 2, "along"); spot("pylon_cascade", -2900, 1, 26, 2, 2, "along"); spot("pylon_paddle", -4350, -1, 22, 2, 2, "along")
spot("chapel_steeple", -3960, -1, 22, 4, 17, "road"); spot("chapel_drive_in", -4560, 1, 32, 3, 13, "road")
spot("motel_arrow", -3800, 1, 13, 1, 1, "along"); spot("motel_diver", -4200, 1, 9, 1, 1, "along"); spot("motel_atomic", -4800, -1, 11, 1, 1, "along")
spot("parking_helix", -5200, -1, 31, 15.5, 15.5, "along")
out.append("## Signs, chapels and downtown fronts: [id, lat, lon, heading]. DOWNTOWN_OSM: buildings the fronts stand on.")
out.append("const PLACES := [")
out += ["\t%s," % json.dumps([q[0], *ll(q[1], q[2]), round(q[3], 1)]) for q in PLACES]
out.append("]")
out.append("const DOWNTOWN_OSM := %s" % sorted(set(taken) - gone))
rep += ["%-18s x %6.0f z %6.0f heading %5.1f" % tuple(q) for q in PLACES] + ["downtown ids %d" % len(set(taken))]
open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "vg_sites.gd"), "w").write("\n".join(out) + "\n")
print("\n".join(rep))
