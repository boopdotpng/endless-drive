#!/usr/bin/env python
"""Bakes Hong Kong through build_city.py with left-hand traffic, real z14 Victoria Peak topography,
Victoria Harbour crossings & seawalls, lush mountain slopes, and Cantonese 1986 neon sign atlas.
Usage: tools/.venv/bin/python tools/mapdata/hong_kong/build.py [net] [heights] [geo]"""
import inspect, json, math, os, pickle, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "..")]
os.environ["CITY"] = "hong_kong"

import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import shapely
from shapely import STRtree
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import unary_union
import build_city as bc

RAW_HK = os.path.join(bc.RAW, "hong_kong")

# ------------------------------------------------------------------ landmarks suppressed from generic OSM buildings
# (id, lon, lat, heading_deg, half_x, half_z, osm_ids)
# Matches src/landmarks/hong_kong/hk_landmarks.gd footprints so zero z-fighting occurs!
LANDMARKS = [
    ("bank_of_china",   114.16157, 22.27927, 105.8, 30.0, 30.0, {25604760}),
    ("two_ifc",         114.15928, 22.28530, 299.5, 32.0, 32.0, {25589595}),
    ("hsbc_main",       114.15954, 22.28028, 284.6, 36.0, 31.0, {295407347}),
    ("lippo_centre",    114.16351, 22.27937, 128.1, 52.0, 30.0, {47174644, 107336260, 107336263}),
    ("central_plaza",   114.17364, 22.27996,  85.6, 35.0, 31.0, {27087018}),
    ("the_center",      114.15473, 22.28461, 190.0, 31.0, 31.0, {148228888}),
    ("peak_tower",      114.14999, 22.27126,  95.5, 38.0, 18.0, {143716612}),
    ("jardine_house",   114.15915, 22.28300,  31.8, 21.0, 30.0, {42293714}),
    ("tst_clock_tower", 114.16954, 22.29359, 130.8,  7.0,  7.0, {37664321}),
]

