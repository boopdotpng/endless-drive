class_name TokyoLandmarks
## Hand-modelled Tokyo landmarks. Same shape as NycLandmarks.
##
## build(id, lod) returns {"body": surface arrays, "glow": ..., "points": ..., "screens": ..., "lattice": ...} (only the ones
## used), ready for ArrayMesh.add_surface_from_arrays(PRIMITIVE_TRIANGLES, arrays). It is pure and may run on any thread.
## materials() returns the matching materials; call it once on the main thread. mesh(id, lod) does both.
##
## Anchor: model origin = footprint centre at street level, y up, metres. heading = compass bearing of the model's -Z axis.
## Walls start 1-2 m below 0. Place with xform(entry, ground_y); bridges want ground_y = sea level.
## LOD 0 up to lod_near(entry), 1 up to lod_mid(entry), 2 beyond: 2 keeps outline, floodlights and beacons past 5 km, so give it
## no visibility end. Suppress the generic buildings whose OSM id is in `osm`, and any whose centroid is within `radius`.
##
## Special entries: "rainbow_bridge" and "rainbow_loop" leave their road tops 0.25 m under road_profile() so the world's road mesh
## lies on them. "fuji" is a backdrop: add mesh("fuji", 0) anywhere with identity rotation, it follows the camera by itself.
const M := preload("res://src/landmarks/tokyo/tk_mesh.gd")
const Styles := preload("res://src/landmarks/tokyo/tk_styles.gd")
const Tower := preload("res://src/landmarks/tokyo/tokyo_tower.gd")
const Bridge := preload("res://src/landmarks/tokyo/rainbow_bridge.gd")
const Shinjuku := preload("res://src/landmarks/tokyo/shinjuku.gd")
const Minato := preload("res://src/landmarks/tokyo/minato.gd")
const Corners := preload("res://src/landmarks/tokyo/shibuya_ginza.gd")
const Central := preload("res://src/landmarks/tokyo/central.gd")
const Neon := preload("res://src/landmarks/tokyo/neon_fronts.gd")

const MODS := {"Tower": Tower, "Bridge": Bridge, "Shinjuku": Shinjuku, "Minato": Minato, "Corners": Corners, "Central": Central, "Neon": Neon}

const LAT0 := 35.6586          ## Origin used by to_map(); the world may pass its own.
const LON0 := 139.7454

