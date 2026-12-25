"""Always-loaded shapes: beacons and thin ribbons of the whole expressway with its lamps, for the view past the tiles."""
from common import *
from express import unit, right

def ribbons(K, ch, G):
    """Every fourth sample of every deck as a thin slab inside the real girder, plus a dot for each lamp."""
    L, Rr, Ya, Yb, LB, RB = [], [], [], [], [], []; dots = []
    for c in ch:
        n = len(c["p"]); k = np.unique(np.r_[np.arange(0, n, 5), n - 1]); r = right(c["T"]); ok = (c["y"] - c["g"] > 3.2)[k]; m = ok[:-1] & ok[1:]; a, b = k[:-1][m], k[1:][m]; w = c["hw"][:, None] - .5
        if len(a): L.append((c["p"] - r * w)[a]); LB.append((c["p"] - r * w)[b]); Rr.append((c["p"] + r * w)[a]); RB.append((c["p"] + r * w)[b]); Ya.append(c["y"][a]); Yb.append(c["y"][b])
        s = np.arange(4, n - 2, 9); s = s[(c["y"] - c["g"])[s] > 2.8]; sd = np.where(np.arange(len(s)) % 2, 1, -1)[:, None]; q = c["p"][s] + r[s] * sd * (c["hw"][s, None] - 1.8); dots.append(np.stack([q[:, 0], c["y"][s] + 9.2, q[:, 1]], 1))
    l, lb, rr, rb, ya, yb = map(np.concatenate, (L, LB, Rr, RB, Ya, Yb)); v = lambda p, y: np.stack([p[:, 0], y, p[:, 1]], 1); q4 = lambda *a: np.stack(a, 1); d = lb - l; n = np.stack([d[:, 1], 0 * ya, -d[:, 0]], 1); n /= np.maximum(np.linalg.norm(n, axis=1), 1e-6)[:, None]
    from city_mesh import quads
    for g, nn in ((q4(v(l, ya - .7), v(lb, yb - .7), v(rb, yb - .7), v(rr, ya - .7)), np.broadcast_to([0, 1., 0], n.shape)), (q4(v(l, ya - 1.4), v(lb, yb - 1.4), v(rb, yb - 1.4), v(rr, ya - 1.4)), np.broadcast_to([0, -1., 0], n.shape)), (q4(v(l, ya - 1.4), v(lb, yb - 1.4), v(lb, yb - .7), v(l, ya - .7)), n), (q4(v(rr, ya - 1.4), v(rb, yb - 1.4), v(rb, yb - .7), v(rr, ya - .7)), -n)): K.tri("concrete", quads(g), np.concatenate([nn, nn]))
    if G.get("beacons"): K.bulbs("beacon", np.array(G["beacons"]), .7)
    dots = [np.array(G["dots"])]; K.bulbs("lampdot", dots[0], .15); log("far ribbon pieces", len(ya), "lamp dots", sum(map(len, dots)))
