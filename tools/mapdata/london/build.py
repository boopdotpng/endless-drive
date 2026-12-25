#!/usr/bin/env python
"""Bakes Central London through build_city.py with UK left-hand traffic, River Thames, and London architectural dressing.
Usage: tools/.venv/bin/python tools/mapdata/london/build.py [net] [heights] [geo]"""
import inspect, json, math, os, pickle, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "..")]
os.environ["CITY"] = "london"

import numpy as np
import shapely
from shapely import STRtree
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import unary_union
import build_city as bc

RAW_LONDON = os.path.join(bc.RAW, "london")

# ------------------------------------------------------------------ landmarks suppressed from generic OSM buildings
# (id, lon, lat, heading_deg, half_x, half_z, osm_ids)
# Matches src/landmarks/london/london_landmarks.gd footprints so zero z-fighting occurs!
LANDMARKS = [
    ("palace_westminster", -0.12465, 51.49940,   6.3,  56.0, 150.0, {123557148}),
    ("tower_bridge",       -0.07533, 51.50550,  22.7,  18.0, 125.0, set()),
    ("the_shard",          -0.08644, 51.50441, 127.2,  46.0,  36.0, {31110737}),
    ("gherkin",            -0.08033, 51.51448, 325.0,  32.0,  32.0, {4959489}),
    ("london_eye",         -0.11968, 51.50334,   7.3,  20.0,  74.0, {204068874}),
    ("st_pauls",           -0.09848, 51.51377, 253.2,  82.0,  48.0, {369161987}),
    ("trafalgar_square",   -0.12793, 51.50776, 254.5,  22.0,  22.0, {150920358}),
    ("piccadilly_lights",  -0.13455, 51.51035, 222.0,  22.0,  20.0, {153661809, 583928480}),
    ("walkie_talkie",      -0.08354, 51.51125,  99.7,  34.0,  38.0, {201247295}),
    ("cheesegrater",       -0.08229, 51.51387, 179.7,  32.0,  28.0, {309413981}),
    ("buckingham_palace",  -0.14245, 51.50135,  56.5,  64.0,  62.0, set()),
]

# ------------------------------------------------------------------ Thames channel & water bodies
THAMES_CL = [
    (-0.1310, 51.4830), (-0.1270, 51.4876), (-0.1246, 51.4912), (-0.1230, 51.4946),
    (-0.1225, 51.4978), (-0.1219, 51.5008), (-0.1210, 51.5034), (-0.1196, 51.5055),
    (-0.1168, 51.5076), (-0.1125, 51.5094), (-0.1070, 51.5098), (-0.1010, 51.5096),
    (-0.0942, 51.5089), (-0.0877, 51.5081), (-0.0815, 51.5068), (-0.0753, 51.5055),
    (-0.0702, 51.5030), (-0.0640, 51.5015), (-0.0590, 51.5010),
]

