#!/usr/bin/env python3
"""Real OSM Retail POI, Modern Names, Material & Roof-Shape Enricher for Endless Drive.

Parses already-downloaded raw OSM/city building files under `tools/mapdata/raw/<city>/`
(and optionally queries Overpass API for live retail POIs via `--fetch <city> <S,W,N,E>`)
to produce a structured per-city `retail_meta.json`:
  - Real modern business names & categories per spatial street block
  - Real OSM `building:material` & `building:colour` palettes
  - Real OSM `roof:shape` & `building:levels` / `height` statistics

CLI usage:
    tools/.venv/bin/python tools/mapdata/osm_enrich.py --inspect manhattan london paris tokyo sf
    tools/.venv/bin/python tools/mapdata/osm_enrich.py --write london paris tokyo sf manhattan
    tools/.venv/bin/python tools/mapdata/osm_enrich.py --fetch paris 48.84,2.30,48.88,2.38
"""

from __future__ import annotations

import argparse
import json
import math
import os
import re
import statistics
import sys
import time
import urllib.parse
import urllib.request
from collections import Counter, defaultdict
from typing import Any

HERE = os.path.dirname(os.path.abspath(__file__))
RAW_DIR = os.path.join(HERE, "raw")
OVERPASS_URL = "https://overpass-api.de/api/interpreter"

# ---------------------------------------------------------------------------
# Normalization tables
# ---------------------------------------------------------------------------

RETAIL_CATEGORIES = (
    "cafe",
    "restaurant",
    "boutique",
    "bookstore",
    "bakery",
    "bar",
    "pharmacy",
    "gallery",
    "electronics",
    "cinema",
)

SHOP_TO_CATEGORY = {
    "coffee": "cafe",
    "tea": "cafe",
    "cafe": "cafe",
    "bakery": "bakery",
    "pastry": "bakery",
    "confectionery": "bakery",
    "chocolate": "bakery",
    "ice_cream": "cafe",
    "deli": "restaurant",
    "greengrocer": "bakery",
    "butcher": "restaurant",
    "seafood": "restaurant",
    "cheese": "bakery",
    "wine": "bar",
    "alcohol": "bar",
    "beverages": "bar",
    "clothes": "boutique",
    "fashion": "boutique",
    "boutique": "boutique",
    "shoes": "boutique",
    "jewelry": "boutique",
    "jewellery": "boutique",
    "bag": "boutique",
    "watches": "boutique",
    "perfumery": "boutique",
    "cosmetics": "boutique",
    "tailor": "boutique",
    "department_store": "boutique",
    "gift": "boutique",
    "florist": "boutique",
    "antiques": "gallery",
    "art": "gallery",
    "frame": "gallery",
    "books": "bookstore",
    "stationery": "bookstore",
    "newsagent": "bookstore",
    "music": "bookstore",
    "comics": "bookstore",
    "chemist": "pharmacy",
    "pharmacy": "pharmacy",
    "optician": "pharmacy",
    "herbalist": "pharmacy",
    "electronics": "electronics",
    "computer": "electronics",
    "mobile_phone": "electronics",
    "hifi": "electronics",
    "camera": "electronics",
    "video_games": "electronics",
    "appliance": "electronics",
}

AMENITY_TO_CATEGORY = {
    "cafe": "cafe",
    "ice_cream": "cafe",
    "restaurant": "restaurant",
    "fast_food": "restaurant",
    "food_court": "restaurant",
    "bistro": "restaurant",
    "bar": "bar",
    "pub": "bar",
    "biergarten": "bar",
    "nightclub": "bar",
    "pharmacy": "pharmacy",
    "cinema": "cinema",
    "theatre": "cinema",
    "arts_centre": "gallery",
    "library": "bookstore",
    "bakery": "bakery",
    "books": "bookstore",
    "bank": "boutique",
}

TOURISM_TO_CATEGORY = {
    "gallery": "gallery",
    "museum": "gallery",
}

MATERIAL_CANON = {
    "brick": "brick",
    "bricks": "brick",
    "red_brick": "brick",
    "clinker": "brick",
    "terracotta": "brick",
    "limestone": "limestone",
    "ashlar": "limestone",
    "chalk": "limestone",
    "travertine": "limestone",
    "sandstone": "sandstone",
    "brownstone": "sandstone",
    "stone": "stone",
    "granite": "stone",
    "marble": "stone",
    "slate": "stone",
    "glass": "glass",
    "mirror_glass": "glass",
    "curtain_wall": "glass",
    "concrete": "concrete",
    "cement_block": "concrete",
    "panel": "concrete",
    "precast": "concrete",
    "plaster": "plaster",
    "stucco": "plaster",
    "render": "plaster",
    "rendered": "plaster",
    "metal": "metal",
    "steel": "metal",
    "aluminium": "metal",
    "aluminum": "metal",
    "copper": "metal",
    "zinc": "metal",
    "iron": "metal",
    "wood": "wood",
    "timber": "wood",
    "timber_framing": "wood",
    "clapboard": "wood",
    "vinyl": "plaster",
}

