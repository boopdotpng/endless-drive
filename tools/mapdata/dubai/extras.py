"""Everything that makes it Dubai, baked during the "geo" stage of build.py: metro viaduct and stations, sign gantries, median masts, palms,
mosques, building sites, tower crowns. Moving and glowing things go to data/dubai/extras.json for src/worlds/dubai/."""
import json, math, os, pickle
import numpy as np, shapely
from shapely import STRtree
from shapely.geometry import LineString, Point, Polygon, box
import city_bridges, city_props
from city_mesh import boxes, ckey, hash01, quads
import common
from common import CACHE, OUT, GROUND, proj, unary_union

class Kit(city_bridges.Kit):
    def tri(s, mat, P, N): super().tri(mat, P, np.broadcast_to(N, (len(P), 3)))
KIT = Kit()                      # always-loaded meshes, one per kilometre and material
C = [None]                                    # the collision soup, caught by build.py
EX = {}
_order = lambda w: "(north)" in w["en"].lower()

def carriageway(D, north):
    """The highway's centreline in travel direction."""
    W = [w for w in D["ways"] if w.get("szr") and _order(w) == north]; X = D["X"]; by = {}
    for w in W: by.setdefault(w["s"][0], []).append(w)
    ends = {w["s"][-1] for w in W}; best = []
    for w in W:
        if w["s"][0] in ends: continue
        run, used = list(w["s"]), {id(w)}; hw = [w["hw"]] * len(run)
        while True:
            nx = [q for q in by.get(run[-1], []) if id(q) not in used]
            if not nx: break
            q = max(nx, key=lambda q: q["fw"]); used.add(id(q)); run += q["s"][1:]; hw += [q["hw"]] * (len(q["s"]) - 1)
        if len(run) > len(best): best, wide = run, hw
    P = X[best]; s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(P, axis=0).T))]); t = np.arange(0, s[-1], 10.0)
    return np.stack([np.interp(t, s, P[:, 0]), np.interp(t, s, P[:, 1])], 1), np.interp(t, s, D["h"][best]), np.interp(t, s, wide)

def smooth(a, n):
    k = np.exp(-.5 * (np.arange(-3 * n, 3 * n + 1) / n) ** 2); k /= k.sum(); a = np.asarray(a, float); one = a.ndim == 1; a = a[:, None] if one else a
    e = np.concatenate([a[:1] - (a[3 * n:0:-1] - a[:1]), a, a[-1:] - (a[-2:-3 * n - 2:-1] - a[-1:])]); r = np.stack([np.convolve(e[:, i], k, "valid") for i in range(a.shape[1])], 1); return r[:, 0] if one else r
def frame(P):
    d = np.gradient(P, axis=0); d /= np.maximum(np.hypot(*d.T), 1e-6)[:, None]; return d, np.stack([-d[:, 1], d[:, 0]], 1)     # along, to the right

def solid(mat, L, wall=False):
    if not L: return
    P, N = boxes(L); KIT.tri(mat, P, N)
    if wall: C[0].add("wall", P, N, key=ckey(P))

def sweep(mat, P, y, R, ring):
    """Extrudes a section [(across, up)], clockwise seen along the path, open ended."""
    v = [np.stack([P[:, 0] + R[:, 0] * a, y + b, P[:, 1] + R[:, 1] * a], 1) for a, b in ring]
    for (a0, b0), (a1, b1), p, q in zip(ring, ring[1:] + ring[:1], v, v[1:] + v[:1]):
        l = math.hypot(a1 - a0, b1 - b0); na, nb = -(b1 - b0) / l, (a1 - a0) / l; n = np.stack([R[:-1, 0] * na, np.full(len(P) - 1, nb), R[:-1, 1] * na], 1); g = np.stack([p[:-1], p[1:], q[1:], q[:-1]], 1); KIT.tri(mat, quads(g), np.concatenate([n, n]))

STATIONS = [(55.2853, 25.2247), (55.2797, 25.2173), (55.2756, 25.2111), (55.2692, 25.2013), (55.2611, 25.1912), (55.2395, 25.1665), (55.2283, 25.1500), (55.2003, 25.1210), (55.1912, 25.1157), (55.1725, 25.1023), (55.1600, 25.0890), (55.1482, 25.0800), (55.1388, 25.0709)]

