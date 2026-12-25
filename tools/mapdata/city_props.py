"""Street furniture, trees, signs and paint for build_city.py. Everything is baked as MultiMesh buffers or triangles."""
import math, os
from collections import defaultdict
import numpy as np
import shapely
from shapely import STRtree
from shapely.geometry import Point
from city_mesh import TILE, CURB, SOLID, at, hash01, quads, style_of

def xform(p, yaw, sx=1.0, sy=1.0, sz=1.0, extra=()):
    """MultiMesh rows; yaw turns local -Z towards (sin, -cos)."""
    c, s = math.cos(yaw), math.sin(yaw)       # local x -> (c, s), local z -> (-s, c) in x, z
    return [c * sx, 0, -s * sz, p[0], 0, sy, 0, p[1], s * sx, 0, c * sz, p[2], *extra]

def yaw_of(d): return math.atan2(d[0], -d[1])

class Props:
    def __init__(s): s.d = defaultdict(lambda: defaultdict(list))
    def add(s, kind, p, *a, **k):
        t = (math.floor(p[0] / TILE), math.floor(p[2] / TILE)); r = xform((p[0] - t[0] * TILE, p[1], p[2] - t[1] * TILE), *a, **k); s.d[t][kind].append(r)

SIGN_WORDS = ["NOODLE 88", "HOTEL ORBIT", "LUCKY FERN", "NIGHT OWL", "RAMEN KITE", "CAFE LUMEN", "PAWN & CO", "ELECTRIC EEL", "ROSE DINER", "JAZZ CELLAR", "OPEN LATE", "SLICE CITY",
              "NEON KOI", "MOTH CLUB", "TWIN DRAGON", "RECORDS", "BAR VIOLET", "DRUGS & SODA", "THE LANTERN", "MIDNIGHT DELI", "ARCADE 9", "SYNTH LAB", "PHO MOON", "TATTOO", "KARAOKE", "SAINT ECHO",
              "LIQUOR", "GHOST NOTE", "OYSTER BAR", "VELVET ROOM", "PIXEL & SON", "TAXI SUPPER"]

