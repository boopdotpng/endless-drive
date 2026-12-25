"""Stadium, arena, ballpark and the parking deck you can drive up."""
from kit import *

def rel(foot):
    """Longest axis of a ring by covariance: centre, u, v."""
    c = np.array(foot.centroid.coords[0]); M = np.array(foot.segmentize(5).exterior.coords) - c; _, E = np.linalg.eigh(np.cov(M.T)); u = E[:, 1]; return c, u, np.array([-u[1], u[0]])

def stadium(k):
    foot = outline(common.STADIUM).buffer(-9).buffer(9); g = float(HF(foot.centroid.x, foot.centroid.y)); c, u, v = rel(foot); N = 96; th = np.linspace(0, 2 * math.pi, N + 1); sg = lambda x, e: np.sign(x) * np.abs(x) ** e
    ray = lambda t: np.array(shapely.intersection(foot.exterior, LineString([c, c + (u * math.cos(t) + v * math.sin(t)) * 400])).representative_point().coords[0])
    O = np.array([ray(t) for t in th[:-1]]); O = np.vstack([O, O[:1]]); I = c + np.outer(sg(np.cos(th), .55) * 64, u) + np.outer(sg(np.sin(th), .55) * 36, v); I[-1] = I[0]; ring = lambda t, y: v3(I + (O - I) * t, g + y)
    seat = np.array([[.05, .30, .50, .85], [.10, .11, .14, .85]])[(np.arange(N) // 4) % 3 % 2]; seat[np.arange(N) % 4 == 0] = (.45, .46, .48, .85); conc, dark = (.42, .43, .45, .8), (.16, .17, .19, .8)
    for t0, y0, t1, y1 in ((0, 1.5, .36, 15), (.40, 19, .50, 25), (.54, 27, .93, 49)):
        for q in range(4): f = lambda q: ring(t0 + (t1 - t0) * q / 4, y0 + (y1 - y0) * q / 4); loft(k, f(q), f(q + 1), "solid", seat * ((.86 + .14 * (q % 2),) * 3 + (1,)))
    for t, y0, y1 in ((0, 0, 1.5), (.40, 15, 19), (.54, 25, 27)): loft(k, ring(t, y0), ring(t, y1), "solid", dark, "in")
    for t, y in ((.40, 18.7), (.54, 26.7)): loft(k, ring(t - .003, y - .8), ring(t - .003, y), "neon#1f9bff", None, "in")
    for t0, y0, t1, y1 in ((.36, 15, .40, 15), (.50, 25, .54, 25), (.93, 50.3, 1, 50.3)): loft(k, ring(t0, y0), ring(t1, y1), "solid", conc)
    loft(k, ring(.93, 48), ring(.93, 50.3), "solid", dark, "in"); walls(k, O, g - 2, g + 50.3, g, "solid", (.17, .175, .20, .6), collide=True); strip(k, Polygon(O), g + 49.8, "#1f9bff", .4)
    for y in (9, 21, 33):                                  # open concourses glow between the piers
        for q in range(N):
            m = (O[q] + O[q + 1]) / 2; d = unit(O[q + 1] - O[q]); block(k, m, d, np.hypot(*(O[q + 1] - O[q])) * .36, .3, g + y, g + y + 5.2, col=(.30, .27, .22, .9)); block(k, m, d, np.hypot(*(O[q + 1] - O[q])) * .30, .42, g + y + 4.4, g + y + 4.75, "neon#ffc890")
    for q in range(0, N): o = O[q] - c; d = unit(o); block(k, O[q] + d * .5, d, .9, .8 if q % 4 else 1.5, g - 2, g + (47 if q % 4 else 52), "solid" if q % 4 else "wash", (.27, .275, .30, .6) if q % 4 else (.16, .34, .66, 1))
    cap(k, Polygon(I), g + .22, "turf", None); line = lambda p, q, w: quad("solid", k, *[(z[0], g + .27, z[1]) for z in (p - w, q - w, q + w, p + w)], UP, col=(.85, .87, .85, .9))
    for m in range(-10, 11): line(c + u * m * 4.57 - v * 24.4, c + u * m * 4.57 + v * 24.4, u * .1)
    for s in (-1, 1): line(c - u * 54.9 + v * 24.4 * s, c + u * 54.9 + v * 24.4 * s, v * .12); line(c + u * 54.9 * s - v * 24.4, c + u * 54.9 * s + v * 24.4, u * .12)
    for s, i in ((1, 0), (-1, N // 2)):                    # end boards
        p = c + (O[i] - c) * .80; block(k, p + u * s * 2, u, .8, 27, g + 38, g + 57, col=(.08, .08, .09, .6)); a, b = p - v * 25 + u * s * 1.1, p + v * 25 + u * s * 1.1
        quad("screen", k, (a[0], g + 40, a[1]), (b[0], g + 40, b[1]), (b[0], g + 55, b[1]), (a[0], g + 55, a[1]), (-u[0] * s, 0, -u[1] * s), ((0, 1), (1, 1), (1, 0), (0, 0)))
    for i in range(0, N, 4):                               # floodlights round the rim
        p = I[i] + (O[i] - I[i]) * .97; d = unit(c - p); block(k, p, d, .35, .35, g + 50, g + 58, col=(.5, .5, .52, .5)); block(k, p + d * .6, d, .25, 2.6, g + 56.5, g + 59, "neon#fff2dc")
    for b in SOL:                                          # entry towers and stair cores as mapped
        if not 1306253435 <= b["id"] <= 1306254410: continue
        h = b["h"]; prism(k, b["g"], g - 2, g + h, g, "facade", (.30, .31, .34, seed_for(h, .6)), .3, h, collide=True)
        if b["t"].get("roof:shape") == "dome":
            q = np.array(b["g"].centroid.coords[0]); r = math.sqrt(b["g"].area / math.pi) * .95; f = np.linspace(0, 2 * math.pi, 17); L = [v3(q + np.stack([np.cos(f), np.sin(f)], 1) * r * math.cos(e), g + h + r * .7 * math.sin(e)) for e in np.linspace(0, math.pi / 2 - .02, 6)]
            for A, B in zip(L, L[1:]): loft(k, A, B, "wash", (.35, .68, 1, 1))
            strip(k, b["g"], g + h - .3, "#1f9bff", .4)
    return g

def arena(k):
    foot = outline(common.ARENA); g = float(HF(foot.centroid.x, foot.centroid.y)); base = foot.difference(road_area(foot)); top = foot.buffer(-14).simplify(1.5)
    prism(k, base, g - 2, g + 23, g, "facade", (.55, .50, .46, seed_for(23, .7)), .9, 23, collide=True); strip(k, base, g + 22.4, "#ff9a3a", .35); prism(k, top, g + 23, g + 33, g, "facade", (.42, .45, .5, seed_for(33, .6)), .9, 33); strip(k, top, g + 32.6, "#19d0c0", .3)
    c = np.array(top.centroid.coords[0]); O = np.array(top.segmentize(8).exterior.coords); L = [v3(c + (O - c) * s, g + y) for s, y in ((.97, 33), (.86, 38), (.70, 41.5), (.48, 43.6), (.24, 44.6), (.01, 45))]
    for A, B in zip(L, L[1:]): loft(k, A, B, "solid", (.62, .64, .67, .45))
    return g

def ballpark(k):
    ring = next(b["g"] for b in SOL if b["id"] == common.BALLFIELD); g = float(HF(-490, -150)); hull = ring.convex_hull; stands = [b for b in SOL if b["id"] in common.BALLPARK and b["id"] != common.BALLFIELD]
    field = hull.difference(unary_union([b["g"] for b in stands if b["y0"] < 2])); cap(k, field, g + .24, "turf", None)
    # Home plate sits in the west corner, so the batter looks at the skyline.
    home = np.array([-556.0, -141.0]); a, b = np.array([1, 1]) / 2 ** .5, np.array([1, -1]) / 2 ** .5; sq = lambda p, q: Polygon([home + a * p + b * p, home + a * q + b * p, home + a * q + b * q, home + a * p + b * q])
    dirt = Point(*home).buffer(33, quad_segs=16).intersection(sq(-3, 60)).union(Point(*home).buffer(5)); cap(k, dirt.intersection(field), g + .27, "solid", (.50, .30, .19, .95)); cap(k, sq(2.5, 24.5).intersection(field), g + .30, "turf", None)
    for q in (a, b): cap(k, LineString([home, home + q * 98]).buffer(.07).intersection(field), g + .33, "solid", (.9, .9, .9, .9))
    walls(k, np.array(hull.buffer(-3).exterior.coords), g, g + 2.6, g, "solid", (.06, .18, .15, .8), out=-1)
    for s in stands:
        t = s["t"]; col = (*lin(t.get("building:colour", "#cc7758")), .8); y0 = g + s["y0"] if s["y0"] else g - 2; h = s["h"]
        if s["id"] in (1553955035, 1553955036):            # raked seating
            far = lambda f: g + 1.5 + (h - 1.5) * np.clip((np.hypot(*(f - (-500, -146)).T) - 44) / 62, 0, 1); q = shapely.segmentize(s["g"], 6); c = np.array(q.exterior.coords); walls(k, c, y0, far(c), g, "solid", (.60, .36, .28, .9), collide=True)
            for i, (x, z) in enumerate((x, z) for x in np.arange(-620, -500, 7.0) for z in np.arange(-210, -20, 7.0)): cap(k, q.intersection(box(x, z, x + 7, z + 7)), 0, "solid", (.10, .24, .36, .8) if i % 3 else (.42, .44, .46, .8), fn=far)
        elif h > 7: prism(k, s["g"], y0, g + h, g, "facade", (*col[:3], seed_for(h, .6)), .3, h, collide=s["y0"] < 3)
        else: prism(k, s["g"], y0, g + h, g, "solid", col, collide=s["y0"] < 3)
    mid = np.array([-500, -146.0])
    for x, z in ((-592, -96), (-606, -170), (-540, -222), (-446, -226), (-408, -140), (-452, -62)): p = np.array([x, z], float); d = unit(mid - p); beam(k, (x, g - 1, z), (x, g + 34, z), .7, col=(.55, .56, .6, .5)); block(k, p + d * .5, d, .3, 4.5, g + 31, g + 36, "neon#fff2dc")
    p = np.array([-440.0, -214.0]); d = unit(home - p); r = np.array([-d[1], d[0]]); block(k, p, d, .8, 13, g + 6, g + 18, col=(.08, .08, .09, .6)); a, b = p + d * .9 - r * 12, p + d * .9 + r * 12
    for s in (-9, 9): beam(k, (*(p + r * s)[:1], g - 1, (p + r * s)[1]), (*(p + r * s)[:1], g + 7, (p + r * s)[1]), .8, col=(.3, .3, .32, .7))
    quad("screen", k, (a[0], g + 7, a[1]), (b[0], g + 7, b[1]), (b[0], g + 17, b[1]), (a[0], g + 17, a[1]), (d[0], 0, d[1]), ((0, 1), (1, 1), (1, 0), (0, 0))); return g

def deck(k, levels=6, H=3.2):
    """One flat bay and one sloping bay per level, joined at both ends: drive a loop, gain a floor. The roof looks at the skyline."""
    foot = outline(common.DECK); c, u, v, a, b = frame(foot); a -= .5; b -= .5; g = float(HF(*c)) + .17; E = 13.0; # Open towards the side with a street closest to its middle.
    def gate(d, r): p = c + d * r; j = int(RT.nearest(Point(*p))); return LINES[j].distance(Point(*p)), j
    opts = [(*gate(d, r), k2) for k2, (d, r) in enumerate(((v, b), (-v, b), (u, a), (-u, a)))]; dist, i, pick = min(opts); way = LINES[i]; end = pick > 1
    if pick == 1: v = -v                                    # the flat bay (+v) faces the street
    if pick == 3: u = -u
    sx = 0.0; f = lambda x, y, h: np.array([c[0] + u[0] * x + v[0] * y, g + h, c[1] + u[1] * x + v[1] * y]); conc, dark = (.52, .52, .52, .82), (.36, .36, .37, .85)
    def face(p, n, col=conc, hit=True):
        T = split(np.array([p])); S.add("solid", T, n, np.zeros((2, 3, 2)), None, col, key=(k, 0))
        if hit: solid_col(k, T, n)
    def slab(p, th=.32): n = np.cross(p[1] - p[0], p[3] - p[0]); n = unit(n * (1 if n[1] > 0 else -1)); face(p, n); face([q - UP * th for q in p], -n, dark)
    def rail(p, q, h=1.05, w=.18):
        d = q - p; n = unit(np.array([-d[2], 0, d[0]])); lo, up = -UP * .45, UP * h
        for s in (1, -1): face([p + n * w * s + lo, q + n * w * s + lo, q + n * w * s + up, p + n * w * s + up], n * s)
        face([p + n * w + up, q + n * w + up, q - n * w + up, p - n * w + up], UP, conc, False)
    xs = np.linspace(-a + E, a - E, 11); ease = lambda t: .35 * t * t * (3 - 2 * t) + .65 * t
    for l in range(levels):
        y, last = l * H, l == levels - 1; slab([f(-a, 0, y), f(a, 0, y), f(a, b, y), f(-a, b, y)]); prof = lambda x: y + H * ease((a - E - x) / (2 * a - 2 * E))
        if l: slab([f(-a, -b, y), f(-a + E, -b, y), f(-a + E, 0, y), f(-a, 0, y)]); rail(f(-a, -b, y), f(-a + E, -b, y)); rail(f(-a, 0, y), f(-a, -b, y))
        if last: rail(f(-a + E, 0, y), f(a, 0, y))          # the ramp below ends here; keep cars on the roof
        else:
            slab([f(a - E, -b, y), f(a, -b, y), f(a, 0, y), f(a - E, 0, y)]); rail(f(a - E, -b, y), f(a, -b, y)); rail(f(a, -b, y), f(a, 0, y)); rail(f(-a + E, 0, y), f(a - E, 0, y))
            for p, q in zip(xs, xs[1:]): slab([f(p, -b, prof(p)), f(q, -b, prof(q)), f(q, 0, prof(q)), f(p, 0, prof(p))]); rail(f(p, -b, prof(p)), f(q, -b, prof(q))); rail(f(p, -.25, prof(p)), f(q, -.25, prof(q)))
            for x in np.linspace(-a + .6, a - .6, 9):        # columns and fluorescent tubes
                for z in (b - .4, .15):
                    if (l or z < 1 or end or abs(x - sx) > 7) and (z > 1 or abs(x) < a - E): p = f(x, z, 0); block(k, (p[0], p[2]), u, .28, .28, g + y, g + y + H, col=conc, collide=True)
                if abs(x) < a - 2: beam(k, f(x - 1.2, b * .5, y + H - .42), f(x + 1.2, b * .5, y + H - .42), .12, "neon#d8ffe6")
        for x0, x1 in ((-a, sx - 6), (sx + 6, a)) if l == 0 and not end else ((-a, a),): rail(f(x0, b, y), f(x1, b, y))
        rail(f(-a, 0, y), f(-a, b, y))
        for z0, z1 in ((0, b * .5 - 6), (b * .5 + 6, b)) if l == 0 and end else ((0, b),): rail(f(a, z0, y), f(a, z1, y))
        strip(k, Polygon([f(x, z, 0)[[0, 2]] for x, z in ((-a, 0), (-a, b), (a, b), (a, 0))]), g + l * H + .72, "#ff9a4a" if l == levels - 1 else "#ffd2a0", .08, .22)
    face([f(-a + E, -b, 0), f(-a + E, 0, 0), f(-a + E, 0, .3), f(-a + E, -b, .3)], np.array([-u[0], 0, -u[1]]), dark)
    # The wedge under the first ramp is walled off where it gets too low to drive.
    p = f(0, -b, 0); q = f(0, 0, 0); m = np.array([-u[0], 0, -u[1]]); face([p, q, q + UP * 1.5, p + UP * 1.5], m, dark); g2 = (lambda t, o: f(a + o, b * .5 + t, 0)) if end else (lambda t, o: f(sx + t, b + o, 0)); mouth = g2(0, 0); reach = float(way.distance(Point(mouth[0], mouth[2])))
    ap = [g2(-6, 0), g2(6, 0), g2(8, reach), g2(-8, reach)]; e = (ap[2] + ap[3]) / 2; ap[2][1] = ap[3][1] = float(HF(e[0], e[2])) + .03; edge = reach - float(RHW[i]) + .6; t = edge / reach
    for j in (2, 3): ap[j] = ap[3 - j] + (ap[j] - ap[3 - j]) * t                                                        # stop at the kerb line
    face(ap, UP); w = b * .55; ramp = lambda x, l: l * H + H * ease((a - E - x) / (2 * a - 2 * E))
    turn = lambda s, y: [(s * (a - 17), s * w, y), (s * (a - 8.5), s * b * .42, y), (s * (a - 5.6), 0, y), (s * (a - 8.5), -s * b * .42, y)]
    loop = [turn(1, l * H) + [(a - 17, -w, ramp(a - 17, l)), (0, -w, ramp(0, l))] + turn(-1, l * H + H) + [(-a + 17, w, l * H + H)] for l in range(levels - 1)]; loop = [[(x, z, ramp(x, l) if z < 0 and abs(x) < a - E else y) for x, z, y in q] for l, q in enumerate(loop)]
    META["deck"] = dict(path=[g2(0, reach).tolist(), g2(0, -8).tolist()] + [f(*q).tolist() for q in sum(loop, [])], roof=f(0, b * .5, (levels - 1) * H + .6).tolist(), size=[2 * a, 2 * b, (levels - 1) * H]); return g
