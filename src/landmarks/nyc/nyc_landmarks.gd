class_name NycLandmarks
## Hand-modelled New York landmarks for a night drive in 1986.
##
## build(id, lod) returns {"body": surface arrays, "glow": ..., "points": ..., "zipper": ...} (only the ones used), ready for
## ArrayMesh.add_surface_from_arrays(PRIMITIVE_TRIANGLES, arrays). It is pure and may run on any thread.
## materials() returns the matching materials; call it once on the main thread. mesh(id, lod) does both.
##
## Anchor: model origin = footprint centre at street level, y up, metres. heading = compass bearing of the model's -Z axis.
## Walls start 1-2 m below 0, so gentle slopes need no foundation. Place with xform(entry, ground_y).
## LOD 0 up to LOD_NEAR, 1 up to LOD_MID, 2 beyond: 2 keeps outline, floodlights, crown lamps and beacons past 5 km, so give
## it no visibility end. Suppress every generic building in `bins`, or, without BINs, any whose centroid is within `radius`.
const M := preload("res://src/landmarks/nyc/lm_mesh.gd")
const Styles := preload("res://src/landmarks/nyc/lm_styles.gd")
const Midtown := preload("res://src/landmarks/nyc/midtown.gd")
const Downtown := preload("res://src/landmarks/nyc/downtown.gd")
const Parkside := preload("res://src/landmarks/nyc/parkside.gd")
const Harbour := preload("res://src/landmarks/nyc/harbour.gd")
const Times := preload("res://src/landmarks/nyc/times_square.gd")
const Bridges := preload("res://src/landmarks/nyc/bridges.gd")
const Elevated := preload("res://src/landmarks/nyc/elevated.gd")

const LOD_NEAR := 500.0
const LOD_MID := 1800.0
const LAT0 := 40.7580          ## Map origin of the Manhattan world.
const LON0 := -73.9855

