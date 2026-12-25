#!/usr/bin/env python
"""Bakes Sydney (Harbour Bridge -> Cahill Expressway -> Opera House -> Bondi) through build_city.py
with Australian left-hand traffic, real z14 Terrarium harbour topography, sandstone headlands,
Royal Botanic Garden & Bondi Beach, and 1986 Sydney neon sign atlas.
Usage: tools/.venv/bin/python tools/mapdata/sydney/build.py [net] [heights] [geo]"""
import inspect, json, math, os, pickle, re, sys
from collections import Counter, deque

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "..")]
os.environ["CITY"] = "sydney"

import numpy as np
from PIL import Image
import shapely
from shapely import STRtree
from shapely.geometry import LineString, MultiPolygon, Point, Polygon, box
from shapely.ops import polygonize, unary_union
import build_city as bc

RAW_SYD = os.path.join(bc.RAW, "sydney")

# ------------------------------------------------------------------ landmarks suppressed from generic OSM buildings
# (id, lon, lat, heading_deg, half_x, half_z, osm_ids)
# Matches src/landmarks/sydney/sydney_landmarks.gd footprints so zero overlap or z-fighting occurs!
LANDMARKS = [
    ("opera_house",    151.21528, -33.85678, 348.0,  72.0, 128.0, {681506197, 681506198, 690624100, 690624152, 1427781151}),
    ("sydney_tower",   151.20894, -33.87049,   6.0,  26.0,  26.0, {197801072, 197801074, 273960049}),
    ("crown_sydney",   151.20105, -33.86215, 340.0,  34.0,  34.0, {581013658, 786410713, 786410714}),
    ("luna_park",      151.20985, -33.84775, 252.0,  46.0,  58.0, {117759126, 117759127, 117759128, 117759130, 117759135, 117759136, 1192861898, 1272183852}),
    # Suppress Circular Quay train station & wharf sheds underneath the elevated Cahill Expressway so the viaduct is open to the sky!
    ("cahill_clear",   151.21080, -33.86128,  96.0,  22.0, 185.0, {51065527, 1269027212, 1269027213, 1269027214, 1269027215}),
    # Suppress Milsons Point & Dawes Point approach-span building overlaps so Sydney Harbour Bridge stays 100% open to the sky!
    ("cahill_clear",   151.21210, -33.84850,  27.2,  32.0, 165.0, set()),
]

# ------------------------------------------------------------------ z14 AWS Terrarium DEM loader
Z14_TX = list(range(15071, 15079))
Z14_TY = list(range(9829, 9835))

def load_z14_mosaic():
    """Load the downloaded z14 AWS Terrarium tiles covering all of Sydney Harbour & Bondi."""
    mos = np.zeros((len(Z14_TY) * 256, len(Z14_TX) * 256), dtype=np.float64)
    for i, tx in enumerate(Z14_TX):
        for j, ty in enumerate(Z14_TY):
            path = f"{bc.RAW}/elev/14_{tx}_{ty}.png"
            if os.path.exists(path):
                p = np.asarray(Image.open(path).convert("RGB")).astype(np.float64)
                mos[j * 256:(j + 1) * 256, i * 256:(i + 1) * 256] = (
                    p[..., 0] * 256.0 + p[..., 1] + p[..., 2] / 256.0 - 32768.0
                )
    return mos

def sample_mosaic(mos, xs, zs):
    """Bilinear sample of the z14 Terrarium mosaic at map coordinates xs (1D), zs (1D)."""
    n = 2 ** 14
    lon = bc.LON0 + xs / bc.KX
    lat = np.radians(bc.LAT0 - zs / bc.KZ)
    px = ((lon + 180.0) / 360.0 * n - Z14_TX[0]) * 256.0 - 0.5
    py = ((1.0 - np.arcsinh(np.tan(lat)) / math.pi) / 2.0 * n - Z14_TY[0]) * 256.0 - 0.5
    ii = np.clip(px.astype(int), 0, mos.shape[1] - 2)
    jj = np.clip(py.astype(int), 0, mos.shape[0] - 2)
    fx = np.clip(px - ii, 0.0, 1.0)[None, :]
    fy = np.clip(py - jj, 0.0, 1.0)[:, None]
    J, I = np.meshgrid(jj, ii, indexing="ij")
    return (
        (mos[J, I] * (1.0 - fx) + mos[J, I + 1] * fx) * (1.0 - fy)
        + (mos[J + 1, I] * (1.0 - fx) + mos[J + 1, I + 1] * fx) * fy
    )

