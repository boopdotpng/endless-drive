"""Las Vegas config for build_city.py (fields are described in city_manhattan.py). Run it through vegas/build.py."""
import os, pickle, re, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import common as co

ORIGIN = (co.LON0, co.LAT0)
BBOX = (*co.unproj(co.GRID[0] + 64, co.GRID[1] + co.GRID[3] - 64), *co.unproj(co.GRID[0] + co.GRID[2] - 64, co.GRID[1] + 64))
GRID = co.GRID
ELEV = ((), ())                                # vegas/build.py reads the tiles itself
ROADS, WATER = "roads.json", "land.json"       # in CACHE/raw, written by prepare.py
CORE = [ORIGIN]
CORE_BOX = BBOX
EXTRA_WATER, FAR, BRIDGES = [], [], {}
DROP = re.compile(r"(?!)")
def drop_way(t, lon, lat): return False
def load_buildings(proj, raw):
    """[(footprint, height, year)] of what stands on the ground, for street widths."""
    return [(b["g"], b["h"], b["year"]) for b in pickle.load(open(co.CACHE + "/solids.pkl", "rb")) if b["y0"] < 3 and b["kind"] != "roof"]

_replaced = []
def solids(proj, D):
    """Footprints that hand-made models replace: collision without a mesh."""
    import numpy as np, shapely
    f = co.CACHE + "/replaced.pkl"; G = pickle.load(open(f, "rb")) if os.path.exists(f) else []; X = D["X"]
    R = shapely.STRtree([shapely.LineString(X[w["s"]]).buffer(w["hw"] + 1.0) for w in D["ways"]]); out = []       # real streets run through some of them
    for g in G: r = shapely.union_all(R.geometries[R.query(g, predicate="intersects")]); out += [p for p in shapely.get_parts(shapely.difference(g, r, grid_size=.005)) if p.geom_type == "Polygon" and p.area > 14]
    return out

ZONES = [  # (lon, lat), radius m, neon sign density, video screen density
    ((-115.1430, 36.1702), 420, .95, .10), ((-115.1390, 36.1680), 500, .7, 0), ((-115.1725, 36.1030), 700, .7, .16), ((-115.1722, 36.1150), 900, .8, .20),
    ((-115.1690, 36.1260), 800, .6, .14), ((-115.1600, 36.1380), 800, .55, .08), ((-115.1540, 36.1490), 700, .75, .02), ((-115.1500, 36.1580), 700, .6, .01)]
STRUCTURES, CROWNS, EXTRA_LAND = {}, [], []
FAR_BOX, FAR_STEP = (0, 0, 1, 1), 1000.0
def far_height(x, z, k): return 5.0, 1975
def _at(x, z, a): return (*co.unproj(x, z), a)
PLACES = {  # map metres and heading in degrees clockwise from north; snapped to the nearest lane when loaded
    "desert": _at(-1845, 20500, 30), "reveal": _at(-820, 17950, 5), "summit": _at(-7230, 28000, 47), "jean": _at(-14150, 37350, 40), "dry_lake": _at(-10400, 31400, 48), "old_road": _at(-5000, 25800, 42), "edge": _at(-715, 10500, 0),
    "welcome": _at(20, 3730, 0), "strip": _at(20, 1150, 0), "bellagio": _at(30, 250, 0), "north_strip": _at(560, -1900, 25), "strat": _at(1350, -3150, 25), "chapels": _at(1980, -4350, 28), "naked_city": _at(1300, -3950, 0),
    "fremont": _at(2420, -6310, 115), "fremont_east": _at(3080, -5990, 295), "downtown": _at(2650, -5700, 28), "freeway": _at(-700, 1500, 0), "airport": _at(1900, 1700, 0)}
SPAWN = "desert"
HOME = _at(20, 1150, 0)[:2]
ATTRIBUTION = ["Map data (c) OpenStreetMap contributors, ODbL 1.0", "Terrain Tiles: AWS Open Data (Mapzen), including USGS 3DEP and SRTM"]