def sign_atlas(path):
    """2048 square RGBA: left half 2 x 16 wide signs, right half 8 x 4 tall ones. RGB = tube colour, A = tube mask with halo."""
    from PIL import Image, ImageDraw, ImageFont, ImageFilter
    hues = [(255, 40, 110), (30, 220, 255), (255, 170, 30), (170, 80, 255), (60, 255, 150), (255, 80, 50), (255, 235, 200), (70, 120, 255)]
    im = Image.new("RGBA", (2048, 2048)); 
    def cell(w, h, draw, col, k):
        m = Image.new("L", (w, h)); d = ImageDraw.Draw(m); draw(d, w, h)
        halo = m.filter(ImageFilter.GaussianBlur(9)).point(lambda v: min(255, int(v * .55))); edge = m.filter(ImageFilter.GaussianBlur(1))
        a = np.maximum(np.asarray(halo), np.asarray(edge)); rgb = np.zeros((h, w, 3), np.uint8); core = np.asarray(edge)[..., None] / 255.0
        rgb[:] = np.clip(np.array(col) * (1 - core * .25) + 255 * core * .25, 0, 255); return Image.fromarray(np.dstack([rgb, a]).astype(np.uint8), "RGBA")
    def fit(d, text, w, h):
        s = h
        while s > 8:
            f = ImageFont.load_default(s); b = d.textbbox((0, 0), text, font=f)
            if b[2] - b[0] < w and b[3] - b[1] < h: return f, b
            s -= 4
        return f, b
    for i, word in enumerate(SIGN_WORDS):
        col = hues[i % 8]
        def wide(d, w, h, word=word, i=i):
            if i % 3 != 1: d.rounded_rectangle((12, 10, w - 13, h - 11), 18, outline=255, width=5)
            f, b = fit(d, word, w - 70, h - 52); d.text(((w - b[2] - b[0]) / 2, (h - b[3] - b[1]) / 2), word, font=f, fill=255)
        def tall(d, w, h, word=word, i=i):
            if i % 3 != 2: d.rounded_rectangle((8, 8, w - 9, h - 9), 16, outline=255, width=4)
            L = [c for c in word if c != " "][:9]; s = min(76, int((h - 50) / len(L) * .95)); f = ImageFont.load_default(s); step = (h - 44) / len(L)
            for k, ch in enumerate(L): b = d.textbbox((0, 0), ch, font=f); d.text(((w - b[2] - b[0]) / 2, 22 + step * (k + .5) - (b[3] + b[1]) / 2), ch, font=f, fill=255)
        im.paste(cell(512, 128, wide, col, i), ((i % 2) * 512, (i // 2) * 128)); im.paste(cell(128, 512, tall, col, i), (1024 + (i % 8) * 128, (i // 8) * 512))
    im.save(path, "PNG")

def place(D, chains, J, R, own, polys, lift, HF, S, B, zones, core_tiles):
    X, h, ways = D["X"], D["h"], D["ways"]; pr = Props(); road = STRtree(polys); href = R["href"][own]; rng = np.random.default_rng(7)
    btree = STRtree([b[0] for b in B])
    def on_road(p, hh, pad=.35):
        return any(abs(href[i] - hh) < 2.5 for i in road.query(Point(*p).buffer(pad, quad_segs=2), predicate="intersects"))
    def y_at(p, ref): return float(HF(*p)) + float(lift(np.array([p]), np.array([ref]))[0])
    # Street lights.
    for ci, c in enumerate(chains):
        hwy = c["cls"] in (0, 5); step = 38.0 if hwy else 34.0
        for k, t in enumerate(np.arange(c["trim"][0] + 5, c["L"] - c["trim"][1] - 4, step)):
            p, hw = at(c, X, t, c["hw"]); hh = float(np.interp(t, c["t"], h[c["s"]])); d = at(c, X, t + 1) - at(c, X, t - 1); d /= max(np.hypot(*d), 1e-6); r = np.array([-d[1], d[0]])
            wide = hw > 7.5 and not hwy                # wide avenues are lit from both curbs
            for side in ((1, -1) if (k + ci) % 2 else (-1, 1)):
                q = p + r * side * (hw + (.14 if hh > .4 else .75))
                if not on_road(q, hh, .2):
                    y = y_at(p, hh) if hh > .05 else float(HF(*q)) + CURB
                    pr.add("lamp", (q[0], y, q[1]), yaw_of(-r * side), extra=(0.0 if c["cls"] < 3 or hwy else 1.0, float(hash01(q[0], q[1])), 0, 0))
                    if not wide: break
            # Street trees on quiet streets.
            if not hwy and hh == 0 and c["cls"] >= 3 and c["core"]:
                for dt in (8.0, 20.0):
                    for side in (1, -1):
                        q = at(c, X, min(t + dt, c["L"] - c["trim"][1])) + r * side * (hw + 1.0)
                        if hash01(q[0], q[1]) < .34 and not on_road(q, 0, .4) and not len(btree.query(Point(*q).buffer(.8), predicate="intersects")): pr.add("tree", (q[0], float(HF(*q)) + CURB, q[1]), float(rng.uniform(0, 6.28)), *(3 * [float(rng.uniform(.55, .8))]), extra=(float(rng.uniform()), float(rng.uniform()), 0, 0))
    # Signals, crosswalks and stop lines.
    paint = []
    def rect(c0, d, r, hl, hw): return [c0 - d * hl - r * hw, c0 - d * hl + r * hw, c0 + d * hl + r * hw, c0 + d * hl - r * hw]
    for n, A in J.items():
        street = [a for a in A if chains[a["c"]]["cls"] not in (0, 5)]
        if len(street) < 3: continue
        big = any(chains[a["c"]]["cls"] <= 3 for a in street)
        for a in street:
            c = chains[a["c"]]; t = a["t"]
            if t < 4.5: continue
            v = -a["d"]; r = np.array([-v[1], v[0]]); incoming = not c["one"] or a["e"] == 1; hw = a["hw"]
            L = c["L"]; cp = at(c, X, t - 2.1 if a["e"] == 0 else L - t + 2.1); ref = float(h[n])
            if hw > 3.6 and (c["core"] or big):
                m = int((2 * hw - 1.0) / 1.15)
                for k in range(m): paint.append((rect(cp + r * (k - (m - 1) / 2) * 1.15, v, r, 1.35, .29), ref))
                if incoming:
                    s = at(c, X, t + .6 if a["e"] == 0 else L - t - .6); w = hw - .5 if c["one"] else hw / 2 - .25; paint.append((rect(s + r * (0 if c["one"] else hw / 2), v, r, .22, w), ref))
            if incoming and big and (c["core"] or c["cls"] <= 3):
                for q in (X[n] + v * (max(b["t"] for b in A) * .9) + r * (hw + .8), X[n] + v * (max(b["t"] for b in A) * .7) + r * (hw + 2.0), X[n] - v * (t + .5) + r * (hw + .8)):
                    if not on_road(q, ref, .3):
                        ang = math.atan2(v[1], v[0]) + .5; pr.add("signal", (q[0], y_at(q, ref) + (CURB if ref < .05 else 0), q[1]), yaw_of(v), extra=(float(int(ang / (math.pi / 2)) % 2), float(hash01(*X[n])), min(hw, 7.0), 0)); break
    if paint:
        P = np.array([p for p, _ in paint]); ref = np.repeat([r for _, r in paint], 4); f = P.reshape(-1, 2); y = HF(f[:, 0], f[:, 1]) + lift(f, ref) + .018
        S.add("paint", quads(np.stack([f[:, 0], y, f[:, 1]], 1).reshape(-1, 4, 3)), [0, 1., 0])
    # Park trees on a jittered grid.
    for g in D["green_polys"]:
        if g.area < 200: continue
        x0, z0, x1, z1 = g.bounds; s = 10.5; gx, gz = np.meshgrid(np.arange(x0, x1 + s, s), np.arange(z0, z1 + s, s)); q = np.stack([gx.ravel(), gz.ravel()], 1); q += rng.uniform(-s * .45, s * .45, q.shape)
        q = q[(shapely.contains_xy(g, q[:, 0], q[:, 1])) & (hash01(np.floor(q[:, 0] / 45), np.floor(q[:, 1] / 45)) > .22)]
        if len(q) == 0: continue
        bad = np.zeros(len(q), bool)
        for T, r in ((road, 3.2), (btree, 3.5)): bad[T.query(shapely.points(q), predicate="dwithin", distance=r)[0]] = True
        for p, y in zip(q[~bad], HF(q[~bad][:, 0], q[~bad][:, 1])): u = rng.uniform(size=3); k = .8 + .6 * u[0]; pr.add("tree", (p[0], float(y) + CURB, p[1]), float(u[1] * 6.28), k, k * (.9 + .3 * u[2]), k, extra=(float(u[2]), float(u[1]), 0, 0))
    # Rooftop water tanks.
    for p, hh, yr, under in B:
        if 17 < hh < 80 and p.area > 180 and under == 0:
            c = p.representative_point(); r = float(hash01(c.x, c.y, 5))
            if r < .3 and style_of(yr, hh, float(hash01(p.centroid.x, p.centroid.y))) < .35 and hh <= 62: gy = float(HF(*np.array(p.exterior.coords)[:-1].T).min()); k = .8 + r; pr.add("tank", (c.x, gy + hh, c.y), r * 20, k, k, k)
    # Signs and screens on walls that face a street.
    zc = [(np.array(z[0]), z[1], z[2], z[3]) for z in zones]
    E = []; tiles = core_tiles
    for p, hh, yr, under in B:
        if under or hh < 6: continue
        e = np.array(shapely.geometry.polygon.orient(p, 1).exterior.coords); d = np.diff(e, axis=0); l = np.hypot(d[:, 0], d[:, 1])
        gy = float(HF(e[:-1, 0], e[:-1, 1]).min())
        for k in np.nonzero(l > 4.5)[0]: E.append((*e[k], *(d[k] / l[k]), l[k], hh, gy))
    E = np.array(E); nn = np.stack([E[:, 3], -E[:, 2]], 1); m = E[:, :2] + E[:, 2:4] * E[:, 4:5] / 2
    flat = STRtree(polys[R["max_h"][own] < .02]); q = m + nn * 6.0; face = np.zeros(len(E), bool); face[flat.query(shapely.points(q), predicate="dwithin", distance=5.0)[0]] = True
    clear = np.ones(len(E), bool); clear[btree.query(shapely.points(m + nn * 3.0), predicate="intersects")[0]] = False; k = face & clear; E, nn, m = E[k], nn[k], m[k]
    sign = []; n = dict(sign=0, screen=0, tube=0)
    for (x, z, dx, dz, l, hh, gy), nv, mid in zip(E, nn, m):
        dens, scr = .16, .0025
        for c, r, a, b in zc:
            f = max(0, 1 - np.hypot(*(mid - c)) / r); dens = max(dens, a * min(1, f * 2)); scr = max(scr, b * min(1, f * 2))
        u = [float(hash01(mid[0], mid[1], i)) for i in range(8)]; d = np.array([dx, dz])
        if on_road(mid + nv * .9, 0, .2): continue
        if u[0] < scr and l > 7 and hh > 14:
            for lvl in range(1 + int(scr > .3 and hh > 45 and u[6] < .6)):
                w = min(l * .86, 9 + 13 * u[1]); hs = min(w * (.6 + .9 * u[2]), hh * .5, 24.0); y = 7.5 + 4 * u[3] + lvl * (hs + 3)
                if y + hs < hh + 4: o = mid + nv * .35; pr.add("screen", (o[0], gy + y + hs / 2, o[1]), yaw_of(-nv), w, hs, 1.0); n["screen"] += 1
        if u[4] < dens:
            i = int(u[5] * 32) % 32; n["sign"] += 1; y0 = gy + 4.3 + 1.5 * u[7]
            if u[1] < .5:                      # flat over the shopfront
                w = min(l * .75, 3.5 + 4.5 * u[2]); hg = w / 4; o = mid + nv * .22; a, b = o - d * w / 2, o + d * w / 2; uv = (i % 2 * .25, i // 2 / 16, .25, 1 / 16)
                sign.append((a, b, y0, y0 + hg, nv, uv))
            else:                              # blade sticking out over the sidewalk, readable from both sides
                hg = min(4.0 + 5.5 * u[2], hh - 5.5); w = hg / 4; t = .15 + .7 * u[3]; o = np.array([x, z]) + d * l * t; a, b = o + nv * .25, o + nv * (.25 + w); uv = (.5 + i % 8 / 16, i // 8 / 4, 1 / 16, .25)
                if hg > 2.5: sign.append((a, b, y0, y0 + hg, d, uv)); sign.append((b, a, y0, y0 + hg, -d, uv))
        elif u[4] < dens * 1.7 and l > 6:      # a plain tube along the wall
            y0 = gy + 3.7 + u[6] * .8; hl = min(l * .46, 4.5); a, b = mid - d * hl + nv * .12, mid + d * hl + nv * .12; q = np.array([[[a[0], y0, a[1]], [b[0], y0, b[1]], [b[0], y0 + .11, b[1]], [a[0], y0 + .11, a[1]]]]); S.add("neon_" + "abcd"[int(u[7] * 4)], quads(q), [nv[0], 0, nv[1]]); n["tube"] += 1
    if sign:
        P, N, U = [], [], []
        for a, b, y0, y1, nv, uv in sign:
            # Left edge of the text is on the viewer's left: the viewer looks along -nv.
            rt = np.array([nv[1], -nv[0]])
            if (b - a) @ rt < 0: a, b = b, a
            P.append([[a[0], y0, a[1]], [b[0], y0, b[1]], [b[0], y1, b[1]], [a[0], y1, a[1]]]); N.append([nv[0], 0, nv[1]]); e = .002; U.append([[uv[0] + e, uv[1] + uv[3] - e], [uv[0] + uv[2] - e, uv[1] + uv[3] - e], [uv[0] + uv[2] - e, uv[1] + e], [uv[0] + e, uv[1] + e]])
        P, N, U = map(np.array, (P, N, U)); S.add("signs", quads(P), np.concatenate([N, N]), np.concatenate([U[:, [0, 1, 2]], U[:, [0, 2, 3]]]))
    return pr, n
