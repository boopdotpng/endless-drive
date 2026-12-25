#!/usr/bin/env python
"""Bakes Central Paris through build_city.py with River Seine (Île de la Cité & Île Saint-Louis),
drivable Pont d'Iéna, warm Haussmann limestone architecture, and Parisian signage.
Usage: tools/.venv/bin/python tools/mapdata/paris/build.py [net] [heights] [geo]"""
import inspect, json, math, os, pickle, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "..")]
os.environ["CITY"] = "paris"

import numpy as np
import shapely
from shapely import STRtree
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import unary_union
import build_city as bc

RAW_PARIS = os.path.join(bc.RAW, "paris")

# ------------------------------------------------------------------ landmarks suppressed from generic OSM buildings
# (id, lon, lat, heading_deg, half_x, half_z, osm_ids, solid_collision)
# Matches src/landmarks/paris/paris_landmarks.gd footprints so zero overlap occurs!
LANDMARKS = [
    ("eiffel_tower",      2.29451, 48.85826,  45.0,  72.0,  72.0, {5013364, 308021389, 308145239, 308145258, 308145259, 69034127, 69034135, 69034179, 69034180, 335260394}, False),
    ("arc_de_triomphe",   2.29503, 48.87375, 295.6,  28.0,  16.0, {226413508}, True),
    ("louvre_pyramid",    2.33576, 48.86106, 295.6,  38.0,  38.0, {375076234, 53815259, 53815260, 53815261}, True),
    ("concorde_obelisk",  2.32124, 48.86563, 295.6,  14.0,  14.0, set(), False),
    ("notre_dame",        2.34993, 48.85288, 292.0,  34.0,  70.0, {201611261, 201611269, 201611270, 201754177, 201754180, 1340842277}, True),
    ("grand_palais",      2.31264, 48.86620,   4.5,  54.0, 122.0, {56185523}, True),
    ("invalides_dome",    2.31254, 48.85506,   4.5,  32.0,  42.0, {112452790, 64955027}, True),
    ("pont_alexandre_iii",2.31355, 48.86365,   4.5,  20.0,  80.0, set(), False),
]

# ------------------------------------------------------------------ River Seine channels (around Île de la Cité & Île Saint-Louis)
SEINE_MAIN = [
    (2.2750, 48.8445), (2.2815, 48.8505), (2.2876, 48.8558), (2.2921, 48.8596),
    (2.2970, 48.8622), (2.3018, 48.8635), (2.3065, 48.8638), (2.3104, 48.8636),
    (2.3135, 48.8636), (2.3195, 48.8633), (2.3250, 48.8617), (2.3299, 48.8601),
    (2.3333, 48.8593), (2.3376, 48.8584), (2.3417, 48.8576), (2.3469, 48.8567),
    (2.3489, 48.8562), (2.3507, 48.8555), (2.3544, 48.8538), (2.3574, 48.8529),
    (2.3607, 48.8506), (2.3665, 48.8465),
]
SEINE_SOUTH = [
    (2.3376, 48.8584), (2.3408, 48.8565), (2.3446, 48.8540), (2.3469, 48.8531),
    (2.3489, 48.8524), (2.3515, 48.8515), (2.3555, 48.8506), (2.3580, 48.8498),
    (2.3618, 48.8490), (2.3665, 48.8465),
]
SEINE_MID = [
    (2.3518, 48.8514), (2.3526, 48.8533), (2.3536, 48.8543),
]

