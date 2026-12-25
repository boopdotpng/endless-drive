"""Terrain, water and the split of the raw road data into street, expressway and railway networks."""
import pickle
import shapely
from shapely import STRtree
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import unary_union
from common import *

# Street elevations (m) at places everybody can look up; the "ele" tags of the buildings fill the south and east.
KNOWN = """139.7006 35.6590 15|139.6975 35.6580 21|139.7040 35.6605 24|139.7003 35.6900 37|139.7030 35.6945 33|139.6920 35.6895 39|139.6870 35.6830 36|139.7090 35.6890 35|139.7200 35.6880 33|139.7300 35.6860 30|139.7380 35.6915 14|139.7450 35.7010 6|139.7522 35.7020 5|139.7640 35.6995 16
139.7600 35.7010 21|139.7500 35.6950 24|139.7450 35.6930 26|139.7320 35.6627 31|139.7290 35.6650 27|139.7350 35.6565 8|139.7370 35.6555 6|139.7455 35.6586 18|139.7480 35.6560 8|139.7490 35.6480 4|139.7245 35.6600 12|139.7180 35.6650 31|139.7120 35.6652 34|139.7025 35.6700 28|139.6990 35.6760 35|139.6950 35.6710 33|139.7020 35.6835 36
139.7240 35.6725 32|139.7370 35.6770 11|139.7420 35.6740 22|139.7450 35.6760 24|139.7400 35.6700 13|139.7435 35.6690 9|139.7500 35.6700 6|139.7480 35.6665 7|139.7445 35.6640 12|139.7480 35.6645 22|139.7520 35.6740 7|139.7440 35.6800 24|139.7470 35.6850 25|139.7520 35.6860 18|139.7560 35.6850 10|139.7600 35.6780 4|139.7650 35.6720 4|139.7670 35.6812 4|139.7650 35.6870 4|139.7700 35.6920 4
139.7730 35.6985 4|139.7780 35.6980 3|139.7780 35.6850 3|139.7850 35.6830 3|139.7900 35.6900 2|139.7900 35.6750 2|139.7840 35.6640 3|139.7770 35.6710 3|139.7580 35.6660 4|139.7600 35.6640 3|139.7570 35.6550 3|139.7570 35.6450 3|139.7470 35.6450 5|139.7400 35.6480 20|139.7330 35.6440 26|139.7270 35.6400 28|139.7390 35.6290 4|139.7360 35.6330 22|139.7440 35.6400 5
139.7280 35.6500 12|139.7220 35.6510 9|139.7100 35.6467 17|139.7030 35.6480 32|139.6990 35.6440 11|139.6900 35.6480 34|139.6880 35.6560 33|139.7160 35.6335 24|139.7240 35.6260 6|139.7100 35.6300 8|139.7000 35.6330 25|139.7750 35.6300 5|139.7830 35.6250 5|139.7920 35.6550 4|139.7830 35.6550 4|139.7760 35.6500 4|139.6900 35.7000 38|139.7000 35.7010 35|139.7200 35.7010 25|139.7260 35.6940 27|139.7700 35.6640 3|139.7630 35.6350 5|139.7340 35.6700 28|139.7330 35.6800 28|139.7280 35.6790 27|139.7400 35.6662 15|139.7385 35.6640 21|139.7365 35.6605 27|139.7430 35.6605 22|139.7345 35.6700 26|139.7475 35.6590 10"""