ROOF_CANON = {
    "flat": "flat",
    "gabled": "gabled",
    "gable": "gabled",
    "hipped": "hipped",
    "hip": "hipped",
    "half-hipped": "hipped",
    "mansard": "mansard",
    "pyramidal": "pyramidal",
    "pyramid": "pyramidal",
    "dome": "dome",
    "onion": "dome",
    "skillion": "skillion",
    "lean_to": "skillion",
    "gambrel": "gambrel",
    "round": "round",
    "barrel": "round",
    "sawtooth": "sawtooth",
    "saltbox": "gabled",
    "double_saltbox": "gabled",
    "quadruple_saltbox": "hipped",
    "many": "complex",
}

CSS_COLORS = {
    "white": "#f2efe9",
    "ivory": "#f5f1e6",
    "cream": "#efe6d2",
    "beige": "#d9ccb4",
    "tan": "#c9b393",
    "sand": "#d6c39e",
    "wheat": "#dfc89e",
    "khaki": "#c4b487",
    "yellow": "#e0c46c",
    "lightyellow": "#eee2b4",
    "gold": "#cfa44c",
    "ochre": "#c88a3b",
    "orange": "#cc7844",
    "terracotta": "#b85c42",
    "salmon": "#d4856e",
    "pink": "#d8a5a8",
    "red": "#9e4238",
    "darkred": "#74302a",
    "brick": "#9a4a3a",
    "maroon": "#6d3234",
    "brown": "#7d5b44",
    "saddlebrown": "#7a4e32",
    "sienna": "#8c4f34",
    "peru": "#a87048",
    "burlywood": "#cca982",
    "grey": "#8d9094",
    "gray": "#8d9094",
    "lightgrey": "#bcc0c4",
    "lightgray": "#bcc0c4",
    "darkgrey": "#5c6066",
    "darkgray": "#5c6066",
    "silver": "#b4b8be",
    "slategray": "#6a7582",
    "slategrey": "#6a7582",
    "dimgray": "#5e6064",
    "dimgrey": "#5e6064",
    "black": "#2b2e34",
    "charcoal": "#353940",
    "blue": "#4c6d8c",
    "lightblue": "#8fb0c9",
    "steelblue": "#527494",
    "navy": "#2e3f5c",
    "teal": "#3e6e72",
    "green": "#54765a",
    "lightgreen": "#8eb092",
    "olive": "#747850",
    "purple": "#6e5478",
}

