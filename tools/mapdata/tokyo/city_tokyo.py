"""Tokyo config for build_city.py (fields are described in city_manhattan.py). Run it through tokyo/build.py."""
import math, os, pickle, re
ORIGIN = (139.7400, 35.6590)                   # lon, lat of map (0, 0): just north-west of Tokyo Tower
BBOX = (139.685, 35.615, 139.795, 35.703)
GRID = (-5632.0, -5632.0, 11264, 11264)
ELEV = ((), ())                                # no elevation tiles: ground.py uses the "ele" tags of the buildings
ROADS, WATER = "roads.json", "land.json"
CORE = [ORIGIN]
CORE_BOX = BBOX
EXTRA_WATER, FAR, BRIDGES = [], [], {}
DROP = re.compile(r"(?!)")
CACHE = "/tmp/endless-drive-tokyo"
def drop_way(t, lon, lat): return False
_replaced = []
def solids(proj, D): return D.get("solid_models", [])
def load_buildings(proj, raw): return pickle.load(open(CACHE + "/bld.pkl", "rb"))

ZONES, STRUCTURES, CROWNS, EXTRA_LAND = [], {}, [], []
FAR_BOX, FAR_STEP = (0, 0, 1, 1), 1000.0
def far_height(x, z, k): return 8.0, 1970

# lon, lat, heading in degrees clockwise from north; snapped to the nearest lane going that way
PLACES = {
    "tokyo_tower": (139.737438, 35.648897, 22), "rainbow_bridge": (139.757449, 35.645841, 161), "bridge_loop": (139.7575, 35.6385, 120), "shibakoen": (139.7437, 35.6545, 45), "shibuya": (139.7018, 35.6580, 340), "scramble": (139.7006, 35.6603, 160),
    "kabukicho": (139.7030, 35.6930, 280), "shinjuku": (139.6950, 35.6895, 0), "roppongi": (139.7325, 35.6620, 250), "ginza": (139.7650, 35.6715, 40),
    "akihabara": (139.7712, 35.6985, 180), "ginza_expressway": (139.7690, 35.6690, 30), "nihonbashi": (139.7745, 35.6840, 270), "chiyoda_tunnel": (139.7475, 35.6810, 0),
    "bay": (139.768658, 35.634837, 283), "junction": (139.7400, 35.6640, 0), "marunouchi": (139.7640, 35.6800, 200)}
SPAWN = "tokyo_tower"
HOME = (139.7650, 35.6715)
ATTRIBUTION = ["Map data (c) OpenStreetMap contributors, ODbL 1.0"]
