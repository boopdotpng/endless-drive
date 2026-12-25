"""Sydney config for build_city.py (fields are described in city_manhattan.py). Run it through sydney/build.py."""
import os, pickle, re

ORIGIN = (151.2150, -33.8600)                  # lon, lat of map (0, 0): Bennelong Point / Farm Cove / Circular Quay
BBOX = (151.190, -33.900, 151.285, -33.838)    # Barangaroo/CBD -> North Sydney -> Harbour Bridge -> Opera House -> Bondi Beach
GRID = (-2560.0, -2560.0, 9216, 7168)          # 9.216 x 7.168 km (multiples of 256), encloses BBOX cleanly
ELEV = ((), ())                                # sydney/build.py reads z14 AWS Terrarium tiles directly
ROADS, WATER = "sydney/roads.json", "sydney/land.json"
CORE = [(151.2090, -33.8680), (151.2070, -33.8410)]  # Sydney CBD South Shore + North Sydney / Kirribilli North Shore
CORE_BOX = (151.191, -33.899, 151.284, -33.839)
EXTRA_WATER = []
FAR = []

# Drop subterranean motorway tunnels (Cross City, Harbour Tunnel, Eastern Distributor tunnel) & restricted bus-only lanes
DROP = re.compile(
    r"Sydney Harbour Tunnel|Cross City Tunnel|Eastern Distributor|Lane Cove Tunnel|WestConnex|M4-M5|Domain Tunnel",
    re.I,
)

BRIDGES = {  # name: (pattern, lon, lat of mid-channel, deck height over water, half length held at that height)
    "harbour_bridge": (r"Sydney Harbour Bridge|Bradfield Highway", 151.21072, -33.85235, 52.0, 265),
    "cahill":         (r"Cahill Expressway",                       151.21020, -33.86125, 16.5, 195),
    "pyrmont":        (r"Pyrmont Bridge|Western Distributor",      151.19920, -33.87100, 16.0, 140),
}

def drop_way(t, lon, lat):
    """Drop subterranean tunnels, bus-only/private ways, and pedestrianised living_streets."""
    hw = t.get("highway", "")
    if hw == "living_street":
        return True
    if t.get("access") in ("private", "no"):
        return True
    if t.get("motor_vehicle") in ("no", "private", "destination") and hw in ("residential", "unclassified", "tertiary"):
        return True
    if t.get("psv") == "designated" and t.get("access") == "no":
        return True
    lay = str(t.get("layer", "0"))
    if t.get("tunnel") in ("yes", "building_passage") and (lay.startswith("-") or hw in ("motorway", "motorway_link", "trunk", "trunk_link")):
        return True
    if lay.startswith("-") and hw in ("motorway", "motorway_link", "trunk", "trunk_link"):
        return True
    return False

CACHE = "/tmp/endless-drive-sydney"
_replaced = []

def solids(proj, D):
    """Collision walls for hand-modeled landmarks (no generated mesh)."""
    return list(D.get("replaced", []))

def load_buildings(proj, raw):
    """Loaded from the preprocessed sydney/build.py cache."""
    data = pickle.load(open(CACHE + "/bld.pkl", "rb"))
    _replaced.clear()
    _replaced.extend(data["replaced"])
    return data["bld"]

# ---- dressing: 1986 Sydney neon & harbourfront commercial corridors
ZONES = [  # (lon, lat), radius m, neon sign density, video screen density
    ((151.2072, -33.8735), 420, 0.72, 0.04),   # George St / Town Hall / Chinatown
    ((151.2090, -33.8685), 440, 0.52, 0.03),   # Pitt St / Martin Place / Sydney Tower CBD
    ((151.2088, -33.8595), 320, 0.45, 0.01),   # The Rocks / Circular Quay West
    ((151.2225, -33.8745), 380, 0.85, 0.03),   # Kings Cross / Darlinghurst neon strip!
    ((151.2160, -33.8795), 400, 0.68, 0.02),   # Oxford Street Darlinghurst
    ((151.2075, -33.8400), 360, 0.40, 0.02),   # North Sydney commercial centre
    ((151.2750, -33.8905), 360, 0.58, 0.01),   # Bondi Beach Campbell Parade surf strip
    ((151.2420, -33.8775), 300, 0.35, 0.01),   # Double Bay village
]

# Sydney Harbour Bridge is hand-modeled in src/landmarks/sydney/harbour_bridge.gd;
# external=True exports its solved deck profile to meta.json["decks"]["harbour_bridge"] and suppresses piers across the harbour!
STRUCTURES = {
    "harbour_bridge": dict(
        external=True, type="arch", bridge="harbour_bridge",
        mid=(151.21072, -33.85235), span=503, top=134, reach=420, clear=(-285, 285),
    ),
}

CROWNS = []
EXTRA_LAND = []
FAR_BOX, FAR_STEP = (0, 0, 1, 1), 1000.0
def far_height(x, z, k): return 12.0, 1965

# Named places: lon, lat, heading in degrees clockwise from north (left-hand traffic!)
PLACES = {
    "harbour_bridge": (151.21135, -33.85095, 208),  # Cruising southbound across Sydney Harbour Bridge — soaring steel arch, Opera House left, CBD ahead!
    "cahill":         (151.20920, -33.86116,  96),  # Elevated Cahill Expressway sweeping east over Circular Quay past Opera House!
    "opera_house":    (151.21345, -33.85915,  14),  # North Macquarie St entering Bennelong Point facing the gleaming Opera House sails!
    "the_rocks":      (151.20890, -33.85815, 336),  # Historic George St in The Rocks heading toward Circular Quay & Harbour Bridge
    "cbd":            (151.20975, -33.86760, 186),  # Castlereagh St CBD skyscraper canyon aiming straight toward Sydney Tower Eye!
    "mrs_macquarie":  (151.22160, -33.86120, 342),  # Mrs Macquaries Road in Royal Botanic Garden facing Opera House & Bridge across Farm Cove!
    "bondi":          (151.27680, -33.88912, 224),  # Campbell Parade cruising south-west right along golden Bondi Beach cove!
}
SPAWN = "harbour_bridge"
HOME = (151.2108, -33.8615)                         # Circular Quay / CBD heart
ATTRIBUTION = [
    "Map data (c) OpenStreetMap contributors, ODbL 1.0",
    "Terrain Tiles: AWS Open Data (Mapzen / Geoscience Australia)",
]
