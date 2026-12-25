"""Paris config for build_city.py (fields are described in city_manhattan.py). Run it through paris/build.py."""
import os, pickle, re

ORIGIN = (2.3212, 48.8656)                     # lon, lat of map (0, 0): Place de la Concorde / Obelisk of Luxor
BBOX = (2.282, 48.848, 2.362, 48.878)          # Central Paris: Eiffel & Arc de Triomphe to Notre-Dame & Île Saint-Louis
GRID = (-3328.0, -1792.0, 6656, 4096)          # 6.66 x 4.10 km (multiples of 256)
ELEV = ((), ())                                # paris/build.py synthesises Paris basin & Chaillot/Étoile topography
ROADS, WATER = "paris/roads.json", "paris/land.json"
CORE = [ORIGIN]
CORE_BOX = (2.2835, 48.8492, 2.3605, 48.8768)
EXTRA_WATER = []                               # populated dynamically by paris/build.py from Seine channels
FAR = []
DROP = re.compile(
    r"Voie Georges-Pompidou|Souterrain|Accès Turbigo|Entrée Rue des Halles|Sortie Turbigo|"
    r"Aire Livraison|Place de Brazzaville|Tunnel des Tuileries|Tunnel de l'Alma"
)

BRIDGES = {  # name: (pattern, lon, lat of mid-channel, deck height over water, half length held at that height)
    "bir_hakeim":     (r"Pont de Bir Hakeim",            2.2876, 48.8558,  9.5,  85),
    "iena":           (r"Pont d'Iéna",                   2.2921, 48.8596,  9.0,  75),
    "alma":           (r"Pont de l'Alma",                2.3018, 48.8635,  9.0,  70),
    "invalides":      (r"Pont des Invalides",            2.3104, 48.8636,  9.0,  65),
    "alexandre_iii":  (r"Pont Alexandre III",            2.3135, 48.8636,  9.2,  75),
    "concorde":       (r"Pont de la Concorde",           2.3195, 48.8633,  9.0,  70),
    "royal":          (r"Pont Royal",                    2.3299, 48.8601,  9.0,  65),
    "neuf":           (r"Pont Neuf",                     2.3414, 48.8572,  9.2,  90),
    "saint_michel":   (r"Pont Saint-Michel",             2.3446, 48.8540,  8.5,  35),
    "change":         (r"Pont au Change",                2.3469, 48.8567,  8.8,  55),
    "petit_pont":     (r"Petit-Pont",                    2.3469, 48.8531,  8.5,  30),
    "notre_dame":     (r"Pont Notre-Dame",               2.3489, 48.8563,  8.8,  55),
    "arcole":         (r"Pont d'Arcole",                 2.3507, 48.8555,  8.8,  45),
    "archeveche":     (r"Pont de l'Archevêché",          2.3515, 48.8515,  8.5,  35),
    "louis_philippe": (r"Pont Louis-Philippe",           2.3544, 48.8538,  8.8,  45),
    "tournelle":      (r"Pont de la Tournelle",          2.3555, 48.8506,  8.8,  55),
    "marie":          (r"Pont Marie",                    2.3574, 48.8529,  8.8,  45),
    "sully":          (r"Pont de Sully",                 2.3592, 48.8501,  9.0,  90),
}

def drop_way(t, lon, lat):
    """Drop subterranean underpasses, pedestrian-only alleys, and private service paths."""
    hw = t.get("highway", "")
    if hw == "living_street":
        return True
    if t.get("motor_vehicle") in ("no", "private", "destination") and hw in ("residential", "unclassified"):
        return True
    if t.get("access") in ("private", "no"):
        return True
    lay = t.get("layer", "0")
    if t.get("tunnel") in ("yes", "building_passage") or lay.startswith("-"):
        return True
    return False

CACHE = "/tmp/endless-drive-paris"
_replaced = []

def solids(proj, D):
    """Collision footprints for hand-modeled landmarks (no generated mesh)."""
    return list(D.get("replaced", []))

def load_buildings(proj, raw):
    """Loaded from the preprocessed paris/build.py cache."""
    data = pickle.load(open(CACHE + "/bld.pkl", "rb"))
    _replaced.clear()
    _replaced.extend(data["replaced"])
    return data["bld"]

# ---- dressing: tasteful Parisian café/theatre/boulevard neon accents (warm & restrained)
ZONES = [  # (lon, lat), radius m, neon sign density, video screen density
    ((2.3045, 48.8708), 520, 0.55, 0.015),     # Champs-Élysées
    ((2.3318, 48.8712), 450, 0.50, 0.010),     # Opéra / Grands Boulevards
    ((2.3455, 48.8710), 480, 0.45, 0.005),     # Grands Boulevards / Bonne Nouvelle
    ((2.3450, 48.8615), 420, 0.42, 0.005),     # Châtelet / Les Halles
    ((2.3440, 48.8530), 420, 0.45, 0.004),     # Saint-Michel / Quartier Latin
    ((2.3335, 48.8535), 400, 0.35, 0.002),     # Saint-Germain-des-Prés
    ((2.3265, 48.8685), 360, 0.32, 0.003),     # Madeleine / Rue Royale
    ((2.3535, 48.8568), 380, 0.38, 0.003),     # Le Marais / Hôtel de Ville
]