## Fixed-position landmarks. h = top in metres above ground.
const ENTRIES: Array[Dictionary] = [
	{id = "empire_state", name = "Empire State Building", lat = 40.748441, lon = -73.985653, heading = 29.0, h = 448.7, radius = 45.0, bins = [1015862], mod = "Midtown", f = "empire"},
	{id = "chrysler", name = "Chrysler Building", lat = 40.751644, lon = -73.975366, heading = 29.0, h = 318.9, radius = 25.0, bins = [1036156], mod = "Midtown", f = "chrysler"},
	{id = "wtc_north", name = "World Trade Center, North Tower", lat = 40.71220, lon = -74.01330, heading = 29.0, h = 526.3, radius = 45.0, bins = [1088469, 1088802], mod = "Downtown", f = "wtc_north"},
	{id = "wtc_south", name = "World Trade Center, South Tower", lat = 40.71112, lon = -74.01328, heading = 29.0, h = 415.1, radius = 45.0, bins = [1088798, 1088803], mod = "Downtown", f = "wtc_south"},
	{id = "wtc_plaza", name = "World Trade Center plaza buildings", lat = 40.711741, lon = -74.012609, heading = 29.0, h = 73.7, radius = 175.0, bins = [1088795, 1088797, 1089308, 1089309, 1090954, 1089707], mod = "Downtown", f = "wtc_plaza"},
	{id = "wtc_seven", name = "7 World Trade Center (original)", lat = 40.713417, lon = -74.012065, heading = 29.0, h = 186.0, radius = 30.0, bins = [1086510], mod = "Downtown", f = "wtc_seven"},
	{id = "wfc_1", name = "1 World Financial Center", lat = 40.710602, lon = -74.015594, heading = 16.5, h = 195.0, radius = 40.0, bins = [1000057], mod = "Downtown", f = "wfc_1"},
	{id = "wfc_2", name = "2 World Financial Center", lat = 40.712334, lon = -74.015339, heading = 16.5, h = 225.0, radius = 45.0, bins = [1000058, 1087217], mod = "Downtown", f = "wfc_2"},
	{id = "wfc_3", name = "3 World Financial Center", lat = 40.713576, lon = -74.014855, heading = 29.0, h = 255.0, radius = 45.0, bins = [1000059], mod = "Downtown", f = "wfc_3"},
	{id = "wfc_4", name = "4 World Financial Center", lat = 40.714000, lon = -74.015846, heading = 29.0, h = 174.0, radius = 45.0, bins = [1000060], mod = "Downtown", f = "wfc_4"},
	{id = "woolworth", name = "Woolworth Building", lat = 40.712451, lon = -74.008315, heading = 121.1, h = 241.4, radius = 22.0, bins = [1087167], mod = "Downtown", f = "woolworth"},
	{id = "wall_40", name = "40 Wall Street", lat = 40.707024, lon = -74.009731, heading = 128.1, h = 282.5, radius = 18.0, bins = [1001018], mod = "Downtown", f = "wall40"},
	{id = "pine_70", name = "70 Pine Street", lat = 40.706481, lon = -74.007723, heading = 129.3, h = 290.0, radius = 18.0, bins = [1001007], mod = "Downtown", f = "pine70"},
	{id = "municipal", name = "Municipal Building", lat = 40.712968, lon = -74.003634, heading = 35.4, h = 176.8, radius = 30.0, bins = [1001394], mod = "Downtown", f = "municipal"},
	{id = "flatiron", name = "Flatiron Building", lat = 40.741016, lon = -73.989652, heading = 29.0, h = 91.5, radius = 18.0, bins = [1016278], mod = "Midtown", f = "flatiron"},
	{id = "met_life", name = "Metropolitan Life Tower", lat = 40.741276, lon = -73.987358, heading = 29.0, h = 213.4, radius = 10.0, bins = [1016741], mod = "Midtown", f = "met_life"},
	{id = "ny_life", name = "New York Life Building", lat = 40.742754, lon = -73.985584, heading = 29.0, h = 187.5, radius = 35.0, bins = [1016880], mod = "Midtown", f = "ny_life"},
	{id = "park_200", name = "Slab over the terminal (200 Park Avenue)", lat = 40.753443, lon = -73.976710, heading = 29.0, h = 250.0, radius = 35.0, bins = [1085630], mod = "Midtown", f = "global_wings"},
	{id = "grand_central", name = "Grand Central Terminal", lat = 40.752722, lon = -73.977241, heading = 29.0, h = 48.6, radius = 30.0, bins = [1035381], mod = "Midtown", f = "grand_central"},
	{id = "citicorp", name = "Citicorp Center", lat = 40.758395, lon = -73.970218, heading = 29.0, h = 278.9, radius = 45.0, bins = [1036474], mod = "Midtown", f = "citicorp"},
	{id = "rockefeller_30", name = "30 Rockefeller Plaza", lat = 40.759166, lon = -73.979651, heading = 29.0, h = 264.0, radius = 35.0, bins = [1076262], mod = "Midtown", f = "rockefeller"},
	{id = "un_secretariat", name = "UN Secretariat", lat = 40.748928, lon = -73.968101, heading = 29.0, h = 154.0, radius = 20.0, bins = [1083875], mod = "Midtown", f = "un"},
	{id = "waldorf", name = "Waldorf-Astoria", lat = 40.756511, lon = -73.973347, heading = 29.0, h = 190.4, radius = 35.0, bins = [1084771], mod = "Midtown", f = "waldorf"},
	{id = "seagram", name = "Seagram Building", lat = 40.758387, lon = -73.971977, heading = 29.0, h = 157.6, radius = 22.0, bins = [1036465], mod = "Midtown", f = "seagram"},
	{id = "lever", name = "Lever House", lat = 40.759615, lon = -73.972873, heading = 29.0, h = 93.6, radius = 20.0, bins = [1035732], mod = "Midtown", f = "lever"},
	{id = "plaza_hotel", name = "Plaza Hotel", lat = 40.764456, lon = -73.974449, heading = 29.0, h = 78.0, radius = 30.0, bins = [1035253, 1035254], mod = "Midtown", f = "plaza"},
	{id = "san_remo", name = "San Remo", lat = 40.778008, lon = -73.975134, heading = 29.0, h = 122.0, radius = 22.0, bins = [1028714], mod = "Parkside", f = "san_remo"},
	{id = "eldorado", name = "Eldorado", lat = 40.788353, lon = -73.967675, heading = 29.0, h = 117.0, radius = 22.0, bins = [1031607], mod = "Parkside", f = "eldorado"},
	{id = "beresford", name = "Beresford", lat = 40.782878, lon = -73.972579, heading = 29.0, h = 92.0, radius = 22.0, bins = [1031139], mod = "Parkside", f = "beresford"},
	{id = "majestic", name = "Majestic", lat = 40.776061, lon = -73.976650, heading = 29.0, h = 114.0, radius = 22.0, bins = [1028618], mod = "Parkside", f = "majestic"},
	{id = "century", name = "The Century", lat = 40.770427, lon = -73.980831, heading = 29.0, h = 124.0, radius = 28.0, bins = [1076225], mod = "Parkside", f = "century"},
	{id = "met_museum", name = "Metropolitan Museum of Art", lat = 40.779434, lon = -73.963436, heading = 29.0, h = 33.0, radius = 80.0, bins = [1083810], mod = "Parkside", f = "museum"},
	{id = "guggenheim", name = "Guggenheim Museum", lat = 40.783004, lon = -73.958892, heading = 29.0, h = 28.0, radius = 15.0, bins = [1046946], mod = "Parkside", f = "guggenheim"},
	{id = "washington_arch", name = "Washington Square Arch", lat = 40.731238, lon = -73.997098, heading = 29.0, h = 23.5, radius = 8.0, bins = [1088400], mod = "Parkside", f = "arch"},
	{id = "theatre_125", name = "Theatre on 125th Street", lat = 40.810160, lon = -73.949864, heading = 29.0, h = 26.0, radius = 12.0, bins = [1058654], mod = "Parkside", f = "theatre"},
	{id = "one_times_square", name = "One Times Square", lat = 40.756205, lon = -73.986540, heading = 29.0, h = 119.0, radius = 15.0, bins = [1022581, 1088995], mod = "Times", f = "tower"},
	{id = "duffy_signs", name = "Sign stack at the north end of Times Square", lat = 40.759678, lon = -73.984650, heading = 29.0, h = 55.0, radius = 15.0, bins = [1024757], mod = "Times", f = "duffy"},
	{id = "liberty", name = "Statue of Liberty", lat = 40.689243, lon = -74.044542, heading = 119.7, h = 93.0, radius = 40.0, bins = [1000002], mod = "Harbour", f = "liberty"},
	{id = "nj_shore", name = "New Jersey shore", lat = 40.7580, lon = -73.9855, heading = 0.0, h = 130.0, radius = 0.0, bins = [], mod = "Harbour", f = "jersey"},
	{id = "brooklyn_bridge", name = "Brooklyn Bridge", lat = 40.706045, lon = -73.996783, heading = 136.28, h = 84.3, radius = 0.0, bins = [], mod = "Bridges", f = "brooklyn"},
	{id = "manhattan_bridge", name = "Manhattan Bridge", lat = 40.707109, lon = -73.990533, heading = 157.04, h = 102.4, radius = 0.0, bins = [], mod = "Bridges", f = "manhattan"},
	{id = "williamsburg_bridge", name = "Williamsburg Bridge", lat = 40.713538, lon = -73.972019, heading = 111.75, h = 102.0, radius = 0.0, bins = [], mod = "Bridges", f = "williamsburg"},
	{id = "queensboro_bridge", name = "Queensboro Bridge", lat = 40.756815, lon = -73.954378, heading = 119.73, h = 107.0, radius = 0.0, bins = [], mod = "Bridges", f = "queensboro"},
	{id = "gw_bridge", name = "George Washington Bridge", lat = 40.851706, lon = -73.952874, heading = 104.45, h = 184.0, radius = 0.0, bins = [], mod = "Bridges", f = "washington"},
]

