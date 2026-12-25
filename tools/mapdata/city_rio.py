"""Rio de Janeiro (Copacabana -> Ipanema -> Niemeyer -> Lagoa -> Botafogo -> Urca -> Sugarloaf & Corcovado)
config for build_city.py. Run through tools/mapdata/rio/build.py."""
import pickle, re

ORIGIN = (-43.1950, -22.9680)                    # lon, lat of map (0, 0): Zona Sul center (Copacabana / Lagoa / Corcovado)
BBOX = (-43.255, -23.005, -43.155, -22.930)      # São Conrado / Niemeyer / Leblon / Ipanema / Copacabana / Lagoa / Corcovado / Botafogo / Sugarloaf
GRID = (-6656.0, -4608.0, 11776, 9216)           # 11.78 x 9.22 km (exact multiples of 256 m)
ELEV = ((), ())                                  # rio/build.py mosaics real AWS Terrarium z14 + z12 tiles directly
ROADS, WATER = "rio/roads.json", "rio/land.json"
CORE = [(-43.1850, -22.9720)]                    # point on mainland Rio coastline polygon
CORE_BOX = (-43.254, -23.004, -43.156, -22.931)
EXTRA_WATER, FAR = [], []

# Drop deep subterranean motorway tunnels that burrow under Corcovado/Dois Irmãos & conflict with hillside streets,
# plus restricted Tijuca National Park summit service roads (Estrada do Corcovado / Paineiras);
# keep Túnel Novo, Túnel Velho, and Túnel do Pasmado which connect Copacabana <-> Botafogo cleanly!
DROP = re.compile(
    r"Túnel André Rebouças|Túnel Antônio Rebouças|Túnel Santa Bárbara|"
    r"Túnel Rio Comprido|Túnel Zuzu Angel|Túnel Acústico Rafael Mascarenhas|"
    r"Túnel Major Rubens Vaz|Túnel Prefeito Sá Freire Alvim|"
    r"Estrada do Corcovado|Estrada das Paineiras|Estrada do Sumaré|Estrada do Redentor|Estrada Mirante Dona Marta"
)

BRIDGES = {}
STRUCTURES = {}

_KEEP_TUNNELS = ("Túnel Novo", "Túnel Velho", "Túnel do Pasmado", "Avenida João Luís Alves")

def drop_way(t, lon, lat):
    hw = t.get("highway", "")
    if hw in ("living_street", "motorway", "motorway_link"):
        return True
    if t.get("access") in ("private", "no") or t.get("motor_vehicle") in ("private", "no", "destination"):
        return True
    lay_s = t.get("layer", "0")
    try:
        lay = int(lay_s)
    except ValueError:
        lay = 0
    if lay <= -2:
        nm = t.get("name", "")
        if not any(k in nm for k in _KEEP_TUNNELS):
            return True
    if t.get("tunnel") in ("yes", "building_passage") and lay < 0:
        nm = t.get("name", "")
        if not any(k in nm for k in _KEEP_TUNNELS):
            return True
    return False

CACHE = "/tmp/endless-drive-rio"
_replaced = []

def solids(proj, D):
    return list(D.get("replaced", []))

def load_buildings(proj, raw):
    data = pickle.load(open(CACHE + "/bld.pkl", "rb"))
    _replaced.clear()
    _replaced.extend(data["replaced"])
    return data["bld"]

# Vibrant 1986 Rio neon & beachfront cafe/bossa club signage zones
ZONES = [
    ((-43.1820, -22.9710), 700, 0.72, 0.04),     # Copacabana / Avenida Atlântica & N. S. de Copacabana
    ((-43.1755, -22.9655), 480, 0.65, 0.03),     # Copacabana Palace & Leme beachfront
    ((-43.2045, -22.9850), 620, 0.62, 0.03),     # Ipanema / Vieira Souto & Visconde de Pirajá
    ((-43.2215, -22.9855), 500, 0.52, 0.02),     # Leblon beachfront
    ((-43.1825, -22.9485), 560, 0.58, 0.03),     # Botafogo bayfront & Voluntários da Pátria
    ((-43.2040, -22.9740), 420, 0.30, 0.00),     # Lagoa Rodrigo de Freitas east promenade
]

CROWNS = []
EXTRA_LAND = []
FAR_BOX, FAR_STEP = (0, 0, 1, 1), 1000.0
def far_height(x, z, k): return 28.0, 1968

# Named places: lon, lat, heading degrees clockwise from north (snapped to nearest drivable lane)
PLACES = {
    "copacabana": (-43.18060, -22.96905,  55),   # Avenida Atlântica NB beside black-and-white wave promenade, Copacabana Palace ahead left, golden beach & Sugarloaf ahead!
    "ipanema":    (-43.20350, -22.98650, 273),   # Avenida Vieira Souto WB along wide-open Ipanema Beach straight toward Morro Dois Irmãos at sunset!
    "botafogo":   (-43.17828, -22.94258, 108),   # Av. das Nações Unidas / Botafogo bayfront gazing straight across sailboats at Sugarloaf & Bondinho cable cars!
    "niemeyer":   (-43.23377, -22.99228,  26),   # Avenida Niemeyer dramatic cliffside ocean road curving beneath Morro Dois Irmãos!
    "lagoa":      (-43.21814, -22.97453,  18),   # Avenida Borges de Medeiros along shimmering Lagoa gazing straight up at Corcovado & floodlit Christ the Redeemer!
    "urca":       (-43.17498, -22.95144,  83),   # Avenida Pasteur entering Urca directly beneath Morro da Urca, Sugarloaf & glowing Bondinho cable cars!
}
SPAWN = "copacabana"
HOME = (-43.18060, -22.96905)
ATTRIBUTION = [
    "Map data (c) OpenStreetMap contributors, ODbL 1.0",
    "Terrain Tiles: AWS Open Data (Mapzen / Terrarium)",
]
