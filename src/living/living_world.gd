extends Node3D
## Subtle living-world discoveries: distant approach/departure aircraft, drifting harbour ferries/boats,
## and tunnel detection with daylight tunnel atmosphere adaptation.
## Auto-loaded by main.gd as "living_world".

const PLANE_SHADER := preload("res://src/living/shaders/plane.gdshader")
const BOAT_SHADER := preload("res://src/living/shaders/boat.gdshader")
const WAKE_SHADER := preload("res://src/living/shaders/wake.gdshader")
const CITIZENS_SCRIPT := preload("res://src/living/citizens.gd")

## Worlds with distant sky aircraft corridors: mode -> array of [heading_deg, lateral_m, altitude_m, speed_mps, slope_rad]
const PLANE_CORRIDORS := {
	"manhattan": [
		[42.0, 2100.0, 390.0, 96.0, -0.025],
		[222.0, -2600.0, 560.0, 108.0, 0.020],
		[135.0, 3400.0, 740.0, 118.0, -0.012],
	],
	"sf": [
		[118.0, 2200.0, 420.0, 95.0, -0.028],
		[298.0, -2900.0, 620.0, 110.0, 0.022],
		[22.0, 3500.0, 790.0, 120.0, 0.0],
	],
	"tokyo": [
		[162.0, 1950.0, 360.0, 92.0, -0.028],
		[342.0, -2500.0, 540.0, 106.0, 0.024],
		[72.0, 3200.0, 720.0, 116.0, -0.015],
		[245.0, 4100.0, 860.0, 124.0, 0.0],
	],
	"miami": [
		[268.0, 1850.0, 340.0, 90.0, -0.026],
		[88.0, -2400.0, 520.0, 104.0, 0.024],
		[176.0, 3100.0, 700.0, 114.0, 0.0],
	],
	"dubai": [
		[122.0, 2000.0, 380.0, 98.0, -0.025],
		[302.0, -2700.0, 580.0, 112.0, 0.022],
		[38.0, 3600.0, 780.0, 122.0, 0.0],
	],
	"london": [
		[270.0, 1900.0, 380.0, 92.0, -0.026],
		[90.0, -2600.0, 580.0, 106.0, 0.020],
		[195.0, 3400.0, 760.0, 116.0, 0.0],
	],
	"valley": [
		[252.0, 2100.0, 410.0, 94.0, -0.024],
		[72.0, -2800.0, 610.0, 110.0, 0.018],
		[158.0, 3500.0, 800.0, 122.0, 0.0],
	],
	"vegas": [
		[258.0, 1800.0, 330.0, 92.0, -0.028],
		[78.0, -2300.0, 500.0, 106.0, 0.024],
		[188.0, 3200.0, 700.0, 118.0, -0.014],
	],
	"charlotte": [
		[182.0, 2100.0, 410.0, 94.0, -0.024],
		[2.0, -2700.0, 600.0, 108.0, 0.020],
	],
	"paris": [
		[262.0, 2200.0, 440.0, 96.0, -0.022],
		[82.0, -2900.0, 640.0, 110.0, 0.018],
		[170.0, 3600.0, 810.0, 118.0, 0.0],
	],
	"hong_kong": [
		[134.0, 1850.0, 350.0, 90.0, -0.028],
		[314.0, -2500.0, 540.0, 104.0, 0.022],
		[65.0, 3300.0, 740.0, 114.0, 0.0],
	],
	"riviera": [
		[224.0, 2100.0, 420.0, 94.0, -0.024],
		[44.0, -2800.0, 620.0, 108.0, 0.020],
	],
	"pch": [
		[152.0, -2600.0, 640.0, 118.0, 0.0],
		[332.0, -3900.0, 820.0, 126.0, 0.0],
	],
	"city": [
		[35.0, 1900.0, 380.0, 94.0, -0.022],
		[215.0, -2500.0, 560.0, 108.0, 0.018],
		[125.0, 3300.0, 740.0, 118.0, 0.0],
	],
	"highway": [
		[18.0, 2200.0, 460.0, 102.0, -0.018],
		[198.0, -3000.0, 680.0, 114.0, 0.016],
	],
}

