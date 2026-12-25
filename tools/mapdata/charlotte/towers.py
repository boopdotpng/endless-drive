"""Charlotte's skyline: each tower at its mapped footprint and height, with hand-made tops for the ones people know."""
from kit import *

# OSM outline id: (sRGB tint, style 0..1, crown colour or None, share of lit rooms, equaliser)
TOWERS = {
    341587198: ("#a89c90", .30, None, .75, False),       # crowned granite tower
    1550692284: ("#49687c", .95, None, .75, False),      # blue glass with the handlebar top
    131139746: ("#7f8b93", .92, None, .70, False),       # flared shaft
    380092606: ("#8a6f68", .75, None, .60, False),       # arched top
    715062087: ("#5f7f93", .95, "#22b8ff", .70, True),
    1332536425: ("#5a7486", .95, "#30e0a0", .70, True),
    498311840: ("#a9b8c0", .90, "#fff0d8", .50, False),
    90480712: ("#7a6a5a", .70, "#ff9a3a", .55, False),
    397369786: ("#94766a", .60, "#ffc27a", .55, False),
    1046919930: ("#6f8a94", .92, "#ffb030", .60, False),
    498314236: ("#a08a7a", .55, "#fff0d8", .55, False),
    1047699852: ("#b9b4a8", .40, "#ff4060", .50, False),
    500736203: ("#3f4f5c", .85, "#ffd040", .55, True),
    90480703: ("#a07060", .45, None, .55, False),
    1046738978: ("#6d8a9a", .95, "#b040ff", .70, True),
    649245473: ("#8fa0a8", .90, "#20e0ff", .45, False),
    1446411976: ("#8c98a0", .90, "#ff3a6a", .50, False),
    1509655351: ("#6c8494", .95, "#3a8aff", .60, False),
}
DEFAULT = ["#7d8b94", "#8f8478", "#6a7f8c", "#a3978a", "#5d6f7c", "#94817a"]
CROWN = ["#ffb45a", "#22b8ff", "#fff0d8", None, None, "#ff5a8a", None]

