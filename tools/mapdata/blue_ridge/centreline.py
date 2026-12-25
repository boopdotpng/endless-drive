#!/usr/bin/env python
"""Order the OSM ways into one north to south centreline, Rockfish Gap to US 441.
Writes raw/blue_ridge_line.json: points [lat, lon, m from start], spans [[first, last, kind, name, evidence]].
Tunnels mapped under their own name are absent from the source query, so they show up as gaps; a gap is only
called a tunnel when its milepost and length both match the National Park Service list."""
import heapq, json, math, os
from collections import defaultdict
HERE = os.path.dirname(os.path.abspath(__file__))
RAW = os.path.join(HERE, "..", "raw")
MILE = 1609.344
OFFICIAL_MILES = 469.1
# nps.gov/blri/planyourvisit/tunnel-heights.htm: milepost, name, feet
NPS = [(53.1, "Bluff Mountain", 630), (333.1, "Little Switzerland", 575), (336.8, "Wildacres", 350), (344.5, "Twin Tunnel North", 350),
       (344.7, "Twin Tunnel South", 407), (349.0, "Rough Ridge", 182), (364.4, "Craggy Pinnacle", 246), (365.5, "Craggy Flats", 403),
       (374.4, "Tanbark Ridge", 843), (397.1, "Grassy Knob", 802), (399.1, "Pine Mountain", 1462), (400.9, "Ferrin Knob 1", 605),
       (401.3, "Ferrin Knob 2", 457), (401.5, "Ferrin Knob 3", 402), (403.0, "Young Pisgah Ridge", 418), (404.0, "Fork Mountain", 392),
       (406.9, "Little Pisgah Ridge", 583), (407.3, "Buck Spring", 468), (410.1, "Frying Pan", 582), (422.1, "Devil's Courthouse", 721),
       (439.7, "Pinnacle Ridge", 859), (458.8, "Lickstone Ridge", 406), (459.3, "Bunches Bald", 290), (461.2, "Big Witch", 353),
       (465.6, "Rattlesnake Mountain", 415), (466.2, "Sherrill Cove", 590)]


def dist(a, b):
    """Ellipsoidal metres for short hops."""
    p = math.radians((a[0] + b[0]) / 2)
    e2 = 0.00669438
    w = math.sqrt(1 - e2 * math.sin(p) ** 2)
    m, n = 6378137 * (1 - e2) / w ** 3, 6378137 / w
    return math.hypot(math.radians(a[0] - b[0]) * m, math.radians(a[1] - b[1]) * n * math.cos(p))


