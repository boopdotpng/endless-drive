extends "res://src/worlds/real_city/real_city.gd"
## Central London on the real map: Westminster & Big Ben, River Thames & Bridges, Tower Bridge,
## Piccadilly Circus, Trafalgar Square, Buckingham Palace, St Paul's, The Shard & City of London.
## UK left-hand driving. Moody 1986 London dusk/night by default with wet reflections & warm lamps.
## Places for --place=: westminster tower_bridge piccadilly city trafalgar embankment shard buckingham
const LondonProps := preload("res://src/worlds/london/london_props.gd")
const LM := preload("res://src/landmarks/london/london_landmarks.gd")
const EYE_SPEED := 0.042          ## Calm clockwise rotation of the London Eye, rad/s.

var _eye_wheel: MeshInstance3D

func _init() -> void:
	data_dir = "res://data/london"
	ground_radius = 950.0
	detail_radius = 400.0
	lod_radius = 1600.0
	var args := " ".join(OS.get_cmdline_user_args())
	if not args.contains("--time="):
		Game.time_of_day = 20.5
	if not args.contains("--wet="):
		Game.wetness = 0.75

func _extras() -> void:
	# Classic London plane & oak street trees
	kit.trees = ["plane", "willow_oak", "plane"]
	kit.tree_height = 11.0
	_add_landmarks()
	_add_london_props()
	_add_horizon()

## Thames bridges sit at ~9.5-11.5m above water (not 45m), so snap bridge places accurately.
func place_lane(place: String) -> Dictionary:
	var p: Array = meta.places[place]
	var h := deg_to_rad(float(p[2]))
	var y := 11.0 if place in ["tower_bridge", "westminster", "shard"] else ground_y(p[0], p[1])
	return lanes.nearest(p[0], y, p[1], Vector2(sin(h), -cos(h)))

func _add_landmarks() -> void:
	var lat: float = meta.origin[1]
	var lon: float = meta.origin[0]
	var mats := LM.materials()
	for e: Dictionary in LM.ENTRIES:
		var p := LM.to_map(e.lat, e.lon, lat, lon)
		var opts := {}
		if e.id == "tower_bridge" and meta.has("decks") and meta.decks.has("tower_bridge"):
			opts.deck = _deck(meta.decks["tower_bridge"], p, deg_to_rad(e.heading))
		var y := 0.0 if e.sea else ground_y(p.x, p.y)
		add_model(e.id, LM.xform(e, y, lat, lon),
			func(lod: int) -> Dictionary: return LM.build(e.id, lod, opts),
			mats, LM.lod_near(e), LM.lod_mid(e))

		# Slowly rotating London Eye wheel pivoted cleanly at hub height (y = 75m above embankment)!
		if e.id == "london_eye":
			_eye_wheel = MeshInstance3D.new()
			_eye_wheel.name = "LondonEyeWheel"
			_eye_wheel.mesh = LM.mesh("london_eye_wheel", 0)
			_eye_wheel.basis = LM.basis(e.heading)
			_eye_wheel.position = Vector3(p.x - Game.origin_x, y + 75.0, p.y - Game.origin_z)
			_eye_wheel.visibility_range_end = 4500.0
			add_child(_eye_wheel)

## Road profile as (metres along model -Z, height), matching manhattan.gd for Tower Bridge alignment.
func _deck(d: Dictionary, at: Vector2, heading: float) -> PackedVector2Array:
	var o := PackedVector2Array()
	var u := Vector2(sin(heading), -cos(heading))
	for i in d.t.size():
		var q := Vector2(d.c[0] + d.u[0] * d.t[i], d.c[1] + d.u[1] * d.t[i])
		o.append(Vector2((q - at).dot(u), d.y[i]))
	if o.size() > 1 and o[0].x > o[1].x:
		o.reverse()
	return o

