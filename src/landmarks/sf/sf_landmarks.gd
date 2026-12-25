class_name SfLandmarks
## Hand-modelled San Francisco landmarks. Same shape as NycLandmarks and TokyoLandmarks.
##
## build(id, lod, opts) returns {"body": surface arrays, "glow": ..., "points": ..., "lattice": ..., "wires": ...} (only the ones
## used), ready for ArrayMesh.add_surface_from_arrays(PRIMITIVE_TRIANGLES, arrays). It is pure and may run on any thread.
## materials() returns the matching materials; call it once on the main thread. mesh(id, lod) does both. For streaming:
## prepare(id) on a worker builds every level, make_node(id, prepared) on the main thread wraps them with visibility ranges.
##
## Anchor: model origin = footprint centre at street level, y up, metres. heading = compass bearing of the model's -Z axis, and
## -Z is the front (the side with the main door). Place with xform(entry, ground_y). Entries with sea = true want ground_y = sea level.
## Walls start 2 m below 0; on a hill pass opts.drop = metres the ground falls below the anchor inside the footprint.
## LOD 0 up to lod_near(entry), 1 up to lod_mid(entry), 2 beyond, without end: 2 keeps outline, floodlights and beacons past 8 km.
## The two bridges come in sections() so that the driver on the deck does not pay for the far end; prepare() handles that.
## Suppress generic buildings whose OSM id is in `osm`, and any whose centroid suppressed() claims.
##
## opts: drop float; section int (bridges); road bool (bridges: add a plain "road" surface in CityMaterials.road() inputs, for
## tests); ground_at Callable(x, z) -> y in the model frame ("lombard" only).
const M := preload("res://src/landmarks/sf/sf_mesh.gd")
const Styles := preload("res://src/landmarks/sf/sf_styles.gd")
const Gate := preload("res://src/landmarks/sf/golden_gate.gd")
const Bay := preload("res://src/landmarks/sf/bay_bridge.gd")
const Towers := preload("res://src/landmarks/sf/downtown.gd")
const Hills := preload("res://src/landmarks/sf/hills.gd")
const Civic := preload("res://src/landmarks/sf/civic.gd")
const Coast := preload("res://src/landmarks/sf/coast.gd")
const Streets := preload("res://src/landmarks/sf/streets.gd")
const MODS := {"Gate": Gate, "Bay": Bay, "Towers": Towers, "Hills": Hills, "Civic": Civic, "Coast": Coast, "Streets": Streets}

const LAT0 := 37.7946          ## Default map origin; every call takes the world's own.
const LON0 := -122.3999

