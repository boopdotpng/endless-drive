class_name CarVisual extends Node3D
## Body, wheels and lamps for the car it is a child of. Meshes are built once per car on a worker thread.
const Body := preload("res://src/car/visual/body_builder.gd")
const Shapes := preload("res://src/car/visual/shapes.gd")
const Wheels := preload("res://src/car/visual/wheel_builder.gd")
const Kit := preload("res://src/car/visual/mesh_kit.gd")
const WHEEL_STYLES: Array[String] = Wheels.STYLES
## name, paint, underglow, wheel style (-1 keeps the car's own).
const PRESETS: Array[Dictionary] = [
	{"name": "Midnight Plum", "paint": Color("1a1030"), "underglow": Color("ff2bd6"), "wheels": 5},
	{"name": "Oxide Red", "paint": Color("8c1414"), "underglow": Color("ff5a2b"), "wheels": 0},
	{"name": "Sodium", "paint": Color("f08a12"), "underglow": Color("ffb347"), "wheels": 1},
	{"name": "Petrol", "paint": Color("0b3b46"), "underglow": Color("19f0e0"), "wheels": 4},
	{"name": "Paper", "paint": Color("ecebe4"), "underglow": Color("7fd8ff"), "wheels": 3},
	{"name": "Gunmetal", "paint": Color("3a3f47"), "underglow": Color("7a5cff"), "wheels": 2},
	{"name": "Seafoam", "paint": Color("7fbfa6"), "underglow": Color("5affc0"), "wheels": 6},
	{"name": "Ink", "paint": Color("060608"), "underglow": Color("2b6bff"), "wheels": 1},
]

signal rebuilt

## Set any of these at any time. Changing car resets paint to that car's own colour.
var paint := Color.WHITE:
	set(v):
		paint = v
		_mat[0].set_shader_parameter("paint", v)
var underglow := Color("ff2bd6"):
	set(v):
		underglow = v
		if not underglow_music:
			_glow_col = v
			for l in _glow:
				l.light_color = v
var underglow_strength := 0.35     ## 0 is off.
var underglow_music := false       ## Smoothly syncs underglow color & pulse to live music.
var signal_dir := 0                ## Turn signal indicator: -1 left, 0 off, +1 right.
var wheel_style := -1:             ## -1 is the car's own wheel.
	set(v):
		wheel_style = clampi(v, -1, WHEEL_STYLES.size() - 1)
		if is_node_ready():
			_request()
var headlights := -1               ## -1 automatic, 0 off, 1 on.
var highbeam := false              ## True while flashing or holding high-beams.
var highbeam_flash := 0.0          ## 0..1 smoothed high-beam beam & bloom intensity.
var replay_highbeam := -1.0        ## >= 0 overrides highbeam during cinematic replay.
var neon_reflection := -1.0        ## -1 chooses by mode.
var is_convertible := false        ## True for open-top cars that have a folding soft-top.
var roof_up := false               ## Convertible soft-top target state (false = stowed, true = latched).

var car: Car
## Lights under and behind the car skip this visual layer, so they only paint the road.
const CAR_LAYER := 1 << 19
const NEON_CITIES: Array[String] = ["city", "manhattan", "charlotte", "lot", "tokyo", "vegas", "dubai", "miami", "sf", "london"]
const NEON_HIGHWAYS: Array[String] = ["highway", "valley"]
const STEER_WHEEL_RATIO := 3.2
const WIPER_PARK := 0.07
const WIPER_MAX := 1.66
const ROOF_DUR := 1.4              ## Seconds for full convertible soft-top cycle.
static var _cache := {}            ## key -> dictionary of body parts, or a wheel ArrayMesh
static var _mutex := Mutex.new()
var _want := ""
var _shown := ""
var _table: Dictionary = {}
var _hinge := Vector2.ZERO
var _wheel_basis := Basis.IDENTITY
var eye := Vector3(-0.35, 1.0, 0.3)   ## Driver's eye, car space.
var _mat: Array[ShaderMaterial] = []
var _body := MeshInstance3D.new()
var _mirrors := MeshInstance3D.new()
var _mirror_mat := ShaderMaterial.new()
var _mirror_vp: SubViewport
var _mirror_cam: Camera3D
var _mirror_tick := 0
var _mirror_was_live := false
var _roof_node := MeshInstance3D.new()
var _side_glass_node := MeshInstance3D.new()
var _steering_wheel := MeshInstance3D.new()
var _roof_pivot := Vector3.ZERO
var _side_glass_pivot := Vector3.ZERO
var _roof_k := 0.0                 ## 0 = stowed in rear deck, 1 = latched onto windscreen header.
var _wipers: Array[MeshInstance3D] = []
var _wiper_bases: Array[Basis] = []
var _wheels: Array[MeshInstance3D] = []
var _calipers := MultiMeshInstance3D.new()
var _shade := MeshInstance3D.new()
var _shade_mat := ShaderMaterial.new()
var _spots: Array[SpotLight3D] = []
var _glow: Array[OmniLight3D] = []
var _rim_lights: Array[OmniLight3D] = []
var _tail_light := OmniLight3D.new()
var _on := 0.0
var _pop := 0.0
var _brake := 0.0
var _travel := 0.0
var _steer_vis := 0.0
var _dash_rev := 0.0
var _flash_hold := 0.0
var _wiper_mode := 0               ## 0 parked, 1 sweeping up, -1 sweeping down.
var _wiper_t := 0.0                ## 0..1 progress within current half-stroke.
var _wiper_u := 0.0                ## 0..1 eased angular position.
var _wiper_park_t := 4.0           ## Seconds parked since last wipe finished.
var _wiper_pause_last := 0.5       ## Duration of the pause before current up-stroke.
var _wiper_dur := 0.52             ## Half-stroke duration (seconds).
var _rain_time := 0.0
var _cockpit_rain := 0.0
var _glow_col := Color("ff2bd6")
var _music_node: Node
var _signal_turned := false
var _signal_straight_t := 0.0
var _key_sig_l_was := false
var _key_sig_r_was := false