## Repeatable parts, placed by placements() or by the city: ids for build() too.
static func part_ids() -> Array:
	return Times.PARTS.keys() + Elevated.PARTS.keys()

static func entry(id: String) -> Dictionary:
	for e in ENTRIES:
		if e.id == id:
			return e
	return {}

## opts: bridges take {deck = PackedVector2Array of (metres along -Z from the anchor, road height above water)}.
static func build(id: String, lod := 0, opts := {}) -> Dictionary:
	var m := M.new()
	m.lod = lod
	m.seed = fposmod(id.hash() * 0.000123, 1.0) * 0.98 + 0.01
	var e := entry(id)
	if not e.is_empty():
		var mod: Script = {"Midtown": Midtown, "Downtown": Downtown, "Parkside": Parkside, "Harbour": Harbour, "Times": Times, "Bridges": Bridges}[e.mod]
		if e.mod == "Bridges":
			mod.call(e.f, m, opts)
		else:
			mod.call(e.f, m)
	elif Times.PARTS.has(id):
		Times.part(m, id)
	elif Elevated.PARTS.has(id):
		Elevated.part(m, id)
	else:
		push_error("NycLandmarks: unknown id " + id)
	return m.arrays()

static func triangles(arrays: Dictionary) -> int:
	var n := 0
	for k in arrays:
		n += arrays[k][Mesh.ARRAY_INDEX].size() / 3
	return n

