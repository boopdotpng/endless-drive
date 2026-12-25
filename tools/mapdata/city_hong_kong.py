"""Hong Kong config for build_city.py (fields are described in city_manhattan.py). Run it through hong_kong/build.py."""
import re, pickle

ORIGIN = (114.1635, 22.2870)                     # lon, lat of map (0, 0): centre of Victoria Harbour
BBOX = (114.135, 22.268, 114.192, 22.306)        # Victoria Peak, Mid-Levels, Central, Wan Chai, Causeway Bay, Harbour, TST
GRID = (-3072.0, -2304.0, 6144, 4608)            # 6.14 x 4.61 km (multiples of 256)
ELEV = ((), ())                                  # hong_kong/build.py reads z14 Terrarium tiles directly
ROADS, WATER = "hong_kong/roads.json", "hong_kong/land.json"
CORE = [(114.1617, 22.2775), (114.1734, 22.3014)]  # Hong Kong Island + Kowloon / Tsim Sha Tsui
CORE_BOX = (114.136, 22.269, 114.191, 22.305)
EXTRA_WATER = []
FAR = []

# Drop subterranean urban underpasses that overlap surface streets; keep Cross-Harbour & Western Harbour crossings!
DROP = re.compile(
    r"Central.Wan Chai Bypass|中環灣仔繞道|Lin Cheung Road underpass|連翔道地下|"
    r"Pedder Street Underpass|畢打街行車隧道|Salisbury Road Underpass|梳士巴利道隧道|"
    r"Aberdeen Tunnel|香港仔隧道|Austin Road West.*underpass"
)

# Harbour crossings converted into scenic elevated harbour bridges so HK Island & TST connect seamlessly above y=0
BRIDGES = {  # name: (pattern, lon, lat of mid-channel, deck height over water, half length held at that height)
    "cross_harbour":   (r"Cross-Harbour|海底隧道",     114.1818, 22.2935, 14.0, 440),
    "western_harbour": (r"Western Harbour|西區海底",   114.1510, 22.2965, 15.0, 460),
}

_HARBOUR_KEEP = re.compile(r"Cross-Harbour|海底隧道|Western Harbour|西區海底", re.I)

def drop_way(t, lon, lat):
    """Drop non-harbour underground tunnels, private drives, and pedestrian living streets."""
    hw = t.get("highway", "")
    nm = (t.get("name", "") or "") + " " + (t.get("name:en", "") or "")
    if _HARBOUR_KEEP.search(nm):
        return False
    if hw == "living_street":
        return True
    if t.get("motor_vehicle") in ("no", "private", "destination") and hw in ("residential", "unclassified"):
        return True
    if t.get("access") in ("private", "no"):
        return True
    lay = t.get("layer", "0")
    if t.get("tunnel") in ("yes", "building_passage") and (lay.startswith("-") or hw in ("motorway", "trunk", "primary", "secondary")):
        return True
    return False

CACHE = "/tmp/endless-drive-hong_kong"
_replaced = []

def solids(proj, D):
    """Collision walls for hand-modeled landmarks (no generated mesh)."""
    return list(D.get("replaced", []))

def load_buildings(proj, raw):
    """Loaded from the preprocessed hong_kong/build.py cache."""
    data = pickle.load(open(CACHE + "/bld.pkl", "rb"))
    _replaced.clear()
    _replaced.extend(data["replaced"])
    return data["bld"]

# ---- dressing: iconic Hong Kong neon density zones!
ZONES = [  # (lon, lat), radius m, neon sign density, video screen density
    ((114.1735, 22.2782), 540, 0.96, 0.12),      # Wan Chai (Lockhart Rd / Hennessy Rd / Johnston Rd)
    ((114.1835, 22.2800), 540, 0.96, 0.16),      # Causeway Bay (Hennessy Rd / Percival St / Times Square)
    ((114.1578, 22.2825), 580, 0.85, 0.12),      # Central (Connaught Rd / Queen's Rd / Des Voeux Rd)
    ((114.1650, 22.2794), 420, 0.68, 0.08),      # Admiralty / Queensway / Lippo
    ((114.1722, 22.2975), 620, 0.92, 0.14),      # Tsim Sha Tsui (Nathan Rd / Salisbury Rd / Canton Rd)
    ((114.1495, 22.2865), 460, 0.78, 0.05),      # Sheung Wan neon shopfronts
]

STRUCTURES = {}
CROWNS = []
EXTRA_LAND = []
FAR_BOX, FAR_STEP = (0, 0, 1, 1), 1000.0
def far_height(x, z, k): return 32.0, 1982

# Named places: lon, lat, heading in degrees clockwise from north
PLACES = {
    "central":       (114.15820, 22.28321, 128), # Connaught Rd Central past Jardine House & Two IFC toward HSBC & Bank of China!
    "victoria_peak": (114.14975, 22.27165,  42), # Peak Road by Peak Tower gazing down over Central & glowing Victoria Harbour!
    "wan_chai":      (114.17140, 22.27815,  84), # Lockhart Road under overhanging Cantonese neon signs toward Causeway Bay!
    "causeway_bay":  (114.18185, 22.27995,  84), # Hennessy Road entering Causeway Bay's dense neon canyon!
    "waterfront":    (114.16420, 22.28270, 284), # Lung Wo Road waterfront approaching Two IFC, Jardine House & harbour!
    "tst":           (114.17260, 22.29435, 252), # Salisbury Road at TST waterfront gazing across Victoria Harbour at HK Island!
}
SPAWN = "central"
HOME = (114.1605, 22.2810)
ATTRIBUTION = [
    "Map data (c) OpenStreetMap contributors, ODbL 1.0",
    "Terrain Tiles: AWS Open Data (Mapzen)",
]