const MIRROR_SHADER_CODE := """
shader_type spatial;
render_mode unshaded, cull_back;
global uniform float night;
uniform sampler2D mirror_tex : source_color, filter_linear, repeat_disable;
uniform float mirror_live = 0.0;
void fragment() {
	vec2 suv = vec2(1.0 - UV.x, UV.y);
	vec3 refl = texture(mirror_tex, suv).rgb;
	vec3 dim_tint = mix(vec3(0.95, 0.97, 1.0), vec3(0.84, 0.90, 0.98), night);
	refl = refl * dim_tint * mix(1.0, 1.20, night);
	refl = refl / (1.0 + refl * mix(0.06, 0.20, night));
	float fres = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 2.4);
	vec3 glaze = mix(vec3(0.18, 0.20, 0.24), vec3(0.34, 0.24, 0.16), night) * fres * 0.26;
	vec3 live_col = refl + glaze;
	vec3 idle_col = vec3(0.08, 0.09, 0.12) + glaze * 0.6;
	ALBEDO = mix(idle_col, live_col, mirror_live);
}
"""

func _init() -> void:
	for n: String in ["paint", "trim", "glass", "lights"]:
		var m := ShaderMaterial.new()
		m.shader = load("res://src/car/visual/%s.gdshader" % n)
		_mat.append(m)
	var ms := Shader.new()
	ms.code = MIRROR_SHADER_CODE
	_mirror_mat.shader = ms

