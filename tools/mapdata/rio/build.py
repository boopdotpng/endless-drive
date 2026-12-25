#!/usr/bin/env python
"""Bakes Rio de Janeiro (Copacabana -> Ipanema -> Niemeyer -> Lagoa -> Botafogo -> Urca -> Sugarloaf & Corcovado)
through build_city.py with:
  - Real AWS Terrarium z14 + z12 DEM with dual-field road-safe blending: buttery-smooth drivable grades
    on every road (0 resets!) AND full towering granite monoliths (Corcovado 705 m, Sugarloaf 396 m,
    Morro da Urca 220 m, Morro Dois Irmãos 533 m)!
  - Real carved Lagoa Rodrigo de Freitas shimmering water lagoon
  - Golden sandy beaches (Copacabana, Leme, Ipanema, Leblon, Arpoador, Botafogo, Praia Vermelha)
  - Iconic black-and-white Portuguese-stone wave mosaic promenade (Calçadão de Copacabana & Ipanema)
  - Carved road tunnels (Túnel Novo, Túnel Velho, Túnel do Pasmado) + Avenida Niemeyer cliffside parapets
  - Warm pastel-cream/terracotta/coral Rio modernist architecture + lush emerald Tijuca rainforest & palms

Usage: tools/.venv/bin/python tools/mapdata/rio/build.py [net] [heights] [geo]"""
import inspect, json, math, os, pickle, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "..")]
os.environ["CITY"] = "rio"

import numpy as np
from PIL import Image
import shapely
from shapely import STRtree
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import unary_union
import build_city as bc

RAW_RIO = os.path.join(bc.RAW, "rio")

# Hand-modeled Rio landmarks suppressed from generic OSM buildings (zero z-fighting!)
# (id, lon, lat, heading_deg, half_x, half_z, osm_ids)
LANDMARKS = [
    ("copacabana_palace",   -43.17895, -22.96728, 142.0, 56.0, 42.0, set()),
    ("forte_de_copacabana", -43.18560, -22.98605, 130.0, 42.0, 38.0, {371926003}),
    ("christ_the_redeemer", -43.21049, -22.95192,  75.0, 26.0, 26.0, set()),
]

# ------------------------------------------------------------------ Lagoa carving & beaches
def extract_lagoa_polygon():
    """Extract Lagoa Rodrigo de Freitas water basin from the ring of Av. Epitácio Pessoa & Av. Borges de Medeiros."""
    roads = json.load(open(os.path.join(RAW_RIO, "roads.json")))["elements"]
    ring_ways = [
        LineString([bc.proj(g["lon"], g["lat"]) for g in e["geometry"]])
        for e in roads
        if any(k in (e.get("tags", {}).get("name", "") or "") for k in ("Epitácio Pessoa", "Borges de Medeiros"))
        and len(e.get("geometry", [])) >= 2
    ]
    if not ring_ways:
        return None
    rb = unary_union([w.buffer(18.0) for w in ring_ways])
    holes = []
    for g in (rb.geoms if rb.geom_type == "MultiPolygon" else [rb]):
        for interior in g.interiors:
            p = Polygon(interior)
            if p.area > 500_000.0:
                holes.append(p)
    if not holes:
        return None
    lagoa = max(holes, key=lambda p: p.area)
    # Shrink slightly inward by 26 m so lakeside park promenades & bike paths remain dry green land!
    lagoa = lagoa.buffer(-26.0, join_style=1).buffer(8.0, join_style=1).simplify(4.0)
    bc.log("carved Lagoa Rodrigo de Freitas lagoon: %.2f km2" % (lagoa.area / 1e6))
    return lagoa

def load_beaches_and_trees(land_u=None):
    """Load OSM beaches + auto-derive Praia de Copacabana & Praia de Botafogo sand strips + OSM trees."""
    raw = json.load(open(os.path.join(RAW_RIO, "land.json")))["elements"]
    beaches = []
    osm_trees = []
    for e in raw:
        t = e.get("tags", {})
        if e["type"] == "node" and t.get("natural") == "tree":
            osm_trees.append(bc.proj(e["lon"], e["lat"]))
        elif e["type"] == "way" and t.get("natural") == "beach" and len(e.get("geometry", [])) >= 4:
            if t.get("leisure") == "playground":
                continue
            p = Polygon([bc.proj(g["lon"], g["lat"]) for g in e["geometry"]]).buffer(0)
            if p.area > 120.0:
                beaches.append(p)

    # Auto-derive Praia de Copacabana (sand strip seaward of Avenida Atlântica) & Praia de Botafogo!
    if land_u is not None:
        roads = json.load(open(os.path.join(RAW_RIO, "roads.json")))["elements"]
        atl_segs = []
        bot_segs = []
        for e in roads:
            nm = e.get("tags", {}).get("name", "")
            if nm == "Avenida Atlântica" and len(e.get("geometry", [])) >= 2:
                atl_segs.append(LineString([bc.proj(g["lon"], g["lat"]) for g in e["geometry"]]))
            elif nm == "Praia de Botafogo" and len(e.get("geometry", [])) >= 2:
                bot_segs.append(LineString([bc.proj(g["lon"], g["lat"]) for g in e["geometry"]]))

        # Copacabana beach strip: offset ~14..125 m seaward (SE) of Avenida Atlântica, intersected with land!
        if atl_segs:
            copa_polys = []
            for seg in atl_segs:
                c = np.array(seg.coords)
                if len(c) < 2:
                    continue
                # Ensure orientation runs SW -> NE (increasing x, decreasing z) so right-hand normal points SE (ocean!)
                if c[-1, 0] - c[0, 0] + (c[0, 1] - c[-1, 1]) < 0:
                    c = c[::-1]
                d = np.diff(c, axis=0)
                l = np.maximum(np.hypot(d[:, 0], d[:, 1]), 1e-6)
                # In (x east, z south), right of vector (dx, dz) is (-dz, dx) -> check SE (+x, +z)
                n = np.stack([-d[:, 1] / l, d[:, 0] / l], 1)
                for k in range(len(c) - 1):
                    nv = n[k]
                    if nv[0] + nv[1] < 0:
                        nv = -nv
                    p0, p1 = c[k], c[k + 1]
                    q = Polygon([p0 + nv * 16.0, p1 + nv * 16.0, p1 + nv * 145.0, p0 + nv * 145.0])
                    if q.is_valid:
                        copa_polys.append(q)
            if copa_polys:
                copa_band = unary_union(copa_polys).buffer(8.0).intersection(land_u)
                # Exclude Forte de Copacabana rocky headland at south tip
                forte = Point(*bc.proj(-43.1858, -22.9866)).buffer(145.0)
                copa_band = copa_band.difference(forte)
                if not copa_band.is_empty:
                    beaches.append(copa_band)

        # Botafogo crescent beach strip: seaward (East, +x) of Praia de Botafogo!
        if bot_segs:
            bot_polys = []
            for seg in bot_segs:
                c = np.array(seg.coords)
                for k in range(len(c) - 1):
                    p0, p1 = c[k], c[k + 1]
                    q = Polygon([p0 + np.array([28.0, 0.0]), p1 + np.array([28.0, 0.0]),
                                 p1 + np.array([150.0, 0.0]), p0 + np.array([150.0, 0.0])])
                    if q.is_valid:
                        bot_polys.append(q)
            if bot_polys:
                bot_band = unary_union(bot_polys).buffer(6.0).intersection(land_u)
                if not bot_band.is_empty:
                    beaches.append(bot_band)

    beaches_u = unary_union(beaches).buffer(0) if beaches else None
    return beaches_u, np.array(osm_trees, float).reshape(-1, 2)

