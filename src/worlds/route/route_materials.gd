class_name RouteMaterials
## Materials used by every route. The road and water come from CityMaterials.

const DIR := "res://src/worlds/route/"

static func make(meta: Dictionary) -> Dictionary:
	var noise := load(DIR + "textures/noise.png")
	var m := {"road": CityMaterials.road(), "water": CityMaterials.water()}
	var terrain := _shader("terrain.gdshader")
	terrain.set_shader_parameter("noise_tex", noise)
	terrain.set_shader_parameter("rock_n", load(DIR + "textures/rock_n.png"))
	terrain.set_shader_parameter("ground_n", load(DIR + "textures/ground_n.png"))
	terrain.set_shader_parameter("sea", 1.0 if meta.sea else 0.0)
	for k: String in meta.biome:
		var c: Array = meta.biome[k]
		terrain.set_shader_parameter("c_" + k, Vector3(c[0], c[1], c[2]))
	m.terrain = terrain
	m.gravel = terrain
	m.concrete = _shader("concrete.gdshader")
	m.concrete.set_shader_parameter("noise_tex", noise)
	m.glow = _shader("glow.gdshader")
	var g: Array = meta.biome.grass
	var s: Array = meta.biome.scrub
	m.grass = Plants.grass_material(Color(g[0], g[1], g[2]) * 1.35, Color(s[0], s[1], s[2]) * 1.8)
	return m

static func _shader(file: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(DIR + file)
	return m