func _ready() -> void:
	car = get_parent() as Car
	_body.layers = CAR_LAYER
	add_child(_body)
	_mirrors.layers = CAR_LAYER
	_mirrors.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mirrors.material_override = _mirror_mat
	add_child(_mirrors)
	_mirror_vp = SubViewport.new()
	_mirror_vp.size = Vector2i(320, 128)
	_mirror_vp.msaa_3d = Viewport.MSAA_DISABLED
	_mirror_vp.use_taa = false
	_mirror_vp.scaling_3d_scale = 1.0
	_mirror_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	_mirror_vp.positional_shadow_atlas_size = 0
	_mirror_vp.own_world_3d = false
	_mirror_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if get_viewport() != null:
		_mirror_vp.world_3d = get_viewport().world_3d
	add_child(_mirror_vp)
	_mirror_cam = Camera3D.new()
	_mirror_cam.fov = 82.0
	_mirror_cam.near = 0.25
	_mirror_cam.far = 420.0
	_mirror_cam.cull_mask = ~CAR_LAYER & 0xFFFFFFFF
	_mirror_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_mirror_cam.current = true
	_mirror_vp.add_child(_mirror_cam)
	_mirror_mat.set_shader_parameter("mirror_tex", _mirror_vp.get_texture())
	_mirror_mat.set_shader_parameter("mirror_live", 0.0)
	_roof_node.layers = CAR_LAYER
	_roof_node.visible = false
	add_child(_roof_node)
	_side_glass_node.layers = CAR_LAYER
	_side_glass_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_side_glass_node.visible = false
	add_child(_side_glass_node)
	for a in OS.get_cmdline_user_args():
		if a == "--roof" or a == "--roof=1":
			roof_up = true
			_roof_k = 1.0
		elif a == "--signal=left" or a == "--signal=-1":
			signal_dir = -1
		elif a == "--signal=right" or a == "--signal=1":
			signal_dir = 1
		elif a == "--underglow=music":
			underglow_music = true
			underglow_strength = 0.40
	_steering_wheel.layers = CAR_LAYER
	add_child(_steering_wheel)
	for i in 2:
		var wm := MeshInstance3D.new()
		wm.layers = CAR_LAYER
		wm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(wm)
		_wipers.append(wm)
		_wiper_bases.append(Basis.IDENTITY)
	for i in 4:
		var mi := MeshInstance3D.new()
		mi.layers = CAR_LAYER
		add_child(mi)
		_wheels.append(mi)
	_calipers.multimesh = MultiMesh.new()
	_calipers.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_calipers.multimesh.instance_count = 4
	_calipers.layers = CAR_LAYER
	_calipers.material_override = _mat[1]
	add_child(_calipers)
	_shade_mat.shader = load("res://src/car/visual/contact.gdshader")
	_shade.mesh = PlaneMesh.new()
	_shade.material_override = _shade_mat
	_shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shade)
	for i in 2:
		var s := SpotLight3D.new()
		s.spot_range = 75.0
		s.spot_angle = 30.0
		s.spot_attenuation = 0.8
		s.spot_angle_attenuation = 1.4
		s.shadow_enabled = i == 1
		s.shadow_bias = 0.05
		s.visible = false
		add_child(s)
		_spots.append(s)
	for i in 2:
		var o := OmniLight3D.new()
		o.position = Vector3(0, -0.03, -0.75 if i == 0 else 0.85)
		o.omni_range = 2.1
		o.omni_attenuation = 1.2
		o.light_specular = 0.0
		o.light_color = underglow
		o.light_cull_mask = ~CAR_LAYER & 0xFFFFFFFF
		o.visible = false
		add_child(o)
		_glow.append(o)
	_tail_light.light_color = Color(1.0, 0.04, 0.05)
	_tail_light.omni_range = 5.0
	_tail_light.light_specular = 0.0
	_tail_light.light_cull_mask = ~CAR_LAYER & 0xFFFFFFFF
	add_child(_tail_light)
	# Subtle car-only night rim & street fill lights so body lines gleam instead of reading black.
	for cfg: Array in [[Vector3(-1.9, 2.9, 2.3), 8.5, 0.55, 1.15], [Vector3(2.3, 2.1, -1.6), 8.5, 0.60, 0.90]]:
		var rl := OmniLight3D.new()
		rl.position = cfg[0]
		rl.omni_range = cfg[1]
		rl.omni_attenuation = cfg[2]
		rl.light_specular = cfg[3]
		rl.light_cull_mask = CAR_LAYER
		rl.shadow_enabled = false
		rl.visible = false
		add_child(rl)
		_rim_lights.append(rl)
	car.spec_changed.connect(_on_spec)
	_on_spec()
	_prebuild()

func apply_preset(i: int) -> void:
	var p := PRESETS[posmod(i, PRESETS.size())]
	paint = p.paint
	underglow = p.underglow
	wheel_style = p.wheels

func _on_spec() -> void:
	paint = car.spec.paint
	_request()

static func _wheel_key(s: CarSpec, style: int) -> String:
	return "%s/%d" % [s.id, style]

## Builds whatever is missing for a car. Runs on any thread.
static func ensure(s: CarSpec, style := -1) -> void:
	_mutex.lock()
	var has_body := _cache.has(s.id)
	var has_wheel := _cache.has(_wheel_key(s, style))
	_mutex.unlock()
	var down := Transform3D(Basis.IDENTITY, Vector3(0, -Body.RIDE, 0))
	if not has_body:
		var b := Body.new()
		var k := b.build(s)
		var roof_mesh: ArrayMesh = null
		var side_glass_mesh: ArrayMesh = null
		var roof_tris := 0
		if b.is_convertible:
			var roof_xf := Transform3D(Basis.IDENTITY, -b.roof_pivot - Vector3(0, Body.RIDE, 0))
			roof_mesh = b.roof_kit.commit(roof_xf, [null, null, null, null])
			var sg_xf := Transform3D(Basis.IDENTITY, -b.side_glass_pivot - Vector3(0, Body.RIDE, 0))
			side_glass_mesh = b.side_glass_kit.commit(sg_xf, [null, null, null, null])
			roof_tris = b.roof_kit.tri_count() + b.side_glass_kit.tri_count()
		var made := {
			"mesh": k.commit(down, [null, null, null, null]),
			"mirror_mesh": b.mirror_mesh,
			"mirrors": b.mirrors,
			"is_convertible": b.is_convertible,
			"roof_mesh": roof_mesh,
			"roof_pivot": b.roof_pivot,
			"side_glass_mesh": side_glass_mesh,
			"side_glass_pivot": b.side_glass_pivot,
			"wheel_mesh": b.wheel_kit.commit(Transform3D.IDENTITY, [null, null, null, null]),
			"wheel_pos": b.wheel_pos,
			"wheel_basis": b.wheel_basis,
			"wiper_mesh": b.wiper_kit.commit(Transform3D.IDENTITY, [null, null, null, null]),
			"wipers": b.wipers,
			"wiper_len": b.wiper_len,
			"ws_origin": b.ws_origin,
			"ws_up": b.ws_up,
			"ws_size": b.ws_size,
			"heads": b.headlights, "hinge": b.hinge, "eye": b.eye, "table": b.t,
			"tris": k.tri_count() + b.wheel_kit.tri_count() + b.wiper_kit.tri_count() * 2 + roof_tris, "tail": b.tail,
			"caliper": Wheels.caliper(s.radius, Color(0.55, 0.03, 0.02) if not s.shape in ["box80", "ae86", "miata"] else Color(0.12, 0.12, 0.12)).commit(Transform3D.IDENTITY, [null, null, null, null]),
		}
		_mutex.lock()
		_cache[s.id] = made
		_mutex.unlock()
	if not has_wheel:
		var t := Shapes.table(s.shape)
		var k := Wheels.build(t.wheel if style < 0 else style, s.radius, t.tire, t.rim)
		var mesh := k.commit(Transform3D.IDENTITY, [null, null, null, null])
		_mutex.lock()
		_cache[_wheel_key(s, style)] = mesh
		_mutex.unlock()