def build_thames_water():
    """Reconstruct the exact River Thames channel + connected docks from OSM roads, buildings, and water ways."""
    R = json.load(open(os.path.join(RAW_LONDON, "roads.json")))["elements"]
    B = json.load(open(os.path.join(RAW_LONDON, "buildings.json")))["elements"]
    L = json.load(open(os.path.join(RAW_LONDON, "land.json")))["elements"]

    cl = LineString([bc.proj(lo, la) for lo, la in THAMES_CL])
    corridor = cl.buffer(225.0)

    # Protect Palace of Westminster & County Hall embankment edges explicitly (they are OSM relations)
    palace_box = Polygon([bc.proj(-0.1255, 51.4980), bc.proj(-0.12355, 51.4980),
                          bc.proj(-0.12355, 51.5008), bc.proj(-0.1255, 51.5008)])
    county_box = Polygon([bc.proj(-0.1198, 51.5010), bc.proj(-0.1178, 51.5010),
                          bc.proj(-0.1178, 51.5031), bc.proj(-0.1198, 51.5031)])
    obs = [palace_box.buffer(4.0), county_box.buffer(4.0)]

    non_br_roads = []
    for e in R:
        t = e["tags"]
        ln = LineString([bc.proj(g["lon"], g["lat"]) for g in e["geometry"]])
        if t.get("bridge", "no") != "no" or t.get("tunnel") in ("yes", "building_passage"):
            continue
        if ln.intersects(cl.buffer(25.0)):
            continue
        if ln.intersects(corridor):
            obs.append(ln.buffer(11.0))
            non_br_roads.append(ln.buffer(6.5))

    for e in B:
        if e["type"] != "way" or len(e.get("geometry", [])) < 4:
            continue
        pts = [bc.proj(g["lon"], g["lat"]) for g in e["geometry"]]
        p = Polygon(pts).buffer(0)
        if p.area < 30 or not p.intersects(corridor):
            continue
        if p.intersects(cl.buffer(35.0)):
            continue
        obs.append(p.buffer(6.5))

    raw_river = corridor.difference(unary_union(obs))
    parts = [g for g in (raw_river.geoms if raw_river.geom_type == "MultiPolygon" else [raw_river])
             if g.intersects(cl) and g.area > 10000]
    thames = unary_union(parts).buffer(-18, quad_segs=4).buffer(21, quad_segs=4).buffer(-3, quad_segs=4)
    if non_br_roads:
        thames = thames.difference(unary_union(non_br_roads))
    parts = [g for g in (thames.geoms if thames.geom_type == "MultiPolygon" else [thames]) if g.intersects(cl)]
    thames = Polygon(max(parts, key=lambda g: g.area).exterior).simplify(4.0)

    # Also include St Katharine Docks / Shadwell Basin / Wapping basins (near sea level!)
    waters = [list(thames.exterior.coords)]
    for e in L:
        if e["type"] != "way" or len(e.get("geometry", [])) < 4:
            continue
        t = e.get("tags", {})
        if t.get("natural") == "water" and t.get("water") in ("basin", "dock", None):
            pts = [bc.proj(g["lon"], g["lat"]) for g in e["geometry"]]
            p = Polygon(pts).buffer(0)
            # Only dock basins in East London near Thames (x > 2500) so elevated park ponds don't sink to y=0
            if p.area > 2500 and p.centroid.x > 2200 and p.centroid.y > -600:
                waters.append(list(p.exterior.coords))
    bc.log("Thames polygon km2 %.2f, extra dock basins %d" % (thames.area / 1e6, len(waters) - 1))
    return waters, thames, cl

# ------------------------------------------------------------------ London basin topography
# Spot elevations (lon, lat, height_m above Thames water level y=0)
SPOT_ELEV = [
    # Thames embankments (4.5m above mean river level)
    (-0.125, 51.490, 4.6), (-0.124, 51.496, 4.6), (-0.124, 51.501, 4.6), (-0.120, 51.503, 4.6),
    (-0.122, 51.506, 4.8), (-0.116, 51.509, 4.8), (-0.109, 51.511, 5.0), (-0.104, 51.511, 5.0),
    (-0.095, 51.510, 5.0), (-0.088, 51.509, 5.0), (-0.077, 51.508, 5.0), (-0.070, 51.505, 4.8),
    # South Bank & Southwark & Lambeth (low flat Thames floodplain 4.8-7m)
    (-0.118, 51.502, 5.0), (-0.114, 51.504, 5.2), (-0.106, 51.506, 5.2), (-0.098, 51.506, 5.2),
    (-0.090, 51.505, 5.4), (-0.086, 51.504, 5.6), (-0.079, 51.503, 5.4), (-0.072, 51.500, 5.2),
    (-0.120, 51.494, 5.4), (-0.110, 51.496, 6.2), (-0.100, 51.496, 6.8), (-0.088, 51.495, 6.4),
    (-0.075, 51.495, 5.8), (-0.145, 51.494, 6.5),
    # Westminster / St James's / Buckingham / Whitehall
    (-0.127, 51.501, 5.5), (-0.134, 51.501, 6.0), (-0.142, 51.501, 7.5), (-0.128, 51.508, 9.5),
    (-0.135, 51.507, 12.0), (-0.149, 51.503, 14.0), (-0.158, 51.504, 15.0),
    # West End: Piccadilly, Soho, Mayfair, Oxford St, Regent St, Bloomsbury, Holborn
    (-0.135, 51.510, 14.5), (-0.142, 51.511, 17.5), (-0.150, 51.512, 20.0), (-0.158, 51.515, 22.0),
    (-0.142, 51.516, 21.0), (-0.132, 51.516, 20.5), (-0.124, 51.515, 19.0), (-0.127, 51.521, 24.0),
    (-0.140, 51.522, 25.0), (-0.155, 51.522, 24.0), (-0.116, 51.518, 20.0), (-0.112, 51.523, 22.0),
    # City of London: Ludgate Hill, St Paul's, Bank, Bishopsgate, Clerkenwell, Shoreditch
    (-0.108, 51.514, 14.0), (-0.098, 51.514, 16.5), (-0.089, 51.514, 14.5), (-0.082, 51.514, 15.5),
    (-0.076, 51.513, 13.0), (-0.070, 51.514, 11.5), (-0.080, 51.521, 16.0), (-0.095, 51.522, 18.5),
    (-0.105, 51.522, 19.5), (-0.070, 51.521, 13.5),
]