## Verified open-water boat tracks in map metres: [ax, az, bx, bz, loop_half_width_m, length_m, speed_mps, kind(0=yacht,1=ferry)]
## Every track stays cleanly inside open water, clear of piers, islands and bridge spans.
const BOAT_ROUTES := {
	"manhattan": [
		[-1380.0, 6420.0, -2180.0, 6820.0, 55.0, 34.0, 5.2, 1.0],   # East River mouth (visible from Brooklyn Bridge!)
		[-3580.0, 7050.0, -4320.0, 9050.0, 120.0, 44.0, 6.2, 1.0],  # Upper Bay Staten Island Ferry lane
		[1620.0, 4050.0, 2080.0, 1600.0, 60.0, 30.0, 5.0, 1.0],     # East River mid-channel
		[-3180.0, 5400.0, -2800.0, 2400.0, 95.0, 38.0, 5.6, 1.0],   # Lower Hudson River
		[-2420.0, 750.0, -1840.0, -2250.0, 95.0, 26.0, 4.8, 0.0],   # Midtown Hudson River
	],
	"sf": [
		[-700.0, -4900.0, 2300.0, -5350.0, 140.0, 40.0, 5.8, 1.0],  # North Bay (visible from Hyde / Lombard / Aquatic Park!)
		[1450.0, -4680.0, 4100.0, -4420.0, 140.0, 36.0, 5.4, 1.0],  # Central SF Bay toward Treasure Island
		[4550.0, -3350.0, 5350.0, -1450.0, 120.0, 42.0, 6.0, 1.0],  # Embarcadero / Ferry Building channel
		[-2700.0, -4680.0, -600.0, -4560.0, 110.0, 28.0, 4.8, 0.0], # Golden Gate inner bay
		[4850.0, -250.0, 5750.0, 2100.0, 150.0, 34.0, 5.2, 0.0],    # South Bay
	],
	"tokyo": [
		[2180.0, 1620.0, 2680.0, 2120.0, 55.0, 32.0, 4.6, 1.0],     # Hinode / Rainbow Bridge north basin
		[1940.0, 2920.0, 1880.0, 4180.0, 75.0, 44.0, 5.6, 1.0],     # Main Tokyo Bay shipping channel south of Rainbow Bridge
		[2420.0, 4880.0, 2900.0, 5020.0, 60.0, 30.0, 4.8, 0.0],     # Odaiba outer bay cruiser
		[2200.0, 5450.0, 4200.0, 5650.0, 110.0, 46.0, 5.4, 1.0],    # Outer Tokyo Bay vessel
		[5380.0, 1700.0, 5650.0, 3900.0, 100.0, 38.0, 5.2, 0.0],    # Eastern Tokyo Bay channel
	],
	"miami": [
		[2760.0, 1150.0, 2880.0, -1050.0, 110.0, 32.0, 5.0, 0.0],   # Atlantic off South Beach (visible from Ocean Drive!)
		[3320.0, -1500.0, 3240.0, 1350.0, 140.0, 46.0, 5.8, 1.0],   # Outer Atlantic liner / mega-yacht
		[-2180.0, -860.0, -1660.0, -920.0, 45.0, 26.0, 4.4, 0.0],   # Central Biscayne Bay open pocket
		[-2600.0, -1950.0, -700.0, -2180.0, 110.0, 34.0, 5.0, 1.0], # North Biscayne Bay
		[-2500.0, 1680.0, -650.0, 1920.0, 110.0, 30.0, 4.8, 0.0],   # South Biscayne Bay
	],
	"dubai": [
		[-1550.0, -3350.0, 650.0, -5900.0, 150.0, 38.0, 5.2, 0.0],  # Persian Gulf off Jumeirah North
		[-4600.0, -400.0, -2500.0, -2650.0, 150.0, 34.0, 5.0, 0.0], # Persian Gulf off Kite Beach / Umm Suqeim
		[-10600.0, 4600.0, -8400.0, 2300.0, 160.0, 42.0, 5.6, 1.0], # Outer Gulf off Dubai Marina
		[1600.0, -7200.0, 3800.0, -9400.0, 160.0, 44.0, 5.8, 1.0],  # Gulf off Port Rashid
	],
	"london": [
		[-520.0, 1260.0, -430.0, 740.0, 22.0, 24.0, 4.0, 1.0],      # Thames south of Westminster
		[-120.0, -210.0, 620.0, -350.0, 22.0, 26.0, 4.2, 1.0],      # Thames Waterloo to Blackfriars
		[1180.0, -430.0, 1980.0, -220.0, 24.0, 24.0, 4.0, 1.0],     # Thames Bankside / Pool approach
		[2980.0, 115.0, 3960.0, 365.0, 28.0, 28.0, 4.5, 1.0],       # Pool of London / Wapping
	],
	"hong_kong": [
		[-1800.0, -450.0, 1800.0, -520.0, 110.0, 36.0, 5.4, 1.0],   # Victoria Harbour central channel
		[-1100.0, -720.0, 900.0, -260.0, 85.0, 30.0, 4.8, 1.0],     # Star Ferry cross-harbour
		[2200.0, -680.0, 4200.0, -240.0, 120.0, 42.0, 5.8, 1.0],    # Eastern Harbour
		[-3800.0, -200.0, -2200.0, -750.0, 120.0, 38.0, 5.2, 0.0],  # Western Harbour
	],
	"riviera": [
		[-1800.0, 1400.0, 1600.0, 1600.0, 140.0, 32.0, 4.8, 0.0],   # Mediterranean coast near
		[-2600.0, 2400.0, 2400.0, 2200.0, 160.0, 42.0, 5.4, 1.0],   # Mediterranean outer
		[2200.0, 1300.0, 4600.0, 1750.0, 140.0, 28.0, 4.4, 0.0],    # Eastern bay yacht
	],
	"paris": [
		[-1400.0, -120.0, -200.0, -80.0, 18.0, 26.0, 3.6, 1.0],     # Seine Bateaux Mouches west
		[350.0, 80.0, 1450.0, 420.0, 18.0, 26.0, 3.6, 1.0],         # Seine east
		[-2800.0, 340.0, -1700.0, -40.0, 18.0, 24.0, 3.5, 1.0],     # Seine Eiffel stretch
	],
}