## h = top in metres above ground (bridge: above the sea). osm = building ids to drop.
const ENTRIES: Array[Dictionary] = [
	{id = "tokyo_tower", name = "Tokyo Tower", lat = 35.658590, lon = 139.745450, heading = 33.9, h = 332.9, radius = 66.0, osm = [313815246, 315657519, 313815247], mod = "Tower", f = "build"},
	{id = "rainbow_bridge", name = "Rainbow Bridge", lat = 35.636570, lon = 139.763158, heading = 111.2, h = 126.0, radius = 0.0, osm = [540211904, 1348272539, 1348272540, 1348272541, 1348279690, 1348279691, 1348279692, 1348279693, 1348279694, 1348279695, 1348279696, 1348279697, 1348279698, 1348279699, 1348279700, 1348279701], mod = "Bridge", f = "build"},
	{id = "rainbow_loop", name = "Rainbow Bridge, Shibaura loop ramp", lat = 35.637240, lon = 139.756444, heading = 0.0, h = 62.0, radius = 0.0, osm = [], mod = "Bridge", f = "loop"},
	{id = "tmg_1", name = "Metropolitan Government Building No. 1", lat = 35.68950, lon = 139.69171, heading = 79.3, h = 243.4, radius = 35.0, osm = [89877471, 568387704, 568387705, 568387706, 568387707, 568387708, 568387709], mod = "Shinjuku", f = "tmg1"},
	{id = "tmg_2", name = "Metropolitan Government Building No. 2", lat = 35.68800, lon = 139.69208, heading = 79.0, h = 163.3, radius = 35.0, osm = [89877420, 568465171, 568465175, 568465180], mod = "Shinjuku", f = "tmg2"},
	{id = "tmg_assembly", name = "Metropolitan Assembly Building", lat = 35.68963, lon = 139.69253, heading = 79.0, h = 41.0, radius = 40.0, osm = [89878322, 245962672, 245962673, 245962674, 245962675], mod = "Shinjuku", f = "assembly"},
	{id = "cocoon", name = "Cocoon Tower", lat = 35.69160, lon = 139.69694, heading = 26.7, h = 203.65, radius = 30.0, osm = [145495557], mod = "Shinjuku", f = "cocoon"},
	{id = "yoyogi_clock", name = "Clock tower at Yoyogi", lat = 35.68440, lon = 139.70312, heading = 79.0, h = 272.0, radius = 25.0, osm = [137189971], mod = "Shinjuku", f = "docomo"},
	{id = "shinjuku_mitsui", name = "Shinjuku Mitsui Building", lat = 35.69191, lon = 139.69390, heading = 79.0, h = 223.6, radius = 30.0, osm = [145495565], mod = "Shinjuku", f = "mitsui"},
	{id = "shinjuku_sumitomo", name = "Shinjuku Sumitomo Building", lat = 35.69130, lon = 139.69263, heading = 349.0, h = 210.3, radius = 32.0, osm = [2266005, 9215167, 11664668, 575392335, 575392336, 575392337], mod = "Shinjuku", f = "sumitomo"},
	{id = "shinjuku_center", name = "Shinjuku Center Building", lat = 35.69171, lon = 139.69547, heading = 80.8, h = 223.0, radius = 30.0, osm = [312900232], mod = "Shinjuku", f = "center"},
	{id = "shinjuku_nomura", name = "Shinjuku Nomura Building", lat = 35.69299, lon = 139.69538, heading = 19.3, h = 209.9, radius = 25.0, osm = [137626356], mod = "Shinjuku", f = "nomura"},
	{id = "shinjuku_sompo", name = "Flared white slab (former Yasuda building)", lat = 35.69269, lon = 139.69612, heading = 19.3, h = 200.0, radius = 28.0, osm = [137626285], mod = "Shinjuku", f = "sompo"},
	{id = "shinjuku_iland", name = "Shinjuku I-Land Tower", lat = 35.69317, lon = 139.69311, heading = 27.0, h = 189.4, radius = 35.0, osm = [137626254], mod = "Shinjuku", f = "iland"},
	{id = "keio_plaza", name = "Twin-slab hotel in west Shinjuku", lat = 35.68996, lon = 139.69435, heading = 79.0, h = 179.5, radius = 45.0, osm = [116596175, 159469890, 170268275, 576533129, 576533130], mod = "Shinjuku", f = "keio"},
	{id = "park_tower", name = "Shinjuku Park Tower", lat = 35.68546, lon = 139.69076, heading = 79.0, h = 235.0, radius = 62.0, osm = [153148303, 230341831, 230341832], mod = "Shinjuku", f = "park_tower"},
	{id = "tokyu_kabukicho", name = "Tokyu Kabukicho Tower", lat = 35.695875, lon = 139.700653, heading = 195.7, h = 245.0, radius = 35.0, osm = [852000385, 1217955817], mod = "Shinjuku", f = "kabukicho_tower"},
	{id = "kabukicho_gate", name = "Kabukicho gate", lat = 35.69383, lon = 139.70102, heading = 196.0, h = 12.5, radius = 0.0, osm = [], mod = "Shinjuku", f = "gate"},
	{id = "night_corner_a", name = "Night-life corner, Kabukicho", lat = 35.69379, lon = 139.70175, heading = 195.7, h = 53.0, radius = 10.0, osm = [137626283], mod = "Neon", f = "night_corner_a"},
	{id = "night_corner_b", name = "Night-life corner, Yasukuni-dori", lat = 35.69359, lon = 139.70266, heading = 196.6, h = 46.0, radius = 10.0, osm = [155009795, 155009748], mod = "Neon", f = "night_corner_b"},
	{id = "roppongi_mori", name = "Roppongi Hills Mori Tower", lat = 35.66046, lon = 139.72928, heading = 60.0, h = 238.0, radius = 55.0, osm = [153924771], mod = "Minato", f = "mori"},
	{id = "midtown", name = "Tokyo Midtown Tower", lat = 35.66612, lon = 139.73129, heading = 40.7, h = 248.1, radius = 40.0, osm = [103007069], mod = "Minato", f = "midtown"},
	{id = "toranomon_mori", name = "Toranomon Hills Mori Tower", lat = 35.66684, lon = 139.74915, heading = 24.0, h = 255.5, radius = 70.0, osm = [390949465], mod = "Minato", f = "tora_mori"},
	{id = "toranomon_business", name = "Toranomon Hills Business Tower", lat = 35.66780, lon = 139.74993, heading = 21.7, h = 185.4, radius = 40.0, osm = [819117399], mod = "Minato", f = "tora_business"},
	{id = "toranomon_residence", name = "Toranomon Hills Residential Tower", lat = 35.66603, lon = 139.74853, heading = 23.0, h = 221.5, radius = 28.0, osm = [819117400], mod = "Minato", f = "tora_residence"},
	{id = "toranomon_station", name = "Toranomon Hills Station Tower", lat = 35.66755, lon = 139.74691, heading = 23.4, h = 265.8, radius = 55.0, osm = [1158726591], mod = "Minato", f = "tora_station"},
	{id = "azabudai_mori", name = "Azabudai Hills Mori JP Tower", lat = 35.66085, lon = 139.74066, heading = 26.0, h = 325.2, radius = 42.0, osm = [1158739441], mod = "Minato", f = "azabudai"},
	{id = "azabudai_a", name = "Azabudai Hills Residence A", lat = 35.66219, lon = 139.74029, heading = 36.0, h = 237.2, radius = 28.0, osm = [1158739444], mod = "Minato", f = "azabu_a"},
	{id = "azabudai_b", name = "Azabudai Hills Residence B", lat = 35.66259, lon = 139.73902, heading = 36.0, h = 262.8, radius = 30.0, osm = [1158739445], mod = "Minato", f = "azabu_b"},
	{id = "scramble_square", name = "Shibuya Scramble Square", lat = 35.65837, lon = 139.70223, heading = 68.6, h = 230.0, radius = 38.0, osm = [617560918], mod = "Corners", f = "scramble"},
	{id = "corner_cylinder", name = "Cylinder corner store, Shibuya", lat = 35.65954, lon = 139.69871, heading = 115.0, h = 45.2, radius = 28.0, osm = [55895868, 671085515], mod = "Corners", f = "corner_cylinder"},
	{id = "crossing_screen", name = "Screen building at Shibuya crossing", lat = 35.65987, lon = 139.70035, heading = 195.0, h = 45.9, radius = 14.0, osm = [136691386], mod = "Corners", f = "screen_front"},
	{id = "crossing_boards", name = "Billboard building at Shibuya crossing", lat = 35.65986, lon = 139.70093, heading = 2.5, h = 43.0, radius = 16.0, osm = [116806281], mod = "Corners", f = "magnet"},
	{id = "ginza_clock", name = "Clock-tower corner, Ginza", lat = 35.67164, lon = 139.76502, heading = 41.0, h = 42.5, radius = 17.0, osm = [103509469, 1341775164, 1341815191, 1341815951], mod = "Corners", f = "clock_corner"},
	{id = "sukiyabashi", name = "Neon corner at Sukiyabashi", lat = 35.67213, lon = 139.76320, heading = 40.0, h = 42.8, radius = 16.0, osm = [39520708], mod = "Corners", f = "sukiyabashi"},
	{id = "kabuki_theatre", name = "Kabuki theatre", lat = 35.669652, lon = 139.768076, heading = 222.0, h = 145.0, radius = 45.0, osm = [662901403, 4859313], mod = "Corners", f = "kabuki"},
	{id = "tokyo_station", name = "Tokyo Station, Marunouchi front", lat = 35.681182, lon = 139.765983, heading = 288.1, h = 45.0, radius = 25.0, osm = [4856156], mod = "Central", f = "station"},
	{id = "diet", name = "National Diet Building", lat = 35.675887, lon = 139.744875, heading = 77.4, h = 65.45, radius = 60.0, osm = [3361370, 331852164, 331852176], mod = "Central", f = "diet"},
	{id = "budokan", name = "Nippon Budokan", lat = 35.69336, lon = 139.74987, heading = 14.0, h = 42.0, radius = 45.0, osm = [43896730], mod = "Central", f = "budokan"},
	{id = "capsule_tower", name = "Capsule tower, Ginza 8-chome", lat = 35.66567, lon = 139.76336, heading = 44.0, h = 56.4, radius = 16.0, osm = [], mod = "Central", f = "capsules"},
	{id = "sphere_building", name = "Sphere building, Odaiba", lat = 35.62674, lon = 139.77426, heading = 146.7, h = 146.0, radius = 80.0, osm = [287770734, 287906915, 287770785, 287770778, 287770784, 287770772, 287770766, 287770738, 287770737, 287770740, 287770774], mod = "Central", f = "sphere_building"},
	{id = "hamarikyu", name = "Hamarikyu Gardens", lat = 35.660222, lon = 139.763622, heading = 0.0, h = 20.0, radius = 0.0, osm = [87456655, 282689905, 431523397, 282689910], mod = "Central", f = "hamarikyu"},
	{id = "akiba_hall", name = "Radio-parts hall, Akihabara", lat = 35.69788, lon = 139.77195, heading = 270.7, h = 46.0, radius = 16.0, osm = [47127856, 89023088], mod = "Neon", f = "akiba_hall"},
	{id = "akiba_corner_a", name = "Electric-town corner (north-west)", lat = 35.69903, lon = 139.77086, heading = 94.0, h = 38.0, radius = 14.0, osm = [89047124, 89047127, 89047130], mod = "Neon", f = "akiba_corner_a"},
	{id = "akiba_corner_b", name = "Electric-town front (north)", lat = 35.69926, lon = 139.77098, heading = 94.1, h = 41.0, radius = 11.0, osm = [89181581], mod = "Neon", f = "akiba_corner_b"},
	{id = "akiba_corner_c", name = "Electric-town front (south)", lat = 35.69731, lon = 139.77147, heading = 270.3, h = 37.0, radius = 12.0, osm = [89023082], mod = "Neon", f = "akiba_corner_c"},
	{id = "fuji", name = "Mount Fuji", lat = 35.3606, lon = 138.7274, heading = 0.0, h = 3776.0, radius = 0.0, osm = [], mod = "Central", f = "fuji"},
]