# Clean modern fallback storefront names by city (used ONLY to supplement blocks lacking OSM POI tags)
MODERN_CITY_FALLBACKS = {
    "manhattan": {
        "cafe": ["Blue Bottle Coffee", "Stumptown Roasters", "La Colombe", "Balthazar Espresso", "Abraco Coffee"],
        "restaurant": ["Balthazar Bistro", "Katz's Delicatessen", "Via Carota", "Gramercy Tavern", "Joe's Pizza"],
        "boutique": ["Mercer Street Goods", "SoHo Tailors", "Crosby Atelier", "Bowery Supply Co."],
        "bookstore": ["Strand Book Store", "McNally Jackson", "Three Lives Books"],
        "bakery": ["Levain Bakery", "Dominique Ansel", "Sullivan Street Bakery"],
        "bar": ["Employees Only", "Attaboy Lounge", "Ear Inn", "Bemelmans Bar"],
        "pharmacy": ["C.O. Bigelow", "Thompson Apothecary", "Bleecker Pharmacy"],
        "gallery": ["Chelsea Contemporary", "Mercer Art Space", "Dia Beacon Gallery"],
        "electronics": ["B&H Photo Video", "Canal Street Hi-Fi", "Astor Audio"],
        "cinema": ["IFC Center", "Film Forum", "Angelika Film Center"],
    },
    "london": {
        "cafe": ["Monmouth Coffee", "WatchHouse Espresso", "Ozone Coffee", "Bar Italia"],
        "restaurant": ["Dishoom Soho", "Padella Pasta", "St. John Smithfield", "Hawksmoor"],
        "boutique": ["Savile Row Bespoke", "Carnaby Goods", "Liberty Haberdashery"],
        "bookstore": ["Daunt Books", "Foyles Charing Cross", "Hatchards Piccadilly"],
        "bakery": ["Gail's Bakery", "Bageriet Soho", "St. John Bakery"],
        "bar": ["The French House", "Ye Olde Cheshire Cheese", "Swift Soho"],
        "pharmacy": ["John Bell & Croyden", "Mayfair Chemist", "Bloomsbury Apothecary"],
        "gallery": ["White Cube Gallery", "Serpentine Pavilion", "Cork Street Fine Art"],
        "electronics": ["Tottenham Court Audio", "Soho Camera Works", "Denmark Street Guitars"],
        "cinema": ["Curzon Soho", "Prince Charles Cinema", "Everyman Screen"],
    },
    "paris": {
        "cafe": ["Cafe de Flore", "Les Deux Magots", "Coutume Cafe", "Cafe Kitsune"],
        "restaurant": ["Bouillon Chartier", "Le Comptoir du Relais", "Bistrot Paul Bert", "L'As du Fallafel"],
        "boutique": ["Merci Marais", "Officine Universelle", "Atelier Saint-Germain"],
        "bookstore": ["Shakespeare and Company", "Librairie Galignani", "OFR Paris"],
        "bakery": ["Poilane Boulangerie", "Du Pain et des Idees", "Maison Landemaine"],
        "bar": ["Harry's New York Bar", "Le Baron Rouge", "Candelaria"],
        "pharmacy": ["Citypharma Saint-Germain", "Pharmacie du Marais", "Pharmacie Monge"],
        "gallery": ["Galerie Perrotin", "Palais de Tokyo Shop", "Galerie Kamel Mennour"],
        "electronics": ["Fnac Montparnasse", "Son-Video Paris", "Bastille Photo"],
        "cinema": ["Le Grand Rex", "Cinema du Pantheon", "MK2 Bibliotheque"],
    },
    "tokyo": {
        "cafe": ["Koffee Mameya", "Fuglen Tokyo", "Blue Bottle Kiyosumi", "Cafe de L'Ambre"],
        "restaurant": ["Ichiran Ramen", "Afuri Yuzu Ramen", "Tsukiji Sushiko", "Maisen Tonkatsu"],
        "boutique": ["Beams Shibuya", "Kapital Aoyama", "Porter Omotesando", "United Arrows"],
        "bookstore": ["Tsutaya Books Daikanyama", "Kinokuniya Shinjuku", "Jimbocho Books"],
        "bakery": ["Amam Dacotan", "Bricolage Bread", "Kimuraya Ginza"],
        "bar": ["Bar Benfiddich", "Bar Trench", "Golden Gai Albatross", "High Five Ginza"],
        "pharmacy": ["Matsumoto Kiyoshi", "Ainz & Tulpe", "Welcia Shibuya"],
        "gallery": ["Mori Art Center", "21_21 Design Sight", "Watari-um Gallery"],
        "electronics": ["Yodobashi Akiba", "Bic Camera Shinjuku", "Map Camera"],
        "cinema": ["Toho Cinemas Shinjuku", "Eurospace Shibuya", "Human Trust Cinema"],
    },
    "sf": {
        "cafe": ["Sightglass Coffee", "Tartine Manufactory", "Ritual Coffee", "Caffe Trieste"],
        "restaurant": ["Swan Oyster Depot", "Zuni Cafe", "Nopa Kitchen", "Golden Boy Pizza"],
        "boutique": ["Unionmade Goods", "Taylor Stitch", "Heath Ceramics", "Hayes Valley Atelier"],
        "bookstore": ["City Lights Books", "Green Apple Books", "Dog Eared Books"],
        "bakery": ["Tartine Bakery", "B. Patisserie", "Arsicault Bakery"],
        "bar": ["Vesuvio Cafe", "Smuggler's Cove", "Trick Dog", "Specs Twelve Adler"],
        "pharmacy": ["Noe Valley Apothecary", "Castro Street Pharmacy", "Fillmore Chemist"],
        "gallery": ["Fraenkel Gallery", "Minnesota Street Project", "Ratio 3"],
        "electronics": ["Glass Key Photo", "Mission Hi-Fi", "Amoeba Music"],
        "cinema": ["Castro Theatre", "Roxie Theater", "Alamo Drafthouse"],
    },
}

HEX_RE = re.compile(r"^#?([0-9a-fA-F]{6}|[0-9a-fA-F]{3})$")
NUM_RE = re.compile(r"[-+]?\d+(?:\.\d+)?")


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