## RouteWorld coastal boat configs: [sea_dir_xz, dist_min_m, dist_max_m, count]
const ROUTE_BOATS := {
	"pch": [Vector2(-0.86, 0.48), 750.0, 2100.0, 4],
	"keys": [Vector2(0.55, 0.83), 900.0, 2200.0, 5],
}

const TUNNEL_PROBE_INTERVAL := 0.12
const TUNNEL_RAY_HEIGHT := 14.0
const PLANE_LEG_HALF := 5600.0

## Smooth 0..1 enclosure factor (0 = open sky, 1 = enclosed tunnel/underpass). Read by car_audio.gd.
var tunnel_factor := 0.0

var _main: Node
var _citizens: Node3D
var _planes_mm: MultiMeshInstance3D
var _planes: Array[Dictionary] = []

var _boats_root: Node3D
var _boats_mm: MultiMeshInstance3D
var _wakes_mm: MultiMeshInstance3D
var _boats: Array[Dictionary] = []
var _route_mode := false

var _probe_timer := 0.0
var _tunnel_target := 0.0
var _tunnel_memory := 0.0
var _exit_bloom := 0.0
var _base := {}
var _mine := {}

func _ready() -> void:
	_main = get_parent()
	process_priority = 800  # After atmosphere (0), before journey (900).
	CityMaterials.ensure_globals()
	_build_plane_node()
	_build_boat_nodes()
	_citizens = CITIZENS_SCRIPT.new()
	add_child(_citizens)
	Game.mode_changed.connect(_on_mode_changed)
	Game.origin_shifted.connect(_on_origin_shifted)
	Game.car_reset.connect(_on_car_reset)
	if Game.mode != "":
		_on_mode_changed(Game.mode)

func _exit_tree() -> void:
	_restore_atmosphere()

# ------------------------------------------------------------------ lifecycle

func _on_mode_changed(mode: String) -> void:
	_restore_atmosphere()
	tunnel_factor = 0.0
	_tunnel_target = 0.0
	_tunnel_memory = 0.0
	_exit_bloom = 0.0
	_probe_timer = 0.0
	_setup_planes(mode)
	_setup_boats(mode)

func _on_origin_shifted(offset: Vector3) -> void:
	for p: Dictionary in _planes:
		p.anchor += offset
	if not _planes.is_empty():
		_update_plane_transforms()
	if _route_mode:
		for b: Dictionary in _boats:
			b.origin += offset
	if not _boats.is_empty():
		_update_boat_transforms()

func _on_car_reset() -> void:
	_probe_timer = 0.0
	_exit_bloom = 0.0

# ------------------------------------------------------------------ ticks

func _physics_process(dt: float) -> void:
	if Game.car == null or Game.world == null:
		return
	_probe_timer -= dt
	if _probe_timer <= 0.0:
		_probe_timer = TUNNEL_PROBE_INTERVAL
		_tunnel_target = _sample_tunnel()
	var rate := 5.5 if _tunnel_target > tunnel_factor else 3.2
	tunnel_factor = lerpf(tunnel_factor, _tunnel_target, 1.0 - exp(-dt * rate))
	if absf(tunnel_factor - _tunnel_target) < 0.002:
		tunnel_factor = _tunnel_target

func _process(dt: float) -> void:
	var in_passage := Game.world != null and Game.world.own_space
	if _planes_mm:
		_planes_mm.visible = not in_passage and not _planes.is_empty()
		if _planes_mm.visible:
			_step_planes(dt)
	if _boats_root:
		_boats_root.visible = not in_passage and not _boats.is_empty()
		if _boats_root.visible:
			_step_boats(dt)
	_update_tunnel_atmosphere(dt, in_passage)

# ------------------------------------------------------------------ tunnel detection & atmosphere