def build_seine_water():
    """Reconstruct the exact River Seine channel + branches around Île de la Cité & Île Saint-Louis."""
    R = json.load(open(os.path.join(RAW_PARIS, "roads.json")))["elements"]
    B = json.load(open(os.path.join(RAW_PARIS, "buildings.json")))["elements"]

    cl_main = LineString([bc.proj(lo, la) for lo, la in SEINE_MAIN])
    cl_south = LineString([bc.proj(lo, la) for lo, la in SEINE_SOUTH])
    cl_mid = LineString([bc.proj(lo, la) for lo, la in SEINE_MID])
    cl_all = unary_union([cl_main, cl_south, cl_mid])
    corridor = unary_union([cl_main.buffer(115.0), cl_south.buffer(68.0), cl_mid.buffer(42.0)])

    obs = []
    non_br_roads = []
    for e in R:
        t = e.get("tags", {})
        nm = t.get("name", "")
        if bc.CITY.DROP.search(nm):
            continue
        if t.get("bridge", "no") != "no" or t.get("tunnel") in ("yes", "building_passage"):
            continue
        if str(t.get("layer", "0")).startswith("-"):
            continue
        if nm.startswith("Pont ") or nm.startswith("Petit-Pont"):
            continue
        ln = LineString([bc.proj(g["lon"], g["lat"]) for g in e["geometry"]])
        if ln.intersects(cl_all.buffer(16.0)):
            continue
        if ln.intersects(corridor):
            obs.append(ln.buffer(9.5))
            non_br_roads.append(ln.buffer(6.5))

    cx0, cz0, cx1, cz1 = corridor.bounds
    for e in B:
        if e["type"] != "way" or len(e.get("geometry", [])) < 4:
            continue
        t = e.get("tags", {})
        if t.get("building") in ("boat", "houseboat", "bridge", "roof") or t.get("location") == "underground":
            continue
        if str(t.get("layer", "0")).startswith("-"):
            continue
        g0 = e["geometry"][0]
        if not (2.272 < g0["lon"] < 2.368 and 48.844 < g0["lat"] < 48.867):
            continue
        pts = [bc.proj(g["lon"], g["lat"]) for g in e["geometry"]]
        p = Polygon(pts).buffer(0)
        if p.area < 30 or not p.intersects(corridor):
            continue
        if p.intersects(cl_all.buffer(18.0)):
            continue
        obs.append(p.buffer(5.5))

    raw_river = corridor.difference(unary_union(obs))
    parts = [g for g in (raw_river.geoms if raw_river.geom_type == "MultiPolygon" else [raw_river])
             if g.intersects(cl_all) and g.area > 3000]
    seine = unary_union(parts).buffer(-8, quad_segs=4).buffer(11, quad_segs=4).buffer(-3, quad_segs=4)
    if non_br_roads:
        seine = seine.difference(unary_union(non_br_roads))
    parts = [g for g in (seine.geoms if seine.geom_type == "MultiPolygon" else [seine])
             if g.intersects(cl_all) and g.area > 4000]
    seine = unary_union(parts).simplify(3.0)

    # build_city.py constructs Polygon(q) from each entry in EXTRA_WATER, which only takes exterior rings.
    # To preserve Île de la Cité & Île Saint-Louis as dry land islands, split the Seine around any interior holes!
    waters = []
    def emit_poly_no_holes(poly):
        if not poly.interiors:
            if poly.area > 2000:
                waters.append(list(poly.exterior.coords))
            return
        # Cut along the centroid X of the first hole so each half loses the hole cleanly
        hx = Polygon(poly.interiors[0]).centroid.x
        x0, z0, x1, z1 = poly.bounds
        left = poly.intersection(shapely.geometry.box(x0 - 10, z0 - 10, hx, z1 + 10))
        right = poly.intersection(shapely.geometry.box(hx, z0 - 10, x1 + 10, z1 + 10))
        for side in (left, right):
            for g in (side.geoms if side.geom_type == "MultiPolygon" else [side]):
                if g.geom_type == "Polygon" and g.area > 2000:
                    emit_poly_no_holes(g)

    for g in (seine.geoms if seine.geom_type == "MultiPolygon" else [seine]):
        if g.geom_type == "Polygon":
            emit_poly_no_holes(g)

    bc.log("Seine water km2 %.2f, split polygons %d (islands preserved!)" % (seine.area / 1e6, len(waters)))
    return waters, seine, cl_all