def normalize_colour(raw: str | None) -> str | None:
    if not raw:
        return None
    s = str(raw).strip().lower().replace(" ", "").replace("_", "").replace("-", "")
    if not s:
        return None
    if s in CSS_COLORS:
        return CSS_COLORS[s]
    m = HEX_RE.match(s)
    if m:
        h = m.group(1).lower()
        if len(h) == 3:
            h = "".join(c * 2 for c in h)
        return "#" + h
    # Partial colour word match (e.g., "light brown", "red brick")
    for k, v in CSS_COLORS.items():
        if k in s:
            return v
    return None


def normalize_material(raw: str | None) -> str | None:
    if not raw:
        return None
    s = str(raw).strip().lower().split(";")[0].strip().replace(" ", "_").replace("-", "_")
    if not s:
        return None
    if s in MATERIAL_CANON:
        return MATERIAL_CANON[s]
    for k, v in MATERIAL_CANON.items():
        if k in s:
            return v
    return "other"


def normalize_roof(raw: str | None) -> str | None:
    if not raw:
        return None
    s = str(raw).strip().lower().split(";")[0].strip()
    if not s:
        return None
    if s in ROOF_CANON:
        return ROOF_CANON[s]
    return "other"


def parse_height_m(tags: dict[str, Any]) -> float | None:
    raw = tags.get("height") or tags.get("building:height")
    if raw is None:
        return None
    s = str(raw).strip().lower()
    m = NUM_RE.search(s)
    if not m:
        return None
    val = float(m.group(0))
    if val <= 0 or val > 1000:
        return None
    if "ft" in s or "'" in s:
        val *= 0.3048
    return round(val, 2)


def parse_levels(tags: dict[str, Any]) -> float | None:
    raw = tags.get("building:levels")
    if raw is None:
        return None
    m = NUM_RE.search(str(raw))
    if not m:
        return None
    val = float(m.group(0))
    if val <= 0 or val > 180:
        return None
    return val


def clean_business_name(raw: str | None) -> str | None:
    if not raw:
        return None
    name = " ".join(str(raw).strip().split())
    if len(name) < 2 or len(name) > 48:
        return None
    if "http://" in name or "https://" in name or "@" in name:
        return None
    # Reject pure numbers or address-only labels
    if name.replace(" ", "").replace("-", "").replace("#", "").isdigit():
        return None
    # Reject control characters
    if any(ord(ch) < 32 for ch in name):
        return None
    return name


def classify_retail(tags: dict[str, Any]) -> str | None:
    shop = str(tags.get("shop", "")).strip().lower()
    if shop:
        if shop in SHOP_TO_CATEGORY:
            return SHOP_TO_CATEGORY[shop]
        if shop not in ("no", "vacant", "empty"):
            return "boutique"
    amenity = str(tags.get("amenity", "")).strip().lower()
    if amenity in AMENITY_TO_CATEGORY:
        return AMENITY_TO_CATEGORY[amenity]
    tourism = str(tags.get("tourism", "")).strip().lower()
    if tourism in TOURISM_TO_CATEGORY:
        return TOURISM_TO_CATEGORY[tourism]
    # Infer from building type + name when commercial retail
    btype = str(tags.get("building", "")).strip().lower()
    if btype in ("retail", "commercial") and tags.get("name"):
        low = str(tags["name"]).lower()
        if any(w in low for w in ("cafe", "café", "coffee", "espresso", "roast")):
            return "cafe"
        if any(w in low for w in ("book", "librairie", "press")):
            return "bookstore"
        if any(w in low for w in ("bake", "boulangerie", "patisserie")):
            return "bakery"
        if any(w in low for w in ("cinema", "theater", "theatre")):
            return "cinema"
        if any(w in low for w in ("gallery", "museum", "art")):
            return "gallery"
        if any(w in low for w in ("pharm", "chemist", "drug")):
            return "pharmacy"
        if any(w in low for w in ("bar", "pub", "tavern", "lounge")):
            return "bar"
        if any(w in low for w in ("bistro", "grill", "kitchen", "ramen", "sushi", "pizza", "diner", "restaurant")):
            return "restaurant"
    return None


def element_center(el: dict[str, Any]) -> tuple[float, float] | None:
    if "lat" in el and "lon" in el:
        return float(el["lat"]), float(el["lon"])
    b = el.get("bounds")
    if b and "minlat" in b:
        return (float(b["minlat"]) + float(b["maxlat"])) * 0.5, (float(b["minlon"]) + float(b["maxlon"])) * 0.5
    geom = el.get("geometry")
    if geom:
        pts = [(g["lat"], g["lon"]) for g in geom if isinstance(g, dict) and "lat" in g]
        if pts:
            return sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts)
    return None


def block_key(lat: float, lon: float, step_deg: float = 0.0015) -> str:
    """~150m spatial street-block key."""
    return f"{int(math.floor(lat / step_deg))},{int(math.floor(lon / step_deg))}"


