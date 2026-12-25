#!/usr/bin/env python
"""Fetch the Terrarium tiles the Blue Ridge build needs into raw/elev/z_x_y.png. --estimate only reports the size."""
import json, math, os, random, sys, time, urllib.request
from concurrent.futures import ThreadPoolExecutor
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__))
RAW = os.path.join(HERE, "..", "raw")
ELEV = os.path.join(RAW, "elev")
URL = "https://s3.amazonaws.com/elevation-tiles-prod/terrarium/%d/%d/%d.png"
REACH = {14: 2300, 12: 14000, 10: 110000}


def tiles(ll, z, reach):
    want = set()
    for dx in np.linspace(-reach, reach, 9):
        for dy in np.linspace(-reach, reach, 9):
            if math.hypot(dx, dy) > reach * 1.01:
                continue
            la = np.radians(ll[:, 0] + dy / 111195)
            lo = ll[:, 1] + dx / (111195 * np.cos(la))
            X = (lo + 180) / 360 * 2 ** z
            Y = (1 - np.log(np.tan(la) + 1 / np.cos(la)) / math.pi) / 2 * 2 ** z
            want |= set(zip(X.astype(int).tolist(), Y.astype(int).tolist()))
    return want


def get(t):
    f = os.path.join(ELEV, "%d_%d_%d.png" % t)
    if os.path.exists(f):
        return 0
    req = urllib.request.Request(URL % t, headers={"User-Agent": "terrain-builder/1.0"})
    for k in range(4):
        try:
            data = urllib.request.urlopen(req, timeout=20).read()
            break
        except Exception:
            if k == 3:
                raise
            time.sleep(1 + k)
    tmp = f + ".%d.part" % os.getpid()
    with open(tmp, "wb") as h:
        h.write(data)
    os.replace(tmp, f)
    return len(data)


if __name__ == "__main__":
    ll = np.array([p[:2] for p in json.load(open(os.path.join(RAW, "blue_ridge_line.json")))["points"]])[::4]
    os.makedirs(ELEV, exist_ok=True)
    t0, got = time.time(), 0
    with ThreadPoolExecutor(12) as ex:
        for z, reach in REACH.items():
            want = [(z, x, y) for x, y in sorted(tiles(ll, z, reach))]
            todo = [t for t in want if not os.path.exists(os.path.join(ELEV, "%d_%d_%d.png" % t))]
            if "--estimate" in sys.argv:
                random.seed(1)
                s = random.sample(todo, min(8, len(todo)))
                b = sum(ex.map(get, s)) / max(len(s), 1)
                print("z%d %d tiles, %d to fetch, about %.0f MB" % (z, len(want), len(todo), b * len(todo) / 1e6))
                continue
            for k in range(0, len(todo), 48):
                if time.time() - t0 > 50:
                    print("time slice used, %d left at z%d; run again" % (len(todo) - k, z)); sys.exit()
                got += sum(ex.map(get, todo[k:k + 48]))
            print("z%d complete, %d tiles (%.0f MB this run)" % (z, len(want), got / 1e6))
