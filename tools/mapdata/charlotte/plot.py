"""Debug plots of the baked graph and building heights: /tmp/endless-drive-charlotte/{graph,heights}.png"""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [HERE, os.path.join(HERE, "..")]
os.environ["CITY"] = "charlotte"
import numpy as np, pickle
from PIL import Image, ImageDraw
import build_city as bc
C = "/tmp/endless-drive-charlotte"
D = pickle.load(open(C + "/c.pkl", "rb")); S = pickle.load(open(C + "/solids.pkl", "rb"))
W, H, K = 2700, 2560, .5
def px(x, z): return ((x + 2700) * K, (z + 2560) * K)
def ramp(v): return tuple(int(255 * c) for c in np.clip([1.5 - abs(4 * v - 3), 1.5 - abs(4 * v - 2), 1.5 - abs(4 * v - 1)], 0, 1))
im = Image.new("RGB", (W, H), (12, 12, 16)); d = ImageDraw.Draw(im)
for b in S["solids"]:
    if b["g"].geom_type != "Polygon": continue
    c = {"osm": (60, 60, 75), "osm_levels": (50, 75, 60), "corrected": (150, 60, 110), "estimated": (30, 30, 38)}[b["src"]]
    d.polygon([px(*p) for p in b["g"].exterior.coords], fill=c)
X, y, h = D["X"], D["y"], D["h"]
for w in sorted(D["ways"], key=lambda w: w["order"]):
    s = w["s"]
    for a, b in zip(s, s[1:]):
        d.line([px(*X[a]), px(*X[b])], fill=ramp((y[a] - 15) / 45) , width=4 if w["cls"] in (0, 5) else 2)
        if h[a] > .5: d.point(px(*X[a]), fill=(255, 255, 255))
for w in D["lost"]: d.line([px(*bc.proj(*q)) for q in w["pts"]], fill=(255, 0, 60), width=3)
im.save(C + "/graph.png")
im = Image.new("RGB", (W, H), (0, 0, 0)); d = ImageDraw.Draw(im)
for b in sorted(S["solids"], key=lambda b: b["h"]):
    if b["g"].geom_type == "Polygon": d.polygon([px(*p) for p in b["g"].exterior.coords], fill=ramp(min(b["h"] / 200, 1) ** .45))
im.save(C + "/heights.png")
print("lost", sorted(((round(w["len"]), w["name"], w["cls"], w["id"], [round(v) for v in bc.proj(*w["pts"][0])]) for w in D["lost"]), reverse=True)[:45])
g = []
for w in D["ways"]:
    for a, b in zip(w["s"], w["s"][1:]):
        L = np.hypot(*(X[a] - X[b]))
        if L > 2: g.append((abs(y[a] - y[b]) / L, w["name"], w["cls"], w["br"], *X[a].round().tolist(), round(y[a], 1), round(h[a], 1), w["id"]))
g.sort(reverse=True); seen = set()
for q in g:
    if q[-1] in seen or q[0] < .085: continue
    seen.add(q[-1]); print("grade %.3f" % q[0], *q[1:])
