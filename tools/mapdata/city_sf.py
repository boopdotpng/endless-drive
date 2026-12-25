"""San Francisco config for build_city.py (fields are described in city_manhattan.py). Run it through sf/build.py."""
import math as _m, os, pickle, re
ORIGIN = (-122.4350, 37.7700)
BBOX = (-122.520, 37.700, -122.350, 37.840)
GRID = (-7680.0, -7936.0, 15360, 15872)
ELEV = ((), ())                                # sf/build.py reads finer tiles itself
ROADS, WATER = "roads.json", "land.json"       # in the cache, prepared by sf/build.py
CORE = [(-122.4350, 37.7600)]
CORE_BOX = BBOX
EXTRA_WATER, FAR = [], []
BRIDGES = {  # name: (pattern, lon, lat of mid-channel, deck height over water, half length held at that height)
    "golden_gate": (r"Golden Gate Bridge", -122.4786, 37.8199, 76, 640),
    "bay": (r"Bay Bridge", -122.3780, 37.7985, 66, 600)}
DROP = re.compile(r"Baker-Barry")
def drop_way(t, lon, lat): return False
def load_buildings(proj, raw):
    """[(footprint, height, year)] for street widths."""
    return [(b["g"], b["h"], b["yr"]) for b in pickle.load(open("/tmp/endless-drive-sf/bld.pkl", "rb"))]
ZONES, CROWNS, EXTRA_LAND = [], [], []
STRUCTURES = {
    "golden_gate": dict(type="suspension", bridge="golden_gate", mid=(-122.4786, 37.8199), span=1280, side=(343, 343), top=227, style="steel", steel="tan", reach=900, clear=(-985, 985)),
    "bay_west": dict(type="suspension", bridge="bay", mid=(-122.3835, 37.7937), span=704, side=(353, 353), top=160, style="steel", steel="bright", reach=700, clear=(-1400, 1400))}
FAR_BOX, FAR_STEP = (0, 0, 1, 1), 1000.0
def far_height(x, z, k): return 7.0, 1925
PLACES = {  # lon, lat, heading in degrees clockwise from north; snapped to the nearest lane when loaded
    "hyde": (-122.42045, 37.80120, 351), "lombard": (-122.41900, 37.80205, 81), "filbert": (-122.41850, 37.80045, 81), "california": (-122.40700, 37.79240, 261), "powell": (-122.40960, 37.79200, 351),
    "divisadero": (-122.44060, 37.79300, 351), "broadway": (-122.43300, 37.79550, 81), "jones": (-122.41450, 37.79700, 351), "twenty_second": (-122.42750, 37.75480, 81),
    "twin_peaks": (-122.44700, 37.75200, 20), "great_highway": (-122.50950, 37.76000, 355), "embarcadero": (-122.39250, 37.79450, 320), "market": (-122.42200, 37.77540, 50), "park": (-122.47600, 37.77050, 260),
    "presidio": (-122.45800, 37.79500, 330), "marina": (-122.43700, 37.80560, 81), "mission": (-122.41900, 37.75600, 351), "haight": (-122.44700, 37.76990, 261), "castro": (-122.43500, 37.76300, 175),
    "chinatown": (-122.40620, 37.79400, 351), "north_beach": (-122.40900, 37.79950, 320), "alamo": (-122.43270, 37.77600, 351), "sunset": (-122.49000, 37.75500, 261), "golden_gate_bridge": (-122.47600, 37.81000, 340),
    "marin": (-122.48400, 37.82900, 240), "bay_bridge": (-122.38900, 37.78950, 45), "treasure_island": (-122.37000, 37.81800, 330), "bernal": (-122.41500, 37.74300, 90)}
SPAWN = "hyde"
HOME = (-122.4200, 37.7950)
ATTRIBUTION = ["Map data (c) OpenStreetMap contributors, ODbL 1.0", "Terrain Tiles: AWS Open Data (Mapzen), including USGS 3DEP and NOAA bathymetry"]
