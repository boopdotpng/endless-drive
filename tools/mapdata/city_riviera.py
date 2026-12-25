"""French Riviera (Nice -> Villefranche -> Eze -> Monaco) config for build_city.py.
Run through tools/mapdata/riviera/build.py."""
import pickle, re

ORIGIN = (7.3515, 43.7220)                        # lon, lat of map (0, 0): Eze-sur-Mer / Basse Corniche
BBOX = (7.265, 43.692, 7.438, 43.752)             # Nice Promenade -> Villefranche -> Eze -> Cap-d'Ail -> Monaco
GRID = (-7168.0, -3584.0, 14336, 7168)            # 14.34 x 7.17 km (multiples of 256 m)
ELEV = ((), ())                                   # riviera/build.py mosaics real AWS Terrarium z14 + z12 tiles directly
ROADS, WATER = "riviera/roads.json", "riviera/land.json"
CORE = [(7.3515, 43.7280)]                        # point on the mainland coastline polygon
CORE_BOX = (7.266, 43.6925, 7.437, 43.7515)
EXTRA_WATER, FAR = [], []

# Drop deep subterranean multi-level bypass tunnels & inland A8 motorway that conflict with surface streets
DROP = re.compile(
    r"Tunnel Albert II|Tunnel Rainier III|Tunnel Dorsale|Tunnel André Liautaud|Tunnel Rocher|"
    r"Tunnel Pasteur|Tunnel Serravalle|Tunnel du Millenium|Tunnel Aureglia|Tunnel de la Colle|"
    r"Liaison Marquet|Tunnel Dsc|La Provençale|Échangeur de Nice|Voie Pierre Mathis|"
    r"Tunnel Saluzzo|Tunnel Deloye|Avenue Bella Vista"
)

BRIDGES = {}
STRUCTURES = {}

def drop_way(t, lon, lat):
    hw = t.get("highway", "")
    if hw in ("living_street", "motorway", "motorway_link", "trunk", "trunk_link"):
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
    if t.get("tunnel") in ("yes", "building_passage") and lay < 0:
        nm = t.get("name", "")
        # Keep the iconic cliffside Corniche tunnels & Monaco GP waterfront tunnel
        if not any(k in nm for k in ("Basse Corniche", "Moyenne Corniche", "Cap Estel", "Boulevard Louis II", "Corne d'Or")):
            return True
    return False

CACHE = "/tmp/endless-drive-riviera"
_replaced = []

def solids(proj, D):
    return list(D.get("replaced", []))

def load_buildings(proj, raw):
    data = pickle.load(open(CACHE + "/bld.pkl", "rb"))
    _replaced.clear()
    _replaced.extend(data["replaced"])
    return data["bld"]

# Neon & cafe signage zones: lively in Monte Carlo / Port Hercule / Nice Promenade, calm on the Corniche cliffs
ZONES = [
    ((7.4278, 43.7393), 380, 0.52, 0.02),         # Monte Carlo Casino Square
    ((7.4220, 43.7355), 360, 0.45, 0.01),         # Port Hercule / Condamine
    ((7.2725, 43.6965), 480, 0.50, 0.01),         # Nice Promenade des Anglais & Vieux-Nice
    ((7.2850, 43.6960), 320, 0.36, 0.00),         # Port Lympia (Nice Harbour)
    ((7.3110, 43.7040), 280, 0.28, 0.00),         # Villefranche-sur-Mer
    ((7.3315, 43.7065), 260, 0.25, 0.00),         # Beaulieu-sur-Mer
]

CROWNS = []
EXTRA_LAND = []
FAR_BOX, FAR_STEP = (0, 0, 1, 1), 1000.0
def far_height(x, z, k): return 12.0, 1910

# Named places: lon, lat, heading degrees clockwise from north (snapped to nearest lane)
PLACES = {
    "corniche":         (7.34651, 43.71432,  86),  # Unobstructed Basse Corniche limestone cliff overlooking the sparkling bay & pastel coast!
    "monaco_harbor":    (7.42205, 43.73545, 152),  # Port Hercule waterfront (Route de la Piscine) beside glowing superyachts & Prince's Palace
    "casino_square":    (7.42748, 43.74035, 146),  # Avenue de la Madone aiming straight into Place du Casino & Monte Carlo Casino!
    "fairmont_hairpin": (7.42875, 43.74095, 130),  # Legendary Fairmont Hairpin (Avenue des Spelugues)
    "nice":             (7.27450, 43.69495,  92),  # Promenade des Anglais / Quai des Etats-Unis palm seafront toward Tour Bellanda
    "villefranche":     (7.32280, 43.70380, 290),  # Basse Corniche overlooking Rade de Villefranche yachts, pastel village & Citadel
    "eze":              (7.35860, 43.72975,  86),  # Moyenne Corniche stone viaduct right beside perched Eze-Village
}
SPAWN = "corniche"
HOME = (7.42125, 43.73520)
ATTRIBUTION = [
    "Map data (c) OpenStreetMap contributors, ODbL 1.0",
    "Terrain Tiles: AWS Open Data (Mapzen / Terrarium)",
]