def percentile(vals: list[float], pct: float) -> float:
    if not vals:
        return 0.0
    s = sorted(vals)
    idx = min(len(s) - 1, max(0, int(round((len(s) - 1) * pct))))
    return round(s[idx], 2)


# ---------------------------------------------------------------------------
# Core Enricher
# ---------------------------------------------------------------------------

def discover_sources(city: str) -> dict[str, list[str]]:
    cdir = os.path.join(RAW_DIR, city)
    sources = {"osm_buildings": [], "osm_pois": [], "osm_roads": [], "nyc_buildings": []}

    b_osm = os.path.join(cdir, "buildings.json")
    if os.path.isfile(b_osm):
        sources["osm_buildings"].append(b_osm)

    p_osm = os.path.join(cdir, "pois.json")
    if os.path.isfile(p_osm):
        sources["osm_pois"].append(p_osm)

    r_osm = os.path.join(cdir, "roads.json")
    if os.path.isfile(r_osm):
        sources["osm_roads"].append(r_osm)

    # Manhattan uses NYC OpenData footprints in raw/bld_0.json & raw/bld_25000.json + raw/roads.json
    if city == "manhattan":
        for fname in ("bld_0.json", "bld_25000.json"):
            fp = os.path.join(RAW_DIR, fname)
            if os.path.isfile(fp):
                sources["nyc_buildings"].append(fp)
        root_roads = os.path.join(RAW_DIR, "roads.json")
        if not sources["osm_roads"] and os.path.isfile(root_roads):
            sources["osm_roads"].append(root_roads)

    return sources