## Classic Red K6 Telephone Boxes & Iconic Red Double-Decker Buses placed neatly beside major avenues.
func _add_london_props() -> void:
	var lat: float = meta.origin[1]
	var lon: float = meta.origin[0]

	# Iconic London street corridors: [lon, lat, heading_deg] snapped to nearest lane then stepped cleanly onto outer left kerb!
	var box_spots := [
		[-0.1258, 51.5015, 0.0],   [-0.1265, 51.5042, 355.0], [-0.1272, 51.5065, 348.0],  # Whitehall
		[-0.1286, 51.5078, 260.0], [-0.1272, 51.5084, 80.0],  [-0.1242, 51.5082, 65.0],   # Trafalgar & Strand
		[-0.1228, 51.5032, 195.0], [-0.1216, 51.5064, 210.0], [-0.1180, 51.5096, 240.0],  # Victoria Embankment
		[-0.1354, 51.5095, 52.0],  [-0.1376, 51.5086, 55.0],                              # Piccadilly
		[-0.1398, 51.5125, 340.0], [-0.1415, 51.5150, 345.0], [-0.1325, 51.5122, 60.0],   # Regent St & Shaftesbury
		[-0.1292, 51.5115, 70.0],  [-0.1215, 51.5112, 68.0],  [-0.1135, 51.5135, 85.0],   # Leicester Sq, Strand, Fleet St
		[-0.1040, 51.5140, 90.0],  [-0.0965, 51.5136, 85.0],                              # Ludgate Hill, St Paul's
		[-0.0825, 51.5142, 18.0],  [-0.0812, 51.5162, 16.0],  [-0.0802, 51.5182, 14.0],   # Bishopsgate
		[-0.0772, 51.5094, 110.0], [-0.0878, 51.5055, 198.0], [-0.0892, 51.5035, 205.0],  # Tower Hill & Borough
		[-0.1338, 51.5048, 236.0], [-0.1165, 51.5055, 150.0],                             # The Mall & Waterloo
	]
	var bus_spots := [
		[-0.1228, 51.5036, 192.0], [-0.1214, 51.5068, 208.0],  # Victoria Embankment
		[-0.1266, 51.5048, 352.0], [-0.1270, 51.5070, 172.0],  # Whitehall
		[-0.1345, 51.5094, 331.0], [-0.1362, 51.5091, 52.0],   # Regent St St James's & Piccadilly
		[-0.1404, 51.5134, 342.0], [-0.1322, 51.5125, 62.0],   # Regent St & Shaftesbury
		[-0.1072, 51.5141, 90.0],                              # Fleet St
		[-0.0846, 51.5134, 88.0],  [-0.0818, 51.5152, 200.0],  # Cornhill/Leadenhall & Bishopsgate
		[-0.0806, 51.5174, 18.0],                              # Bishopsgate
		[-0.0776, 51.5095, 108.0],                             # Tower Hill
	]

	var box_xforms: Array[Transform3D] = []
	for s: Array in box_spots:
		var spot := _kerb_spot(LM.to_map(s[1], s[0], lat, lon), float(s[2]), 2.5)
		if spot.is_empty():
			continue
		var left_n: Vector2 = spot.left_n
		box_xforms.append(Transform3D(Basis.looking_at(Vector3(-left_n.x, 0.0, -left_n.y), Vector3.UP), spot.pos))

	var bus_xforms: Array[Transform3D] = []
	for s: Array in bus_spots:
		var spot := _kerb_spot(LM.to_map(s[1], s[0], lat, lon), float(s[2]), 3.1)
		if spot.is_empty():
			continue
		var dir: Vector2 = spot.dir
		bus_xforms.append(Transform3D(Basis.looking_at(Vector3(dir.x, 0.0, dir.y), Vector3.UP), spot.pos))

	_spawn_prop_group("LondonPhoneBoxes", LondonProps.phone_box_mesh(), box_xforms, 380.0)
	_spawn_prop_group("LondonDoubleDeckers", LondonProps.double_decker_mesh(), bus_xforms, 620.0)

