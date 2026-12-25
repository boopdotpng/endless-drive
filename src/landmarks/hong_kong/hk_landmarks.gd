class_name HkLandmarks
## Hand-modeled Hong Kong landmarks & overhanging Wan Chai / Causeway Bay neon street signs.
## Same multi-threaded ArrayMesh API as LondonLandmarks / SfLandmarks / TokyoLandmarks.
const M := preload("res://src/landmarks/hong_kong/hk_mesh.gd")
const Styles := preload("res://src/landmarks/hong_kong/hk_styles.gd")
const Skyscrapers := preload("res://src/landmarks/hong_kong/hk_skyscrapers.gd")
const Iconic := preload("res://src/landmarks/hong_kong/hk_iconic_places.gd")
const MODS := {"Skyscrapers": Skyscrapers, "Iconic": Iconic}

const LAT0 := 22.2870
const LON0 := 114.1635

## Every hand-modeled landmark in Hong Kong. Footprints are suppressed in tools/mapdata/hong_kong/build.py.
const ENTRIES: Array[Dictionary] = [
	{id = "bank_of_china",   name = "Bank of China Tower",                  lat = 22.27927, lon = 114.16157, heading = 105.8, h = 367.4, foot = Vector2(54, 54), mod = "Skyscrapers", f = "bank_of_china"},
	{id = "two_ifc",         name = "Two International Finance Centre",     lat = 22.28530, lon = 114.15928, heading = 299.5, h = 415.8, foot = Vector2(58, 58), mod = "Skyscrapers", f = "two_ifc"},
	{id = "hsbc_main",       name = "HSBC Main Building",                   lat = 22.28028, lon = 114.15954, heading = 284.6, h = 178.8, foot = Vector2(66, 56), mod = "Skyscrapers", f = "hsbc_main"},
	{id = "lippo_centre",    name = "Lippo Centre",                         lat = 22.27937, lon = 114.16351, heading = 128.1, h = 186.0, foot = Vector2(92, 48), mod = "Skyscrapers", f = "lippo_centre"},
	{id = "central_plaza",   name = "Central Plaza",                        lat = 22.27996, lon = 114.17364, heading =  85.6, h = 374.0, foot = Vector2(60, 56), mod = "Skyscrapers", f = "central_plaza"},
	{id = "the_center",      name = "The Center",                           lat = 22.28461, lon = 114.15473, heading = 190.0, h = 346.0, foot = Vector2(56, 56), mod = "Skyscrapers", f = "the_center"},
	{id = "jardine_house",   name = "Jardine House",                        lat = 22.28300, lon = 114.15915, heading =  31.8, h = 178.5, foot = Vector2(36, 54), mod = "Skyscrapers", f = "jardine_house"},
	{id = "peak_tower",      name = "Peak Tower (Victoria Peak)",           lat = 22.27126, lon = 114.14999, heading =  95.5, h =  40.0, foot = Vector2(68, 28), mod = "Iconic",      f = "peak_tower"},
	{id = "tst_clock_tower", name = "Tsim Sha Tsui Clock Tower",            lat = 22.29359, lon = 114.16954, heading = 130.8, h =  44.5, foot = Vector2(10, 10), mod = "Iconic",      f = "tst_clock_tower"},
	# Overhanging vertical Cantonese neon street sign corridors (Wan Chai Lockhart Rd & Causeway Bay Hennessy Rd)!
	{id = "neon_wanchai",    name = "Wan Chai Neon Sign Canyon",            lat = 22.27820, lon = 114.17205, heading =  84.0, h =  18.0, foot = Vector2.ZERO,    mod = "Iconic",      f = "neon_canyon_wanchai"},
	{id = "neon_cwb",        name = "Causeway Bay Neon Sign Canyon",        lat = 22.28000, lon = 114.18255, heading =  84.0, h =  20.0, foot = Vector2.ZERO,    mod = "Iconic",      f = "neon_canyon_cwb"},
]

static func entry(id: String) -> Dictionary:
	for e in ENTRIES:
		if e.id == id:
			return e
	return {}

static func lod_near(e: Dictionary) -> float:
	if e.id in ["neon_wanchai", "neon_cwb"]:
		return 320.0
	return clampf(e.h * 2.4 + 260.0, 320.0, 1100.0)

static func lod_mid(e: Dictionary) -> float:
	if e.id in ["neon_wanchai", "neon_cwb"]:
		return 750.0
	return clampf(e.h * 9.0 + 700.0, 1200.0, 4200.0)

static func to_map(lat: float, lon: float, lat0 := LAT0, lon0 := LON0) -> Vector2:
	var f := deg_to_rad(lat0)
	return Vector2((lon - lon0) * (111412.84 * cos(f) - 93.5 * cos(3.0 * f)), -(lat - lat0) * (111132.95 - 559.85 * cos(2.0 * f)))

static func basis(heading: float) -> Basis:
	return Basis(Vector3.UP, -deg_to_rad(heading))

static func xform(e: Dictionary, ground_y := 0.0, lat0 := LAT0, lon0 := LON0) -> Transform3D:
	var p := to_map(e.lat, e.lon, lat0, lon0)
	return Transform3D(basis(e.heading), Vector3(p.x, ground_y, p.y))

static func build(id: String, lod := 0, opts := {}) -> Dictionary:
	var m := M.new()
	m.lod = clampi(lod, 0, 2)
	m.seed = fposmod(id.hash() * 0.000123, 1.0) * 0.98 + 0.01
	m.drop = opts.get("drop", 0.0)
	m.opts = opts
	var e := entry(id)
	if e.is_empty():
		push_error("HkLandmarks: unknown id " + id)
		return {}
	MODS[e.mod].call(e.f, m)
	return m.arrays()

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
		_mats = {"body": b, "glow": _mat("glow"), "points": p, "lattice": _mat("lattice"), "pools": _mat("pools")}
	return _mats

static func _mat(n: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://src/landmarks/hong_kong/shaders/%s.gdshader" % n)
	return m

static func mesh(id: String, lod := 0, opts := {}) -> ArrayMesh:
	var a := build(id, lod, opts)
	var out := ArrayMesh.new()
	var mats := materials()
	for k: String in a:
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a[k])
		out.surface_set_material(out.get_surface_count() - 1, mats[k])
	return out