func _request() -> void:
	_want = _wheel_key(car.spec, wheel_style)
	var s := car.spec
	var st := wheel_style
	_mutex.lock()
	var ready_now := _cache.has(s.id) and _cache.has(_want)
	_mutex.unlock()
	if ready_now:
		_swap()
	else:
		WorkerThreadPool.add_task(ensure.bind(s, st), true, "car body")

func _prebuild() -> void:
	# The rest of the garage follows at low priority so switching is instant.
	await get_tree().create_timer(4.0).timeout
	WorkerThreadPool.add_task(func() -> void:
		for s in CarSpec.all():
			ensure(s), false, "garage")

func _swap() -> void:
	_mutex.lock()
	var made: Dictionary = _cache.get(car.spec.id, {})
	var wheel: ArrayMesh = _cache.get(_want)
	_mutex.unlock()
	if made.is_empty() or wheel == null:
		return
	_shown = _want
	_table = made.table
	_body.mesh = made.mesh
	_mirrors.mesh = made.get("mirror_mesh", null)
	_mirrors.material_override = _mirror_mat
	for i in 4:
		_body.set_surface_override_material(i, _mat[i])
		_wheels[i].mesh = wheel
		_wheels[i].set_surface_override_material(0, _mat[1])
	is_convertible = made.is_convertible
	_roof_pivot = made.roof_pivot
	_side_glass_pivot = made.side_glass_pivot
	if is_convertible and made.roof_mesh != null:
		_roof_node.mesh = made.roof_mesh
		if made.roof_mesh.get_surface_count() > 0:
			_roof_node.set_surface_override_material(0, _mat[1])
		if made.roof_mesh.get_surface_count() > 1:
			_roof_node.set_surface_override_material(1, _mat[2])
		_side_glass_node.mesh = made.side_glass_mesh
		if made.side_glass_mesh != null and made.side_glass_mesh.get_surface_count() > 0:
			_side_glass_node.set_surface_override_material(0, _mat[2])
		_roof_k = 1.0 if roof_up else 0.0
	else:
		_roof_node.mesh = null
		_side_glass_node.mesh = null
		_roof_k = 0.0
	_apply_roof_pose()
	_steering_wheel.mesh = made.wheel_mesh
	_steering_wheel.set_surface_override_material(0, _mat[1])
	_steering_wheel.position = made.wheel_pos
	_wheel_basis = made.wheel_basis
	_steering_wheel.basis = _wheel_basis * Basis(Vector3.BACK, -_steer_vis)
	var w_info: Array = made.wipers
	var w_ang := lerpf(WIPER_PARK, WIPER_MAX, _wiper_u)
	for i in 2:
		_wipers[i].mesh = made.wiper_mesh
		_wipers[i].set_surface_override_material(0, _mat[1])
		_wipers[i].position = w_info[i].pos
		_wiper_bases[i] = w_info[i].basis
		_wipers[i].basis = _wiper_bases[i] * Basis(Vector3.BACK, w_ang)
	_hinge = made.hinge
	eye = made.eye
	for m in [_mat[0], _mat[1], _mat[3]]:
		m.set_shader_parameter("hinge", _hinge - Vector2(Body.RIDE, 0))
	_mat[0].set_shader_parameter("tone_y", _table.tone_y - Body.RIDE)
	_mat[0].set_shader_parameter("tone", _table.tone)
	_mat[0].set_shader_parameter("gloss", _table.gloss)
	_mat[0].set_shader_parameter("metallic", _table.metallic)
	_mat[2].set_shader_parameter("opacity", _table.glass)
	_mat[2].set_shader_parameter("ws_origin", made.ws_origin)
	_mat[2].set_shader_parameter("ws_up", made.ws_up)
	_mat[2].set_shader_parameter("ws_size", made.ws_size)
	_mat[2].set_shader_parameter("wiper_pivots", Vector2(w_info[0].px, w_info[1].px))
	_mat[2].set_shader_parameter("wiper_len", made.wiper_len)
	_mat[3].set_shader_parameter("head_color", _table.head)
	_mat[3].set_shader_parameter("accent", _table.accent)
	_calipers.multimesh.mesh = made.caliper
	_calipers.multimesh.custom_aabb = AABB(Vector3(-1.2, -1, -2), Vector3(2.4, 2, 4))
	var sp := car.spec
	var size := Vector2(sp.width + 0.6, sp.length + 0.6)
	(_shade.mesh as PlaneMesh).size = size
	_shade_mat.set_shader_parameter("size", size)
	_shade_mat.set_shader_parameter("body", Vector2(sp.width, sp.length) * 0.5)
	_shade_mat.set_shader_parameter("axle", Vector2(sp.track, sp.wheelbase) * 0.5)
	var h: Vector3 = made.heads
	for i in 2:
		_spots[i].position = Vector3(h.x * (-1.0 if i == 0 else 1.0), h.y - Body.RIDE, h.z - 0.35)
		_spots[i].rotation = Vector3(-0.045, 0.025 * (1.0 if i == 0 else -1.0), 0)
		_spots[i].light_color = _table.head
	_tail_light.position = Vector3(0, 0.55, made.tail + 0.45)
	_place_wheels()
	rebuilt.emit()