func _sample_tunnel() -> float:
	var w := Game.world
	if w == null or Game.car == null:
		return 0.0
	if w.own_space:
		if w.has_method("in_tube") and "at" in w:
			return 1.0 if bool(w.call("in_tube", w.get("at"))) else 0.0
		return 0.0
	var space := Game.car.get_world_3d().direct_space_state
	if space == null:
		return 0.0
	var from := Game.car.global_position + Vector3(0.0, 1.6, 0.0)
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, TUNNEL_RAY_HEIGHT, 0.0), 1)
	var hit := space.intersect_ray(query)
	return 0.0 if hit.is_empty() else 1.0

func _update_tunnel_atmosphere(dt: float, in_passage: bool) -> void:
	# Track deep tunnel time so exiting into daylight triggers a gentle eye-adaptation bloom.
	if tunnel_factor > 0.60:
		_tunnel_memory = move_toward(_tunnel_memory, 1.0, dt * 0.55)
	else:
		if _tunnel_memory > 0.25 and _tunnel_target < 0.1:
			_exit_bloom = maxf(_exit_bloom, _tunnel_memory)
			_tunnel_memory = 0.0
		else:
			_tunnel_memory = move_toward(_tunnel_memory, 0.0, dt * 0.9)
	_exit_bloom *= exp(-dt * 1.65)
	if _exit_bloom < 0.004:
		_exit_bloom = 0.0

	var day_k := clampf((0.70 - Game.night_amount()) / 0.55, 0.0, 1.0)
	if in_passage or day_k <= 0.01 or (tunnel_factor < 0.005 and _exit_bloom < 0.005):
		_restore_atmosphere()
		return

	var env := _get_env()
	if env == null:
		return
	var amb_mul := lerpf(1.0, 0.44, tunnel_factor * day_k)
	var exp_mul := 1.0 - 0.05 * tunnel_factor * day_k + 0.16 * _exit_bloom * day_k
	_put_env(env, &"ambient_light_energy", func(b: float) -> float: return b * amb_mul)
	_put_env(env, &"tonemap_exposure", func(b: float) -> float: return b * exp_mul)

func _get_env() -> Environment:
	if _main == null:
		return null
	var air := _main.get_node_or_null("atmosphere")
	if air == null or not "env" in air:
		return null
	return air.env as Environment

func _put_env(env: Environment, key: StringName, change: Callable) -> void:
	var now: Variant = env.get(key)
	if not _mine.has(key) or now != _mine[key]:
		_base[key] = now
	env.set(key, change.call(_base[key]))
	_mine[key] = env.get(key)

func _restore_atmosphere() -> void:
	if _mine.is_empty():
		return
	var env := _get_env()
	if env:
		for key: StringName in _mine:
			if env.get(key) == _mine[key]:
				env.set(key, _base[key])
	_mine.clear()
	_base.clear()

# ------------------------------------------------------------------ distant aircraft

func _build_plane_node() -> void:
	var mesh := _make_plane_mesh()
	var mat := ShaderMaterial.new()
	mat.shader = PLANE_SHADER
	mesh.surface_set_material(0, mat)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = 0

	_planes_mm = MultiMeshInstance3D.new()
	_planes_mm.name = "DistantPlanes"
	_planes_mm.multimesh = mm
	_planes_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_planes_mm.ignore_occlusion_culling = true
	_planes_mm.custom_aabb = AABB(Vector3(-12000.0, -500.0, -12000.0), Vector3(24000.0, 3000.0, 24000.0))
	_planes_mm.extra_cull_margin = 6000.0
	_planes_mm.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_planes_mm.visible = false
	add_child(_planes_mm)

func _setup_planes(mode: String) -> void:
	_planes.clear()
	var specs: Array = PLANE_CORRIDORS.get(mode, [])
	var mm := _planes_mm.multimesh
	mm.instance_count = specs.size()
	if specs.is_empty():
		_planes_mm.visible = false
		return

	var car_xz := _car_flat()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(mode) ^ 0x51a7e
	for i in specs.size():
		var sp: Array = specs[i]
		var hdg := deg_to_rad(float(sp[0]))
		var dir := Vector3(sin(hdg), 0.0, -cos(hdg)).normalized()
		var right := Vector3(-dir.z, 0.0, dir.x)
		var lateral := float(sp[1])
		var alt := float(sp[2])
		var speed := float(sp[3])
		var slope := float(sp[4])
		# Start staggered across the sky so at least 1-2 planes are naturally in view early on.
		var s := lerpf(-2400.0, 2400.0, float(i) / maxf(float(specs.size() - 1), 1.0)) + rng.randf_range(-600.0, 600.0)
		var anchor := car_xz + right * lateral
		var phase := rng.randf()
		var hz := rng.randf_range(0.42, 0.58) # Strictly < 1 Hz calm pulse
		var trail_k := clampf(inverse_lerp(320.0, 780.0, alt), 0.35, 1.0)
		var p := {
			"dir": dir,
			"right": right,
			"lateral": lateral,
			"alt": alt,
			"speed": speed,
			"slope": slope,
			"s": s,
			"anchor": anchor,
			"phase": phase,
			"hz": hz,
		}
		_planes.append(p)
		mm.set_instance_custom_data(i, Color(phase, hz, trail_k, 1.0))
	_update_plane_transforms()

