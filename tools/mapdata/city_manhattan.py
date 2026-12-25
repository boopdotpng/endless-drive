"""Manhattan config for build_city.py. A new city copies this file as city_<name>.py."""
import json, math, os, re
from shapely.geometry import Polygon

ORIGIN = (-73.9855, 40.7580)                  # lon, lat of map (0, 0)
BBOX = (-74.030, 40.690, -73.895, 40.890)     # west, south, east, north of the OSM extract
GRID = (-5120.0, -15360.0, 13312, 23552)      # terrain grid: x, z of the corner, width, depth (multiples of 256)
ELEV = ((1205, 1206, 1207), (1537, 1538, 1539, 1540))   # zoom 12 terrarium tiles in raw/elev
ROADS, WATER = "roads.json", "water.json"     # files in raw/
CORE = [(-73.9855, 40.7580), (-73.9240, 40.7930), (-73.9485, 40.7620), (-73.9205, 40.7985)]  # land masses with every road kept
CORE_BOX = None                               # or lon0, lat0, lon1, lat1 for a city without a coast
EXTRA_WATER = [[(3586, -13990), (5120, -13425), (5250, -14800), (3650, -14800)]]   # map m: the coast extract stops short here
FAR = [  # far bridge ends that get real streets: lon, lat, radius
    (-73.9880, 40.6965, 620), (-73.9862, 40.6965, 620), (-73.9585, 40.7108, 620), (-73.9400, 40.7492, 560),
    (-73.9185, 40.7700, 620), (-73.9290, 40.8030, 560), (-73.9275, 40.8070, 560), (-73.9310, 40.8130, 520),
    (-73.9285, 40.8190, 520), (-73.9270, 40.8285, 520), (-73.9220, 40.8455, 800), (-73.9080, 40.8625, 520),
    (-73.9085, 40.8750, 520), (-73.9150, 40.8840, 950), (-73.9690, 40.8540, 900), (-73.9420, 40.7625, 600)]
DROP = re.compile(r"Brooklyn.Battery|Holland Tunnel|Lincoln Tunnel|Queens.Midtown|Lower Level|1st Avenue Tunnel|Park Avenue Tunnel|New Jersey Turnpike|Hugh L")
BRIDGES = {  # name: (pattern, lon, lat of mid-channel, deck height over water, half length held at that height)
    "brooklyn": (r"^Brooklyn Bridge", -73.99687, 40.70611, 41, 110),
    "manhattan": (r"^Manhattan Bridge", -73.9908, 40.7072, 41, 110),
    "williamsburg": (r"^Williamsburg Bridge", -73.97203, 40.71354, 41, 110),
    "queensboro": (r"^Queensboro Bridge|^Ed Koch", -73.9545, 40.7570, 39, 330),
    "rfk": (r"Triborough|Robert F. Kennedy B", -73.92672, 40.77970, 43, 120),
    "rfk_harlem": (r"Triborough|Robert F. Kennedy B", -73.92793, 40.80039, 16, 50),
    "willis": (r"^Willis Avenue Bridge|^Willis", -73.92914, 40.80336, 9, 40),
    "third": (r"^Third Avenue Bridge", -73.93244, 40.80759, 9, 40),
    "madison": (r"^Madison Avenue Bridge", -73.93314, 40.81414, 9, 40),
    "145th": (r"^145th Street Bridge", -73.93304, 40.81951, 9, 40),
    "macombs": (r"^Macombs Dam Bridge", -73.93379, 40.82811, 11, 50),
    "hamilton": (r"^Alexander Hamilton|Hamilton Bridge", -73.9285, 40.8455, 32, 80),
    "washington": (r"^Washington Bridge", -73.9275, 40.8470, 36, 80),
    "university": (r"^University Heights Bridge", -73.91486, 40.86277, 9, 40),
    "gwb": (r"George Washington Bridge", -73.95300, 40.85173, 62, 330),
    "broadway": (r"^Broadway Bridge", -73.9111, 40.8737, 11, 30),
    "henry_hudson": (r"^Henry Hudson Bridge", -73.9222, 40.8778, 40, 60),
    "roosevelt": (r"^Roosevelt Island Bridge", -73.94564, 40.76336, 14, 60),
}

def drop_way(t, lon, lat):
    """Roads that cannot or should not exist: the Battery underpass, the Queensboro upper deck, streets newer than the setting."""
    layer = t.get("layer", "0")
    if t.get("tunnel") in ("yes", "building_passage") and layer.startswith("-") and lat < 40.7100 and abs(lon + 74.0145) < .0042: return True
    # The trade center superblock had no through streets before 2001.
    if math.hypot((lon + 74.0126) * 84300, (lat - 40.7117) * 111000) < 135 and not re.match(r"West St|Church|Vesey|Liberty|West Side|Joe DiM", t.get("name", "")): return True
    if t.get("name", "").startswith("Greenwich St") and 40.7125 < lat < 40.7143: return True
    return layer == "3" and abs(lon + 73.9500) < .018 and abs(lat - 40.7550) < .012