# ------------------------------------------------------------------ Paris topography (m above Seine y=0)
SPOT_ELEV = [
    # Seine quays & embankments (classic 5.5m stone quays above water)
    (2.286, 48.855, 5.4), (2.292, 48.859, 5.5), (2.297, 48.862, 5.5), (2.302, 48.863, 5.5),
    (2.310, 48.863, 5.6), (2.314, 48.863, 5.6), (2.320, 48.863, 5.6), (2.330, 48.860, 5.6),
    (2.336, 48.859, 5.6), (2.342, 48.857, 5.6), (2.349, 48.854, 5.6), (2.355, 48.852, 5.6),
    (2.360, 48.850, 5.6),
    # Île de la Cité & Île Saint-Louis
    (2.346, 48.855, 6.2), (2.350, 48.853, 6.2), (2.356, 48.852, 6.2),
    # Champ de Mars, Eiffel Tower, Esplanade des Invalides
    (2.294, 48.858, 6.4), (2.298, 48.855, 7.2), (2.303, 48.852, 8.2), (2.312, 48.855, 7.5),
    (2.313, 48.860, 6.5), (2.285, 48.850, 7.0),
    # Place de la Concorde, Tuileries, Louvre, Palais Royal, Châtelet, Marais
    (2.321, 48.866, 6.6), (2.327, 48.864, 6.8), (2.336, 48.861, 7.0), (2.345, 48.860, 7.5),
    (2.355, 48.857, 8.0), (2.360, 48.863, 9.0),
    # Champs-Élysées gentle climb to Place Charles de Gaulle (Arc de Triomphe hilltop!)
    (2.314, 48.868, 8.2), (2.309, 48.870, 10.5), (2.303, 48.871, 14.5), (2.298, 48.873, 18.5),
    (2.295, 48.874, 21.0), (2.289, 48.876, 19.5), (2.295, 48.878, 20.0),
    # Colline de Chaillot / Trocadéro (overlooking the Eiffel Tower across the Seine!)
    (2.288, 48.863, 17.5), (2.285, 48.866, 20.0), (2.291, 48.868, 18.0), (2.284, 48.872, 18.5),
    # Right Bank: Madeleine, Opéra, Saint-Lazare, Grands Boulevards, République
    (2.325, 48.870, 8.8), (2.332, 48.872, 10.2), (2.325, 48.876, 13.5), (2.312, 48.876, 15.0),
    (2.338, 48.876, 14.0), (2.348, 48.873, 11.5), (2.358, 48.873, 12.5),
    # Left Bank: Saint-Germain, Quartier Latin, Panthéon slope
    (2.325, 48.855, 8.5), (2.334, 48.853, 9.2), (2.344, 48.850, 12.0), (2.350, 48.848, 16.0),
    (2.320, 48.848, 11.0), (2.308, 48.848, 10.0),
]

