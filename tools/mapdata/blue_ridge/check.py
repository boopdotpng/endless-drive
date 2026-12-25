#!/usr/bin/env python
"""List every stretch where the road profile leaves the mapped ground by more than 8 m, and plot map + profile to shots/."""
import json, os, sys
import numpy as np
from PIL import Image, ImageDraw
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, os.path.join(HERE, ".."))
import build_route as br
d = np.load(os.path.join(HERE, "..", "raw", "br_plan.npz"))
m = json.load(open(os.path.join(HERE, "..", "..", "..", "data", "routes", "blue_ridge", "route.json")))
k = np.array(m["miles"]); mile = lambda i: np.interp(i, k[:, 0], k[:, 1])
b, t = d["bridge"] > 0, d["tunnel"] > 0
o = np.where(b | t, 0, d["dem"] - d["Y"])
for a, c in br.runs(br.fill_runs(np.abs(o) > 8, 10, 1)):
    s = slice(max(a - 15, 0), c + 15)
    print("mp %.1f %4d m, ground %+.0f m %s%s" % (mile((a + c) / 2), (c - a + 1) * 3, o[a:c + 1][np.abs(o[a:c + 1]).argmax()], "by a bridge " if b[s].any() else "", "by a tunnel" if t[s].any() else ""))
W, H = 1600, 900
im = Image.new("RGB", (W, H), (14, 16, 24)); q = ImageDraw.Draw(im)
P = d["P"][::40]; lo, hi = P.min(0), P.max(0); s = min((W - 80) / (hi - lo)[0], 560 / (hi - lo)[1])
xy = lambda p: tuple((40 + (p - lo) * s).tolist())
q.line([xy(p) for p in P], fill=(120, 190, 255), width=2)
for a, l in m["places"].items():
    x, y = xy(d["P"][l]); q.ellipse([x - 3, y - 3, x + 3, y + 3], fill=(255, 170, 60)); q.text((x + 6, y - 5), a, fill=(230, 230, 230))
Y = d["Y"][::160]; X = np.linspace(40, W - 40, len(Y)); y = H - 20 - Y / 1850 * 260
q.line(list(zip(X.tolist(), y.tolist())), fill=(160, 220, 140), width=2)
for e in (0, 500, 1000, 1500): q.line([40, H - 20 - e / 1850 * 260, W - 40, H - 20 - e / 1850 * 260], fill=(50, 55, 70)); q.text((4, H - 26 - e / 1850 * 260), str(e), fill=(150, 150, 150))
im.save(os.path.join(HERE, "..", "..", "..", "shots", "br_route.png"))
