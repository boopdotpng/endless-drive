"""Shared helpers for the Las Vegas map. Map frame as in build_city.py: metres, x east, z south, true north up,
origin at Las Vegas Boulevard and Flamingo Road. y = metres above DATUM (the real ground is DATUM higher)."""
import json, math, os, re, time
import numpy as np
from shapely.geometry import LineString, Point, Polygon, box

HERE = os.path.dirname(os.path.abspath(__file__))
RAW = os.path.join(HERE, "..", "raw", "vegas")
ELEV = os.path.join(HERE, "..", "raw", "elev")
OUT = os.path.join(HERE, "..", "..", "..", "data", "vegas")
CACHE = "/tmp/endless-drive-vegas"
LON0, LAT0, DATUM = -115.1728, 36.1147, 500.0
KX = 111412.84 * math.cos(math.radians(LAT0)) - 93.5 * math.cos(3 * math.radians(LAT0))
KZ = 111132.95 - 559.85 * math.cos(2 * math.radians(LAT0))
CITY = (-115.205, 36.080, -115.125, 36.185)      # where every street is mapped
SOUTH = 35.765                                   # the map ends just past Jean
GRID = (-15360.0, -8704.0, 20480, 48128)
T0 = time.time()
os.makedirs(CACHE, exist_ok=True); os.makedirs(OUT, exist_ok=True)

def log(*a): print("[%5.1f]" % (time.time() - T0), *a, flush=True)
def proj(lon, lat): return (lon - LON0) * KX, -(lat - LAT0) * KZ
def unproj(x, z): return LON0 + x / KX, LAT0 - z / KZ
def load(n): return json.load(open(f"{RAW}/{n}.json"))["elements"]
def line(e): return [proj(g["lon"], g["lat"]) for g in e.get("geometry") or [] if g]
CX0, CZ1 = proj(*CITY[:2]); CX1, CZ0 = proj(*CITY[2:])
def in_city(x, z, pad=0.0): return (x > CX0 - pad) & (x < CX1 + pad) & (z > CZ0 - pad) & (z < CZ1 + pad)

def number(v, d=0.0):
    m = re.match(r"\s*(\d+(\.\d+)?)", v or ""); return float(m.group(1)) if m else d

def polygon(e):
    p = line(e)
    if len(p) < 4: return None
    g = Polygon(p).buffer(0)
    if g.geom_type == "MultiPolygon": g = max(g.geoms, key=lambda q: q.area)
    return g if g.geom_type == "Polygon" and g.area > 1 else None

def tile(z, x, y):
    """Path of a cached elevation tile, downloaded once and moved into place atomically."""
    for f in (f"{ELEV}/{z}/{x}/{y}.png", f"{ELEV}/{z}_{x}_{y}.png"):
        if os.path.exists(f): return f
    import urllib.request
    f = f"{ELEV}/{z}/{x}/{y}.png"; os.makedirs(os.path.dirname(f), exist_ok=True)
    q = urllib.request.Request(f"https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{z}/{x}/{y}.png", headers={"User-Agent": "Mozilla/5.0"})
    b = urllib.request.urlopen(q, timeout=30).read(); t = f"{f}.{os.getpid()}.{x}.{y}.tmp"
    open(t, "wb").write(b); os.replace(t, f)
    return f

class Dem:
    """Bilinear heights above DATUM from Terrarium tiles at one zoom level, over a map-frame box."""
    def __init__(s, z, x0, z0, x1, z1):
        from concurrent.futures import ThreadPoolExecutor
        from PIL import Image
        s.n = 2 ** z
        a, b = s._px(np.array([x0, x1], float), np.array([z0, z1], float))
        s.tx, s.ty = int(a[0] // 256), int(b[0] // 256); T = [(i, j) for i in range(s.tx, int(a[1] // 256) + 1) for j in range(s.ty, int(b[1] // 256) + 1)]
        with ThreadPoolExecutor(8) as ex: F = list(ex.map(lambda t: tile(z, *t), T))
        s.m = np.zeros(((T[-1][1] - s.ty + 1) * 256, (T[-1][0] - s.tx + 1) * 256), np.float32)
        for (i, j), f in zip(T, F):
            p = np.asarray(Image.open(f).convert("RGB")).astype(float)
            s.m[(j - s.ty) * 256:(j - s.ty + 1) * 256, (i - s.tx) * 256:(i - s.tx + 1) * 256] = p[..., 0] * 256 + p[..., 1] + p[..., 2] / 256 - 32768 - DATUM
    def _px(s, x, z):
        lat = np.radians(LAT0 - z / KZ)
        return (LON0 + x / KX + 180) / 360 * s.n * 256, (1 - np.arcsinh(np.tan(lat)) / math.pi) / 2 * s.n * 256
    def __call__(s, x, z):
        a, b = s._px(np.asarray(x, float), np.asarray(z, float)); a = a - s.tx * 256 - .5; b = b - s.ty * 256 - .5
        i = np.clip(np.floor(a).astype(int), 0, s.m.shape[1] - 2); j = np.clip(np.floor(b).astype(int), 0, s.m.shape[0] - 2)
        u, v = np.clip(a - i, 0, 1), np.clip(b - j, 0, 1); m = s.m
        return (m[j, i] * (1 - u) + m[j, i + 1] * u) * (1 - v) + (m[j + 1, i] * (1 - u) + m[j + 1, i + 1] * u) * v
