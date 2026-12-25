extends Node3D
## Day/night, weather, post effects and tire effects. Added by main.gd as "atmosphere".

const Rain := preload("res://src/atmosphere/rain.gd")
const TireEffects := preload("res://src/atmosphere/tire_effects.gd")
const LookPass := preload("res://src/atmosphere/look_pass.gd")
const LightField := preload("res://src/atmosphere/light_field.gd")
enum { PERFORMANCE, BALANCED, BEAUTY }
const SUNRISE := 6.0
const SUNSET := 19.0
const STEP := 0.2            ## Seconds between sky and light updates; keeps shadows and radiance steady.

## Hour, zenith, horizon, sun glow, cloud lit, cloud dark, exposure. Linear colours.
const KEYS := [
	[0.0, Vector3(0.006, 0.007, 0.024), Vector3(0.045, 0.018, 0.066), Vector3(0, 0, 0), Vector3(0.035, 0.026, 0.060), Vector3(0.010, 0.009, 0.022), 1.15],
	[4.9, Vector3(0.007, 0.008, 0.028), Vector3(0.050, 0.022, 0.070), Vector3(0, 0, 0), Vector3(0.035, 0.026, 0.060), Vector3(0.010, 0.009, 0.022), 1.15],
	[5.7, Vector3(0.030, 0.042, 0.140), Vector3(0.300, 0.150, 0.240), Vector3(0.55, 0.18, 0.16), Vector3(0.300, 0.150, 0.220), Vector3(0.060, 0.050, 0.110), 1.12],
	[6.4, Vector3(0.090, 0.145, 0.360), Vector3(0.760, 0.440, 0.340), Vector3(1.40, 0.58, 0.24), Vector3(0.950, 0.560, 0.420), Vector3(0.200, 0.170, 0.260), 1.05],
	[7.6, Vector3(0.095, 0.205, 0.530), Vector3(0.640, 0.640, 0.680), Vector3(0.70, 0.45, 0.22), Vector3(1.150, 0.980, 0.820), Vector3(0.360, 0.390, 0.480), 0.98],
	[10.0, Vector3(0.095, 0.190, 0.600), Vector3(0.640, 0.660, 0.780), Vector3(0.42, 0.32, 0.18), Vector3(1.320, 1.210, 1.060), Vector3(0.450, 0.450, 0.620), 0.96],
	[15.5, Vector3(0.100, 0.185, 0.590), Vector3(0.690, 0.640, 0.700), Vector3(0.52, 0.36, 0.17), Vector3(1.340, 1.180, 0.980), Vector3(0.450, 0.430, 0.600), 0.96],
	[17.4, Vector3(0.095, 0.185, 0.470), Vector3(0.800, 0.600, 0.460), Vector3(1.05, 0.55, 0.20), Vector3(1.300, 0.940, 0.640), Vector3(0.340, 0.320, 0.400), 0.98],
	[18.4, Vector3(0.090, 0.100, 0.330), Vector3(0.920, 0.400, 0.310), Vector3(1.90, 0.62, 0.20), Vector3(1.350, 0.560, 0.360), Vector3(0.190, 0.130, 0.250), 1.05],
	[19.1, Vector3(0.048, 0.036, 0.180), Vector3(0.620, 0.170, 0.360), Vector3(1.30, 0.26, 0.30), Vector3(0.800, 0.200, 0.360), Vector3(0.090, 0.050, 0.150), 1.12],
	[19.8, Vector3(0.020, 0.016, 0.080), Vector3(0.230, 0.060, 0.220), Vector3(0.36, 0.06, 0.20), Vector3(0.200, 0.060, 0.170), Vector3(0.030, 0.020, 0.060), 1.15],
	[20.9, Vector3(0.007, 0.008, 0.028), Vector3(0.055, 0.020, 0.076), Vector3(0, 0, 0), Vector3(0.040, 0.027, 0.064), Vector3(0.011, 0.010, 0.024), 1.15],
	[24.0, Vector3(0.006, 0.007, 0.024), Vector3(0.045, 0.018, 0.066), Vector3(0, 0, 0), Vector3(0.035, 0.026, 0.060), Vector3(0.010, 0.009, 0.022), 1.15],
]