def london_heights(land):
    """Smooth Central London elevation grid (m above Thames water y=0)."""
    C = 32.0
    k = int(C / bc.STEP)
    xs = bc.GX0 + C * np.arange((bc.GNX - 1) // k + 1)
    zs = bc.GZ0 + C * np.arange((bc.GNZ - 1) // k + 1)
    XX, ZZ = np.meshgrid(xs, zs)
    P = np.stack([XX.ravel(), ZZ.ravel()], 1)
    X = np.array([bc.proj(lo, la) for lo, la, _ in SPOT_ELEV])
    Y = np.array([v for _, _, v in SPOT_ELEV])

    # Multi-scale Gaussian RBF interpolation (fast & super smooth)
    g = np.zeros(len(P))
    at = np.zeros(len(X))
    for s in (2200.0, 1000.0, 480.0, 240.0):
        r = Y - at
        eps = 1e-6 if s > 1500 else 0.25
        w_p = np.exp(-((P[:, None] - X[None]) ** 2).sum(2) / (2 * s * s))
        g += (w_p @ r) / (w_p.sum(1) + eps)
        w_x = np.exp(-((X[:, None] - X[None]) ** 2).sum(2) / (2 * s * s))
        at += (w_x @ r) / (w_x.sum(1) + eps)

    h = np.clip(g.reshape(XX.shape), 4.5, 32.0)
    h = bc.gauss(h, 1.8)
    h = bc.gauss(bc.upsample(h, k), 2.5)
    return h.astype(np.float64)

# ------------------------------------------------------------------ buildings preprocessing
def parse_m(val):
    if not val:
        return 0.0
    m = re.match(r"\s*([0-9]+(?:\.[0-9]+)?)", str(val))
    return float(m.group(1)) if m else 0.0

def default_height(cx, cz, area, t):
    """Realistic Central London building height when OSM omits height/levels."""
    # District-aware: City of London financial core vs Georgian/Victorian West End vs Southwark
    r = math.sin(cx * 0.137 + cz * 0.293) * 43758.5453
    r = r - math.floor(r)
    btype = t.get("building", "yes")
    if btype in ("garage", "shed", "kiosk", "hut", "toilets", "pavilion"):
        return 4.0 + 2.0 * r
    if btype in ("church", "cathedral"):
        return 22.0 + 8.0 * r
    # City of London (east of St Paul's, north of Thames)
    if cx > 1300 and cz < 100 and area > 350:
        return 24.0 + 18.0 * r + (14.0 if area > 1200 else 0.0)
    # Westminster / Mayfair / Soho / Regent St / Strand / Bloomsbury (Georgian & Victorian terraces)
    if cx < 1300 and cz < 700:
        return 16.0 + 8.5 * r + (4.0 if area > 900 else 0.0)
    # Southwark / Lambeth / Bermondsey
    return 14.0 + 8.0 * r + (5.0 if area > 1000 else 0.0)

def year_of(cx, cz, h, t):
    """Assign architectural era so CityMaterials.facade() gives historic stone/brick vs modern City glass."""
    btype = t.get("building", "yes")
    # Tall modern towers in City & Southwark -> glass curtain wall
    if h > 55.0:
        return 2005
    if cx > 1400 and cz < 100 and h > 30.0:
        return 1988
    if btype in ("office", "commercial") and h > 34.0 and cx > 900:
        return 1978
    # Classic London Georgian / Victorian masonry & brick!
    return 1910

def prepare_buildings(thames):
    """Parse OSM buildings.json cleanly (merging building:part heights, suppressing hand-modeled landmarks)."""
    raw = json.load(open(os.path.join(RAW_LONDON, "buildings.json")))["elements"]

    # Build rotated suppression polygons for every hand-modeled landmark
    lm_polys = []
    lm_osm = set()
    for lid, lon, lat, hdg, hx, hz, oids in LANDMARKS:
        lm_osm |= oids
        cx, cz = bc.proj(lon, lat)
        a = math.radians(hdg)
        # Model frame: -Z is heading (sin a, -cos a), +X is right (cos a, sin a)
        rx, rz = math.cos(a), math.sin(a)
        bx, bz = -math.sin(a), math.cos(a)
        pts = [(cx + sx * hx * rx + sz * hz * bx, cz + sx * hx * rz + sz * hz * bz)
               for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        lm_polys.append((lid, Polygon(pts)))
    lm_union = unary_union([p for _, p in lm_polys])

    main_blds = []
    part_blds = []
    for e in raw:
        if e["type"] != "way" or len(e.get("geometry", [])) < 4:
            continue
        t = e.get("tags", {})
        if t.get("building") in ("roof", "bridge", "houseboat", "boat", "ruins") or t.get("man_made") == "pier":
            continue
        pts = [bc.proj(g["lon"], g["lat"]) for g in e["geometry"]]
        p = Polygon(pts).buffer(0)
        if p.is_empty or p.area < 16.0:
            continue
        if p.geom_type == "MultiPolygon":
            p = max(p.geoms, key=lambda g: g.area)
        if p.geom_type != "Polygon" or p.area < 16.0:
            continue
        h = parse_m(t.get("height"))
        if h <= 0.0:
            lv = parse_m(t.get("building:levels"))
            if lv > 0.0:
                h = lv * 3.55 + 1.2
        if "building" in t:
            main_blds.append((e["id"], p, h, t))
        elif "building:part" in t and t.get("building:part") != "roof":
            part_blds.append((e["id"], p, h, t))

    # Upgrade main building heights from enclosed building:part heights (e.g. tall towers tagged on parts)
    if part_blds and main_blds:
        ptree = STRtree([b[1] for b in part_blds])
        upgraded = []
        for eid, p, h, t in main_blds:
            hits = ptree.query(p, predicate="intersects")
            for k in hits:
                ph = part_blds[k][2]
                if ph > h and part_blds[k][1].representative_point().within(p.buffer(1.0)):
                    h = ph
            upgraded.append((eid, p, h, t))
        main_blds = upgraded

    # Also keep building:parts that don't sit on top of any main building (e.g. relation buildings like Somerset House)
    if main_blds and part_blds:
        mtree = STRtree([b[1] for b in main_blds])
        for eid, p, h, t in part_blds:
            if p.area < 45.0:
                continue
            if not len(mtree.query(p.representative_point(), predicate="intersects")):
                main_blds.append((eid, p, h, t))

    out = []
    replaced = []
    for eid, p, h, t in main_blds:
        if thames.contains(p.representative_point()):
            continue
        if eid in lm_osm or lm_union.intersects(p.representative_point()):
            if p.area > 30:
                replaced.append(p.simplify(0.6))
            continue
        cx, cz = p.centroid.x, p.centroid.y
        if h < 3.5:
            h = default_height(cx, cz, p.area, t)
        h = min(h, 290.0)
        yr = year_of(cx, cz, h, t)
        out.append((p.simplify(0.45), h, yr))

    # Add solid collision footprints for our relation-based landmarks (Palace of Westminster, Buckingham Palace)
    for lid, poly in lm_polys:
        if lid in ("palace_westminster", "buckingham_palace"):
            replaced.append(poly)

    os.makedirs(bc.CACHE, exist_ok=True)
    pickle.dump({"bld": out, "replaced": replaced}, open(bc.CACHE + "/bld.pkl", "wb"))
    bc.log("prepared London buildings:", len(out), "replaced landmark footprints:", len(replaced))

# ------------------------------------------------------------------ London 1986 neon sign atlas
LONDON_SIGNS = [
    "SOHO JAZZ", "WEST END", "THEATRE ROYAL", "PICCADILLY", "VINYL & CO", "THE CROWN",
    "FISH & CHIPS", "NIGHT BUS", "CAFE ROUGE", "RECORD BAR", "LATE CINEMA", "TEA ROOMS",
    "PUB & GRILL", "THE LANTERN", "ELECTRIC 86", "MOONLIGHT", "CURRY HOUSE", "JAZZ CLUB",
    "REGENT HOTEL", "COVENT CAFE", "OYSTER BAR", "OLD CURIOSITY", "BOOKS & PRINTS", "TAPE DECK",
    "STRAND DINER", "FLEET PRESS", "VELVET LOUNGE", "ARCADE 86", "BAKER & SON", "RED LION",
    "SAVOY CLUB", "MIDNIGHT FM",
]

# ------------------------------------------------------------------ UK left-hand driving patches
def patch_left_hand():
    """Switch city_lanes to UK left-hand driving and city_props to left-hand stop lines & London aesthetic."""
    import city_lanes, city_props, city_mesh as cm

    # 1. Left-hand traffic lanes (exact verified swap used by Tokyo)
    src = inspect.getsource(city_lanes.build_lanes)
    old = "f, r = ids[m // 2:], ids[:m // 2][::-1]"
    new = "f, r = ids[:m // 2], ids[m // 2:][::-1]"
    assert src.count(old) == 1, "city_lanes.build_lanes changed!"
    g = dict(vars(city_lanes))
    exec(src.replace(old, new), g)
    city_lanes.build_lanes = g["build_lanes"]

    # 2. Left-hand stop lines & no NYC rooftop water tanks
    psrc = inspect.getsource(city_props.place)
    psrc = psrc.replace("s + r * (0 if c[\"one\"] else hw / 2)", "s + r * (0 if c[\"one\"] else -hw / 2)")
    # Remove NYC wooden water tanks in London
    psrc = psrc.replace('pr.add("tank",', 'False and pr.add("tank",')
    pg = dict(vars(city_props))
    exec(psrc, pg)
    city_props.place = pg["place"]
    city_props.SIGN_WORDS[:] = LONDON_SIGNS

    # 3. London architectural material palette (Portland limestone, Bath stone, Victorian red & stock brick, City glass)
    cm.TINTS = np.array([
        [0.74, 0.70, 0.62],  # Portland limestone cream
        [0.68, 0.61, 0.50],  # Weathered Bath / York stone
        [0.54, 0.31, 0.23],  # Victorian red / terracotta brick
        [0.58, 0.50, 0.39],  # London stock yellow-buff brick
        [0.46, 0.39, 0.34],  # Soot-darkened Georgian brick
        [0.76, 0.74, 0.68],  # Regent St / Nash cream stucco
        [0.44, 0.43, 0.42],  # Victorian dark slate / granite
    ])
    cm.GLASS = np.array([
        [0.26, 0.35, 0.44],
        [0.20, 0.28, 0.36],
        [0.34, 0.41, 0.46],
        [0.40, 0.43, 0.47],
        [0.18, 0.24, 0.30],
    ])

    # 4. Force regenerate London sign atlas
    os.environ["SIGNS"] = "1"

def stage_net():
    waters, thames, cl = build_thames_water()
    bc.CITY.EXTRA_WATER[:] = waters
    bc.build_heights = london_heights
    prepare_buildings(thames)
    bc.stage_net()
    # Post-process ways: ensure every road segment crossing the Thames is flagged as a bridge (br=True, order>=1)
    # so bridge approaches and mid-river segments never sink into the water!
    D = pickle.load(open(bc.CACHE + "/a.pkl", "rb"))
    fixed = 0
    thames_shrunk = thames.buffer(-3.0)
    for w in D["ways"]:
        ln = LineString([bc.proj(*p) for p in w["pts"]])
        if ln.intersects(thames_shrunk) and not w["br"]:
            w["br"] = True
            w["order"] = max(1, w["order"])
            fixed += 1
    bc.log("tagged %d river-crossing segments as bridges" % fixed)
    pickle.dump(D, open(bc.CACHE + "/a.pkl", "wb"))

def stage_heights():
    bc.stage_heights()

def stage_geo():
    patch_left_hand()
    bc.stage_geo()

if __name__ == "__main__":
    os.makedirs(bc.CACHE, exist_ok=True)
    os.makedirs(bc.OUT, exist_ok=True)
    for s in sys.argv[1:] or ["net", "heights", "geo"]:
        globals()["stage_" + s]()
        bc.log("done", s)