_NYC = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "src", "landmarks", "nyc", "nyc_landmarks.gd")
_replaced = []
def replaced_bins():
    """Building ids (BIN) that src/landmarks/nyc models by hand."""
    if not os.path.exists(_NYC): return set()
    return {int(n) for m in re.findall(r"bins = \[([\d, ]*)\]", open(_NYC).read()) for n in m.split(",") if n.strip()}

def solids(proj, D):
    """Footprints that need collision but no generated mesh. The towers of 1986 stand turned 29 degrees."""
    out = list(D.get("replaced", []))
    for lon, lat, half in ((-74.01330, 40.71220, 31.7), (-74.01328, 40.71112, 31.7), (-74.012065, 40.713417, 24)):
        x, z = proj(lon, lat); c, s = math.cos(math.radians(29)), math.sin(math.radians(29)); out.append(Polygon([(x + half * (a * c - b * s), z + half * (a * s + b * c)) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]))
    return out

def columns(proj):
    """Map x, z of pillars that stand in streets: the elevated railway from src/landmarks/nyc."""
    f = os.path.join(os.path.dirname(_NYC), "placements.json"); out = []
    if not os.path.exists(f): return out
    for q in json.load(open(f)):
        if q["id"] not in ("el_span", "el_station"): continue
        h = math.radians(q["heading"]); fx, fz = math.sin(h), -math.cos(h)
        for s in (-6.4, 6.4): out.append((q["x"] + fx * 7.62 - fz * s, q["z"] + fz * 7.62 + fx * s))
    return out

def load_buildings(proj, raw):
    """[(footprint Polygon in map metres, roof height m, year built or 0)]"""
    out = []; gone = replaced_bins(); _replaced.clear()
    f86 = os.path.join(os.path.dirname(_NYC), "post_1986.json"); later = {q["bin"]: q for q in json.load(open(f86))["buildings"]} if os.path.exists(f86) else {}
    for f in ("bld_0", "bld_25000"):
        for b in json.load(open(f"{raw}/{f}.json")):
            h = float(b.get("height_roof") or 0) * .3048
            if h < 2.5: continue
            yr = int(float(b.get("construction_year") or 0))
            q86 = later.get(int(b.get("bin") or 0))
            if q86 and q86["action"] == "remove": continue
            if q86: h, yr = q86["height"], q86["year"]
            if yr > 1988 and h > 120:         # the setting is about 1986: a mid-century block stands here instead
                h, yr = 45 + (h * 7.13) % 55, 1962
            for poly in b["the_geom"]["coordinates"]:
                p = Polygon([proj(*c) for c in poly[0]], [[proj(*c) for c in r] for r in poly[1:] if len(r) > 3]).buffer(0)
                if p.area < 12: continue
                p = p.simplify(.6)
                if int(b.get("bin") or 0) in gone:
                    if yr <= 1988 and p.geom_type == "Polygon": _replaced.append(p)
                    continue
                for q in (p.geoms if p.geom_type == "MultiPolygon" else [p]):
                    if q.geom_type == "Polygon" and q.area > 12: out.append((q, h, yr))
    return out

# ---- dressing
ZONES = [  # (lon, lat), radius m, neon sign density, video screen density
    ((-73.9857, 40.7575), 420, .95, .5), ((-73.9880, 40.7505), 350, .6, .03), ((-73.9975, 40.7155), 500, .85, .003), ((-73.9985, 40.7300), 600, .45, .001),
    ((-73.9880, 40.7215), 600, .5, .001), ((-73.9470, 40.8095), 600, .5, .004), ((-74.0090, 40.7080), 600, .3, .002), ((-73.9900, 40.7350), 400, .4, .003), ((-73.9680, 40.7610), 500, .35, .002)]
