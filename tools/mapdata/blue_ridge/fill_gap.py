#!/usr/bin/env python
"""The one stretch with no OSM way (1.3 km at Beech Gap, milepost 423): find the road bench in the elevation data.
Least-cost path over a 6 m grid that keeps to parkway grades, prefers ground that is flat across, and dislikes
sharp turns. The result is an estimate and is marked "inferred" in the route."""
import heapq, json, math, os
import numpy as np
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__)); RAW = os.path.join(HERE, "..", "raw")
A, B = (35.2985127, -82.9101969), (35.2991994, -82.9244468)
Z, C = 14, 6.0
k = 111195.0; c0 = math.cos(math.radians(A[0]))
line = json.load(open(os.path.join(RAW, "blue_ridge_line.json")))["points"]
ia = min(range(len(line)), key=lambda i: abs(line[i][0] - A[0]) + abs(line[i][1] - A[1]))
ib = min(range(len(line)), key=lambda i: abs(line[i][0] - B[0]) + abs(line[i][1] - B[1]))
ext = [min(A[1], B[1]) - .007, max(A[1], B[1]) + .007, min(A[0], B[0]) - .009, max(A[0], B[0]) + .009]
W, H = int((ext[1] - ext[0]) * k * c0 / C), int((ext[3] - ext[2]) * k / C)
lon = ext[0] + (np.arange(W) * C) / (k * c0); lat = ext[3] - np.arange(H) * C / k
LO, LA = np.meshgrid(lon, lat)
n = 2 ** Z * 256
X = (LO + 180) / 360 * n - .5; r = np.radians(LA); Y = (1 - np.log(np.tan(r) + 1 / np.cos(r)) / math.pi) / 2 * n - .5
def px(x, y):
    out = np.zeros(x.shape)
    for t in set(zip((x // 256).ravel().tolist(), (y // 256).ravel().tolist())):
        m = (x // 256 == t[0]) & (y // 256 == t[1])
        a = np.asarray(Image.open(os.path.join(RAW, "elev", "%d_%d_%d.png" % (Z, *t))).convert("RGB"), float)
        out[m] = (a[..., 0] * 256 + a[..., 1] + a[..., 2] / 256 - 32768)[y[m] % 256, x[m] % 256]
    return out
xi, yi = np.floor(X).astype(int), np.floor(Y).astype(int); fx, fy = X - xi, Y - yi
E = (px(xi, yi) * (1 - fx) + px(xi + 1, yi) * fx) * (1 - fy) + (px(xi, yi + 1) * (1 - fx) + px(xi + 1, yi + 1) * fx) * fy
gy, gx = np.gradient(E, C)
cell = lambda p: (int((ext[3] - p[0]) * k / C), int((p[1] - ext[0]) * k * c0 / C))
s, g = cell(A), cell(B)
D = [(a, b) for a in range(-3, 4) for b in range(-3, 4) if math.gcd(a, b) == 1]
ang = [math.atan2(a, b) for a, b in D]
def heading(p, q):
    return math.atan2(-(q[0] - p[0]), (q[1] - p[1]) * c0)
h0, h1 = heading(line[ia - 3], line[ia]), heading(line[ib], line[ib + 3])
near = lambda h: min(range(len(D)), key=lambda i: abs(math.remainder(ang[i] - h, 2 * math.pi)))
start = (s[0], s[1], near(h0)); best = {start: 0.0}; prev = {}; heap = [(0.0, start)]
end = None
while heap:
    d, q = heapq.heappop(heap)
    if d > best[q]: continue
    if abs(q[0] - g[0]) <= 1 and abs(q[1] - g[1]) <= 1 and abs(math.remainder(ang[q[2]] - h1, 2 * math.pi)) < .6:
        end = q; break
    for i, (a, b) in enumerate(D):
        t = abs(math.remainder(ang[i] - ang[q[2]], 2 * math.pi))
        L = math.hypot(a, b) * C
        if t > .5: continue
        r_, c_ = q[0] + a, q[1] + b
        if not (3 < r_ < H - 4 and 3 < c_ < W - 4): continue
        u = (a * C / L, b * C / L)
        grade = abs(E[r_, c_] - E[q[0], q[1]]) / L
        cross = abs(-gy[r_, c_] * u[1] + gx[r_, c_] * u[0])
        w = d + L * (1 + (grade / .06) ** 2 + 2.5 * cross) + 90 * t * t
        m = (r_, c_, i)
        if w < best.get(m, 1e18):
            best[m] = w; prev[m] = q; heapq.heappush(heap, (w, m))
path = []
while end in prev:
    path.append(end); end = prev[end]
path.reverse()
P = np.array([(LA[a, b], LO[a, b]) for a, b, _ in path])
P[0], P[-1] = A, B
for _ in range(12):
    P[1:-1] = (P[:-2] + 2 * P[1:-1] + P[2:]) / 4
L = np.hypot(np.diff(P[:, 0]) * k, np.diff(P[:, 1]) * k * c0).sum()
e = [E[a, b] for a, b, _ in path]
print("gap filled: %.0f m, elevation %.0f to %.0f m, range %.0f..%.0f" % (L, e[0], e[-1], min(e), max(e)))
json.dump([[float(a), float(b)] for a, b in P[1:-1:2]], open(os.path.join(RAW, "blue_ridge_gap.json"), "w"))
im = np.clip(((gx * -.7 + gy * -.7) * 0.9 + .55) * 255, 0, 255).astype(np.uint8)
im = np.stack([im] * 3, -1)
for a, b in P: im[cell((a, b))] = (255, 40, 40)
for q in line[ia - 60:ia + 1] + line[ib:ib + 60]:
    a, b = cell(q)
    if 0 <= a < H and 0 <= b < W: im[a, b] = (60, 200, 255)
Image.fromarray(im).resize((W * 3, H * 3)).save(os.path.join(HERE, "..", "..", "..", "shots", "br_gap.png"))