func stats() -> Dictionary:
	var made: Dictionary = _cache.get(car.spec.id, {})
	return {"body_tris": made.get("tris", 0), "wheel_tris": _wheels[0].mesh.surface_get_array_index_len(0) / 3 if _wheels[0].mesh else 0}

func _place_wheels() -> void:
	for i in 4:
		var left := i % 2 == 0
		var p := car.wheels[i] - Vector3.UP * maxf(car.wheel_length[i], 0.15)
		var steer := Basis(Vector3.UP, -car.steer_angle if i < 2 else 0.0)
		var turn := steer * Basis(Vector3.UP, PI if left else 0.0)
		_wheels[i].position = p
		_wheels[i].basis = turn * Basis(Vector3.RIGHT, fposmod(car.wheel_spin[i], TAU) * (1.0 if left else -1.0))
		# Behind the axle in front, ahead of it at the back.
		_calipers.multimesh.set_instance_transform(i, Transform3D(steer * Basis(Vector3.UP, PI if i >= 2 else 0.0), p))
	var l := car.wheel_length
	var y := car.wheels[0].y - car.wheel_radius + 0.014
	var up := Vector3((l[1] + l[3] - l[0] - l[2]) * 0.5 / car.spec.track, 1.0, (l[2] + l[3] - l[0] - l[1]) * 0.5 / car.spec.wheelbase).normalized()
	_shade.transform = Transform3D(Basis(Vector3.RIGHT.slide(up).normalized(), up, Vector3.BACK.slide(up).normalized()), Vector3(0, y - (l[0] + l[1] + l[2] + l[3]) * 0.25, 0))
	var down := 0.0
	for i in 4:
		down += 0.25 if car.wheel_contact[i] or car.freeze else 0.0
	_shade_mat.set_shader_parameter("strength", 0.85 * down)

func _physics_process(_dt: float) -> void:
	_place_wheels()

func flash_highbeam(dur := 0.35) -> void:
	_flash_hold = maxf(_flash_hold, dur)

func set_signal(dir: int) -> void:
	var clamped := clampi(dir, -1, 1)
	if clamped == signal_dir:
		return
	signal_dir = clamped
	_signal_turned = false
	_signal_straight_t = 0.0

