#!/usr/bin/env python
"""Writes post_1986.json, placements.json and /tmp/nyc_boxes.json (test backdrop).
Run: tools/.venv/bin/python src/landmarks/nyc/tools/make_data.py   Needs /tmp/endless-drive-manhattan/c.pkl for ground heights."""
import json, math, os, pickle, re, sys
import numpy as np
from shapely.geometry import Point, Polygon, LineString
from shapely.strtree import STRtree
R = os.path.abspath(os.path.join(os.path.dirname(__file__), "../../../.."))
OUT = R + "/src/landmarks/nyc/"
LAT0, LON0 = 40.7580, -73.9855
a = math.radians(LAT0); KX = 111412.84 * math.cos(a) - 93.5 * math.cos(3 * a); KZ = 111132.95 - 559.85 * math.cos(2 * a)
P = lambda lon, lat: ((lon - LON0) * KX, -(lat - LAT0) * KZ)
src = open(OUT + "nyc_landmarks.gd").read()
MINE = {int(b) for s in re.findall(r"bins = \[([\d, ]*)\]", src) for b in s.split(",") if b.strip()}

# What stood on the best-known sites in 1986: bin -> (height m, year, note). None = open lot, plaza or rail yard.
KNOWN = {
    1090180: (45, 1930, "low blocks on 57th"), 1090825: (70, 1920, "One Vanderbilt: 1920s offices"), 1035787: (75, 1925, "432 Park: hotel block"), 1088817: (75, 1925, "432 Park: hotel block"),
    1088961: (None, 0, "30 Hudson Yards: open rail yard"), 1091590: (None, 0, "35 Hudson Yards: open rail yard"), 1090274: (12, 1950, "50 Hudson Yards: garages"), 1090122: (12, 1950, "66 Hudson: garages"),
    1089972: (None, 0, "One Manhattan West: open tracks"), 1089694: (None, 0, "Two Manhattan West: open tracks"), 1089411: (None, 0, "10 Hudson Yards: rail yard"),
    1088565: (40, 1960, "One57"), 1090777: (30, 1920, "53 W 53"), 1090184: (45, 1950, "220 CPS: white-brick flats"), 1091887: (25, 1915, "Fifth Avenue shops"), 1089428: (18, 1920, "30 Park Pl"),
    1090832: (30, 1960, "125 Greenwich"), 1087268: (20, 1920, "4 Bryant Park site: low blocks"), 1087485: (None, 0, "8 Spruce: hospital car park"), 1038909: (90, 1930, "Trump World: offices"),
    1086160: (60, 1925, "731 Lexington: department store"), 1090524: (175, 1961, "270 Park: 52-storey black slab, keep a 1961 office tower"), 1090365: (18, 1910, ""), 1091905: (35, 1910, ""),
    1087186: (20, 1920, "Times Building site: low shops"), 1084455: (55, 1925, "Carnegie Hall Tower"), 1085682: (18, 1910, "Conde Nast site"), 1035404: (70, 1925, "383 Madison"),
    1026318: (62, 1956, "Columbus Circle: exhibition hall, 60 m office slab"), 1090179: (None, 0, ""), 1086069: (18, 1910, "Times Square Tower site"), 1076173: (30, 1925, ""),
    1086135: (30, 1920, "Hearst: six-storey base only"), 1087239: (None, 0, "Goldman: landfill"), 1088442: (40, 1920, ""), 1086510: (186, 1986, "landmark wtc_seven"),
    1022661: (57, 1925, ""),
}
def buildings():
    seen = set()
    for f in ("bld_0", "bld_25000"):
        for b in json.load(open(f"{R}/tools/mapdata/raw/{f}.json")):
            if b["bin"] in seen: continue
            seen.add(b["bin"]); h = float(b.get("height_roof") or 0) * .3048
            if h < 2.5: continue
            q = max((Polygon([P(*c) for c in p[0]]).buffer(0) for p in b["the_geom"]["coordinates"]), key=lambda s: s.area)
            yield int(b["bin"]), h, int(float(b.get("construction_year") or 0)), q
B = list(buildings()); print(len(B))

rows = []
for bn, h, yr, q in B:
    if bn in MINE or h < 120: continue
    # Undated towers in the 1986 record are rare: treat undated ones over 120 m as recent, except those that are plainly older plazas.
    if yr and yr < 1987: continue
    c = q.centroid; k = KNOWN.get(bn)
    if yr in (1987,) : t = dict(action="keep", height=round(h, 1), year=yr, note="finished or topping out about 1987")
    elif k and k[0] is None: t = dict(action="remove", height=0, year=0, note=k[2])
    elif k: t = dict(action="replace", height=k[0], year=k[1], note=k[2])
    else:
        # Same lot, prewar bulk: taller on big midtown lots, low elsewhere.
        mid = -2600 < c.y < 1400 and c.x > -900
        t = dict(action="replace", height=round((58 if mid else 38) * (.75 + .5 * ((bn * 7919) % 97) / 96)), year=1926 + bn % 9, note="")
    rows.append(dict(bin=bn, lat=round(LAT0 - c.y / KZ, 6), lon=round(LON0 + c.x / KX, 6), built=yr, was=round(h, 1), **t))