# Seine stone & steel arch bridges: Pont Alexandre III is hand-modeled in src/landmarks/paris!
STRUCTURES = {
    "alexandre_iii":  dict(external=True, type="arch", bridge="alexandre_iii",  mid=(2.3135, 48.8636), arches=[(-60, 60)], spring=2.5, steel="tan", reach=95, clear=(-85, 85)),
    "bir_hakeim":     dict(type="arch", bridge="bir_hakeim",     mid=(2.2876, 48.8558), arches=[(-90, -30), (-30, 30), (30, 90)], spring=3.2, steel="grey", reach=105, clear=(-100, 100)),
    "iena":           dict(type="arch", bridge="iena",           mid=(2.2921, 48.8596), arches=[(-75, -45), (-45, -15), (-15, 15), (15, 45), (45, 75)], spring=2.8, steel="tan", reach=90, clear=(-85, 85)),
    "alma":           dict(type="arch", bridge="alma",           mid=(2.3018, 48.8635), arches=[(-70, -24), (-24, 24), (24, 70)], spring=2.8, steel="grey", reach=85, clear=(-80, 80)),
    "invalides":      dict(type="arch", bridge="invalides",      mid=(2.3104, 48.8636), arches=[(-64, -32), (-32, 0), (0, 32), (32, 64)], spring=2.8, steel="tan", reach=80, clear=(-75, 75)),
    "concorde":       dict(type="arch", bridge="concorde",       mid=(2.3195, 48.8633), arches=[(-72, -44), (-44, -16), (-16, 16), (16, 44), (44, 72)], spring=2.8, steel="tan", reach=85, clear=(-80, 80)),
    "royal":          dict(type="arch", bridge="royal",          mid=(2.3299, 48.8601), arches=[(-62, -37), (-37, -12), (-12, 12), (12, 37), (37, 62)], spring=2.8, steel="tan", reach=75, clear=(-70, 70)),
    "neuf":           dict(type="arch", bridge="neuf",           mid=(2.3414, 48.8572), arches=[(-95, -55), (-55, -20), (20, 55), (55, 95)], spring=2.8, steel="tan", reach=115, clear=(-105, 105)),
    "change":         dict(type="arch", bridge="change",         mid=(2.3469, 48.8567), arches=[(-52, -18), (-18, 18), (18, 52)], spring=2.8, steel="tan", reach=65, clear=(-60, 60)),
    "notre_dame":     dict(type="arch", bridge="notre_dame",     mid=(2.3489, 48.8563), arches=[(-52, -18), (-18, 18), (18, 52)], spring=2.8, steel="tan", reach=65, clear=(-60, 60)),
    "tournelle":      dict(type="arch", bridge="tournelle",      mid=(2.3555, 48.8506), arches=[(-56, -20), (-20, 20), (20, 56)], spring=2.8, steel="tan", reach=70, clear=(-65, 65)),
    "sully":          dict(type="arch", bridge="sully",          mid=(2.3592, 48.8501), arches=[(-95, -40), (35, 95)], spring=2.8, steel="grey", reach=115, clear=(-105, 105)),
}

CROWNS = []
EXTRA_LAND = []
FAR_BOX, FAR_STEP = (0, 0, 1, 1), 1000.0
def far_height(x, z, k): return 20.0, 1885

# Named places: lon, lat, heading in degrees clockwise from north
PLACES = {
    "champs_elysees": (2.30351, 48.87109, 296),   # Avenue des Champs-Élysées sweeping uphill straight at Arc de Triomphe!
    "eiffel":         (2.29160, 48.86010, 134),   # Pont d'Iéna heading straight across the Seine toward the Eiffel Tower!
    "concorde":       (2.32048, 48.86460,  25),   # Place de la Concorde approaching the Obelisk of Luxor & fountains!
    "louvre":         (2.33480, 48.85985, 110),   # Quai François Mitterrand along the Louvre & Cour Napoléon!
    "seine":          (2.30850, 48.86272, 270),   # Quai d'Orsay cruising west along the Seine quays toward Eiffel Tower!
    "notre_dame":     (2.34780, 48.85240,  72),   # Quai de Montebello approaching Notre-Dame de Paris across the Seine!
    "alexandre_iii":  (2.31345, 48.86265,   5),   # Pont Alexandre III heading north between gilded Pegasus pylons to Grand Palais!
}
SPAWN = "champs_elysees"
HOME = (2.3195, 48.8658)                         # Place de la Concorde / Champs-Élysées
ATTRIBUTION = ["Map data (c) OpenStreetMap contributors, ODbL 1.0"]