def tower(k, root, bs):
    t = TOWERS.get(root) or (DEFAULT[root % 6], .45 + .5 * (root % 7) / 7, CROWN[root // 7 % 7], .3 + .3 * (root % 5) / 5, False)
    top = max(b["h"] for b in bs); low = [b["g"] for b in bs if b["y0"] < 6]; foot = unary_union(low) if low else bs[0]["g"]; g = ground(foot); free = foot.difference(road_area(foot))
    col = (*lin(t[0]), seed_for(top, t[3], t[4], t[1] > .5)); hand = {341587198: crowned, 131139746: flared, 380092606: arched, 90480703: spired}.get(root)
    if hand: hand(k, bs, foot, free, g, col, top); return g, top
    for b in sorted(bs, key=lambda b: b["h"]):
        tag, slope = b["t"], None; p = b["g"].intersection(free) if b["y0"] < 6 else b["g"]
        if tag.get("roof:shape") == "skillion" and "roof:direction" in tag:
            r = math.radians(float(tag["roof:direction"])); slope = ((math.sin(r), -math.cos(r)), min(float(tag.get("roof:height", 5)), b["h"] - b["y0"]))
        lo = g + b["y0"] if b["y0"] > .5 else g - 2.0; hi = g + b["h"]
        if root == 1550692284 and b["y0"] >= 180 and tag.get("building:material") == "concrete": prism(k, p, lo, hi, g, "wash", (.36, .50, .62, 1), slope=slope, bottom=True)
        else: prism(k, p, lo, hi, g, "facade", col, t[1], b["h"], collide=b["y0"] < 6, slope=slope, bottom=b["y0"] > 3)
    peak = max(bs, key=lambda b: (b["h"], b["g"].area))["g"]
    if root == 1550692284: handlebar(k, bs, g)
    elif t[2]: strip(k, peak, g + top - .9, t[2]); strip(k, peak, g + top - 4.6, t[2], .22)
    # A plant room so no roof is a bare lid.
    if peak.area > 500 and root != 1550692284: prism(k, peak.buffer(-7, join_style=2), g + top, g + top + 5, g, "solid", (.3, .31, .33, .7))
    return g, top

def crowned(k, bs, foot, free, g, col, top):
    """Granite shaft with stepped setbacks, then rings of floodlit silver rods closing towards a point."""
    rods = {177: 5, 208: 9, 224: 9, 235: 7, 244: 5, 248: 4, 253: 5, 264: 9}
    for b in sorted(bs, key=lambda b: b["h"]):
        p = b["g"].intersection(free) if b["y0"] < 6 else b["g"]; y0 = g + b["y0"] if b["y0"] else g - 2; h = b["h"]
        if h <= 224: prism(k, p, y0, g + h, g, "facade", col, .30, 235, collide=b["y0"] < 6)
        else: prism(k, p.buffer(-.8), y0, g + h, g, "wash", (1, .82, .58, 1))
        tall = rods.get(int(h), 0)
        if not tall or p.geom_type != "Polygon": continue
        n = max(8, int(p.exterior.length / (2.3 if h < 240 else 1.3))); cen = np.array(p.centroid.coords[0]); w = .36 if h < 240 else .26
        for i in range(n):
            q = np.array(p.exterior.interpolate(i / n, normalized=True).coords[0]); d = cen - q; L = np.hypot(*d); q2 = q + d / max(L, .1) * min(tall * .22, L * .6)
            beam(k, (q[0], g + h - min(6, h - b["y0"]), q[1]), (q2[0], g + h + tall * (.72 + .28 * (i % 2 == 0)), q2[1]), w, "wash", (1, .82, .58, 1))
        strip(k, p, g + h - .3, "#ffb45a", .28, .1)
    c = np.array(max(bs, key=lambda b: b["h"])["g"].centroid.coords[0]); beam(k, (c[0], g + 262, c[1]), (c[0], g + 276, c[1]), .5, "neon#ffd9a0"); beacon(k, c, g + 277, .1)

def handlebar(k, bs, g):
    """Light along the scooped top: the raked arms and the bar between them."""
    for b in bs:
        t = b["t"]
        if b["y0"] >= 200 and b["g"].area > 50: strip(k, b["g"], g + (b["h"] - .4 if "roof:direction" not in t else b["y0"] + .2), "#a8e4ff", .4)
        if b["y0"] != 180 or t.get("building:material") != "concrete": continue
        r = math.radians(float(t["roof:direction"])); v = np.array((math.sin(r), -math.cos(r))); c = np.array(b["g"].exterior.coords); s = c @ v; a, z = c[s.argmin()], c[s.argmax()]
        beam(k, (a[0], g + b["h"] + .3, a[1]), (z[0], g + b["h"] - float(t["roof:height"]) + .3, z[1]), .55, "neon#a8e4ff"); beacon(k, a, g + b["h"] + 3, .45)

def flared(k, bs, foot, free, g, col, top):
    """Slim chamfered shaft whose upper floors widen, under a stepped glass lantern."""
    c, u, v, _, _ = frame(foot); c = np.array(foot.centroid.coords[0]) + (-2, 12); deck = lambda a, cut: rect(c, u, v, a, a, cut)
    prism(k, free, g - 2, g + 27, g, "facade", col, .35, 27, collide=True); prism(k, rect(c, u, v, 27, 25, 5), g + 27, g + 38, g, "facade", col, .9, 38)
    prism(k, deck(20.5, 4), g + 38, g + 150, g, "facade", col, .92, 190, roof=False)
    lev = [(150, 20.5, 4), (158, 21.2, 4), (166, 22.5, 4.3), (174, 24.4, 4.8), (182, 26.6, 5.4)]
    for (ya, a, ca), (yb, b, cb) in zip(lev, lev[1:]):
        A, B = (np.array(deck(*q).exterior.coords) for q in ((a, ca), (b, cb))); s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(A, axis=0).T))]); m = (A[1:] + A[:-1]) / 2 - c; n = unit(v3(m, -.25 * np.hypot(*m.T)))
        P = np.stack([v3(A[:-1], g + ya), v3(A[1:], g + ya), v3(B[1:], g + yb), v3(B[:-1], g + yb)], 1); U = np.stack([np.stack([q, 0 * q + y], 1) for q, y in ((s[:-1], ya), (s[1:], ya), (s[1:], yb), (s[:-1], yb))], 1)
        S.add("facade", split(P), np.concatenate([n, n]), split(U), (190, .92), col, key=(k, 0))
    cap(k, deck(26.6, 5.4), g + 182, "solid", (.3, .31, .33, .7)); strip(k, deck(26.6, 5.4), g + 181.6, "#39d8ff", .5)
    for y0, y1, a in ((182, 189, 23), (189, 195, 18.5), (195, 201, 13)): prism(k, deck(a, a * .22), g + y0, g + y1, g, "wash", (.45, .80, 1, 1)); strip(k, deck(a, a * .22), g + y1 - .2, "#39d8ff", .3)
    for q, r in zip(np.array(deck(26.8, 5.4).exterior.coords)[:8], np.array(deck(20.7, 4).exterior.coords)): beam(k, (r[0], g + 146, r[1]), (q[0], g + 188, q[1]), .7, "wash", (.5, .8, 1, 1))
    beacon(k, c, g + 204, .7)

