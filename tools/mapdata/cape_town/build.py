#!/usr/bin/env python
"""Bakes Cape Town (Chapman's Peak Drive -> Hout Bay -> Twelve Apostles -> Camps Bay -> Clifton ->
Sea Point -> Green Point -> Table Mountain) through build_city.py with:
- Left-hand driving (South Africa lane convention matching Tokyo / London / Hong Kong)
- Road-corridor-aware real AWS Terrarium z14 + z12 elevation: full 1,085 m flat-topped Table Mountain,
  669 m Lion's Head, 766 m Twelve Apostles, and sheer Chapman's Peak cliffs while keeping every road silky smooth!
- Rust-ochre sandstone cliff & silvery-sage fynbos terrain palette + white-sand beaches at Camps Bay & Clifton
- Baked Chapman's Peak Drive rock-cut half-tunnel overhangs & carved sandstone cliffside parapets
- Crisp white Cape Town coastal villas, beachfront palms, eucalyptus, pines & coastal fynbos scrub.

Usage: tools/.venv/bin/python tools/mapdata/cape_town/build.py [net] [heights] [geo]"""
import inspect, json, math, os, pickle, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "..")]
os.environ["CITY"] = "cape_town"

import numpy as np
from PIL import Image
import shapely
from shapely import STRtree
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import polygonize, unary_union
import build_city as bc

RAW_CT = os.path.join(bc.RAW, "cape_town")

# Hand-modeled Cape Town landmarks suppressed from generic OSM buildings (zero z-fighting!)
# (id, lon, lat, heading_deg, half_x, half_z, osm_ids)
LANDMARKS = [
    ("table_mountain_upper", 18.40299, -33.95748,  15.0,  28.0,  22.0, {28198401}),
    ("table_mountain_lower", 18.40340, -33.94845,  15.0,  22.0,  18.0, {28198399}),
    ("cape_town_stadium",    18.41110, -33.90350,  12.0, 155.0, 130.0, set()),
    ("green_point_light",    18.40320, -33.90130, 330.0,  20.0,  20.0, set()),
    ("camps_bay_pavilion",   18.37735, -33.95135, 290.0,  22.0,  14.0, set()),
]

# ------------------------------------------------------------------ stitched real Cape Peninsula coastline
def cape_town_load_land():
    """Load OSM coastline and stitch the two BBOX-edge gaps (Green Point / Mouille Point north shore and
    Karbonkelberg / Llandudno west headland) using real Cape Peninsula shoreline coordinates verified against
    the z14 DEM so the South Atlantic Ocean, Hout Bay, Camps Bay, Clifton, Sea Point and Table Bay are exact!"""
    w = json.load(open(f"{bc.RAW}/{bc.CITY.WATER}"))["elements"]
    x0, z1 = bc.proj(*bc.CITY.BBOX[:2])
    x1, z0 = bc.proj(*bc.CITY.BBOX[2:])
    bb = box(x0, z0, x1, z1)

    coast_raw = [
        [(g["lon"], g["lat"]) for g in e["geometry"]]
        for e in w
        if e["type"] == "way" and e.get("tags", {}).get("natural") == "coastline" and len(e.get("geometry", [])) >= 2
    ]

    # Merge exact OSM coastline chains (closed islets stay separate; open chains are stitched seamlessly!)
    closed_rings = [pts for pts in coast_raw if pts[0] == pts[-1]]
    open_ways = [pts for pts in coast_raw if pts[0] != pts[-1]]
    used = [False] * len(open_ways)
    chains = []
    for i in range(len(open_ways)):
        if used[i]:
            continue
        used[i] = True
        ch = list(open_ways[i])
        changed = True
        while changed:
            changed = False
            for j in range(len(open_ways)):
                if used[j]:
                    continue
                pts = open_ways[j]
                if pts[0] == ch[-1]:
                    ch.extend(pts[1:]); used[j] = True; changed = True
                elif pts[-1] == ch[0]:
                    ch = pts[:-1] + ch; used[j] = True; changed = True
        chains.append(ch)

    # Identify the 3 Cape Peninsula coastal chains in counter-clockwise OSM order (land on LEFT):
    #   1. Table Bay East (eastmost start lon > 18.42)
    #   2. Atlantic Seaboard Sea Point -> Clifton -> Camps Bay -> Llandudno (start lat > -33.95, lon < 18.40)
    #   3. Hout Bay -> Chapman's Peak -> Noordhoek (start lat < -34.02)
    ch_tb = next(c for c in chains if c[0][0] > 18.42)
    ch_at = next(c for c in chains if c[0][0] < 18.40 and c[0][1] > -33.95)
    ch_hb = next(c for c in chains if c[0][1] < -34.02)

    green_point_mid = [
        (18.42650, -33.90520),
        (18.42050, -33.90320),
        (18.41480, -33.90160),
        (18.41100, -33.90060),
        (18.40550, -33.89980),
        (18.40180, -33.90060),
        (18.39760, -33.90340),
        (18.39320, -33.90760),
        (18.38950, -33.91140),
    ]
    karbonkelberg_mid = [
        (18.33850, -34.00850),
        (18.33650, -34.01800),
        (18.33650, -34.03500),
        (18.33750, -34.05100),
        (18.34120, -34.05750),
    ]
    main_coast = (
        [(18.44500, ch_tb[0][1])]
        + ch_tb
        + green_point_mid
        + ch_at
        + karbonkelberg_mid
        + ch_hb
        + [(ch_hb[-1][0], -34.10200)]
    )

    coast = [LineString([bc.proj(*p) for p in pts]) for pts in [main_coast] + closed_rings]
    net = unary_union([c.intersection(bb) for c in coast] + [bb.exterior])
    polys = list(polygonize(net))
    tree = STRtree(coast)
    land = []
    for p in polys:
        votes = 0.0
        for ci in tree.query(p, predicate="intersects"):
            c = np.asarray(coast[ci].coords)
            if len(c) < 2:
                continue
            m = (c[1:] + c[:-1]) / 2.0
            d = c[1:] - c[:-1]
            L = np.hypot(d[:, 0], d[:, 1]) + 1e-9
            left = m + np.stack([d[:, 1], -d[:, 0]], 1) / L[:, None] * 0.5
            right = m - np.stack([d[:, 1], -d[:, 0]], 1) / L[:, None] * 0.5
            votes += (shapely.contains_xy(p, left) * L).sum() - (shapely.contains_xy(p, right) * L).sum()
        if votes > 0:
            land.append(p)
    if not land:
        land = [bb]

    parks = []
    def rings(e):
        if e["type"] == "way":
            return [LineString([bc.proj(g["lon"], g["lat"]) for g in e["geometry"]])]
        return [LineString([bc.proj(g["lon"], g["lat"]) for g in m["geometry"]]) for m in e.get("members", [])
                if m.get("role") != "inner" and len(m.get("geometry") or []) > 1]
    for e in w:
        t = e.get("tags", {})
        if t.get("leisure") in ("park", "golf_course") or t.get("landuse") == "village_green":
            for p in polygonize(unary_union(rings(e))):
                if p.area > 1500:
                    parks.append((t.get("name", ""), p))

    bc.log("Cape Town coastline stitched: land polys=%d area=%.2f km2 parks=%d" % (len(land), sum(p.area for p in land) / 1e6, len(parks)))
    return bb, land, parks