## The normal print: hour, exposure, contrast, saturation, sodium, lift, shadow tint, light tint. A light dose of film mode's stock.
## Shadows always carry colour: violet by day, plum at sunset, navy at night.
const PRINT := [
	[0.0, 1.16, 0.22, 1.08, 0.40, Vector3(0.034, 0.040, 0.074), Vector3(0.91, 0.94, 1.20), Vector3(1.09, 0.965, 0.87)],
	[5.2, 1.16, 0.22, 1.08, 0.40, Vector3(0.036, 0.040, 0.074), Vector3(0.92, 0.94, 1.18), Vector3(1.09, 0.965, 0.88)],
	[6.4, 1.10, 0.20, 1.06, 0.20, Vector3(0.062, 0.050, 0.074), Vector3(0.98, 0.96, 1.10), Vector3(1.09, 0.965, 0.92)],
	[9.0, 1.07, 0.22, 1.08, 0.0, Vector3(0.050, 0.045, 0.072), Vector3(0.95, 0.96, 1.13), Vector3(1.07, 0.995, 0.90)],
	[14.5, 1.07, 0.22, 1.08, 0.0, Vector3(0.050, 0.044, 0.072), Vector3(0.96, 0.95, 1.14), Vector3(1.08, 0.995, 0.88)],
	[17.8, 1.10, 0.22, 1.10, 0.0, Vector3(0.064, 0.046, 0.066), Vector3(1.02, 0.92, 1.08), Vector3(1.11, 0.970, 0.83)],
	[19.2, 1.14, 0.20, 1.10, 0.25, Vector3(0.054, 0.042, 0.080), Vector3(0.97, 0.93, 1.14), Vector3(1.10, 0.955, 0.90)],
	[20.6, 1.16, 0.22, 1.08, 0.40, Vector3(0.036, 0.040, 0.076), Vector3(0.91, 0.94, 1.20), Vector3(1.09, 0.965, 0.87)],
	[24.0, 1.16, 0.22, 1.08, 0.40, Vector3(0.034, 0.040, 0.074), Vector3(0.91, 0.94, 1.20), Vector3(1.09, 0.965, 0.87)],
]
## Air and ground by mode: haze by day, haze by night (fog density per metre), haze tint, colour the ground throws back up (linear).
## Worlds should configure this table and not write to env themselves.
const REGIONS := {
	"": [0.00027, 0.00048, Vector3(1.03, 1.0, 0.98), Vector3(0.30, 0.26, 0.21)],
	"city": [0.00040, 0.00064, Vector3(1.02, 0.98, 1.04), Vector3(0.27, 0.25, 0.24)],
	"manhattan": [0.00027, 0.00041, Vector3(1.04, 1.0, 0.97), Vector3(0.29, 0.26, 0.23)],
	"london": [0.00035, 0.00055, Vector3(0.97, 0.99, 1.05), Vector3(0.24, 0.25, 0.24)],
	"paris": [0.00027, 0.00044, Vector3(1.06, 1.0, 0.94), Vector3(0.36, 0.31, 0.24)],
	"riviera": [0.00022, 0.00037, Vector3(1.06, 1.01, 0.96), Vector3(0.42, 0.34, 0.25)],
	"alps": [0.00018, 0.00031, Vector3(0.92, 0.99, 1.12), Vector3(0.34, 0.36, 0.40)],
	"hong_kong": [0.00038, 0.00058, Vector3(1.02, 0.98, 1.06), Vector3(0.26, 0.27, 0.28)],
	"pch": [0.00029, 0.00045, Vector3(1.05, 1.0, 0.97), Vector3(0.36, 0.28, 0.17)],
	"miami": [0.00041, 0.00057, Vector3(1.05, 1.0, 1.02), Vector3(0.40, 0.34, 0.27)],
	"keys": [0.00024, 0.00039, Vector3(0.98, 1.02, 1.03), Vector3(0.40, 0.38, 0.30)],
	"vegas": [0.00008, 0.00013, Vector3(1.12, 1.0, 0.88), Vector3(0.44, 0.33, 0.21)],
	"dubai": [0.00019, 0.00012, Vector3(1.20, 1.0, 0.78), Vector3(0.46, 0.38, 0.27)],
	"valley": [0.00033, 0.00045, Vector3(1.12, 1.0, 0.86), Vector3(0.38, 0.31, 0.21)],
	"charlotte": [0.00029, 0.00045, Vector3(1.0, 1.0, 1.02), Vector3(0.22, 0.25, 0.15)],
	"blue_ridge": [0.00024, 0.00037, Vector3(0.88, 0.98, 1.16), Vector3(0.22, 0.24, 0.13)],
	"tokyo": [0.00035, 0.00045, Vector3(1.0, 1.0, 1.04), Vector3(0.26, 0.26, 0.26)],
	"sf": [0.00039, 0.00064, Vector3(0.98, 1.0, 1.05), Vector3(0.29, 0.27, 0.23)],
	"cape_town": [0.00026, 0.00041, Vector3(1.04, 1.0, 0.98), Vector3(0.38, 0.28, 0.20)],
	"rio": [0.00034, 0.00049, Vector3(1.06, 0.99, 1.02), Vector3(0.34, 0.30, 0.24)],
	"sydney": [0.00022, 0.00037, Vector3(0.98, 1.01, 1.04), Vector3(0.34, 0.31, 0.24)],
}