def terrain(bc, B):
    P, V = [], []
    for e in B:
        v = fnum(e["tags"].get("ele"))
        if v is not None and -.6 <= v < 45 and "height" not in str(e["tags"].get("ele:type")): b = e["bounds"]; P.append(proj((b["minlon"] + b["maxlon"]) / 2, (b["minlat"] + b["maxlat"]) / 2)); V.append(v)
    P, V = np.array(P), np.array(V); key = np.floor(P / 60).astype(int); _, inv = np.unique(key, axis=0, return_inverse=True); inv = inv.ravel(); cells = [np.nonzero(inv == i)[0] for i in range(inv.max() + 1)]
    Q = np.array([P[c].mean(0) for c in cells]); W = np.array([np.median(V[c]) for c in cells])
    # Drop tags that disagree with everything around them.
    D = np.hypot(*(Q[:, None] - Q[None]).transpose(2, 0, 1)); keep = [i for i in range(len(Q)) if (n := np.nonzero((D[i] < 260) & (D[i] > 0))[0]).size < 3 or abs(W[i] - np.median(W[n])) < 9]
    K = np.array([[float(x) for x in s.split()] for s in KNOWN.replace("\n", "|").split("|")]); kp = np.array([proj(a, b) for a, b, _ in K]); kv = K[:, 2]
    far = np.array([np.hypot(*(Q[keep] - p).T).min() > 90 for p in kp]); X = np.concatenate([Q[keep], kp[far]]); Y = np.concatenate([W[keep], kv[far]]); log("elevation cells", len(keep), "known places used", int(far.sum()))
    C = 32.0; k = int(C / bc.STEP); xs = bc.GX0 + C * np.arange((bc.GNX - 1) // k + 1); zs = bc.GZ0 + C * np.arange((bc.GNZ - 1) // k + 1); XX, ZZ = np.meshgrid(xs, zs); g = np.zeros(XX.size); at = np.zeros(len(X)); f = np.stack([XX.ravel(), ZZ.ravel()], 1)
    for s in (1500, 700, 330, 160, 90):                                      # successive correction
        r = Y - at
        def est(q, eps):
            out = np.zeros(len(q))
            for i in range(0, len(q), 4000): d2 = ((q[i:i + 4000, None] - X[None]) ** 2).sum(2); w = np.exp(-d2 / (2 * s * s)); out[i:i + 4000] = (w @ r) / (w.sum(1) + eps)
            return out
        e = 1e-9 if s > 1000 else .35; g += est(f, e); at += est(X, e)
    log("terrain fit, median error", round(float(np.median(np.abs(Y - at))), 2)); h = np.clip(g.reshape(XX.shape), 2.0, 42); S = .055 * C; up, lo = h.copy(), h.copy()
    for _ in range(50):
        for a, b, d in ((0, 1, 1), (1, 0, 1), (1, 1, 1.414), (1, -1, 1.414)):
            for s in (1, -1): up = np.maximum(up, np.roll(up, (s * a, s * b), (0, 1)) - S * d); lo = np.minimum(lo, np.roll(lo, (s * a, s * b), (0, 1)) + S * d)
    h = bc.gauss((up + lo) / 2, 1.6); return bc.gauss(bc.upsample(h, k), 2.5)

MINOR = [(139.7010, 35.6595, 900), (139.7020, 35.6930, 850), (139.6930, 35.6890, 600), (139.7320, 35.6625, 850), (139.7640, 35.6710, 950), (139.7720, 35.6975, 750), (139.7100, 35.6680, 700), (139.7100, 35.6470, 500), (139.7580, 35.6655, 500), (139.7440, 35.6570, 650), (139.7800, 35.6650, 600), (139.7780, 35.6840, 600), (139.7360, 35.6720, 450)]

def stage_net(bc):
    bb, land, parks = bc.load_land(); land = unary_union(land).buffer(0); L = load("land"); W = []
    for e in L:
        t = e.get("tags", {})
        if t.get("natural") != "water" or t.get("tunnel") or t.get("water") in ("reflecting_pool", "fountain"): continue
        o, i = rings(e); inn = unary_union([Polygon(r) for r in i if len(r) > 3]) if i else None
        for r in o:
            p = Polygon(r).buffer(0); p = p.difference(inn) if inn is not None else p
            if p.area > 350: W.append((p, t.get("water", "")))
    sea = bb.difference(land); H = terrain(bc, load("buildings")); HF = bc.Height(H); tidal = [w for w in W if w[1] in ("river", "canal", "basin", "bay", "lock")]; blob = unary_union([sea.buffer(4)] + [p.buffer(4) for p, _ in tidal]); water = [(sea, 0.0)]
    for p, k in W:
        g = np.array(p.exterior.coords); lo = float(np.percentile(HF(g[:, 0], g[:, 1]), 20))
        water.append((p, 0.0 if blob.intersects(p) and k != "moat" and lo < 12 else round(lo - (3.6 if k == "moat" else .7 if k in ("pond", "") else 2.5), 2)))
    allw = unary_union([p for p, _ in water]); land = land.difference(allw).buffer(0); land = unary_union([p for p in shapely.get_parts(land) if p.area > 250]); log("water bodies", len(water), "land km2 %.1f" % (land.area / 1e6))
    core = bb.buffer(-25); shapely.prepare(core); keep = unary_union([Point(*proj(a, b)).buffer(r) for a, b, r in MINOR]); shapely.prepare(keep); street, xway, lost = [], [], []
    for e in load("roads"):
        t = e["tags"]; hw = t["highway"]; ln = LineString(pts(e))
        if ln.length < .3 or t.get("motor_vehicle") in ("no", "private") or t.get("access") in ("private", "no") and hw[:8] != "motorway": continue
        P = [(g["lon"], g["lat"]) for g in e["geometry"]]; lay = int(fnum(t.get("layer")) or 0); tun = t.get("tunnel") == "yes"; br = t.get("bridge", "no") != "no"
        if hw[:8] == "motorway": xway.append(dict(id=e["id"], pts=P, link="link" in hw, lay=lay, br=br, tun=t.get("tunnel") in ("yes", "avalanche_protector"), cut=t.get("cutting") == "yes", lanes=int(fnum(t.get("lanes")) or 0), name=t.get("name", ""), ref=t.get("ref", ""), dest=t.get("destination", ""))); continue
        if tun and lay < 0: lost.append((t.get("name"), hw, ln.length)); continue              # city underpasses: their side roads carry on
        if hw in ("residential", "unclassified") and not keep.intersects(ln): continue
        if not core.contains(ln): continue
        c = bc.CLS[hw]; one = t.get("oneway") in ("yes", "-1") or t.get("junction") == "roundabout"
        if t.get("oneway") == "-1": P = P[::-1]
        n = int(fnum(t.get("lanes")) or 0) or ({0: 3, 1: 3, 2: 2, 3: 1, 4: 1, 5: 1, 6: 1}[c] if one else {0: 4, 1: 4, 2: 2, 3: 2, 4: 2, 5: 2, 6: 2}[c])
        if not one: n = max(n, 2)
        fw = min(n if one else max(1, (n + 1) // 2), 5); bw = 0 if one else fw
        street.append(dict(id=e["id"], pts=P, cls=c, fw=fw, bw=bw, one=one, br=br, order=max(1, lay) if br else 0, name=t.get("name", ""), nm=t.get("name", "") + "|", hw=hw, core=True, tun=False, lay=lay, en=t.get("name:en", "")))
    log("street ways", len(street), "km %.0f" % (sum(LineString([proj(*p) for p in w["pts"]]).length for w in street) / 1e3), "expressway ways", len(xway), "underpasses left out", len(lost), "km %.1f" % (sum(l[2] for l in lost) / 1e3))
    rail = []
    for e in L:
        t = e.get("tags", {})
        if t.get("railway") in ("rail", "light_rail", "monorail") and not t.get("tunnel") and e["type"] == "way" and t.get("service") not in ("yard", "siding", "spur"):
            rail.append(dict(id=e["id"], p=pts(e), kind=t["railway"], br=t.get("bridge", "no") != "no", lay=int(fnum(t.get("layer")) or 0), name=t.get("name", ""), emb=t.get("embankment") == "yes", cut=t.get("cutting") == "yes"))
    log("rail ways", len(rail)); parts = list(shapely.get_parts(land)); home = max(parts, key=lambda p: p.area)
    pickle.dump(dict(bb=bb, land=parts, parks=parks, manh=home, islands=[], H=H, ways=street, water=water, xway=xway, rail=rail), open(CACHE + "/a.pkl", "wb"))