func _update_mirrors() -> void:
	if _mirror_vp == null or _mirror_cam == null:
		return
	var vp := get_viewport()
	var chase: ChaseCamera = vp.get_camera_3d() as ChaseCamera if vp != null else null
	var in_cockpit: bool = chase != null and chase.view == 3 and not Game.menu_open and DisplayServer.get_name() != "headless"
	if in_cockpit:
		if not _mirror_was_live:
			_mirror_tick = 0
			_mirror_was_live = true
		if _mirror_tick % 2 == 0:
			var cam_pos := Vector3(0.0, maxf(car.spec.height - Body.RIDE + 0.06, 1.05), 0.45)
			_mirror_cam.global_transform = car.get_global_transform_interpolated() * Transform3D(Basis(Vector3.UP, PI), cam_pos)
			_mirror_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		else:
			_mirror_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_mirror_tick += 1
		_mirror_mat.set_shader_parameter("mirror_live", 1.0)
	else:
		if _mirror_was_live:
			_mirror_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
			_mirror_mat.set_shader_parameter("mirror_live", 0.0)
			_mirror_was_live = false

func toggle_roof() -> void:
	if is_convertible:
		roof_up = not roof_up

func set_roof(up: bool, instant := false) -> void:
	roof_up = up
	if instant:
		_roof_k = 1.0 if (is_convertible and roof_up) else 0.0
		_apply_roof_pose()

func _apply_roof_pose() -> void:
	var show_roof := is_convertible and _roof_node.mesh != null and _roof_k > 0.01
	_roof_node.visible = show_roof
	if show_roof:
		var u := smoothstep(0.0, 1.0, clampf(_roof_k / 0.80, 0.0, 1.0))
		var rot_x := lerpf(1.65, 0.0, pow(u, 0.78))
		var sx := lerpf(0.92, 1.0, smoothstep(0.0, 0.45, u))
		var sy := lerpf(0.18, 1.0, smoothstep(0.0, 0.65, u))
		var sz := lerpf(0.16, 1.0, smoothstep(0.0, 0.70, u))
		var sink := lerpf(-0.06, 0.0, smoothstep(0.0, 0.35, u))
		_roof_node.position = _roof_pivot + Vector3(0.0, sink, 0.0)
		_roof_node.basis = Basis(Vector3.RIGHT, rot_x) * Basis.from_scale(Vector3(sx, sy, sz))
	var side_k := smoothstep(0.72, 1.0, _roof_k)
	var show_side := is_convertible and _side_glass_node.mesh != null and side_k > 0.01
	_side_glass_node.visible = show_side
	if show_side:
		_side_glass_node.position = _side_glass_pivot
		_side_glass_node.basis = Basis.from_scale(Vector3(1.0, maxf(side_k, 0.001), 1.0))

func _is_first_person() -> bool:
	var vp := get_viewport()
	if vp == null:
		return false
	var cam := vp.get_camera_3d()
	if cam == null:
		return false
	if cam is ChaseCamera:
		return cam.view == 3
	return cam.global_position.distance_squared_to(car.global_transform * eye) < 0.55

func _update_wipers(dt: float) -> void:
	var rain := Game.rain
	var want_wipe := rain > 0.05
	var pause_target := lerpf(3.2, 0.06, smoothstep(0.05, 0.65, rain))
	_wiper_dur = lerpf(0.62, 0.34, clampf((rain - 0.05) / 0.95, 0.0, 1.0))
	if _wiper_mode == 0:
		_wiper_park_t = minf(_wiper_park_t + dt, 10.0)
		_wiper_u = 0.0
		if want_wipe and _wiper_park_t >= pause_target:
			_wiper_pause_last = _wiper_park_t
			_wiper_mode = 1
			_wiper_t = 0.0
	elif _wiper_mode == 1:
		_wiper_t += dt / _wiper_dur
		if _wiper_t >= 1.0:
			_wiper_t = 0.0
			_wiper_mode = -1
			_wiper_u = 1.0
		else:
			_wiper_u = 0.5 - 0.5 * cos(_wiper_t * PI)
	else:
		_wiper_t += dt / _wiper_dur
		if _wiper_t >= 1.0:
			_wiper_t = 0.0
			_wiper_mode = 0
			_wiper_u = 0.0
			_wiper_park_t = 0.0
		else:
			_wiper_u = 0.5 + 0.5 * cos(_wiper_t * PI)
	var ang := lerpf(WIPER_PARK, WIPER_MAX, _wiper_u)
	for i in _wipers.size():
		_wipers[i].basis = _wiper_bases[i] * Basis(Vector3.BACK, ang)
	var fp_rain := rain if (rain > 0.02 and _is_first_person()) else 0.0
	_cockpit_rain = move_toward(_cockpit_rain, fp_rain, dt * 3.5)
	if _cockpit_rain > 0.005:
		_rain_time = fmod(_rain_time + dt, 3600.0)
	_mat[2].set_shader_parameter("cockpit_rain", _cockpit_rain)
	_mat[2].set_shader_parameter("car_speed", car.speed)
	_mat[2].set_shader_parameter("rain_time", _rain_time)
	_mat[2].set_shader_parameter("highbeam_k", highbeam_flash)
	var state_w := _wiper_pause_last if _wiper_mode == 1 else _wiper_park_t
	_mat[2].set_shader_parameter("wiper_state", Vector4(_wiper_u, float(_wiper_mode), _wiper_dur, state_w))