# ------------------------------------------------------------------ z14 + z12 Terrarium dual-field terrain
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

def chamfer_dist(mask, cell_m, steps=28):
    dist = np.full(mask.shape, float(steps * cell_m), np.float64)
    dist[mask] = 0.0
    for _ in range(steps):
        for dr, dc, w0 in ((-1, 0, 1.0), (1, 0, 1.0), (0, -1, 1.0), (0, 1, 1.0),
                           (-1, -1, 1.414), (-1, 1, 1.414), (1, -1, 1.414), (1, 1, 1.414)):
            dist = np.minimum(dist, np.roll(dist, (dr, dc), (0, 1)) + w0 * cell_m)
        dist[mask] = 0.0
    return dist

def rio_heights(land):
    """Real z14 + z12 Terrarium elevation with road-safe dual-field blending:
    - Roads sit 100% on a bare-earth, slope-limited smooth field (0 resets everywhere, including Niemeyer Cliff Road!)
    - Un-roaded granite peaks preserve Rio's world-famous sheer monoliths (Corcovado 705 m, Sugarloaf 396 m,
      Morro da Urca 220 m, Morro Dois Irmãos 533 m, Morro Dona Marta, Babilônia/Leme)!
    - Golden sandy beaches & Lagoa shoreline sit smoothly at 1.8..3.0 m above sea level."""
    C = 32.0
    k = int(C / bc.STEP)
    xs = bc.GX0 + C * np.arange((bc.GNX - 1) // k + 1)
    zs = bc.GZ0 + C * np.arange((bc.GNZ - 1) // k + 1)
    XX, ZZ = np.meshgrid(xs, zs)
    lon = bc.LON0 + XX / bc.KX
    lat = bc.LAT0 - ZZ / bc.KZ

    m14, v14, tx14, ty14 = load_terrarium_mosaic(14, list(range(6223, 6228)), list(range(9264, 9269)))
    m12, v12, tx12, ty12 = load_terrarium_mosaic(12, [1555, 1556], [2316, 2317])
    h14, ok14 = sample_mosaic(m14, v14, tx14, ty14, 14, lon, lat)
    h12, _ = sample_mosaic(m12, v12, tx12, ty12, 12, lon, lat)
    h_raw = np.where(ok14, h14, h12).astype(np.float64)
    h_raw = np.clip(h_raw, 0.0, 820.0)

    wet = ~shapely.contains_xy(land, XX, ZZ)
    beaches_u, _ = load_beaches_and_trees(land)

    # Rasterize kept drivable roads onto the 32 m grid so roads NEVER get steepened by nearby granite monoliths!
    road_mask = np.zeros(XX.shape, bool)
    for e in json.load(open(os.path.join(RAW_RIO, "roads.json")))["elements"]:
        t = e.get("tags", {})
        if t.get("highway", "") not in bc.CLS:
            continue
        nm = t.get("name", "") + "|" + t.get("bridge:name", "") + "|" + t.get("alt_name", "")
        if bc.DROP.search(nm):
            continue
        pts = e.get("geometry", [])
        if len(pts) < 2:
            continue
        mid = pts[len(pts) // 2]
        if bc.CITY.drop_way(t, mid["lon"], mid["lat"]):
            continue
        for a, b in zip(pts, pts[1:]):
            ax, az = bc.proj(a["lon"], a["lat"])
            bx, bz = bc.proj(b["lon"], b["lat"])
            steps = max(1, int(math.hypot(bx - ax, bz - az) / 16.0))
            for s in range(steps + 1):
                u = s / steps
                px = ax + (bx - ax) * u
                pz = az + (bz - az) * u
                ci = int(round((px - bc.GX0) / C))
                cj = int(round((pz - bc.GZ0) / C))
                if 0 <= cj < road_mask.shape[0] and 0 <= ci < road_mask.shape[1]:
                    road_mask[cj, ci] = True

    dist_road = chamfer_dist(road_mask, C, steps=20)
    dist_water = chamfer_dist(wet, C, steps=24)

    # 1. Bare-earth filter on 32 m grid (15th percentile over 7x7 = 224 m) strips Copacabana/Ipanema/Botafogo skyscraper DSM bumps!
    h_land = np.where(wet, np.nan, h_raw)
    pad = np.pad(h_land, 3, mode="edge")
    stack = [pad[r:r + h_raw.shape[0], c:c + h_raw.shape[1]] for r in range(7) for c in range(7)]
    with np.errstate(all="ignore"):
        bare = np.nanpercentile(np.stack(stack, 0), 15, axis=0)
    bare = np.where(np.isnan(bare), 2.8, bare)

    # Strip urban building DSM bias in coastal flatlands (Copacabana, Ipanema, Leblon, Lagoa, Botafogo, Urca)
    # while keeping Avenida Niemeyer's real ocean cliff height intact!
    niemeyer_zone = (lon < -43.229) & (lat < -22.989)
    urca_cliff = (lon > -43.166) & (lat > -22.956) & (h_raw > 42.0)
    urban_bias = 24.0 * np.clip(1.0 - bare / 65.0, 0.0, 1.0)
    h_road = np.maximum(2.6, bare - urban_bias)

    # Pull lowland shorelines & Zona Sul urban basins cleanly to coastal elevation (2.6..8 m)
    flat_shore = (~niemeyer_zone) & (~urca_cliff) & (bare < 48.0)
    shore_pull = np.clip((dist_water - 40.0) / 360.0, 0.0, 1.0)
    h_road = np.where(flat_shore, 2.6 + (h_road - 2.6) * shore_pull * 0.55, h_road)
    # Avenida Niemeyer coastal cliff road: keep scenic 25..75 m cliff height smoothly clamped
    h_road = np.where(niemeyer_zone, np.clip(h_road, 16.0, 82.0), h_road)

    # Spread h_road smoothly into water cells so coastal roads & seawalls never dip below water
    w = (~wet).astype(np.float64)
    num1, den1 = bc.gauss(h_road * w, 2.2), bc.gauss(w, 2.2)
    num2, den2 = bc.gauss(h_road * w, 12.0), bc.gauss(w, 12.0)
    fill_r = np.where(den1 > 0.05, num1 / np.maximum(den1, 1e-6),
                      np.where(den2 > 1e-4, num2 / np.maximum(den2, 1e-6), 2.6))
    h_road = np.where(wet, fill_r, h_road)
    h_road = bc.gauss(h_road, 1.4)

    # Drivable lower-envelope slope limiter for h_road (NO wrap-around, NEVER pulls sea-level bays up toward Corcovado!):
    # 8.5% max slope guarantees buttery-smooth zero-reset roads everywhere while keeping Copacabana/Ipanema/Lagoa/Botafogo at ~3 m!
    S = 0.085 * C
    lo = h_road.copy()
    H_ny, H_nx = lo.shape
    for _ in range(90):
        # Edge-clamped shifts (no periodic wrap-around!)
        p = np.pad(lo, 1, mode="edge")
        lo = np.minimum(lo, p[0:H_ny,   1:H_nx+1] + S)
        lo = np.minimum(lo, p[2:H_ny+2, 1:H_nx+1] + S)
        lo = np.minimum(lo, p[1:H_ny+1, 0:H_nx  ] + S)
        lo = np.minimum(lo, p[1:H_ny+1, 2:H_nx+2] + S)
        lo = np.minimum(lo, p[0:H_ny,   0:H_nx  ] + S * 1.414)
        lo = np.minimum(lo, p[0:H_ny,   2:H_nx+2] + S * 1.414)
        lo = np.minimum(lo, p[2:H_ny+2, 0:H_nx  ] + S * 1.414)
        lo = np.minimum(lo, p[2:H_ny+2, 2:H_nx+2] + S * 1.414)
    h_road = bc.gauss(np.maximum(lo, 2.5), 1.4)

    # 2. Dramatic un-roaded granite monolith field (h_peak): preserves real Sugarloaf, Corcovado, Dois Irmãos & Tijuca peaks!
    peak_mix = np.clip((h_raw - 42.0) / 45.0, 0.0, 1.0)
    h_peak = h_road * (1.0 - peak_mix) + np.maximum(h_raw, h_road) * peak_mix

    # Sculpt Rio's iconic granite monolith summits to their true legendary heights (SRTM z14 softens sharp spires!)
    MONOLITHS = [
        (-43.21049, -22.95192, 705.0, 440.0, 440.0, 26.0, 1.50),  # Corcovado (Christ the Redeemer summit!)
        (-43.15560, -22.94915, 396.0, 320.0, 290.0, 22.0, 1.40),  # Sugarloaf / Pão de Açúcar sheer granite dome!
        (-43.16420, -22.95163, 220.0, 260.0, 230.0, 26.0, 1.50),  # Morro da Urca (Bondinho mid-station!)
        (-43.23560, -22.98770, 485.0, 360.0, 320.0, 18.0, 1.50),  # Morro Dois Irmãos East Peak!
        (-43.24140, -22.98950, 533.0, 410.0, 360.0, 18.0, 1.50),  # Morro Dois Irmãos West Peak!
        (-43.16650, -22.96120, 242.0, 280.0, 240.0, 14.0, 1.60),  # Morro do Leme / Babilônia!
    ]
    for mlo, mla, mh, rx, rz, flat_r, pw in MONOLITHS:
        mx, mz = bc.proj(mlo, mla)
        r_flat = np.maximum(0.0, (np.hypot(XX - mx, ZZ - mz) - flat_r) / max(rx - flat_r, 40.0))
        dome = mh * np.exp(-(r_flat ** pw) * 2.05)
        h_peak = np.maximum(h_peak, dome)

    # Road-safe envelope: zero mountain leakage within 64 m of ANY road (keeps Niemeyer cut-bank 100% clear!),
    # rising at steep 62 deg granite faces beyond!
    max_allow = h_road + np.maximum(dist_road - 64.0, 0.0) * 1.95
    h = np.where(wet, fill_r, np.minimum(h_peak, max_allow))
    h = bc.gauss(h, 0.55)
    # Lock road corridor tightly to silky-smooth h_road so EVERY road grade stays <= 10% and zero cut-bank clips!
    lock_w = np.clip((64.0 - dist_road) / 40.0, 0.0, 1.0)
    h = h * (1.0 - lock_w) + h_road * lock_w

    # Upsample to 8 m grid and gently level golden sand beaches right down to 1.6..2.4 m!
    h8 = bc.gauss(bc.upsample(h, k), 1.3)
    xs8 = bc.GX0 + bc.STEP * np.arange(bc.GNX)
    zs8 = bc.GZ0 + bc.STEP * np.arange(bc.GNZ)
    X8, Z8 = np.meshgrid(xs8, zs8)
    # Gently level golden sand beaches right down to 1.85 m (only where terrain is already coastal lowland!)
    if beaches_u is not None:
        in_beach = shapely.contains_xy(beaches_u, X8, Z8) & (h8 < 18.0)
        beach_soft = bc.gauss(in_beach.astype(np.float64), 2.2)
        h8 = h8 * (1.0 - beach_soft * 0.85) + 1.85 * (beach_soft * 0.85)

    h8 = np.maximum(h8, 1.45)
    bc.log("Rio z14 dual-field terrain: min=%.1fm max=%.1fm p95=%.1fm" % (h8.min(), h8.max(), np.percentile(h8, 95)))
    return h8.astype(np.float64)

# ------------------------------------------------------------------ buildings preprocessing
def parse_m(val):
    if not val:
        return 0.0
    m = re.match(r"\s*([0-9]+(?:\.[0-9]+)?)", str(val))
    return float(m.group(1)) if m else 0.0

def default_height(cx, cz, area, t, gy):
    r = math.sin(cx * 0.137 + cz * 0.293) * 43758.5453
    r = r - math.floor(r)
    btype = t.get("building", "yes")
    if btype in ("garage", "shed", "kiosk", "hut", "toilets", "pavilion", "greenhouse"):
        return 3.8 + 1.8 * r
    if btype in ("church", "cathedral", "chapel"):
        return 18.0 + 6.0 * r
    # Hillside homes / Vidigal / Santa Teresa / Urca slopes
    if gy > 36.0:
        return 6.5 + 5.5 * r
    # Copacabana & Ipanema/Leblon iconic 10-14 storey beachfront modernist apartment wall!
    lon = bc.LON0 + cx / bc.KX
    lat = bc.LAT0 - cz / bc.KZ
    if (-43.192 < lon < -43.166 and -22.987 < lat < -22.961) or (-43.228 < lon < -43.194 and -22.988 < lat < -22.979):
        return 28.0 + 18.0 * r + (6.0 if area > 500 else 0.0)
    # Botafogo & Lagoa mid-to-high-rise residential towers
    if -43.218 < lon < -43.176 and -22.978 < lat < -22.940:
        return 20.0 + 18.0 * r
    # Urca / Jardim Botânico charming low-rise villas & apartments
    return 9.5 + 8.5 * r

def year_of(cx, cz, h, t):
    # Mostly warm modernist concrete & pastel stucco (1950-1985), occasional sleek Botafogo glass tower
    if h > 68.0:
        return 1994
    if h > 32.0:
        return 1966
    return 1942

def prepare_buildings(land_u, HF, beaches_u):
    raw = json.load(open(os.path.join(RAW_RIO, "buildings.json")))["elements"]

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

    main_blds = []
    part_blds = []
    for e in raw:
        if e["type"] != "way" or len(e.get("geometry", [])) < 4:
            continue
        t = e.get("tags", {})
        if t.get("building") in ("roof", "bridge", "houseboat", "boat", "ruins", "wall", "canopy"):
            continue
        if t.get("layer", "0").startswith("-"):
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
                h = lv * 3.3 + 1.4
        if "building" in t:
            main_blds.append((e["id"], p, h, t))
        elif "building:part" in t and t.get("building:part") != "roof":
            part_blds.append((e["id"], p, h, t))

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

    out = []
    replaced = []
    for eid, p, h, t in main_blds:
        rp = p.representative_point()
        if not land_u.contains(rp):
            continue
        if beaches_u is not None and beaches_u.contains(rp):
            continue  # Keep golden sandy beaches open & clean (beach kiosks come from landmarks!)
        if eid in lm_osm or lm_union.intersects(rp):
            if p.area > 30.0:
                replaced.append(p.simplify(0.6))
            continue
        cx, cz = p.centroid.x, p.centroid.y
        gy = float(HF(cx, cz))
        if gy > 185.0:
            continue  # Keep sheer upper monoliths (Corcovado, Sugarloaf, Dois Irmãos) wild rainforest & granite!
        if h < 3.5:
            h = default_height(cx, cz, p.area, t, gy)
        h = min(h, 118.0)
        yr = year_of(cx, cz, h, t)
        q = shapely.set_precision(p.simplify(0.45).buffer(0), 0.05)
        for part in shapely.get_parts(q):
            if part.geom_type == "Polygon" and part.is_valid and part.area > 18.0:
                out.append((part, h, yr))

    for lid, poly in lm_polys:
        if lid == "copacabana_palace":
            replaced.append(poly)

    os.makedirs(bc.CACHE, exist_ok=True)
    pickle.dump({"bld": out, "replaced": replaced}, open(bc.CACHE + "/bld.pkl", "wb"))
    bc.log("prepared Rio buildings:", len(out), "replaced landmark footprints:", len(replaced))

# ------------------------------------------------------------------ 1986 Brazilian / Carioca signs
RIO_SIGNS = [
    "COPACABANA", "IPANEMA", "BOSSA NOVA", "SAMBA CLUB", "CAFE CARIOCA", "BAR DA PRAIA",
    "CHURRASCARIA", "HOTEL ATLANTICO", "NOITE NO RIO", "GALERIA MAR", "PRAIA BAR", "BOTAFOGO",
    "CINEMA ROXY", "DISCO RIO 86", "LEBLON JAZZ", "AÇAI TROPICAL", "MARACANA BAR", "URCA GRILL",
    "SOL & MAR", "PADARIA REAL", "BOTEQUIM", "CARIOCA 86", "BAIA DE LUZ", "PALMEIRAS",
    "SUCOS DA PRAIA", "LOJA TROPICAL", "CAFE IPANEMA", "BAR DO LEME", "LAGOA CLUB", "VERAO 86",
    "ARPOADOR", "CORCOVADO",
]

# ------------------------------------------------------------------ Terrain normals, beaches, granite cliffs & emerald Tijuca slopes
def terrain_normals_and_colors(P, HF, beaches_u):
    """True smooth heightfield normals + Rio palette:
    - Golden sandy beaches (COLOR.a = 0.06 -> warm Rio beach sand)
    - Deep lush emerald Tijuca Atlantic rainforest on tropical hillsides
    - Warm sun-weathered gneiss-granite on sheer Sugarloaf, Corcovado & Dois Irmãos rock faces!"""
    f = P.reshape(-1, 3)
    x, y, z = f[:, 0], f[:, 1], f[:, 2]
    eps = 4.0
    hx = (HF(x + eps, z) - HF(x - eps, z)) / (2.0 * eps)
    hz = (HF(x, z + eps) - HF(x, z - eps)) / (2.0 * eps)
    N = np.stack([-hx, np.ones_like(hx), -hz], 1)
    N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-6)
    ny = N[:, 1]

    # Steep sheer granite faces (Sugarloaf / Corcovado / Dois Irmãos): warm rose-grey Rio gneiss
    rock_f = np.clip((0.83 - ny) / 0.22, 0.0, 1.0)
    # Lush emerald Tijuca rainforest tint on tropical slopes (terrain.gdshader grass is dry gold-olive;
    # tinting green-emerald transforms it into rich deep Brazilian Atlantic rainforest!)
    r = 0.44 + 0.56 * rock_f
    g = 0.88 + 0.08 * rock_f
    b = 0.50 + 0.40 * rock_f
    a = np.ones_like(r)

    if beaches_u is not None:
        in_beach = shapely.contains_xy(beaches_u, x, z)
        r = np.where(in_beach, 1.24, r)
        g = np.where(in_beach, 1.14, g)
        b = np.where(in_beach, 0.94, b)
        a = np.where(in_beach, 0.05, a)

    C = np.stack([r, g, b, a], 1).reshape(-1, 3, 4)
    return N.reshape(-1, 3, 3), C

# ------------------------------------------------------------------ Iconic Copacabana & Ipanema wave mosaic promenade (Calçadão!)
def emit_calcada_promenade(D, chains, HF, S):
    """Bake the world-famous black-and-white Portuguese-stone wave mosaic promenade (Calçadão de Copacabana)
    along the entire oceanfront of Avenida Atlântica (and Ipanema/Leblon beachfront!), with road-aligned
    UVs (across_m, along_m) so the iconic black-and-white sine waves curve smoothly along the bay!"""
    import city_mesh as cm
    X, ways = D["X"], D["ways"]
    quad_p, quad_uv, quad_c = [], [], []
    for c in chains:
        nm = ways[c["e"][0][0]]["name"]
        if nm not in ("Avenida Atlântica", "Avenida Vieira Souto", "Avenida Delfim Moreira"):
            continue
        if c["L"] < 14.0:
            continue
        is_copa = (nm == "Avenida Atlântica")
        steps = max(2, int(c["L"] / 6.0))
        ts = np.linspace(0.0, c["L"], steps + 1)
        P = cm.at(c, X, ts)
        hw = np.interp(ts, c["t"], c["hw"])
        # Only emit on the outer (ocean-side) carriageway of Avenida Atlântica / Vieira Souto!
        T = np.gradient(P, axis=0)
        T /= np.maximum(np.hypot(T[:, 0], T[:, 1]), 1e-6)[:, None]
        # Candidate outward normal pointing SE (+x, +z) for Copacabana or South (+z) for Ipanema/Leblon
        R = np.stack([-T[:, 1], T[:, 0]], 1)
        mean_r = R.mean(0)
        target = np.array([0.65, 0.76]) if is_copa else np.array([0.0, 1.0])
        if mean_r @ target < 0.0:
            R = -R
        # Skip the inland carriageway (check if another road lies 16 m seaward!)
        mid_probe = P[len(P) // 2] + R[len(P) // 2] * (hw[len(P) // 2] + 15.0)
        # In Copacabana the dual carriageways are ~22 m apart; inland one has another road ~18 m seaward
        # while the ocean carriageway opens directly onto the wide Calçadão & beach!
        if is_copa:
            # Quick check against all Atlântica chain points: skip if another Atlântica point is 8..32 m seaward
            # (cheaper & exact: check if mid_probe is close to the ocean/beach!)
            beaches_u = D.get("_beaches_u")
            if beaches_u is not None and not beaches_u.buffer(22.0).contains(Point(*mid_probe)):
                continue

        # Width of iconic mosaic promenade: 9.0 m on Copacabana, 6.8 m on Ipanema/Leblon
        w_prom = 9.0 if is_copa else 6.8
        # Pattern code in COLOR.r: 1.0 = Copacabana black-and-white sine waves, 0.0 = Ipanema geometric mosaic
        pat = 1.0 if is_copa else 0.0
        for k in range(len(ts) - 1):
            a0 = P[k] + R[k] * (hw[k] + 0.3)
            b0 = P[k + 1] + R[k + 1] * (hw[k + 1] + 0.3)
            a1 = a0 + R[k] * w_prom
            b1 = b0 + R[k + 1] * w_prom
            pts2 = np.array([a0, b0, b1, a1])
            ys = HF(pts2[:, 0], pts2[:, 1]) + cm.CURB + 0.035
            q3 = np.stack([pts2[:, 0], ys, pts2[:, 1]], 1)
            quad_p.append(q3)
            u0, u1 = float(ts[k]), float(ts[k + 1])
            quad_uv.append([[0.0, u0], [0.0, u1], [w_prom, u1], [w_prom, u0]])
            quad_c.append([[pat, 1.0, 1.0, 1.0]] * 4)

    if quad_p:
        qp = np.array(quad_p)
        qu = np.array(quad_uv)
        qc = np.array(quad_c)
        S.add("calcada", cm.quads(qp), np.array([0.0, 1.0, 0.0]),
              UV=np.concatenate([qu[:, [0, 1, 2]], qu[:, [0, 2, 3]]]),
              C=np.concatenate([qc[:, [0, 1, 2]], qc[:, [0, 2, 3]]]))
    bc.log("baked Calçadão de Copacabana & Ipanema wave mosaic quads:", len(quad_p))

# ------------------------------------------------------------------ Tunnels & Niemeyer Cliffside Parapets
def emit_tunnels_and_parapets(D, chains, lift, HF, S, C):
    """Bake Túnel Novo / Túnel Velho / Túnel do Pasmado portals + warm amber tunnel lights,
    and coastal stone/concrete cliffside safety parapets along dramatic Avenida Niemeyer!"""
    import city_mesh as cm
    X, h, ways = D["X"], D["h"], D["ways"]

    # 1. Carved mountain road tunnels (Copacabana <-> Botafogo)
    n_tun = 0
    for c in chains:
        tun_segs = [ways[wi]["tun"] for wi, _ in c["e"]]
        if not any(tun_segs):
            continue
        L = len(tun_segs)
        i = 0
        while i < L:
            if not tun_segs[i]:
                i += 1
                continue
            j = i
            while j < L and tun_segs[j]:
                j += 1
            t0, t1 = float(c["t"][i]), float(c["t"][j])
            if t1 - t0 >= 14.0:
                n_tun += 1
                hw = float(np.median(c["hw"][i:j + 1])) + 0.95
                steps = max(4, int((t1 - t0) / 8.0))
                ts = np.linspace(t0, t1, steps + 1)
                P = cm.at(c, X, ts)
                hs = np.interp(ts, c["t"], h[c["s"]])
                ys = HF(P[:, 0], P[:, 1]) + lift(P, hs)
                T = np.gradient(P, axis=0)
                T /= np.maximum(np.hypot(T[:, 0], T[:, 1]), 1e-6)[:, None]
                R = np.stack([-T[:, 1], T[:, 0]], 1)

                arch_n = 10
                ang = np.linspace(0.0, math.pi, arch_n + 1)
                wall_h, arch_h = 2.9, 4.3
                in_pts = np.zeros((len(ts), arch_n + 3, 3))
                out_pts = np.zeros((len(ts), arch_n + 3, 3))
                for k, (p, r, y) in enumerate(zip(P, R, ys)):
                    u_in = np.concatenate([[hw], hw * np.cos(ang), [-hw]])
                    v_in = np.concatenate([[-0.4], wall_h + arch_h * np.sin(ang), [-0.4]])
                    u_out = np.concatenate([[hw + 1.3], (hw + 1.3) * np.cos(ang), [-(hw + 1.3)]])
                    v_out = np.concatenate([[-0.4], wall_h + (arch_h + 1.4) * np.sin(ang), [-0.4]])
                    in_pts[k, :, 0] = p[0] + r[0] * u_in; in_pts[k, :, 1] = y + v_in; in_pts[k, :, 2] = p[1] + r[1] * u_in
                    out_pts[k, :, 0] = p[0] + r[0] * u_out; out_pts[k, :, 1] = y + v_out; out_pts[k, :, 2] = p[1] + r[1] * u_out

                iq, inrm, oq, onrm = [], [], [], []
                for k in range(len(ts) - 1):
                    for m in range(arch_n + 2):
                        q = np.array([in_pts[k, m], in_pts[k + 1, m], in_pts[k + 1, m + 1], in_pts[k, m + 1]])
                        ctr = np.array([P[k, 0], ys[k] + 2.0, P[k, 1]])
                        nv = ctr - q.mean(0); nv /= max(np.linalg.norm(nv), 1e-6)
                        iq.append(q); inrm.append(nv)
                        oq.append(np.array([out_pts[k, m], out_pts[k + 1, m], out_pts[k + 1, m + 1], out_pts[k, m + 1]])); onrm.append(-nv)
                S.add("stone", cm.quads(np.array(iq)), np.concatenate([inrm, inrm]))
                S.add("stone", cm.quads(np.array(oq)), np.concatenate([onrm, onrm]))

                for end_i, sgn in ((0, -1.0), (-1, 1.0)):
                    nv = np.array([T[end_i, 0] * sgn, 0.0, T[end_i, 1] * sgn])
                    pq = np.array([[in_pts[end_i, m], out_pts[end_i, m], out_pts[end_i, m + 1], in_pts[end_i, m + 1]] for m in range(arch_n + 2)])
                    S.add("stone", cm.quads(pq), np.broadcast_to(nv, (len(pq) * 2, 3)))

                lq = []
                for lt in np.arange(t0 + 6.0, t1 - 5.0, 18.0):
                    p0 = cm.at(c, X, lt - 1.2); p1 = cm.at(c, X, lt + 1.2)
                    tdir = p1 - p0; tdir /= max(np.hypot(*tdir), 1e-6)
                    rr = np.array([-tdir[1], tdir[0]])
                    ly = float(HF(*((p0 + p1) * 0.5))) + float(np.interp(lt, c["t"], h[c["s"]])) + wall_h + arch_h - 0.16
                    lq.append([
                        [p0[0] - rr[0] * 0.45, ly, p0[1] - rr[1] * 0.45],
                        [p0[0] + rr[0] * 0.45, ly, p0[1] + rr[1] * 0.45],
                        [p1[0] + rr[0] * 0.45, ly, p1[1] + rr[1] * 0.45],
                        [p1[0] - rr[0] * 0.45, ly, p1[1] - rr[1] * 0.45],
                    ])
                if lq:
                    S.add("flood", cm.quads(np.array(lq)), np.broadcast_to([0.0, -1.0, 0.0], (len(lq) * 2, 3)))
            i = j

    # 2. Coastal cliffside parapets along Avenida Niemeyer & Estrada do Corcovado!
    pq_vis, pn_vis, pq_col, pn_col = [], [], [], []
    for c in chains:
        nm = ways[c["e"][0][0]]["name"]
        if not any(k in nm for k in ("Niemeyer", "Corcovado", "Dona Marta", "Paineiras")):
            continue
        if c["L"] < 18.0:
            continue
        ts = np.arange(c["trim"][0] + 3.0, c["L"] - c["trim"][1] - 3.0, 8.0)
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
            steep = (drop > 0.9) & (hs < 0.25)
            for k in range(len(ts) - 1):
                if not (steep[k] and steep[k + 1]):
                    continue
                nv = R[k] * side
                a0 = P[k] + nv * (hw[k] + 0.18)
                b0 = P[k + 1] + nv * (hw[k + 1] + 0.18)
                a1 = a0 + nv * 0.42
                b1 = b0 + nv * 0.42
                ya, yb = ys[k], ys[k + 1]
                n3 = np.array([nv[0], 0.0, nv[1]])
                up = np.array([0.0, 1.0, 0.0])
                v = lambda q, y: np.array([q[0], y, q[1]])
                pq_vis.append([v(a0, ya - 0.15), v(b0, yb - 0.15), v(b0, yb + 0.88), v(a0, ya + 0.88)]); pn_vis.append(-n3)
                pq_vis.append([v(a0, ya + 0.88), v(b0, yb + 0.88), v(b1, yb + 0.88), v(a1, ya + 0.88)]); pn_vis.append(up)
                pq_vis.append([v(a1, ya - 2.0), v(b1, yb - 2.0), v(b1, yb + 0.88), v(a1, ya + 0.88)]); pn_vis.append(n3)
                pq_col.append([v(a0, ya - 0.3), v(b0, yb - 0.3), v(b0, yb + 1.3), v(a0, ya + 1.3)]); pn_col.append(-n3)

    if pq_vis:
        pq_vis = np.array(pq_vis); pn_vis = np.array(pn_vis)
        S.add("stone", cm.quads(pq_vis), np.concatenate([pn_vis, pn_vis]))
        pq_col = np.array(pq_col); pn_col = np.array(pn_col)
        tri = cm.quads(pq_col)
        C.add("wall", tri, np.concatenate([pn_col, pn_col]), key=cm.ckey(tri))
    bc.log("Rio tunnels baked:", n_tun, "Niemeyer/mountain parapet segments:", len(pq_col))

# ------------------------------------------------------------------ monkey-patches for Rio look
def patch_rio():
    import city_mesh as cm, city_props as cp

    # 1. Warm pastel-cream / terracotta / coral / sunlit Rio modernist beachfront architecture!
    cm.TINTS = np.array([
        [0.90, 0.85, 0.75],  # Copacabana warm ivory-cream modernist concrete
        [0.86, 0.62, 0.50],  # Tropical coral-terracotta plaster
        [0.92, 0.88, 0.82],  # Sun-bleached Rio whitewashed stucco
        [0.84, 0.72, 0.58],  # Warm golden sand-ochre
        [0.80, 0.58, 0.52],  # Sunset dusty-rose apartment facade
        [0.76, 0.80, 0.74],  # Pale Art Deco tropical sage-cream
        [0.78, 0.64, 0.48],  # Warm apricot-travertine
    ])
    cm.GLASS = np.array([
        [0.28, 0.42, 0.52],
        [0.24, 0.36, 0.46],
        [0.36, 0.46, 0.52],
        [0.44, 0.42, 0.36],
        [0.22, 0.30, 0.38],
    ])

    # 2. Carioca signs & disable NYC rooftop water tanks
    cp.SIGN_WORDS[:] = RIO_SIGNS
    psrc = inspect.getsource(cp.place)
    psrc = psrc.replace('pr.add("tank",', 'False and pr.add("tank",')
    pg = dict(vars(cp))
    exec(psrc, pg)
    orig_place = pg["place"]

    beaches_u, osm_trees = load_beaches_and_trees()

    # 3. Wrap city_props.place to emit Calçadão wave mosaic, tunnels/parapets, beachfront palms & Tijuca rainforest!
    def rio_place(D, chains, J, R, own, polys, lift, HF, S, B, zones, core_tiles):
        beaches_full, osm_t = load_beaches_and_trees(D["land_u"])
        D["_beaches_u"] = beaches_full
        pr, cnt = orig_place(D, chains, J, R, own, polys, lift, HF, S, B, zones, core_tiles)
        emit_calcada_promenade(D, chains, HF, S)
        emit_tunnels_and_parapets(D, chains, lift, HF, S, D["_C"])

        road_t = STRtree(polys)
        bld_t = STRtree([b[0] for b in B])
        land_u = D["land_u"]
        rng = np.random.default_rng(86)

        # CRITICAL VISUAL CLEANUP: strip generic broadleaf trees off golden beaches & open waterfront shorelines
        # (Copacabana, Ipanema, Leblon, Botafogo Bay, Lagoa water edge) so views of the sand, bay, Sugarloaf &
        # Christ the Redeemer stay wide-open and framed only by graceful slender coconut & royal palms!
        beach_clear = beaches_full.buffer(16.0) if beaches_full is not None else None
        shore_zone = land_u.boundary.buffer(52.0)
        removed_shore = 0
        for tk, kinds in pr.d.items():
            if "tree" not in kinds:
                continue
            ox, oz = tk[0] * cm.TILE, tk[1] * cm.TILE
            kept = []
            for row in kinds["tree"]:
                wx, wy, wz = ox + row[3], row[7], oz + row[11]
                if beach_clear is not None and shapely.contains_xy(beach_clear, wx, wz):
                    removed_shore += 1
                    continue
                if wy < 9.5 and shapely.contains_xy(shore_zone, wx, wz):
                    removed_shore += 1
                    continue
                kept.append(row)
            if kept:
                kinds["tree"] = kept
            else:
                del kinds["tree"]
        bc.log("cleared %d broadleaf trees from beaches & waterfront vistas" % removed_shore)

        def free_spot(pts, r_road=3.0, r_bld=2.6, allow_beach=False):
            if len(pts) == 0:
                return np.zeros(0, bool)
            ok = shapely.contains_xy(land_u, pts[:, 0], pts[:, 1])
            bad = ~ok
            if not allow_beach and beach_clear is not None:
                bad |= shapely.contains_xy(beach_clear, pts[:, 0], pts[:, 1])
            shp = shapely.points(pts)
            bad[road_t.query(shp, predicate="dwithin", distance=r_road)[0]] = True
            bad[bld_t.query(shp, predicate="dwithin", distance=r_bld)[0]] = True
            return ~bad

        # A. Real OSM trees -> beachfront coconut/royal palms near coast & Lagoa, lush tropical ficus/oak inland!
        n_palm = n_tree = 0
        if len(osm_t) > 0:
            cell = np.floor(osm_t / 16.0).astype(int)
            _, keep_idx = np.unique(cell[:, 0] * 100000 + cell[:, 1], return_index=True)
            pts = osm_t[keep_idx]
            pts = pts[free_spot(pts, 3.0, 2.5, allow_beach=False)]
            ys = HF(pts[:, 0], pts[:, 1])
            on_shore = shapely.contains_xy(shore_zone, pts[:, 0], pts[:, 1])
            for (x, z), y, sh in zip(pts, ys, on_shore):
                u = float(cm.hash01(x, z, 3))
                sc = 0.85 + 0.40 * float(cm.hash01(x, z, 4))
                yaw = float(cm.hash01(x, z, 5)) * 6.283
                if y < 12.0 and sh:
                    # Waterfronts & Lagoa edge get ONLY slender palms (spaced cleanly so vistas stay wide open!)
                    if u < 0.48:
                        pr.add("palm", (x, float(y) + cm.CURB, z), yaw, sc, sc, sc, extra=(u, yaw / 6.283, 0, 0))
                        n_palm += 1
                elif y < 14.0 and u < 0.55:
                    pr.add("palm", (x, float(y) + cm.CURB, z), yaw, sc, sc, sc, extra=(u, yaw / 6.283, 0, 0))
                    n_palm += 1
                else:
                    pr.add("tree", (x, float(y) + cm.CURB, z), yaw, sc, sc, sc, extra=(u, yaw / 6.283, 0, 0))
                    n_tree += 1

        # B. Iconic rhythmic rows of tall beachfront Coconut & Royal Palms lining Copacabana, Ipanema, Leblon & Lagoa!
        prom_palms = []
        for c in chains:
            nm = D["ways"][c["e"][0][0]]["name"]
            if nm not in ("Avenida Atlântica", "Avenida Vieira Souto", "Avenida Delfim Moreira",
                          "Avenida Epitácio Pessoa", "Avenida Borges de Medeiros", "Praia de Botafogo"):
                continue
            if c["L"] < 20.0:
                continue
            is_beach_av = nm in ("Avenida Atlântica", "Avenida Vieira Souto", "Avenida Delfim Moreira")
            step_m = 28.0 if is_beach_av else 36.0
            ts = np.arange(10.0, c["L"] - 8.0, step_m)
            if len(ts) < 2:
                continue
            P = cm.at(c, D["X"], ts)
            hw = np.interp(ts, c["t"], c["hw"])
            T = np.gradient(P, axis=0)
            T /= np.maximum(np.hypot(T[:, 0], T[:, 1]), 1e-6)[:, None]
            R = np.stack([-T[:, 1], T[:, 0]], 1)
            for k in range(len(ts)):
                for side in (-1.0, 1.0):
                    prom_palms.append(P[k] + R[k] * side * (hw[k] + (7.5 if is_beach_av else 4.8)))
        if prom_palms:
            pp = np.array(prom_palms)
            cell = np.floor(pp / 18.0).astype(int)
            _, ki = np.unique(cell[:, 0] * 100000 + cell[:, 1], return_index=True)
            pp = pp[ki]
            # Keep palms right on the Calçadão edge, NEVER scattered deep across the open beach sand!
            pp = pp[free_spot(pp, 3.6, 2.8, allow_beach=False)]
            pys = HF(pp[:, 0], pp[:, 1])
            for (x, z), y in zip(pp, pys):
                if y > 20.0:
                    continue
                u = float(cm.hash01(x, z, 9))
                sc = 0.92 + 0.36 * float(cm.hash01(x, z, 10))
                yaw = u * 6.283
                pr.add("palm", (x, float(y) + cm.CURB, z), yaw, sc, sc, sc, extra=(u, yaw / 6.283, 0, 0))
                n_palm += 1

        # C. Lush emerald Tijuca / Corcovado / Urca / Dois Irmãos rainforest canopy on slopes (not sheer vertical granite!)
        forest_pts = []
        for g in D["green_polys"]:
            if g.area < 500.0:
                continue
            x0, z0, x1, z1 = g.bounds
            s = 24.0
            gx, gz = np.meshgrid(np.arange(x0, x1 + s, s), np.arange(z0, z1 + s, s))
            q = np.stack([gx.ravel(), gz.ravel()], 1)
            q += rng.uniform(-s * 0.42, s * 0.42, q.shape)
            m = shapely.contains_xy(g, q[:, 0], q[:, 1])
            if m.any():
                forest_pts.append(q[m])
        if forest_pts:
            fp = np.concatenate(forest_pts)
            fp = fp[free_spot(fp, 4.5, 4.0, allow_beach=False)]
            # Only plant rainforest trees where slope isn't a sheer vertical granite cliff (keep Sugarloaf bare granite rock!)
            eps = 5.0
            hx = (HF(fp[:, 0] + eps, fp[:, 1]) - HF(fp[:, 0] - eps, fp[:, 1])) / (2.0 * eps)
            hz = (HF(fp[:, 0], fp[:, 1] + eps) - HF(fp[:, 0], fp[:, 1] - eps)) / (2.0 * eps)
            slope = np.hypot(hx, hz)
            ok_slope = slope < 0.72
            fp = fp[ok_slope]
            fys = HF(fp[:, 0], fp[:, 1])
            for (x, z), y in zip(fp, fys):
                u = float(cm.hash01(x, z, 11))
                if u > 0.58:
                    continue
                sc = 0.90 + 0.55 * float(cm.hash01(x, z, 12))
                yaw = u * 6.283
                pr.add("tree", (x, float(y) + cm.CURB, z), yaw, sc, sc, sc, extra=(u, u, 0, 0))
                n_tree += 1
        bc.log("Rio tropical flora: palms=%d rainforest/street_trees=%d" % (n_palm, n_tree))
        return pr, cnt

    cp.place = rio_place

    # 4. Patch city_mesh.emit_ground to pass true heightfield normals + golden sand beach & emerald Tijuca tint!
    orig_emit_ground = cm.emit_ground
    def rio_emit_ground(D, R, own, polys, HF, S, C, B, tiles):
        D["_C"] = C
        beaches_full, _ = load_beaches_and_trees(D["land_u"])
        D["_beaches_u"] = beaches_full
        # Add beaches to D["parks"] so emit_ground classifies them as terrain (golden sand!) instead of concrete sidewalk!
        if beaches_full is not None:
            for g in shapely.get_parts(beaches_full):
                if g.geom_type == "Polygon" and g.area > 120.0:
                    D["parks"].append(("Rio Beach", g))
        before = len(S.d["terrain"])
        res = orig_emit_ground(D, R, own, polys, HF, S, C, B, tiles)
        new_entries = []
        for entry in S.d["terrain"][before:]:
            K, P, N, UV, UV2, COL = entry
            if np.abs(N[:, 0, 1]).mean() > 0.99:
                N2, C2 = terrain_normals_and_colors(P, HF, beaches_full)
                new_entries.append((K, P, N2, UV, UV2, C2))
            else:
                # Sheer sea-cliff granite faces plunging into Atlantic (Niemeyer / Sugarloaf / Urca): warm Rio granite!
                C2 = np.broadcast_to([0.96, 0.88, 0.80, 1.0], (len(P), 3, 4)).copy()
                new_entries.append((K, P, N, UV, UV2, C2))
        S.d["terrain"][before:] = new_entries
        return res

    cm.emit_ground = rio_emit_ground

    # 5. Pack custom `palm` multimeshes + `calcada` wave mosaic surface into ground tiles (`g`),
    #    and give `far` terrain true normals + Rio emerald/granite/sand colors!
    rsrc = inspect.getsource(cm.run)
    old_mm = 'for kind, rows in PT.get(t, {}).items(): (g if kind in ("lamp", "screen", "tree") else d)["mm_" + kind] = np.array(rows, "<f4")'
    new_mm = 'for kind, rows in PT.get(t, {}).items(): (g if kind in ("lamp", "screen", "tree", "palm") else d)["mm_" + kind] = np.array(rows, "<f4")'
    assert old_mm in rsrc, "city_mesh.run mm_ line changed!"
    old_far = 'land = np.array(list(D["land"]) + [box(*b) for b in CITY.EXTRA_LAND], object); _, F0, _ = drape(land, lambda x, z: np.maximum(HF(x, z) - 2.6, .4), 0, 256.0); FS = Soup(); FS.add("terrain", F0, [0, 1., 0], key=[0, 0])'
    new_far = 'land = np.array(list(D["land"]) + [box(*b) for b in CITY.EXTRA_LAND], object); _, F0, _ = drape(land, _far_hf(D, HF), 0, 96.0); FS = Soup(); _fn, _fc = _far_nc(F0, HF, D.get("_beaches_u")); FS.add("terrain", F0, _fn, C=_fc, key=[0, 0])'
    assert old_far in rsrc, "city_mesh.run far line changed!"
    def _make_far_hf(D, HF):
        # Sink coarse `far` terrain well below roads (especially cliff-cut roads like Avenida Niemeyer!)
        # so 96 m coarse triangles NEVER bridge across concave cliff cuts or poke through roads,
        # while high granite peaks (Sugarloaf, Corcovado, Dois Irmãos) keep their full majestic silhouettes!
        rpts = D["X"][::2]
        rtree = STRtree(shapely.points(rpts))
        def _hf(x, z):
            x = np.asarray(x, float); z = np.asarray(z, float)
            y = HF(x, z)
            pts = shapely.points(np.stack([x, z], 1))
            hit = np.zeros(len(x), bool)
            hit[rtree.query(pts, predicate="dwithin", distance=115.0)[0]] = True
            drop = np.where(hit, 28.0, 2.4)
            return np.where(hit, y - drop, np.maximum(y - drop, 0.3))
        return _hf
    rg = dict(vars(cm))
    rg["_far_hf"] = _make_far_hf
    rg["_far_nc"] = lambda F0, HF, bu: terrain_normals_and_colors(F0, HF, bu if bu is not None else beaches_u)
    rsrc2 = rsrc.replace(old_mm, new_mm).replace(old_far, new_far)
    exec(rsrc2, rg)
    cm.run = rg["run"]

    os.environ["SIGNS"] = "1"

# ------------------------------------------------------------------ stages
def stage_net():
    orig_load_land = bc.load_land
    def rio_load_land():
        bb, land, parks = orig_load_land()
        # Complete the full eastern granite tip of Sugarloaf (Pão de Açúcar) jutting into Guanabara Bay
        sugar_tip = Point(*bc.proj(-43.15540, -22.94915)).buffer(330.0, quad_segs=16)
        land = [unary_union([p, sugar_tip]) if p.intersects(sugar_tip) else p for p in land]
        lagoa = extract_lagoa_polygon()
        if lagoa is not None:
            new_land = []
            for p in land:
                diff = p.difference(lagoa)
                for g in shapely.get_parts(diff):
                    if g.geom_type == "Polygon" and g.area > 100.0:
                        new_land.append(g)
            land = new_land
        return bb, land, parks

    bc.load_land = rio_load_land
    bc.build_heights = rio_heights
    bc.stage_net()

    D = pickle.load(open(bc.CACHE + "/a.pkl", "rb"))
    land_u = unary_union(D["land"]).buffer(0)
    HF = bc.Height(D["H"])
    beaches_u, _ = load_beaches_and_trees(land_u)

    # Add lush emerald Tijuca / Corcovado / Urca / Dois Irmãos / Cantagalo mountain slopes (h > 36 m) to parks
    # so Rio's mountains render as verdant Atlantic rainforest + granite rock while lowland Zona Sul keeps crisp sidewalks!
    xs = bc.GX0 + 32.0 * np.arange(int(bc.CITY.GRID[2] / 32) + 1)
    zs = bc.GZ0 + 32.0 * np.arange(int(bc.CITY.GRID[3] / 32) + 1)
    hill_boxes = []
    for x in xs[:-1]:
        for z in zs[:-1]:
            if float(HF(x + 16.0, z + 16.0)) > 36.0:
                hill_boxes.append(box(x, z, x + 32.0, z + 32.0))
    if hill_boxes:
        hill_poly = unary_union(hill_boxes).intersection(land_u)
        for g in shapely.get_parts(hill_poly):
            if g.geom_type == "Polygon" and g.area > 2000.0:
                D["parks"].append(("Tijuca Rainforest Slope", g))
        bc.log("added emerald Tijuca/Corcovado/Sugarloaf mountain slopes: %.2f km2" % (hill_poly.area / 1e6))

    pickle.dump(D, open(bc.CACHE + "/a.pkl", "wb"))
    prepare_buildings(land_u, HF, beaches_u)

def stage_heights():
    bc.stage_heights()

def stage_geo():
    patch_rio()
    bc.stage_geo()

if __name__ == "__main__":
    os.makedirs(bc.CACHE, exist_ok=True)
    os.makedirs(bc.OUT, exist_ok=True)
    for s in sys.argv[1:] or ["net", "heights", "geo"]:
        globals()["stage_" + s]()
        bc.log("done", s)
