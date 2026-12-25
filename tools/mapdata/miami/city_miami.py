"""Miami config for build_city.py (fields are described in city_manhattan.py). Run it through miami/build.py."""
import os, pickle, re, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from shapely.geometry import LineString
from common import LON0, LAT0, CACHE, proj

ORIGIN = (LON0, LAT0)
BBOX = (-80.2350, 25.7350, -80.1150, 25.8150)
GRID = (-8704.0, -4096.0, 12544, 9472)
ELEV = ((), ())                               # flat: build.py supplies the ground
ROADS, WATER = "roads.json", "land.json"
CORE = [(-80.1360, 25.7800), (-80.1910, 25.7640)]
CORE_BOX = BBOX
# Carve the lower Miami River mouth cleanly from Biscayne Bay past Brickell Ave, S Miami Ave, Metrorail & SW 2nd Ave.
_RIVER = LineString([proj(lo, la) for lo, la in (
    (-80.1856, 25.7704), (-80.1882, 25.7701), (-80.1900, 25.76995),
    (-80.1918, 25.76995), (-80.1935, 25.76968), (-80.1960, 25.76895), (-80.1977, 25.76885),
)]).buffer(18.5, cap_style=2, join_style=2)
EXTRA_WATER = [list(_RIVER.exterior.coords)]
FAR = []
DROP = re.compile(r"Port Miami Tunnel|Julia Tuttle|Fisher Island|Terminal Island")
BRIDGES = {  # name: (pattern, lon, lat of mid-channel, deck height over water, half length held at that height)
    "macarthur_west": (r"^MacArthur Causeway", -80.1812, 25.7868, 19, 60),
    "macarthur_east": (r"^MacArthur Causeway", -80.1455, 25.7731, 11, 60),
    "port": (r"^Port Boulevard", -80.1812, 25.7787, 18, 50),
    "venetian_west": (r"^Venetian Way", -80.1822, 25.7904, 7, 30),
    "venetian_east": (r"^Venetian Way", -80.1522, 25.7908, 7, 20),
    "brickell_bridge": (r"^Brickell Avenue", -80.1900, 25.76995, 7.5, 22),
    "rickenbacker_west": (r"^Rickenbacker Causeway", -80.2012, 25.7475, 9, 40),
    "rickenbacker_powell": (r"^Rickenbacker Causeway", -80.1844, 25.7464, 22, 120),
}

def drop_way(t, lon, lat):
    """Also restores the period street plan: Ocean Drive ran both ways."""
    if t.get("name") == "Ocean Drive":
        for k in ("oneway", "lanes:forward", "lanes:backward"): t.pop(k, None)
        t["lanes"] = "2"
    if not t.get("name") and "bridge" in t and lon > -80.1885 and abs(lat - 25.7868) < .0012: t["bridge:name"] = "MacArthur Causeway ramp"   # share the hump
    if not t.get("name") and "bridge" in t and abs(lon + 80.1411) < .0014 and abs(lat - 25.7747) < .0009: return True    # the later flyover at Alton Road
    if t.get("destination", "").startswith("Palm Island"): return True      # a left-turn bay that would leave a 0.5 m step in the causeway
    return t.get("tunnel") == "yes" or t.get("access") in ("private", "no") and t["highway"] == "unclassified"

def load_buildings(proj, raw):
    """[(footprint, roof height, year)] from heights.py. Same order as solids.pkl."""
    return [(b["g"].simplify(.4), b["h"], b["yr"]) for b in pickle.load(open(CACHE + "/solids.pkl", "rb"))]

# ---- dressing: hand-made places come from src/worlds/miami; the engine's signs only help on the back streets
ZONES = [
    ((-80.1905, 25.7755), 700, .45, .05),    # Downtown
    ((-80.1912, 25.7635), 750, .55, .12),    # Brickell skyscraper canyon
    ((-80.1885, 25.7795), 550, .45, .08),    # Bayside / Biscayne Blvd
    ((-80.1890, 25.8035), 550, .35, .05),    # Edgewater
    ((-80.1990, 25.8010), 500, .40, .05),    # Wynwood
    ((-80.2170, 25.7658), 600, .35, .05),    # Little Havana (Calle Ocho)
    ((-80.1335, 25.7905), 420, .45, .0),     # South Beach Lincoln/Collins
    ((-80.1420, 25.7860), 500, .25, .0),     # South Beach West Ave
    ((-80.1890, 25.7900), 500, .3, .0),      # Omni / Venetian west
]
STRUCTURES, CROWNS = {}, []
EXTRA_LAND = [(-16000, -12000, -8400, 9000), (-16000, -12000, -3700, -3900), (1500, -10000, 3600, -3900)]   # map m, scenery only
FAR_BOX, FAR_STEP = (-11500, -8000, 3600, 7200), 140.0
def far_height(x, z, k): return (5 + 7 * k + (22 * k if k > .94 else 0), 1955) if x < -3000 else (9 + 30 * k * k, 1965)
PLACES = {  # lon, lat, heading in degrees clockwise from north
    "ocean": (-80.13155, 25.77590, 12), "deco": (-80.13120, 25.77880, 12), "beach": (-80.13010, 25.78560, 192), "collins": (-80.13239, 25.77730, 12), "washington": (-80.13314, 25.77902, 12),
    "espanola": (-80.13302, 25.78690, 270), "lincoln": (-80.13170, 25.79068, 90), "macarthur": (-80.15419, 25.77345, 293), "macarthur_east": (-80.16470, 25.77770, 115), "high_bridge": (-80.17925, 25.78750, 270),
    "drawbridge": (-80.14300, 25.77420, 250), "venetian": (-80.15680, 25.79105, 267), "star": (-80.15050, 25.77650, 0), "downtown": (-80.18800, 25.77500, 0), "port": (-80.17000, 25.77440, 295),
    "brickell": (-80.19140, 25.76323, 13), "bayside": (-80.18754, 25.77641, 343), "wynwood": (-80.19905, 25.79950, 358),
    "little_havana": (-80.21848, 25.76574, 88), "rickenbacker": (-80.17688, 25.74630, 296), "edgewater": (-80.18936, 25.80436, 178),
}
SPAWN = "ocean"
HOME = (-80.1335, 25.7800)
ATTRIBUTION = ["Map data (c) OpenStreetMap contributors, ODbL 1.0"]
def solids(proj, D): return []                # hand-made models bring their own collision
_replaced = []                                 # read by build_city.py
def columns(proj): return []                  # no elevated railway stands in these streets
