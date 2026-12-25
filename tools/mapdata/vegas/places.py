"""Rewrites the starting places in data/vegas/meta.json from city_vegas.py without a rebuild, nudged so that no car starts
within 40 m of a lane's end (the autopilot needs some road ahead to join).
Usage: tools/.venv/bin/python tools/mapdata/vegas/places.py"""
import struct, sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *
import compression.zstd as zstd
import city_vegas as C
ix = json.load(open(OUT + "/lanes.json"))["lanes"]; f = open(OUT + "/lanes.bin", "rb"); f.seek(ix[0]); d = zstd.decompress(f.read(ix[1])); A = {}; p = 4
for _ in range(struct.unpack_from("<I", d, 0)[0]):
    n = struct.unpack_from("<I", d, p)[0]; k = d[p + 4:p + 4 + n].decode(); p += 4 + n + (-n % 4); l = struct.unpack_from("<I", d, p)[0]; A[k] = d[p + 4:p + 4 + l]; p += 4 + l + (-l % 4)
P = np.frombuffer(A["points"], "<f4").reshape(-1, 3); st = np.frombuffer(A["start"], "<i4"); ch = np.frombuffer(A["chain"], "<i4"); own = np.repeat(np.arange(len(st) - 1), np.diff(st))
dr = np.zeros((len(P), 2)); dr[:-1] = P[1:, [0, 2]] - P[:-1, [0, 2]]; dr[st[1:] - 1] = 0; seg = np.hypot(*dr.T); dr /= np.maximum(seg, 1e-6)[:, None]; cum = np.concatenate([[0], np.cumsum(seg)[:-1]]); left = cum[st[1:] - 1][own] - cum
m = json.load(open(OUT + "/meta.json")); m["places"] = {}
for k, (lon, lat, a) in C.PLACES.items():
    x, z = proj(lon, lat); h = np.array([math.sin(math.radians(a)), -math.cos(math.radians(a))]); s = np.hypot(P[:, 0] - x, P[:, 2] - z); s = np.where((dr @ h > .6) & (left > 40) & (ch[own] >= 0), s, 1e9); i = int(s.argmin()); m["places"][k] = [round(float(P[i, 0]), 1), round(float(P[i, 2]), 1), a]; print("%-13s moved %.0f m, %.0f m of lane left" % (k, s[i], left[i]))
m["spawn"] = C.SPAWN; json.dump(m, open(OUT + "/meta.json", "w"), indent=1)