## UI may set this to hold Game.rain and Game.wetness where they are.
var weather_locked := false
## Horizontal direction to the nearest lit city, length 0..1, in scene space. Worlds or the skyline may set it.
var light_dome := Vector3.ZERO
## 0 open air .. 1 inside a tunnel. Worlds may set this to dim daytime sky ambient and sun light.
var tunnel_k := 0.0
var _applied_tunnel := 0.0
## Current values before film mode or anyone else grades them. Read-only.
var night := 1.0
var overcast := 0.0
var exposure := 1.0
var sun_dir := Vector3.UP
var moon_dir := Vector3.UP
var sky_zenith := Vector3.ZERO
var sky_horizon := Vector3.ZERO
var haze_color := Vector3.ZERO
var neon_era := 0.15          ## 0 = 1986, 1 = cyberpunk. Follows ERA by mode; eases when changed.
var quality := BEAUTY
var env := Environment.new()
var sun := DirectionalLight3D.new() ## Sun by day, moon by night; dark while they swap.
var rain := Rain.new()
var tires := TireEffects.new()
var look := LookPass.new()
var lamps := LightField.new()
var film_k := 0.0:
	set(v):
		if v != film_k:
			film_k = v
			_apply_look(Game.time_of_day)
## film_k: film mode writes its share here; the normal print and vignette step aside.
var _sky_mat := ShaderMaterial.new()
var _tick := 0.0
var _cloud_drift := Vector2(0.31, 0.12)
var _rain_target := 0.0
var _dry_floor := 0.45
var _spell := 150.0
var _night_shadows := false
const NIGHT_FILL := Color(0.075, 0.100, 0.190)   ## Linear.
## City glow in the sky by mode; open country is darker.
const CITY_GLOW := {"city": 1.0, "manhattan": 1.0, "london": 0.9, "paris": 0.85, "riviera": 0.45, "alps": 0.12, "hong_kong": 1.0, "cape_town": 0.40, "rio": 0.75, "sydney": 0.80, "miami": 0.8, "highway": 0.7, "valley": 0.6, "charlotte": 0.6, "vegas": 1.0, "dubai": 0.8, "tokyo": 1.0, "sf": 0.8, "pch": 0.25, "keys": 0.15, "blue_ridge": 0.12}
const ERA := {"city": 1.0, "highway": 0.6, "manhattan": 0.35, "london": 0.2, "paris": 0.15, "riviera": 0.10, "alps": 0.05, "hong_kong": 0.65, "cape_town": 0.10, "rio": 0.20, "sydney": 0.25}

func _ready() -> void:
	CityMaterials.ensure_globals()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--rain="):
			Game.rain = float(a.get_slice("=", 1))
			weather_locked = true
		elif a.begins_with("--wet=") or a.begins_with("--time="):
			weather_locked = true
		elif a.begins_with("--quality="):
			quality = int(a.get_slice("=", 1))
	_setup_environment()
	sun.name = "sun"
	sun.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	sun.light_angular_distance = 0.0
	sun.shadow_blur = 1.0
	sun.directional_shadow_fade_start = 0.85
	sun.shadow_normal_bias = 1.2
	add_child(sun)
	add_child(rain)
	add_child(tires)
	Game.origin_shifted.connect(_on_shift)
	Game.mode_changed.connect(func(_m: String) -> void: tires.clear(); lamps.reset(); light_dome = Vector3.ZERO; tunnel_k = 0.0; snap())
	set_quality(quality)
	snap()

