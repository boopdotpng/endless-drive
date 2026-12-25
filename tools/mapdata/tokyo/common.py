"""Shared bits for the Tokyo bake: projection, raw data, small geometry helpers."""
import json, math, os, re, sys, time
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "..")]
os.environ["CITY"] = "tokyo"
import city_tokyo as CITY
RAW = os.path.join(HERE, "..", "raw", "tokyo")
OUT = os.path.abspath(os.path.join(HERE, "..", "..", "..", "data", "tokyo"))
CACHE = CITY.CACHE
os.makedirs(CACHE, exist_ok=True); os.makedirs(OUT, exist_ok=True)
LON0, LAT0 = CITY.ORIGIN
KX = 111412.84 * math.cos(math.radians(LAT0)) - 93.5 * math.cos(3 * math.radians(LAT0))
KZ = 111132.95 - 559.85 * math.cos(2 * math.radians(LAT0))
T0 = time.time()
def log(*a): print("[%5.1f]" % (time.time() - T0), *a, flush=True)
def proj(lon, lat): return (lon - LON0) * KX, -(lat - LAT0) * KZ
def load(name): return json.load(open(f"{RAW}/{name}.json"))["elements"]
def pts(e): return [proj(g["lon"], g["lat"]) for g in e["geometry"]]
def rings(e):
    """Closed outer and inner rings of a way or multipolygon as point lists."""
    from shapely.geometry import LineString
    from shapely.ops import polygonize, unary_union
    if e["type"] == "way":
        p = pts(e); return ([p] if len(p) > 3 and p[0] == p[-1] else []), []
    out = {"outer": [], "inner": []}
    for m in e.get("members", []):
        g = m.get("geometry") or []
        if len(g) > 1: out["inner" if m.get("role") == "inner" else "outer"].append(LineString([proj(q["lon"], q["lat"]) for q in g]))
    return tuple([list(p.exterior.coords) for p in polygonize(unary_union(L))] if L else [] for L in (out["outer"], out["inner"]))
def fnum(v):
    m = re.match(r"-?\d+(\.\d+)?", v or ""); return float(m.group()) if m else None
# Rainbow Bridge as modelled in src/landmarks/tokyo/rainbow_bridge.gd: middle of the span, direction towards Odaiba, road heights.
RAINBOW = np.array(proj(139.763092, 35.636591)); AXIS = np.array([math.sin(math.radians(111.2)), -math.cos(math.radians(111.2))])
def upper_road(s): return 65.0 - 3.76e-5 * np.minimum(np.abs(s), 520.0) ** 2
def landmarks():
    """[(id, x, z, radius, osm ids)] from the hand-made models."""
    t = open(os.path.join(HERE, "..", "..", "..", "src", "landmarks", "tokyo", "tokyo_landmarks.gd")).read(); out = []
    for m in re.finditer(r'\{id = "(\w+)".*?lat = ([\d.]+), lon = ([\d.]+).*?radius = ([\d.]+), osm = \[([^\]]*)\]', t): out.append((m[1], *proj(float(m[3]), float(m[2])), float(m[4]), {int(x) for x in re.findall(r"\d+", m[5])}))
    return out