## Main thread only: shared materials keyed like the arrays from build().
static var _mats := {}
static func materials() -> Dictionary:
	if _mats.is_empty():
		CityMaterials.ensure_globals()
		var g: Array[Vector4] = []
		var k: Array[Vector4] = []
		var f: Array[Vector4] = []
		var l: Array[Vector3] = []
		for r: Array in Styles.ROWS.values():
			g.append(Vector4(r[0], r[1], r[2], r[3]))
			k.append(Vector4(r[4], r[5], r[6], r[7]))
			f.append(Vector4(r[8], r[9], 0, 0))
			l.append(Vector3(r[10], r[11], r[12]))
		var b := _mat("body")
		b.set_shader_parameter("grid", g)
		b.set_shader_parameter("look", k)
		b.set_shader_parameter("finish", f)
		b.set_shader_parameter("lamp", l)
		b.set_shader_parameter("noise_tex", load(CityMaterials.TEXTURES + "noise.res"))
		b.set_shader_parameter("asphalt_tex", load(CityMaterials.TEXTURES + "asphalt.res"))
		var z := _mat("zipper")
		z.set_shader_parameter("message", load("res://src/landmarks/nyc/zipper.png"))
		var p := _mat("points")
		p.render_priority = 1
		_mats = {"body": b, "glow": _mat("glow"), "points": p, "zipper": z}
	return _mats

static func _mat(n: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://src/landmarks/nyc/shaders/%s.gdshader" % n)
	return m

## Main thread. Turns build() output into a mesh.
static func commit(arrays: Dictionary) -> ArrayMesh:
	var mats := materials()
	var am := ArrayMesh.new()
	for k: String in arrays:
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays[k])
		am.surface_set_material(am.get_surface_count() - 1, mats[k])
	return am

static func mesh(id: String, lod := 0, opts := {}) -> ArrayMesh: return commit(build(id, lod, opts))

## Map metres (x east, z south) used by tools/mapdata/build_city.py for Manhattan.
static func map_pos(lat: float, lon: float) -> Vector2:
	var a := deg_to_rad(LAT0)
	return Vector2((lon - LON0) * (111412.84 * cos(a) - 93.5 * cos(3 * a)), -(lat - LAT0) * (111132.95 - 559.85 * cos(2 * a)))

## Transform in map space. Bridges, the shore and the statue sit on the water plane: pass 0 for them (see at_water).
static func xform(e: Dictionary, ground_y := 0.0) -> Transform3D:
	var p := map_pos(e.lat, e.lon)
	return Transform3D(Basis(Vector3.UP, -deg_to_rad(e.heading)), Vector3(p.x, ground_y, p.y))

static func at_water(e: Dictionary) -> bool: return e.mod in ["Bridges", "Harbour"]

## Signs and elevated-railway sections: [{id, x, z, y, heading}] in map metres; y is above the ground there.
static func placements() -> Array:
	return JSON.parse_string(FileAccess.get_file_as_string("res://src/landmarks/nyc/placements.json"))

## BINs of every generic building that a landmark replaces.
static func suppressed_bins() -> PackedInt64Array:
	var o := PackedInt64Array()
	for e in ENTRIES:
		for b: int in e.bins:
			o.append(b)
	return o
