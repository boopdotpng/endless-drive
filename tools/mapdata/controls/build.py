#!/usr/bin/env python
"""Traffic lights, stop lines and road signs of the real cities, from OSM nodes snapped to the roads each city really draws.
Usage: tools/.venv/bin/python tools/mapdata/controls/build.py [city ...] [--every-signal]      (everything in parallel by default)
Run again after a city is rebuilt. Lane ids are not stored (the game matches lanes by place), so an old file still works.
Writes data/controls/<city>.bin: u32 header size, JSON header, float32 rows. Header: junctions, texts, places, counts.
 controls (22): 0-2 stop line, 3-4 direction x z, 5-7 main post, 8 arm (+ towards the left), 9-11 second post, 12 its arm, 13 half width,
   14 start s, 15 green s, 16 cycle s, 17 phase, 18 style, 19 kind (0 signal, 1 stop, 2 yield), 20 flags (1 minor, 2 main road, 4 blinks at night), 21 junction
 signs (8): 0-2 foot of the post, 3-4 direction of the traffic it faces, 5 face (index in faces, or -1 - index in texts), 6 height of centre, 7 mount
   (0 post, 1 two posts, 2 fixed to something else, 3 flat along the road)."""
import json, math, os, re, struct, sys
from collections import Counter, defaultdict
from multiprocessing import get_context
import numpy as np, shapely, shapely.ops
from PIL import Image, ImageDraw
from shapely import STRtree
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [HERE, os.path.join(HERE, "..")]
import faces, graph
from refs import RAW, kind_of
OUT = os.path.join(HERE, "..", "..", "..", "data", "controls")
ROUTES = ["pch", "keys", "endless"]
CITIES = ["manhattan", "charlotte", "miami", "valley", "dubai", "tokyo", "vegas"]
STYLE = {"manhattan": 2, "charlotte": 0, "miami": 0, "valley": 0, "vegas": 5, "dubai": 4, "tokyo": 3}       # 0 mast arm, 1 span wire, 2 New York, 3 Japan, 4 Dubai, 5 mast arm with LEDs
SPAN = {"charlotte": .4, "miami": .5}         # share of ordinary junctions that hang from a wire
CYCLE, LOST = 72.0, 4.5                       # one cycle everywhere, so greens can line up along an avenue
SPACE = {"manhattan": 190, "tokyo": 170}      # metres kept free of other lights around a minor one

def h01(x, z, k=0):
    v = math.sin(round(x) * 12.9898 + round(z) * 78.233 + k * 37.719) * 43758.5453; return v - math.floor(v)
class DSU(dict):
    def f(s, a):
        while s.setdefault(a, a) != a: s[a] = s[s[a]]; a = s[a]
        return a
    def u(s, a, b): s[s.f(a)] = s.f(b)
def axis(a, b):
    """Angle between two directions as lines, 0..90 degrees."""
    return math.degrees(math.acos(min(abs(a[0] * b[0] + a[1] * b[1]), 1)))
def rgt(d): return np.array([-d[1], d[0]])    # z points south
def v3(p, d, y=0.0): return np.array([p[0] + d[0], p[1] + y, p[2] + d[1]])

GOOD = re.compile(r"Avenue|Street|Boulevard|Drive\b|Bridge|Road|Tunnel|Airport|Downtown|Uptown|Beach|Parkway|Expressway|Freeway|Causeway|Convention|Bronx|Queens|Brooklyn|Manhattan|Staten|New Jersey|Yonkers|Albany|Boston|New Haven|Los Angeles|Ventura|Sacramento|San |Santa |Salt Lake|Reno|Las Vegas|Henderson|Columbia|Statesville|Gastonia|Winston|Charleston|Key West|Fort Lauderdale|Hollywood|Civic Center")
BAD = re.compile(r"Hospital|Hotel|Museum|University|Casino|Resort|Mall|Park Avenue Viaduct|Arena|Stadium|Rental|Ferry|Terminal|Plaza|Field|Center for|School|College", re.I)
ABBR = [("Avenue", "Ave"), ("Street", "St"), ("Boulevard", "Blvd"), ("Drive", "Dr"), ("Road", "Rd"), ("Parkway", "Pkwy"), ("Expressway", "Expwy"), ("Place", "Pl"), ("Lane", "Ln"), ("Court", "Ct"), ("Highway", "Hwy"), ("Square", "Sq"), ("Terrace", "Ter"), ("Northeast", "NE"), ("Northwest", "NW"), ("Southeast", "SE"), ("Southwest", "SW"), ("Causeway", "Cswy")]
ERA = [("Martin Luther King Jr", "Third"), ("Trump", "")]
def short(n):
    for a, b in ABBR: n = re.sub(r"\b" + a + r"\b", b, n)
    n = re.sub(r"^(North|South|East|West) (?=\S+ )", lambda m: m[1][0] + " ", n); return n.strip()