func _setup_environment() -> void:
	_sky_mat.shader = load("res://src/atmosphere/shaders/sky.gdshader")
	_sky_mat.set_shader_parameter("noise_tex", load("res://src/atmosphere/textures/noise.res"))
	var sky := Sky.new()
	sky.sky_material = _sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.glow_enabled = true
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.glow_intensity = 0.55
	env.glow_strength = 1.0
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.2
	env.glow_hdr_scale = 2.0
	env.glow_hdr_luminance_cap = 8.0
	for i in 7:
		env.set_glow_level(i, [0.0, 0.6, 0.8, 0.55, 0.30, 0.12, 0.0][i])
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_sky_affect = 0.0
	env.fog_aerial_perspective = 0.55
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.14
	env.adjustment_contrast = 1.05
	env.volumetric_fog_length = 200.0
	env.volumetric_fog_detail_spread = 1.6
	env.volumetric_fog_anisotropy = 0.45
	env.volumetric_fog_ambient_inject = 0.08
	env.volumetric_fog_sky_affect = 0.35
	env.volumetric_fog_temporal_reprojection_enabled = true
	env.ssao_radius = 1.6
	env.ssao_intensity = 1.6
	var we := WorldEnvironment.new()
	we.environment = env
	we.compositor = Compositor.new()
	we.compositor.compositor_effects = [look]
	env.adjustment_color_correction = look.grade
	add_child(we)

## 0 Performance, 1 Balanced, 2 Beauty. Also picks the upscaler: at 3456x2234 MetalFX temporal alone costs
## about 3.5 ms (blowing the 8.3 ms 120 fps budget), whereas MetalFX spatial + engine TAA hits ~120+ fps
## while keeping volumetric fog, 4-split shadows, soft filtering, SSR and rich look_pass shading in Beauty.
func set_quality(level: int) -> void:
	quality = clampi(level, 0, 2)
	if DisplayServer.get_name() != "headless" and OS.get_name() == "macOS":
		var vp := get_viewport()
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_METALFX_SPATIAL
		vp.use_taa = true
		vp.scaling_3d_scale = [0.5, 0.6, 0.62][quality]
	RenderingServer.environment_glow_set_use_bicubic_upscale(false)
	var beauty := quality == BEAUTY
	env.ssr_max_steps = 48 if beauty else 32
	RenderingServer.environment_set_ssr_half_size(true)
	env.ssao_enabled = false   # look_pass.gd shades contacts + 1-bounce SSGI + contact shadows at a fraction of the price
	look.shade_radius = 1.75 if beauty else 1.45
	look.gi_k = [0.0, 0.38, 0.68][quality]
	look.mblur_k = [0.0, 0.35, 0.42][quality]
	env.volumetric_fog_enabled = beauty
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if beauty else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = [110.0, 180.0, 340.0][quality]
	sun.directional_shadow_split_1 = 0.22 if not beauty else 0.06
	sun.directional_shadow_blend_splits = beauty
	RenderingServer.directional_shadow_atlas_set_size([2048, 3072, 3072][quality], true)
	RenderingServer.directional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM][quality])
	_night_shadows = false     # street lamps + look_pass own the night; skipping moon shadow map saves ~0.5 ms
	rain.setup([2500, 5000, 8000][quality], [600, 1500, 2500][quality])
	tires.density = [0.6, 1.0, 1.3][quality]
	_apply()

## Jump to the current time and weather without easing (after a time jump or teleport).
func snap() -> void:
	overcast = clampf(Game.rain * 1.4, 0.0, 1.0)
	neon_era = ERA.get(Game.mode, 0.15)
	_push_origin()
	_apply()
	lamps.update(0.0, look, true)

func _on_shift(offset: Vector3) -> void:
	rain.shift(offset)
	tires.shift(offset)
	lamps.shift(offset, look)
	_push_origin()

func _push_origin() -> void:
	RenderingServer.global_shader_parameter_set(&"world_origin", Vector4(fposmod(Game.origin_x, 4096.0), fposmod(Game.origin_z, 4096.0), 0, 0))

