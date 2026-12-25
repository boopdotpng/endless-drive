"""Shared helpers for the Miami scripts. Map frame as in build_city.py: metres, x east, z south, true north up."""
import json, math, os, re
from shapely.geometry import LineString, MultiPolygon, Point, Polygon, box
from shapely.ops import polygonize, unary_union

HERE = os.path.dirname(os.path.abspath(__file__))
RAW = os.path.join(HERE, "..", "raw", "miami_full")
OUT = os.path.join(HERE, "..", "..", "..", "data", "miami")
CACHE = "/tmp/endless-drive-miami"
LON0, LAT0 = -80.1500, 25.7800
KX = 111412.84 * math.cos(math.radians(LAT0)) - 93.5 * math.cos(3 * math.radians(LAT0))
KZ = 111132.95 - 559.85 * math.cos(2 * math.radians(LAT0))
GROUND = 2.2                                  # the whole map is flat at this height above the water, y = 0
def proj(lon, lat): return (lon - LON0) * KX, -(lat - LAT0) * KZ
def unproj(x, z): return LON0 + x / KX, LAT0 - z / KZ
def load(n): return json.load(open(f"{RAW}/{n}.json"))["elements"]
def line(e): return [proj(g["lon"], g["lat"]) for g in e.get("geometry") or [] if g]
def hash01(i, k=0): return ((int(i) * 2654435761 + k * 40503) % 2 ** 32) / 2 ** 32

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

def number(v):
    m = re.match(r"\s*([\d.]+)", v or "")
    try: return float(m[1]) if m else None
    except ValueError: return None
