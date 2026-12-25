#!/usr/bin/env python
"""Bakes the French Riviera (Nice -> Villefranche -> Eze -> Monaco) through build_city.py
with real z14 Terrarium cliff elevation, true terrain normals & limestone cliff tinting,
carved cliffside road tunnels, Provençal stone parapets, Mediterranean pastel architecture,
and real OSM + coastal cypress/palm/olive vegetation.

Usage: tools/.venv/bin/python tools/mapdata/riviera/build.py [net] [heights] [geo]"""
import inspect, json, math, os, pickle, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "..")]
os.environ["CITY"] = "riviera"

import numpy as np
from PIL import Image
import shapely
from shapely import STRtree
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import unary_union
import build_city as bc

RAW_RIVIERA = os.path.join(bc.RAW, "riviera")

# Hand-modeled Riviera landmarks suppressed from generic OSM buildings (zero z-fighting!)
# (id, lon, lat, heading_deg, half_x, half_z, osm_ids)
LANDMARKS = [
    ("casino_monte_carlo",   7.42810, 43.73928, 338.0,  58.0,  52.0, {161769674, 157719654}),
    ("princes_palace",       7.42025, 43.73115,  32.0,  62.0,  52.0, set()),
    ("villefranche_citadel", 7.31100, 43.70155, 118.0,  68.0,  62.0, set()),
    ("bellanda_tower",       7.28100, 43.69415, 210.0,  26.0,  26.0, set()),
]

# ------------------------------------------------------------------ z14 + z12 Terrarium elevation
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