func _process(dt: float) -> void:
	_push_origin()
	neon_era = move_toward(neon_era, ERA.get(Game.mode, 0.15), dt * 0.5)
	RenderingServer.global_shader_parameter_set(&"neon_era", neon_era)
	_update_weather(dt)
	if night > 0.02:
		lamps.update(dt, look)
	RenderingServer.global_shader_parameter_set(&"rain_amount", Game.rain)
	_cloud_drift += Vector2(0.00016, 0.00007) * dt * (1.0 + 2.0 * Game.rain)
	_tick += dt
	if _tick >= STEP or absf(tunnel_k - _applied_tunnel) > 0.02:
		_tick = 0.0
		_apply()

func _update_weather(dt: float) -> void:
	overcast = move_toward(overcast, clampf(maxf(Game.rain, _rain_target if not weather_locked else 0.0) * 1.4, 0.0, 1.0), dt / 45.0)
	if weather_locked:
		return
	_spell -= dt
	if _spell < 0.0:
		_spell = randf_range(140.0, 380.0)
		var raining := _rain_target < 0.05 and randf() < 0.45
		_rain_target = randf_range(0.25, 1.0) if raining else 0.0
		_dry_floor = [0.05, 0.4, 0.6][randi() % 3]
	# Clouds gather first.
	var want := _rain_target if overcast > minf(_rain_target * 1.2, 0.95) else 0.0
	Game.rain = move_toward(Game.rain, want, dt / 60.0)
	if Game.rain > 0.02:
		Game.wetness = move_toward(Game.wetness, 1.0, dt * Game.rain / 70.0)
	else:
		Game.wetness = move_toward(Game.wetness, minf(Game.wetness, _dry_floor), dt / 420.0)

static func _row(table: Array, t: float) -> Array:
	for i in range(1, table.size()):
		if t <= table[i][0]:
			var k := smoothstep(0.0, 1.0, (t - table[i - 1][0]) / (table[i][0] - table[i - 1][0]))
			var out := [t]
			for j in range(1, table[i].size()):
				out.append(lerp(table[i - 1][j], table[i][j], k))
			return out
	return table[0]

static func _v3c(v: Vector3) -> Color:
	return Color(v.x, v.y, v.z)