rows.sort(key=lambda r: -r["was"])
json.dump(dict(note="Buildings over 120 m that break the 1986 skyline. replace: extrude the same footprint to height with the given year (drives the masonry style). remove: open lot.", buildings=rows), open(OUT + "post_1986.json", "w"), indent=0)
print("post 1986:", len(rows), {k: sum(r["action"] == k for r in rows) for k in ("replace", "remove", "keep")})

# ------------------------------------------------------------ ground
sys.argv = ["x"]; os.environ["CITY"] = "manhattan"; sys.path.insert(0, R + "/tools/mapdata")
import build_city as bc
D = pickle.load(open("/tmp/endless-drive-manhattan/c.pkl", "rb")); HF = bc.Height(D["H"])
ground = lambda x, z: float(HF(np.array([x]), np.array([z]))[0])

# ------------------------------------------------------------ Times Square signs
FIX = {r["bin"]: r for r in rows}
roads = json.load(open(R + "/tools/mapdata/raw/roads.json"))["elements"]
RL = [LineString([P(g["lon"], g["lat"]) for g in e["geometry"]]) for e in roads if e["tags"].get("name") in ("Broadway", "7th Avenue", "West 42nd Street") and len(e["geometry"]) > 1]
rt = STRtree(RL)
pl = []
def heading(nx, nz): return round((math.degrees(math.atan2(nx, -nz)) + 180) % 360, 1)   # part +Z along (nx, nz): its -Z points the other way
UP = math.radians(29)
uptown = np.array([math.sin(UP), -math.cos(UP)]); east = np.array([math.cos(UP), math.sin(UP)])
c42 = np.array(P(-73.98705, 40.75600))                   # 42nd Street at Times Square
MARQ = ["ts_marquee_admiral", "ts_marquee_paloma", "ts_marquee_regal", "ts_marquee_star"]; MW = dict(zip(MARQ, (14, 12, 16, 11)))
BIG = {"ts_cola": (18, 13), "ts_stereo": (20, 12), "ts_coffee": (12, 16), "ts_film": (22, 10), "ts_airline": (24, 9), "ts_whisky": (10, 17), "ts_painted": (16, 9)}
BL = ["ts_blade_peep", "ts_blade_hotel", "ts_blade_dance", "ts_blade_steak"]
segs = []
own = STRtree([b[3] for b in B])
for bn, h, yr, q in B:
    if bn in MINE: continue
    c = np.array([q.centroid.x, q.centroid.y]) - c42; u, e = float(c @ uptown), float(c @ east)
    square = -20 < u < 420 and -95 < e < 110; deuce = -45 < u < 45 and -300 < e < 20
    if not (square or deuce): continue
    r = FIX.get(bn); hh = r["height"] if r else h
    if r and r["action"] == "remove": continue
    pts = np.array(q.simplify(1.2).exterior.coords); sgn = 1 if q.exterior.is_ccw else -1
    for p0, p1 in zip(pts, pts[1:]):
        d = p1 - p0; l = float(np.hypot(*d))
        if l < 9: continue
        d /= l; n = np.array([d[1], -d[0]]) * sgn; m = (p0 + p1) / 2; look = Point(*(m + n * 13))
        near = [RL[i] for i in rt.query(look.buffer(16)) if RL[i].distance(look) < 15]
        if not near: continue
        ray = LineString([m + n * 1.0, m + n * 11])
        if any(B[i][3].intersects(ray) for i in own.query(ray)): continue
        segs.append((u, e, bn, hh, m, d, n, l, deuce))
