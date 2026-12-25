class_name LondonLandmarks
## Hand-modeled London landmarks for Endless Drive.
## Same multi-threaded ArrayMesh API as SfLandmarks / NycLandmarks / TokyoLandmarks.
const M := preload("res://src/landmarks/london/london_mesh.gd")
const Styles := preload("res://src/landmarks/london/london_styles.gd")
const Westminster := preload("res://src/landmarks/london/westminster.gd")
const Bridge := preload("res://src/landmarks/london/tower_bridge.gd")
const Skyline := preload("res://src/landmarks/london/city_skyline.gd")
const Civic := preload("res://src/landmarks/london/west_end_civic.gd")
const MODS := {"Westminster": Westminster, "Bridge": Bridge, "Skyline": Skyline, "Civic": Civic}

const LAT0 := 51.5065
const LON0 := -0.1150

## Every hand-modeled landmark in Central London. Footprints are suppressed in tools/mapdata/london/build.py.
const ENTRIES: Array[Dictionary] = [
	{id = "palace_westminster", name = "Elizabeth Tower (Big Ben) & Palace of Westminster", lat = 51.49940, lon = -0.12465, heading = 6.3, h = 102.0, sea = false, mod = "Westminster", f = "palace_westminster"},
	{id = "tower_bridge",       name = "Tower Bridge",                                    lat = 51.50550, lon = -0.07533, heading = 22.7, h = 65.0, sea = true,  mod = "Bridge",      f = "build"},
	{id = "the_shard",          name = "The Shard",                                       lat = 51.50441, lon = -0.08644, heading = 127.2, h = 309.6, sea = false, mod = "Skyline",   f = "the_shard"},
	{id = "gherkin",            name = "30 St Mary Axe (The Gherkin)",                    lat = 51.51448, lon = -0.08033, heading = 325.0, h = 180.0, sea = false, mod = "Skyline",   f = "gherkin"},
	{id = "london_eye",         name = "London Eye",                                      lat = 51.50334, lon = -0.11968, heading = 7.3, h = 135.0, sea = false, mod = "Westminster", f = "london_eye_base"},
	{id = "st_pauls",           name = "St Paul's Cathedral",                             lat = 51.51377, lon = -0.09848, heading = 253.2, h = 111.0, sea = false, mod = "Civic",     f = "st_pauls"},
	{id = "trafalgar_square",   name = "Nelson's Column & Trafalgar Square",              lat = 51.50776, lon = -0.12793, heading = 254.5, h = 52.0,  sea = false, mod = "Civic",     f = "trafalgar_square"},
	{id = "piccadilly_lights",  name = "Piccadilly Circus Lights & Eros",                 lat = 51.51035, lon = -0.13455, heading = 195.0, h = 25.0,  sea = false, mod = "Civic",     f = "piccadilly_lights"},
	{id = "walkie_talkie",      name = "20 Fenchurch Street (Walkie-Talkie)",             lat = 51.51125, lon = -0.08354, heading = 99.7,  h = 160.0, sea = false, mod = "Skyline",   f = "walkie_talkie"},
	{id = "cheesegrater",       name = "122 Leadenhall Street (Cheesegrater)",            lat = 51.51387, lon = -0.08229, heading = 179.7, h = 224.5, sea = false, mod = "Skyline",   f = "cheesegrater"},
	{id = "buckingham_palace",  name = "Buckingham Palace & Victoria Memorial",           lat = 51.50135, lon = -0.14245, heading = 56.5,  h = 42.0,  sea = false, mod = "Westminster", f = "buckingham_palace"},
]

static func entry(id: String) -> Dictionary:
	for e in ENTRIES:
		if e.id == id:
			return e
	return {}

static func lod_near(e: Dictionary) -> float:
	return 650.0 if e.id in ["tower_bridge", "palace_westminster", "london_eye"] else clampf(e.h * 2.2 + 220.0, 260.0, 820.0)

static func lod_mid(e: Dictionary) -> float:
	return 2400.0 if e.id in ["tower_bridge", "palace_westminster", "the_shard"] else clampf(e.h * 8.0 + 600.0, 800.0, 3200.0)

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
	if id == "london_eye_wheel":
		Westminster.london_eye_wheel(m)
		return m.arrays()
	var e := entry(id)
	if e.is_empty():
		push_error("LondonLandmarks: unknown id " + id)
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
	m.shader = load("res://src/landmarks/london/shaders/%s.gdshader" % n)
	return m

static func mesh(id: String, lod := 0, opts := {}) -> ArrayMesh:
	var a := build(id, lod, opts)
	var out := ArrayMesh.new()
	var mats := materials()
	for k: String in a:
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a[k])
		out.surface_set_material(out.get_surface_count() - 1, mats[k])
	return out