func _step_planes(dt: float) -> void:
	var car_xz := _car_flat()
	for p: Dictionary in _planes:
		p.s += p.speed * dt
		var pos: Vector3 = p.anchor + p.dir * p.s
		if p.s > PLANE_LEG_HALF or Vector2(pos.x - car_xz.x, pos.z - car_xz.z).length() > 7400.0:
			p.s = -PLANE_LEG_HALF
			p.anchor = car_xz + p.right * p.lateral
	_update_plane_transforms()

func _update_plane_transforms() -> void:
	var mm := _planes_mm.multimesh
	for i in _planes.size():
		var p: Dictionary = _planes[i]
		var y := clampf(p.alt + p.s * p.slope, 240.0, 960.0)
		var pos: Vector3 = p.anchor + p.dir * p.s
		pos.y = y
		var fwd: Vector3 = (p.dir + Vector3.UP * p.slope).normalized()
		var basis := Basis.looking_at(fwd, Vector3.UP)
		mm.set_instance_transform(i, Transform3D(basis, pos))

static func _make_plane_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Part 0 (COLOR.r = 0.0): subtle swept-wing airliner silhouette (facing -Z).
	var c_sil := Color(0.0, 0.0, 0.0, 1.0)
	_tri(st, Vector3(0.0, 0.0, -22.0), Vector3(-2.6, 0.0, 18.0), Vector3(2.6, 0.0, 18.0), c_sil)
	_tri(st, Vector3(0.0, 0.0, -8.0), Vector3(-20.0, 0.4, 7.0), Vector3(0.0, 0.0, 5.0), c_sil)
	_tri(st, Vector3(0.0, 0.0, -8.0), Vector3(0.0, 0.0, 5.0), Vector3(20.0, 0.4, 7.0), c_sil)
	_tri(st, Vector3(0.0, 0.0, 13.0), Vector3(-7.0, 0.2, 19.0), Vector3(7.0, 0.2, 19.0), c_sil)
	_tri(st, Vector3(0.0, 0.0, 10.0), Vector3(0.0, 6.2, 18.5), Vector3(0.0, 0.0, 19.0), c_sil)

	# Part 1 (COLOR.r = 0.25): delicate crossed contrail ribbons trailing behind (+Z).
	var c_trail := Color(0.25, 0.0, 0.0, 1.0)
	var z0 := 24.0
	var z1 := 460.0
	var w0 := 3.2
	var w1 := 15.0
	# Horizontal ribbon
	_quad_uv(st, Vector3(-w0, 0.0, z0), Vector3(w0, 0.0, z0), Vector3(w1, 0.0, z1), Vector3(-w1, 0.0, z1),
		Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0), c_trail)
	# Vertical ribbon (visible from side angles)
	_quad_uv(st, Vector3(0.0, -w0, z0), Vector3(0.0, w0, z0), Vector3(0.0, w1, z1), Vector3(0.0, -w1, z1),
		Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0), c_trail)

	# Part 2 (COLOR.r = 0.50): warm white nose landing light (camera-facing billboard in shader).
	_light_point(st, Vector3(0.0, -1.2, -19.0), Color(0.50, 0.0, 0.0, 1.0))
	# Part 3 (COLOR.r = 0.75): port red (g=0) and starboard green (g=1) wingtip nav lights.
	_light_point(st, Vector3(-19.5, 0.4, 6.5), Color(0.75, 0.0, 0.0, 1.0))
	_light_point(st, Vector3(19.5, 0.4, 6.5), Color(0.75, 1.0, 0.0, 1.0))
	# Part 4 (COLOR.r = 1.00): calm anti-collision strobe / red belly beacon (< 1 Hz).
	_light_point(st, Vector3(0.0, -2.0, 3.0), Color(1.0, 0.0, 0.0, 1.0))

	return st.commit()

static func _light_point(st: SurfaceTool, anchor: Vector3, c: Color) -> void:
	_quad_uv(st, anchor, anchor, anchor, anchor,
		Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0), c)

# ------------------------------------------------------------------ drifting harbour ferries & night boats