# ------------------------------------------------------------------ real AWS Terrarium z14 terrain (bare-earth filtered)
def hk_heights(land):
    """Smooth, drivable real Hong Kong terrain from AWS Terrarium z14 tiles (Victoria Peak to Victoria Harbour)."""
    z = 14
    n = 2 ** z
    TX = [13386, 13387, 13388, 13389]
    TY = [7150, 7151, 7152]
    mos = np.zeros((len(TY) * 256, len(TX) * 256), dtype=np.float64)
    for i, tx in enumerate(TX):
        for j, ty in enumerate(TY):
            p = np.asarray(Image.open(f"{bc.RAW}/elev/{z}_{tx}_{ty}.png").convert("RGB")).astype(np.float64)
            mos[j * 256:j * 256 + 256, i * 256:i * 256 + 256] = p[..., 0] * 256.0 + p[..., 1] + p[..., 2] / 256.0 - 32768.0
    mos = np.clip(mos, 0.0, 560.0)

    C = 32.0
    k = int(C / bc.STEP)
    xs = bc.GX0 + C * np.arange((bc.GNX - 1) // k + 1)
    zs = bc.GZ0 + C * np.arange((bc.GNZ - 1) // k + 1)
    lon = bc.LON0 + xs / bc.KX
    lat = np.radians(bc.LAT0 - zs / bc.KZ)
    px = ((lon + 180.0) / 360.0 * n - TX[0]) * 256.0 - 0.5
    py = ((1.0 - np.arcsinh(np.tan(lat)) / math.pi) / 2.0 * n - TY[0]) * 256.0 - 0.5
    ii = np.clip(px.astype(int), 0, mos.shape[1] - 2)
    jj = np.clip(py.astype(int), 0, mos.shape[0] - 2)
    fx = np.clip(px - ii, 0.0, 1.0)[None, :]
    fy = np.clip(py - jj, 0.0, 1.0)[:, None]
    J, I = np.meshgrid(jj, ii, indexing="ij")
    h_raw = (
        (mos[J, I] * (1.0 - fx) + mos[J, I + 1] * fx) * (1.0 - fy)
        + (mos[J + 1, I] * (1.0 - fx) + mos[J + 1, I + 1] * fx) * fy
    )

    XX, ZZ = np.meshgrid(xs, zs)
    wet = ~shapely.contains_xy(land, XX, ZZ)

    # Identify Victoria Harbour water (strictly inside map bbox, not southern mountain edge beyond bbox!)
    x0, z1 = bc.proj(*bc.CITY.BBOX[:2])
    x1, z0 = bc.proj(*bc.CITY.BBOX[2:])
    in_bb = (XX > x0 + 32.0) & (XX < x1 - 32.0) & (ZZ > z0 + 32.0) & (ZZ < z1 - 32.0)
    harbour = wet & in_bb & (ZZ < 1200.0)

    # Distance in metres from Victoria Harbour shoreline (for crisp reclaimed waterfront seawalls)
    dist = np.full(h_raw.shape, 1400.0)
    dist[harbour] = 0.0
    for _ in range(36):
        for dr, dc, w0 in ((-1, 0, 1.0), (1, 0, 1.0), (0, -1, 1.0), (0, 1, 1.0),
                           (-1, -1, 1.414), (-1, 1, 1.414), (1, -1, 1.414), (1, 1, 1.414)):
            dist = np.minimum(dist, np.roll(dist, (dr, dc), (0, 1)) + w0 * C)
        dist[harbour] = 0.0

    # Bare-earth filter: local 15th-percentile over 7x7 (224m) window strips skyscraper DSM spikes while keeping mountains!
    h_land = np.where(harbour, np.nan, h_raw)
    pad = np.pad(h_land, 3, mode="edge")
    stack = [pad[r:r + h_raw.shape[0], c:c + h_raw.shape[1]] for r in range(7) for c in range(7)]
    with np.errstate(all="ignore"):
        bare = np.nanpercentile(np.stack(stack, 0), 15, axis=0)
    bare = np.where(np.isnan(bare), 3.6, bare)

    # Kowloon / Tsim Sha Tsui peninsula (north of harbour, ZZ < -260): flat urban coastal plain (3.8..12m)
    kowloon = (~harbour) & (ZZ < -260.0)
    h_kowloon = np.clip(3.8 + np.maximum(bare - 18.0, 0.0) * 0.22, 3.8, 12.0)
    h_kowloon = 3.8 + (h_kowloon - 3.8) * np.clip((dist - 60.0) / 260.0, 0.0, 1.0)

    # Hong Kong Island: flat reclaimed waterfront (3.8m crisp seawall!) transitioning smoothly into steep Mid-Levels & Victoria Peak!
    # Strip ~26m urban DSM building bias in dense lowlands (< 105m) while preserving full 380-490m Victoria Peak height!
    urban_bias = 26.0 * np.clip(1.0 - bare / 105.0, 0.0, 1.0)
    h_island = np.maximum(3.8, bare - urban_bias)
    # Keep the entire reclaimed north-shore strip (Central, Wan Chai, Causeway Bay) cleanly at seawall height (3.8..4.6m)
    shore_ramp = np.clip((dist - 120.0) / 280.0, 0.0, 1.0)
    h_island = 3.8 + (h_island - 3.8) * (shore_ramp ** 1.25)

    h = np.where(kowloon, h_kowloon, h_island)

    # Spread land heights smoothly into harbour water cells so coastal roads never sag
    w = (~harbour).astype(np.float64)
    num, den = bc.gauss(h * w, 2.0), bc.gauss(w, 2.0)
    num2, den2 = bc.gauss(h * w, 10.0), bc.gauss(w, 10.0)
    fill = np.where(den > 0.05, num / np.maximum(den, 1e-6),
                    np.where(den2 > 1e-4, num2 / np.maximum(den2, 1e-6), 3.8))
    h = np.where(harbour, fill, h)

    # One-sided cliff limiter (ONLY lowers overly steep mountain cliffs; NEVER lifts the sea-level harbourfront!)
    h = bc.gauss(h, 0.9)
    S = 0.175 * C
    lo = h.copy()
    for _ in range(55):
        for a, b, d in ((0, 1, 1.0), (1, 0, 1.0), (1, 1, 1.414), (1, -1, 1.414)):
            for sgn in (1, -1):
                q = np.roll(lo, (sgn * a, sgn * b), (0, 1)) + S * d
                lo = np.minimum(lo, q)
    # Re-pin the harbourfront & Kowloon shoreline cleanly to 3.8..4.6m so vertical seawalls meet Victoria Harbour cleanly!
    h = np.maximum(lo, 3.6)
    h = np.where(dist < 95.0, np.minimum(h, 4.3), h)
    h = bc.gauss(h, 0.9)
    h = np.where(harbour, 3.8, h)
    h = bc.gauss(bc.upsample(h, k), 1.6)
    return h.astype(np.float64)

# ------------------------------------------------------------------ buildings preprocessing
def parse_m(val):
    if not val:
        return 0.0
    m = re.match(r"\s*([0-9]+(?:\.[0-9]+)?)", str(val))
    return float(m.group(1)) if m else 0.0

def default_height(cx, cz, area, t, gy):
    """Authentic Hong Kong vertical city density when OSM omits height/levels."""
    r = math.sin(cx * 0.137 + cz * 0.293) * 43758.5453
    r = r - math.floor(r)
    btype = t.get("building", "yes")
    if btype in ("garage", "shed", "kiosk", "hut", "toilets", "pavilion", "substation", "transformer_tower"):
        return 4.5 + 2.5 * r
    # High Victoria Peak hillside villas / houses (gy > 200m)
    if gy > 200.0:
        return 8.0 + 7.0 * r
    # Mid-Levels residential blocks (gy 45..200m): keep below Victoria Peak's dramatic skyline overlook!
    if gy > 45.0:
        return 24.0 + 30.0 * r + (10.0 if area > 500 else 0.0)
    # Central & Admiralty skyscraper canyon (-950 < cx < 450, cz > 100)
    if -950 < cx < 450 and cz > 100:
        return 52.0 + 78.0 * r + (35.0 if area > 850 else 0.0)
    # Wan Chai & Causeway Bay dense neon canyons (cx >= 450, cz > 150)
    if cx >= 450 and cz > 150:
        return 38.0 + 54.0 * r + (22.0 if area > 800 else 0.0)
    # Tsim Sha Tsui / Kowloon dense commercial blocks (cz < -200)
    if cz < -200:
        return 32.0 + 42.0 * r + (18.0 if area > 900 else 0.0)
    # Sheung Wan / Sai Ying Pun
    return 34.0 + 44.0 * r

def year_of(cx, cz, h, t):
    """Hong Kong architectural mix: shimmering Central glass towers + 1960s-80s concrete/tile Wan Chai & TST towers."""
    btype = t.get("building", "yes")
    if h > 110.0:
        return 2000
    if -950 < cx < 450 and cz > 100 and h > 58.0:
        return 1995
    if btype in ("commercial", "office") and h > 65.0:
        return 1992
    if h > 36.0:
        return 1978
    return 1962

def prepare_buildings(land_u, HF):
    """Parse OSM buildings.json, merge building:part heights, suppress hand-modeled landmarks."""
    raw = json.load(open(os.path.join(RAW_HK, "buildings.json")))["elements"]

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
        if t.get("building") in ("roof", "bridge", "houseboat", "boat", "ruins", "canopy", "footbridge") or t.get("man_made") == "pier":
            continue
        if t.get("layer", "0").startswith("-"):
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
                h = lv * 3.4 + 1.5
        if "building" in t:
            main_blds.append((e["id"], p, h, t))
        elif "building:part" in t and t.get("building:part") != "roof":
            part_blds.append((e["id"], p, h, t))

    # Upgrade parent building heights from enclosed building:part tags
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

    # Keep standalone building:parts (e.g. relation buildings)
    if main_blds and part_blds:
        mtree = STRtree([b[1] for b in main_blds])
        for eid, p, h, t in part_blds:
            if p.area < 55.0:
                continue
            if not len(mtree.query(p.representative_point(), predicate="intersects")):
                main_blds.append((eid, p, h, t))

    out = []
    replaced = []
    for eid, p, h, t in main_blds:
        rp = p.representative_point()
        if not land_u.contains(rp):
            continue
        if eid in lm_osm or lm_union.intersects(rp):
            if p.area > 25.0:
                replaced.append(p.simplify(0.6))
            continue
        cx, cz = p.centroid.x, p.centroid.y
        gy = float(HF(cx, cz))
        if h < 3.5:
            h = default_height(cx, cz, p.area, t, gy)
        h = min(h, 285.0)
        yr = year_of(cx, cz, h, t)
        q = shapely.set_precision(p.simplify(0.45).buffer(0), 0.05)
        for part in shapely.get_parts(q):
            if part.geom_type == "Polygon" and part.is_valid and part.area > 16.0:
                out.append((part, h, yr))

    os.makedirs(bc.CACHE, exist_ok=True)
    pickle.dump({"bld": out, "replaced": replaced}, open(bc.CACHE + "/bld.pkl", "wb"))
    bc.log("prepared Hong Kong buildings:", len(out), "replaced landmark footprints:", len(replaced))

# ------------------------------------------------------------------ 1986 Cantonese & English neon sign atlas
HK_WIDE_SIGNS = [
    "香港大酒樓 HONG KONG", "金龍飯店 DRAGON BAR", "翠華茶室 KOWLOON TEA", "霓虹夜總會 NEON CLUB",
    "翡翠戲院 JADE CINEMA", "銀星賓館 STAR HOTEL", "海景大押 PAWN & CO", "東方舞廳 ORIENTAL",
    "皇后酒家 QUEEN PALACE", "旺角海鮮 SEAFOOD 86", "灣仔冰室 WAN CHAI CAFE", "銅鑼灣商場 CAUSEWAY",
    "紅燈籠酒家 RED LANTERN", "鳳凰茶樓 PHOENIX TEA", "明珠唱片 PEARL VINYL", "蘭桂坊酒吧 JAZZ BAR",
    "九龍飯店 KOWLOON 86", "寶石戲院 RUBY CINEMA", "幸運麵家 LUCKY NOODLE", "太平酒家 PEAK LOUNGE",
    "金鳳賓館 GOLDEN INN", "翡翠茶室 JADE GARDEN", "銀龍夜總會 SILVER CLUB", "維港酒樓 HARBOUR VIEW",
    "香港夜市 NIGHT MARKET", "絲綢洋服 SILK TAILOR", "海皇點心 DIM SUM 86", "星光舞廳 STARLIGHT",
    "廣東茶居 CANTON TEA", "天星碼頭 STAR FERRY", "金獅酒吧 GOLDEN LION", "午夜電台 MIDNIGHT FM",
]

HK_TALL_SIGNS = [
    "香港大酒樓", "金龍大飯店", "霓虹夜總會", "翠華茶餐廳", "翡翠大戲院", "銀星大賓館", "海景大押", "東方大舞廳",
    "皇后大酒家", "旺角海鮮坊", "灣仔老冰室", "銅鑼灣商場", "紅燈籠酒吧", "鳳凰大茶樓", "明珠黑膠行", "蘭桂坊爵士",
    "九龍大飯店", "寶石大戲院", "幸運雲吞麵", "太平山茶居", "金鳳大賓館", "翡翠海鮮閣", "銀龍夜總會", "維港海景樓",
    "香港不夜城", "老上海洋服", "海皇點心店", "星光大舞廳", "廣東燒臘店", "天星大藥房", "金獅卡拉OK", "午夜錄音室",
]

def hk_sign_atlas(path):
    """2048x2048 RGBA neon sign atlas with authentic Traditional Cantonese + English 1986 Hong Kong typography!"""
    # Classic Wong Kar-wai Hong Kong neon palette: hot magenta, electric cyan, neon gold, jade emerald, crimson, violet, warm sodium!
    hues = [
        (255, 35, 115),   # Wong Kar-wai magenta-crimson
        (25, 235, 255),   # electric cyan
        (255, 185, 30),   # golden sodium-amber
        (50, 255, 145),   # jade emerald green
        (255, 65, 45),    # classic HK neon red
        (195, 85, 255),   # violet neon
        (255, 235, 170),  # warm fluorescent cream
        (65, 155, 255),   # harbour electric blue
    ]
    cjk_paths = [
        "/System/Library/Fonts/STHeiti Medium.ttc",
        "/System/Library/Fonts/Hiragino Sans GB.ttc",
        "/System/Library/Fonts/STHeiti Light.ttc",
    ]
    cjk_font_path = next((p for p in cjk_paths if os.path.exists(p)), None)

    def get_font(sz):
        if cjk_font_path:
            try:
                return ImageFont.truetype(cjk_font_path, sz)
            except Exception:
                pass
        return ImageFont.load_default(sz)

    im = Image.new("RGBA", (2048, 2048))

    def cell(w, h, draw_fn, col, border_col=None):
        m = Image.new("L", (w, h))
        d = ImageDraw.Draw(m)
        draw_fn(d, w, h)
        halo = m.filter(ImageFilter.GaussianBlur(10)).point(lambda v: min(255, int(v * 0.62)))
        edge = m.filter(ImageFilter.GaussianBlur(1))
        a = np.maximum(np.asarray(halo), np.asarray(edge))
        rgb = np.zeros((h, w, 3), np.uint8)
        core = np.asarray(edge)[..., None] / 255.0
        rgb[:] = np.clip(np.array(col) * (1.0 - core * 0.28) + 255.0 * core * 0.28, 0, 255)
        return Image.fromarray(np.dstack([rgb, a]).astype(np.uint8), "RGBA")

    def fit(d, text, w, h):
        s = h
        while s > 10:
            f = get_font(s)
            b = d.textbbox((0, 0), text, font=f)
            if b[2] - b[0] < w and b[3] - b[1] < h:
                return f, b
            s -= 4
        f = get_font(12)
        return f, d.textbbox((0, 0), text, font=f)

    for i in range(32):
        col = hues[i % 8]
        w_text = HK_WIDE_SIGNS[i]
        t_text = HK_TALL_SIGNS[i]

        def wide(d, w, h, word=w_text, idx=i):
            d.rounded_rectangle((10, 8, w - 11, h - 9), 16, outline=255, width=6)
            if idx % 2 == 0:
                d.rounded_rectangle((20, 18, w - 21, h - 19), 10, outline=180, width=2)
            f, b = fit(d, word, w - 64, h - 46)
            d.text(((w - b[2] - b[0]) / 2, (h - b[3] - b[1]) / 2), word, font=f, fill=255)

        def tall(d, w, h, word=t_text, idx=i):
            d.rounded_rectangle((8, 8, w - 9, h - 9), 14, outline=255, width=5)
            if idx % 3 == 0:
                d.rounded_rectangle((17, 17, w - 18, h - 18), 8, outline=190, width=2)
            chars = list(word)[:6]
            s = min(74, int((h - 54) / max(len(chars), 1) * 0.88))
            f = get_font(s)
            step = (h - 48) / max(len(chars), 1)
            for k, ch in enumerate(chars):
                b = d.textbbox((0, 0), ch, font=f)
                d.text(((w - b[2] - b[0]) / 2, 24 + step * (k + 0.5) - (b[3] + b[1]) / 2), ch, font=f, fill=255)

        im.paste(cell(512, 128, wide, col), ((i % 2) * 512, (i // 2) * 128))
        im.paste(cell(128, 512, tall, col), (1024 + (i % 8) * 128, (i // 8) * 512))
    im.save(path, "PNG")
    bc.log("wrote Hong Kong Cantonese neon sign atlas:", path, "font:", cjk_font_path or "default")

# ------------------------------------------------------------------ Hong Kong left-hand driving & neon street patches
def patch_left_hand():
    """Switch city_lanes to Hong Kong left-hand driving, boost vertical blade signs, & set HK palette."""
    import city_lanes, city_props, city_mesh as cm

    # 1. Left-hand traffic lanes (exact verified swap used by Tokyo & London)
    src = inspect.getsource(city_lanes.build_lanes)
    old = "f, r = ids[m // 2:], ids[:m // 2][::-1]"
    new = "f, r = ids[:m // 2], ids[m // 2:][::-1]"
    assert src.count(old) == 1, "city_lanes.build_lanes changed!"
    g = dict(vars(city_lanes))
    exec(src.replace(old, new), g)
    city_lanes.build_lanes = g["build_lanes"]

    # 2. Left-hand stop lines, no NYC rooftop tanks, & bolder projecting Hong Kong vertical neon blades!
    psrc = inspect.getsource(city_props.place)
    psrc = psrc.replace("s + r * (0 if c[\"one\"] else hw / 2)", "s + r * (0 if c[\"one\"] else -hw / 2)")
    psrc = psrc.replace('pr.add("tank",', 'False and pr.add("tank",')
    # Favor dramatic tall vertical blade signs (65% blade vs 35% flat) protruding boldly out over HK streets!
    psrc = psrc.replace("if u[1] < .5:", "if u[1] < .32:")
    psrc = psrc.replace("hg = min(4.0 + 5.5 * u[2], hh - 5.5); w = hg / 4;", "hg = min(5.5 + 7.0 * u[2], hh - 5.0); w = hg / 3.4;")
    pg = dict(vars(city_props))
    exec(psrc, pg)
    city_props.place = pg["place"]
    city_props.sign_atlas = hk_sign_atlas

    # 3. Hong Kong architectural palette (sun-baked pastel mosaic tiles, concrete tong lau, sleek Central blue/emerald glass)
    cm.TINTS = np.array([
        [0.72, 0.70, 0.64],  # Sun-weathered warm Hong Kong cream concrete
        [0.64, 0.68, 0.64],  # Classic HK pale jade-sage mosaic tile
        [0.70, 0.56, 0.46],  # Warm terracotta / apricot Wan Chai apartment tile
        [0.58, 0.62, 0.66],  # Cool silvery-grey reinforced concrete
        [0.68, 0.64, 0.50],  # Golden ochre Mid-Levels / TST stucco
        [0.76, 0.74, 0.70],  # Bright off-white harbourfront tower cladding
        [0.48, 0.46, 0.44],  # Dark weathered urban concrete
    ])
    cm.GLASS = np.array([
        [0.22, 0.36, 0.48],  # Central harbour blue reflective curtain wall
        [0.20, 0.34, 0.36],  # Emerald-teal HK financial glass
        [0.36, 0.44, 0.50],  # Silver-ice glass
        [0.44, 0.42, 0.34],  # Bronze-gold glass (Central Plaza / Lippo district)
        [0.18, 0.24, 0.32],  # Deep midnight steel-blue glass
    ])

    os.environ["SIGNS"] = "1"

# ------------------------------------------------------------------ stages
def stage_net():
    bc.build_heights = hk_heights
    bc.stage_net()
    D = pickle.load(open(bc.CACHE + "/a.pkl", "rb"))
    land_u = unary_union(D["land"]).buffer(0)
    HF = bc.Height(D["H"])

    # 1. Convert Cross-Harbour & Western Harbour underwater segments into scenic elevated harbour bridges
    # so Hong Kong Island & Tsim Sha Tsui form ONE connected drivable road network above Victoria Harbour!
    harbour_pat = re.compile(r"Cross-Harbour|海底隧道|Western Harbour|西區海底", re.I)
    fixed = 0
    for w in D["ways"]:
        ln = LineString([bc.proj(*p) for p in w["pts"]])
        is_cross = bool(harbour_pat.search(w.get("nm", "")))
        over_water = not land_u.contains(ln.interpolate(0.5, normalized=True))
        if is_cross and (w["tun"] or w["order"] < 0 or over_water):
            w["tun"] = False
            w["br"] = True
            w["order"] = 1
            fixed += 1
        elif over_water and not w["br"]:
            w["br"] = True
            w["order"] = max(1, w["order"])
            fixed += 1
    bc.log("converted %d harbour-crossing segments into bridges" % fixed)

    # 1b. Stitch Cross-Harbour Bridge NB/SB ramps cleanly into Hong Kong Island (Causeway Bay) & Kowloon (TST) SCCs
    # so the Cross-Harbour crossing AND all of Tsim Sha Tsui stay inside the single main connected component!
    ways = D["ways"]
    ids_map = {}
    adj = []
    def _nid(pt):
        k = (round(pt[0], 7), round(pt[1], 7))
        if k not in ids_map:
            ids_map[k] = len(adj)
            adj.append([])
        return ids_map[k]
    for w in ways:
        ns = [_nid(pt) for pt in w["pts"]]
        w["_ns"] = ns
        for a, b in zip(ns, ns[1:]):
            adj[a].append(b)
            if not w["one"]:
                adj[b].append(a)
    comp = bc.scc(len(adj), adj)
    from collections import Counter
    top2 = [c for c, _ in Counter(comp).most_common(2)]
    if len(top2) == 2:
        hk_id, tst_id = top2[0], top2[1]
        hk_pts = [pt for w in ways for pt, ni in zip(w["pts"], w["_ns"]) if comp[ni] == hk_id]
        tst_pts = [pt for w in ways for pt, ni in zip(w["pts"], w["_ns"]) if comp[ni] == tst_id]
        def _near_pt(pool, target):
            tx, tz = bc.proj(*target)
            return min(pool, key=lambda p: math.hypot(bc.proj(*p)[0] - tx, bc.proj(*p)[1] - tz))
        cht = [w for w in ways if ("cross-harbour" in w["nm"].lower() or "海底隧道" in w["nm"]) and w["pts"][0][0] > 114.175]
        nb_ways = [w for w in cht if w["pts"][-1][1] > w["pts"][0][1]]
        sb_ways = [w for w in cht if w["pts"][-1][1] < w["pts"][0][1]]
        if nb_ways and sb_ways:
            nb_s = min([w["pts"][0] for w in nb_ways], key=lambda p: p[1])
            nb_n = max([w["pts"][-1] for w in nb_ways], key=lambda p: p[1])
            sb_n = max([w["pts"][0] for w in sb_ways], key=lambda p: p[1])
            sb_s = min([w["pts"][-1] for w in sb_ways], key=lambda p: p[1])
            hk_nb = _near_pt(hk_pts, nb_s)
            hk_sb = _near_pt(hk_pts, sb_s)
            tst_nb = _near_pt(tst_pts, nb_n)
            tst_sb = _near_pt(tst_pts, sb_n)
            for idx, (p0, p1) in enumerate([(hk_nb, nb_s), (nb_n, tst_nb), (tst_sb, sb_n), (sb_s, hk_sb)]):
                # Subdivide smoothly into intermediate points
                pts = [(p0[0] + (p1[0] - p0[0]) * t / 4.0, p0[1] + (p1[1] - p0[1]) * t / 4.0) for t in range(5)]
                ways.append(dict(
                    id=-900 - idx, pts=pts, cls=5, fw=2, bw=0, one=True, br=False, order=0,
                    name="Cross-Harbour Link", nm="Cross-Harbour Link|海底隧道", hw="trunk_link", core=True, tun=False
                ))
            bc.log("stitched 4 Cross-Harbour Bridge portal connectors uniting HK Island & TST")
    for w in ways:
        w.pop("_ns", None)

    # 2. Add lush Victoria Peak & Mid-Levels mountainside polygons to parks so the whole mountainside gets
    # rich subtropical green terrain AND lush hillside trees (not concrete sidewalk!)
    xs = bc.GX0 + 32.0 * np.arange(int(bc.CITY.GRID[2] / 32) + 1)
    zs = bc.GZ0 + 32.0 * np.arange(int(bc.CITY.GRID[3] / 32) + 1)
    # Build green hillside cover on HK Island slopes where elevation > 42m
    hill_boxes = []
    for x in xs[:-1]:
        for z in zs[:-1]:
            if z > 400.0 and float(HF(x + 16.0, z + 16.0)) > 42.0:
                hill_boxes.append(box(x, z, x + 32.0, z + 32.0))
    if hill_boxes:
        hill_poly = unary_union(hill_boxes).intersection(land_u)
        for g in shapely.get_parts(hill_poly):
            if g.geom_type == "Polygon" and g.area > 2000:
                D["parks"].append(("Victoria Peak Hillside", g))
        bc.log("added lush Victoria Peak hillside forest area: %.2f km2" % (hill_poly.area / 1e6))

    pickle.dump(D, open(bc.CACHE + "/a.pkl", "wb"))
    prepare_buildings(land_u, HF)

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
