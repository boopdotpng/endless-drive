"""What the hills look out on: data/valley/backdrop.bin and backdrop_map.dat.
Usage: tools/.venv/bin/python tools/mapdata/valley/backdrop.py    (after dressing.py)
  in.*   the drivable map at 32 m, coloured by a baked aerial view (RGB, A = lit ground at night)
  out.*  real relief 32 km around: valley floor, San Gabriel, Santa Susana and Santa Monica mountains; colour = (urban, slope, 0)
  pts    x, y, z, kind for every light: real street lamps and homes on the map, half-mile boulevards and a block grid beyond"""
import json, os, pickle, sys, zlib
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [HERE, os.path.join(HERE, "..")]
from common import *
from PIL import Image, ImageDraw, ImageFilter
import city_mesh as cm
rng = np.random.default_rng(5)
X0, Z0, W, DZ = GRID

def read(path, key):
    import compression.zstd as z, struct
    o, n, _ = json.load(open(path + ".json"))[key]; f = open(path + ".bin", "rb"); f.seek(o); b = z.decompress(f.read(n)); out = {}; p = 4
    for _ in range(struct.unpack_from("<I", b)[0]):
        n = struct.unpack_from("<I", b, p)[0]; name = b[p + 4:p + 4 + n].decode(); p += 4 + n + -n % 4; l = struct.unpack_from("<I", b, p)[0]; out[name] = b[p + 4:p + 4 + l]; p += 4 + l + -l % 4
    return out