func _build_boat_nodes() -> void:
	_boats_root = Node3D.new()
	_boats_root.name = "HarbourBoats"
	_boats_root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_boats_root.visible = false
	add_child(_boats_root)

	var boat_mesh := _make_boat_mesh()
	var boat_mat := ShaderMaterial.new()
	boat_mat.shader = BOAT_SHADER
	boat_mesh.surface_set_material(0, boat_mat)

	var bmm := MultiMesh.new()
	bmm.transform_format = MultiMesh.TRANSFORM_3D
	bmm.use_custom_data = true
	bmm.mesh = boat_mesh
	bmm.instance_count = 0

	_boats_mm = MultiMeshInstance3D.new()
	_boats_mm.name = "BoatHulls"
	_boats_mm.multimesh = bmm
	_boats_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_boats_mm.ignore_occlusion_culling = true
	_boats_mm.custom_aabb = AABB(Vector3(-16000.0, -20.0, -16000.0), Vector3(32000.0, 60.0, 32000.0))
	_boats_mm.extra_cull_margin = 6000.0
	_boats_mm.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_boats_root.add_child(_boats_mm)

	var wake_mesh := _make_wake_mesh()
	var wake_mat := ShaderMaterial.new()
	wake_mat.shader = WAKE_SHADER
	wake_mesh.surface_set_material(0, wake_mat)

	var wmm := MultiMesh.new()
	wmm.transform_format = MultiMesh.TRANSFORM_3D
	wmm.use_custom_data = true
	wmm.mesh = wake_mesh
	wmm.instance_count = 0

	_wakes_mm = MultiMeshInstance3D.new()
	_wakes_mm.name = "BoatWakes"
	_wakes_mm.multimesh = wmm
	_wakes_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wakes_mm.ignore_occlusion_culling = true
	_wakes_mm.custom_aabb = AABB(Vector3(-16000.0, -20.0, -16000.0), Vector3(32000.0, 60.0, 32000.0))
	_wakes_mm.extra_cull_margin = 6000.0
	_wakes_mm.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_boats_root.add_child(_wakes_mm)

func _setup_boats(mode: String) -> void:
	_boats.clear()
	_route_mode = false
	var bmm := _boats_mm.multimesh
	var wmm := _wakes_mm.multimesh

	var rng := RandomNumberGenerator.new()
	rng.seed = hash(mode) ^ 0xb0a75

	if BOAT_ROUTES.has(mode):
		_boats_root.position = Vector3.ZERO
		var routes: Array = BOAT_ROUTES[mode]
		bmm.instance_count = routes.size()
		wmm.instance_count = routes.size()
		for i in routes.size():
			var r: Array = routes[i]
			var a := Vector2(float(r[0]), float(r[1]))
			var b := Vector2(float(r[2]), float(r[3]))
			var span := a.distance_to(b)
			var half_w := float(r[4])
			var perim := 2.0 * span + TAU * half_w
			var speed := float(r[6])
			var length := float(r[5])
			var kind := float(r[7])
			var seed := rng.randf()
			_boats.append({
				"a": a,
				"b": b,
				"mid": (a + b) * 0.5,
				"axis": (b - a).normalized(),
				"half_len": span * 0.5,
				"half_w": half_w,
				"perim": maxf(perim, 100.0),
				"s": rng.randf() * maxf(perim, 100.0),
				"length": length,
				"speed": speed,
				"kind": kind,
			})
			var cd := Color(seed, kind, clampf(speed / 6.0, 0.45, 1.0), 0.0)
			bmm.set_instance_custom_data(i, cd)
			wmm.set_instance_custom_data(i, cd)
		_update_boat_transforms()
		return

	if ROUTE_BOATS.has(mode):
		_route_mode = true
		_boats_root.position = Vector3.ZERO
		var cfg: Array = ROUTE_BOATS[mode]
		var sea_dir: Vector2 = (cfg[0] as Vector2).normalized()
		var coast_dir := Vector2(-sea_dir.y, sea_dir.x)
		var d_min := float(cfg[1])
		var d_max := float(cfg[2])
		var count := int(cfg[3])
		bmm.instance_count = count
		wmm.instance_count = count
		var car_xz := _car_flat()
		for i in count:
			var dist := lerpf(d_min, d_max, float(i) / maxf(float(count - 1), 1.0)) + rng.randf_range(-120.0, 120.0)
			var dir_sign := 1.0 if i % 2 == 0 else -1.0
			var travel := Vector3(coast_dir.x, 0.0, coast_dir.y) * dir_sign
			var along := lerpf(-1600.0, 1600.0, float(i) / maxf(float(count - 1), 1.0)) + rng.randf_range(-250.0, 250.0)
			var origin := Vector3(car_xz.x + sea_dir.x * dist + coast_dir.x * along, 0.0, car_xz.z + sea_dir.y * dist + coast_dir.y * along)
			var length := rng.randf_range(24.0, 44.0)
			var speed := rng.randf_range(4.2, 6.2)
			var kind := 1.0 if length > 34.0 else 0.0
			var seed := rng.randf()
			_boats.append({
				"origin": origin,
				"dir": travel,
				"sea_dir": sea_dir,
				"coast_dir": coast_dir,
				"dist": dist,
				"length": length,
				"speed": speed,
				"kind": kind,
			})
			var cd := Color(seed, kind, clampf(speed / 6.0, 0.45, 1.0), 0.0)
			bmm.set_instance_custom_data(i, cd)
			wmm.set_instance_custom_data(i, cd)
		_update_boat_transforms()
		return

	bmm.instance_count = 0
	wmm.instance_count = 0
	_boats_root.visible = false

