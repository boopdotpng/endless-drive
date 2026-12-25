"""Pictures of the baked map for checking: shots/valley/map_roads.png (relief, graph, classes) and map_years.png."""
import os, pickle, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *
from PIL import Image, ImageDraw
SH = os.path.join(HERE, "..", "..", "..", "shots", "valley"); S = 3.2
def px(p): return [((x - GRID[0]) / S, (z - GRID[1]) / S) for x, z in p]
def main():
    os.makedirs(SH, exist_ok=True); D = pickle.load(open(CACHE + "/c.pkl", "rb")); H = D["H"]
    gz, gx = np.gradient(H, 4.0); sh = np.clip(.62 + (gx + gz) * .5, .15, 1); a = np.stack([sh * 205, sh * 196, sh * 170], -1).astype(np.uint8)
    im = Image.fromarray(a).resize((int(GRID[2] / S), int(GRID[3] / S)), Image.BILINEAR); yr = im.copy(); d = ImageDraw.Draw(im)
    C = {0: (220, 60, 40), 1: (240, 150, 20), 2: (235, 200, 40), 3: (250, 250, 120), 4: (255, 255, 255), 5: (230, 90, 160), 6: (240, 190, 90)}
    for w in sorted(D["ways"], key=lambda w: -w["cls"]):
        d.line(px(D["X"][w["s"]]), fill=(60, 220, 255) if w["br"] else C[w["cls"]], width=max(1, int(w["hw"] * 2 / S)))
    im.save(SH + "/map_roads.png"); d = ImageDraw.Draw(yr); A = {"smaller": (255, 0, 160), "split": (255, 0, 160), "lot": (0, 0, 0)}
    for b in pickle.load(open(CACHE + "/era.pkl", "rb")):
        t = min(max((b["yr"] - 1920) / 68, 0), 1); c = A.get(b["act"], (int(60 + 195 * t), int(200 - 120 * abs(t - .5)), int(230 - 200 * t))); d.polygon(px(b["g"].exterior.coords), fill=c)
    yr.save(SH + "/map_years.png")
main()