STRUCTURES = {  # bridge = key in BRIDGES; mid = lon, lat of the main span's centre; t runs north or east from there
    "brooklyn": dict(external=True, type="suspension", bridge="brooklyn", mid=(-73.99687, 40.70611), span=486, side=(284, 284), top=84, style="stone", clear=(-520, 520)),
    "manhattan": dict(external=True, type="suspension", bridge="manhattan", mid=(-73.9908, 40.7072), span=448, side=(221, 221), top=98, style="steel", steel="blue", truss=6.0, clear=(-440, 440)),
    "williamsburg": dict(external=True, type="suspension", bridge="williamsburg", mid=(-73.97203, 40.71354), span=488, side=(182, 182), top=102, style="lattice", truss=9.0, clear=(-420, 420)),
    "queensboro": dict(external=True, type="truss", bridge="queensboro", mid=(-73.9545, 40.7568), profile=[(-590, 8), (-456, 36), (-276, 13), (-96, 36), (0, 20), (96, 36), (246, 13), (396, 36), (520, 8)], piers=[(-456, 38), (-96, 38), (96, 38), (396, 38)], steel="tan", bar=.9, step=12.0, reach=650, clear=(-590, 520)),
    "rfk": dict(type="suspension", bridge="rfk", mid=(-73.92672, 40.77970), span=421, side=(210, 210), top=96, style="steel", clear=(-410, 410)),
    "rfk_harlem": dict(type="lift", bridge="rfk_harlem", mid=(-73.92793, 40.80039), span=95, top=64, reach=90, clear=(-50, 50)),
    "gwb": dict(external=True, type="suspension", bridge="gwb", mid=(-73.95300, 40.85173), span=1067, side=(186, 198), top=184, style="lattice", steel="bright", braces=6, reach=600, clear=(-720, 720)),
    "willis": dict(type="truss", bridge="willis", mid=(-73.92914, 40.80336), profile=[(-54, 5), (-22, 13), (22, 13), (54, 5)], reach=60, clear=(-56, 56)),
    "third": dict(type="truss", bridge="third", mid=(-73.93244, 40.80759), profile=[(-46, 4), (0, 12), (46, 4)], reach=60, clear=(-48, 48)),
    "madison": dict(type="truss", bridge="madison", mid=(-73.93314, 40.81414), profile=[(-46, 5), (-16, 11), (16, 11), (46, 5)], reach=60, clear=(-48, 48)),
    "145th": dict(type="truss", bridge="145th", mid=(-73.93304, 40.81951), profile=[(-46, 4), (-14, 12), (14, 12), (46, 4)], reach=60, clear=(-48, 48)),
    "macombs": dict(type="truss", bridge="macombs", mid=(-73.93379, 40.82811), profile=[(-63, 7), (-8, 18), (8, 18), (63, 7)], steel="tan", reach=80, clear=(-65, 65)),
    "university": dict(type="truss", bridge="university", mid=(-73.91486, 40.86277), profile=[(-41, 5), (-6, 13), (6, 13), (41, 5)], reach=60, clear=(-43, 43)),
    "broadway": dict(type="lift", bridge="broadway", mid=(-73.9111, 40.8737), span=66, top=48, reach=60, clear=(-35, 35)),
    "roosevelt": dict(type="lift", bridge="roosevelt", mid=(-73.94564, 40.76336), span=60, top=50, reach=90, clear=(-32, 32)),
    "washington": dict(type="arch", bridge="washington", mid=(-73.9280, 40.8469), arches=[(-160, -5), (5, 160)], reach=160, clear=(-165, 165)),
    "hamilton": dict(type="arch", bridge="hamilton", mid=(-73.9287, 40.8455), arches=[(-85, 85)], reach=120, clear=(-90, 90)),
    "henry_hudson": dict(type="arch", bridge="henry_hudson", mid=(-73.9222, 40.8778), arches=[(-122, 122)], steel="blue", reach=140, clear=(-126, 126)),
}
CROWNS = []                                   # lon, lat, kind, half size, height, unused: simple rooftop signatures (see city_bridges.crown)
EXTRA_LAND = [(-12000, -22000, -3760, 3200), (7580, -22000, 16000, 14000), (5250, -22000, 16000, -14600), (-12000, -22000, 3650, -14600), (-700, 7500, 16000, 14000)]   # x0, z0, x1, z1 map m, scenery only
FAR_BOX, FAR_STEP = (-6500, -17000, 10500, 10500), 125.0
_TOWERS = [(-100, 7100, 650, 110), (3300, 950, 600, 45), (2300, 3900, 500, 40), (1500, -11000, 700, 70), (7000, -8500, 700, 40), (-3700, 2700, 700, 50)]
def far_height(x, z, k):
    """(height, year) for invented buildings: low rows with tower clusters across the rivers."""
    for cx, cz, r, top in _TOWERS:
        f = 1 - math.hypot(x - cx, z - cz) / r
        if f > 0 and k > .55: return 20 + top * f * (.35 + .65 * ((k * 7.3) % 1)), 1968
    return 8 + 10 * k + (18 if k > .93 else 0), 1925 if k < .8 else 1965
PLACES = {  # lon, lat, heading in degrees clockwise from north
    "brooklyn_bridge": (-73.99290, 40.70265, 325), "fidi": (-74.01090, 40.70690, 300), "times_square": (-73.98405, 40.75985, 209), "central_park": (-73.97930, 40.77080, 30),
    "harlem_river": (-73.93400, 40.80690, 60), "macombs": (-73.93480, 40.82830, 70), "washington_heights": (-73.93900, 40.84900, 30), "gwb": (-73.96300, 40.85380, 105), "manhattan_bridge": (-73.98900, 40.70350, 335),
    "queensboro": (-73.95000, 40.75500, 300), "chinatown": (-73.99750, 40.71560, 30), "fdr": (-73.97200, 40.74200, 20), "uptown_bronx": (-73.90900, 40.87500, 30), "williamsburg": (-73.96700, 40.71220, 300)}
SPAWN = "brooklyn_bridge"
HOME = (-74.0093, 40.7075)                    # a street the reachability test starts from (Wall Street area)
ATTRIBUTION = ["Map data (c) OpenStreetMap contributors, ODbL 1.0", "Building footprints: NYC Open Data, City of New York", "Terrain Tiles: AWS Open Data (Mapzen), including USGS 3DEP and SRTM"]