static func entry(id: String) -> Dictionary:
	for e in ENTRIES:
		if e.id == id:
			return e
	return {}

## Switch distances: tall things keep their detail longer.
static func lod_near(e: Dictionary) -> float: return 1100.0 if e.id == "tokyo_tower" else clampf(e.h * 2.2 + 160.0, 220.0, 800.0)
static func lod_mid(e: Dictionary) -> float: return 3200.0 if e.id == "tokyo_tower" else clampf(e.h * 8.0 + 400.0, 700.0, 2600.0)

## East and south offset in metres of a coordinate from an origin (WGS84 series, same as tools/mapdata).
static func to_map(lat: float, lon: float, lat0 := LAT0, lon0 := LON0) -> Vector2:
	var f := deg_to_rad(lat0)
	return Vector2((lon - lon0) * (111412.84 * cos(f) - 93.5 * cos(3.0 * f)), -(lat - lat0) * (111132.95 - 559.85 * cos(2.0 * f)))

static func basis(heading: float) -> Basis: return Basis(Vector3.UP, -deg_to_rad(heading))
static func xform(e: Dictionary, ground_y := 0.0, lat0 := LAT0, lon0 := LON0) -> Transform3D:
	var p := to_map(e.lat, e.lon, lat0, lon0)
	return Transform3D(Basis.IDENTITY if e.id == "fuji" else basis(e.heading), Vector3(0, 0, 0) if e.id == "fuji" else Vector3(p.x, ground_y, p.y))