## Walks outward from the snapped lane along the left kerb until clear of every parallel driving lane.
func _kerb_spot(mp: Vector2, hdg_deg: float, min_lane_dist: float) -> Dictionary:
	var hd := deg_to_rad(hdg_deg)
	var at := lanes.nearest(mp.x, ground_y(mp.x, mp.y), mp.y, Vector2(sin(hd), -cos(hd)))
	if at.is_empty():
		return {}
	if absf(at.pos.y - ground_y(at.pos.x, at.pos.z)) > 0.45:
		return {}
	var dir := Vector2(at.dir.x, at.dir.z).normalized()
	var left_n := Vector2(dir.y, -dir.x)     # Left kerb in left-hand UK driving
	for step in 14:
		var q := Vector2(at.pos.x, at.pos.z) + left_n * (2.6 + float(step) * 0.75)
		var chk := lanes.nearest(q.x, at.pos.y, q.y)
		var clear := chk.is_empty() or Vector2(chk.pos.x - q.x, chk.pos.z - q.y).length() >= min_lane_dist
		if clear:
			var gy := maxf(at.pos.y, ground_y(q.x, q.y)) + 0.14
			return {"pos": Vector3(q.x, gy, q.y), "dir": dir, "left_n": left_n}
	return {}

func _spawn_prop_group(node_name: String, m: ArrayMesh, xforms: Array[Transform3D], max_dist: float) -> void:
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = m
	mm.instance_count = xforms.size()
	for i in xforms.size():
		var t := xforms[i]
		t.origin -= Vector3(Game.origin_x, 0.0, Game.origin_z)
		mm.set_instance_transform(i, t)
	var mi := MultiMeshInstance3D.new()
	mi.name = node_name
	mi.multimesh = mm
	mi.visibility_range_end = max_dist
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(mi)

## Distant London skyline & urban surround on all 4 sides (including Canary Wharf to the east!).
## NOTE: DistantCity "carpet" draws a ground floor of `size * 1.5` (half-extent = 0.75 * size),
## so every carpet's 0.75 * size footprint MUST stay strictly outside Central London's map bounds
## (x in [-3840, +3840], z in [-2304, +2304]) so no horizon ground slab ever intrudes above streets!
func _add_horizon() -> void:
	add_child(DistantCity.many([
		["carpet",      0, -8350, {"size": Vector2(22000, 8000),  "count": 12000, "grid": 0.2,  "y": 16.0}], # North London: floor z in [-14350, -2350]
		["carpet",      0,  8350, {"size": Vector2(22000, 8000),  "count": 10000, "grid": 0.15, "y": 5.0}],  # South London: floor z in [+2350, +14350]
		["carpet", -10350,     0, {"size": Vector2(8600,  12000), "count": 10000, "grid": 0.25, "y": 12.0}], # West London:  floor x in [-16800, -3900]
		["carpet",  10350,   200, {"size": Vector2(8600,  12000), "count": 9000,  "grid": 0.15, "y": 4.0}],  # East London:  floor x in [+3900, +16800]
		["downtown", 7600,   300, {"height": 235.0, "scale": 0.72, "seed": 19, "y": 3.5}],                   # Canary Wharf skyline to the East!
		["downtown", -2400, 5600, {"height": 145.0, "scale": 0.52, "seed": 7,  "y": 4.0}],                   # Nine Elms / Battersea cluster to the SW
		["town",    -7600, -5000, {"seed": 4, "y": 16.0}],                                                   # Paddington / Maida Vale
		["airport", -14500, 1800, {"heading": 1.55}],                                                        # Heathrow approach lights far west
	], {"water_y": 0.0, "dome": 0.85}))

func _process(dt: float) -> void:
	super(dt)
	if _eye_wheel:
		_eye_wheel.rotate_object_local(Vector3.RIGHT, dt * EYE_SPEED)
