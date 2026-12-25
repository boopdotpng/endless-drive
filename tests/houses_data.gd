extends RefCounted
## Loads real buildings, roads and pools near a point as local metres (x east, z south).
static func load_area(region: String, lat: float, lon: float, radius: float) -> Dictionary:
	var kx := 111320.0 * cos(deg_to_rad(lat))
	var conv := func(g: Array) -> PackedVector2Array:
		var p := PackedVector2Array()
		for q: Dictionary in g:
			p.append(Vector2((q.lon - lon) * kx, -(q.lat - lat) * 110950.0))
		return p
	var dir := "res://tools/mapdata/raw/%s/" % region
	var res := {"buildings": [], "roads": [], "pools": []}
	for e: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(dir + "buildings.json")).elements:
		if not e.has("geometry"):
			continue
		var g: Dictionary = e.geometry[0]
		if absf((g.lon - lon) * kx) > radius or absf((g.lat - lat) * 110950.0) > radius or e.tags.has("building:part"):
			continue
		var p: PackedVector2Array = conv.call(e.geometry)
		res.buildings.append({"poly": p, "height": float(str(e.tags.get("height", "5")).get_slice(" ", 0)), "year": int(str(e.tags.get("start_date", "0")).left(4)), "tag": e.tags.get("building", "yes"),
			"units": int(e.tags.get("building:units", "1")), "levels": int(e.tags.get("building:levels", "0")), "id": int(e.id)})
	for e: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(dir + "roads.json")).elements:
		if not e.has("geometry") or not e.get("tags", {}).get("highway", "") in ["residential", "tertiary", "secondary", "primary", "unclassified", "living_street"]:
			continue
		var p: PackedVector2Array = conv.call(e.geometry)
		var close := false
		for q in p:
			if q.length() < radius * 1.8:
				close = true
		if close:
			res.roads.append({"points": p, "half": {"residential": 5.2, "tertiary": 6.5, "secondary": 9.0, "primary": 11.0}.get(e.tags.highway, 5.0), "id": int(e.id)})
	for e: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(dir + "land.json")).elements:
		if e.has("geometry") and e.get("tags", {}).get("leisure", "") == "swimming_pool":
			var p: PackedVector2Array = conv.call(e.geometry)
			if p[0].length() < radius * 1.5:
				res.pools.append(p)
	return res