def riviera_heights(land):
    """Real z14 + z12 Terrarium elevation on the 8 m grid: preserves dramatic Mediterranean cliffs
    (up to 320 m!) and exact coastal landmarks (Le Rocher, Casino, Basse/Moyenne Corniche)
    while globally guaranteeing smooth, drivable road grades everywhere."""
    C = 32.0
    k = int(C / bc.STEP)
    xs = bc.GX0 + C * np.arange((bc.GNX - 1) // k + 1)
    zs = bc.GZ0 + C * np.arange((bc.GNZ - 1) // k + 1)
    XX, ZZ = np.meshgrid(xs, zs)
    lon = bc.LON0 + XX / bc.KX
    lat = bc.LAT0 - ZZ / bc.KZ

    m14, v14, tx14, ty14 = load_terrarium_mosaic(14, list(range(8522, 8531)), list(range(5973, 5977)))
    m12, v12, tx12, ty12 = load_terrarium_mosaic(12, [2130, 2131, 2132], [1493, 1494])
    h14, ok14 = sample_mosaic(m14, v14, tx14, ty14, 14, lon, lat)
    h12, _ = sample_mosaic(m12, v12, tx12, ty12, 12, lon, lat)
    h = np.where(ok14, h14, h12).astype(np.float64)

    # Spread coastal land heights cleanly across sea pixels so shoreline cliffs & quays stay above water
    wet = ~shapely.contains_xy(land, XX, ZZ)
    w = (~wet).astype(np.float64)
    h_land = np.clip(h, 2.5, 340.0) * w
    num1, den1 = bc.gauss(h_land, 2.0), bc.gauss(w, 2.0)
    num2, den2 = bc.gauss(h_land, 12.0), bc.gauss(w, 12.0)
    fill = np.where(den1 > 0.05, num1 / np.maximum(den1, 1e-6),
                    np.where(den2 > 1e-4, num2 / np.maximum(den2, 1e-6), 2.8))
    h = np.where(wet, fill, np.clip(h, 2.5, 340.0))
    h = bc.gauss(h, 0.9)

    # Lower-envelope ONLY slope limiter on 32 m grid (S = 0.165):
    # Keeps EVERY coastal promenade & harbour (Nice 3m, Port Hercule 3m, Villefranche 3m) at TRUE sea-level
    # elevation while preserving dramatic 35-55m Basse Corniche sea cliffs, 38m Rock of Monaco, and 260m peaks,
    # AND globally guarantees smooth <= 16.5% road grades everywhere!
    S = 0.165 * C
    lo = h.copy()
    for _ in range(70):
        for (a, b, d) in ((0, 1, 1.0), (1, 0, 1.0), (1, 1, 1.414), (1, -1, 1.414)):
            for s in (1, -1):
                lo = np.minimum(lo, np.roll(lo, (s * a, s * b), (0, 1)) + S * d)
    h = bc.gauss(np.maximum(lo, 2.5), 1.1)
    h = bc.gauss(bc.upsample(h, k), 1.4)
    h = np.maximum(h, 2.4)

    bc.log("Riviera z14 terrain: min=%.1fm max=%.1fm p95=%.1fm" % (h.min(), h.max(), np.percentile(h, 95)))
    return h.astype(np.float64)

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
        return 3.8 + 1.8 * r
    if btype in ("church", "cathedral", "chapel"):
        return 19.0 + 7.0 * r
    # Monaco (x > 4700): dense Riviera Belle Epoque & luxury residences
    if cx > 4700:
        if area > 900:
            return 26.0 + 22.0 * r
        return 17.0 + 13.0 * r
    # Nice urban core (x < -4800): 5-6 storey Belle Epoque & Nicois ochre blocks
    if cx < -4800:
        return 14.5 + 8.0 * r + (3.5 if area > 700 else 0.0)
    # Villefranche, Beaulieu, Eze, Cap Ferrat, Cap-d'Ail: Mediterranean pastel hillside villas & village houses!
    return 7.5 + 6.5 * r + (3.0 if area > 500 else 0.0)

def year_of(cx, cz, h, t):
    # Only tall modern Monaco towers get glass curtain walls; everything else stays warm historic masonry/stucco!
    if cx > 4700 and h > 46.0:
        return 1995
    if cx > 4700 and h > 34.0 and t.get("building") in ("commercial", "office", "hotel"):
        return 1972
    return 1910

def prepare_buildings():
    raw = json.load(open(os.path.join(RAW_RIVIERA, "buildings.json")))["elements"]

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
        if t.get("building") in ("roof", "bridge", "houseboat", "boat", "ruins", "wall"):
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
        if e["id"] in lm_osm or lm_union.intersects(p.representative_point()):
            if p.area > 35:
                replaced.append(p.simplify(0.6))
            continue
        h = parse_m(t.get("height"))
        if h <= 0.0:
            lv = parse_m(t.get("building:levels"))
            if lv > 0.0:
                h = lv * 3.35 + 1.4
        cx, cz = p.centroid.x, p.centroid.y
        if h < 3.5:
            h = default_height(cx, cz, p.area, t)
        h = min(h, 115.0)
        yr = year_of(cx, cz, h, t)
        out.append((p.simplify(0.45), h, yr))

    # Solid collision footprints for relation-based landmarks
    for lid, poly in lm_polys:
        if lid in ("princes_palace", "villefranche_citadel"):
            replaced.append(poly)

    os.makedirs(bc.CACHE, exist_ok=True)
    pickle.dump({"bld": out, "replaced": replaced}, open(bc.CACHE + "/bld.pkl", "wb"))
    bc.log("prepared Riviera buildings:", len(out), "replaced landmark footprints:", len(replaced))

# ------------------------------------------------------------------ 1986 French Riviera signs
RIVIERA_SIGNS = [
    "MONTE CARLO", "CAFE DE PARIS", "COTE D'AZUR", "LA CORNICHE", "PORT HERCULE", "LE CASINO",
    "GRAND HOTEL", "HOTEL ROYAL", "BAR DE LA MER", "LA TERRASSE", "VILLEFRANCHE", "PROMENADE",
    "PALM BEACH", "BLEU AZUR", "BISTRO ROSE", "CAFE DU PORT", "VILLA SOLEIL", "LE MIRAMAR",
    "BAR RIVIERA", "JAZZ AZUR", "YACHT CLUB", "CAFE MARIN", "LA PLAGE", "LE ROCHER",
    "NUIT D'OR", "BRASSERIE", "CINEMA REX", "GLACIER", "BOULANGERIE", "L'ETOILE",
    "SUNSET CLUB", "HOTEL D'AZUR",
]

# ------------------------------------------------------------------ carved cliffside tunnels, stone parapets, beaches, & Mediterranean trees
def load_beaches_and_trees():
    raw = json.load(open(os.path.join(RAW_RIVIERA, "land.json")))["elements"]
    beaches = []
    osm_trees = []
    for e in raw:
        t = e.get("tags", {})
        if e["type"] == "node" and t.get("natural") == "tree":
            osm_trees.append(bc.proj(e["lon"], e["lat"]))
        elif e["type"] == "way" and t.get("natural") == "beach" and len(e.get("geometry", [])) >= 4:
            p = Polygon([bc.proj(g["lon"], g["lat"]) for g in e["geometry"]]).buffer(0)
            if p.area > 50:
                beaches.append(p)
    return unary_union(beaches) if beaches else None, np.array(osm_trees, float).reshape(-1, 2)

def terrain_normals_and_colors(P, HF, beaches_u):
    """Compute true smooth heightfield normals and Mediterranean limestone / olive-scrub / sandy beach colors."""
    f = P.reshape(-1, 3)
    x, y, z = f[:, 0], f[:, 1], f[:, 2]
    eps = 4.0
    hx = (HF(x + eps, z) - HF(x - eps, z)) / (2.0 * eps)
    hz = (HF(x, z + eps) - HF(x, z - eps)) / (2.0 * eps)
    N = np.stack([-hx, np.ones_like(hx), -hz], 1)
    N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-6)
    ny = N[:, 1]
    # Steep slopes = bright warm Provencal white-ochre limestone; gentle slopes = lush coastal maquis green
    rock_f = np.clip((0.92 - ny) / 0.18, 0.0, 1.0)
    r = 0.88 + 0.34 * rock_f
    g = 0.94 + 0.22 * rock_f
    b = 0.80 + 0.24 * rock_f
    a = np.ones_like(r)
    if beaches_u is not None:
        in_beach = shapely.contains_xy(beaches_u, x, z)
        a = np.where(in_beach, 0.22, a)
    # Narrow pebble/sand shoreline near sea level on flat coast (Nice / Villefranche / Larvotto)
    near_shore = (y < 4.2) & (ny > 0.96)
    a = np.where(near_shore, np.minimum(a, 0.55), a)
    C = np.stack([r, g, b, a], 1).reshape(-1, 3, 4)
    return N.reshape(-1, 3, 3), C

def emit_tunnels_and_parapets(D, chains, lift, HF, S, C):
    """Bake carved limestone cliffside road tunnels (arch vault + stone portals + amber ceiling lights)
    and coastal Provencal stone parapet walls along sheer Corniche drops."""
    import city_mesh as cm
    X, h, ways = D["X"], D["h"], D["ways"]

    # 1. Carved cliffside road tunnels
    n_tun = 0
    for c in chains:
        tun_segs = [ways[wi]["tun"] for wi, _ in c["e"]]
        if not any(tun_segs):
            continue
        # Find contiguous runs of tunnel edges in this chain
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

                # Semicircular limestone arch profile (10 segments around crown)
                arch_n = 10
                ang = np.linspace(0.0, math.pi, arch_n + 1)
                # Arch starts at wall height 2.8m, rises to 2.8 + 4.2 = 7.0m clearance!
                wall_h = 2.8
                arch_h = 4.2
                # Inner shell + outer rock/stone hood
                in_pts = np.zeros((len(ts), arch_n + 3, 3))
                out_pts = np.zeros((len(ts), arch_n + 3, 3))
                for k, (p, r, y) in enumerate(zip(P, R, ys)):
                    # Bottom-right -> spring-right -> arch -> spring-left -> bottom-left
                    u_in = np.concatenate([[hw], hw * np.cos(ang), [-hw]])
                    v_in = np.concatenate([[-0.4], wall_h + arch_h * np.sin(ang), [-0.4]])
                    u_out = np.concatenate([[hw + 1.3], (hw + 1.3) * np.cos(ang), [-(hw + 1.3)]])
                    v_out = np.concatenate([[-0.4], wall_h + (arch_h + 1.4) * np.sin(ang), [-0.4]])
                    in_pts[k, :, 0] = p[0] + r[0] * u_in
                    in_pts[k, :, 1] = y + v_in
                    in_pts[k, :, 2] = p[1] + r[1] * u_in
                    out_pts[k, :, 0] = p[0] + r[0] * u_out
                    out_pts[k, :, 1] = y + v_out
                    out_pts[k, :, 2] = p[1] + r[1] * u_out

                # Emit vault quads (inner faces pointing inward toward roadway, outer faces pointing out)
                iq, inrm, oq, onrm = [], [], [], []
                for k in range(len(ts) - 1):
                    for m in range(arch_n + 2):
                        # Inner quad
                        a0, b0, b1, a1 = in_pts[k, m], in_pts[k + 1, m], in_pts[k + 1, m + 1], in_pts[k, m + 1]
                        q = np.array([a0, b0, b1, a1])
                        ctr = np.array([P[k, 0], ys[k] + 2.0, P[k, 1]])
                        mid = q.mean(0)
                        nv = ctr - mid
                        nv /= max(np.linalg.norm(nv), 1e-6)
                        iq.append(q); inrm.append(nv)
                        # Outer quad (stone/rock hood)
                        oa0, ob0, ob1, oa1 = out_pts[k, m], out_pts[k + 1, m], out_pts[k + 1, m + 1], out_pts[k, m + 1]
                        oq.append(np.array([oa0, ob0, ob1, oa1])); onrm.append(-nv)
                iq = np.array(iq); inrm = np.array(inrm)
                oq = np.array(oq); onrm = np.array(onrm)
                S.add("stone", cm.quads(iq), np.concatenate([inrm, inrm]))
                S.add("stone", cm.quads(oq), np.concatenate([onrm, onrm]))

                # Thick rusticated stone portal faces at both tunnel mouths!
                for end_i, sgn in ((0, -1.0), (-1, 1.0)):
                    nv = np.array([T[end_i, 0] * sgn, 0.0, T[end_i, 1] * sgn])
                    pq = []
                    for m in range(arch_n + 2):
                        pq.append([in_pts[end_i, m], out_pts[end_i, m], out_pts[end_i, m + 1], in_pts[end_i, m + 1]])
                    pq = np.array(pq)
                    S.add("stone", cm.quads(pq), np.broadcast_to(nv, (len(pq) * 2, 3)))

                # Warm amber sodium tunnel ceiling lights every ~18 m along the crown!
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
                    lq = np.array(lq)
                    S.add("flood", cm.quads(lq), np.broadcast_to([0.0, -1.0, 0.0], (len(lq) * 2, 3)))
            i = j

    # 2. Classic Provencal limestone cliffside parapet walls along Corniche drops!
    parapet_names = ("Corniche", "Poincaré", "3 Septembre", "Corne d'Or", "Mont Boron", "Liberté", "Rauba")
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
            # Test terrain drop 10 m outboard of the road edge
            probe = P + R * side * (hw[:, None] + 10.0)
            drop = ys - HF(probe[:, 0], probe[:, 1])
            steep = (drop > 0.72) & (hs < 0.25)
            for k in range(len(ts) - 1):
                if not (steep[k] and steep[k + 1]):
                    continue
                # Also skip tunnel segments
                ei = min(int(np.searchsorted(c["t"], (ts[k] + ts[k + 1]) * 0.5)) - 1, len(c["e"]) - 1)
                if ways[c["e"][max(ei, 0)][0]]["tun"]:
                    continue
                nv = R[k] * side
                a0 = P[k] + nv * (hw[k] + 0.15)
                b0 = P[k + 1] + nv * (hw[k + 1] + 0.15)
                a1 = a0 + nv * 0.45
                b1 = b0 + nv * 0.45
                ya, yb = ys[k], ys[k + 1]
                # Low classic Cote d'Azur stone cliffside parapet (0.68 m tall so you see right over it to the sea!)
                n3 = np.array([nv[0], 0.0, nv[1]])
                up = np.array([0.0, 1.0, 0.0])
                v = lambda q, y: np.array([q[0], y, q[1]])
                pq_vis.append([v(a0, ya - 0.15), v(b0, yb - 0.15), v(b0, yb + 0.68), v(a0, ya + 0.68)]); pn_vis.append(-n3)
                pq_vis.append([v(a0, ya + 0.68), v(b0, yb + 0.68), v(b1, yb + 0.68), v(a1, ya + 0.68)]); pn_vis.append(up)
                pq_vis.append([v(a1, ya - 1.8), v(b1, yb - 1.8), v(b1, yb + 0.68), v(a1, ya + 0.68)]); pn_vis.append(n3)
                pq_col.append([v(a0, ya - 0.3), v(b0, yb - 0.3), v(b0, yb + 1.25), v(a0, ya + 1.25)]); pn_col.append(-n3)

    if pq_vis:
        pq_vis = np.array(pq_vis); pn_vis = np.array(pn_vis)
        S.add("stone", cm.quads(pq_vis), np.concatenate([pn_vis, pn_vis]))
        pq_col = np.array(pq_col); pn_col = np.array(pn_col)
        tri = cm.quads(pq_col)
        C.add("wall", tri, np.concatenate([pn_col, pn_col]), key=cm.ckey(tri))
    bc.log("Riviera tunnels baked:", n_tun, "parapet segments:", len(pq_col))

# ------------------------------------------------------------------ monkey-patches for Riviera look
def patch_riviera():
    import city_mesh as cm, city_props as cp

    # 1. Warm Provencal terracotta / ochre / blush pastel stucco & limestone palette!
    cm.TINTS = np.array([
        [0.86, 0.78, 0.64],  # Belle Epoque cream limestone
        [0.82, 0.56, 0.38],  # Warm Provencal ochre
        [0.84, 0.62, 0.54],  # Cote d'Azur blush rose stucco
        [0.76, 0.42, 0.30],  # Sun-baked terracotta
        [0.86, 0.76, 0.48],  # Pale mimosa yellow Nicois stucco
        [0.78, 0.68, 0.56],  # Warm villa sandstone
        [0.84, 0.52, 0.40],  # Apricot plaster
    ])
    cm.GLASS = np.array([
        [0.34, 0.44, 0.54],
        [0.26, 0.36, 0.46],
        [0.40, 0.48, 0.54],
        [0.46, 0.48, 0.50],
        [0.22, 0.32, 0.40],
    ])

    # 2. French Riviera signs, disable NYC rooftop water tanks & generic dense park-oak wall (we plant curated Riviera palms/cypress/olives!)
    cp.SIGN_WORDS[:] = RIVIERA_SIGNS
    psrc = inspect.getsource(cp.place)
    psrc = psrc.replace('pr.add("tank",', 'False and pr.add("tank",')
    psrc = psrc.replace('for g in D["green_polys"]:', 'for g in []:')
    pg = dict(vars(cp))
    exec(psrc, pg)
    orig_place = pg["place"]

    beaches_u, osm_trees = load_beaches_and_trees()

    # 3. Wrap city_props.place to add curated Riviera palms, cypresses, tunnels, and cliffside stone parapets!
    def riviera_place(D, chains, J, R, own, polys, lift, HF, S, B, zones, core_tiles):
        pr, cnt = orig_place(D, chains, J, R, own, polys, lift, HF, S, B, zones, core_tiles)
        emit_tunnels_and_parapets(D, chains, lift, HF, S, D["_C"])

        road_t = STRtree(polys)
        bld_t = STRtree([b[0] for b in B])
        land_u = D["land_u"]
        coast_line = land_u.boundary
        rng = np.random.default_rng(42)

        # Keep scenic sightlines crystal clear: Place du Casino plaza, Port Hercule waterfront, Nice beach
        casino_clear = Point(*bc.proj(7.42785, 43.73955)).buffer(72.0)
        harbor_clear = Point(*bc.proj(7.42220, 43.73510)).buffer(145.0)
        palace_clear = Point(*bc.proj(7.42025, 43.73115)).buffer(65.0)
        citadel_clear = Point(*bc.proj(7.31100, 43.70155)).buffer(75.0)
        clear_zones = unary_union([casino_clear, harbor_clear, palace_clear, citadel_clear])

        # Filter street trees already added by orig_place: remove oaks blocking Port Hercule / Casino / seafront!
        for tkey, kinds in list(pr.d.items()):
            if "tree" not in kinds:
                continue
            kept_trees = []
            for row in kinds["tree"]:
                wx = tkey[0] * cm.TILE + row[3]
                wy = row[7]
                wz = tkey[1] * cm.TILE + row[11]
                if shapely.contains_xy(clear_zones, wx, wz):
                    continue
                if wy < 14.0:
                    kinds["palm"].append(row)
                else:
                    kept_trees.append(row)
            kinds["tree"] = kept_trees

        def free_spot(pts, r_road=3.4, r_bld=2.8, keep_clear=True):
            if len(pts) == 0:
                return np.zeros(0, bool)
            ok = shapely.contains_xy(land_u, pts[:, 0], pts[:, 1])
            bad = ~ok
            shp = shapely.points(pts)
            bad[road_t.query(shp, predicate="dwithin", distance=r_road)[0]] = True
            bad[bld_t.query(shp, predicate="dwithin", distance=r_bld)[0]] = True
            if keep_clear:
                bad |= shapely.contains_xy(clear_zones, pts[:, 0], pts[:, 1])
            return ~bad

        # Thin OSM trees on 14 m grid: tall slim palms near seafronts, slender cypress & olive on hills!
        if len(osm_trees) > 0:
            cell = np.floor(osm_trees / 14.0).astype(int)
            _, keep_idx = np.unique(cell[:, 0] * 100000 + cell[:, 1], return_index=True)
            pts = osm_trees[keep_idx]
            ok = free_spot(pts, 3.5, 2.8, True)
            pts = pts[ok]
            ys = HF(pts[:, 0], pts[:, 1])
            n_palm = n_cyp = n_oak = 0
            for (x, z), y in zip(pts, ys):
                u = float(cm.hash01(x, z, 3))
                sc = 0.72 + 0.42 * float(cm.hash01(x, z, 4))
                yaw = float(cm.hash01(x, z, 5)) * 6.283
                # Waterfronts & Monaco/Nice promenades -> iconic slim Riviera palms!
                near_sea_prom = (y < 18.0) or (x > 5400 and z < -1200) or (x < -4800 and z > 2400)
                if near_sea_prom:
                    if u < 0.78:
                        pr.add("palm", (x, float(y) + cm.CURB, z), yaw, sc, sc, sc, extra=(u, yaw / 6.283, 0, 0))
                        n_palm += 1
                elif u < 0.52:
                    pr.add("cypress", (x, float(y) + cm.CURB, z), yaw, sc, sc * (0.95 + 0.35 * u), sc, extra=(u, yaw / 6.283, 0, 0))
                    n_cyp += 1
                else:
                    pr.add("tree", (x, float(y) + cm.CURB, z), yaw, sc * 0.85, sc * 0.85, sc * 0.85, extra=(u, yaw / 6.283, 0, 0))
                    n_oak += 1
            bc.log("OSM Riviera flora: palms=%d cypress=%d olive/oak=%d" % (n_palm, n_cyp, n_oak))

        # Iconic spaced Riviera palm avenues along Nice Promenade des Anglais, Port Hercule & Place du Casino perimeter!
        palm_spots = []
        # Nice Promenade des Anglais / Quai des Etats-Unis (coastal palm row every 22 m!)
        for t in np.linspace(0.0, 1.0, 52):
            lo = 7.2660 + t * (7.2800 - 7.2660)
            la = 43.69465 + t * (43.69445 - 43.69465)
            palm_spots.append(bc.proj(lo, la))
        # Place du Casino outer palm ring (framing the fountain & Casino facade without blocking it!)
        cx_c, cz_c = bc.proj(7.42775, 43.73940)
        for i in range(10):
            a = i * math.tau / 10.0
            palm_spots.append((cx_c + math.cos(a) * 34.0, cz_c + math.sin(a) * 30.0))
        # Port Hercule Quai Albert 1er palm promenade (spaced cleanly every 24 m so yachts shine right between trunks!)
        for t in np.linspace(0.0, 1.0, 14):
            palm_spots.append(bc.proj(7.42165, 43.7338 + t * 0.0029))
        palm_spots = np.array(palm_spots, float)
        ok_p = free_spot(palm_spots, 2.2, 2.2, keep_clear=False)
        for (x, z), y in zip(palm_spots[ok_p], HF(palm_spots[ok_p, 0], palm_spots[ok_p, 1])):
            u = float(cm.hash01(x, z, 9))
            pr.add("palm", (x, float(y) + cm.CURB, z), u * 6.283, 0.95, 1.05, 0.95, extra=(u, u, 0, 0))

        # Sparse Mediterranean cypress & olive groves on INLAND hillsides (> 55 m from sea edge, so sea cliffs stay dramatic & open!)
        extra_pts = []
        for g in D["green_polys"]:
            if g.area < 600:
                continue
            x0, z0, x1, z1 = g.bounds
            s = 24.0
            gx, gz = np.meshgrid(np.arange(x0, x1 + s, s), np.arange(z0, z1 + s, s))
            q = np.stack([gx.ravel(), gz.ravel()], 1)
            q += rng.uniform(-s * 0.4, s * 0.4, q.shape)
            m = shapely.contains_xy(g, q[:, 0], q[:, 1]) & (cm.hash01(np.floor(q[:, 0] / 40), np.floor(q[:, 1] / 40)) > 0.42)
            if m.any():
                extra_pts.append(q[m])
        if extra_pts:
            ep = np.concatenate(extra_pts)
            ep = ep[free_spot(ep, 6.0, 4.5, True)]
            # Keep coastal sea cliffs & seaward cliffside drops open and rocky!
            eys = HF(ep[:, 0], ep[:, 1])
            inland = np.array([Point(x, z).distance(coast_line) > 55.0 for x, z in ep]) & (eys > 22.0)
            ep, eys = ep[inland], eys[inland]
            for (x, z), y in zip(ep, eys):
                u = float(cm.hash01(x, z, 7))
                sc = 0.78 + 0.48 * float(cm.hash01(x, z, 8))
                yaw = u * 6.283
                if u < 0.55:
                    pr.add("cypress", (x, float(y) + cm.CURB, z), yaw, sc, sc * 1.15, sc, extra=(u, u, 0, 0))
                else:
                    pr.add("tree", (x, float(y) + cm.CURB, z), yaw, sc * 0.8, sc * 0.8, sc * 0.8, extra=(u, u, 0, 0))
        return pr, cnt

    cp.place = riviera_place

    # 4. Patch city_mesh.emit_ground to pass true heightfield normals + Provencal limestone / beach colors for terrain,
    #    and expose C on D so riviera_place can add cliff parapet collision!
    orig_emit_ground = cm.emit_ground
    def riviera_emit_ground(D, R, own, polys, HF, S, C, B, tiles):
        D["_C"] = C
        before = len(S.d["terrain"])
        res = orig_emit_ground(D, R, own, polys, HF, S, C, B, tiles)
        # Re-normal & re-color the terrain entries emitted by emit_ground so cliffs look like sculpted limestone!
        new_entries = []
        for entry in S.d["terrain"][before:]:
            K, P, N, UV, UV2, COL = entry
            # Distinguish draped terrain vs sea-cliff skirt (sea-cliff skirt already has angled non-up normals)
            if np.abs(N[:, 0, 1]).mean() > 0.99:
                N2, C2 = terrain_normals_and_colors(P, HF, beaches_u)
                new_entries.append((K, P, N2, UV, UV2, C2))
            else:
                # Sea cliff faces plunging into Mediterranean: warm sunlit limestone cream-ochre!
                C2 = np.broadcast_to([1.22, 1.12, 0.98, 1.0], (len(P), 3, 4)).copy()
                new_entries.append((K, P, N, UV, UV2, C2))
        S.d["terrain"][before:] = new_entries
        return res

    cm.emit_ground = riviera_emit_ground

    # 5. Also ensure custom plant kinds ("palm", "cypress") get packed into ground tile blobs (`g`) so RealCity streams them far!
    #    And give the `far` terrain mesh true heightfield normals + limestone tint!
    rsrc = inspect.getsource(cm.run)
    old_mm = 'for kind, rows in PT.get(t, {}).items(): (g if kind in ("lamp", "screen", "tree") else d)["mm_" + kind] = np.array(rows, "<f4")'
    new_mm = 'for kind, rows in PT.get(t, {}).items(): (g if kind in ("lamp", "screen", "tree", "palm", "cypress") else d)["mm_" + kind] = np.array(rows, "<f4")'
    assert old_mm in rsrc, "city_mesh.run mm_ line changed!"
    old_far = 'FS.add("terrain", F0, [0, 1., 0], key=[0, 0])'
    new_far = '_fn, _fc = _far_nc(F0, HF); FS.add("terrain", F0, _fn, C=_fc, key=[0, 0])'
    assert old_far in rsrc, "city_mesh.run far line changed!"
    rg = dict(vars(cm))
    rg["_far_nc"] = lambda F0, HF: terrain_normals_and_colors(F0, HF, beaches_u)
    exec(rsrc.replace(old_mm, new_mm).replace(old_far, new_far), rg)
    cm.run = rg["run"]

    os.environ["SIGNS"] = "1"

def stage_net():
    bc.build_heights = riviera_heights
    prepare_buildings()
    bc.stage_net()

def stage_heights():
    bc.stage_heights()

def stage_geo():
    patch_riviera()
    bc.stage_geo()

if __name__ == "__main__":
    os.makedirs(bc.CACHE, exist_ok=True)
    os.makedirs(bc.OUT, exist_ok=True)
    for s in sys.argv[1:] or ["net", "heights", "geo"]:
        globals()["stage_" + s]()
        bc.log("done", s)