def aerial():
    SW = 2560; S = W / SW; SH = int(DZ / S); im = Image.new("RGB", (SW, SH)); lit = Image.new("L", (SW, SH)); P = lambda q: [((x - X0) / S, (z - Z0) / S) for x, z in q]
    h = np.asarray(Image.fromarray(H.astype(np.float32)).resize((SW, SH), Image.BILINEAR)); n = np.asarray(Image.fromarray((rng.random((SH // 8, SW // 8)) * 255).astype(np.uint8)).resize((SW, SH), Image.BICUBIC)).astype(float) / 255; n2 = rng.random((SH, SW))
    dry = np.array([112, 98, 58.]); lawn = np.array([74, 86, 42.]); k = np.clip((h - 48) / 18, 0, 1)[..., None]; im = Image.fromarray(np.clip((lawn * (1 - k) + dry * k) * (.7 + .4 * n + .2 * n2)[..., None], 0, 255).astype(np.uint8)); d = ImageDraw.Draw(im); g = ImageDraw.Draw(lit)
    for w in sorted(D["ways"], key=lambda w: -w["cls"]):
        q = P(D["X"][w["s"]]); px = max(2, round(w["hw"] * 2 / S)); d.line(q, fill=(92, 88, 82) if w["cls"] else (128, 122, 112), width=px); g.line(q, fill=190 if w["cls"] in (0, 1) else 120 if w["cls"] < 4 else 45, width=px)
    roofs = [(120, 104, 88), (140, 92, 66), (98, 92, 88), (150, 140, 124), (108, 80, 62)]
    for b in ERA:
        q = P(b["g"].exterior.coords)
        if b["h"] > 0: d.polygon(q, fill=(168, 162, 150) if b["use"] not in ("house", "outbuilding") else roofs[int(b["seed"] * 4.99)])
        if b["use"] in ("shop", "diner", "fuel", "carwash", "cinema"): c = b["g"].centroid; r = 14 / S; x, y = P([(c.x, c.y)])[0]; g.ellipse((x - r, y - r, x + r, y + r), fill=150)
    idx = json.load(open(OUT + "/dress.json")); lamps = []; tone = {"oak": ((52, 58, 30), 4.5), "ficus": ((48, 66, 30), 3.4), "euca": ((70, 80, 52), 3.6), "jacaranda": ((104, 84, 128), 3.6), "shrub": ((80, 78, 46), 1.6), "palm": ((58, 72, 34), 1.7), "queen": ((58, 72, 34), 1.7)}
    for key in idx:
        a = read(OUT + "/dress", key); tx, tz = map(int, key.split("_"))
        for t, (c, r) in tone.items():
            if "p." + t in a:
                for v in np.frombuffer(a["p." + t], "<f4").reshape(-1, 16): x, y = P([(v[3] + tx * 256, v[11] + tz * 256)])[0]; q = r * v[5] / S; d.ellipse((x - q, y - q, x + q, y + q), fill=c)
        if "lamps" in a: lamps.append(np.frombuffer(a["lamps"], "<f4").reshape(-1, 4))
    lit = lit.filter(ImageFilter.GaussianBlur(2)); sh = np.gradient(h, S); shade = np.clip(1 + (sh[1] + sh[0]) * .25, .6, 1.3)[..., None]
    im = im.filter(ImageFilter.GaussianBlur(.6)); Image.fromarray(np.dstack([np.clip(np.asarray(im) * shade, 0, 255), np.asarray(lit)]).astype(np.uint8), "RGBA").save(OUT + "/backdrop_map.dat", "PNG"); return np.concatenate(lamps)

def grid_tris(nx, nz): i, j = np.meshgrid(np.arange(nx - 1), np.arange(nz - 1), indexing="ij"); a = (j * nx + i).ravel(); return np.stack([a, a + 1, a + nx + 1, a, a + nx + 1, a + nx], 1).reshape(-1, 3)
def normals(h, s): gz, gx = np.gradient(h, s); n = np.stack([-gx, np.ones_like(h), -gz], -1); return (n / np.linalg.norm(n, axis=-1)[..., None]).reshape(-1, 3)

def main():
    global D, H, ERA
    D = pickle.load(open(CACHE + "/c.pkl", "rb")); H = D["H"]; ERA = pickle.load(open(CACHE + "/era.pkl", "rb"))
    lamps = aerial(); log("aerial"); A = {}
    h = H[::8, ::8]; nz, nx = h.shape; x, z = np.meshgrid(X0 + 32 * np.arange(nx), Z0 + 32 * np.arange(nz)); lo = np.minimum.reduce([H[a::8, b::8][:nz - 1, :nx - 1] for a in range(0, 8, 2) for b in range(0, 8, 2)]); y = h.copy(); y[:-1, :-1] = np.minimum(h[:-1, :-1], lo + 2.0) - .4
    A["in.v"] = np.stack([x, y, z], -1).reshape(-1, 3).astype("<f4"); A["in.n"] = normals(h, 32).astype("<f4"); A["in.u"] = np.stack([(x - X0) / W, (z - Z0) / DZ], -1).reshape(-1, 2).astype("<f4"); A["in.i"] = grid_tris(nx, nz).astype("<i4")
    R, s = 32000.0, 320.0; g = np.arange(-R, R + 1, s); gx = g[(g > -R + 1) & (g < R - 1)]; prefetch(11, -R, -R, R, R); dem = Dem(11, -R - 100, -R - 100, R + 100, R + 100); x, z = np.meshgrid(g, g); y = dem(x, z)
    inside = (x > X0 + 40) & (x < X0 + W - 40) & (z > Z0 + 40) & (z < Z0 + DZ - 40); sl = np.hypot(*np.gradient(y, s)); sm = sl.copy()
    for _ in range(3): sm = (sm + np.roll(sm, 1, 0) + np.roll(sm, -1, 0) + np.roll(sm, 1, 1) + np.roll(sm, -1, 1)) / 5
    urban = np.clip((.055 - sm) / .025, 0, 1) * np.clip((330 - y) / 60, 0, 1) * (y > -DATUM + 1.5); basin = (x < -760) & (x > -4300) & (z < -1500) & (z > -5200); urban[basin] = 0
    T = grid_tris(len(g), len(g)); T = T[~inside.ravel()[T].all(1)]; e = (x > X0 - 330) & (x < X0 + W + 330) & (z > Z0 - 330) & (z < Z0 + DZ + 330); y2 = np.where(e, y - 5.0, y); y2 = np.where(inside, -40, y2)
    A["out.v"] = np.stack([x, y2, z], -1).reshape(-1, 3).astype("<f4"); A["out.n"] = normals(y, s).astype("<f4"); A["out.c"] = np.stack([urban, np.clip(sl, 0, 1), 0 * y, 1 + 0 * y], -1).reshape(-1, 4).astype("<f4"); A["out.i"] = T.astype("<i4")
    # ---- lights. kinds: 0 sodium street, 1 warm window, 2 mercury, 3 white, 4 red, 5 boulevard shop colour
    def field(f, px, pz): i = np.clip((px + R) / s, 0, len(g) - 1.001); j = np.clip((pz + R) / s, 0, len(g) - 1.001); a, b = i.astype(int), j.astype(int); u, v = i - a, j - b; return (f[b, a] * (1 - u) + f[b, a + 1] * u) * (1 - v) + (f[b + 1, a] * (1 - u) + f[b + 1, a + 1] * u) * v
    L = [np.stack([lamps[:, 0], lamps[:, 1], lamps[:, 2], np.zeros(len(lamps))], 1)]
    c = np.array([[b["g"].centroid.x, b["g"].centroid.y, b["seed"], b["use"] in ("house", "apartments", "outbuilding")] for b in ERA if b["h"] > 0]); hy = H[np.clip(((c[:, 1] - Z0) / 4).astype(int), 0, H.shape[0] - 1), np.clip(((c[:, 0] - X0) / 4).astype(int), 0, H.shape[1] - 1)]; k = rng.random(len(c)) < np.where(c[:, 3] > 0, .62, .95)
    L.append(np.stack([c[k, 0], hy[k] + 2.6, c[k, 1], np.where(c[k, 3] > 0, np.where(c[k, 2] < .8, 1, 3), 5)], 1))
    out = []
    for axis in (0, 1):                        # half-mile boulevards, a mile apart brighter
        for m, base in enumerate(np.arange(-30000, 30001, 402.3)):
            big = m % 2 == 0; n = int(60000 / (55 if big else 120)); t = np.linspace(-30000, 30000, n) + rng.uniform(-4, 4, n); side = np.where(np.arange(n) % 2, 9, -9); q = np.stack([t, np.full(n, base) + side], 1) if axis == 0 else np.stack([np.full(n, base) + side, t], 1); out.append(np.column_stack([q, np.where(big, np.where(rng.random(n) < .22, 5, 0), np.where(rng.random(n) < .2, 2, 0))]))
    n = 120000; q = rng.uniform(-28000, 28000, (n, 2)); a = rng.integers(0, 2, n); q[np.arange(n), a] = np.round(q[np.arange(n), a] / 100.6) * 100.6 + rng.normal(0, 12, n); out.append(np.column_stack([q, rng.choice([1, 1, 1, 0, 2, 3], n)])); o = np.concatenate(out); r = np.hypot(o[:, 0], o[:, 1])
    ok = ~((o[:, 0] > X0 + 20) & (o[:, 0] < X0 + W - 20) & (o[:, 1] > Z0 + 20) & (o[:, 1] < Z0 + DZ - 20)) & (rng.random(len(o)) < field(urban, o[:, 0], o[:, 1]) ** 2 * np.clip(1.25 - r / 21000, .08, 1)) & (r < 29000); o = o[ok]; L.append(np.stack([o[:, 0], field(y, o[:, 0], o[:, 1]) + 7, o[:, 1], o[:, 2]], 1))
    f = [w for w in D["ways"] if w["cls"] == 0]    # freeway traffic seen from above
    P = np.concatenate(L); A["pts"] = P.astype("<f4"); pk = cm.Pack(OUT + "/backdrop"); pk.put("all", A); log("lights", len(P), "MB", round(pk.close() / 1e6, 1), "triangles", len(A["in.i"]) + len(T))
if __name__ == "__main__": main()
