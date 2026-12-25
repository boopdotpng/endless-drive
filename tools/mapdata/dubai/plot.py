"""Overview plot of the cached network: plot.py [x0 z0 x1 z1] -> /tmp/dubai_net.png"""
import pickle, sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *
from PIL import Image, ImageDraw
A = [float(v) for v in sys.argv[1:] if v != "a"]; b = A[:4] or [-9400, -10100, 9400, 10100]; S = max(b[2] - b[0], b[3] - b[1]) / 1700; im = Image.new("RGB", (int((b[2] - b[0]) / S), int((b[3] - b[1]) / S)), (30, 50, 80)); d = ImageDraw.Draw(im); f = lambda p: ((p[0] - b[0]) / S, (p[1] - b[1]) / S)
src = CACHE + ("/c.pkl" if os.path.exists(CACHE + "/c.pkl") and "a" not in sys.argv else "/a.pkl"); D = pickle.load(open(src, "rb"))
for p in D["land"]:
    d.polygon([f(q) for q in p.exterior.coords], fill=(60, 52, 40))
    for r in p.interiors: d.polygon([f(q) for q in r.coords], fill=(30, 50, 80))
for s in pickle.load(open(CACHE + "/solids.pkl", "rb")): d.polygon([f(q) for q in s["g"].exterior.coords], fill=(110, 105, 95) if s["h"] < 18 else (190, 120, 60) if s["h"] < 90 else (230, 80, 70))
C = [(255, 255, 0), (0, 210, 255), (130, 170, 255), (150, 150, 230), (120, 120, 130), (255, 160, 0), (0, 160, 200)]
for w in D["ways"]: d.line([f(proj(*q)) for q in w["pts"]], fill=C[w["cls"]] if w["order"] <= 0 else (255, 0, 255), width=max(1, int((w["fw"] + w["bw"]) * 3.4 / S)))
im.save("/tmp/dubai_net.png")