segs.sort(key=lambda s: (s[8], s[0], s[1])); k = 0
for u, e, bn, hh, m, d, n, l, deuce in segs:
    hd = heading(*n)
    slots = max(1, int(l // 24)); w = l / slots
    for s in range(slots):
        c = m + d * ((s + .5) / slots - .5) * l + n * .15; k += 1; g = ground(*c)
        fit = [q for q in MARQ if MW[q] < w - 1]
        if fit and (deuce or k % 3 == 0): i = fit[k % len(fit)]
        else: i = BL[k % 4]; c = c + d * (w * .3)
        pl.append(dict(id=i, x=round(float(c[0]), 2), z=round(float(c[1]), 2), y=0.0, heading=hd, bin=bn))
        if deuce and k % 2: continue
        # Spectacular: on the wall when the building is tall enough, on the roof edge otherwise.
        fit = [q for q in BIG if BIG[q][0] < w + 1]
        if not fit: continue
        i = fit[(k * 5) % len(fit)]; bw, bh = BIG[i]; c = m + d * ((s + .5) / slots - .5) * l
        if hh > bh + 24: y = 22 + (k * 13) % max(1, int(min(hh - bh - 22, 26))); c = c + n * .45
        else: y = hh + .4; c = c - n * 2.4
        pl.append(dict(id=i, x=round(float(c[0]), 2), z=round(float(c[1]), 2), y=round(y, 2), heading=hd, bin=bn))
print("signs", len(pl))

# ------------------------------------------------------------ elevated railway
def chain(names, lo, hi):
    """Centre line of an avenue between two latitudes: mean of its carriageways, sampled up the avenue."""
    pts = [];
    for e in roads:
        if e["tags"].get("name") not in names: continue
        ln = LineString([P(g["lon"], g["lat"]) for g in e["geometry"]])
        for t in np.arange(0, ln.length, 4.0): p = ln.interpolate(t); pts.append((p.x, p.y))
    pts = np.array(pts); lat = LAT0 - pts[:, 1] / KZ; pts = pts[(lat > lo) & (lat < hi)]
    if len(pts) < 10: return None
    m = pts.mean(0); ax = np.linalg.svd(pts - m)[2][0]; ax = ax if ax[1] < 0 else -ax; s = (pts - m) @ ax; o = (pts - m) @ np.array([-ax[1], ax[0]])
    grid = np.arange(s.min(), s.max() + 1, 20.0); off = np.array([np.mean(o[np.abs(s - g) < 24]) if (np.abs(s - g) < 24).any() else np.nan for g in grid])
    ok = ~np.isnan(off); off = np.interp(grid, grid[ok], off[ok]); off = np.convolve(np.pad(off, 3, "edge"), np.ones(7) / 7, "valid")
    return LineString(m + ax * grid[:, None] + np.array([-ax[1], ax[0]]) * off[:, None])
SPAN = 15.24
for tag, names, lo, hi, arch, stations in (
        ("broadway_125", ("Broadway",), 40.8128, 40.8205, 40.81585, ()), ("tenth_ave", ("10th Avenue",), 40.8615, 40.8685, None, (40.8648,)),
        ("nagle", ("Nagle Avenue",), 40.8590, 40.8625, None, (40.8606,)), ("broadway_225", ("Broadway",), 40.8690, 40.8735, None, ())):
    ln = chain(names, lo, hi)
    if ln is None: print("no chain", tag); continue
    n = int(ln.length // SPAN); q = [np.array(ln.interpolate(i * SPAN).coords[0]) for i in range(n + 1)]
    lat = lambda p: LAT0 - p[1] / KZ
    g = np.array([ground(*p) for p in q])
    # Level enough for trains: upper envelope of the ground, smoothed to a gentle grade.
    y = np.maximum.accumulate(g - np.arange(n + 1) * SPAN * .02) + np.arange(n + 1) * SPAN * .02; z = np.maximum.accumulate((g - np.arange(n + 1) * SPAN * .02 * 1)[::-1] * 1)[::-1]
    y = np.array([max(g[j] - abs(i - j) * SPAN * .02 for j in range(n + 1)) for i in range(n + 1)])
    skip = set(); cnt = 0
    if arch:
        i = min(range(n + 1), key=lambda j: abs(lat(q[j]) - arch)); a0, a1 = i - 2, i + 2; skip = set(range(a0, a1)); c = (q[a0] + q[a1]) / 2; d = q[a1] - q[a0]
        pl.append(dict(id="el_arch", x=round(c[0], 2), z=round(c[1], 2), y=round(float(y[i]) - ground(*c), 2), heading=round(math.degrees(math.atan2(d[0], -d[1])) % 360, 2), line=tag))
    for i in range(n):
        if i in skip: continue
        c = (q[i] + q[i + 1]) / 2; d = q[i + 1] - q[i]; st = any(abs(lat(c) - s) * KZ < 62 for s in stations)
        pitch = round(math.degrees(math.atan2(y[i + 1] - y[i], SPAN)), 2)
        pl.append(dict(id="el_station" if st else "el_span", x=round(c[0], 2), z=round(c[1], 2), y=round(float(y[i] + y[i + 1]) / 2 - ground(*c), 2), heading=round(math.degrees(math.atan2(d[0], -d[1])) % 360, 2), pitch=pitch, line=tag)); cnt += 1
    print(tag, "length %.0f" % ln.length, "spans", cnt, "rise over street max %.1f" % float((y - g).max()))
json.dump(pl, open(OUT + "placements.json", "w"), separators=(",", ":")); print("placements", len(pl))

boxes = []
for bn, h, yr, q in B:
    if bn in MINE or q.area < 60: continue
    r = FIX.get(bn)
    if r: h = r["height"]
    if h < 22: continue
    rr = q.minimum_rotated_rectangle
    if rr.geom_type != "Polygon": continue
    c = np.array(rr.exterior.coords); u, v = c[1] - c[0], c[2] - c[1]; f = math.sqrt(q.area / max(rr.area, 1))
    boxes.append([round(q.centroid.x, 1), round(q.centroid.y, 1), round(float(np.hypot(*u)) * f, 1), round(float(np.hypot(*v)) * f, 1), round(math.atan2(u[1], u[0]), 3), round(h, 1)])
json.dump(boxes, open("/tmp/nyc_boxes.json", "w")); print("boxes", len(boxes))
