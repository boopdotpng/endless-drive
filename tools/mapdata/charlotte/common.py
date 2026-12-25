"""Shared helpers for the Charlotte map data scripts. Map frame as in build_city.py:
metres, x east, z south, true north up, origin at Independence Square (Trade and Tryon)."""
import json, math, os, re
from shapely.geometry import LineString, MultiPolygon, Point, Polygon, box
from shapely.ops import polygonize, unary_union

HERE = os.path.dirname(os.path.abspath(__file__))
RAW = os.path.join(HERE, "..", "raw", "charlotte")
OUT = os.path.join(HERE, "..", "..", "..", "data", "charlotte")
LON0, LAT0 = -80.84313, 35.22711
KX = 111412.84 * math.cos(math.radians(LAT0)) - 93.5 * math.cos(3 * math.radians(LAT0))
KZ = 111132.95 - 559.85 * math.cos(2 * math.radians(LAT0))
def proj(lon, lat): return (lon - LON0) * KX, -(lat - LAT0) * KZ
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

def number(v):
    try: return float(v)
    except (TypeError, ValueError): return None

STADIUM, ARENA, DECK, BALLFIELD = 180768146, 773909122, 834013541, 1553955043
BALLPARK = set(range(1553955034, 1553955066))
VENUES = {STADIUM, ARENA, DECK}
VENUE_PARTS = BALLPARK | set(range(1306253435, 1306254410)) | {BALLFIELD}
# Footprints whose ground is levelled: id -> blend width in metres.
PADS = {STADIUM: 26.0, BALLFIELD: 22.0, DECK: 12.0, ARENA: 14.0}

def look(b):
    """A year that gives the generators the right era of building. For styling only, not a record of when anything was built."""
    y = number((b["t"].get("start_date") or "")[:4]); r = (b["id"] * 7919 % 997) / 997
    if y: return int(y)
    if b["t"].get("building:material") == "glass": return 1995
    if b["home"] or b["kind"] == "church" or b["h"] < 9: return 1915 + int(35 * r)
    return 1955 + int(33 * r) if r < .8 else 1992
