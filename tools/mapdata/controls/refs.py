"""Which route markers each map needs."""
import collections, json, os, re
HERE = os.path.dirname(os.path.abspath(__file__)); RAW = os.path.join(HERE, "..", "raw")
ROADS = {"manhattan": "roads.json", "charlotte": "charlotte/roads.json", "miami": "miami/roads.json", "valley": "valley/roads.json", "dubai": "dubai/roads.json", "tokyo": "tokyo/roads.json", "vegas": "vegas/roads.json"}
EXTRA = [("CA", "1"), ("US", "1"), ("US", "421"), ("US", "221")]

def kind_of(city, ref):
    """OSM ref tag -> [(marker kind, number)]"""
    out = []
    for r in (ref or "").split(";"):
        r = r.strip()
        if city == "tokyo":
            if re.fullmatch(r"\d{1,3}", r): out.append(("JN" if int(r) < 300 else "JP", r))
        elif city == "dubai":
            if re.fullmatch(r"[DE] ?\d+", r): out.append(("E", r.replace(" ", "")))
        else:
            m = re.fullmatch(r"(I|US|SR|NY|NC|CA|FL) ?(A?\d+[A-Z]?)", r)
            if m: k = m[1]; out.append(("CA" if city == "valley" and k in ("SR", "CA") else "ST" if k in ("SR", "FL") else k, m[2]))
    return out

def all_refs():
    s = set(EXTRA)
    for c, p in ROADS.items():
        n = collections.Counter(kr for e in json.load(open(os.path.join(RAW, p)))["elements"] if e.get("tags", {}).get("highway") in ("motorway", "trunk", "primary", "secondary") for kr in kind_of(c, e["tags"].get("ref")))
        s |= {k for k, v in n.items() if v >= 6}
    return sorted(s)
