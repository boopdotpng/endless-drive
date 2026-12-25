"""Last step of the Miami bake: drops parked cars, palms and street furniture that ended up in a baked traffic lane.
Usage: tools/.venv/bin/python tools/mapdata/miami/trim.py"""
import os, struct, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import compression.zstd as zstd
import numpy as np
import shapely
from common import *

def read(path, key):
    o, n, _ = json.load(open(path + ".json"))[key]; f = open(path + ".bin", "rb"); f.seek(o); b = zstd.decompress(f.read(n)); at = 4; out = {}
    for _ in range(struct.unpack_from("<I", b)[0]):
        l, = struct.unpack_from("<I", b, at); at += 4; name = b[at:at + l].decode(); at += l + -l % 4; n, = struct.unpack_from("<I", b, at); at += 4; out[name] = b[at:at + n]; at += n + -n % 4
    return out
L = read(OUT + "/lanes", "lanes"); P = np.frombuffer(L["points"], "<f4").reshape(-1, 3); S = np.frombuffer(L["start"], "<i4")
lines = [shapely.LineString(P[a:b][:, [0, 2]]) for a, b in zip(S, S[1:]) if b - a > 1 and P[a:b, 1].min() < GROUND + 1.5]; T = shapely.STRtree(lines)
C = np.frombuffer(L["chain"], "<i4"); turns = [shapely.LineString(P[a:b][:, [0, 2]]) for a, b, c in zip(S, S[1:], C) if c < 0 and b - a > 1 and P[a:b, 1].min() < GROUND + 1.5]; TT = shapely.STRtree(turns)   # drivers cut corners
def rect(x, z, yaw, hu, hv):
    u = np.array([-math.sin(yaw), -math.cos(yaw)]); v = np.array([-u[1], u[0]]); c = np.array([x, z]); return shapely.Polygon([c + u * hu * a + v * hv * b for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
f = OUT + "/places.json"; D = json.load(open(f))
for k, shape in dict(cars=lambda o: rect(*o[:3], 2.3, .9), palms=lambda o: rect(o[0], o[1], 0, .21, .21), booths=lambda o: rect(o[0], o[1], 0, .45, .45), wall=lambda o: rect(*o[:3], 2.0, .27), mopeds=lambda o: rect(*o[:3], 2.4, .9)).items():
    g = [shape(o) for o in D[k]]; bad = set(T.query(g, predicate="dwithin", distance=1.18)[0].tolist()) | set(TT.query(g, predicate="dwithin", distance=2.5 if k in ("cars", "mopeds") else 1.7)[0].tolist()); n = len(D[k]); D[k] = [o for i, o in enumerate(D[k]) if i not in bad]; print(k, n, "dropped", n - len(D[k]))
def front(h):
    o, n = np.array(h["o"]), np.array(h["n"]); u = np.array([n[1], -n[0]]); out = .25 + (min(max(h["gap"] - 2.3, 1.6), 4.4) + .4 if h["k"] == 2 else 0); w = h["w"] / 2
    return shapely.Polygon([o + u * a + n * b for a, b in ((-w, -1.4), (w, -1.4), (w, out), (-w, out))])
n = len(D["hotels"]); bad = set(T.query([front(h) for h in D["hotels"]], predicate="dwithin", distance=1.15)[0].tolist()); D["hotels"] = [h for i, h in enumerate(D["hotels"]) if i not in bad]; print("hotels", n, "dropped", n - len(D["hotels"]))
json.dump(D, open(f, "w"), separators=(",", ":"))
