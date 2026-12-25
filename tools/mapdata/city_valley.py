"""San Fernando Valley config for build_city.py (fields are described in city_manhattan.py). Run it through valley/build.py."""
import os, pickle, re
ORIGIN = (-118.4650, 34.1500)
BBOX = (-118.500, 34.125, -118.430, 34.175)
GRID = (-3328.0, -2816.0, 6656, 5632)
ELEV = ((), ())                                # valley/build.py reads finer tiles itself
ROADS, WATER = "roads.json", "land.json"       # in raw/valley
CORE = [(-118.4640, 34.1510)]
CORE_BOX = BBOX
EXTRA_WATER, FAR, BRIDGES = [], [], {}
DROP = re.compile(r"(?!)")
def drop_way(t, lon, lat): return t.get("access") in ("private", "no") and t["highway"] not in ("residential", "unclassified")
def load_buildings(proj, raw):
    """[(footprint, height, year)] of everything standing in 1988, for street widths."""
    return [(b["g"], b["h"], b["yr"]) for b in pickle.load(open("/tmp/endless-drive-valley/era.pkl", "rb")) if b["h"] > 0]

# ---- dressing: everything beyond roads comes from valley/surfaces.py and valley/dressing.py
ZONES, STRUCTURES, CROWNS, EXTRA_LAND = [], {}, [], []
FAR_BOX, FAR_STEP = (0, 0, 1, 1), 1000.0
def far_height(x, z, k): return 5.0, 1955
import math as _m
_kx = 111412.84 * _m.cos(_m.radians(ORIGIN[1])) - 93.5 * _m.cos(3 * _m.radians(ORIGIN[1])); _kz = 111132.95 - 559.85 * _m.cos(2 * _m.radians(ORIGIN[1]))
def _at(x, z, a): return (ORIGIN[0] + x / _kx, ORIGIN[1] - z / _kz, a)
PLACES = {  # map metres and heading in degrees clockwise from north; snapped to the nearest lane when loaded
    "overlook": _at(991, 1915, -37), "mulholland": _at(2133, 2135, 66), "canyon": _at(1684, 895, 37), "ventura": _at(-1030, -592, 99), "boulevard": _at(1118, -177, 101),
    "palms": _at(672, -1447, -90), "flats": _at(-1516, -1301, 1), "freeway": _at(2299, -620, -101), "interchange": _at(-1449, -1690, 89), "pass": _at(-677, 1204, -10), "encino_hills": _at(-2155, 1294, -7), "river": _at(315, -1203, 88), "van_nuys": _at(1504, -916, 0)}
SPAWN = "overlook"
HOME = _at(500, -900, 0)[:2]
ATTRIBUTION = ["Map data (c) OpenStreetMap contributors, ODbL 1.0 (building years and heights from the LA County import)", "Terrain Tiles: AWS Open Data (Mapzen), including USGS 3DEP and SRTM"]
_replaced = []
def solids(proj, D): return []