# ------------------------------------------------------------------ exact Sydney Harbour + Tasman Sea land mask
def load_sydney_land():
    """Build crisp Sydney Harbour, bays, headlands, and Bondi coastline from z14 DEM + OSM coastline + road/building guards."""
    x0, z1 = bc.proj(*bc.CITY.BBOX[:2])
    x1, z0 = bc.proj(*bc.CITY.BBOX[2:])
    bb = box(x0, z0, x1, z1)

    w_el = json.load(open(os.path.join(RAW_SYD, "land.json")))["elements"]
    r_el = json.load(open(os.path.join(RAW_SYD, "roads.json")))["elements"]
    b_el = json.load(open(os.path.join(RAW_SYD, "buildings.json")))["elements"]

    # 1. Start with outer Tasman Sea ocean mask from OSM coastline (Bondi -> South Head)
    coast = [LineString([bc.proj(g["lon"], g["lat"]) for g in e["geometry"]]) for e in w_el
             if e["type"] == "way" and e.get("tags", {}).get("natural") == "coastline"]
    ocean_land = bb
    if coast:
        net = unary_union([c.intersection(bb) for c in coast] + [bb.exterior])
        polys = list(polygonize(net))
        tree = STRtree(coast)
        keep = []
        for p in polys:
            votes = 0.0
            for ci in tree.query(p, predicate="intersects"):
                c = np.asarray(coast[ci].coords)
                m = (c[1:] + c[:-1]) / 2.0
                d = c[1:] - c[:-1]
                L = np.hypot(d[:, 0], d[:, 1]) + 1e-9
                left = m + np.stack([d[:, 1], -d[:, 0]], 1) / L[:, None] * 0.5
                right = m - np.stack([d[:, 1], -d[:, 0]], 1) / L[:, None] * 0.5
                votes += (shapely.contains_xy(p, left) * L).sum() - (shapely.contains_xy(p, right) * L).sum()
            if votes > 0:
                keep.append(p)
        if keep:
            ocean_land = unary_union(keep).buffer(0)

    # 2. Sample z14 DEM on a 16 m grid across BBOX to extract Sydney Harbour (Port Jackson) water body!
    mos = load_z14_mosaic()
    S = 16.0
    xs = np.arange(x0, x1 + S, S)
    zs = np.arange(z0, z1 + S, S)
    h16 = sample_mosaic(mos, xs, zs)
    ny, nx = h16.shape

    # Seed harbour & ocean water points (known open water locations in Port Jackson + Tasman Sea)
    water_seeds = [
        (151.2108, -33.8523),  # Mid-Harbour under Sydney Harbour Bridge
        (151.2185, -33.8575),  # Farm Cove / Opera House east
        (151.2116, -33.8592),  # Circular Quay basin
        (151.2000, -33.8695),  # Darling Harbour
        (151.2210, -33.8670),  # Woolloomooloo Bay
        (151.2315, -33.8710),  # Rushcutters Bay
        (151.2420, -33.8730),  # Double Bay
        (151.2630, -33.8670),  # Rose Bay
        (151.2350, -33.8520),  # Main Harbour east of Bradley's Head
        (151.2600, -33.8480),  # Outer Harbour toward the Heads
        (151.2200, -33.8440),  # Neutral Bay
        (151.2055, -33.8475),  # Lavender Bay
        (151.1960, -33.8555),  # Berry's Bay / Walsh Bay
        (151.2810, -33.8920),  # Bondi Ocean
    ]

    # Candidate water: elevation <= 1.85m (cleanly separates Sydney Harbour water from 3-90m sandstone headlands!)
    cand = h16 <= 1.85
    # Explicitly carve Circular Quay & Darling Harbour inner basins (DSM building spillover raises a few pixels to ~5-7m)
    XX, ZZ = np.meshgrid(xs, zs)
    for cx_lo, cx_la, rad in [
        (151.2114, -33.8593, 130.0),  # Circular Quay cove (north of Alfred St seawall!)
        (151.2122, -33.8582, 140.0),  # Sydney Cove between Overseas Passenger Terminal & Opera House
        (151.2000, -33.8712, 125.0),  # Darling Harbour Cockle Bay
        (151.2005, -33.8672, 135.0),  # Darling Harbour central
        (151.2020, -33.8648, 125.0),  # Barangaroo water edge west
        (151.2213, -33.8685,  85.0),  # Woolloomooloo Bay south
    ]:
        px0, pz0 = bc.proj(cx_lo, cx_la)
        cand |= ((XX - px0) ** 2 + (ZZ - pz0) ** 2) < rad * rad

    # Flood-fill connected water from known harbour/ocean seeds so inland low spots (e.g. Moore Park) stay DRY!
    water_mask = np.zeros_like(cand, dtype=bool)
    q = deque()
    for lo, la in water_seeds:
        px0, pz0 = bc.proj(lo, la)
        ix = int(np.clip(round((px0 - x0) / S), 0, nx - 1))
        iz = int(np.clip(round((pz0 - z0) / S), 0, ny - 1))
        if not water_mask[iz, ix]:
            water_mask[iz, ix] = True
            q.append((iz, ix))
    while q:
        r, c = q.popleft()
        for dr, dc in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            nr, nc = r + dr, c + dc
            if 0 <= nr < ny and 0 <= nc < nx and cand[nr, nc] and not water_mask[nr, nc]:
                water_mask[nr, nc] = True
                q.append((nr, nc))

    # Build vector water polygon from the flood-filled mask
    w_boxes = []
    for iz in range(ny):
        row = water_mask[iz]
        if not row.any():
            continue
        # Run-length merge horizontal water spans for fast union!
        diff = np.diff(np.concatenate(([0], row.astype(np.int8), [0])))
        starts = np.nonzero(diff == 1)[0]
        ends = np.nonzero(diff == -1)[0]
        za = z0 + iz * S - S * 0.5
        zb = za + S
        for a, b in zip(starts, ends):
            w_boxes.append(box(x0 + a * S - S * 0.5, za, x0 + (b - 1) * S + S * 0.5, zb))
    harbour_water = unary_union(w_boxes).buffer(10.0, quad_segs=3).buffer(-10.0, quad_segs=3)

    # 3. Protect real land infrastructure: non-bridge roads, Bennelong Point Opera House platform, beaches, parks!
    guards = []
    # Explicit Bennelong Point platform guard (so Opera House podium sits solidly on land!)
    op_x, op_z = bc.proj(151.21528, -33.85678)
    a_op = math.radians(348.0)
    rx, rz = math.cos(a_op), math.sin(a_op)
    bx, bz = -math.sin(a_op), math.cos(a_op)
    guards.append(Polygon([
        (op_x + sx * 68.0 * rx + sz * 106.0 * bx, op_z + sx * 68.0 * rz + sz * 106.0 * bz)
        for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))
    ]))
    # Protect Luna Park Milsons Point foreshore & Barangaroo waterfront
    guards.append(Point(*bc.proj(151.20985, -33.84775)).buffer(56.0))
    guards.append(Point(*bc.proj(151.20140, -33.86230)).buffer(55.0))
    # Protect Overseas Passenger Terminal wharf at Circular Quay West
    guards.append(Point(*bc.proj(151.21010, -33.85800)).buffer(32.0))

    # Protect all non-bridge, non-tunnel roads from being flooded
    for e in r_el:
        t = e["tags"]
        if t.get("bridge", "no") != "no" or t.get("tunnel") in ("yes", "building_passage"):
            continue
        if str(t.get("layer", "0")).startswith("-"):
            continue
        if bc.DROP.search(t.get("name", "")):
            continue
        pts = [bc.proj(g["lon"], g["lat"]) for g in e["geometry"]]
        if len(pts) >= 2:
            guards.append(LineString(pts).buffer(10.0, cap_style=2, join_style=2))

    # Protect OSM beaches (Bondi Beach, Rose Bay, Double Bay, etc.) so golden beaches stay above water!
    beaches = []
    for e in w_el:
        t = e.get("tags", {})
        if e["type"] == "way" and t.get("natural") == "beach" and len(e.get("geometry", [])) >= 4:
            p = Polygon([bc.proj(g["lon"], g["lat"]) for g in e["geometry"]]).buffer(0)
            if p.area > 500:
                guards.append(p.buffer(4.0))
                beaches.append((t.get("name", ""), p))

    # Protect major buildings (except wharves/piers/bridges)
    for e in b_el:
        if e["type"] != "way" or len(e.get("geometry", [])) < 4:
            continue
        t = e.get("tags", {})
        if t.get("man_made") == "pier" or t.get("building") in ("bridge", "roof", "boathouse", "houseboat"):
            continue
        pts = [bc.proj(g["lon"], g["lat"]) for g in e["geometry"]]
        p = Polygon(pts).buffer(0)
        if p.area > 60 and p.intersects(harbour_water):
            # Only guard buildings that aren't deep out in the harbour
            if not harbour_water.buffer(-35.0).contains(p.centroid):
                guards.append(p.buffer(3.0))

    harbour_water = harbour_water.difference(unary_union(guards))
    # Smooth shoreline nicely (12m simplify -> crisp curved coves without staircase artifacts)
    land_geom = ocean_land.difference(harbour_water).buffer(4.0, quad_segs=3).buffer(-4.0, quad_segs=3)
    land_parts = []
    for g in shapely.get_parts(land_geom):
        if g.geom_type == "Polygon" and g.area > 4000:
            land_parts.append(g.simplify(4.5, preserve_topology=True))

    # 4. Collect OSM parks (Royal Botanic Garden, The Domain, Hyde Park, Barangaroo Reserve, Moore Park, Centennial Park, etc.)
    parks = []
    def rings(e):
        if e["type"] == "way":
            return [LineString([bc.proj(g["lon"], g["lat"]) for g in e["geometry"]])]
        return [LineString([bc.proj(g["lon"], g["lat"]) for g in m["geometry"]]) for m in e.get("members", [])
                if m.get("role") != "inner" and len(m.get("geometry") or []) > 1]
    for e in w_el:
        t = e.get("tags", {})
        if t.get("leisure") in ("park", "garden", "nature_reserve") or t.get("landuse") in ("grass", "meadow", "recreation_ground"):
            for p in polygonize(unary_union(rings(e))):
                if p.area > 1200:
                    parks.append((t.get("name", ""), p))

    # Explicitly ensure Royal Botanic Garden & Domain peninsula is lush park green!
    botanic = Polygon([
        bc.proj(151.2136, -33.8615), bc.proj(151.2178, -33.8610),
        bc.proj(151.2205, -33.8588), bc.proj(151.2238, -33.8594),
        bc.proj(151.2240, -33.8648), bc.proj(151.2195, -33.8688),
        bc.proj(151.2140, -33.8685),
    ]).intersection(unary_union(land_parts))
    for g in shapely.get_parts(botanic):
        if g.geom_type == "Polygon" and g.area > 2000:
            parks.append(("Royal Botanic Garden Sydney", g))

    bc.log("Sydney land polygons:", len(land_parts),
           "total land km2: %.2f" % (sum(p.area for p in land_parts) / 1e6),
           "parks:", len(parks), "beaches:", len(beaches))
    return bb, land_parts, parks