## h = top in metres above the anchor. foot = ground size across (x) and deep (z), for suppression. osm = building ids to drop.
const ENTRIES: Array[Dictionary] = [
	{id = "golden_gate", name = "Golden Gate Bridge", lat = 37.819758, lon = -122.478562, heading = 354.7, h = 227.4, foot = Vector2(0, 0), sea = true, osm = [], mod = "Gate", f = "build"},
	{id = "bay_bridge", name = "Bay Bridge, west span", lat = 37.797141, lon = -122.379011, heading = 40.35, h = 158.0, foot = Vector2(0, 0), sea = true, osm = [236374789, 432712476, 432712477, 432712478, 432712479], mod = "Bay", f = "build"},
	{id = "transamerica", name = "Transamerica Pyramid", lat = 37.795166, lon = -122.402786, heading = 81.0, h = 260.0, foot = Vector2(56, 56), osm = [24222973], mod = "Towers", f = "pyramid"},
	{id = "555_california", name = "555 California Street", lat = 37.792105, lon = -122.403775, heading = 171.0, h = 237.0, foot = Vector2(86, 48), osm = [288511106], mod = "Towers", f = "bofa"},
	{id = "salesforce", name = "Rounded glass tower at Mission Street", lat = 37.789775, lon = -122.396931, heading = 315.0, h = 326.0, foot = Vector2(58, 58), osm = [431972186], mod = "Towers", f = "salesforce"},
	{id = "embarcadero_1", name = "Embarcadero Center 1", lat = 37.794484, lon = -122.399622, heading = 171.0, h = 173.0, foot = Vector2(80, 40), osm = [32612608], mod = "Towers", f = "embarcadero_1"},
	{id = "embarcadero_2", name = "Embarcadero Center 2", lat = 37.794999, lon = -122.398511, heading = 171.0, h = 126.0, foot = Vector2(84, 46), osm = [32612520], mod = "Towers", f = "embarcadero_2"},
	{id = "embarcadero_3", name = "Embarcadero Center 3", lat = 37.795118, lon = -122.397365, heading = 171.0, h = 126.0, foot = Vector2(82, 47), osm = [32612538], mod = "Towers", f = "embarcadero_3"},
	{id = "embarcadero_4", name = "Embarcadero Center 4", lat = 37.795300, lon = -122.396200, heading = 171.0, h = 174.0, foot = Vector2(66, 48), osm = [616812910], mod = "Towers", f = "embarcadero_4"},
	{id = "ferry_building", name = "Ferry Building", lat = 37.795514, lon = -122.393470, heading = 234.3, h = 83.1, foot = Vector2(204, 58), osm = [558731934, 24460886], mod = "Towers", f = "ferry"},
	{id = "coit_tower", name = "Coit Tower", lat = 37.802377, lon = -122.405834, heading = 165.0, h = 64.0, foot = Vector2(24, 24), osm = [28824850], mod = "Hills", f = "coit"},
	{id = "sutro_tower", name = "Sutro Tower", lat = 37.755242, lon = -122.452853, heading = 270.0, h = 297.8, foot = Vector2(56, 56), osm = [579951456, 579951457], mod = "Hills", f = "sutro"},
	{id = "grace_cathedral", name = "Grace Cathedral", lat = 37.791833, lon = -122.413497, heading = 81.0, h = 75.3, foot = Vector2(48, 98), osm = [32946942], mod = "Hills", f = "grace"},
	{id = "peter_paul", name = "Saints Peter and Paul", lat = 37.801594, lon = -122.410272, heading = 171.0, h = 58.2, foot = Vector2(44, 52), osm = [29902626], mod = "Hills", f = "peter_paul"},
	{id = "fairmont", name = "The Fairmont", lat = 37.792520, lon = -122.410250, heading = 261.0, h = 99.0, foot = Vector2(84, 118), osm = [436477702], mod = "Hills", f = "fairmont"},
	{id = "mark_hopkins", name = "Mark Hopkins", lat = 37.791500, lon = -122.410270, heading = 351.0, h = 93.0, foot = Vector2(62, 66), osm = [1361492525], mod = "Hills", f = "mark"},
	{id = "city_hall", name = "City Hall", lat = 37.779272, lon = -122.419236, heading = 81.0, h = 93.7, foot = Vector2(124, 98), osm = [], mod = "Civic", f = "city_hall"},
	{id = "palace_fine_arts", name = "Palace of Fine Arts", lat = 37.802919, lon = -122.448401, heading = 82.0, h = 49.4, foot = Vector2(60, 60), osm = [288371295], mod = "Civic", f = "palace"},
	{id = "conservatory", name = "Conservatory of Flowers", lat = 37.772615, lon = -122.460224, heading = 174.0, h = 18.3, foot = Vector2(76, 32), osm = [30675038], mod = "Civic", f = "conservatory"},
	{id = "dutch_windmill", name = "North windmill, Golden Gate Park", lat = 37.770440, lon = -122.509406, heading = 262.0, h = 31.0, foot = Vector2(20, 20), osm = [287921407], mod = "Civic", f = "windmill"},
	{id = "murphy_windmill", name = "South windmill, Golden Gate Park", lat = 37.765003, lon = -122.508697, heading = 262.0, h = 34.0, foot = Vector2(24, 24), osm = [287927026], mod = "Civic", f = "windmill_south"},
	{id = "mission_dolores", name = "Mission Dolores and basilica", lat = 37.764270, lon = -122.426890, heading = 83.0, h = 35.5, foot = Vector2(56, 60), osm = [256442760, 256442765], mod = "Civic", f = "mission"},
	{id = "fort_point", name = "Fort Point", lat = 37.810418, lon = -122.477384, heading = 354.7, h = 20.6, foot = Vector2(56, 82), osm = [1358282761], mod = "Coast", f = "fort_point"},
	{id = "alcatraz", name = "Alcatraz cellhouse and lighthouse", lat = 37.826560, lon = -122.422850, heading = 136.0, h = 26.0, foot = Vector2(60, 112), osm = [128245373, 128245367, 99202294, 24433437, 1473736524], mod = "Coast", f = "alcatraz"},
	{id = "alcatraz_barracks", name = "Alcatraz barracks above the dock", lat = 37.826686, lon = -122.421713, heading = 36.0, h = 21.0, foot = Vector2(86, 30), osm = [24617219], mod = "Coast", f = "barracks"},
	{id = "alcatraz_water_tower", name = "Alcatraz water tower", lat = 37.827573, lon = -122.423932, heading = 0.0, h = 28.7, foot = Vector2(14, 14), osm = [660870452], mod = "Coast", f = "water_tower"},
	{id = "cliff_house", name = "Cliff House", lat = 37.778530, lon = -122.514061, heading = 65.0, h = 13.0, foot = Vector2(72, 34), osm = [168942988], mod = "Coast", f = "cliff_house"},
	{id = "ballpark", name = "Ballpark at the water", lat = 37.778480, lon = -122.389550, heading = 91.0, h = 42.0, foot = Vector2(215, 205), osm = [], mod = "Coast", f = "ballpark"},
	{id = "sea_lion_pier", name = "Pier end with sea lion floats", lat = 37.809350, lon = -122.411000, heading = 351.0, h = 13.0, foot = Vector2(0, 0), sea = true, osm = [], mod = "Coast", f = "sea_lions"},
	{id = "chinatown_gate", name = "Chinatown gate", lat = 37.790700, lon = -122.405630, heading = 171.0, h = 9.6, foot = Vector2(0, 0), osm = [], mod = "Streets", f = "gate"},
	{id = "pagoda_west", name = "Pagoda corner, Grant Avenue (south-west)", lat = 37.792623, lon = -122.406195, heading = 81.0, h = 27.0, foot = Vector2(18, 25), osm = [260519113], mod = "Streets", f = "pagoda_a"},
	{id = "pagoda_north", name = "Pagoda corner, Grant Avenue (north-west)", lat = 37.792787, lon = -122.406219, heading = 81.0, h = 25.0, foot = Vector2(19, 23), osm = [260519114], mod = "Streets", f = "pagoda_b"},
	{id = "chocolate_square", name = "Old chocolate works square", lat = 37.805800, lon = -122.422750, heading = 351.0, h = 34.0, foot = Vector2(124, 80), osm = [288388853, 288388855, 288388862, 288388865, 288388877, 939539784, 939539785, 939539786, 939539787, 939539788, 939539790, 939539791], mod = "Streets", f = "chocolate"},
	{id = "lombard", name = "Crooked block of Lombard Street", lat = 37.802107, lon = -122.418816, heading = 351.0, h = 3.0, foot = Vector2(0, 0), osm = [], mod = "Streets", f = "lombard"},
	{id = "north_beach_corner", name = "Neon corner, North Beach", lat = 37.798060, lon = -122.406880, heading = 171.0, h = 19.0, foot = Vector2(24, 22), osm = [], mod = "Streets", f = "north_beach"},
	{id = "castro_theatre", name = "Repertory theatre, Castro Street", lat = 37.762000, lon = -122.434748, heading = 266.0, h = 26.0, foot = Vector2(33, 53), osm = [1206216224], mod = "Streets", f = "castro"},
]

