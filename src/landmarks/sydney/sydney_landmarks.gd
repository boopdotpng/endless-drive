class_name SydneyLandmarks
## Hand-modeled iconic Sydney landmarks for Endless Drive.
## Multi-threaded ArrayMesh API matching LondonLandmarks / SfLandmarks / TokyoLandmarks.
const M := preload("res://src/landmarks/sydney/sydney_mesh.gd")
const Styles := preload("res://src/landmarks/sydney/sydney_styles.gd")
const OperaHouse := preload("res://src/landmarks/sydney/opera_house.gd")
const HarbourBridge := preload("res://src/landmarks/sydney/harbour_bridge.gd")
const Skyline := preload("res://src/landmarks/sydney/sydney_skyline.gd")
const MODS := {"OperaHouse": OperaHouse, "HarbourBridge": HarbourBridge, "Skyline": Skyline}

const LAT0 := -33.8600
const LON0 := 151.2150

## Every hand-modeled landmark in Sydney. Footprints are suppressed in tools/mapdata/sydney/build.py.
const ENTRIES: Array[Dictionary] = [
	{id = "opera_house",    name = "Sydney Opera House",           lat = -33.85678, lon = 151.21528, heading = 348.0, h = 67.4,  sea = true,  mod = "OperaHouse",    f = "build"},
	{id = "harbour_bridge", name = "Sydney Harbour Bridge",        lat = -33.85235, lon = 151.21072, heading =  27.2, h = 134.0, sea = true,  mod = "HarbourBridge", f = "build"},
	{id = "sydney_tower",   name = "Sydney Tower Eye",             lat = -33.87049, lon = 151.20894, heading =   6.0, h = 309.0, sea = false, mod = "Skyline",       f = "sydney_tower"},
	{id = "crown_sydney",   name = "Crown Sydney (Barangaroo)",    lat = -33.86215, lon = 151.20105, heading = 340.0, h = 271.0, sea = false, mod = "Skyline",       f = "crown_sydney"},
	{id = "luna_park",      name = "Luna Park Sydney",             lat = -33.84775, lon = 151.20985, heading = 252.0, h = 42.0,  sea = true,  mod = "Skyline",       f = "luna_park_base"},
	{id = "bondi_beach",    name = "Bondi Beach & Pavilion",       lat = -33.89080, lon = 151.27750, heading =  43.0, h = 16.0,  sea = true,  mod = "Skyline",       f = "bondi_beach"},
]

static func entry(id: String) -> Dictionary:
	for e in ENTRIES:
		if e.id == id:
			return e
	return {}

static func lod_near(e: Dictionary) -> float:
	return 1100.0 if e.id in ["harbour_bridge", "opera_house"] else clampf(e.h * 2.5 + 320.0, 380.0, 950.0)

static func lod_mid(e: Dictionary) -> float:
	return 3800.0 if e.id in ["harbour_bridge", "opera_house", "sydney_tower", "crown_sydney"] else 2400.0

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
	if id == "luna_park_wheel":
		Skyline.luna_park_wheel(m)
		return m.arrays()
	var e := entry(id)
	if e.is_empty():
		push_error("SydneyLandmarks: unknown id " + id)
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
		_mats = {"body": b, "glow": _mat("glow"), "points": p, "lattice": _mat("lattice"), "wires": _mat("wires"), "pools": _mat("pools")}
	return _mats

static func _mat(n: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://src/landmarks/sydney/shaders/%s.gdshader" % n)
	return m

static func mesh(id: String, lod := 0, opts := {}) -> ArrayMesh:
	var a := build(id, lod, opts)
	var out := ArrayMesh.new()
	var mats := materials()
	for k: String in a:
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a[k])
		out.surface_set_material(out.get_surface_count() - 1, mats[k])
	return out
