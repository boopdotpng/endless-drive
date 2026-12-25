"""Charlotte config for build_city.py (fields are described in city_manhattan.py). Run it through charlotte/build.py."""
import pickle, re, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import LON0, LAT0, KX, KZ

ORIGIN = (LON0, LAT0)
BBOX = (LON0 - 3056 / KX, LAT0 - 3056 / KZ, LON0 + 3056 / KX, LAT0 + 3056 / KZ)   # wider than the extract, so its edge has ground
GRID = (-3072.0, -3072.0, 6144, 6144)
ELEV = ((1127, 1128), (1618, 1619))
ROADS, WATER = "roads.json", "water.json"
CORE = [(LON0, LAT0)]
CORE_BOX = BBOX
EXTRA_WATER, FAR, BRIDGES = [], [], {}
DROP = re.compile(r"(?!)")                     # nothing: the graph trims itself to what is drivable
SOLIDS = "/tmp/endless-drive-charlotte/solids.pkl"

def drop_way(t, lon, lat):
    """Two places where no smooth grade fits: a ramp 5 m beside the carriageway it duplicates, three levels up, and the
    North Davidson Street bridge, whose ends touch a junction right at the lip of the freeway cut."""
    if t["highway"] == "motorway_link" and t.get("layer") == "2" and abs(lon + 80.83018) < .0004 and abs(lat - 35.22165) < .0004: return True
    return "bridge" in t and not t["highway"].startswith("motorway") and abs(lon - LON0 - 1198 / KX) < .0004 and abs(lat - LAT0 - 172 / KZ) < .0004

def load_buildings(proj, raw):
    """[(footprint, roof height, year)] of everything standing on the ground, for street widths."""
    return [(b["g"], b["h"], 0) for b in pickle.load(open(SOLIDS, "rb"))["solids"] if b["y0"] < 5 and b["g"].geom_type == "Polygon" and b["kind"] != "roof"]

# ---- dressing
ZONES = [  # (lon, lat), radius m, neon sign density, video screen density
    ((LON0, LAT0), 420, .30, .004), ((-80.8460, 35.2305), 300, .35, 0), ((-80.8585, 35.2120), 520, .40, 0), ((-80.8235, 35.2215), 380, .45, 0), ((-80.8300, 35.2370), 420, .40, 0)]
STRUCTURES, CROWNS, EXTRA_LAND = {}, [], []
FAR_BOX, FAR_STEP = (0, 0, 1, 1), 1000.0
def far_height(x, z, k): return 7.0, 1955
def at(x, z, heading): return (LON0 + x / KX, LAT0 - z / KZ, heading)
PLACES = {  # map metres and heading in degrees clockwise from north; snapped to the nearest lane
    "belk_freeway": at(-1660, 273, 92), "independence_square": at(-60, 50, 45), "south_tryon": at(-900, 860, 45), "brookshire": at(620, -775, 135), "i77": at(-2050, 640, 35), "independence": at(1900, 925, 280),
    "stadium": at(-700, 60, 200), "trade_street": at(330, 330, 315), "fourth_ward": at(-60, -420, 45), "south_end": at(-1250, 1290, 45), "dilworth": at(-300, 1700, 0), "elizabeth": at(1900, 1500, 300), "deck": at(-520, 1190, 135), "roof": at(-583, 1226, 20)}
SPAWN = "belk_freeway"
HOME = at(-60, 50, 0)[:2]
ATTRIBUTION = ["Map data (c) OpenStreetMap contributors, ODbL 1.0 (roads, buildings, building parts, rail and parks)", "Terrain Tiles: AWS Open Data (Mapzen), including USGS 3DEP and SRTM"]
_replaced = []                                 # hooks for hand-made landmarks; here build.py leaves the towers out itself
def solids(proj, D):
    """Homes are drawn by the house kit (src/worlds/charlotte/homes.gd); the bake only gives them walls to hit."""
    return [b["g"].simplify(.3) for b in pickle.load(open(SOLIDS, "rb"))["solids"] if b["home"] and not b["mine"] and b["g"].geom_type == "Polygon" and b["g"].area > 20]
