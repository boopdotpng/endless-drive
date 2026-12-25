extends "res://src/worlds/real_city/real_city.gd"
## Manhattan from the Battery to the Bronx, with its bridges, about 1986.
## Hand-made buildings, signs and bridges come from src/landmarks/nyc; far shores from src/skyline.
const BRIDGE_DECK := {"brooklyn_bridge": "brooklyn", "manhattan_bridge": "manhattan", "williamsburg_bridge": "williamsburg", "queensboro_bridge": "queensboro", "gw_bridge": "gwb"}

func _init() -> void:
	data_dir = "res://data/manhattan"

func _extras() -> void:
	var mats := NycLandmarks.materials()
	for e: Dictionary in NycLandmarks.ENTRIES:
		var p := NycLandmarks.map_pos(e.lat, e.lon)
		var opts := {}
		if BRIDGE_DECK.has(e.id) and meta.decks.has(BRIDGE_DECK[e.id]):
			opts.deck = _deck(meta.decks[BRIDGE_DECK[e.id]], p, deg_to_rad(e.heading))
		var y := 0.0 if NycLandmarks.at_water(e) else ground_y(p.x, p.y)
		var reach: float = 700.0 if e.mod == "Bridges" else 0.0
		add_model(e.id, NycLandmarks.xform(e, y), func(lod: int) -> Dictionary: return NycLandmarks.build(e.id, lod, opts), mats, NycLandmarks.LOD_NEAR + reach, NycLandmarks.LOD_MID + reach)
	if FileAccess.file_exists("res://src/landmarks/nyc/placements.json"):
		var groups := {}               ## [id, 512 m block] -> transforms, so each group is one draw per surface
		for q: Dictionary in NycLandmarks.placements():
			var k := "%s|%d|%d" % [q.id, floori(q.x / 512.0), floori(q.z / 512.0)]
			if not groups.has(k):
				groups[k] = []
			groups[k].append(Transform3D(Basis(Vector3.UP, -deg_to_rad(q.heading)) * Basis(Vector3.RIGHT, deg_to_rad(q.get("pitch", 0.0))), Vector3(q.x, ground_y(q.x, q.z) + q.y, q.z)))
		for k: String in groups:
			var id := k.get_slice("|", 0)
			add_group(groups[k], func(lod: int) -> Dictionary: return NycLandmarks.build(id, lod), mats, id)
	add_child(DistantCity.many([
		["carpet", 11500, 1500, {size = Vector2(9000, 17000), count = 9000, floor = false}],
		["carpet", -8500, -4000, {size = Vector2(9000, 22000), count = 9000, floor = false}],
		["carpet", 9500, -15500, {size = Vector2(9000, 9000), count = 5000, floor = false}],
		["airport", 9200, -2100, {heading = 0.75}],
		["mast", 4300, -9200, {count = 2, height = 60.0}]], {water_y = 0.0}))

## Road profile as (metres along the model's -Z, height), which the bridge models hang their cables on.
func _deck(d: Dictionary, at: Vector2, heading: float) -> PackedVector2Array:
	var o := PackedVector2Array()
	var u := Vector2(sin(heading), -cos(heading))
	for i in d.t.size():
		var q := Vector2(d.c[0] + d.u[0] * d.t[i], d.c[1] + d.u[1] * d.t[i])
		o.append(Vector2((q - at).dot(u), d.y[i]))
	if o.size() > 1 and o[0].x > o[1].x:
		o.reverse()
	return o
