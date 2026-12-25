"""Debug map: tools/.venv/bin/python tools/mapdata/miami/plot.py out.png [x0 z0 x1 z1]. Kept roads by height, lost roads red."""
import os, pickle, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from PIL import Image, ImageDraw
from common import *
D = pickle.load(open(CACHE + "/c.pkl", "rb")); X, h = D["X"], D["h"]
b = [float(v) for v in sys.argv[2:6]] or [-4600, -2600, 3400, 2100]
S = min(1900 / (b[2] - b[0]), 1300 / (b[3] - b[1])); im = Image.new("RGB", (int((b[2] - b[0]) * S), int((b[3] - b[1]) * S)), (20, 40, 70)); d = ImageDraw.Draw(im)
T = lambda p: [((q[0] - b[0]) * S, (q[1] - b[1]) * S) for q in p]
for p in D["land"]: d.polygon(T(p.exterior.coords), (45, 48, 45))
for s in pickle.load(open(CACHE + "/solids.pkl", "rb")): v = int(min(s["h"], 120)); d.polygon(T(s["g"].exterior.coords), (70 + v, 70 + v, 110))
for w in D["lost"]: d.line(T([proj(*q) for q in w["pts"]]), (255, 60, 60), 2)
for w in D["ways"]:
    s = w["s"]
    for i, j in zip(s, s[1:]): v = min(h[i] / 18, 1); d.line(T([X[i], X[j]]), (int(120 + 135 * v), 230, int(230 * (1 - v)) if v else 120), 2)
im.save(sys.argv[1])