func _apply() -> void:
	var t := Game.time_of_day
	var region: Array = REGIONS.get(Game.mode, REGIONS[""])
	var k := _row(KEYS, t)
	var grey := overcast
	night = Game.night_amount()
	# Sun rises in the east (+X), leans south (+Z), sets over the western sea.
	var a := (t - SUNRISE) / (SUNSET - SUNRISE) * PI
	sun_dir = Vector3(cos(a), sin(a) * 0.86, 0.12 + sin(a) * 0.62).normalized()   # never overhead: shadows keep a shape
	var b := (fposmod(t - SUNSET, 24.0)) / (24.0 - SUNSET + SUNRISE) * PI
	moon_dir = Vector3(cos(b) * 0.8, sin(b) * 0.7, -0.25 - 0.5 * sin(b)).normalized()
	var sun_k := smoothstep(0.0, 0.14, sun_dir.y) * (1.0 - 0.88 * grey)
	var moon_k := smoothstep(0.02, 0.22, moon_dir.y) * night * (1.0 - 0.9 * grey)
	var tk := clampf(tunnel_k, 0.0, 1.0)
	_applied_tunnel = tk
	if sun_dir.y > 0.0:
		var low := 1.0 - smoothstep(0.0, 0.45, sun_dir.y)
		sun.light_color = Color(1.0, lerpf(0.90, 0.46, low * low), lerpf(0.72, 0.16, low))
		sun.light_energy = 2.9 * sun_k * lerpf(1.0, 0.10, tk)
		sun.light_specular = lerpf(1.0, 0.2, tk)
		sun.look_at_from_position(Vector3.ZERO, -sun_dir, Vector3.UP)
		sun.shadow_enabled = sun_k > 0.01 and tk < 0.85
	else:
		sun.light_color = Color(0.46, 0.60, 1.0)
		sun.light_energy = 0.24 * moon_k * lerpf(1.0, 0.15, tk)
		sun.light_specular = 0.35 * lerpf(1.0, 0.2, tk)
		sun.look_at_from_position(Vector3.ZERO, -moon_dir, Vector3.UP)
		sun.shadow_enabled = _night_shadows and moon_k > 0.01 and tk < 0.85
	sun.visible = sun.light_energy > 0.002

	var zen: Vector3 = k[1]
	var hor: Vector3 = k[2]
	var lum := zen.dot(Vector3(0.25, 0.6, 0.15)) * 0.5 + hor.dot(Vector3(0.25, 0.6, 0.15)) * 0.5
	var murk := Vector3(0.88, 0.96, 1.10) * lum * 0.75
	zen = zen.lerp(murk, grey * 0.9)
	hor = hor.lerp(murk * 1.15, grey * 0.75)
	# Open 1986 nights are navy, not violet.
	var old := night * (1.0 - neon_era)
	hor = hor.lerp(Vector3(0.020, 0.024, 0.048) + hor * 0.12, old * 0.85)
	var warm := Vector3(0.30, 0.170, 0.085)
	sky_zenith = zen
	sky_horizon = hor
	var sky_glow: Vector3 = (k[3] as Vector3) * (1.0 - 0.9 * grey)
	RenderingServer.global_shader_parameter_set(&"sky_zenith_g", Vector4(zen.x, zen.y, zen.z, sun_dir.y))
	RenderingServer.global_shader_parameter_set(&"sky_horizon_g", Vector4(hor.x + sky_glow.x * 0.28, hor.y + sky_glow.y * 0.28, hor.z + sky_glow.z * 0.28, grey))
	RenderingServer.global_shader_parameter_set(&"sun_dir_g", Vector4(sun_dir.x, sun_dir.y, sun_dir.z, sun_k))
	RenderingServer.global_shader_parameter_set(&"moon_dir_g", Vector4(moon_dir.x, moon_dir.y, moon_dir.z, moon_k))
	_sky_mat.set_shader_parameter("city_a", warm.lerp(Vector3(0.30, 0.05, 0.22), neon_era))
	_sky_mat.set_shader_parameter("city_b", (warm * 0.55).lerp(Vector3(0.05, 0.10, 0.28), neon_era))
	_sky_mat.set_shader_parameter("lit_dir", Vector3(light_dome.x, 0, light_dome.z))
	_sky_mat.set_shader_parameter("zenith", zen)
	_sky_mat.set_shader_parameter("horizon", hor)
	_sky_mat.set_shader_parameter("glow", k[3] * (1.0 - 0.9 * grey))
	_sky_mat.set_shader_parameter("cloud_lit", (k[4] as Vector3).lerp(murk * 1.3, grey))
	_sky_mat.set_shader_parameter("cloud_dark", (k[5] as Vector3).lerp(murk * 0.6, grey))
	_sky_mat.set_shader_parameter("ground", hor * 0.32 + (region[3] as Vector3) * 1.25 * sun_k * sun_dir.y)
	var city_k: float = CITY_GLOW.get(Game.mode, 0.8)
	_sky_mat.set_shader_parameter("city_k", city_k * (1.0 - 0.35 * grey))
	_sky_mat.set_shader_parameter("sun_dir", sun_dir)
	_sky_mat.set_shader_parameter("moon_dir", moon_dir)
	_sky_mat.set_shader_parameter("night_k", night)
	_sky_mat.set_shader_parameter("cover", lerpf(0.46, 1.02, grey))
	_sky_mat.set_shader_parameter("overcast", grey)
	_sky_mat.set_shader_parameter("drift", _cloud_drift)

	# Dry asphalt is too rough to show reflections, so Balanced saves the pass; Beauty boosts SSR steps on wet roads.
	env.ssr_enabled = quality == BEAUTY or (quality == BALANCED and Game.wetness > (0.10 if env.ssr_enabled else 0.14))
	env.ssr_max_steps = 48 if (quality == BEAUTY and Game.wetness > 0.15) else (36 if quality == BEAUTY else 32)
	exposure = k[6]
	env.tonemap_exposure = exposure
	# Night never falls to black: a navy floor under the sky's own light. Tunnels dim daytime sky ambient so tunnels feel real.
	env.ambient_light_sky_contribution = lerpf(1.0, 0.62, night) * lerpf(1.0, 0.25, tk)
	env.ambient_light_color = NIGHT_FILL.linear_to_srgb()
	env.ambient_light_energy = lerpf(1.0, 1.9, night) * lerpf(1.0, 0.30, tk)
	var haze := hor.lerp(zen, 0.25) + Vector3(0.050, 0.024, 0.010).lerp(Vector3(0.030, 0.008, 0.030), neon_era) * night * city_k
	haze *= region[2]
	haze_color = haze
	env.fog_light_color = _v3c(haze)
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.12 * sun_k * (1.0 - tk)
	env.fog_density = (lerpf(region[0], region[1], night) + 0.0016 * Game.rain) * lerpf(1.0, 0.45, tk)
	env.volumetric_fog_density = lerpf(0.0007, 0.0016, night) + 0.006 * Game.rain
	env.volumetric_fog_albedo = Color(0.75, 0.78, 0.88)
	rain.tint = _v3c(hor * 0.9 + Vector3(0.55, 0.60, 0.80) * night + Vector3.ONE * 0.05)

	_apply_look(t)