static func entry(id: String) -> Dictionary:
	for e in ENTRIES:
		if e.id == id:
			return e
	return {}

## Switch distances: tall things keep their detail longer. Bridges: distance to the section, not to the anchor.
static func lod_near(e: Dictionary) -> float: return 520.0 if e.mod in ["Gate", "Bay"] else clampf(e.h * 2.0 + 170.0, 200.0, 700.0)
static func lod_mid(e: Dictionary) -> float: return 2200.0 if e.mod in ["Gate", "Bay"] else clampf(e.h * 8.0 + 400.0, 600.0, 2600.0)

## East and south offset in metres of a coordinate from an origin (WGS84 series, same as tools/mapdata).
static func to_map(lat: float, lon: float, lat0 := LAT0, lon0 := LON0) -> Vector2:
	var f := deg_to_rad(lat0)
	return Vector2((lon - lon0) * (111412.84 * cos(f) - 93.5 * cos(3.0 * f)), -(lat - lat0) * (111132.95 - 559.85 * cos(2.0 * f)))

static func basis(heading: float) -> Basis: return Basis(Vector3.UP, -deg_to_rad(heading))
static func xform(e: Dictionary, ground_y := 0.0, lat0 := LAT0, lon0 := LON0) -> Transform3D:
	var p := to_map(e.lat, e.lon, lat0, lon0)
	return Transform3D(basis(e.heading), Vector3(p.x, ground_y, p.y))