def arched(k, bs, foot, free, g, col, top):
    """Postmodern slab under a round arched roof with glazed ends."""
    c, u, v, a, b = frame(foot); prism(k, free, g - 2, g + 30, g, "facade", col, .75, 30, collide=True); a, b = min(a, 27) * .92, b * .86; spring = top - b
    prism(k, rect(c, u, v, a, b, 2.5), g + 30, g + spring, g, "facade", col, .75, top, roof=False); n = 16; th = np.linspace(0, math.pi, n + 1); arc = np.stack([np.cos(th), np.sin(th)], 1) * b
    for e in (-1, 1):
        o = c + u * a * e; P = [np.array([o[0] + v[0] * x, g + spring + y, o[1] + v[1] * x]) for x, y in arc]; m = np.array([o[0], g + spring, o[1]]); out = np.array([u[0], 0, u[1]]) * .15 * e
        U = np.array([[(b, spring), (b + arc[i][0], spring + arc[i][1]), (b + arc[i + 1][0], spring + arc[i + 1][1])] for i in range(n)]); S.add("facade", np.array([[m, P[i], P[i + 1]] for i in range(n)]), (u[0] * e, 0, u[1] * e), U, (top + 8, .9), col, key=(k, 0))
        for i in range(n): beam(k, P[i] + out, P[i + 1] + out, .5, "neon#ff9a4a")
    for i in range(n):
        m = (arc[i] + arc[i + 1]) / 2 / b; pts = [v3(c + u * a * e + v * arc[j][0], g + spring + arc[j][1]) for e, j in ((-1, i), (1, i), (1, i + 1), (-1, i + 1))]
        quad("solid", k, *pts, unit(np.array([v[0] * m[0], m[1], v[1] * m[0]])), col=(.36, .46, .44, .4))
    beacon(k, c, g + top + 3, .3)

def spired(k, bs, foot, free, g, col, top):
    """Brick tower stepping up to a needle."""
    c, u, v, _, _ = frame(foot); r = foot.buffer(-3.5, join_style=2); r2 = r.buffer(-3.5, join_style=2); c = np.array(r2.centroid.coords[0])
    for p, a, b in ((free, -2, 62), (r, 62, 92), (r2, 92, top)): prism(k, p, g + a, g + b, g, "facade", col, .45, top, collide=a < 0)
    strip(k, r2, g + top - .6, "#fff0d8", .4); y = top
    for s, h in ((9, 5), (6, 4), (3.2, 5)): prism(k, rect(c, u, v, s, s, s * .2), g + y, g + y + h, g, "wash", (1, .86, .62, 1)); y += h
    beam(k, (c[0], g + y, c[1]), (c[0], g + y + 17, c[1]), .6, "neon#ffe6b8"); beacon(k, c, g + y + 18, .85)