## Road centre lines (x east, y road surface above the sea, z south; metres from LAT0/LON0) that fit the bridge models:
## "upper" expressway and "lower" ordinary road with the guideway, from the ends of the Shibaura ramps to the Daiba anchorage.
static func road_profile() -> Dictionary:
	var out := {}
	var ramps: Dictionary = Bridge.approaches()
	var at := to_map(35.637240, 139.756444)
	var b := xform(entry("rainbow_bridge"))
	for k: String in ["lower", "upper"]:
		var p := PackedVector3Array()
		var r: PackedVector3Array = ramps[k]
		for i in range(r.size() - 1, -1, -1):
			p.append(r[i] + Vector3(at.x, 0, at.y))
		for i in 39:
			var s := -361.0 + 19.0 * i * 1.0
			p.append(b * Vector3(0, Bridge.lower_road(s) if k == "lower" else Bridge.upper_road(s), -s))
		p.append(b * Vector3(0, Bridge.lower_road(465) if k == "lower" else Bridge.upper_road(465), -465))
		out[k] = p
	return out

## One more neon-stacked shop building for generic plots: front on -Z, origin at the footprint centre. kind "electric" or "night",
## corner -1 / 0 / 1 also dresses the -X / no / +X side.
static func neon_stack(lod: int, w: float, d: float, h: float, seed_v: int, kind := "electric", corner := 0) -> Dictionary:
	var m := M.new()
	m.lod = lod
	Neon.stack(m, w, d, h, seed_v, kind, corner)
	return m.arrays()

static func build(id: String, lod := 0) -> Dictionary:
	var m := M.new()
	m.lod = clampi(lod, 0, 2)
	m.seed = fposmod(id.hash() * 0.000123, 1.0) * 0.98 + 0.01
	var e := entry(id)
	if e.is_empty():
		push_error("TokyoLandmarks: unknown id " + id)
		return {}
	var mod: Script = MODS[e.mod]
	mod.call(e.f, m)
	var a := m.arrays()
	if id == "fuji":
		a = {"fuji": a.lattice}
	return a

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
		p.render_priority = 1
		var y := _mat("fuji")
		y.render_priority = -100
		_mats = {"body": b, "glow": _mat("glow"), "points": p, "lattice": _mat("lattice"), "screens": CityMaterials.billboard(), "fuji": y}
	return _mats

static func _mat(n: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://src/landmarks/tokyo/shaders/%s.gdshader" % n)
	return m

## Mesh from arrays (or built here). Main thread.
static func mesh(id: String, lod := 0, arrays := {}) -> ArrayMesh:
	var a := arrays if not arrays.is_empty() else build(id, lod)
	var out := ArrayMesh.new()
	for k: String in a:
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a[k])
		out.surface_set_material(out.get_surface_count() - 1, materials()[k])
	if id == "fuji":
		out.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
	return out