func _apply_look(t: float) -> void:
	var share := env.ambient_light_sky_contribution
	var fill := Vector3(NIGHT_FILL.r, NIGHT_FILL.g, NIGHT_FILL.b)
	look.ambient = ((sky_zenith * 0.55 + sky_horizon * 0.45) * share + fill * (1.0 - share)) * env.ambient_light_energy + Vector3.ONE * 0.004
	look.lamp_k = smoothstep(0.35, 0.85, night) * 0.60
	var fog := env.fog_light_color.srgb_to_linear() * env.fog_light_energy
	look.haze = Vector3(fog.r, fog.g, fog.b)
	look.pale = haze_color
	look.haze_density = env.fog_density
	look.shade_color = Vector3(0.88, 0.84, 1.10).lerp(Vector3(0.80, 0.92, 1.25), night)
	look.sun_dir = sun_dir
	var csh_sun := smoothstep(0.04, 0.16, sun_dir.y) * (1.0 - 0.88 * overcast) * (1.0 - clampf(tunnel_k, 0.0, 1.0))
	look.sun_shadow_k = csh_sun * [0.0, 0.38, 0.56][quality]
	look.vignette = 0.16 * (1.0 - film_k)
	var p := _row(PRINT, t)
	var lift: Vector3 = p[5]
	var sh: Vector3 = p[6]
	var li: Vector3 = p[7]
	look.set_grade(PackedFloat32Array([sh.x, sh.y, sh.z, p[1], li.x, li.y, li.z, p[2], lift.x, lift.y, lift.z, p[3], p[4], night, 1.0 - film_k, look.GRADE, 0, 0, 0, 0]))

## For tests/atmosphere_scene.gd: [name, off, on], or a 4th element when the effect is off by default.
func bench_toggles() -> Array:
	var shadow := sun.shadow_enabled
	var out := [
		["glow", func() -> void: env.glow_enabled = false, func() -> void: env.glow_enabled = true],
		["fog + grading", func() -> void: env.fog_enabled = false; env.adjustment_enabled = false, func() -> void: env.fog_enabled = true; env.adjustment_enabled = true],
		["look pass", func() -> void: look.enabled = false, func() -> void: look.enabled = true],
		["ssao half", func() -> void: env.ssao_enabled = true, func() -> void: env.ssao_enabled = false, 1],
		["volumetric fog", func() -> void: env.volumetric_fog_enabled = true, func() -> void: env.volumetric_fog_enabled = false, 1],
		["sdfgi", func() -> void: env.sdfgi_enabled = true, func() -> void: env.sdfgi_enabled = false, 1],
				["ssr full 64 (extra)", func() -> void: env.ssr_max_steps = 64; RenderingServer.environment_set_ssr_half_size(false), func() -> void: env.ssr_max_steps = 36; RenderingServer.environment_set_ssr_half_size(true), 1],
	]
	if env.ssr_enabled:
		out.append(["ssr half 36 steps", func() -> void: env.ssr_enabled = false, func() -> void: env.ssr_enabled = true])
	if shadow:
		out.append(["sun shadow 2 split", func() -> void: sun.shadow_enabled = false, func() -> void: sun.shadow_enabled = true])
		out.append(["sun 4 split (extra)", func() -> void: sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS; sun.directional_shadow_max_distance = 380.0, func() -> void: sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS; sun.directional_shadow_max_distance = 180.0, 1])
	if Game.rain > 0.02:
		out.append(["rain meshes", func() -> void: remove_child(rain), func() -> void: add_child(rain)])
	return out
