"""Shared helpers for the San Francisco map. Map frame as in build_city.py:
metres, x east, z south, true north up, origin near Haight and Divisadero. y = metres above DATUM."""
import json, math, os, time
import numpy as np
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import polygonize, unary_union

HERE = os.path.dirname(os.path.abspath(__file__))
RAW = os.path.join(HERE, "..", "raw", "sf")
ELEV = os.path.join(HERE, "..", "raw", "elev")
OUT = os.path.join(HERE, "..", "..", "..", "data", "sf")
CACHE = "/tmp/endless-drive-sf"
BBOX = (-122.520, 37.700, -122.350, 37.840)
LON0, LAT0, DATUM = -122.4350, 37.7700, 0.0
KX = 111412.84 * math.cos(math.radians(LAT0)) - 93.5 * math.cos(3 * math.radians(LAT0))
KZ = 111132.95 - 559.85 * math.cos(2 * math.radians(LAT0))
GRID = (-7680.0, -7936.0, 15360, 15872)      # x, z of the corner, width, depth
T0 = time.time()
os.makedirs(CACHE, exist_ok=True); os.makedirs(OUT, exist_ok=True)

def log(*a): print("[%5.1f]" % (time.time() - T0), *a, flush=True)
def proj(lon, lat): return (lon - LON0) * KX, -(lat - LAT0) * KZ
def unproj(x, z): return LON0 + x / KX, LAT0 - z / KZ
def load(n): return json.load(open(f"{RAW}/{n}.json"))["elements"]
def line(e): return [proj(g["lon"], g["lat"]) for g in e.get("geometry") or [] if g]

def polygon(e):
    """Footprint of a closed way or multipolygon relation in map metres, or None."""
    if e["type"] == "way":
        p = line(e)
        if len(p) < 4: return None
        g = Polygon(p).buffer(0)
    else:
        part = {"outer": [], "inner": []}
        for m in e.get("members", []):
            if m.get("geometry") and len(m["geometry"]) > 1:
                part["inner" if m.get("role") == "inner" else "outer"].append(LineString(line(m)))
        if not part["outer"]: return None
        g = unary_union(list(polygonize(unary_union(part["outer"]))))
        if part["inner"]: g = g.difference(unary_union(list(polygonize(unary_union(part["inner"])))))
    return g if not g.is_empty and g.area > 1 else None

def number(v, d=0.0):
    try: return float(v)
    except (TypeError, ValueError): return d

class Dem:
    """Bilinear heights above DATUM from Terrarium tiles at one zoom level, over a map-frame box."""
    def __init__(s, z, x0, z0, x1, z1):
        from PIL import Image
        s.n = 2 ** z; s.z = z
        a, b = s._px(np.array([x0, x1]), np.array([z0, z1]))
        s.tx, s.ty = int(a[0] // 256), int(b[0] // 256); ex, ey = int(a[1] // 256), int(b[1] // 256)
        s.m = np.zeros(((ey - s.ty + 1) * 256, (ex - s.tx + 1) * 256))
        for i in range(s.tx, ex + 1):
            for j in range(s.ty, ey + 1):
                p = np.asarray(Image.open(tile(z, i, j)).convert("RGB")).astype(float)
                s.m[(j - s.ty) * 256:(j - s.ty + 1) * 256, (i - s.tx) * 256:(i - s.tx + 1) * 256] = p[..., 0] * 256 + p[..., 1] + p[..., 2] / 256 - 32768 - DATUM
    def _px(s, x, z):
        lat = np.radians(LAT0 - z / KZ)
        return (LON0 + x / KX + 180) / 360 * s.n * 256, (1 - np.arcsinh(np.tan(lat)) / math.pi) / 2 * s.n * 256
    def __call__(s, x, z):
        a, b = s._px(np.asarray(x, float), np.asarray(z, float)); a = a - s.tx * 256 - .5; b = b - s.ty * 256 - .5
        i = np.clip(np.floor(a).astype(int), 0, s.m.shape[1] - 2); j = np.clip(np.floor(b).astype(int), 0, s.m.shape[0] - 2)
        u, v = np.clip(a - i, 0, 1), np.clip(b - j, 0, 1); m = s.m
        return (m[j, i] * (1 - u) + m[j, i + 1] * u) * (1 - v) + (m[j + 1, i] * (1 - u) + m[j + 1, i + 1] * u) * v

def tile(z, x, y):
    """Path of a cached elevation tile, whichever layout the cache uses. Downloads it once, atomically."""
    for f in (f"{ELEV}/{z}/{x}/{y}.png", f"{ELEV}/{z}_{x}_{y}.png"):
        if os.path.exists(f): return f
    import urllib.request
    f = f"{ELEV}/{z}/{x}/{y}.png"; os.makedirs(os.path.dirname(f), exist_ok=True)
    q = urllib.request.Request(f"https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{z}/{x}/{y}.png", headers={"User-Agent": "Mozilla/5.0"})
    b = urllib.request.urlopen(q, timeout=30).read(); t = f"{f}.{os.getpid()}.{x}.{y}.tmp"
    open(t, "wb").write(b); os.replace(t, f)
    return f

def prefetch(z, x0, z0, x1, z1):
    from concurrent.futures import ThreadPoolExecutor
    n = 2 ** z; f = lambda lon, lat: ((lon + 180) / 360 * n, (1 - math.asinh(math.tan(math.radians(lat))) / math.pi) / 2 * n)
    a, b = f(*unproj(x0, z0)), f(*unproj(x1, z1))
    T = [(z, i, j) for i in range(int(a[0]), int(b[0]) + 1) for j in range(int(a[1]), int(b[1]) + 1)]
    with ThreadPoolExecutor(12) as ex: list(ex.map(lambda t: tile(*t), T))
    return len(T)
