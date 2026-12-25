"""Dubai config for build_city.py (fields are described in city_manhattan.py). Run it through dubai/build.py."""
import os, pickle, re, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import LON0, LAT0, CACHE

ORIGIN = (LON0, LAT0)
BBOX = (55.125, 25.065, 55.300, 25.235)
GRID = (-9472.0, -10240.0, 18944, 20480)
ELEV = ((), ())                               # flat: build.py supplies the ground
ROADS, WATER = "roads.json", "land.json"      # in raw/dubai
CORE = [(55.2708, 25.1972)]
CORE_BOX = (55.1190, 25.0590, 55.3060, 25.2410)   # a little more than the extract, for the loops at the ends of the highway
EXTRA_WATER, FAR, BRIDGES = [], [], {}        # build.py cuts the lakes, the Marina and the canal out of the land
DROP = re.compile(r"(?!)")

def drop_way(t, lon, lat):
    """build.py marks the ways it wants: see network()."""
    return not t.get("_keep")

def load_buildings(proj, raw):
    """[(footprint, height, year)] from heights.py. Year only picks the facade style: glass from 1990."""
    return [(b["g"], b["h"], b["yr"]) for b in pickle.load(open(CACHE + "/solids.pkl", "rb"))]

# ---- dressing
ZONES = [((55.1390, 25.0790), 900, .30, .02), ((55.2760, 25.1955), 700, .28, .03), ((55.2800, 25.2170), 700, .25, .02), ((55.1700, 25.0980), 500, .25, .004)]
STRUCTURES, CROWNS, EXTRA_LAND = {}, [], [(-30000, 10240, 30000, 30000), (9472, -30000, 30000, 10240), (5600, -30000, 9472, -10240)]
FAR_BOX, FAR_STEP = (0.0, 0.0, 1.0, 1.0), 10.0     # no invented town: the desert is the desert
def far_height(x, z, k): return 6.0, 2000
PLACES = {  # lon, lat, heading in degrees clockwise from north; build.py snaps each to a lane
    "szr": (55.1700, 25.1005, 47), "marina": (55.1385, 25.0775, 45), "downtown": (55.2716, 25.1925, 60), "jumeirah": (55.2100, 25.1660, 38),
    "difc": (55.2790, 25.2120, 40), "trade_centre": (55.2850, 25.2220, 215), "safa": (55.2440, 25.1790, 40), "lake": (55.27215, 25.1944, 90), "fog": (55.2560, 25.1880, 38)}
SPAWN = "szr"
HOME = (55.2100, 25.1385)
ATTRIBUTION = ["Map data (c) OpenStreetMap contributors, ODbL 1.0"]
_replaced = []                                # footprints of hand-made towers: heights.py has already taken them out
def solids(proj, D): return pickle.load(open(CACHE + "/hero_walls.pkl", "rb"))   # they still stop a car