func _step_boats(dt: float) -> void:
	if _route_mode:
		var car_xz := _car_flat()
		for b: Dictionary in _boats:
			b.origin += b.dir * b.speed * dt
			var rel := Vector2(b.origin.x - car_xz.x, b.origin.z - car_xz.z)
			if rel.length() > 3600.0:
				var dir_v: Vector3 = b.dir
				var ahead: Vector3 = -dir_v * 2200.0
				var sea: Vector2 = b.sea_dir
				b.origin = Vector3(car_xz.x + sea.x * float(b.dist) + ahead.x, 0.0, car_xz.z + sea.y * float(b.dist) + ahead.z)
	else:
		for b: Dictionary in _boats:
			b.s = fposmod(b.s + b.speed * dt, b.perim)
	_update_boat_transforms()

func _update_boat_transforms() -> void:
	var bmm := _boats_mm.multimesh
	var wmm := _wakes_mm.multimesh
	for i in _boats.size():
		var b: Dictionary = _boats[i]
		var pos := Vector3.ZERO
		var fwd := Vector3(0.0, 0.0, -1.0)
		if _route_mode:
			pos = b.origin
			fwd = b.dir
		else:
			var pt := _stadium_point(b, b.s)
			var pt_next := _stadium_point(b, fposmod(b.s + 6.0, b.perim))
			pos = Vector3(pt.x - Game.origin_x, 0.0, pt.y - Game.origin_z)
			var d := pt_next - pt
			if d.length_squared() > 0.0001:
				d = d.normalized()
				fwd = Vector3(d.x, 0.0, d.y)
		b.scene_pos = pos
		var len_s := float(b.length)
		var basis := Basis.looking_at(fwd, Vector3.UP)
		var boat_xf := Transform3D(basis.scaled_local(Vector3(len_s, len_s, len_s)), pos)
		bmm.set_instance_transform(i, boat_xf)
		var wake_xf := Transform3D(basis.scaled_local(Vector3(len_s, 1.0, len_s)), Vector3(pos.x, 0.14, pos.z))
		wmm.set_instance_transform(i, wake_xf)

## Smooth closed stadium/racetrack loop around endpoints a..b with semi-circular turns of radius half_w.
static func _stadium_point(b: Dictionary, s: float) -> Vector2:
	var axis: Vector2 = b.axis
	var perp := Vector2(-axis.y, axis.x)
	var half_l: float = b.half_len
	var r: float = b.half_w
	var straight := half_l * 2.0
	var arc := PI * r
	var mid: Vector2 = b.mid
	if s < straight:
		return mid + axis * (-half_l + s) + perp * r
	s -= straight
	if s < arc:
		var ang := s / maxf(r, 1.0)
		return mid + axis * (half_l + sin(ang) * r) + perp * (cos(ang) * r)
	s -= arc
	if s < straight:
		return mid + axis * (half_l - s) - perp * r
	s -= straight
	var ang := s / maxf(r, 1.0)
	return mid + axis * (-half_l - sin(ang) * r) - perp * (cos(ang) * r)