# ------------------------------------------------------------------ real z14 Sydney topography
def sydney_heights(land):
    """Drivable real Sydney sandstone topography from z14 AWS Terrarium tiles."""
    mos = load_z14_mosaic()
    C = 32.0
    k = int(C / bc.STEP)
    xs = bc.GX0 + C * np.arange((bc.GNX - 1) // k + 1)
    zs = bc.GZ0 + C * np.arange((bc.GNZ - 1) // k + 1)
    h_raw = np.clip(sample_mosaic(mos, xs, zs), 0.0, 140.0)

    XX, ZZ = np.meshgrid(xs, zs)
    wet = ~shapely.contains_xy(land, XX, ZZ)

    # Distance from harbour / ocean shoreline (in metres) so foreshores & wharves have crisp 3.4m sandstone seawalls
    dist = np.full(h_raw.shape, 1200.0)
    dist[wet] = 0.0
    for _ in range(28):
        for dr, dc, w0 in ((-1, 0, 1.0), (1, 0, 1.0), (0, -1, 1.0), (0, 1, 1.0),
                           (-1, -1, 1.414), (-1, 1, 1.414), (1, -1, 1.414), (1, 1, 1.414)):
            dist = np.minimum(dist, np.roll(dist, (dr, dc), (0, 1)) + w0 * C)
        dist[wet] = 0.0

    # Bare-earth filter: local 15th-percentile over 5x5 (160m) window strips CBD & North Sydney tower DSM spikes
    # while preserving real sandstone hills (North Sydney ~65m, Potts Point ~45m, Bondi Headlands ~55m, Observatory Hill ~32m)!
    h_land = np.where(wet, np.nan, h_raw)
    pad = np.pad(h_land, 2, mode="edge")
    stack = [pad[r:r + h_raw.shape[0], c:c + h_raw.shape[1]] for r in range(5) for c in range(5)]
    with np.errstate(all="ignore"):
        bare = np.nanpercentile(np.stack(stack, 0), 15, axis=0)
    bare = np.where(np.isnan(bare), 3.4, bare)

    # Gentle coastal seawall transition: keep immediate harbour edge crisp (3.4m) while rising smoothly onto sandstone headlands
    h = np.maximum(3.2, bare * 0.88)
    h = 3.2 + (h - 3.2) * np.clip((dist - 18.0) / 140.0, 0.0, 1.0)

    # Keep Bennelong Point (Opera House podium) flat at ~3.2m right on the harbour water!
    op_x, op_z = bc.proj(151.21528, -33.85678)
    op_d = np.hypot(XX - op_x, ZZ - op_z)
    h = np.where(op_d < 130.0, 3.2, h)

    # Keep Circular Quay low waterfront basin flat at ~3.4m (so Cahill Expressway viaduct soars 13m above it!)
    cq_x, cq_z = bc.proj(151.2108, -33.8612)
    cq_d = np.hypot((XX - cq_x) * 0.6, ZZ - cq_z)
    h = np.where(cq_d < 160.0, np.minimum(h, 4.5), h)

    # Spread land heights gently into water so coastal roads never sag
    w = (~wet).astype(np.float64)
    num, den = bc.gauss(h * w, 2.5), bc.gauss(w, 2.5)
    num2, den2 = bc.gauss(h * w, 12.0), bc.gauss(w, 12.0)
    fill = np.where(den > 0.05, num / np.maximum(den, 1e-6),
                    np.where(den2 > 1e-4, num2 / np.maximum(den2, 1e-6), 3.2))
    h = np.where(wet, fill, h)

    # Smooth + drivable slope limiter (9% max terrain grade for comfortable Sydney hills!)
    h = bc.gauss(h, 1.2)
    S = 0.090 * C
    up, lo = h.copy(), h.copy()
    for _ in range(55):
        for a, b, d in ((0, 1, 1.0), (1, 0, 1.0), (1, 1, 1.414), (1, -1, 1.414)):
            for sgn in (1, -1):
                q = np.roll(up, (sgn * a, sgn * b), (0, 1)) - S * d
                up = np.maximum(up, q)
                q = np.roll(lo, (sgn * a, sgn * b), (0, 1)) + S * d
                lo = np.minimum(lo, q)
    h = bc.gauss(np.maximum((up + lo) * 0.5, 3.0), 1.5)
    h = bc.gauss(bc.upsample(h, k), 2.2)
    return h.astype(np.float64)

# ------------------------------------------------------------------ buildings preprocessing
def parse_m(val):
    if not val:
        return 0.0
    m = re.match(r"\s*([0-9]+(?:\.[0-9]+)?)", str(val))
    return float(m.group(1)) if m else 0.0

def default_height(cx, cz, area, t):
    """Authentic Sydney building heights: CBD tower cluster, North Sydney towers, Victorian terraces, Bondi coastal blocks."""
    r = math.sin(cx * 0.137 + cz * 0.293) * 43758.5453
    r = r - math.floor(r)
    btype = t.get("building", "yes")
    if btype in ("garage", "shed", "kiosk", "hut", "toilets", "pavilion", "substation", "carport"):
        return 4.0 + 2.0 * r
    if btype in ("house", "detached", "semidetached_house", "terrace", "bungalow"):
        return 6.5 + 3.5 * r
    # Sydney CBD skyline core (Circular Quay -> Martin Place -> Town Hall)
    if -1150 < cx < -100 and 120 < cz < 1650:
        if area > 1100:
            return 58.0 + 78.0 * r
        if area > 450:
            return 34.0 + 46.0 * r
        return 22.0 + 24.0 * r
    # North Sydney CBD cluster (north of Harbour Bridge)
    if -1200 < cx < -300 and cz < -1700:
        return 28.0 + 42.0 * r if area > 500 else 14.0 + 14.0 * r
    # Kings Cross / Potts Point / Darlinghurst mid-rise Art Deco & apartments
    if 400 < cx < 1400 and 900 < cz < 2100:
        return 14.0 + 14.0 * r + (8.0 if area > 600 else 0.0)
    # Bondi Beach coastal Art Deco & beachside apartments
    if cx > 4600 and cz > 2500:
        return 10.0 + 9.0 * r
    # Inner harbour suburbs (Paddington, Woollahra, Kirribilli, Neutral Bay, Double Bay)
    return 8.5 + 7.5 * r + (5.0 if area > 700 else 0.0)

def year_of(cx, cz, h, t):
    """Sydney architectural era: glistening CBD blue/silver glass towers + honey sandstone/terrace inner city."""
    btype = t.get("building", "yes")
    if h > 68.0:
        return 1998
    if -1200 < cx < -50 and 120 < cz < 1650 and h > 36.0:
        return 1988
    if -1200 < cx < -300 and cz < -1700 and h > 36.0:
        return 1986
    if btype in ("commercial", "office") and h > 32.0:
        return 1984
    if h > 22.0:
        return 1972
    return 1925  # Classic Sydney honey-sandstone, Federation brick, & Art Deco stucco!

def prepare_buildings(land_u):
    """Parse OSM buildings.json, merge building:part heights, suppress hand-modeled Sydney landmarks."""
    raw = json.load(open(os.path.join(RAW_SYD, "buildings.json")))["elements"]

    lm_polys = []
    lm_osm = set()
    cahill_clear_polys = []
    cahill_clear_osm = set()
    for lid, lon, lat, hdg, hx, hz, oids in LANDMARKS:
        cx, cz = bc.proj(lon, lat)
        a = math.radians(hdg)
        rx, rz = math.cos(a), math.sin(a)
        bx, bz = -math.sin(a), math.cos(a)
        pts = [(cx + sx * hx * rx + sz * hz * bx, cz + sx * hx * rz + sz * hz * bz)
               for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        if lid == "cahill_clear":
            cahill_clear_polys.append(Polygon(pts))
            cahill_clear_osm |= oids
        else:
            lm_osm |= oids
            lm_polys.append((lid, Polygon(pts)))
    lm_union = unary_union([p for _, p in lm_polys])
    cahill_clear_poly = unary_union(cahill_clear_polys) if cahill_clear_polys else None

    main_blds = []
    part_blds = []
    for e in raw:
        if e["type"] != "way" or len(e.get("geometry", [])) < 4:
            continue
        t = e.get("tags", {})
        if t.get("building") in ("roof", "bridge", "houseboat", "boat", "ruins", "canopy", "carport") or t.get("man_made") == "pier":
            continue
        if str(t.get("layer", "0")).startswith("-"):
            continue
        pts = [bc.proj(g["lon"], g["lat"]) for g in e["geometry"]]
        p = Polygon(pts).buffer(0)
        if p.is_empty or p.area < 18.0:
            continue
        if p.geom_type == "MultiPolygon":
            p = max(p.geoms, key=lambda g: g.area)
        if p.geom_type != "Polygon" or p.area < 18.0:
            continue
        h = parse_m(t.get("height"))
        if h <= 0.0:
            lv = parse_m(t.get("building:levels"))
            if lv > 0.0:
                h = lv * 3.5 + 1.4
        if "building" in t:
            main_blds.append((e["id"], p, h, t))
        elif "building:part" in t and t.get("building:part") != "roof":
            part_blds.append((e["id"], p, h, t))

    # Upgrade parent building heights from enclosed building:part tags (skipping suppressed Sydney Tower / Crown parts!)
    if part_blds and main_blds:
        ptree = STRtree([b[1] for b in part_blds])
        upgraded = []
        for eid, p, h, t in main_blds:
            for k in ptree.query(p, predicate="intersects"):
                peid, pp, ph, _ = part_blds[k]
                if peid in lm_osm:
                    continue
                if ph > h and pp.representative_point().within(p.buffer(1.0)):
                    h = ph
            upgraded.append((eid, p, h, t))
        main_blds = upgraded

    # Keep standalone building:parts that aren't suppressed
    if main_blds and part_blds:
        mtree = STRtree([b[1] for b in main_blds])
        for eid, p, h, t in part_blds:
            if p.area < 55.0 or eid in lm_osm:
                continue
            if not len(mtree.query(p.representative_point(), predicate="intersects")):
                main_blds.append((eid, p, h, t))

    out = []
    replaced = []
    for eid, p, h, t in main_blds:
        rp = p.representative_point()
        if not land_u.contains(rp):
            continue
        if eid in cahill_clear_osm or (cahill_clear_poly is not None and cahill_clear_poly.intersects(rp)):
            continue
        if eid in lm_osm or lm_union.intersects(rp):
            if p.area > 30.0:
                replaced.append(p.simplify(0.6))
            continue
        cx, cz = p.centroid.x, p.centroid.y
        if h < 3.5:
            h = default_height(cx, cz, p.area, t)
        h = min(h, 265.0)
        yr = year_of(cx, cz, h, t)
        q = shapely.set_precision(p.simplify(0.45).buffer(0), 0.05)
        for part in shapely.get_parts(q):
            if part.geom_type == "Polygon" and part.is_valid and part.area > 18.0:
                out.append((part, h, yr))

    # Add solid collision footprint for Sydney Opera House podium (its OSM ways are roof-only!)
    for lid, poly in lm_polys:
        if lid in ("opera_house", "crown_sydney"):
            replaced.append(poly)

    os.makedirs(bc.CACHE, exist_ok=True)
    pickle.dump({"bld": out, "replaced": replaced}, open(bc.CACHE + "/bld.pkl", "wb"))
    bc.log("prepared Sydney buildings:", len(out), "replaced landmark footprints:", len(replaced))

# ------------------------------------------------------------------ 1986 Sydney neon signs (real words, no brands)
SYDNEY_SIGNS = [
    "THE ROCKS", "HARBOUR BAR", "CIRCULAR QUAY", "BONDI SURF", "KINGS CROSS", "OXFORD ST",
    "OPERA BAR", "PACIFIC 86", "SYDNEY COVE", "DARLING QUAY", "SUNSET GRILL", "HARBOUR VIEW",
    "BEACH HOUSE", "CORAL LOUNGE", "STARLIGHT FM", "VINYL & SURF", "SOUTHERN CROSS", "NEON BAY",
    "PADDINGTON", "LATE CINEMA", "OYSTER BAR", "BLUE PACIFIC", "NIGHT FERRY", "GOLDEN SANDS",
    "SANDSTONE", "PALM COURT", "JAZZ CELLAR", "OCEAN DRIVE", "VELVET CLUB", "TROPICANA 86",
    "BOTANIC CAFE", "MIDNIGHT FM",
]

# ------------------------------------------------------------------ Australian left-hand driving & Sydney palette patches
def patch_left_hand():
    """Switch city_lanes to Australian left-hand driving and city_props to left-hand stop lines & Sydney palette."""
    import city_lanes, city_props, city_mesh as cm

    # 1. Left-hand traffic lanes (exact verified swap used by Tokyo, London & Hong Kong)
    src = inspect.getsource(city_lanes.build_lanes)
    old = "f, r = ids[m // 2:], ids[:m // 2][::-1]"
    new = "f, r = ids[:m // 2], ids[m // 2:][::-1]"
    assert src.count(old) == 1, "city_lanes.build_lanes changed!"
    g = dict(vars(city_lanes))
    exec(src.replace(old, new), g)
    city_lanes.build_lanes = g["build_lanes"]

    # 2. Left-hand stop lines & remove NYC rooftop wooden water tanks
    psrc = inspect.getsource(city_props.place)
    psrc = psrc.replace("s + r * (0 if c[\"one\"] else hw / 2)", "s + r * (0 if c[\"one\"] else -hw / 2)")
    psrc = psrc.replace('pr.add("tank",', 'False and pr.add("tank",')
    pg = dict(vars(city_props))
    exec(psrc, pg)
    city_props.place = pg["place"]
    city_props.SIGN_WORDS[:] = SYDNEY_SIGNS

    # 3. Sydney architectural palette: warm Hawkesbury honey sandstone, sun-washed cream terrace stucco,
    # Federation red-terracotta brick, and shimmering Pacific-blue & silver CBD glass!
    cm.TINTS = np.array([
        [0.82, 0.72, 0.56],  # Iconic Sydney Hawkesbury honey-sandstone!
        [0.86, 0.82, 0.74],  # Sun-washed Paddington / Bondi cream stucco
        [0.72, 0.56, 0.44],  # Warm terracotta / Federation brick
        [0.78, 0.74, 0.66],  # Warm harbour limestone / concrete
        [0.64, 0.48, 0.36],  # Weathered sandstone / red-ochre brick
        [0.88, 0.87, 0.83],  # Bright Bondi coastal whitewash
        [0.54, 0.52, 0.50],  # Cool urban granite / concrete
    ])
    cm.GLASS = np.array([
        [0.24, 0.42, 0.56],  # Crisp Pacific-blue Sydney CBD glass
        [0.34, 0.48, 0.54],  # Harbour aqua-silver reflective glass
        [0.44, 0.50, 0.55],  # Bright Barangaroo crystal silver glass
        [0.48, 0.44, 0.36],  # Warm champagne-gold CBD glass
        [0.20, 0.30, 0.42],  # Deep Tasman sapphire glass
    ])

    os.environ["SIGNS"] = "1"

# ------------------------------------------------------------------ stages
def stage_net():
    bc.load_land = load_sydney_land
    bc.build_heights = sydney_heights
    bc.stage_net()
    D = pickle.load(open(bc.CACHE + "/a.pkl", "rb"))
    land_u = unary_union(D["land"]).buffer(0)

    # Ensure every road crossing Sydney Harbour water is flagged as a bridge (br=True, order>=1)
    # and clean up any Sydney Harbour Bridge / Cahill Expressway ways so they stay crisp & elevated!
    fixed = 0
    for w in D["ways"]:
        ln = LineString([bc.proj(*p) for p in w["pts"]])
        mid = ln.interpolate(0.5, normalized=True)
        nm_lo = w["nm"].lower()
        if "sydney harbour bridge" in nm_lo or "bradfield highway" in nm_lo:
            if not w["br"] and not land_u.contains(mid):
                w["br"] = True
                w["order"] = max(1, w["order"])
                fixed += 1
        elif not land_u.contains(mid) and not w["br"]:
            w["br"] = True
            w["order"] = max(1, w["order"])
            fixed += 1

    bc.log("tagged %d harbour-crossing segments as bridges" % fixed)
    pickle.dump(D, open(bc.CACHE + "/a.pkl", "wb"))
    prepare_buildings(land_u)

def stage_heights():
    bc.stage_heights()

def stage_geo():
    patch_left_hand()
    bc.stage_geo()

if __name__ == "__main__":
    os.makedirs(bc.CACHE, exist_ok=True)
    os.makedirs(bc.OUT, exist_ok=True)
    for s in sys.argv[1:] or ["net", "heights", "geo"]:
        globals()["stage_" + s]()
        bc.log("done", s)