def main():
    ways = [e for e in json.load(open(os.path.join(RAW, "blue_ridge.json")))["elements"] if e.get("geometry")]
    key = lambda p: (round(p["lat"], 7), round(p["lon"], 7))
    g, both = defaultdict(list), defaultdict(set)
    for e in ways:
        t = e["tags"]
        kind = "tunnel" if t.get("tunnel") == "yes" else "bridge" if t.get("bridge") == "yes" else "road"
        tag = (kind, t.get("bridge:name", ""), e["id"])
        q = [key(p) for p in e["geometry"]]
        for a, b in zip(q, q[1:]):
            d = dist(a, b)
            g[a].append((b, d, tag)); both[a].add(b); both[b].add(a)
            if t.get("oneway") != "yes":
                g[b].append((a, d, tag))
    # Join pieces: every loose end to the loose ends of other pieces within 1.6 km, at a cost that favours real road.
    comp, k = {}, 0
    for n in both:
        if n in comp:
            continue
        k += 1
        stack = [n]
        while stack:
            q = stack.pop()
            if q in comp:
                continue
            comp[q] = k
            stack += both[q]
    ends = [n for n in both if len(both[n]) == 1]
    for a in ends:
        for b in ends:
            if comp[a] != comp[b] and dist(a, b) < 1600:
                g[a].append((b, dist(a, b) * 6, ("gap", "", 0)))
    start, goal = max(ends), min(ends, key=lambda n: n[1])
    best, prev, heap = {start: 0.0}, {}, [(0.0, start)]
    while heap:
        d, n = heapq.heappop(heap)
        if n == goal:
            break
        if d > best[n]:
            continue
        for m, w, tag in g[n]:
            if d + w < best.get(m, 1e18):
                best[m] = d + w
                prev[m] = (n, tag)
                heapq.heappush(heap, (d + w, m))
    path, tags, n = [goal], [], goal
    while n != start:
        n, t = prev[n]
        path.append(n); tags.append(t)
    path.reverse(); tags.reverse()
    detour = os.path.join(RAW, "blue_ridge_gap.json")
    fill = json.load(open(detour)) if os.path.exists(detour) else None
    pts, kinds = [path[0]], []
    for i, t in enumerate(tags):
        a, b = path[i], path[i + 1]
        if t[0] == "gap":
            if dist(a, b) > 600:
                for q in (fill or []):
                    pts.append(tuple(q)); kinds.append(("inferred", "", 0))
                kinds.append(("inferred", "", 0)); pts.append(b)
                print("open gap %.0f m from %s to %s%s" % (dist(a, b), a, b, " (filled from terrain)" if fill else ""))
                continue
            # Leave and arrive along the road on either side.
            back = path[max(i - 3, 0)]; ahead = path[min(i + 4, len(path) - 1)]
            c = math.cos(math.radians(a[0]))
            L = dist(a, b) / 111195
            def unit(p, q):
                v = (q[0] - p[0], (q[1] - p[1]) * c); s = math.hypot(*v); return (v[0] / s * L, v[1] / s * L / c)
            ta, tb = unit(back, a), unit(b, ahead)
            for j in range(1, 12):
                s = j / 12
                h = (2*s**3 - 3*s**2 + 1, s**3 - 2*s**2 + s, 3*s**2 - 2*s**3, s**3 - s**2)
                pts.append(tuple(h[0]*a[q] + h[1]*ta[q] + h[2]*b[q] + h[3]*tb[q] for q in (0, 1))); kinds.append(t)
        pts.append(b); kinds.append(t)
    s = [0.0]
    for a, b in zip(pts, pts[1:]):
        s.append(s[-1] + dist(a, b))
    spans, i = [], 0
    while i < len(kinds):
        j = i
        while j + 1 < len(kinds) and kinds[j + 1][0] == kinds[i][0] and (kinds[i][0] in ("road", "gap", "inferred", "bridge") or kinds[j + 1][2] == kinds[i][2]):
            j += 1
        if kinds[i][0] != "road":
            spans.append([i, j + 1, kinds[i][0], next((q[1] for q in kinds[i:j + 1] if q[1]), ""), "osm"])
        i = j + 1
    total = s[-1]
    k = OFFICIAL_MILES * MILE / total
    used = set()
    print("length %.2f km = %.2f mi, official %.1f mi (%+.2f %%)" % (total / 1000, total / MILE, OFFICIAL_MILES, (total / MILE / OFFICIAL_MILES - 1) * 100))
    # Tunnel openings, matched one to one with the published list.
    for sp in spans:
        if sp[2] not in ("tunnel", "gap"):
            continue
        L, mp = s[sp[1]] - s[sp[0]], (s[sp[0]] + s[sp[1]]) / 2 * k / MILE
        c = [(abs(mp - m) + abs(L - ft * 0.3048) / 60, m, nm, ft) for m, nm, ft in NPS if nm not in used and abs(m - mp) < 1.6]
        c = min(c) if c else None
        ok = c and abs(L - c[3] * 0.3048) < 0.35 * max(c[3] * 0.3048, 60) + 15
        if ok:
            used.add(c[2]); sp[3] = c[2]
            if sp[2] == "gap":
                sp[2], sp[4] = "tunnel", "gap matches NPS milepost and length"
        elif sp[2] == "gap":
            sp[2] = "closed_gap"
        print("  %-10s mp %6.1f  %4.0f m  %s" % (sp[2], mp, L, "%s: NPS mp %.1f, %.0f m  [%s]" % (c[2], c[1], c[3] * 0.3048, sp[4]) if ok else "no match %s" % (c,)))
    print("tunnels placed %d of %d, missing %s" % (len(used), len(NPS), [q[1] for q in NPS if q[1] not in used]))
    print("bridges %d, %.1f km" % (sum(q[2] == "bridge" for q in spans), sum(s[q[1]] - s[q[0]] for q in spans if q[2] == "bridge") / 1000))
    for q in sorted((q for q in spans if q[2] == "bridge"), key=lambda q: s[q[0]] - s[q[1]])[:14]:
        print("  bridge %4.0f m  mp %.1f  %s %s" % (s[q[1]] - s[q[0]], s[q[0]] * k / MILE, q[3], pts[q[0]]))
    json.dump({"points": [[round(p[0], 8), round(p[1], 8), round(d, 2)] for p, d in zip(pts, s)], "spans": spans, "mile_scale": k},
              open(os.path.join(RAW, "blue_ridge_line.json"), "w"))


main()
