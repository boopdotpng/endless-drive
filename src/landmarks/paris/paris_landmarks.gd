class_name ParisLandmarks
## Hand-modeled Paris landmarks for Endless Drive.
## Multi-threaded ArrayMesh API matching LondonLandmarks / SfLandmarks / NycLandmarks.
const M := preload("res://src/landmarks/paris/paris_mesh.gd")
const Styles := preload("res://src/landmarks/paris/paris_styles.gd")
const Eiffel := preload("res://src/landmarks/paris/eiffel_tower.gd")
const Axe := preload("res://src/landmarks/paris/axe_historique.gd")
const Seine := preload("res://src/landmarks/paris/seine_monuments.gd")
const MODS := {"Eiffel": Eiffel, "Axe": Axe, "Seine": Seine}

const LAT0 := 48.8656
const LON0 := 2.3212

## Every hand-modeled landmark in Central Paris. Footprints are suppressed in tools/mapdata/paris/build.py.
const ENTRIES: Array[Dictionary] = [
	{id = "eiffel_tower",       name = "Tour Eiffel (Eiffel Tower)",          lat = 48.85826, lon = 2.29451, heading =  45.0, h = 330.0, sea = false, mod = "Eiffel", f = "build"},
	{id = "arc_de_triomphe",    name = "Arc de Triomphe",                     lat = 48.87375, lon = 2.29503, heading = 295.6, h =  50.0, sea = false, mod = "Axe",    f = "arc_de_triomphe"},
	{id = "louvre_pyramid",     name = "Pyramide du Louvre",                  lat = 48.86106, lon = 2.33576, heading = 295.6, h =  22.0, sea = false, mod = "Axe",    f = "louvre_pyramid"},
	{id = "concorde_obelisk",   name = "Obélisque de Louxor (Concorde)",      lat = 48.86563, lon = 2.32124, heading = 295.6, h =  33.0, sea = false, mod = "Axe",    f = "concorde_obelisk"},
	{id = "notre_dame",         name = "Cathédrale Notre-Dame de Paris",      lat = 48.85288, lon = 2.34993, heading = 292.0, h =  96.0, sea = false, mod = "Seine",  f = "notre_dame"},
	{id = "grand_palais",       name = "Grand Palais",                        lat = 48.86620, lon = 2.31264, heading =   4.5, h =  56.0, sea = false, mod = "Seine",  f = "grand_palais"},
	{id = "pont_alexandre_iii", name = "Pont Alexandre III",                  lat = 48.86365, lon = 2.31355, heading =   4.5, h =  24.0, sea = true,  mod = "Seine",  f = "pont_alexandre_iii"},
	{id = "invalides_dome",     name = "Dôme des Invalides",                  lat = 48.85506, lon = 2.31254, heading =   4.5, h = 107.0, sea = false, mod = "Seine",  f = "invalides_dome"},
]

static func entry(id: String) -> Dictionary:
	for e in ENTRIES:
		if e.id == id:
			return e
	return {}

static func lod_near(e: Dictionary) -> float:
	return 1100.0 if e.id == "eiffel_tower" else clampf(e.h * 2.4 + 280.0, 320.0, 880.0)

static func lod_mid(e: Dictionary) -> float:
	return 4800.0 if e.id == "eiffel_tower" else clampf(e.h * 9.0 + 750.0, 1000.0, 3400.0)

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
		push_error("ParisLandmarks: unknown id " + id)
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
	m.shader = load("res://src/landmarks/paris/shaders/%s.gdshader" % n)
	return m

static func mesh(id: String, lod := 0, opts := {}) -> ArrayMesh:
	var a := build(id, lod, opts)
	var out := ArrayMesh.new()
	var mats := materials()
	for k: String in a:
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a[k])
		out.surface_set_material(out.get_surface_count() - 1, mats[k])
	return out
