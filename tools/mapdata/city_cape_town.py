"""Cape Town (Chapman's Peak Drive -> Hout Bay -> Twelve Apostles -> Camps Bay -> Clifton -> Sea Point -> Green Point -> Table Mountain)
config for build_city.py. Run through tools/mapdata/cape_town/build.py."""
import pickle, re

ORIGIN = (18.390, -34.000)                        # lon, lat of map (0, 0): Twelve Apostles / mid Cape Peninsula
BBOX = (18.335, -34.098, 18.442, -33.900)         # Chapman's Peak & Noordhoek -> Hout Bay -> Camps Bay -> Sea Point -> Green Point & Waterfront
GRID = (-5632.0, -11776.0, 11264, 23552)          # 11.26 x 23.55 km (exact multiples of 256 m)
ELEV = ((), ())                                   # cape_town/build.py mosaics real AWS Terrarium z14 + z12 tiles directly
ROADS, WATER = "cape_town/roads.json", "cape_town/land.json"
CORE = [(18.405, -33.960)]                        # Table Mountain / Cape Peninsula mainland polygon
CORE_BOX = (18.336, -34.097, 18.441, -33.901)
EXTRA_WATER, FAR = [], []

DROP = re.compile(r"(?!)")
BRIDGES = {}
STRUCTURES = {}

def drop_way(t, lon, lat):
    hw = t.get("highway", "")
    if hw == "living_street":
        return True
    if t.get("access") in ("private", "no") or t.get("motor_vehicle") in ("private", "no", "destination"):
        return True
    lay_s = t.get("layer", "0")
    try:
        lay = int(lay_s)
    except ValueError:
        lay = 0
    if lay <= -2:
        return True
    # Keep Chapman's Peak Drive rock-cut half-tunnels (tunnel=avalanche_protector, layer=-1)!
    nm = t.get("name", "")
    if t.get("tunnel") in ("yes", "building_passage") and lay < 0 and "Chapman" not in nm:
        return True
    return False

CACHE = "/tmp/endless-drive-cape_town"
_replaced = []

def solids(proj, D):
    return list(D.get("replaced", []))

def load_buildings(proj, raw):
    data = pickle.load(open(CACHE + "/bld.pkl", "rb"))
    _replaced.clear()
    _replaced.extend(data["replaced"])
    return data["bld"]

# Warm coastal cafe, beachfront promenade, and City Bowl signage zones
ZONES = [
    ((18.3775, -33.9515), 380, 0.50, 0.01),       # Camps Bay beachfront strip
    ((18.3845, -33.9185), 420, 0.45, 0.01),       # Sea Point Beach Road & Main Road
    ((18.4210, -33.9165), 460, 0.55, 0.02),       # Foreshore / V&A Waterfront approach
    ((18.4190, -33.9240), 480, 0.52, 0.02),       # Cape Town City Bowl (Long St / Bree St / Kloof St)
    ((18.3585, -34.0445), 320, 0.30, 0.00),       # Hout Bay village & harbourfront
]

CROWNS = []
EXTRA_LAND = []
FAR_BOX, FAR_STEP = (0, 0, 1, 1), 1000.0
def far_height(x, z, k): return 12.0, 1976

# Named places: lon, lat, heading degrees clockwise from north (snapped to nearest left-hand lane)
PLACES = {
    "chapmans_peak": (18.35470, -34.08890,  58),  # Dramatic cliffside curve on Chapman's Peak Drive entering the carved rock-cut half-tunnels overlooking Hout Bay & South Atlantic!
    "camps_bay":     (18.37705, -33.95320,  18),  # Camps Bay beachfront palm strip with white sand, glowing pavilion & Lion's Head / Twelve Apostles / Table Mountain towering behind!
    "clifton":       (18.37743, -33.93986, 195),  # Victoria Road cliffside above Clifton's white-sand coves & coastal villas
    "hout_bay":      (18.36148, -34.04869, 155),  # Hout Bay beachfront approaching Chapman's Peak Drive with the cliff & bay ahead
    "sea_point":     (18.38520, -33.91660,  42),  # Sea Point Beach Road palm promenade heading northeast toward Green Point Lighthouse & Cape Town Stadium
    "signal_hill":   (18.39515, -33.94185,  42),  # Kloof Nek / Signal Hill saddle overlook between Lion's Head & Table Mountain gazing over City Bowl & Table Bay
    "waterfront":    (18.42560, -33.91940, 222),  # Foreshore / Heerengracht boulevard framing the monumental flat-topped Table Mountain monolith & drifting Tablecloth cloud veil!
}
SPAWN = "chapmans_peak"
HOME = (18.37705, -33.95320)
ATTRIBUTION = [
    "Map data (c) OpenStreetMap contributors, ODbL 1.0",
    "Terrain Tiles: AWS Open Data (Mapzen / Terrarium)",
]