def metro(D, R, own, polys, B):
    N, h, hw = carriageway(D, True); d, r = frame(smooth(N, 6)); road = STRtree(polys); hr = R["max_h"][own]; low = STRtree(R["polys"][R["max_h"] < 4.3]); bt = STRtree([b[0] for b in B]); O = np.arange(17.0, 82, 3); n, m = len(N), len(O)
    Q = N[:, None] + r[:, None] * O[None, :, None]; pts = shapely.points(Q.reshape(-1, 2)); cost = np.abs(O - 36)[None] * .06 + np.zeros((n, m)); f = cost.reshape(-1)
    i, _ = road.query(pts, predicate="dwithin", distance=1.5); f += np.minimum(np.bincount(i, minlength=n * m), 1) * 2.5
    i, _ = bt.query(pts, predicate="dwithin", distance=6.5); f += np.minimum(np.bincount(i, minlength=n * m), 1) * 40; f += (np.tile(O, n) < np.repeat(hw, m) + 5) * 30.0
    best = f.reshape(n, m).copy(); back = np.zeros((n, m), int)
    for k in range(1, n):
        T = best[k - 1][None] + 2.2 * np.abs(np.arange(m)[:, None] - np.arange(m)[None]) + (np.abs(np.arange(m)[:, None] - np.arange(m)[None]) > 1) * 50; back[k] = T.argmin(1); best[k] += T.min(1)
    j = int(best[-1].argmin()); sel = [j]
    for k in range(n - 1, 0, -1): j = int(back[k][j]); sel.append(j)
    P = smooth(N + r * O[np.array(sel[::-1])][:, None], 7)[12:-30]; d, r = frame(P)
    i, k = road.query(shapely.points(P), predicate="dwithin", distance=9.0); top = np.full(len(P), 9.6); np.maximum.at(top, i, np.where(hr[k] > .3, hr[k] + 8.2, 0)); w = 9; e = np.pad(top, w, mode="edge"); top = np.array([e[a:a + 2 * w + 1].max() for a in range(len(top))]); y = GROUND + smooth(top, 7)
    sweep("pale", P, y, r, [(-5.2, 0), (5.2, 0), (4.6, -.7), (2.6, -2.1), (1.6, -2.6), (-1.6, -2.6), (-2.6, -2.1), (-4.6, -.7)])
    for s in (-1, 1): sweep("pale", P, y, r, [(s * 5.05 - .15, 1.3), (s * 5.05 + .15, 1.3), (s * 5.05 + .15, -.1), (s * 5.05 - .15, -.1)])
    for c in (-2.7, -1.3, 1.3, 2.7): sweep("steel_grey", P, y, r, [(c - .05, .17), (c + .05, .17), (c + .05, 0), (c - .05, 0)])
    col = []; t = 1.0
    while t < len(P) - 2:
        for dt in (0, .5, -.5, 1, -1, 1.4, -1.4, 1.9):
            a = t + dt; q = np.array([np.interp(a, range(len(P)), P[:, u]) for u in (0, 1)])
            if not len(road.query(Point(*q).buffer(1.7), predicate="intersects")): k = int(a); yy = float(np.interp(a, range(len(P)), y)); col += [(q, d[k], r[k], .95, 1.15, GROUND - .5, yy - 3.8), (q, d[k], r[k], 1.1, 2.0, yy - 3.8, yy - 2.6)]; break
        t += 3.0
    solid("pale", col, True); stations = []; spots = []; line = LineString(P); both = [LineString(carriageway(D, k)[0]) for k in (True, False)]
    for lo, la in STATIONS:
        s = line.project(Point(*proj(lo, la))) / 10; k = int(np.clip(s, 9, len(P) - 10)); c = P[k]
        if any(math.dist(c, q) < 500 for q in stations) or abs(top[k - 7:k + 8] - top[k]).max() > 2: continue
        stations.append(c); u, v = d[k], r[k]; y0 = float(y[k]); spots.append([round(float(c[0]), 1), round(y0 - 10.3, 2), round(float(c[1]), 1), round(math.degrees(math.atan2(u[0], -u[1])) - 90, 1)])
        # Glazed footbridge over the highway.
        far = max(l.project(Point(*c)) and Point(*c).distance(l) for l in both) + 26; e = c - v * far; b = LineString([c, e]).buffer(6)
        if y0 < GROUND + 13 and not (hr[road.query(b, predicate="intersects")] > .5).any():
            q = (c + e) / 2 - v * 5; ln = far / 2 - 5; yb = GROUND + 6.3; solid("pale", [(q, v, u, ln, 2.3, yb - .5, yb), (q, v, u, ln, 2.4, yb + 3.2, yb + 3.5)]); solid("bridge_glass", [(q, v, u, ln, 2.1, yb, yb + 3.2)])
            for w in np.arange(16, far - 2, 4.0):
                z = c - v * w
                if not len(road.query(Point(*z).buffer(1.3), predicate="intersects")): solid("pale", [(z, u, v, .6, .9, GROUND - .4, yb - .5)], True)
    EX["metro"] = [[round(float(a), 1), round(float(b), 2), round(float(c), 1)] for a, b, c in zip(P[:, 0], y, P[:, 1])]; EX["stations"] = spots
    print("  metro km %.1f, columns %d, stations %d, deck %.1f to %.1f m" % (len(P) / 100, len(col) // 2, len(stations), y.min(), y.max())); return LineString(P)

SIGNS = [("Marina", "Beach Towers", "v"), ("Downtown", "Old Town", "v"), ("Trade Centre", "City Centre", "v"), ("Airport", "Creek", "v"), ("Beach Road", "Exit 1 km", ">"), ("Financial District", "Exit 500 m", ">"), ("Lake Boulevard", "Exit 2 km", ">"), ("Harbour", "Free Zone", "v"),
         ("Capital", "Marina", "v"), ("Palm Gate", "Exit 1 km", ">"), ("Garden District", "Exit 800 m", ">"), ("Canal Bridge", "Museum", "v"), ("Desert Highway", "East Coast", "v"), ("Business Quarter", "Exit 1 km", ">"), ("Gold Market", "Old Port", "v"), ("Hospital", "University", ">"),
         ("Golf Club", "Exit 600 m", ">"), ("Expo Park", "Stadium", "v"), ("Metro Parking", "Exit 400 m", ">"), ("Observation Wheel", "Exit 2 km", ">"), ("Northern Cities", "Airport", "v"), ("Fish Market", "Exit 1 km", ">"), ("Media Quarter", "Exit 700 m", ">"), ("Keep Your", "Distance", ""),
         ("Service Road", "Local Access", ">"), ("Sea View", "Public Beach", ">"), ("Zoo", "Botanic Park", ">"), ("Camel Track", "Exit 3 km", ">"), ("Sunset Mall", "Exit 1 km", ">"), ("Creek Park", "Heritage Area", "v"), ("Speed Limit", "100", ""), ("Tunnel", "Lights On", "")]
def sign_atlas(path):
    """2048 square, 4 by 8 panels: white on blue, or white on green for places off the highway."""
    from PIL import Image, ImageDraw, ImageFont
    im = Image.new("RGB", (2048, 2048))
    for i, (a, b, k) in enumerate(SIGNS):
        c = Image.new("RGB", (1024, 512), (0, 62, 130) if k != ">" else (0, 84, 62)); d = ImageDraw.Draw(c); d.rounded_rectangle((14, 14, 1009, 497), 40, outline=(240, 240, 240), width=10); w = 700 if k else 900
        for y, t, s in ((150, a, 150), (345, b, 118)):
            f = ImageFont.load_default(s)
            while d.textlength(t, font=f) > w: s -= 4; f = ImageFont.load_default(s)
            d.text((70 if k else 512, y), t, font=f, fill=(245, 245, 245), anchor="lm" if k else "mm", stroke_width=2, stroke_fill=(245, 245, 245))
        if k == "v": d.polygon([(860, 90), (900, 90), (900, 330), (965, 330), (880, 430), (795, 330), (860, 330)], fill=(245, 245, 245))
        if k == ">": d.polygon([(800, 390), (900, 200), (850, 175), (955, 95), (965, 235), (930, 215), (835, 405)], fill=(245, 245, 245))
        im.paste(c.resize((512, 256), Image.LANCZOS), (i % 4 * 512, i // 4 * 256))
    im.save(path, "PNG")

def highway(D, R, own, polys, S, pr, line):
    """Median masts, sign gantries and palms along Sheikh Zayed Road."""
    low = STRtree(R["polys"][R["max_h"] < 4.3]); road = STRtree(polys); hr = R["max_h"][own]; n = dict(gantry=0, mast=0)
    A, B = carriageway(D, True), carriageway(D, False); lb = LineString(B[0])
    free = lambda q, r: not len(road.query(Point(*q).buffer(r), predicate="intersects")) and Point(*q).distance(line) > r + 5
    cut = [LineString(A[0]).buffer(19.5), lb.buffer(19.5)]; cu = unary_union(cut); shapely.prepare(cu)          # the shared street lamps make way for the masts
    for t, kinds in pr.d.items():
        L = kinds.get("lamp")
        if L: a = np.array(L); k = shapely.contains_xy(cu, a[:, 3] + t[0] * 256, a[:, 11] + t[1] * 256) & (a[:, 7] < GROUND + 1.0); kinds["lamp"] = [x for x, q in zip(L, k) if not q]
    P, h, hw = A; d, r = frame(P); palms = []; wall = []
    for k in range(3, len(P) - 3):
        other = lb.interpolate(lb.project(Point(*P[k]))); o = np.array([other.x, other.y]); gap = math.dist(P[k], o) - 2 * hw[k]; mid = (P[k] + o) / 2
        wall.append(mid if .5 < gap < 40 and h[k] < .15 and not len(road.query(Point(*mid).buffer(.2), predicate="intersects")) else None)
        if .5 < gap < 90 and h[k] < .3 and free(mid, .3):
            if k % 4 == 0:
                for s in (1, -1): pr.add("lamp", (mid[0], GROUND + .14, mid[1]), city_props.yaw_of(r[k] * s), 1.55, 1.6, 1.55, extra=(0.0, float(hash01(*mid)), 0, 0))
                n["mast"] += 1
            elif gap > 4: palms.append(mid)
    run = []                                  # the median wall, broken where the carriageways part
    for q in wall + [None]:
        if q is not None and (not run or math.dist(q, run[-1]) < 14): run.append(q); continue
        if len(run) > 3:
            M = smooth(np.array(run), 1) if len(run) > 8 else np.array(run); _, mr = frame(M); y = np.full(len(M), GROUND); sweep("pale", M, y, mr, [(-.3, -.2), (-.3, .25), (-.11, .5), (-.09, 1.0), (.09, 1.0), (.11, .5), (.3, .25), (.3, -.2)])
            for s in (-1, 1): a, b = M[:-1] + mr[:-1] * s * .3, M[1:] + mr[1:] * s * .3; g = quads(np.stack([np.stack([a[:, 0], 0 * a[:, 0] + z, a[:, 1]], 1) if e == 0 else np.stack([b[:, 0], 0 * a[:, 0] + z, b[:, 1]], 1) for e, z in ((0, GROUND - .2), (1, GROUND - .2), (1, GROUND + 1.3), (0, GROUND + 1.3))], 1)); nn = np.stack([mr[:-1, 0] * s, 0 * a[:, 0], mr[:-1, 1] * s], 1); C[0].add("wall", g, np.concatenate([nn, nn]), key=ckey(g))
        run = [q] if q is not None else []
    for (P, h, hw) in (A, B):
        d, r = frame(P); last = -99
        for k in range(10, len(P) - 10):
            for off in (5.0, 13.0):
                q = P[k] + r[k] * (hw[k] + off) + d[k] * (off % 7)
                if h[k] < .3 and hash01(k // 23, off, 3) < .8 and free(q, 1.6): palms.append(q)
            if k - last > 62 and h[k - 3:k + 4].max() < .1:
                w = hw[k] + 1.2; L, Rr = P[k] - r[k] * w, P[k] + r[k] * w; near = road.query(LineString([L, Rr]).buffer(9), predicate="intersects")
                if (hr[near] > .3).any() or any(len(low.query(Point(*q).buffer(.6), predicate="intersects")) for q in (L, Rr)): continue
                last = k; n["gantry"] += 1; u, v, c = d[k], r[k], P[k]; y = GROUND
                solid("steel_grey", [(q, u, v, .28, .28, y - .3, y + 8.3) for q in (L, Rr)], True); solid("steel_grey", [(c + u * s, u, v, .12, w, yy, yy + .24) for s in (-.55, .55) for yy in (y + 6.9, y + 8.3)])
                g = 2 * w / max(4, round(2 * w / 3.2)); t = np.arange(-w, w - .5 * g, g)
                for s in (-.55, .55): a = c + u * s + v * t[:, None]; b = a + v * g; KIT.beam("steel_grey", np.stack([a[:, 0], 0 * t + y + 7.0, a[:, 1]], 1), np.stack([b[:, 0], 0 * t + y + 8.4, b[:, 1]], 1), .12)
                m = 3 if hw[k] > 9 else 2; sw = min(6.6, 2 * hw[k] / m - .6); sh = sw / 2; i0 = int(hash01(k, m) * 32)
                for j in range(m):
                    i = (i0 + j * 5) % 32; o = c - u * .8 + v * ((j - (m - 1) / 2) * (sw + .5)); a, b = o - v * sw / 2, o + v * sw / 2; y0, y1 = y + 7.6 - sh / 2, y + 7.6 + sh / 2; e = .004; U = [(i % 4 / 4 + e, 1 + (i // 4 + 1) / 8 - e), ((i % 4 + 1) / 4 - e, 1 + (i // 4 + 1) / 8 - e), ((i % 4 + 1) / 4 - e, 1 + i // 4 / 8 + e), (i % 4 / 4 + e, 1 + i // 4 / 8 + e)]
                    S.add("signs", quads(np.array([[[a[0], y0, a[1]], [b[0], y0, b[1]], [b[0], y1, b[1]], [a[0], y1, a[1]]]])), [-u[0], 0, -u[1]], np.array([[U[0], U[1], U[2]], [U[0], U[2], U[3]]])); solid("steel_grey", [(o + u * .12, u, v, .06, sw / 2 + .1, y0 - .1, y1 + .1)])
    print("  ", n, "highway palms", len(palms)); return palms

def avenues(D, chains, polys, bt):
    from city_mesh import at
    X = D["X"]; road = STRtree(polys); out = []
    for ci, c in enumerate(chains):
        if c["cls"] not in (1, 2, 3) or c["br"] or c["L"] < 40: continue
        grand = any(any(k in D["ways"][w]["en"] for k in ("Boulevard", "Marsa", "Jumeira", "King Salman", "Marasi")) for w, _ in c["e"]); dens = .92 if grand else .62 if hash01(*X[c["s"][0]]) < .6 else .12
        for t in np.arange(c["trim"][0] + 9, c["L"] - c["trim"][1] - 6, 11.0):
            if hash01(math.floor(t / 90), ci, 2) > dens: continue
            p, hw = at(c, X, t, c["hw"]); d = at(c, X, t + 1) - at(c, X, t - 1); d /= max(np.hypot(*d), 1e-6); r = np.array([-d[1], d[0]])
            for s in (1, -1):
                q = p + r * s * (hw + 1.9)
                if float(np.interp(t, c["t"], D["h"][c["s"]])) < .1 and not len(road.query(Point(*q).buffer(1.0), predicate="intersects")) and not len(bt.query(Point(*q).buffer(1.6), predicate="intersects")): out.append(q)
    return out

def gardens(D, road, bt):
    """Loose groves on the lawns between towers."""
    g = pickle.load(open(CACHE + "/green.pkl", "rb"))["grass"]; shapely.prepare(g); q = []
    for x0, z0, x1, z1 in ((5600, -6000, 7300, -4200), (-8800, 6000, -6300, 9000), (6250, -7750, 7450, -6100)):
        X, Z = np.meshgrid(np.arange(x0, x1, 19.0), np.arange(z0, z1, 19.0)); X, Z = X.ravel(), Z.ravel(); q.append(np.stack([X + 15 * hash01(X, Z, 1), Z + 15 * hash01(X, Z, 2)], 1)[hash01(X, Z, 3) < .7])
    q = np.concatenate(q); q = q[shapely.contains_xy(unary_union([p for p in D["green_polys"]]), q[:, 0], q[:, 1]) & shapely.contains_xy(g, q[:, 0], q[:, 1])]; bad = np.zeros(len(q), bool)
    for T, r in ((road, 3.0), (bt, 3.5)): bad[T.query(shapely.points(q), predicate="dwithin", distance=r)[0]] = True
    return list(q[~bad])

def dome(mat, c, y, r, squash=1.0, n=12, m=5):
    a = np.linspace(0, 2 * math.pi, n + 1); e = np.linspace(0, math.pi / 2, m + 1); g, nn = [], []
    p = lambda i, j: np.array([c[0] + math.cos(a[i]) * math.cos(e[j]) * r, y + math.sin(e[j]) * r * squash, c[1] + math.sin(a[i]) * math.cos(e[j]) * r])
    for i in range(n):
        for j in range(m): q = [p(i, j), p(i + 1, j), p(i + 1, j + 1), p(i, j + 1)]; g.append(q); v = np.mean(q, 0) - [c[0], y, c[1]]; nn.append(v / np.linalg.norm(v))
    KIT.tri(mat, quads(np.array(g)), np.concatenate([nn, nn]))
def taper(mat, c, y0, y1, r0, r1, n=8):
    a = np.arange(n + 1) * 2 * math.pi / n + .39; k = lambda i, r, y: [c[0] + math.cos(a[i]) * r, y, c[1] + math.sin(a[i]) * r]; g = np.array([[k(i, r0, y0), k(i + 1, r0, y0), k(i + 1, r1, y1), k(i, r1, y1)] for i in range(n)]); m = (a[1:] + a[:-1]) / 2; nn = np.stack([np.cos(m), 0 * m, np.sin(m)], 1); KIT.tri(mat, quads(g), np.concatenate([nn, nn]))

def mosques(D, road):
    n = 0; seen = []
    for b in pickle.load(open(CACHE + "/all.pkl", "rb")):
        g = b["g"]
        if not (b["mosque"] or b["kind"] == "mosque") or g.area < 180 or not len(road.query(g, predicate="dwithin", distance=230)) or any(math.dist(q, (g.centroid.x, g.centroid.y)) < 45 for q in seen): continue
        c = np.array([g.representative_point().x, g.representative_point().y]); seen.append(c); y = GROUND + b["h"]; r = float(np.clip(.2 * math.sqrt(g.area), 3.2, 9.5)); n += 1
        taper("ivory", c, y - .3, y + r * .45, r, r, 12); taper("flood", c, y + r * .30, y + r * .45, r * 1.02, r * 1.02, 12); dome("ivory", c, y + r * .45, r, 1.05); taper("gold", c, y + r * 1.4, y + r * 1.4 + 2.6, .22, .03, 5)
        e = np.array(g.minimum_rotated_rectangle.exterior.coords)[:4]; H = float(np.clip(18 + r * 2.8, 24, 44))
        for i in ((0, 2) if g.area > 900 else (0,)):
            q = e[i] + (e[i] - e.mean(0)) / np.hypot(*(e[i] - e.mean(0))) * 1.4
            if len(road.query(Point(*q).buffer(1.8), predicate="intersects")): q = e[i] + (e.mean(0) - e[i]) * .12
            taper("ivory", q, GROUND - .3, GROUND + H * .62, 1.7, 1.35); taper("flood", q, GROUND + H * .62, GROUND + H * .65, 2.1, 2.1); taper("ivory", q, GROUND + H * .65, GROUND + H * .84, 1.1, 1.0); taper("flood", q, GROUND + H * .84, GROUND + H * .86, 1.5, 1.5); taper("glow_green", q, GROUND + H * .86, GROUND + H * .89, .95, .95); taper("ivory", q, GROUND + H * .89, GROUND + H, 1.0, .05)
    print("   mosques", n)

def sites(D, road, polys):
    """Towers going up: hoarding, bare slabs and a crane."""
    n = 0; used = []; beacons = []; near = STRtree(polys)
    for g in pickle.load(open(CACHE + "/plots.pkl", "rb")):
        g = max(shapely.get_parts(g.difference(unary_union(polys[near.query(g.buffer(3), predicate="intersects")]).buffer(2))), key=lambda p: p.area, default=g)
        if g.geom_type != "Polygon" or g.area < 420 or g.area > 9000 or not len(road.query(g, predicate="dwithin", distance=420)): continue
        r = g.minimum_rotated_rectangle.buffer(-2, join_style=2)
        if r.geom_type != "Polygon" or r.is_empty or r.area < 250 or any(r.intersects(q) for q in used): continue
        while not r.is_empty and r.area > 250 and len(near.query(r.buffer(2.6, join_style=2), predicate="intersects")): r = r.buffer(-3, join_style=2)
        if r.is_empty or r.area < 250: continue
        used.append(r); n += 1; e = np.array(r.exterior.coords)[:4]; c = e.mean(0); u, v = e[1] - e[0], e[2] - e[1]; lu, lv = np.hypot(*u), np.hypot(*v); u, v = u / lu, v / lv; lu, lv = min(lu, 60), min(lv, 60); k = float(hash01(*c)); fl = int(4 + 22 * k)
        solid("raw", [(c, u, v, lu / 2, lv / 2, GROUND + 4.2 * i, GROUND + 4.2 * i + .32) for i in range(1, fl)]); solid("raw", [(c, u, v, min(5, lu / 5), min(5, lv / 5), GROUND, GROUND + 4.2 * fl + 3)])
        solid("raw", [(c + u * lu * .46 * a + v * lv * .46 * b, u, v, .4, .4, GROUND - .3, GROUND + 4.2 * fl) for a in np.linspace(-1, 1, max(2, int(lu / 9))) for b in np.linspace(-1, 1, max(2, int(lv / 9))) if abs(a) == 1 or abs(b) == 1])
        for a in (-1, 1): solid("hoarding", [(c + v * a * (lv / 2 + 1.5), u, v, lu / 2 + 1.6, .08, GROUND, GROUND + 2.6), (c + u * a * (lu / 2 + 1.5), u, v, .08, lv / 2 + 1.6, GROUND, GROUND + 2.6)], True)
        H = GROUND + 4.2 * fl + 22; q = c + u * (lu / 2 + .2) * .9; ang = k * 40; w = np.array([math.cos(ang), math.sin(ang)]); x = np.array([-w[1], w[0]]); solid("crane", [(q, w, x, .8, .8, GROUND, H), (q + w * 20, w, x, 26, .55, H, H + 1.0), (q - w * 13, w, x, 3, 1.3, H - 2, H + 1.0), (q, w, x, .5, .5, H, H + 7)]); solid("glow_cool", [(q + w * 6, w, x, .8, .8, H - .8, H - .1)]); beacons.append([round(float(q[0]), 1), round(H + 7.5, 1), round(float(q[1]), 1)])
    print("   building sites", n); return beacons

def crowns(B, HF, sup):
    """Roofs of the generated towers: masts, light bands, plant rooms. Skips the sites of hand-made towers."""
    beacons = []; seen = []
    for p, h, yr, under in sorted(B, key=lambda b: -b[1]):
        if h < 75 or under: continue
        c = np.array([p.centroid.x, p.centroid.y]); k = [float(hash01(*c, i)) for i in range(4)]; y = GROUND + h
        if len(sup) and (np.hypot(sup[:, 0] - c[0], sup[:, 1] - c[1]) < sup[:, 2] + 8).any() or any(math.dist(c, s) < 22 for s in seen): continue
        seen.append(c); s = math.sqrt(p.area)
        if s < 11: continue
        if h > 100: beacons.append([round(float(c[0]), 1), round(y + 1.5, 1), round(float(c[1]), 1)])
        e = np.array(p.minimum_rotated_rectangle.exterior.coords)[:4]; u = e[1] - e[0]; u /= max(np.hypot(*u), 1e-6); v = np.array([-u[1], u[0]])
        if k[0] < .75: solid("pale", [(c, u, v, s * .24, s * .24, y - .2, y + 4 + 5 * k[1])])
        if k[1] < .42:
            top = p                           # the shared code draws tall towers in above a podium
            if h > 62 and p.area > 700:
                g = p.buffer(-(4.0 + 3 * float(hash01(*c, 1))), join_style=2).simplify(.5); g = max(shapely.get_parts(g), key=lambda q: q.area) if not g.is_empty else g
                if not g.is_empty and g.area >= max(260, .4 * p.area): top = g
            r = top.buffer(.25, join_style=2).simplify(.5); mat = ("glow_warm", "glow_cool", "glow_blue", "glow_warm")[int(k[2] * 3.99)]; q = np.array(r.exterior.coords); a, b = q[:-1], q[1:]; l = np.hypot(*(b - a).T); a, b = a[l > .3], b[l > .3]; w = (b - a) / l[l > .3][:, None]; nn = np.stack([w[:, 1], 0 * w[:, 0], -w[:, 0]], 1) * (1 if r.exterior.is_ccw else -1)
            for z in ((y - 1.2,) if k[3] < .6 else (y - 1.2, y - 5.1, y - 9.0)): KIT.tri(mat, quads(np.stack([np.stack([a[:, 0], 0 * a[:, 0] + z, a[:, 1]], 1), np.stack([b[:, 0], 0 * a[:, 0] + z, b[:, 1]], 1), np.stack([b[:, 0], 0 * a[:, 0] + z + .7, b[:, 1]], 1), np.stack([a[:, 0], 0 * a[:, 0] + z + .7, a[:, 1]], 1)], 1)), np.concatenate([nn, nn]))
        if h > 130 and k[2] < .4: H = h * (.10 + .12 * k[3]); taper("steel_bright", c, y, y + H * .4, 1.6, 1.0, 6); taper("steel_bright", c, y + H * .4, y + H, .7, .12, 6); beacons[-1][1] = round(y + H + .6, 1)
    print("   crowned towers", len(seen)); return beacons

def yachts():
    w = pickle.load(open(CACHE + "/water.pkl", "rb")); W = unary_union([w["water"], w["sea"]]); shapely.prepare(W); out = []
    for x0, z0, x1, z1, step, dens in ((-8830, 6075, -6350, 8990, 15.0, .8), (5000, -4700, 8300, -2300, 26.0, .4), (1800, -5300, 4600, -3300, 40.0, .3)):
        for g in shapely.get_parts(W.intersection(box(x0, z0, x1, z1))):
            if g.geom_type != "Polygon": continue
            for ring in [g.exterior, *g.interiors]:
                for t in np.arange(0, ring.length, step):
                    a, b = ring.interpolate(t), ring.interpolate(t + 1); d = np.array([b.x - a.x, b.y - a.y]); d /= max(np.hypot(*d), 1e-6); k = float(hash01(a.x, a.y)); L = 9 + 17 * float(hash01(a.x, a.y, 1)) ** 2
                    if k > dens: continue
                    for nn in (np.array([-d[1], d[0]]), np.array([d[1], -d[0]])):
                        q = np.array([a.x, a.y]) + nn * (L / 2 + 2.5)
                        if W.contains(Point(*q).buffer(L * .42)) and not W.contains(LineString([q, q + nn * 230])) and not any(math.dist(q, o[:2]) < (L + o[3]) * .30 + 1.5 for o in out[-40:]): out.append([round(float(q[0]), 1), round(float(q[1]), 1), round(math.atan2(nn[0], -nn[1]), 3), round(L, 1)]); break
    print("   yachts", len(out)); return out

def fountain():
    """Jets on the Downtown lake: two long arcs and five rings, kept inside the water."""
    w = pickle.load(open(CACHE + "/water.pkl", "rb"))["water"]; lake = max((g for g in shapely.get_parts(w) if 5900 < g.centroid.x < 6700 and -5400 < g.centroid.y < -4500), key=lambda g: g.area, default=None)
    if lake is None: print("  !! no lake"); return []
    c = shapely.maximum_inscribed_circle(lake).coords; o = np.array(c[0]); inside = lake.buffer(-7); shapely.prepare(inside); r = np.array(lake.minimum_rotated_rectangle.exterior.coords); a, b = r[1] - r[0], r[2] - r[1]; u = a if np.hypot(*a) > np.hypot(*b) else b; u = u / np.hypot(*u); v = np.array([-u[1], u[0]]); J = []
    for k, (off, bow) in enumerate(((-9, 26), (9, -26))): J += [(o + u * t + v * (off + bow * ((t / 130) ** 2)), k) for t in np.arange(-130, 131, 3.4)]
    for i in range(5): m = o + u * (i - 2) * 46; J += [(m + (u * math.cos(q) + v * math.sin(q)) * 13, 2 + i % 2) for q in np.arange(0, 6.28, .26)]
    J += [(o + u * t, 4) for t in np.arange(-92, 93, 46.0)]; J = [[round(float(p[0]), 1), round(float(p[1]), 1), k] for p, k in J if inside.contains(Point(*p))]; print("   fountain jets", len(J), "lake at", o.round()); return J

def dress(D, chains, R, own, polys, HF, S, B, pr):
    road = STRtree(polys[np.isin(own, own)]); bt = STRtree([b[0] for b in B]); sup = np.array([(x, z, max(r, 25.0)) for i, x, z, _, r, _, _ in common.landmarks() if i != "metro_station"])
    line = metro(D, R, own, polys, B); palms = highway(D, R, own, polys, S, pr, line) + avenues(D, chains, polys, bt) + gardens(D, road, bt)
    for q in palms: k = [float(hash01(*q, i)) for i in range(3)]; s = .8 + .4 * k[0]; pr.add("tree", (float(q[0]), GROUND + .1, float(q[1])), k[1] * 6.28, s, s * (.85 + .4 * k[2]), s, extra=(k[2], 0, 0, 0))
    mosques(D, road); b = sites(D, road, polys) + crowns(B, HF, sup); EX.update(beacons=b, yachts=yachts(), jets=fountain(), palms=len(palms)); sign_atlas(OUT + "/roadsigns.dat")
    json.dump(EX, open(OUT + "/extras.json", "w"), separators=(",", ":")); print("   palms", len(palms), "beacons", len(b), "kit triangles", {k: sum(len(p) for p, _ in L) for k, L in KIT.d.items()})
