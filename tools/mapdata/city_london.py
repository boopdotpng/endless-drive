"""London config for build_city.py (fields are described in city_manhattan.py). Run it through london/build.py."""
import math, os, pickle, re
from shapely.geometry import Polygon

ORIGIN = (-0.1150, 51.5065)                    # lon, lat of map (0, 0): Waterloo / Victoria Embankment
BBOX = (-0.165, 51.488, -0.065, 51.525)        # Central London: Westminster to Tower Bridge, Southwark to Fitzrovia
GRID = (-3840.0, -2304.0, 7680, 4608)          # 7.68 x 4.61 km (multiples of 256)
ELEV = ((), ())                                # london/build.py synthesises London basin terrain from OS datum spot heights
ROADS, WATER = "london/roads.json", "london/land.json"
CORE = [ORIGIN]
CORE_BOX = (-0.163, 51.4895, -0.067, 51.5235)
EXTRA_WATER = []                               # populated dynamically by london/build.py from Thames channel + docks
FAR = []
DROP = re.compile(r"Rotherhithe Tunnel|Blackwall Tunnel|Limehouse Link|Strand Underpass|Kingsway Tram|Blackfriars Underpass|Hyde Park Corner Underpass|Euston Underpass")

BRIDGES = {  # name: (pattern, lon, lat of mid-channel, deck height over water, half length held at that height)
    "lambeth":       (r"Lambeth Bridge",       -0.1230, 51.4945,  9.5, 95),
    "westminster":   (r"Westminster Bridge",   -0.1219, 51.5008,  9.5, 95),
    "waterloo":      (r"Waterloo Bridge",      -0.1168, 51.5078, 11.5, 130),
    "blackfriars":   (r"Blackfriars Bridge",   -0.1044, 51.5098, 10.5, 110),
    "southwark":     (r"Southwark Bridge",     -0.0942, 51.5088, 10.0, 100),
    "london_bridge": (r"London Bridge",        -0.0877, 51.5080, 11.0, 110),
    "tower_bridge":  (r"Tower Bridge",         -0.0753, 51.5055, 11.5, 95),
}

def drop_way(t, lon, lat):
    """Drop subterranean underpasses, private/restricted service paths, and living_street alleys."""
    hw = t.get("highway", "")
    if hw == "living_street":
        return True
    if t.get("motor_vehicle") in ("no", "private", "destination") and hw in ("residential", "unclassified"):
        return True
    if t.get("access") in ("private", "no"):
        return True
    lay = t.get("layer", "0")
    if t.get("tunnel") in ("yes", "building_passage") and lay.startswith("-"):
        return True
    return False

CACHE = "/tmp/endless-drive-london"
_replaced = []

def solids(proj, D):
    """Collision walls for hand-modeled landmarks (no generated mesh)."""
    return list(D.get("replaced", []))

def load_buildings(proj, raw):
    """Loaded from the preprocessed london/build.py cache."""
    data = pickle.load(open(CACHE + "/bld.pkl", "rb"))
    _replaced.clear()
    _replaced.extend(data["replaced"])
    return data["bld"]

# ---- dressing
ZONES = [  # (lon, lat), radius m, neon sign density, video screen density
    ((-0.1345, 51.5100), 420, 0.85, 0.08),     # Piccadilly Circus / Soho / Leicester Square
    ((-0.1310, 51.5135), 450, 0.72, 0.02),     # Soho / Chinatown / Shaftesbury Ave
    ((-0.1415, 51.5150), 480, 0.55, 0.02),     # Oxford Circus / Regent Street
    ((-0.1230, 51.5125), 420, 0.55, 0.01),     # Covent Garden / Strand
    ((-0.0825, 51.5140), 500, 0.35, 0.02),     # City of London / Bishopsgate
    ((-0.0885, 51.5050), 400, 0.42, 0.01),     # Borough / London Bridge / Southwark
    ((-0.1275, 51.5078), 320, 0.40, 0.01),     # Trafalgar Square / Whitehall
]

# Thames bridge decks: Tower Bridge is hand-modeled in src/landmarks/london; the others get clean river arches
STRUCTURES = {
    "tower_bridge":  dict(external=True, type="lift", bridge="tower_bridge", mid=(-0.0753, 51.5055), span=76, top=65, reach=140, clear=(-120, 120)),
    "westminster":   dict(type="arch", bridge="westminster",   mid=(-0.1219, 51.5008), arches=[(-115, -70), (-70, -25), (-25, 25), (25, 70), (70, 115)], spring=3.2, steel="blue", reach=125, clear=(-120, 120)),
    "lambeth":       dict(type="arch", bridge="lambeth",       mid=(-0.1230, 51.4945), arches=[(-100, -50), (-50, 0), (0, 50), (50, 100)], spring=3.2, steel="grey", reach=110, clear=(-105, 105)),
    "waterloo":      dict(type="arch", bridge="waterloo",      mid=(-0.1168, 51.5078), arches=[(-145, -75), (-75, 0), (0, 75), (75, 145)], spring=3.8, steel="bright", reach=160, clear=(-155, 155)),
    "blackfriars":   dict(type="arch", bridge="blackfriars",   mid=(-0.1044, 51.5098), arches=[(-125, -62), (-62, 0), (0, 62), (62, 125)], spring=3.4, steel="blue", reach=135, clear=(-130, 130)),
    "southwark":     dict(type="arch", bridge="southwark",     mid=(-0.0942, 51.5088), arches=[(-105, -52), (-52, 0), (0, 52), (52, 105)], spring=3.4, steel="blue", reach=115, clear=(-110, 110)),
    "london_bridge": dict(type="arch", bridge="london_bridge", mid=(-0.0877, 51.5080), arches=[(-120, -40), (-40, 40), (40, 120)], spring=3.8, steel="tan", reach=130, clear=(-125, 125)),
}

CROWNS = []
EXTRA_LAND = []
FAR_BOX, FAR_STEP = (0, 0, 1, 1), 1000.0
def far_height(x, z, k): return 16.0, 1910

# Named places: lon, lat, heading in degrees clockwise from north
PLACES = {
    "westminster":  (-0.12055, 51.50082, 273),   # Westminster Bridge approaching Big Ben & Palace of Westminster!
    "tower_bridge": (-0.07575, 51.50475, 23),    # Approaching Tower Bridge northbound straight through the Gothic towers
    "piccadilly":   (-0.13501, 51.50968, 30),    # Entering Piccadilly Circus dead-on facing the curved Piccadilly Lights & Eros!
    "city":         (-0.08530, 51.51340, 88),    # Cornhill & Leadenhall heading straight toward Cheesegrater & Gherkin!
    "trafalgar":    (-0.12715, 51.50615, 346),   # Whitehall approaching Trafalgar Square & Nelson's Column
    "embankment":   (-0.12255, 51.50610, 200),   # Victoria Embankment heading southwest along the Thames toward Big Ben
    "shard":        (-0.08745, 51.50855, 198),   # London Bridge heading south straight at The Shard
    "buckingham":   (-0.13580, 51.50395, 236),   # The Mall heading southwest straight at Buckingham Palace!
}
SPAWN = "westminster"
HOME = (-0.1268, 51.5065)                        # Whitehall / Trafalgar area
ATTRIBUTION = ["Map data (c) OpenStreetMap contributors, ODbL 1.0"]