def enrich_city(city: str, include_fallbacks: bool = True) -> dict[str, Any]:
    sources = discover_sources(city)
    total_buildings = 0
    material_counts: Counter[str] = Counter()
    colour_counts: Counter[str] = Counter()
    roof_colour_counts: Counter[str] = Counter()
    roof_shape_counts: Counter[str] = Counter()
    category_counts: Counter[str] = Counter()
    heights: list[float] = []
    levels_list: list[float] = []
    years: list[int] = []

    blocks_raw: dict[str, dict[str, Any]] = defaultdict(lambda: {
        "lats": [],
        "lons": [],
        "streets": Counter(),
        "materials": Counter(),
        "roofs": Counter(),
        "colours": Counter(),
        "heights": [],
        "levels": [],
        "businesses": [],
        "seen_names": set(),
    })

    real_poi_count = 0
    unique_real_names: set[str] = set()
    names_by_cat: dict[str, Counter[str]] = defaultdict(Counter)

    def record_osm_element(el: dict[str, Any], is_building_file: bool) -> None:
        nonlocal total_buildings, real_poi_count
        tags = el.get("tags")
        if not tags:
            return
        center = element_center(el)
        bk = block_key(center[0], center[1]) if center else None
        blk = blocks_raw[bk] if bk else None
        if blk and center:
            blk["lats"].append(center[0])
            blk["lons"].append(center[1])

        is_bldg = is_building_file or ("building" in tags) or ("building:part" in tags)
        if is_bldg:
            total_buildings += 1
            mat = normalize_material(tags.get("building:material") or tags.get("building:facade:material"))
            if mat:
                material_counts[mat] += 1
                if blk:
                    blk["materials"][mat] += 1

            col = normalize_colour(tags.get("building:colour") or tags.get("building:color"))
            if col:
                colour_counts[col] += 1
                if blk:
                    blk["colours"][col] += 1

            rcol = normalize_colour(tags.get("roof:colour") or tags.get("roof:color"))
            if rcol:
                roof_colour_counts[rcol] += 1

            rshape = normalize_roof(tags.get("roof:shape"))
            if rshape:
                roof_shape_counts[rshape] += 1
                if blk:
                    blk["roofs"][rshape] += 1

            h_m = parse_height_m(tags)
            if h_m is not None:
                heights.append(h_m)
                if blk:
                    blk["heights"].append(h_m)

            lvl = parse_levels(tags)
            if lvl is not None:
                levels_list.append(lvl)
                if blk:
                    blk["levels"].append(lvl)

        street = tags.get("addr:street")
        if street and blk:
            blk["streets"][str(street).strip()] += 1

        # Retail POI & modern name extraction
        cat = classify_retail(tags)
        name = clean_business_name(tags.get("name:en") or tags.get("name"))
        if cat and name:
            real_poi_count += 1
            category_counts[cat] += 1
            unique_real_names.add(name)
            names_by_cat[cat][name] += 1
            if blk and name.lower() not in blk["seen_names"]:
                blk["seen_names"].add(name.lower())
                blk["businesses"].append({
                    "name": name,
                    "category": cat,
                    "source": "osm",
                    "lat": round(center[0], 6) if center else None,
                    "lon": round(center[1], 6) if center else None,
                })

    # 1. Parse OSM buildings & fetched POI files
    for path in sources["osm_buildings"]:
        with open(path, "r", encoding="utf-8") as f:
            data = json.load(f)
        for el in data.get("elements", []):
            record_osm_element(el, is_building_file=True)

    for path in sources["osm_pois"]:
        with open(path, "r", encoding="utf-8") as f:
            data = json.load(f)
        for el in data.get("elements", []):
            record_osm_element(el, is_building_file=False)

    # 2. Parse NYC OpenData building footprints (for Manhattan)
    for path in sources["nyc_buildings"]:
        with open(path, "r", encoding="utf-8") as f:
            rows = json.load(f)
        for row in rows:
            total_buildings += 1
            h_ft = row.get("height_roof")
            h_m = None
            if h_ft is not None:
                try:
                    val = float(h_ft) * 0.3048
                    if 1.0 <= val <= 700.0:
                        h_m = round(val, 2)
                        heights.append(h_m)
                except (ValueError, TypeError):
                    pass

            yr = None
            raw_yr = row.get("construction_year")
            if raw_yr:
                try:
                    y_int = int(raw_yr)
                    if 1700 <= y_int <= 2030:
                        yr = y_int
                        years.append(yr)
                except (ValueError, TypeError):
                    pass

            # Extract centroid from first ring coordinate for block indexing
            center = None
            geom = row.get("the_geom")
            if isinstance(geom, dict):
                coords = geom.get("coordinates")
                if coords and coords[0] and coords[0][0]:
                    pt = coords[0][0][0]
                    if isinstance(pt, list) and len(pt) >= 2:
                        center = (float(pt[1]), float(pt[0]))
            if center:
                bk = block_key(center[0], center[1])
                blk = blocks_raw[bk]
                blk["lats"].append(center[0])
                blk["lons"].append(center[1])
                if h_m is not None:
                    blk["heights"].append(h_m)
                    blk["levels"].append(max(1.0, round(h_m / 3.6, 1)))

    # 3. Extract real street names from roads.json to enrich blocks with zero addr:street tags
    street_names_seen: set[str] = set()
    for path in sources["osm_roads"]:
        with open(path, "r", encoding="utf-8") as f:
            data = json.load(f)
        for el in data.get("elements", []):
            tags = el.get("tags")
            if not tags or "name" not in tags:
                continue
            sname = str(tags["name"]).strip()
            if not sname:
                continue
            street_names_seen.add(sname)
            center = element_center(el)
            if center:
                bk = block_key(center[0], center[1])
                if bk in blocks_raw:
                    blocks_raw[bk]["streets"][sname] += 1

    # 4. Assemble clean spatial block summaries
    blocks_out: dict[str, dict[str, Any]] = {}
    fallback_bank = MODERN_CITY_FALLBACKS.get(city, MODERN_CITY_FALLBACKS["manhattan"])
    fallback_used = 0

    for bk, blk in blocks_raw.items():
        if not blk["lats"]:
            continue
        clat = round(sum(blk["lats"]) / len(blk["lats"]), 5)
        clon = round(sum(blk["lons"]) / len(blk["lons"]), 5)
        businesses = blk["businesses"][:12]

        # If a block has buildings but no OSM POI tags yet, supply 2 deterministic modern fallback names
        if include_fallbacks and not businesses and (blk["heights"] or blk["streets"]):
            h_seed = abs(hash(f"{city}:{bk}"))
            for k in range(2):
                cat = RETAIL_CATEGORIES[(h_seed + k * 3) % len(RETAIL_CATEGORIES)]
                pool = fallback_bank.get(cat, ["Metro Market"])
                name = pool[(h_seed // 7 + k) % len(pool)]
                businesses.append({
                    "name": name,
                    "category": cat,
                    "source": "curated_modern",
                    "lat": clat,
                    "lon": clon,
                })
                fallback_used += 1

        entry: dict[str, Any] = {
            "center": [clat, clon],
            "streets": [s for s, _ in blk["streets"].most_common(3)],
            "businesses": businesses,
        }
        if blk["materials"]:
            entry["dominant_material"] = blk["materials"].most_common(1)[0][0]
        if blk["roofs"]:
            entry["dominant_roof"] = blk["roofs"].most_common(1)[0][0]
        if blk["colours"]:
            entry["palette_hex"] = [c for c, _ in blk["colours"].most_common(4)]
        if blk["heights"]:
            entry["median_height_m"] = round(statistics.median(blk["heights"]), 1)
        if blk["levels"]:
            entry["median_levels"] = round(statistics.median(blk["levels"]), 1)
        blocks_out[bk] = entry

    sample_names: dict[str, list[str]] = {}
    for cat in RETAIL_CATEGORIES:
        real_top = [n for n, _ in names_by_cat[cat].most_common(10)]
        if real_top:
            sample_names[cat] = real_top
        elif include_fallbacks:
            sample_names[cat] = list(fallback_bank.get(cat, []))[:5]
        else:
            sample_names[cat] = []

    mat_total = sum(material_counts.values())
    col_total = sum(colour_counts.values())
    roof_total = sum(roof_shape_counts.values())
    denom = max(total_buildings, 1)

    return {
        "city": city,
        "sources": {k: [os.path.relpath(p, HERE) for p in v] for k, v in sources.items() if v},
        "summary": {
            "buildings_total": total_buildings,
            "blocks_total": len(blocks_out),
            "streets_named": len(street_names_seen),
            "osm_retail_pois": real_poi_count,
            "osm_unique_business_names": len(unique_real_names),
            "curated_fallback_entries": fallback_used,
            "material_tagged": mat_total,
            "material_coverage_pct": round(100.0 * mat_total / denom, 2),
            "colour_tagged": col_total,
            "colour_coverage_pct": round(100.0 * col_total / denom, 2),
            "roof_shape_tagged": roof_total,
            "roof_shape_coverage_pct": round(100.0 * roof_total / denom, 2),
            "height_tagged": len(heights),
            "height_coverage_pct": round(100.0 * len(heights) / denom, 2),
            "levels_tagged": len(levels_list),
            "levels_coverage_pct": round(100.0 * len(levels_list) / denom, 2),
            "height_stats_m": {
                "min": round(min(heights), 1) if heights else 0.0,
                "median": round(statistics.median(heights), 1) if heights else 0.0,
                "p90": percentile(heights, 0.90),
                "max": round(max(heights), 1) if heights else 0.0,
            },
            "levels_stats": {
                "min": round(min(levels_list), 1) if levels_list else 0.0,
                "median": round(statistics.median(levels_list), 1) if levels_list else 0.0,
                "p90": percentile(levels_list, 0.90),
                "max": round(max(levels_list), 1) if levels_list else 0.0,
            },
        },
        "materials": dict(material_counts.most_common()),
        "colours": dict(colour_counts.most_common(24)),
        "roof_colours": dict(roof_colour_counts.most_common(12)),
        "roof_shapes": dict(roof_shape_counts.most_common()),
        "categories": dict(category_counts.most_common()),
        "sample_names_by_category": sample_names,
        "blocks": blocks_out,
    }


def fetch_pois(city: str, bbox: str, timeout: int = 75) -> str:
    """Query Overpass API for retail shops & amenities in bbox (S,W,N,E) and save to raw/<city>/pois.json."""
    out_dir = os.path.join(RAW_DIR, city)
    os.makedirs(out_dir, exist_ok=True)
    out_path = os.path.join(out_dir, "pois.json")

    amenity_rx = "^(cafe|restaurant|bar|pub|fast_food|cinema|pharmacy|bank|bakery|books|ice_cream|theatre|arts_centre)$"
    query = (
        f"[out:json][timeout:{timeout}][bbox:{bbox}];"
        f"("
        f'node["shop"];way["shop"];'
        f'node["amenity"~"{amenity_rx}"];way["amenity"~"{amenity_rx}"];'
        f'node["tourism"~"^(gallery|museum)$"];'
        f");"
        f"out center tags;"
    )
    body = urllib.parse.urlencode({"data": query}).encode("utf-8")
    req = urllib.request.Request(
        OVERPASS_URL,
        data=body,
        headers={"User-Agent": "endless-drive-osm-enrich/1.0"},
    )
    last_err: Exception | None = None
    for attempt in range(1, 4):
        try:
            with urllib.request.urlopen(req, timeout=timeout + 10) as resp:
                raw = resp.read()
            parsed = json.loads(raw.decode("utf-8"))
            if "elements" not in parsed or "remark" in parsed:
                raise RuntimeError(f"Overpass returned incomplete payload: {parsed.get('remark', 'no elements')}")
            with open(out_path, "wb") as f:
                f.write(raw)
            print(f"[FETCH] {city}: saved {len(parsed['elements'])} OSM retail POIs -> {out_path}")
            return out_path
        except Exception as exc:
            last_err = exc
            print(f"[FETCH] {city} attempt {attempt} failed: {exc}", file=sys.stderr)
            time.sleep(attempt * 3)
    raise RuntimeError(f"Overpass fetch failed for {city}: {last_err}")


def write_retail_meta(city: str, meta: dict[str, Any], out_path: str | None = None) -> str:
    if out_path is None:
        cdir = os.path.join(RAW_DIR, city)
        os.makedirs(cdir, exist_ok=True)
        out_path = os.path.join(cdir, "retail_meta.json")
    with open(out_path, "w", encoding="utf-8") as f:
        json.dump(meta, f, ensure_ascii=False, indent=2)
    return out_path


def print_inspection_report(metas: list[dict[str, Any]]) -> None:
    print("=" * 96)
    print(f"{'CITY':<11} {'BLDGS':>8} {'POIS':>6} {'NAMES':>6} {'MAT%':>6} {'COL%':>6} {'ROOF%':>6} {'LVL%':>6} {'H_MED':>6} {'H_P90':>6}")
    print("-" * 96)
    for m in metas:
        s = m["summary"]
        hs = s["height_stats_m"]
        print(
            f"{m['city']:<11} {s['buildings_total']:>8d} {s['osm_retail_pois']:>6d} "
            f"{s['osm_unique_business_names']:>6d} {s['material_coverage_pct']:>5.1f}% "
            f"{s['colour_coverage_pct']:>5.1f}% {s['roof_shape_coverage_pct']:>5.1f}% "
            f"{s['levels_coverage_pct']:>5.1f}% {hs['median']:>5.1f}m {hs['p90']:>5.1f}m"
        )
    print("=" * 96)

    for m in metas:
        city = m["city"]
        top_mats = ", ".join(f"{k}:{v}" for k, v in list(m["materials"].items())[:6]) or "(none in local raw)"
        top_roofs = ", ".join(f"{k}:{v}" for k, v in list(m["roof_shapes"].items())[:6]) or "(none in local raw)"
        top_cols = ", ".join(f"{k}:{v}" for k, v in list(m["colours"].items())[:6]) or "(none in local raw)"
        top_cats = ", ".join(f"{k}:{v}" for k, v in list(m["categories"].items())[:6]) or "(none in local raw — use --fetch)"
        real_samples = []
        for cat in RETAIL_CATEGORIES:
            if m["categories"].get(cat, 0) > 0:
                names = m["sample_names_by_category"].get(cat, [])[:2]
                for n in names:
                    real_samples.append(f"{n} [{cat}]")
        print(f"\n[{city.upper()}] blocks={m['summary']['blocks_total']}  named_streets={m['summary']['streets_named']}")
        print(f"  Materials : {top_mats}")
        print(f"  Colours   : {top_cols}")
        print(f"  Roofs     : {top_roofs}")
        print(f"  Retail    : {top_cats}")
        if real_samples:
            print(f"  Real Names: {', '.join(real_samples[:8])}")
        else:
            fb = [m["sample_names_by_category"][c][0] for c in RETAIL_CATEGORIES[:5] if m["sample_names_by_category"].get(c)]
            print(f"  Modern FB : {', '.join(fb)}")


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description="OSM Retail POI, Modern Names, Material & Roof-Shape Enricher")
    ap.add_argument("--inspect", nargs="+", metavar="CITY", help="Inspect local raw OSM files for one or more cities")
    ap.add_argument("--write", nargs="+", metavar="CITY", help="Enrich and write retail_meta.json for cities")
    ap.add_argument("--fetch", nargs=2, metavar=("CITY", "BBOX"), help="Fetch Overpass POIs for CITY in S,W,N,E bbox")
    ap.add_argument("--out", metavar="PATH", help="Optional explicit output JSON path (single city)")
    ap.add_argument("--no-fallback", action="store_true", help="Omit curated modern fallback names when OSM has none")
    args = ap.parse_args(argv)

    if args.fetch:
        city, bbox = args.fetch
        fetch_pois(city, bbox)
        meta = enrich_city(city, include_fallbacks=not args.no_fallback)
        out_p = write_retail_meta(city, meta, args.out)
        print_inspection_report([meta])
        print(f"\nWrote -> {out_p}")
        return 0

    if args.write:
        metas = []
        for c in args.write:
            meta = enrich_city(c, include_fallbacks=not args.no_fallback)
            out_p = write_retail_meta(c, meta, args.out if len(args.write) == 1 else None)
            metas.append(meta)
            print(f"[WRITE] {c} -> {out_p} ({meta['summary']['blocks_total']} blocks)")
        print_inspection_report(metas)
        return 0

    if args.inspect:
        metas = [enrich_city(c, include_fallbacks=not args.no_fallback) for c in args.inspect]
        print_inspection_report(metas)
        return 0

    ap.print_help()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
