"""Raw inputs that build_city.py expects: elevation tiles shifted to a local datum, and the parks file.
Usage: tools/.venv/bin/python -I tools/mapdata/charlotte/prepare.py   (downloads four Terrarium tiles once)"""
import os, sys, urllib.request
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from PIL import Image
from common import *
DATUM = 170.0        # metres above sea level at y = 0 in the game

def main():
    os.makedirs(RAW + "/elev_raw", exist_ok=True); os.makedirs(RAW + "/elev", exist_ok=True); lo = []
    for x in (1127, 1128):
        for y in (1618, 1619):
            f = f"{RAW}/elev_raw/12_{x}_{y}.png"
            if not os.path.exists(f):
                q = urllib.request.Request(f"https://s3.amazonaws.com/elevation-tiles-prod/terrarium/12/{x}/{y}.png", headers={"User-Agent": "Mozilla/5.0"})
                open(f, "wb").write(urllib.request.urlopen(q, timeout=30).read())
            p = np.asarray(Image.open(f).convert("RGB")).astype(float)
            h = p[..., 0] * 256 + p[..., 1] + p[..., 2] / 256 - 32768 - DATUM + 32768; lo.append((h.min() - 32768, h.max() - 32768))
            i = np.floor(h); Image.fromarray(np.stack([i // 256, i % 256, (h - i) * 256], -1).astype(np.uint8)).save(f"{RAW}/elev/12_{x}_{y}.png")
    print("tile range above datum", lo)
    parks = [e for e in load("buildings") if e.get("tags", {}).get("leisure") == "park"]
    json.dump(dict(elements=parks), open(RAW + "/water.json", "w")); print("parks", len(parks))

if __name__ == "__main__": main()