def paris_heights(land):
    """Smooth Central Paris elevation grid (m above Seine water y=0)."""
    C = 32.0
    k = int(C / bc.STEP)
    xs = bc.GX0 + C * np.arange((bc.GNX - 1) // k + 1)
    zs = bc.GZ0 + C * np.arange((bc.GNZ - 1) // k + 1)
    XX, ZZ = np.meshgrid(xs, zs)
    P = np.stack([XX.ravel(), ZZ.ravel()], 1)
    X = np.array([bc.proj(lo, la) for lo, la, _ in SPOT_ELEV])
    Y = np.array([v for _, _, v in SPOT_ELEV])

    g = np.zeros(len(P))
    at = np.zeros(len(X))
    for s in (1800.0, 900.0, 420.0, 210.0):
        r = Y - at
        eps = 1e-6 if s > 1200 else 0.25
        w_p = np.exp(-((P[:, None] - X[None]) ** 2).sum(2) / (2 * s * s))
        g += (w_p @ r) / (w_p.sum(1) + eps)
        w_x = np.exp(-((X[:, None] - X[None]) ** 2).sum(2) / (2 * s * s))
        at += (w_x @ r) / (w_x.sum(1) + eps)

    h = np.clip(g.reshape(XX.shape), 5.0, 28.0)
    h = bc.gauss(h, 1.6)
    h = bc.gauss(bc.upsample(h, k), 2.4)
    return h.astype(np.float64)

# ------------------------------------------------------------------ buildings preprocessing
def parse_m(val):
    if not val:
        return 0.0
    m = re.match(r"\s*([0-9]+(?:\.[0-9]+)?)", str(val))
    return float(m.group(1)) if m else 0.0

def default_height(cx, cz, area, t):
    """Classic Parisian Haussmann 6-storey scale (~18-24m) when OSM omits height/levels."""
    r = math.sin(cx * 0.137 + cz * 0.293) * 43758.5453
    r = r - math.floor(r)
    btype = t.get("building", "yes")
    if btype in ("garage", "shed", "kiosk", "hut", "toilets", "pavilion"):
        return 3.8 + 1.8 * r
    if btype in ("church", "cathedral"):
        return 24.0 + 7.0 * r
    # Haussmann grand boulevard blocks: uniform 18-24m cornice line with subtle variation!
    return 18.0 + 5.5 * r + (2.5 if area > 850 else 0.0)

def year_of(cx, cz, h, t):
    """Assign era so CityMaterials.facade() gives warm classic Haussmann masonry everywhere in Central Paris."""
    if h > 55.0:
        return 1978
    return 1885

def prepare_buildings(seine):
    """Parse OSM buildings.json: keep classic Haussmann blocks, drop underground metro boxes & boats, suppress landmarks."""
    raw = json.load(open(os.path.join(RAW_PARIS, "buildings.json")))["elements"]

    lm_polys = []
    lm_osm = set()
    for lid, lon, lat, hdg, hx, hz, oids, solid in LANDMARKS:
        lm_osm |= oids
        cx, cz = bc.proj(lon, lat)
        a = math.radians(hdg)
        rx, rz = math.cos(a), math.sin(a)
        bx, bz = -math.sin(a), math.cos(a)
        pts = [(cx + sx * hx * rx + sz * hz * bx, cz + sx * hx * rz + sz * hz * bz)
               for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        lm_polys.append((lid, Polygon(pts), solid))
    lm_union = unary_union([p for _, p, _ in lm_polys])

    main_blds = []
    part_blds = []
    for e in raw:
        if e["type"] != "way" or len(e.get("geometry", [])) < 4:
            continue
        t = e.get("tags", {})
        if t.get("location") == "underground" or str(t.get("layer", "0")).startswith("-"):
            continue
        btype = t.get("building", "")
        if btype in ("roof", "bridge", "houseboat", "boat", "ruins", "transportation", "train_station") or t.get("man_made") == "pier":
            continue
        if "Métro" in t.get("name", "") or "Charles de Gaulle — Étoile" in t.get("name", ""):
            continue
        pts = [bc.proj(g["lon"], g["lat"]) for g in e["geometry"]]
        p = Polygon(pts).buffer(0)
        if p.is_empty or p.area < 16.0:
            continue
        if p.geom_type == "MultiPolygon":
            p = max(p.geoms, key=lambda g: g.area)
        if p.geom_type != "Polygon" or p.area < 16.0:
            continue
        h = parse_m(t.get("height"))
        if h <= 0.0:
            lv = parse_m(t.get("building:levels"))
            if lv > 0.0:
                h = lv * 3.35 + 1.8
        if "building" in t:
            main_blds.append((e["id"], p, h, t))
        elif "building:part" in t and t.get("building:part") not in ("roof", "corridor", "verticalpassage"):
            part_blds.append((e["id"], p, h, t))

    # Upgrade main building heights from enclosed building:part heights
    if part_blds and main_blds:
        ptree = STRtree([b[1] for b in part_blds])
        upgraded = []
        for eid, p, h, t in main_blds:
            for k in ptree.query(p, predicate="intersects"):
                ph = part_blds[k][2]
                if ph > h and part_blds[k][1].representative_point().within(p.buffer(1.0)):
                    h = ph
            upgraded.append((eid, p, h, t))
        main_blds = upgraded

    # Keep standalone building:parts (Louvre palace wings, courtyard palaces modeled as relations in OSM!)
    if main_blds and part_blds:
        mtree = STRtree([b[1] for b in main_blds])
        for eid, p, h, t in part_blds:
            if p.area < 45.0:
                continue
            if not len(mtree.query(p.representative_point(), predicate="intersects")):
                main_blds.append((eid, p, h, t))

    out = []
    replaced = []
    for eid, p, h, t in main_blds:
        if seine.contains(p.representative_point()):
            continue
        if eid in lm_osm or lm_union.intersects(p.representative_point()):
            if p.area > 30:
                replaced.append(p.simplify(0.6))
            continue
        cx, cz = p.centroid.x, p.centroid.y
        if h < 3.5:
            h = default_height(cx, cz, p.area, t)
        # Keep Central Paris faithfully Haussmann (no accidental 300m OSM glitches outside Eiffel/Montparnasse)
        h = min(h, 42.0 if cx > -2400 else 105.0)
        yr = year_of(cx, cz, h, t)
        out.append((p.simplify(0.45), h, yr))

    # Solid collision footprints for key enclosed landmarks
    for lid, poly, solid in lm_polys:
        if solid:
            replaced.append(poly)

    os.makedirs(bc.CACHE, exist_ok=True)
    pickle.dump({"bld": out, "replaced": replaced}, open(bc.CACHE + "/bld.pkl", "wb"))
    bc.log("prepared Paris buildings:", len(out), "replaced landmark footprints:", len(replaced))

# ------------------------------------------------------------------ Parisian 1986 sign atlas (real French words, no brands)
PARIS_SIGNS = [
    "BRASSERIE", "CAFÉ DE PARIS", "BOULANGERIE", "BISTROT", "CINÉMA", "THÉÂTRE",
    "OPÉRA NUIT", "LIBRAIRIE", "PÂTISSERIE", "GALERIE D'ART", "HÔTEL ROYAL", "LE JAZZ CLUB",
    "NUIT BLANCHE", "CABARET", "LA SEINE", "FLEURISTE", "CAFE FLORE", "DISQUAIRE",
    "CHAMPS ÉLYSÉES", "RIVE GAUCHE", "MONTMARTRE", "CONCORDE", "ATELIER 86", "BAR À VINS",
    "CRÊPERIE", "SALON DE THÉ", "BIJOUTERIE", "L'ÉTOILE", "PONT NEUF", "LA LANTERNE",
    "VELOURS", "MINUIT FM",
]

# ------------------------------------------------------------------ Paris Haussmann dressing & right-hand traffic
def patch_paris_dressing():
    """Patch city_props (Paris signage, no NYC water tanks) and city_mesh (warm Haussmann limestone palette)."""
    import city_props, city_mesh as cm

    psrc = inspect.getsource(city_props.place)
    psrc = psrc.replace('pr.add("tank",', 'False and pr.add("tank",')
    pg = dict(vars(city_props))
    exec(psrc, pg)
    city_props.place = pg["place"]
    city_props.SIGN_WORDS[:] = PARIS_SIGNS

    # Warm Haussmann Lutetian limestone ("Pierre de Paris"), cream sandstone, pale ochre, slate accents
    cm.TINTS = np.array([
        [0.80, 0.75, 0.65],  # Classic Lutetian cream limestone
        [0.76, 0.70, 0.59],  # Warm golden Parisian stone
        [0.73, 0.69, 0.61],  # Pale Haussmann ashlar
        [0.69, 0.63, 0.53],  # Weathered sandstone / Marais limestone
        [0.78, 0.74, 0.67],  # Bright Champs-Élysées cream facade
        [0.65, 0.60, 0.52],  # Older Rive Gauche warm stone
        [0.54, 0.53, 0.52],  # Slate-grey mansard / stone accent
    ])
    cm.GLASS = np.array([
        [0.28, 0.36, 0.44],
        [0.24, 0.32, 0.40],
        [0.34, 0.41, 0.46],
        [0.38, 0.43, 0.48],
        [0.22, 0.28, 0.34],
    ])
    os.environ["SIGNS"] = "1"

def stage_net():
    waters, seine, cl = build_seine_water()
    bc.CITY.EXTRA_WATER[:] = waters
    bc.build_heights = paris_heights
    prepare_buildings(seine)
    bc.stage_net()

    # Post-process ways:
    # 1. Inject drivable Pont d'Iéna snapped to EXACT OSM road node tuples on Quai Jacques Chirac & Place de Varsovie!
    # 2. Ensure every road segment crossing the Seine is flagged as a bridge (br=True, order>=1)
    #    so bridge approaches and mid-river spans stay elevated smoothly above the water.
    D = pickle.load(open(bc.CACHE + "/a.pkl", "rb"))
    def snap_osm_node(target_lon, target_lat):
        best_p, best_d = None, 1e9
        for w in D["ways"]:
            for p in w["pts"]:
                d = math.hypot((p[0] - target_lon) * 73300, (p[1] - target_lat) * 111200)
                if d < best_d:
                    best_d = d
                    best_p = p
        return best_p, best_d

    p_south, d_s = snap_osm_node(2.292810, 48.858842)
    p_north, d_n = snap_osm_node(2.291301, 48.860422)
    iena_pts = [
        (p_south[0] + (p_north[0] - p_south[0]) * i / 4.0, p_south[1] + (p_north[1] - p_south[1]) * i / 4.0)
        for i in range(5)
    ]
    iena_pts[0], iena_pts[-1] = p_south, p_north
    D["ways"].append(dict(
        id=999000001, pts=iena_pts, cls=1, fw=2, bw=2, one=False, br=True, order=1,
        name="Pont d'Iéna", nm="Pont d'Iéna|Pont d'Iéna|", hw="primary", core=True, tun=False,
    ))
    bc.log("snapped Pont d'Iéna endpoints (d_s=%.1fm, d_n=%.1fm)" % (d_s, d_n))

    fixed = 0
    seine_shrunk = seine.buffer(-2.5)
    for w in D["ways"]:
        ln = LineString([bc.proj(*p) for p in w["pts"]])
        nm = w["name"]
        if (ln.intersects(seine_shrunk) or nm.startswith("Pont ") or nm.startswith("Petit-Pont")) and not w["br"]:
            w["br"] = True
            w["order"] = max(1, w["order"])
            fixed += 1
    bc.log("added drivable Pont d'Iéna + tagged %d river-crossing segments as bridges" % fixed)
    pickle.dump(D, open(bc.CACHE + "/a.pkl", "wb"))

def stage_heights():
    bc.stage_heights()

def stage_geo():
    patch_paris_dressing()
    bc.stage_geo()

if __name__ == "__main__":
    os.makedirs(bc.CACHE, exist_ok=True)
    os.makedirs(bc.OUT, exist_ok=True)
    for s in sys.argv[1:] or ["net", "heights", "geo"]:
        globals()["stage_" + s]()
        bc.log("done", s)
