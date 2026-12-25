class_name CityMaterials
## Shared cached materials. Mesh inputs are documented in CONTRACT.md. Details worth knowing:
## - road(): UV.x + is the right-hand side of travel. Lanes are 2 * half width / lanes, at most 3.75 m; the rest is shoulder.
## - facade(): COLOR rgb is an sRGB tint. Do not share vertices between buildings (seed, height and style are read flat).
## - sidewalk(), terrain(), water() work in world space and need only positions and normals. Leave COLOR out, or:
##   terrain COLOR = rgb tint, a = 1 - beach sand. water COLOR.a = 1 - surf foam (water ignores rgb).
## - billboard(): animated abstract screen, UV 0..1 with v downwards (as on a QuadMesh). Follows the music.
const SHADERS := "res://src/atmosphere/shaders/"
const TEXTURES := "res://src/atmosphere/textures/"
static var _cache := {}
static var _globals_ready := false

## Registers the extra global uniforms. Safe to call any number of times.
static func ensure_globals() -> void:
	if _globals_ready:
		return
	_globals_ready = true
	RenderingServer.global_shader_parameter_add(&"world_origin", RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4.ZERO)
	RenderingServer.global_shader_parameter_add(&"rain_amount", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0)
	RenderingServer.global_shader_parameter_add(&"neon_era", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.15)
	RenderingServer.global_shader_parameter_add(&"sky_zenith_g", RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4(0.10, 0.19, 0.58, 0.5))
	RenderingServer.global_shader_parameter_add(&"sky_horizon_g", RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4(0.68, 0.65, 0.72, 0.0))
	RenderingServer.global_shader_parameter_add(&"sun_dir_g", RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4(0.50, 0.65, 0.57, 1.0))
	RenderingServer.global_shader_parameter_add(&"moon_dir_g", RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4(-0.40, 0.55, -0.73, 0.0))

static func _surface(shader: String, textures: Array[String] = ["noise", "asphalt"]) -> Material:
	if not _cache.has(shader):
		ensure_globals()
		var m := ShaderMaterial.new()
		m.shader = load(SHADERS + shader + ".gdshader")
		for t in textures:
			m.set_shader_parameter(t + "_tex", load(TEXTURES + t + ".res"))
		_cache[shader] = m
	return _cache[shader]

static func road() -> Material: return _surface("road", ["noise", "asphalt", "asphalt_pbr"])
static func facade() -> Material: return _surface("facade", ["noise", "asphalt", "words", "facade_pbr"])
static func sidewalk() -> Material: return _surface("sidewalk", ["noise", "asphalt", "sidewalk_pbr"])
static func water() -> Material: return _surface("water", ["noise", "waves"])
static func terrain() -> Material: return _surface("terrain", ["noise", "asphalt", "waves", "asphalt_pbr", "facade_pbr"])
static func billboard() -> Material: return _surface("billboard", [])

## Street lamp lenses: orange sodium for main roads, blue-green mercury for old side streets. Dark by day.
static func sodium_lamp() -> Material: return _lamp("sodium", Color(1.0, 0.60, 0.22), 10.0)
static func mercury_lamp() -> Material: return _lamp("mercury", Color(0.70, 1.0, 0.90), 7.0)

static func _lamp(key: String, color: Color, energy: float) -> Material:
	if not _cache.has(key):
		var m := ShaderMaterial.new()
		m.shader = load(SHADERS + "lamp.gdshader")
		m.set_shader_parameter("tube", color)
		m.set_shader_parameter("energy", energy)
		_cache[key] = m
	return _cache[key]

static func neon(color: Color, energy := 4.0) -> Material:
	var key := "neon%s%.1f" % [color.to_html(), energy]
	if not _cache.has(key):
		var m := ShaderMaterial.new()
		m.shader = load(SHADERS + "neon.gdshader")
		m.set_shader_parameter("tube", color)
		m.set_shader_parameter("energy", energy)
		# About one colour in four leans towards the current song's cover.
		m.set_shader_parameter("follow_tint", 0.6 if key.hash() % 4 == 0 else 0.0)
		_cache[key] = m
	return _cache[key]