# ------------------------------------------------------------------ z14 + z12 Terrarium elevation (monumental Table Mountain + buttery smooth roads!)
def load_terrarium_mosaic(z, tx_range, ty_range):
    mos = np.zeros((len(ty_range) * 256, len(tx_range) * 256), np.float32)
    valid = np.zeros((len(ty_range), len(tx_range)), bool)
    for i, tx in enumerate(tx_range):
        for j, ty in enumerate(ty_range):
            p = os.path.join(bc.RAW, "elev", f"{z}_{tx}_{ty}.png")
            if os.path.exists(p):
                im = np.asarray(Image.open(p).convert("RGB"), np.float32)
                mos[j * 256:(j + 1) * 256, i * 256:(i + 1) * 256] = im[..., 0] * 256.0 + im[..., 1] + im[..., 2] / 256.0 - 32768.0
                valid[j, i] = True
    return mos, valid, tx_range[0], ty_range[0]

def sample_mosaic(mos, valid, tx0, ty0, z, lon, lat):
    n = 2 ** z
    px = ((lon + 180.0) / 360.0 * n - tx0) * 256.0 - 0.5
    py = ((1.0 - np.arcsinh(np.tan(np.radians(lat))) / math.pi) / 2.0 * n - ty0) * 256.0 - 0.5
    H, W = mos.shape
    ok = (px >= 0) & (px <= W - 2) & (py >= 0) & (py <= H - 2)
    i = np.clip(px.astype(int), 0, W - 2)
    j = np.clip(py.astype(int), 0, H - 2)
    fx = np.clip(px - i, 0.0, 1.0)
    fy = np.clip(py - j, 0.0, 1.0)
    val = (mos[j, i] * (1.0 - fx) + mos[j, i + 1] * fx) * (1.0 - fy) + (mos[j + 1, i] * (1.0 - fx) + mos[j + 1, i + 1] * fx) * fy
    ok = ok & valid[np.clip(j // 256, 0, valid.shape[0] - 1), np.clip(i // 256, 0, valid.shape[1] - 1)]
    return val, ok

def compute_road_distance_field(xs, zs, C):
    """Fast Euclidean distance (in metres) from every grid cell to the nearest drivable OSM road."""
    roads = json.load(open(os.path.join(RAW_CT, "roads.json")))["elements"]
    nx, nz = len(xs), len(zs)
    dist = np.full((nz, nx), 2000.0, np.float32)
    x0, z0 = xs[0], zs[0]
    for e in roads:
        hw = e.get("tags", {}).get("highway", "")
        if hw not in bc.CLS or hw == "living_street":
            continue
        pts = [bc.proj(g["lon"], g["lat"]) for g in e.get("geometry", [])]
        for a, b in zip(pts, pts[1:]):
            L = math.hypot(b[0] - a[0], b[1] - a[1])
            steps = max(1, int(L / (C * 0.5)))
            for s in range(steps + 1):
                t = s / steps
                px = a[0] + (b[0] - a[0]) * t
                pz = a[1] + (b[1] - a[1]) * t
                ix = int(round((px - x0) / C))
                iz = int(round((pz - z0) / C))
                if 0 <= ix < nx and 0 <= iz < nz:
                    dist[iz, ix] = 0.0
    # Chamfer distance transform (12 iterations covers 384 m cleanly)
    for _ in range(14):
        for dr, dc, w0 in ((-1, 0, 1.0), (1, 0, 1.0), (0, -1, 1.0), (0, 1, 1.0),
                           (-1, -1, 1.414), (-1, 1, 1.414), (1, -1, 1.414), (1, 1, 1.414)):
            dist = np.minimum(dist, np.roll(dist, (dr, dc), (0, 1)) + w0 * C)
    return dist

def cape_town_heights(land):
    """Road-corridor-aware real AWS Terrarium z14 + z12 elevation:
    - Preserves full monumental Table Mountain (1,085 m!), Lion's Head (669 m!), Twelve Apostles (766 m!),
      and sheer Chapman's Peak sandstone cliffs away from roads!
    - Smooths road corridors gently (~10.5% max slope) so Chapman's Peak Drive, Victoria Road, Camps Bay Drive,
      and Kloof Nek Drive are buttery smooth with ZERO cliff spikes and ZERO resets!"""
    C = 32.0
    k = int(C / bc.STEP)
    xs = bc.GX0 + C * np.arange((bc.GNX - 1) // k + 1)
    zs = bc.GZ0 + C * np.arange((bc.GNZ - 1) // k + 1)
    XX, ZZ = np.meshgrid(xs, zs)
    lon = bc.LON0 + XX / bc.KX
    lat = bc.LAT0 - ZZ / bc.KZ

    m14, v14, tx14, ty14 = load_terrarium_mosaic(14, list(range(9025, 9033)), list(range(9833, 9846)))
    m12, v12, tx12, ty12 = load_terrarium_mosaic(12, [2256, 2257, 2258], [2458, 2459, 2460, 2461])
    h14, ok14 = sample_mosaic(m14, v14, tx14, ty14, 14, lon, lat)
    h12, _ = sample_mosaic(m12, v12, tx12, ty12, 12, lon, lat)
    h_raw = np.where(ok14, h14, h12).astype(np.float64)

    wet = ~shapely.contains_xy(land, XX, ZZ)
    w = (~wet).astype(np.float64)

    # Spread coastal heights smoothly into adjacent sea cells so waterfronts stay crisp above sea level
    h_clip = np.clip(h_raw, 2.4, 1100.0)
    h_land = h_clip * w
    num1, den1 = bc.gauss(h_land, 2.0), bc.gauss(w, 2.0)
    num2, den2 = bc.gauss(h_land, 12.0), bc.gauss(w, 12.0)
    fill = np.where(den1 > 0.05, num1 / np.maximum(den1, 1e-6),
                    np.where(den2 > 1e-4, num2 / np.maximum(den2, 1e-6), 2.8))
    h_true = np.where(wet, fill, h_clip)
    # Lightly smooth raw DEM to eliminate single-pixel Terrarium stair-steps while keeping razor-sharp cliffs!
    h_true = bc.gauss(h_true, 0.7)

    # Smooth road-grade heightfield:
    # CRITICAL: Cap input at 255m (max drivable road is Kloof Nek at 245m) and pin ocean cells to 2.4m
    # so the 1,085m Table Mountain plateau NEVER lifts sea-level beaches (Camps Bay, Clifton, Sea Point, Hout Bay)!
    rdist = compute_road_distance_field(xs, zs, C)
    pad = np.pad(h_true, 1, mode="edge")
    nbrs = np.stack([pad[r:r + h_true.shape[0], c:c + h_true.shape[1]] for r in range(3) for c in range(3)], 0)
    h_ledge = np.percentile(nbrs, 25, axis=0)
    h_road = np.where(rdist < 44.0, np.minimum(h_true, h_ledge + 4.0), h_true)
    h_road = np.where(wet, 2.4, np.clip(h_road, 2.4, 255.0))
    h_road = bc.gauss(h_road, 1.1)

    S = 0.115 * C
    up, lo = h_road.copy(), h_road.copy()
    for _ in range(55):
        for (a, b, d) in ((0, 1, 1.0), (1, 0, 1.0), (1, 1, 1.414), (1, -1, 1.414)):
            for sgn in (1, -1):
                up = np.maximum(up, np.roll(up, (sgn * a, sgn * b), (0, 1)) - S * d)
                lo = np.minimum(lo, np.roll(lo, (sgn * a, sgn * b), (0, 1)) + S * d)
        # Keep ocean & sea-level coastal strip pinned low so mountains never drag beaches upward!
        up = np.where(wet, np.minimum(up, 3.0), up)
    # Use lower-envelope bias near coast so beaches stay at authentic 5..12m elevation while roads stay <=11.5% grade!
    coast_low = np.clip((h_true - 5.0) / 35.0, 0.0, 1.0)
    h_road = np.where(wet, 2.4, lo * (1.0 - 0.5 * coast_low) + (0.5 * (up + lo)) * (0.5 * coast_low))
    h_road = bc.gauss(np.maximum(h_road, 2.5), 1.2)

    # Blend smoothly: silky road-grade corridor (rdist <= 38 m) -> full 1,085 m monumental cliffs (rdist >= 145 m)!
    t = np.clip((rdist - 38.0) / (145.0 - 38.0), 0.0, 1.0)
    blend = t * t * (3.0 - 2.0 * t)
    h = h_road * (1.0 - blend) + h_true * blend
    # Smooth coastal low-lying plain blend (never a hard step on roads!)
    gp = (lat > -33.908) & (lon > 18.395) & (lon < 18.425) & (~wet)
    h = np.where(gp, np.clip(h, 3.2, 9.0), h)
    h = np.where(rdist < 44.0, bc.gauss(h, 1.0), h)

    # Upsample to 8 m grid with light smoothing (keeps sheer Table Mountain plateau & cliff walls crisp!)
    h8 = bc.gauss(bc.upsample(h, k), 1.4)
    h8 = np.maximum(h8, 2.4)

    # Verify Table Mountain & Chapman's Peak heights
    bc.log("Cape Town z14+z12 terrain: min=%.1fm max=%.1fm p95=%.1fm p99=%.1fm" % (
        h8.min(), h8.max(), np.percentile(h8, 95), np.percentile(h8, 99)))
    return h8.astype(np.float64)

# ------------------------------------------------------------------ buildings preprocessing
def parse_m(val):
    if not val:
        return 0.0
    m = re.match(r"\s*([0-9]+(?:\.[0-9]+)?)", str(val))
    return float(m.group(1)) if m else 0.0

def default_height(cx, cz, area, t):
    r = math.sin(cx * 0.137 + cz * 0.293) * 43758.5453
    r = r - math.floor(r)
    btype = t.get("building", "yes")
    if btype in ("garage", "shed", "kiosk", "hut", "toilets", "pavilion", "greenhouse"):
        return 3.6 + 1.6 * r
    if btype in ("church", "cathedral", "chapel"):
        return 16.0 + 6.0 * r
    # City Bowl / Foreshore CBD (cx > 2100, cz < -7800): taller commercial & office towers
    if cx > 2100 and cz < -7800:
        if area > 950:
            return 34.0 + 36.0 * r
        return 18.0 + 18.0 * r
    # Sea Point / Green Point Atlantic seafront (cz < -8000, cx < 1800): crisp white mid-rise seafront apartments
    if cz < -8000 and cx < 1800:
        return 14.0 + 14.0 * r + (5.0 if area > 650 else 0.0)
    # Camps Bay, Clifton, Bakoven, Llandudno, Hout Bay: crisp white luxury coastal villas (2-3 storey)
    return 6.8 + 4.8 * r + (2.5 if area > 450 else 0.0)

def year_of(cx, cz, h, t):
    # City Bowl tall towers get glass curtain walls; Sea Point / Camps Bay / Clifton villas get clean bright stucco/modern concrete
    if cx > 2100 and cz < -7800 and h > 36.0:
        return 1994
    if h > 28.0 and t.get("building") in ("commercial", "office", "hotel"):
        return 1986
    return 1938

def prepare_buildings(land_u):
    raw = json.load(open(os.path.join(RAW_CT, "buildings.json")))["elements"]

    lm_polys = []
    lm_osm = set()
    for lid, lon, lat, hdg, hx, hz, oids in LANDMARKS:
        lm_osm |= oids
        cx, cz = bc.proj(lon, lat)
        a = math.radians(hdg)
        rx, rz = math.cos(a), math.sin(a)
        bx, bz = -math.sin(a), math.cos(a)
        pts = [(cx + sx * hx * rx + sz * hz * bx, cz + sx * hx * rz + sz * hz * bz)
               for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        lm_polys.append((lid, Polygon(pts)))
    lm_union = unary_union([p for _, p in lm_polys])

    out = []
    replaced = []
    for e in raw:
        if e["type"] != "way" or len(e.get("geometry", [])) < 4:
            continue
        t = e.get("tags", {})
        if t.get("building") in ("roof", "bridge", "houseboat", "boat", "ruins", "wall", "canopy"):
            continue
        if "building" not in t and "building:part" not in t:
            continue
        pts = [bc.proj(g["lon"], g["lat"]) for g in e["geometry"]]
        p = Polygon(pts).buffer(0)
        if p.is_empty or p.area < 18.0:
            continue
        if p.geom_type == "MultiPolygon":
            p = max(p.geoms, key=lambda g: g.area)
        if p.geom_type != "Polygon" or p.area < 18.0:
            continue
        rp = p.representative_point()
        if not land_u.contains(rp):
            continue
        if e["id"] in lm_osm or lm_union.intersects(rp):
            if p.area > 30:
                replaced.append(p.simplify(0.6))
            continue
        h = parse_m(t.get("height"))
        if h <= 0.0:
            lv = parse_m(t.get("building:levels"))
            if lv > 0.0:
                h = lv * 3.3 + 1.4
        cx, cz = p.centroid.x, p.centroid.y
        if h < 3.5:
            h = default_height(cx, cz, p.area, t)
        h = min(h, 125.0)
        yr = year_of(cx, cz, h, t)
        out.append((p.simplify(0.45), h, yr))

    os.makedirs(bc.CACHE, exist_ok=True)
    pickle.dump({"bld": out, "replaced": replaced}, open(bc.CACHE + "/bld.pkl", "wb"))
    bc.log("prepared Cape Town buildings:", len(out), "replaced landmark footprints:", len(replaced))

# ------------------------------------------------------------------ 1986 Cape Town coastal & City Bowl signs
CAPE_TOWN_SIGNS = [
    "CAMPS BAY", "CHAPMAN'S PEAK", "TABLE MOUNTAIN", "CLIFTON COVE", "SEA POINT", "HOUT BAY",
    "ATLANTIC CAFE", "SUNSET PAVILION", "TWELVE APOSTLES", "GREEN POINT", "SIGNAL HILL", "LION'S HEAD",
    "KLOOF STREET", "LONG STREET", "BO-KAAP CAFE", "CAPE HOTEL", "OCEAN TERRACE", "PALM PROMENADE",
    "SOUTH ATLANTIC", "FYNBOS BAR", "BAYSIDE GRILL", "MARINER'S WHARF", "THE BUNGALOW", "CAFE CAPRICE",
    "CINEMA NOIR", "CAPE JAZZ", "GOLDEN HOUR", "SANDSTONE CLUB", "SURF & TIDE", "HARBOUR VIEW",
    "WATERFRONT", "PENINSULA 86",
]

# ------------------------------------------------------------------ beaches, sandstone cliffs, half-tunnels & parapets
def load_beaches_and_trees():
    raw = json.load(open(os.path.join(RAW_CT, "land.json")))["elements"]
    beaches = []
    osm_trees = []
    for e in raw:
        t = e.get("tags", {})
        if e["type"] == "node" and t.get("natural") == "tree":
            osm_trees.append(bc.proj(e["lon"], e["lat"]))
        elif e["type"] == "way" and t.get("natural") == "tree_row":
            pts = [bc.proj(g["lon"], g["lat"]) for g in e.get("geometry", [])]
            for p in pts[::2]:
                osm_trees.append(p)
        elif e["type"] == "way" and t.get("natural") == "beach" and len(e.get("geometry", [])) >= 4:
            p = Polygon([bc.proj(g["lon"], g["lat"]) for g in e["geometry"]]).buffer(0)
            if p.area > 40:
                beaches.append(p)
    return unary_union(beaches) if beaches else None, np.array(osm_trees, float).reshape(-1, 2)

def terrain_normals_and_colors(P, HF, beaches_u):
    """True heightfield normals + Cape Town rust-ochre sandstone cliffs, silvery-sage fynbos slopes,
    and bright white Atlantic quartz sand beaches at Camps Bay, Clifton & Hout Bay!"""
    f = P.reshape(-1, 3)
    x, y, z = f[:, 0], f[:, 1], f[:, 2]
    eps = 4.0
    hx = (HF(x + eps, z) - HF(x - eps, z)) / (2.0 * eps)
    hz = (HF(x, z + eps) - HF(x, z - eps)) / (2.0 * eps)
    N = np.stack([-hx, np.ones_like(hx), -hz], 1)
    N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-6)
    ny = N[:, 1]

    # Steep cliffs: warm rust-ochre Table Mountain & Chapman's Peak quartzitic sandstone!
    # Gentle slopes: silvery-sage Cape fynbos scrub!
    rock_f = np.clip((0.91 - ny) / 0.20, 0.0, 1.0)
    # High Table Mountain sandstone upper cliff bands are sun-bleached warm ochre-gold;
    # lower Chapman's Peak cliffs are deeper iron-rich rust-sienna!
    hi_band = np.clip((y - 380.0) / 420.0, 0.0, 1.0)
    rock_r = 1.38 - 0.08 * hi_band
    rock_g = 1.02 + 0.10 * hi_band
    rock_b = 0.74 + 0.16 * hi_band

    fynbos_r = 0.84
    fynbos_g = 0.94
    fynbos_b = 0.88

    r = fynbos_r + (rock_r - fynbos_r) * rock_f
    g = fynbos_g + (rock_g - fynbos_g) * rock_f
    b = fynbos_b + (rock_b - fynbos_b) * rock_f
    a = np.ones_like(r)

    if beaches_u is not None:
        in_beach = shapely.contains_xy(beaches_u, x, z)
        a = np.where(in_beach, 0.06, a)
        # Bright crisp white quartz Atlantic sand (Camps Bay, Clifton, Glen Beach, Hout Bay)
        r = np.where(in_beach, 1.38, r)
        g = np.where(in_beach, 1.34, g)
        b = np.where(in_beach, 1.26, b)

    # Narrow bright sandy cove edge along flat Atlantic shoreline (Camps Bay / Clifton / Hout Bay)
    near_shore = (y < 4.5) & (ny > 0.95) & (x < 0.0)
    a = np.where(near_shore, np.minimum(a, 0.35), a)

    C = np.stack([r, g, b, a], 1).reshape(-1, 3, 4)
    return N.reshape(-1, 3, 3), C

def emit_half_tunnels_and_parapets(D, chains, lift, HF, S, C):
    """Bake iconic Chapman's Peak Drive rock-cut half-tunnel overhangs (solid sandstone cliff wall &
    cantilevered rock canopy on the inland side, rhythmic arched gallery piers open to the Atlantic on
    the seaward side, warm amber gallery lights!) + carved sandstone cliffside parapets along sheer drops."""
    import city_mesh as cm
    X, h, ways = D["X"], D["h"], D["ways"]

    # 1. Chapman's Peak Rock-Cut Half-Tunnel Galleries!
    # Trigger on real OSM avalanche_protector ways AND on the sheerest cliff curve of Chapman's Peak Drive!
    n_gal = 0
    for c in chains:
        nm = ways[c["e"][0][0]]["name"]
        if "Chapman" not in nm:
            continue
        # Mark segments that are real half-tunnels OR right on the dramatic sheer southern cliff band (z > 9400)
        gal_segs = []
        for wi, _ in c["e"]:
            w = ways[wi]
            is_ht = bool(w["tun"])
            if not is_ht:
                pts_m = X[w["s"]]
                z_mid = float(pts_m[:, 1].mean())
                # Sheer rock-cut gallery zone around Chapman's Peak headland (-34.087..-34.085 -> z ~ 9450..9750)
                is_ht = (9550.0 < z_mid < 9720.0)
            gal_segs.append(is_ht)
        if not any(gal_segs):
            continue

        L = len(gal_segs)
        i = 0
        while i < L:
            if not gal_segs[i]:
                i += 1
                continue
            j = i
            while j < L and gal_segs[j]:
                j += 1
            t0, t1 = float(c["t"][i]), float(c["t"][j])
            if t1 - t0 >= 12.0:
                n_gal += 1
                hw = float(np.median(c["hw"][i:j + 1])) + 0.9
                steps = max(4, int((t1 - t0) / 7.5))
                ts = np.linspace(t0, t1, steps + 1)
                P = cm.at(c, X, ts)
                hs = np.interp(ts, c["t"], h[c["s"]])
                ys = HF(P[:, 0], P[:, 1]) + lift(P, hs)
                T = np.gradient(P, axis=0)
                T /= np.maximum(np.hypot(T[:, 0], T[:, 1]), 1e-6)[:, None]
                R = np.stack([-T[:, 1], T[:, 0]], 1)

                # Determine which side is the INLAND CLIFF (higher ground 14 m outboard) vs OCEAN DROP!
                p_mid = P[len(P) // 2]
                r_mid = R[len(R) // 2]
                h_plus = float(HF(*(p_mid + r_mid * 16.0)))
                h_minus = float(HF(*(p_mid - r_mid * 16.0)))
                # cliff_s = +1 if +R is inland cliff, -1 if -R is inland cliff
                cliff_s = 1.0 if h_plus >= h_minus else -1.0
                sea_s = -cliff_s

                clear_h = 5.4
                roof_t = 2.6
                # Emit carved sandstone inland wall + cantilevered rock-cut roof slab + overhanging cliff hood!
                wq, wn = [], []
                for k in range(len(ts) - 1):
                    p0, p1 = P[k], P[k + 1]
                    r0, r1 = R[k], R[k + 1]
                    y0, y1 = ys[k], ys[k + 1]
                    # Local right vector pointing toward inland cliff: ci = R * cliff_s; seaward: se = R * sea_s
                    ci0, ci1 = r0 * cliff_s, r1 * cliff_s
                    se0, se1 = r0 * sea_s, r1 * sea_s
                    v = lambda q, y: np.array([q[0], y, q[1]])
                    n_in = np.array([se0[0], 0.0, se0[1]])      # inward normal from cliff wall into road
                    n_out = -n_in
                    up = np.array([0.0, 1.0, 0.0])
                    dn = np.array([0.0, -1.0, 0.0])

                    # 1. Inland carved rock wall (facing the road)
                    a0, b0 = p0 + ci0 * hw, p1 + ci1 * hw
                    wq.append([v(a0, y0 - 0.6), v(b0, y1 - 0.6), v(b0, y1 + clear_h), v(a0, y0 + clear_h)]); wn.append(n_in)
                    # 2. Cantilevered rock-cut overhang ceiling (sloping gently upward toward the ocean view!)
                    s0, s1 = p0 + se0 * (hw + 0.35), p1 + se1 * (hw + 0.35)
                    wq.append([v(a0, y0 + clear_h), v(b0, y1 + clear_h), v(s1, y1 + clear_h + 0.65), v(s0, y0 + clear_h + 0.65)]); wn.append(dn)
                    # 3. Thick sculptural rust-ochre sandstone cliff hood above the gallery!
                    c0_top, c1_top = p0 + ci0 * (hw + 5.5), p1 + ci1 * (hw + 5.5)
                    # Seaward fascia beam of the half-tunnel canopy
                    wq.append([v(s0, y0 + clear_h + 0.65), v(s1, y1 + clear_h + 0.65), v(s1, y1 + clear_h + roof_t), v(s0, y0 + clear_h + roof_t)]); wn.append(n_in)
                    # Sloped sandstone rock terrace on top of the canopy (blends into cliffside!)
                    wq.append([v(s0, y0 + clear_h + roof_t), v(s1, y1 + clear_h + roof_t), v(c1_top, y1 + clear_h + roof_t + 3.2), v(c0_top, y0 + clear_h + roof_t + 3.2)]); wn.append(up)
                    # Back skirt tucked into cliff
                    wq.append([v(c0_top, y0 - 2.0), v(c1_top, y1 - 2.0), v(c1_top, y1 + clear_h + roof_t + 3.2), v(c0_top, y0 + clear_h + roof_t + 3.2)]); wn.append(n_out)

                # 4. Rhythmic open seaward gallery pillars every ~10 m (iconic Chapman's Peak half-tunnel columns!)
                for pt in np.arange(t0 + 4.0, t1 - 2.0, 10.0):
                    pp = cm.at(c, X, pt)
                    p_a = cm.at(c, X, pt - 0.8)
                    p_b = cm.at(c, X, pt + 0.8)
                    td = p_b - p_a; td /= max(np.hypot(*td), 1e-6)
                    rr = np.array([-td[1], td[0]])
                    se = rr * sea_s
                    py = float(HF(*pp)) + float(np.interp(pt, c["t"], h[c["s"]]))
                    # Pillar centered just outside the ocean-side parapet
                    pc = pp + se * (hw + 0.35)
                    pw, pd = 0.55, 0.55
                    h0, h1 = py - 4.0, py + clear_h + 0.8
                    v = lambda q, y: np.array([q[0], y, q[1]])
                    c00 = pc - td * pd - se * pw
                    c10 = pc + td * pd - se * pw
                    c11 = pc + td * pd + se * pw
                    c01 = pc - td * pd + se * pw
                    n_f = np.array([td[0], 0.0, td[1]])
                    n_s = np.array([se[0], 0.0, se[1]])
                    wq.append([v(c00, h0), v(c10, h0), v(c10, h1), v(c00, h1)]); wn.append(-n_s)
                    wq.append([v(c01, h0), v(c11, h0), v(c11, h1), v(c01, h1)]); wn.append(n_s)
                    wq.append([v(c10, h0), v(c11, h0), v(c11, h1), v(c10, h1)]); wn.append(n_f)
                    wq.append([v(c00, h0), v(c01, h0), v(c01, h1), v(c00, h1)]); wn.append(-n_f)

                if wq:
                    wq = np.array(wq); wn = np.array(wn)
                    S.add("stone", cm.quads(wq), np.concatenate([wn, wn]))

                # 5. Warm amber sodium gallery ceiling lights every ~16 m!
                lq = []
                for lt in np.arange(t0 + 6.0, t1 - 5.0, 16.0):
                    p0 = cm.at(c, X, lt - 1.1); p1 = cm.at(c, X, lt + 1.1)
                    td = p1 - p0; td /= max(np.hypot(*td), 1e-6)
                    rr = np.array([-td[1], td[0]])
                    ly = float(HF(*((p0 + p1) * 0.5))) + float(np.interp(lt, c["t"], h[c["s"]])) + clear_h + 0.15
                    lq.append([
                        [p0[0] - rr[0] * 0.42, ly, p0[1] - rr[1] * 0.42],
                        [p0[0] + rr[0] * 0.42, ly, p0[1] + rr[1] * 0.42],
                        [p1[0] + rr[0] * 0.42, ly, p1[1] + rr[1] * 0.42],
                        [p1[0] - rr[0] * 0.42, ly, p1[1] - rr[1] * 0.42],
                    ])
                if lq:
                    lq = np.array(lq)
                    S.add("flood", cm.quads(lq), np.broadcast_to([0.0, -1.0, 0.0], (len(lq) * 2, 3)))
            i = j

    # 2. Carved sandstone coastal cliffside parapet walls along sheer cliff drops (Chapman's Peak, Twelve Apostles, Clifton, Kloof Nek)!
    # Keep Camps Bay & Sea Point seafront promenades open (no tall barrier wall blocking the white sand beach!).
    parapet_names = ("Chapman", "Victoria", "Camps Bay", "Kloof Nek", "Kloof Road", "Ocean View", "Llandudno")
    pq_vis, pn_vis, pq_col, pn_col = [], [], [], []
    for c in chains:
        if c["cls"] > 3:
            continue
        nm = ways[c["e"][0][0]]["name"]
        if not any(k in nm for k in parapet_names):
            continue
        if c["L"] < 20.0:
            continue
        ts = np.arange(c["trim"][0] + 4.0, c["L"] - c["trim"][1] - 4.0, 8.0)
        if len(ts) < 2:
            continue
        P = cm.at(c, X, ts)
        hs = np.interp(ts, c["t"], h[c["s"]])
        hw = np.interp(ts, c["t"], c["hw"])
        ys = HF(P[:, 0], P[:, 1]) + lift(P, hs)
        T = np.gradient(P, axis=0)
        T /= np.maximum(np.hypot(T[:, 0], T[:, 1]), 1e-6)[:, None]
        R = np.stack([-T[:, 1], T[:, 0]], 1)
        for side in (-1.0, 1.0):
            probe = P + R * side * (hw[:, None] + 10.0)
            drop = ys - HF(probe[:, 0], probe[:, 1])
            # Only build cliffside parapets on real sheer cliff drops (drop > 2.2 m and road > 18 m above sea)!
            steep = (drop > 2.2) & (ys > 18.0) & (hs < 0.25)
            for k in range(len(ts) - 1):
                if not (steep[k] and steep[k + 1]):
                    continue
                nv = R[k] * side
                a0 = P[k] + nv * (hw[k] + 0.15)
                b0 = P[k + 1] + nv * (hw[k + 1] + 0.15)
                a1 = a0 + nv * 0.48
                b1 = b0 + nv * 0.48
                ya, yb = ys[k], ys[k + 1]
                n3 = np.array([nv[0], 0.0, nv[1]])
                up = np.array([0.0, 1.0, 0.0])
                v = lambda q, y: np.array([q[0], y, q[1]])
                pq_vis.append([v(a0, ya - 6.0), v(b0, yb - 6.0), v(b0, yb + 0.85), v(a0, ya + 0.85)]); pn_vis.append(-n3)
                pq_vis.append([v(a0, ya + 0.85), v(b0, yb + 0.85), v(b1, yb + 0.85), v(a1, ya + 0.85)]); pn_vis.append(up)
                pq_vis.append([v(a1, ya - 9.0), v(b1, yb - 9.0), v(b1, yb + 0.85), v(a1, ya + 0.85)]); pn_vis.append(n3)
                pq_col.append([v(a0, ya - 0.3), v(b0, yb - 0.3), v(b0, yb + 1.25), v(a0, ya + 1.25)]); pn_col.append(-n3)

    if pq_vis:
        pq_vis = np.array(pq_vis); pn_vis = np.array(pn_vis)
        S.add("stone", cm.quads(pq_vis), np.concatenate([pn_vis, pn_vis]))
        pq_col = np.array(pq_col); pn_col = np.array(pn_col)
        tri = cm.quads(pq_col)
        C.add("wall", tri, np.concatenate([pn_col, pn_col]), key=cm.ckey(tri))
    bc.log("Cape Town half-tunnel galleries baked:", n_gal, "sandstone parapet segments:", len(pq_col))

# ------------------------------------------------------------------ monkey-patches for Left-Hand Cape Town look
def patch_cape_town():
    import city_lanes, city_mesh as cm, city_props as cp

    # 1. South Africa LEFT-HAND DRIVING (exact verified swap matching Tokyo, London, Hong Kong!)
    lsrc = inspect.getsource(city_lanes.build_lanes)
    old_lr = "f, r = ids[m // 2:], ids[:m // 2][::-1]"
    new_lr = "f, r = ids[:m // 2], ids[m // 2:][::-1]"
    assert lsrc.count(old_lr) == 1, "city_lanes.build_lanes changed!"
    lg = dict(vars(city_lanes))
    exec(lsrc.replace(old_lr, new_lr), lg)
    city_lanes.build_lanes = lg["build_lanes"]

    # 2. Crisp white Cape Town coastal villas + sunlit sandstone & warm terracotta/Bo-Kaap accents!
    cm.TINTS = np.array([
        [0.95, 0.94, 0.91],  # Crisp white Camps Bay & Clifton coastal villa stucco
        [0.93, 0.92, 0.88],  # Bright sunlit Cape white plaster
        [0.90, 0.86, 0.78],  # Warm coastal cream limestone
        [0.86, 0.78, 0.66],  # Sun-baked Table Mountain sandstone
        [0.88, 0.82, 0.72],  # Atlantic off-white villa concrete
        [0.82, 0.64, 0.52],  # Warm ochre-terracotta accent
        [0.74, 0.84, 0.86],  # Soft sea-foam / Bo-Kaap pastel accent
    ])
    cm.GLASS = np.array([
        [0.24, 0.36, 0.48],  # Deep Atlantic blue reflective glass
        [0.32, 0.42, 0.52],  # Coastal sky glass
        [0.40, 0.46, 0.50],  # Crisp modern seafront glass
        [0.20, 0.30, 0.40],  # Indigo twilight glass
        [0.44, 0.42, 0.36],  # Warm sunset bronze glass
    ])

    # 3. Left-hand stop lines, Cape Town signs, no NYC rooftop water tanks!
    cp.SIGN_WORDS[:] = CAPE_TOWN_SIGNS
    psrc = inspect.getsource(cp.place)
    psrc = psrc.replace("s + r * (0 if c[\"one\"] else hw / 2)", "s + r * (0 if c[\"one\"] else -hw / 2)")
    psrc = psrc.replace('pr.add("tank",', 'False and pr.add("tank",')
    pg = dict(vars(cp))
    exec(psrc, pg)
    orig_place = pg["place"]

    beaches_u, osm_trees = load_beaches_and_trees()

    # 4. Wrap city_props.place to bake half-tunnels, stone parapets, Camps Bay beachfront palms,
    #    eucalyptus/pines, and silvery-sage fynbos scrub!
    def ct_place(D, chains, J, R, own, polys, lift, HF, S, B, zones, core_tiles):
        pr, cnt = orig_place(D, chains, J, R, own, polys, lift, HF, S, B, zones, core_tiles)
        emit_half_tunnels_and_parapets(D, chains, lift, HF, S, D["_C"])

        # Convert default street trees along Camps Bay, Clifton & Sea Point promenades into coastal palms,
        # and clear trees on Chapman's Peak Drive's ocean cliff drops so South Atlantic views stay wide open!
        converted_palms = 0
        cleared_cliff = 0
        for tk, kinds in list(pr.d.items()):
            trees = kinds.get("tree")
            if not trees:
                continue
            keep_t = []
            for row in trees:
                wx = tk[0] * cm.TILE + row[3]
                wy = row[7]
                wz = tk[1] * cm.TILE + row[11]
                # Atlantic seafront strip (Camps Bay, Clifton, Sea Point, Green Point): convert pines/oaks to palms!
                if wz < -4200.0 and wy < 34.0 and wx < 900.0:
                    kinds["palm"].append(row)
                    converted_palms += 1
                # Chapman's Peak Drive cliff road: clear tall trees so ocean vistas & sheer cliffs shine!
                elif wz > 5800.0 and wx < -1500.0:
                    cleared_cliff += 1
                else:
                    keep_t.append(row)
            kinds["tree"] = keep_t
        bc.log("Cape Town street-tree polish: converted_to_palms=%d cleared_cliff_views=%d" % (converted_palms, cleared_cliff))

        road_t = STRtree(polys)
        bld_t = STRtree([b[0] for b in B])
        land_u = D["land_u"]
        rng = np.random.default_rng(1986)

        def free_spot(pts, r_road=3.0, r_bld=2.6):
            if len(pts) == 0:
                return np.zeros(0, bool)
            ok = shapely.contains_xy(land_u, pts[:, 0], pts[:, 1])
            bad = ~ok
            shp = shapely.points(pts)
            bad[road_t.query(shp, predicate="dwithin", distance=r_road)[0]] = True
            bad[bld_t.query(shp, predicate="dwithin", distance=r_bld)[0]] = True
            return ~bad

        # Iconic Camps Bay Beachfront Palm Strip (aligned right along Victoria Rd promenade!)
        cb_p0 = bc.proj(18.3765, -33.9548)
        cb_p1 = bc.proj(18.3782, -33.9482)
        cb_pts = []
        for k in range(38):
            t = k / 37.0
            px = cb_p0[0] + (cb_p1[0] - cb_p0[0]) * t
            pz = cb_p0[1] + (cb_p1[1] - cb_p0[1]) * t
            # Row on the beachfront (west) side of Victoria Road + scattered palms on lawn
            cb_pts.append((px - 13.0, pz))
            if k % 2 == 0:
                cb_pts.append((px - 22.0, pz + 4.0))
        # Sea Point Beach Road coastal palms
        sp_p0 = bc.proj(18.3800, -33.9210)
        sp_p1 = bc.proj(18.3885, -33.9135)
        for k in range(24):
            t = k / 23.0
            px = sp_p0[0] + (sp_p1[0] - sp_p0[0]) * t
            pz = sp_p0[1] + (sp_p1[1] - sp_p0[1]) * t
            cb_pts.append((px - 12.0, pz - 8.0))
        cb_arr = np.array(cb_pts, float)
        cb_arr = cb_arr[free_spot(cb_arr, 2.8, 2.2)]
        cb_ys = HF(cb_arr[:, 0], cb_arr[:, 1])
        n_palm = 0
        for (x, z), y in zip(cb_arr, cb_ys):
            u = float(cm.hash01(x, z, 2))
            sc = 0.85 + 0.35 * u
            yaw = float(cm.hash01(x, z, 5)) * 6.283
            pr.add("palm", (x, float(y) + cm.CURB, z), yaw, sc, sc, sc, extra=(u, u, 0, 0))
            n_palm += 1

        # Real OSM trees -> coastal palms along Camps Bay, Clifton & Sea Point promenades; eucalyptus/pine inland!
        n_tree = 0
        if len(osm_trees) > 0:
            cell = np.floor(osm_trees / 14.0).astype(int)
            _, keep_idx = np.unique(cell[:, 0] * 100000 + cell[:, 1], return_index=True)
            pts = osm_trees[keep_idx]
            pts = pts[free_spot(pts, 3.0, 2.5)]
            ys = HF(pts[:, 0], pts[:, 1])
            for (x, z), y in zip(pts, ys):
                u = float(cm.hash01(x, z, 3))
                sc = 0.80 + 0.40 * float(cm.hash01(x, z, 4))
                yaw = float(cm.hash01(x, z, 5)) * 6.283
                # Atlantic seafront strip (Camps Bay, Clifton, Sea Point, Green Point): ONLY palms so ocean & mountain views stay wide open!
                seafront_strip = (y < 34.0) and (x < 900.0) and (z < -4200.0)
                if z > 5800.0 and x < -1500.0:
                    continue
                if seafront_strip:
                    if u < 0.65:
                        pr.add("palm", (x, float(y) + cm.CURB, z), yaw, sc, sc, sc, extra=(u, u, 0, 0))
                        n_palm += 1
                else:
                    pr.add("tree", (x, float(y) + cm.CURB, z), yaw, sc, sc, sc, extra=(u, u, 0, 0))
                    n_tree += 1

        # Silvery-sage Cape fynbos scrub along Chapman's Peak, Twelve Apostles & mountain slopes!
        # NEVER plant tall trees on the ocean-drop side of coastal cliff roads (keep Atlantic & Hout Bay views 100% panoramic!)
        ways, X = D["ways"], D["X"]
        scrub_pts = []
        pine_pts = []
        for c in chains:
            nm = ways[c["e"][0][0]]["name"]
            if not any(k in nm for k in ("Chapman", "Victoria", "Camps Bay", "Kloof Nek", "Hout Bay", "Llandudno", "Rhodes")):
                continue
            if c["L"] < 30.0:
                continue
            ts = np.arange(8.0, c["L"] - 8.0, 18.0)
            if len(ts) < 2:
                continue
            P = cm.at(c, X, ts)
            pys_road = HF(P[:, 0], P[:, 1])
            T = np.gradient(P, axis=0)
            T /= np.maximum(np.hypot(T[:, 0], T[:, 1]), 1e-6)[:, None]
            R = np.stack([-T[:, 1], T[:, 0]], 1)
            is_coastal = ("Chapman" in nm) or ("Victoria" in nm)
            for p, r, ry in zip(P, R, pys_road):
                for side in (-1.0, 1.0):
                    for off in (10.0, 22.0, 38.0):
                        q = p + r * side * off + rng.uniform(-4.0, 4.0, 2)
                        qy = float(HF(q[0], q[1]))
                        u = float(cm.hash01(q[0], q[1], 9))
                        if u < 0.62:
                            scrub_pts.append(q)
                        # Only plant tall trees on sheltered inland hillsides (never blocking ocean views or beach strips!)
                        elif (not is_coastal) and (qy > ry + 2.0) and (ry > 35.0) and (u < 0.72):
                            pine_pts.append(q)
        n_scrub = 0
        if scrub_pts:
            sp = np.array(scrub_pts, float)
            sp = sp[free_spot(sp, 4.2, 3.0)]
            sys_y = HF(sp[:, 0], sp[:, 1])
            for (x, z), y in zip(sp, sys_y):
                if y < 6.0:
                    continue
                u = float(cm.hash01(x, z, 11))
                sc = 0.85 + 0.75 * u
                pr.add("scrub", (x, float(y) - 0.1, z), u * 6.283, sc, sc, sc, extra=(u, u, 0, 0))
                n_scrub += 1
        if pine_pts:
            pp = np.array(pine_pts, float)
            pp = pp[free_spot(pp, 5.5, 4.0)]
            pys = HF(pp[:, 0], pp[:, 1])
            for (x, z), y in zip(pp, pys):
                if y < 12.0 or y > 450.0:
                    continue
                u = float(cm.hash01(x, z, 13))
                sc = 0.75 + 0.45 * u
                pr.add("tree", (x, float(y) - 0.1, z), u * 6.283, sc, sc, sc, extra=(u, u, 0, 0))
                n_tree += 1
        bc.log("Cape Town flora: palms=%d trees=%d fynbos_scrub=%d" % (n_palm, n_tree, n_scrub))
        return pr, cnt

    cp.place = ct_place

    # 5. Patch city_mesh.emit_ground to inject true heightfield normals + Cape Town sandstone/fynbos/white-sand colors!
    orig_emit_ground = cm.emit_ground
    def ct_emit_ground(D, R, own, polys, HF, S, C, B, tiles):
        D["_C"] = C
        before = len(S.d["terrain"])
        res = orig_emit_ground(D, R, own, polys, HF, S, C, B, tiles)
        new_entries = []
        for entry in S.d["terrain"][before:]:
            K, P, N, UV, UV2, COL = entry
            if np.abs(N[:, 0, 1]).mean() > 0.99:
                N2, C2 = terrain_normals_and_colors(P, HF, beaches_u)
                new_entries.append((K, P, N2, UV, UV2, C2))
            else:
                # Sea cliffs plunging into the South Atlantic: warm iron-rich rust-ochre sandstone!
                C2 = np.broadcast_to([1.36, 1.02, 0.76, 1.0], (len(P), 3, 4)).copy()
                new_entries.append((K, P, N, UV, UV2, C2))
        S.d["terrain"][before:] = new_entries
        return res

    cm.emit_ground = ct_emit_ground

    # 6. Pack custom plant kinds ("palm", "scrub") into ground tile blobs (`g`), drape `far` terrain at
    #    crisp 64 m resolution (so Table Mountain, Lion's Head & Twelve Apostles look sculpted, not faceted!),
    #    and sink `far` smoothly under roads so concave mountain-foot chords NEVER slice across Waterfront or Chapman's Peak!
    rsrc = inspect.getsource(cm.run)
    old_mm = 'for kind, rows in PT.get(t, {}).items(): (g if kind in ("lamp", "screen", "tree") else d)["mm_" + kind] = np.array(rows, "<f4")'
    new_mm = 'for kind, rows in PT.get(t, {}).items(): (g if kind in ("lamp", "screen", "tree", "palm", "scrub") else d)["mm_" + kind] = np.array(rows, "<f4")'
    assert old_mm in rsrc, "city_mesh.run mm_ line changed!"
    old_drape = '_, F0, _ = drape(land, lambda x, z: np.maximum(HF(x, z) - 2.6, .4), 0, 256.0)'
    new_drape = '_, F0, _ = drape(land, _far_hf(D, HF), 0, 64.0)'
    assert old_drape in rsrc, "city_mesh.run far drape line changed!"
    old_far = 'FS.add("terrain", F0, [0, 1., 0], key=[0, 0])'
    new_far = '_fn, _fc = _far_nc(F0, HF); FS.add("terrain", F0, _fn, C=_fc, key=[0, 0])'
    assert old_far in rsrc, "city_mesh.run far line changed!"
    rg = dict(vars(cm))

    def _make_far_hf(D, HF):
        # Compute 32m road distance mask to sink `far` mesh by 22m beneath roads (never poking through Waterfront or Chapman's Peak!)
        # while keeping Table Mountain, Lion's Head & Twelve Apostles at full monumental elevation!
        C_f = 32.0
        xs = bc.GX0 + C_f * np.arange(int(bc.CITY.GRID[2] / C_f) + 1)
        zs = bc.GZ0 + C_f * np.arange(int(bc.CITY.GRID[3] / C_f) + 1)
        rdist = compute_road_distance_field(xs, zs, C_f)
        def fn(x, z):
            x = np.asarray(x, float); z = np.asarray(z, float)
            ix = np.clip(np.round((x - xs[0]) / C_f).astype(int), 0, len(xs) - 1)
            iz = np.clip(np.round((z - zs[0]) / C_f).astype(int), 0, len(zs) - 1)
            rd = rdist[iz, ix]
            # Sink far terrain smoothly beneath roads (detailed 8m tiles cover everything within 1400m of car!)
            sink = 4.0 + 24.0 * np.clip(1.0 - rd / 140.0, 0.0, 1.0)
            return np.maximum(HF(x, z) - sink, -2.0)
        return fn

    rg["_far_hf"] = _make_far_hf
    rg["_far_nc"] = lambda F0, HF: terrain_normals_and_colors(F0, HF, beaches_u)
    exec(rsrc.replace(old_mm, new_mm).replace(old_drape, new_drape).replace(old_far, new_far), rg)
    cm.run = rg["run"]

    os.environ["SIGNS"] = "1"

# ------------------------------------------------------------------ stages
def stage_net():
    bc.load_land = cape_town_load_land
    bc.build_heights = cape_town_heights
    bc.stage_net()
    D = pickle.load(open(bc.CACHE + "/a.pkl", "rb"))
    land_u = unary_union(D["land"]).buffer(0)
    HF = bc.Height(D["H"])

    # Keep Chapman's Peak Drive rock-cut half-tunnels (avalanche_protector) at order=0 (surface cliff shelf, not underground!)
    # while marking tun=True so emit_half_tunnels_and_parapets bakes the iconic sandstone cliff overhangs!
    raw_roads = {e["id"]: e["tags"] for e in json.load(open(os.path.join(RAW_CT, "roads.json")))["elements"]}
    n_ht = 0
    for w in D["ways"]:
        tags = raw_roads.get(w["id"], {})
        if tags.get("tunnel") == "avalanche_protector":
            w["tun"] = True
            w["order"] = 0
            n_ht += 1
    bc.log("flagged %d Chapman's Peak avalanche_protector half-tunnel ways" % n_ht)

    # Mark unbuilt mountainside terrain (> 45m elevation) as natural park/fynbos green so mountainsides
    # never render as concrete urban sidewalk!
    xs = bc.GX0 + 64.0 * np.arange(int(bc.CITY.GRID[2] / 64) + 1)
    zs = bc.GZ0 + 64.0 * np.arange(int(bc.CITY.GRID[3] / 64) + 1)
    XX, ZZ = np.meshgrid(xs[:-1] + 32.0, zs[:-1] + 32.0)
    H_mid = HF(XX, ZZ)
    # Table Mountain, Twelve Apostles, Lion's Head, Signal Hill, Chapman's Peak slopes
    hi_mask = H_mid > 65.0
    mtn_boxes = [box(float(xs[c]), float(zs[r]), float(xs[c + 1]), float(zs[r + 1]))
                 for r, c in np.argwhere(hi_mask)]
    if mtn_boxes:
        mtn_poly = unary_union(mtn_boxes).intersection(land_u)
        for g in shapely.get_parts(mtn_poly):
            if g.geom_type == "Polygon" and g.area > 3000:
                D["parks"].append(("Table Mountain National Park", g))
        bc.log("added Table Mountain & Chapman's Peak fynbos/cliff terrain: %.2f km2" % (mtn_poly.area / 1e6))

    pickle.dump(D, open(bc.CACHE + "/a.pkl", "wb"))
    prepare_buildings(land_u)

def stage_heights():
    bc.stage_heights()

def stage_geo():
    patch_cape_town()
    bc.stage_geo()

if __name__ == "__main__":
    os.makedirs(bc.CACHE, exist_ok=True)
    os.makedirs(bc.OUT, exist_ok=True)
    for s in sys.argv[1:] or ["net", "heights", "geo"]:
        globals()["stage_" + s]()
        bc.log("done", s)