## True when a generic building centred at p (map metres) stands where this landmark stands.
static func suppressed(e: Dictionary, p: Vector2, lat0 := LAT0, lon0 := LON0) -> bool:
	if e.foot == Vector2.ZERO:
		return false
	var q := (p - to_map(e.lat, e.lon, lat0, lon0)).rotated(-deg_to_rad(e.heading))
	return absf(q.x) < e.foot.x * 0.5 and absf(q.y) < e.foot.y * 0.5

## Road centre lines that fit the bridge models, map metres: x east, y road surface above the sea, z south.
## {"south_to_north", "north_to_south" (Golden Gate, 3 lanes each, 9.4 m wide), "upper" (Bay Bridge, 5 lanes to the city),
##  "lower" (5 lanes to Oakland), both 17.7 m wide}. Model decks lie 0.25 m under these lines.
static func road_profile(lat0 := LAT0, lon0 := LON0) -> Dictionary:
	var out := {}
	for id: String in ["golden_gate", "bay_bridge"]:
		var t := xform(entry(id), 0.0, lat0, lon0)
		var lines: Dictionary = (Gate.road_lines() if id == "golden_gate" else Bay.road_lines())
		for k: String in lines:
			out[k] = t * (lines[k] as PackedVector3Array)
	return out

static func sections(id: String) -> int:
	return {"golden_gate": Gate.SECTIONS, "bay_bridge": Bay.SECTIONS}.get(id, 0)

static func build(id: String, lod := 0, opts := {}) -> Dictionary:
	var m := M.new()
	m.lod = clampi(lod, 0, 2)
	m.seed = fposmod(id.hash() * 0.000123, 1.0) * 0.98 + 0.01
	m.drop = opts.get("drop", 0.0)
	m.opts = opts
	var e := entry(id)
	if e.is_empty():
		push_error("SfLandmarks: unknown id " + id)
		return {}
	var mod: Script = MODS[e.mod]
	if mod.get_script_method_list().any(func(f: Dictionary) -> bool: return f.name == e.f):
		mod.call(e.f, m)
	else: # Not modelled yet: a plain block of the right size.
		m.prism(M.rect(maxf(e.foot.x, 6.0), maxf(e.foot.y, 6.0)), -2.0 - m.drop, e.h, "flats")
	return m.arrays()

## Worker: every level of one landmark. Pass the result to make_node() on the main thread.
static func prepare(id: String, opts := {}) -> Dictionary:
	var out := {"id": id, "parts": []}
	var n := sections(id)
	for lod in 3:
		if n == 0 or lod == 2:
			out.parts.append([lod, build(id, lod, opts)])
		else:
			for i in n:
				var o := opts.duplicate()
				o.section = i
				out.parts.append([lod, build(id, lod, o)])
	return out

static func make_node(id: String, prepared: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = id
	var e := entry(id)
	for p: Array in prepared.parts:
		if p[1].is_empty():
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = mesh(id, p[0], p[1])
		mi.visibility_range_begin = [0.0, lod_near(e), lod_mid(e)][p[0]]
		mi.visibility_range_end = [lod_near(e), lod_mid(e), 0.0][p[0]]
		if p[0] == 2:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	return root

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
		var p := _mat("points")
		p.render_priority = 2
		_mats = {"body": b, "glow": _mat("glow"), "points": p, "lattice": _mat("lattice"), "wires": _mat("wires"), "pools": _mat("pools"), "road": CityMaterials.road()}
	return _mats

## Tell the lamp sprites about fog (they are drawn over it): density per metre and the height of its top. Main thread, any time.
static func set_haze(density: float, top := 1e5) -> void:
	materials().points.set_shader_parameter("haze", Vector2(density, top))

static func _mat(n: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://src/landmarks/sf/shaders/%s.gdshader" % n)
	return m

## Mesh from arrays (or built here). Main thread.
static func mesh(id: String, lod := 0, arrays := {}) -> ArrayMesh:
	var a := arrays if not arrays.is_empty() else build(id, lod)
	var out := ArrayMesh.new()
	for k: String in a:
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a[k])
		out.surface_set_material(out.get_surface_count() - 1, materials()[k])
	return out