## Stylized unit-length ferry / motor-yacht mesh (bow along -Z, waterline y = 0).
static func _make_boat_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var c_hull := Color(0.14, 0.17, 0.24, 1.0)
	var c_white := Color(0.86, 0.85, 0.82, 1.0)
	var c_deck := Color(0.46, 0.36, 0.25, 1.0)
	var c_win := Color(0.05, 0.06, 0.08, 0.0)
	var c_port := Color(0.95, 0.14, 0.08, 0.25)
	var c_stbd := Color(0.14, 0.95, 0.45, 0.50)
	var c_mast := Color(1.0, 0.92, 0.72, 0.75)

	var ring: Array[Vector2] = [
		Vector2(0.0, -0.50),
		Vector2(0.095, -0.30),
		Vector2(0.135, -0.02),
		Vector2(0.130, 0.48),
		Vector2(-0.130, 0.48),
		Vector2(-0.135, -0.02),
		Vector2(-0.095, -0.30),
	]
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i + 1) % ring.size()]
		var n := Vector3(-(b.y - a.y), 0.0, b.x - a.x).normalized()
		if n.dot(Vector3(a.x + b.x, 0.0, a.y + b.y)) < 0.0:
			n = -n
		# Lower hull
		_quad_n(st, Vector3(a.x * 0.82, -0.02, a.y * 0.92), Vector3(b.x * 0.82, -0.02, b.y * 0.92),
			Vector3(b.x * 0.96, 0.060, b.y * 0.98), Vector3(a.x * 0.96, 0.060, a.y * 0.98), n, c_hull)
		# Upper white hull band
		_quad_n(st, Vector3(a.x * 0.96, 0.060, a.y * 0.98), Vector3(b.x * 0.96, 0.060, b.y * 0.98),
			Vector3(b.x, 0.105, b.y), Vector3(a.x, 0.105, a.y), n, c_white)
		# Deck cap
		_tri_n(st, Vector3(a.x, 0.105, a.y), Vector3(b.x, 0.105, b.y), Vector3(0.0, 0.108, 0.02), Vector3.UP, c_deck)

	# Main cabin + glowing window band
	_box(st, Vector3(0.0, 0.145, 0.04), Vector3(0.22, 0.075, 0.56), c_white)
	_box(st, Vector3(0.0, 0.150, 0.04), Vector3(0.226, 0.032, 0.50), c_win)
	# Upper promenade / bridge deck + glowing bridge windows
	_box(st, Vector3(0.0, 0.205, 0.01), Vector3(0.175, 0.052, 0.36), c_white)
	_box(st, Vector3(0.0, 0.210, -0.01), Vector3(0.181, 0.024, 0.30), c_win)
	# Funnel & mast
	_box(st, Vector3(0.0, 0.265, 0.10), Vector3(0.055, 0.075, 0.075), c_hull)
	_box(st, Vector3(0.0, 0.290, -0.05), Vector3(0.016, 0.120, 0.018), c_white)

	# Tiny glowing navigation lights (port red, starboard green, masthead warm white, stern warm white).
	_box(st, Vector3(-0.105, 0.232, -0.08), Vector3(0.026, 0.022, 0.026), c_port)
	_box(st, Vector3(0.105, 0.232, -0.08), Vector3(0.026, 0.022, 0.026), c_stbd)
	_box(st, Vector3(0.0, 0.355, -0.05), Vector3(0.026, 0.026, 0.026), c_mast)
	_box(st, Vector3(0.0, 0.195, 0.33), Vector3(0.024, 0.022, 0.024), c_mast)

	st.index()
	return st.commit()

static func _make_wake_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := 0.72
	_quad_uv(st, Vector3(-hw, 0.0, -0.55), Vector3(hw, 0.0, -0.55), Vector3(hw, 0.0, 3.25), Vector3(-hw, 0.0, 3.25),
		Vector2(-1.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(-1.0, 1.0), Color.WHITE)
	return st.commit()

# ------------------------------------------------------------------ geometry helpers

func _car_flat() -> Vector3:
	if Game.car == null:
		return Vector3.ZERO
	var p := Game.car.global_position
	return Vector3(p.x, 0.0, p.z)

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	st.set_color(col)
	st.set_uv(Vector2.ZERO)
	st.add_vertex(a)
	st.set_color(col)
	st.set_uv(Vector2.ZERO)
	st.add_vertex(b)
	st.set_color(col)
	st.set_uv(Vector2.ZERO)
	st.add_vertex(c)

static func _tri_n(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, col: Color) -> void:
	var flip := (b - a).cross(c - a).dot(n) > 0.0
	var verts := [a, c, b] if flip else [a, b, c]
	for v: Vector3 in verts:
		st.set_normal(n)
		st.set_color(col)
		st.add_vertex(v)

static func _quad_uv(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2, col: Color) -> void:
	var verts := [a, b, c, a, c, d]
	var uvs := [ua, ub, uc, ua, uc, ud]
	for i in 6:
		st.set_color(col)
		st.set_uv(uvs[i])
		st.add_vertex(verts[i])

static func _quad_n(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color) -> void:
	var flip := (b - a).cross(c - a).dot(n) > 0.0
	var pts := [a, b, c, d]
	for idx: int in ([0, 2, 1, 0, 3, 2] if flip else [0, 1, 2, 0, 2, 3]):
		st.set_normal(n)
		st.set_color(col)
		st.add_vertex(pts[idx])

static func _box(st: SurfaceTool, at: Vector3, size: Vector3, col: Color) -> void:
	var h := size * 0.5
	for ax in 3:
		for s: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[ax] = s
			var u := Vector3.ZERO
			u[(ax + 1) % 3] = h[(ax + 1) % 3]
			var v := Vector3.ZERO
			v[(ax + 2) % 3] = h[(ax + 2) % 3]
			var o := at + n * h[ax]
			_quad_n(st, o - u - v, o + u - v, o + u + v, o - u + v, n, col)