func _process(dt: float) -> void:
	if _want != _shown:
		_swap()
	if _table.is_empty():
		return
	if is_convertible and not Game.menu_open:
		var roof_key := InputMap.has_action("roof") and Input.is_action_just_pressed("roof")
		var pad_toggle := InputMap.has_action("pad_up") and Input.is_action_just_pressed("pad_up") and not (InputMap.has_action("music_mod") and Input.is_action_pressed("music_mod"))
		if roof_key or pad_toggle:
			toggle_roof()
	var key_l_now := Input.is_physical_key_pressed(KEY_BRACKETLEFT)
	var key_r_now := Input.is_physical_key_pressed(KEY_BRACKETRIGHT)
	if not Game.menu_open:
		var mod := InputMap.has_action("music_mod") and Input.is_action_pressed("music_mod")
		var sig_l_tap := (not mod and InputMap.has_action("pad_left") and Input.is_action_just_pressed("pad_left")) or (key_l_now and not _key_sig_l_was)
		var sig_r_tap := (not mod and InputMap.has_action("pad_right") and Input.is_action_just_pressed("pad_right")) or (key_r_now and not _key_sig_r_was)
		if sig_l_tap:
			set_signal(0 if signal_dir == -1 else -1)
		elif sig_r_tap:
			set_signal(0 if signal_dir == 1 else 1)
	_key_sig_l_was = key_l_now
	_key_sig_r_was = key_r_now
	if signal_dir != 0 and car.control_enabled:
		if car.steer_angle * float(signal_dir) > 0.14 and absf(car.speed) > 1.5:
			_signal_turned = true
			_signal_straight_t = 0.0
		elif _signal_turned and absf(car.steer_angle) < 0.05:
			_signal_straight_t += dt
			if _signal_straight_t > 0.35:
				set_signal(0)
	if is_convertible:
		var target_k := 1.0 if roof_up else 0.0
		if not is_equal_approx(_roof_k, target_k):
			_roof_k = move_toward(_roof_k, target_k, dt / ROOF_DUR)
			_apply_roof_pose()
	var night := Game.night_amount()
	_flash_hold = maxf(_flash_hold - dt, 0.0)
	if replay_highbeam >= 0.0:
		highbeam = replay_highbeam > 0.25
	else:
		var hb_pressed := InputMap.has_action("highbeam") and not Game.menu_open and Input.is_action_pressed("highbeam")
		if InputMap.has_action("highbeam") and not Game.menu_open and Input.is_action_just_pressed("highbeam"):
			var min_wink := 0.44 if (_hinge != Vector2.ZERO and _pop < 0.7) else 0.26
			_flash_hold = maxf(_flash_hold, min_wink)
		highbeam = hb_pressed or _flash_hold > 0.0
	var lit := headlights == 1 or (headlights < 0 and (night > 0.12 or Game.rain > 0.5))
	var want_up := lit or highbeam
	_pop = move_toward(_pop, 1.0 if want_up else 0.0, dt * (3.6 if highbeam else 1.6))
	var up := 1.0 if _hinge == Vector2.ZERO else smoothstep(0.65, 1.0, _pop)
	_on = move_toward(_on, up if lit else 0.0, dt * 3.0)
	var hb_target := replay_highbeam if replay_highbeam >= 0.0 else (up if highbeam else 0.0)
	highbeam_flash = move_toward(highbeam_flash, hb_target, dt * (12.0 if highbeam else 7.5))
	var braking := car.brake > 0.05 or (car.handbrake > 0.3 and car.gear != -1)
	_brake = move_toward(_brake, 1.0 if braking else 0.0, dt * 9.0)
	var rev := 1.0 if car.gear == -1 else 0.0
	_steer_vis = lerpf(_steer_vis, car.steer_angle * STEER_WHEEL_RATIO, 1.0 - exp(-dt * 18.0))
	_steering_wheel.basis = _wheel_basis * Basis(Vector3.BACK, -_steer_vis)
	var rev_norm := clampf((car.rpm - Car.IDLE) / maxf(car.redline - Car.IDLE, 1000.0), 0.0, 1.0)
	var spd_norm := clampf(absf(car.speed) / 65.0, 0.0, 1.0)
	_dash_rev = lerpf(_dash_rev, maxf(rev_norm, spd_norm * 0.65), 1.0 - exp(-dt * 10.0))
	_update_wipers(dt)
	_update_mirrors()
	for m in [_mat[0], _mat[1], _mat[3]]:
		m.set_shader_parameter("popup", smoothstep(0.0, 1.0, _pop))
	var power: float = _table.head_power
	_mat[3].set_shader_parameter("head", maxf(_on, highbeam_flash * 0.8) * lerpf(0.5, 1.0, power))
	_mat[3].set_shader_parameter("highbeam", highbeam_flash * lerpf(0.7, 1.0, power))
	_mat[3].set_shader_parameter("tail", maxf(_on, 0.0))
	_mat[3].set_shader_parameter("brake", _brake)
	_mat[3].set_shader_parameter("reverse", rev)
	_mat[3].set_shader_parameter("dash_rev", _dash_rev)
	_mat[3].set_shader_parameter("signal_l", 1.0 if signal_dir < 0 else 0.0)
	_mat[3].set_shader_parameter("signal_r", 1.0 if signal_dir > 0 else 0.0)
	_mat[1].set_shader_parameter("cabin", _table.cabin * night)
	_travel = fposmod(_travel + car.speed * dt, 9.0 * 4096.0)
	_mat[0].set_shader_parameter("travel", _travel)
	var is_city := Game.mode in NEON_CITIES
	var is_hwy := Game.mode in NEON_HIGHWAYS
	var nr := neon_reflection
	if nr < 0.0:
		nr = 0.8 if is_city else (0.35 if is_hwy else 0.0)
	var city_warmth := 1.0 if is_city else (0.65 if is_hwy else 0.18)
	_mat[0].set_shader_parameter("neon_reflection", nr * clampf(absf(car.speed) / 8.0, 0.25, 1.0))
	_mat[0].set_shader_parameter("city_warmth", city_warmth)
	var rim_k := smoothstep(0.08, 0.85, night)
	if _rim_lights.size() == 2:
		_rim_lights[0].visible = rim_k > 0.01
		_rim_lights[0].light_color = Color(0.45, 0.62, 1.0)
		_rim_lights[0].light_energy = 1.55 * rim_k
		_rim_lights[1].visible = rim_k > 0.01
		_rim_lights[1].light_color = Color(0.56, 0.72, 1.0).lerp(Color(1.0, 0.66, 0.34), city_warmth)
		_rim_lights[1].light_energy = lerpf(0.75, 1.25, city_warmth) * rim_k
	for i in _spots.size():
		var s := _spots[i]
		s.visible = _on > 0.01 or highbeam_flash > 0.01
		s.spot_range = lerpf(75.0, 145.0, highbeam_flash)
		s.spot_angle = lerpf(30.0, 38.0, highbeam_flash)
		s.rotation.x = lerpf(-0.045, -0.012, highbeam_flash)
		s.light_energy = (9.0 * _on * lerpf(0.4, 1.0, night) + 15.0 * highbeam_flash * lerpf(0.55, 1.0, night)) * power
	var glow := underglow_strength * night
	var glow_pulse := 1.0
	if underglow_music:
		if not is_instance_valid(_music_node) and car != null and car.get_parent() != null:
			_music_node = car.get_parent().get_node_or_null("music")
		var m_active := 0.0
		var m_bass := 0.0
		var m_beat := 0.0
		var m_tint := Color("ff2bd6")
		if is_instance_valid(_music_node) and _music_node.playing and _music_node.connected:
			m_active = 1.0
			var bands: PackedFloat32Array = _music_node.bands
			if bands.size() >= 4:
				m_bass = (bands[0] + bands[1] + bands[2] + bands[3]) * 0.25
			m_beat = float(_music_node.beat)
			var raw_tint: Color = _music_node.tint
			m_tint = Color.from_hsv(raw_tint.h, maxf(raw_tint.s, 0.78), 1.0)
		var t_sec := Time.get_ticks_msec() * 0.001
		var idle_col := Color("ff2bd6").lerp(Color("19f0e0"), 0.5 + 0.5 * sin(t_sec * 0.55))
		var target_col := idle_col.lerp(m_tint, m_active)
		_glow_col = _glow_col.lerp(target_col, 1.0 - exp(-dt * 4.5))
		var music_p := 1.0 + clampf((m_bass - 0.35) * 0.45 + m_beat * 0.25, -0.25, 0.25)
		var idle_p := 1.0 + 0.08 * sin(t_sec * 1.4)
		glow_pulse = lerpf(idle_p, music_p, m_active) * 1.25
	else:
		_glow_col = underglow
	for o in _glow:
		o.visible = glow > 0.01
		o.omni_range = 2.6 if underglow_music else 2.1
		o.light_color = _glow_col
		o.light_energy = glow * 2.2 * glow_pulse
	var red := (_on * 0.12 + _brake * 0.9) * lerpf(0.2, 1.0, night)
	_tail_light.visible = red > 0.02
	_tail_light.light_energy = red
