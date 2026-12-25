"""Shared helpers for the Dubai scripts. Map frame as in build_city.py: metres, x east, z south, true north up."""
import json, math, os, re
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import polygonize, unary_union

HERE = os.path.dirname(os.path.abspath(__file__))
RAW = os.path.join(HERE, "..", "raw", "dubai")
OUT = os.path.join(HERE, "..", "..", "..", "data", "dubai")
CACHE = "/tmp/endless-drive-dubai"
LON0, LAT0 = 55.2125, 25.1500
KX = 111412.84 * math.cos(math.radians(LAT0)) - 93.5 * math.cos(3 * math.radians(LAT0))
KZ = 111132.95 - 559.85 * math.cos(2 * math.radians(LAT0))
GROUND = 3.0                                  # the whole map is flat at this height above the sea, y = 0
def proj(lon, lat): return (lon - LON0) * KX, -(lat - LAT0) * KZ
def unproj(x, z): return LON0 + x / KX, LAT0 - z / KZ
def load(n): return json.load(open(f"{RAW}/{n}.json"))["elements"]
def line(e): return [proj(g["lon"], g["lat"]) for g in e.get("geometry") or [] if g]
def hash01(i, k=0): return ((int(i) * 2654435761 + k * 40503) % 2 ** 32) / 2 ** 32
def name(t): return t.get("name:en") or t.get("name") or ""

def polygon(e):
    """Footprint of a closed way or multipolygon relation in map metres, or None."""
    if e["type"] == "way":
        p = line(e)
        if len(p) < 4 or p[0] != p[-1]: return None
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

def number(v):
    m = re.search(r"([\d.]+)", v or "")
    try: return float(m[1]) if m else None
    except ValueError: return None

def landmarks():
    """Hand-made towers from src/landmarks/dubai/dubai_landmarks.gd: [(id, x, z, heading, radius, height, osm ids)]"""
    t = open(os.path.join(HERE, "..", "..", "..", "src", "landmarks", "dubai", "dubai_landmarks.gd")).read(); out = []
    for m in re.finditer(r'\["(\w+)", "[^"]*", ([\d.]+), ([\d.]+), ([\d.]+), ([\d.]+), ([\d.]+), \[([\d, ]*)\]\]', t):
        x, z = proj(float(m[3]), float(m[2])); out.append((m[1], x, z, float(m[4]), float(m[5]), float(m[6]), [int(i) for i in m[7].split(",") if i.strip()]))
    return out