class Texts:
    """Street blades and guide signs: white on a plain colour, one channel, two bytes of atlas detail per legend."""
    def __init__(s): s.key, s.cells = {}, []
    def add(s, lines, h, bg, mount, jp=False, minw=0.0, ppm=0):
        k = (tuple(lines), h, bg)
        if k in s.key: return s.key[k]
        ppm = ppm or (190 if h < .4 else 95); fs = (.56 if len(lines) == 1 else .7 / len(lines) / 1.12) * h; F = [faces.font("j" if any(ord(c) > 0x2fff for c in t) else "c", fs * ppm * 1.39 * (.62 if jp and i else 1)) for i, t in enumerate(lines)]
        wd = max(f.getlength(t) for f, t in zip(F, lines)) / ppm; w = max(minw, min(wd + h * .55, h * 9 if h < .4 else 7.0)); im = Image.new("L", (math.ceil(w * ppm), round(h * ppm)), 0); d = ImageDraw.Draw(im); b = max(2, round(.022 * max(h, .4) * ppm))
        if h > .26: d.rounded_rectangle([b, b, im.width - 1 - b, im.height - 1 - b], im.height * .06, outline=255, width=b)
        for i, (t, f) in enumerate(zip(lines, F)):
            y = im.height * ((i + 1) / (len(lines) + 1) if len(lines) > 1 else .5); d.text((im.width / 2, y), t, font=f, fill=255, anchor="mm")
        s.key[k] = len(s.cells); s.cells.append([im, w, h, bg, mount]); return s.key[k]
    def atlas(s):
        W = 2048; x = y = row = 4; pos = {}
        for i in sorted(range(len(s.cells)), key=lambda i: (-s.cells[i][0].height, i)):
            im = s.cells[i][0]
            if im.width > W - 8: im = s.cells[i][0] = im.resize((W - 8, im.height))
            if x + im.width + 4 > W: x = 4; y += row + 4; row = 0
            pos[i] = (x, y); x += im.width + 4; row = max(row, im.height)
        H = max((y + row + 4 + 15) // 16 * 16, 16); A = Image.new("L", (W, H), 0)
        for i, p in pos.items(): A.paste(s.cells[i][0], p)
        return A, [[pos[i][0] / W, pos[i][1] / H, c[0].width / W, c[0].height / H, round(c[1], 3), c[2], c[4], *c[3]] for i, c in enumerate(s.cells)]
GRN, BLU, WHT, BRN = (0.0, .30, .17), (0.0, .16, .42), (.85, .85, .83), (.25, .13, .05)

def bake(city, every=False):
    proj = graph.projector(city); W = graph.load_ways(city, proj); G = graph.baked(city) or graph.plain(city, W); nodes = json.load(open(f"{RAW}/{city}/controls.json"))["elements"]
    faces.sys.path.insert(0, HERE); FI = {k: i for i, k in enumerate(json.load(open(OUT + "/faces.json")))}; US = city not in ("tokyo", "dubai"); T = Texts(); signs = []; tally = Counter()
    # --- OSM ways as segments, to look up class, name and limit of any lane.
    A = np.concatenate([w["xy"][:-1] for w in W]); B = np.concatenate([w["xy"][1:] for w in W]); own = np.repeat(np.arange(len(W)), [len(w["xy"]) - 1 for w in W]); D = B - A; D /= np.maximum(np.hypot(*D.T), 1e-6)[:, None]; segs = STRtree(shapely.linestrings(np.stack([A, B], 1)))
    def way(p, d, fast=False):
        c = segs.query(shapely.Point(p[0], p[2]), predicate="dwithin", distance=16); best = None
        for j in c:
            w = W[own[j]]; co = float(D[j] @ d)
            if (co if w["one"] else abs(co)) < .85: continue
            e = shapely.distance(segs.geometries[j], shapely.Point(p[0], p[2])) + (12 if (w["h"] in graph.FAST) != fast else 0)
            if best is None or e < best[0]: best = (e, w)
        return best[1] if best else None
    # --- Drives on the left? Ask the lanes.
    n = len(G.pts); real = np.nonzero(~G.link)[0]; side = 1
    firsts = [i for i in real if G.left[i] < 0 and G.len[i] > 30]; mids = np.array([G.at(i, G.len[i] / 2)[0] for i in firsts]); mt = STRtree(shapely.points(mids[:, 0], mids[:, 2])); vote = 0
    for a in range(0, len(firsts), max(len(firsts) // 700, 1)):
        d = G.at(firsts[a], G.len[firsts[a]] / 2)[1]
        for b in mt.query(shapely.Point(mids[a][0], mids[a][2]), predicate="dwithin", distance=5.5):
            if b != a and float(G.at(firsts[b], G.len[firsts[b]] / 2)[1] @ d) < -.9: vote += 1 if (mids[b] - mids[a])[[0, 2]] @ rgt(d) < 0 else -1
    if vote < 0: side = -1
    # --- Junctions: lane ends and starts joined by paths through an intersection.
    U = DSU(); src = defaultdict(list); X = defaultdict(list)
    for i in real:
        for k in G.next[i]:
            if G.link[k]: src[k].append(i)
        if G.right[i] >= 0: U.u(("e", i), ("e", int(G.right[i]))); U.u(("s", i), ("s", int(G.right[i])))
    for k, S in src.items():
        for i in S:
            for j in G.next[k]: U.u(("e", i), ("s", j))
    def groups():
        N = defaultdict(lambda: [[], []])
        for i in real:
            if G.left[i] >= 0: continue
            g = [int(i)]
            while G.right[g[-1]] >= 0 and len(g) < 9: g.append(int(G.right[g[-1]]))
            N[U.f(("e", i))][0].append(g); N[U.f(("s", i))][1].append(g)
        return N
    def crossing(In, Out):
        ds = [G.dend[g[0]] for g in In]; return any(axis(a, b) > 35 for a in ds for b in ds)
    N = groups(); cross = {k for k, (a, b) in N.items() if a and b and crossing(a, b) and max(G.v[g[0]] for g in a) < 23}
    # Two halves of a divided road are one junction.
    for i in real:
        if G.left[i] < 0 and G.len[i] < 30:
            a, b = U.f(("s", i)), U.f(("e", i))
            if a != b and ((a in cross) and (b in cross)): U.u(a, b)
    N = groups(); J = []
    for k, (In, Out) in N.items():
        if not In or not Out or not crossing(In, Out) or max(G.v[g[0]] for g in In) >= 23: continue
        ap = []
        for g in In:
            if U.f(("s", g[0])) == k and G.len[g[0]] < 45: continue          # storage between the two halves
            p = (G.end[g[0]] + G.end[g[-1]]) / 2; d = G.dend[g[len(g) // 2]]; w = way(v3(p, -d * 8), d); ap.append(dict(g=g, p=p, d=d, w=w, rank=w["rank"] if w else 4, half=np.hypot(*(G.end[g[0]] - G.end[g[-1]])[[0, 2]]) / 2 + G.w[g[0]] / 2))
        if len(ap) < 2: continue
        c = np.mean([a["p"] for a in ap] + [G.beg[g[0]] for g in Out], 0); J.append(dict(c=c, ap=ap, out=Out, sig=0, all=0))
    C = STRtree(shapely.points([j["c"][0] for j in J], [j["c"][2] for j in J])); AP = [(j, a) for j in J for a in j["ap"]]; APt = STRtree(shapely.points([a["p"][0] for _, a in AP], [a["p"][2] for _, a in AP]))
    # --- OSM nodes onto junctions and approaches.
    raw = Counter(); lone = []; walk = []
    for e in nodes:
        t = e.get("tags", {}); h = t.get("highway"); x, z = proj(e["lon"], e["lat"]); q = shapely.Point(x, z)
        light = h == "traffic_signals"; raw[h or "sign"] += 1
        if h == "crossing" and t.get("crossing") != "traffic_signals" and t.get("crossing:signals") != "yes": walk.append((x, z)); continue
        near = APt.query(q, predicate="dwithin", distance=20 if h != "crossing" else 12)
        if h in ("stop", "give_way"):
            near = [i for i in near if abs((AP[i][1]["p"][[0, 2]] - (x, z)) @ rgt(AP[i][1]["d"])) < AP[i][1]["half"] + 3.5]
            if near: a = min((AP[i] for i in near), key=lambda a: math.dist(a[1]["p"][[0, 2]], (x, z))); a[1]["osm"] = h; a[0]["all"] += t.get("stop") == "all"
            continue
        if not (light or h == "crossing"): continue
        if len(near): j = min((AP[i] for i in near), key=lambda a: math.dist(a[1]["p"][[0, 2]], (x, z)))[0]
        else:
            m = C.query_nearest(q, max_distance=26); j = J[m[0]] if len(m) else None
        if j is None: lone.append((x, z)) if light else None
        else: j["sig"] += 3 if light else 1; j["name"] = j.get("name") or ((t.get("name:ja") or t.get("name"), t.get("name:en")) if light and t.get("name") else None)
    for j in J:
        # Colour the approaches: crossing directions never share a phase. Bigger roads choose first.
        P = []
        for a in sorted(j["ap"], key=lambda a: (a["rank"], -len(a["g"]), a["p"][0])):
            for k, grp in enumerate(P):
                if all(axis(a["d"], b["d"]) <= 35 for b in grp): grp.append(a); a["ph"] = k; break
            else: a["ph"] = len(P); P.append([a])
        j["P"] = P; j["r"] = [min(a["rank"] for a in g) for g in P]; j["wide"] = [sum(len(a["g"]) for a in g) for g in P]
        j["major"] = len(P) > 1 and (j["r"][0] <= 1 and j["r"][1] <= 2 or j["r"][0] <= 2 and j["r"][1] <= 2 and j["wide"][1] >= 3 or j["r"][0] <= 2 and min(j["wide"][:2]) >= 5)
    lit = [j for j in J if j["sig"] >= 1 and len(j["P"]) > 1]; tally["signals_real"] = len(lit); space = 0 if every else SPACE.get(city, 150)
    # --- Thin: every major light stays; minor ones only where the road has been free for a while.
    lit.sort(key=lambda j: (not j["major"], sum(j["r"][:2]), -sum(j["wide"]), j["c"][0])); keep = []; grid = defaultdict(list)
    for j in lit:
        k = (int(j["c"][0] // 256), int(j["c"][2] // 256)); near = [q for a in (-1, 0, 1) for b in (-1, 0, 1) for q in grid[(k[0] + a, k[1] + b)]]
        if j["major"] or not any(math.dist(q[[0, 2]], j["c"][[0, 2]]) < space for q in near): j["on"] = True; keep.append(j); grid[k].append(j["c"])
    tally["major"] = sum(j["major"] for j in keep); tally["minor"] = len(keep) - tally["major"]; tally["thinned"] = len(lit) - len(keep)
    # --- Green wave: walk each main road from light to light and add the travel time.
    inn = {}
    for n_, j in enumerate(J):
        j["n"] = n_
        for a in j["ap"]:
            for i in a["g"]: inn[i] = (j, a)
    def ahead(i, limit=750):
        """Follow a lane straight on to the next lit junction: (junction, approach, seconds)."""
        t = 0.0
        for _ in range(40):
            nx = [k for k in G.next[i]]
            if not nx: return None
            k = max(nx, key=lambda k: float(G.dend[i] @ (G.dbeg[G.next[k][0]] if G.link[k] and G.next[k] else G.dbeg[k])))
            t += G.len[k] / max(G.v[i], 6)
            if G.link[k]:
                if not G.next[k]: return None
                t += G.len[G.next[k][0]] / max(G.v[G.next[k][0]], 6); k = G.next[k][0]
            i = k
            if i in inn and inn[i][0].get("on"): return inn[i][0], inn[i][1], t
            if t * 13 > limit: return None
    links = defaultdict(list)
    for j in keep:
        for a in j["P"][0]:
            r = ahead(a["g"][0])
            # One direction of a two-way street leads: the one heading north or east.
            if r and r[1]["ph"] == 0 and r[0] is not j and (a["w"] is None or a["w"]["one"] or a["d"][0] - a["d"][1] > 0): links[j["n"]].append((r[0]["n"], r[2])); links[r[0]["n"]].append((j["n"], -r[2]))
    for j in keep:
        if "t0" in j: continue
        j["t0"] = h01(j["c"][0], j["c"][2]) * CYCLE; todo = [j["n"]]
        while todo:
            a = todo.pop(0)
            for b, t in links[a]:
                if "t0" not in J[b]: J[b]["t0"] = J[a]["t0"] + t; todo.append(b)
    # --- Posts: beside the road ahead, scanning outwards until clear of every surface at that level.
    def place(p, d, r, lo, hi, gap=.55, back=(0.0,)):
        P = np.array([v3(p, d * b + r * s) for b in back for s in np.arange(lo, hi, .5)]); ok = G.clear(P, gap); return P[ok.argmax()] if ok.any() else None
    sign = lambda p, d, name, h=None, m=0: signs.append([*p, *d, FI[name] if isinstance(name, str) else -1 - name, h if h is not None else HM[name] if isinstance(name, str) else T.cells[name][4], m])
    HM = {k: v[6] for k, v in json.load(open(OUT + "/faces.json")).items()}; rows = []; seen = {}
    blade = lambda n, h=.23: T.add([short(n)], h, GRN if city != "dubai" else BLU, 2.9)
    def near_sign(kind, p, r):
        k = (kind, int(p[0] // r), int(p[2] // r))
        if any(math.dist(q[[0, 2]], p[[0, 2]]) < r for a in (-1, 0, 1) for b in (-1, 0, 1) for q in seen.get((kind, k[1] + a, k[2] + b), [])): return True
        seen.setdefault(k, []).append(p); return False
    names = lambda j, a: next((b["w"]["t"].get("name:en") or b["w"]["t"]["name"] for b in j["ap"] if b["ph"] != a["ph"] and b["w"] and b["w"]["t"].get("name") and (US or b["w"]["t"].get("name:en"))), None)
    for j in J:
        on = j.get("on"); P = j["P"]; c = j["c"]
        if len(P) < 2: continue
        style = STYLE[city]; u = h01(c[0], c[2], 3); style = 1 if u < SPAN.get(city, 0) and not (j["major"] and j["r"][0] < 2) and max(j["wide"]) < 7 else style
        if on:
            k = min(len(P), 4); small = {2: 17.0, 3: 12.0, 4: 10.0}[k] + (5 if j["r"][1] <= 2 and k == 2 else 0); green = [CYCLE - LOST * k - small * (k - 1)] + [small] * (k - 1); start = [j["t0"] + sum(green[:i]) + LOST * i for i in range(k)]
        for a in j["ap"]:
            d, p, r = a["d"], a["p"], rgt(a["d"]) * side; ph = a["ph"]; kind = 0; flags = (0 if j["major"] else 1) | (2 if ph == 0 else 0)
            if not on:
                stop = a.get("osm") == "stop" or (j["sig"] > 0 and ph > 0) or bool(j["all"] and a.get("osm")); give = a.get("osm") == "give_way"
                if not (stop or give): continue
                if j["sig"] > 0 and ph == 0: continue
                kind = 1 if stop else 2; q = place(p, d, r, a["half"] + .3, a["half"] + 7, .4, (0, -1.5, -3)); rows.append([*p, *d, *(q if q is not None else p), 0, *p, 0, a["half"], 0, 0, CYCLE, ph, style, kind, flags, j["n"]]); tally["stop" if stop else "yield"] += 1
                if q is None: continue
                sign(q, d, {(1, 1): "stop", (1, 0): "ae_stop" if city == "dubai" else "jp_stop", (0, 1): "yield", (0, 0): "ae_yield" if city == "dubai" else "jp_yield"}[(int(stop), int(US))])
                if US and stop and j["all"]: sign(q, d, "all_way", None, 2)
                n = names(j, a); own_n = a["w"]["t"].get("name") if a["w"] else None
                if US and stop and h01(p[0], p[2], 5) < (.35 if city == "manhattan" else .7):
                    if n: sign(q, d, blade(n), 2.96, 2)
                    if own_n: sign(q, rgt(d), blade(own_n), 3.2, 2)
                continue
            if ph >= 4: continue
            # Straight ahead there is an exit whose kerb carries the post; at a T it stands across the junction.
            best = max(j["out"], key=lambda g: float(G.dbeg[g[0]] @ d) - (0 if math.dist(G.beg[g[0]][[0, 2]], p[[0, 2]]) > 6 else 9)); far = None
            if float(G.dbeg[best[0]] @ d) > .8 and float((G.beg[best[0]] - p)[[0, 2]] @ d) > 4: e = G.beg[best[-1 if side > 0 else 0]]; far = place(e, d, r, G.w[best[0]] / 2 + .3, 15, .6, (0, 1.5, 3, 5)); f0 = v3(p, d * float((e - p)[[0, 2]] @ d), e[1] - p[1])
            else:
                f0 = v3(p, d * (2 * max(float((c - p)[[0, 2]] @ d), 5))); far = None
                for ex in np.arange(0, 16, 1.0):
                    q = v3(f0, d * ex + r * min(a["half"], 3))
                    if G.clear([q], .8)[0]: far = q; f0 = v3(f0, d * ex); break
            if far is not None and float((far - p)[[0, 2]] @ r) < a["half"] * .5:      # the road bends away: stand on this road's own line instead
                g0 = v3(p, d * float((far - p)[[0, 2]] @ d)); q = place(g0, d, r, a["half"] + .4, a["half"] + 14, .6, (0, 2, 4, -2)); far, f0 = (q, g0) if q is not None else (None, f0)
            if far is None: far = place(p, d, r, a["half"] + .4, a["half"] + 9, .5, (0, -1.5, -3)); f0 = p
            if far is None: tally["no_post"] += 1; far = v3(p, r * (a["half"] + 1)); f0 = p
            lat = float((far - f0)[[0, 2]] @ r); reach = lat - (-a["half"] * .35 if len(a["g"]) > 1 else 0); arm = min(max(reach, 3.0), 4.6 if style == 2 else 15.0 if style != 3 else 9.0) * side
            # Wide roads and wires get a second post on the other side.
            two, arm2 = far, 0.0
            if style == 1 or len(a["g"]) >= 3 or style == 4:
                l0 = min((g for g in j["out"]), key=lambda g: math.dist(G.beg[g[0]][[0, 2]], f0[[0, 2]])) if style != 1 else None; q = place(f0, d, -r, a["half"] + (.5 if style != 1 else 1.0), 26, .6, (0, 1.5, 3, -1.5))
                if q is not None: two = q; arm2 = -4.2 * side if style == 2 else -.01
                elif style == 1: style = 0
            if not j["major"]: flags |= 4
            n = names(j, a); rows.append([*p, *d, *far, arm, *two, arm2, a["half"], start[ph] % CYCLE, green[ph], CYCLE, ph, style, 0, flags, j["n"]]); tally["approaches"] += 1
            jn = j.get("name")
            if city == "tokyo":
                if jn and ph < 2: jt = [jn[0]] + ([jn[1]] if jn[1] else []); sign(v3(far, -r * min(abs(arm) * .45, 2.4) - d * .1), d, T.add(jt, .55, WHT, 5.3, jp=True), 5.35, 2)
            elif n: sign(v3(far, -r * (min(abs(arm) * .5, 2.2) if style in (0, 4, 5) else .1) - d * .12), d, blade(n, .3 if style in (0, 5) else .23) if city != "dubai" else blade(n, .34), 5.45 if style in (0, 5) else 5.75 if style == 4 else 3.3, 2)
            # One-way cross streets get their arrow under the lights.
            o = next((b for b in j["ap"] if b["ph"] != ph and b["w"] and b["w"]["one"] and b["rank"] > 0), None)
            if o and h01(p[0], p[2], 7) < .6 and city != "dubai" and not any(b["ph"] == o["ph"] and b["d"] @ o["d"] < -.5 for b in j["ap"]): s = "r" if float(o["d"] @ rgt(d)) > 0 else "l"; sign(v3(far, -d * .14), d, ("one_way_" if US else "jp_oneway_") + s, 2.5, 2)
    if lone:
        t_ = STRtree(shapely.linestrings(np.concatenate([G.pts[i][:, [0, 2]] for i in real]), indices=np.repeat(np.arange(len(real)), [len(G.pts[i]) for i in real]))); tally["signal_nodes_off_map"] = len(lone) - len(np.unique(t_.query(shapely.points(lone), predicate="dwithin", distance=9)[0])); tally["signal_nodes_no_crossing"] = len(lone) - tally["signal_nodes_off_map"]
    # --- Along the road.
    outer = [int(i) for i in real if (G.right[i] if side > 0 else G.left[i]) < 0 and G.len[i] > 25]; outer.sort(key=lambda i: -G.len[i])
    def beside(i, t, gap=.45, far=8):
        p, d = G.at(i, t); return place(p, d, rgt(d) * side, G.w[i] / 2 + .3, G.w[i] / 2 + far, gap), d, p
    def put(kind, i, t, r, name, h=None, m=0, gap=.45, far=8):
        q, d, p = beside(i, t, gap, far)
        if q is None or near_sign(kind, q, r): return None
        sign(q, d, name, h, m); tally["route marker" if kind.startswith("route") else kind] += 1; return q
    for i in outer:
        L = G.len[i]; p, d = G.at(i, L * .4); fast = G.v[i] >= 23; w = way(p, d, fast)
        if not w: continue
        t = w["t"]; mph = re.match(r"\d+", t.get("maxspeed", "")); q = h01(p[0], p[2], 11)
        if mph and L > 55 and w["rank"] <= 4:
            v = int(mph[0])
            if US: v = int(round(v / 5) * 5); v = min(v, 65 if city == "vegas" else 55); v = max(v, 30) if city == "manhattan" and w["rank"] > 0 else v; nm = "speed_%d" % v
            else: nm = ("ae_kmh_%d" if city == "dubai" else "kmh_%d") % v
            if nm in FI: put("speed limit", i, min(L * .4, 90), 420 if w["rank"] < 3 else 600, nm, 2.45 if not fast else 2.6)
        R = kind_of(city, t.get("ref"))
        if R and L > 70 and w["rank"] <= 2 and not w["h"].endswith("_link"):
            k = "%s_%s" % R[0]
            if k in FI: put("route marker " + k, i, min(L * .62, 140), 900, k)
        if not fast and L > 60 and w["rank"] in (2, 3, 4) and q < .5 and city != "valley": put("no parking", i, L * (.3 + .4 * q), 170, ("no_parking" if q < .3 else "no_standing") if US else "jp_noparking")
        if w["rank"] >= 4 and L > 90 and q > .93: put("school", i, L * .3, 900, "school" if US else "jp_ped" if city == "tokyo" else "ae_ped")
        if w["rank"] in (2, 3) and L > 90 and q > .96: put("road work", i, L * .5, 1500, ("road_work" if q > .98 else "workers") if US else "jp_work" if city == "tokyo" else "workers")
        if fast and US and G.beg[i][1] - 0 > 0 and L > 200 and city == "charlotte" and q > .5: put("bridge ices", i, 60, 1200, "bridge_ices")
        # Dead ends: the only way on is back.
        ex = [y for k in G.next[i] for y in (G.next[k] if G.link[k] else [k])]
        if US and w["rank"] >= 4 and 50 < L < 320 and ex and all(float(G.dbeg[y] @ G.dend[i]) < -.8 and math.dist(G.beg[y][[0, 2]], G.end[i][[0, 2]]) < 9 for y in ex): put("dead end", i, 14, 60, "dead_end")
        # Bends: a warning ahead, chevrons round the outside of the tight ones.
        if w["rank"] <= 4 and L > 60:
            s = np.arange(0, L, 4.0); Q = [G.at(i, x) for x in s]; dd = np.array([x[1] for x in Q]); turn = np.arctan2(dd[:-1, 0] * dd[1:, 1] - dd[:-1, 1] * dd[1:, 0], (dd[:-1] * dd[1:]).sum(1)); k5 = np.convolve(turn, np.ones(5) / 20, "same") if len(turn) > 5 else turn / 4
            lim = 1 / (320 if fast else 95); m = int(np.abs(k5).argmax()) if len(k5) else 0
            if len(k5) > 8 and abs(k5[m]) > lim and s[m] > 25 and abs(turn[max(m - 8, 0):m + 9].sum()) > (.45 if city == "valley" or fast else .8):
                rt = k5[m] > 0; a = m
                while a > 0 and abs(k5[a]) > lim * .6: a -= 1
                R0 = 1 / abs(k5[m]); adv = int(max(15, min(50, math.sqrt(2.2 * R0) * 2.237 // 5 * 5))); pre = "" if US else "jp_" if city == "tokyo" else "ae_"
                hard = abs(turn[max(a, 0):m + 6].sum()) > 1.2 and R0 < 30
                z = put("curve", i, max(s[a] - (70 if fast else 30), 4), 130 if city == "valley" else 260, (pre + "turn_" if hard and US else pre + "curve_") + ("r" if rt else "l"))
                if z is not None and US: sign(z, Q[max(a - 7, 0)][1] if not fast else G.at(i, max(s[a] - 70, 4))[1], "adv_%d" % adv, None, 2)
                if US and z is not None and R0 < (150 if fast else 45):
                    # Outside of the bend: on the right for a left turn, across the road for a right turn.
                    for x in np.arange(s[a], min(s[min(m + (m - a), len(s) - 1)] + 4, L), max(R0 * .4, 9)):
                        p1, d1 = G.at(i, x); o = -rgt(d1) if rt else rgt(d1); z = place(p1, d1, o, G.w[i] / 2 + .4, 9.5, .45)
                        if z is not None and not near_sign("chevron", z, 5): sign(z, d1, "chevron_" + ("r" if rt else "l")); tally["chevron"] += 1
    # Merges and freeway exits.
    if US:
        for k, (In, Out) in N.items():
            if len(In) >= 2 and len(Out) == 1 and max(G.v[g[0]] for g in In) >= 23:
                g = max(In, key=lambda g: (G.v[g[0]], len(g))); put("merge", g[-1], max(G.len[g[-1]] - 80, 5), 260, "merge")
        O = [int(i) for i in outer if G.v[i] >= 23]; Ot = STRtree(shapely.linestrings(np.concatenate([G.pts[i][:, [0, 2]] for i in O]), indices=np.repeat(np.arange(len(O)), [len(G.pts[i]) for i in O]))) if O else None
        for w in W:
            t = w["t"]
            if not O or not w["h"].endswith("_link") or "destination" not in t: continue
            to = [short(x) for x in t["destination"].split(";") if GOOD.search(x) and not BAD.search(x)][:2]; rf = kind_of(city, re.sub(r" (North|South|East|West|Inner|Outer|Toll|BUS|EXPR)\b", "", t.get("destination:ref", "")))[:2]
            if not to: continue
            c = [b for b in Ot.query(shapely.Point(*w["xy"][0]), predicate="dwithin", distance=9)]
            c = [b for b in c if G.at(O[b], G.len[O[b]] / 2)[1] @ (w["xy"][1] - w["xy"][0]) > 0]
            if not c: continue
            i = O[c[0]]; g = shapely.LineString(G.pts[i][:, [0, 2]]); at = g.project(shapely.Point(*w["xy"][0])); ex = t.get("junction:ref", ""); L = (["EXIT " + ex] if ex else []) + to
            q = put("guide", i, max(at - 45, 8), 60, T.add(L, .62 * len(L) + .5, GRN, 3.5, minw=2.6), None, 1, .7, 12)
            if q is None: continue
            tt = G.at(i, max(at - 45, 8))[1]
            for m, x in enumerate(rf):
                if "%s_%s" % x in FI: sign(v3(q, rgt(tt) * (m - (len(rf) - 1) / 2) * .8 - tt * .05), tt, "%s_%s" % x, 3.5 + .31 * len(L) + .7, 2)
            put("exit", i, at + 6, 40, "exit")
    # Zebra crossings away from the lights.
    if walk:
        q = np.array(walk); slow = [i for i in outer if G.v[i] < 23]; St = STRtree(shapely.linestrings(np.concatenate([G.pts[i][:, [0, 2]] for i in slow]), indices=np.repeat(np.arange(len(slow)), [len(G.pts[i]) for i in slow])))
        for a, b in zip(*St.query(shapely.points(q), predicate="dwithin", distance=4)):
            i = slow[b]; at = St.geometries[b].project(shapely.Point(*q[a])); p, d = G.at(i, at)
            if 12 < at < G.len[i] - 12 and (way(p, d) or {"rank": 9})["rank"] <= 3 and C.query(shapely.Point(*q[a]), predicate="dwithin", distance=30).size == 0: put("crossing", i, at - 4, 260, "ped" if US else "jp_ped" if city == "tokyo" else "ae_ped")
    # --- Write.
    top = sorted(keep, key=lambda j: (not j["major"], -sum(j["wide"])))[:40]; big = [min(j["P"][0], key=lambda a: a["p"][0]) for j in top]
    return write(city, rows, signs, T, source=G.source, side=side, counts=dict(tally), raw=dict(raw), places=[[round(float(x), 1) for x in (*a["p"], *a["d"])] for a in big])

def write(city, rows, signs, T, **more):
    C_, S_ = np.array(rows, "<f4").reshape(-1, 22), np.array(signs, "<f4").reshape(-1, 8); im, cells = T.atlas(); im.save(f"{OUT}/{city}_text.tmp", "PNG"); os.replace(f"{OUT}/{city}_text.tmp", f"{OUT}/{city}_text.dat")
    b = json.dumps(dict(city=city, controls=len(C_), signs=len(S_), texts=cells, faces=list(json.load(open(OUT + "/faces.json"))), attribution="Map data (c) OpenStreetMap contributors, ODbL 1.0", **more), separators=(",", ":")).encode(); b += b" " * (-len(b) % 4)
    with open(f"{OUT}/{city}.tmp", "wb") as f: f.write(struct.pack("<I", len(b)) + b + C_.tobytes() + S_.tobytes())
    os.replace(f"{OUT}/{city}.tmp", f"{OUT}/{city}.bin"); return f"{city}: {more}"[:900] + f", controls {len(C_)}, signs {len(S_)}, legends {len(cells)} {im.size}, {os.path.getsize(f'{OUT}/{city}.bin') // 1024} kB"

def endless(_):
    """Legends for the generated worlds: made-up streets and destinations. The header lists which index is which."""
    T = Texts(); H = {"blades": [T.add([n], .23, GRN, 2.9) for n in ("Mercer St", "Orchid Ave", "Harbor Blvd", "7th St", "12th St", "Lantern Way", "Canal St", "Meridian Ave", "Glass St", "Union Ave", "Night Market Ln", "Halcyon Dr", "Foundry St", "Bay St", "Observatory Rd", "Violet Ave")],
        "guides": [T.add(t, .62 * len(t) + .5, GRN, 3.5, minw=2.8) for t in (["EXIT 14", "Harbor Blvd"], ["EXIT 22", "Downtown", "Canal St"], ["EXIT 31", "Observatory Rd"], ["EXIT 40", "Old Town", "Bay St"], ["EXIT 47", "Airport"], ["EXIT 58", "Refinery Rd"], ["Downtown   4", "Bay Bridge   11"], ["Harbor District   7", "Canyon Pass   26"], ["EXIT 63", "Union Ave", "Stadium"], ["REST AREA", "1 MILE"])]}
    return write("endless", [], [], T, source="made up", side=1, counts={}, names=H)

def route(name):
    """Scenic routes: lights that OSM has on the road (as slow amber beacons, because the route has no cross traffic), and real speed limits."""
    import build_route as br
    d = os.path.join(graph.ROOT, "data", "routes", name); M = json.load(open(d + "/route.json")); f = open(d + "/route.bin", "rb"); n = struct.unpack("<II", f.read(8))[1]; xyz = np.frombuffer(f.read(n * 12), "<i4").reshape(-1, 3) * .001; f.read(n * 8); shl = np.frombuffer(f.read(n), "u1") * .1; shr = np.frombuffer(f.read(n), "u1") * .1; fl = np.frombuffer(f.read(n), "u1")
    cfg = json.load(open(os.path.join(HERE, "..", *(("keys", "config.json") if name == "keys" else ("routes", name + ".json"))))); P = br.Proj(cfg["origin"]); line = shapely.LineString(xyz[:, [0, 2]]); FI = {k: i for i, k in enumerate(json.load(open(OUT + "/faces.json")))}; rows, signs, tally, T = [], [], Counter(), Texts()
    def spot(i, way, out=.35):
        a, b = xyz[max(i - 1, 0)], xyz[min(i + 1, n - 1)]; t = (b - a)[[0, 2]] * way; t /= np.hypot(*t); return v3(xyz[i], rgt(t) * (M["half"] + out)), t
    st = lambda lat, lon: line.project(shapely.Point(*map(float, P.fwd(lat, lon))))
    if name == "keys":
        S = []
        for e in json.load(open(f"{RAW}/keys/controls.json"))["elements"]:
            q = shapely.Point(*map(float, P.fwd(e["lat"], e["lon"])))
            if e.get("tags", {}).get("highway") == "traffic_signals" and line.distance(q) < 22: S.append(line.project(q))
        S = sorted(S); tally["signal_nodes"] = len(S); C = [s for i, s in enumerate(S) if i == 0 or s - S[i - 1] > 60]; tally["signals_real"] = len(C); last = -1e9
        for s in C:
            if s - last < 500: tally["thinned"] += 1; continue
            last = s; tally["kept_as_beacons"] += 1; i = min(int(np.abs(np.arange(n) * M["step"] - s).argmin()), n - 1)
            for way in (1, -1): q, t = spot(i, way, 1.2); far = spot(i, way, -2 * M["half"] - 1.2)[0]; rows.append([*xyz[i], *t, *q, 6.5, *far, 0, M["half"], 0, 1, CYCLE, 0, 0, 0, 1 | 2 | 16, len(rows) // 2])
    ways = [e for e in json.load(open(os.path.join(RAW, "keys/route.json" if name == "keys" else name + ".json")))["elements"] if "maxspeed" in e.get("tags", {}) and e.get("geometry")]; lim = np.zeros(n, int)
    for e in ways:
        a = np.array([P.fwd(p["lat"], p["lon"]) for p in e["geometry"]], float)
        if max(line.distance(shapely.Point(*p)) for p in a) > 25: continue
        lo, hi = sorted(line.project(shapely.Point(*p)) for p in (a[0], a[-1])); lim[int(lo / M["step"]):int(hi / M["step"]) + 1] = int(re.match(r"\d+", e["tags"]["maxspeed"])[0])
    for way in (1, -1):
        last, at = 0, -1e9
        for i in range(60, n - 60) if way > 0 else range(n - 60, 60, -1):
            v = min(int(lim[i]), 55)
            if v and (v != last or abs(i * M["step"] - at) > 5200) and abs(i * M["step"] - at) > 700 and not fl[i] & 4 and "speed_%d" % v in FI: q, t = spot(i, way); signs.append([*q, *t, FI["speed_%d" % v], 2.45, 0]); tally["speed limit"] += 1; last, at = v, i * M["step"]
    return write(name, rows, signs, T, source="route", side=1, counts=dict(tally))

def job(a):
    import time, traceback; t = time.time()
    try: return (endless(0) if a[0] == "endless" else route(a[0]) if a[0] in ROUTES else bake(*a)) + ", %.0f s" % (time.time() - t)
    except Exception: return a[0] + " FAILED\n" + traceback.format_exc()
if __name__ == "__main__":
    names = [a for a in sys.argv[1:] if not a.startswith("--")] or CITIES + ROUTES
    with get_context("spawn").Pool(min(len(names), 7)) as p:
        for r in p.imap_unordered(job, [(n, "--every-signal" in sys.argv) for n in names]): print(r, flush=True)
