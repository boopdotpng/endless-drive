extends Node3D
## Everything past the streamed city: mountains, desert floor, suburbs, towers, the carpet of lights, headlights on the
## freeway, the dome of glow and the beam. One node at the map origin, main.gd shifts it. Baked by horizon.py.
const Pack := preload("res://src/worlds/real_city/city_pack.gd")
const DIR := "res://src/worlds/vegas/"
const BEAM := Vector3(-272.0, 272.0, 2133.0)      ## Tip of the pyramid.
var _mats := {}
var _task := -1
var _parts := []
var _sky: Node
var _t := 0.0
var _env: Environment

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for n: String in ["land", "tower", "lights", "sky_glow"]:
		var m := ShaderMaterial.new()
		m.shader = load(DIR + n + ".gdshader")
		_mats[n] = m
	for n: String in ["land", "sky_glow"]:
		_mats[n].set_shader_parameter("noise_tex", load("res://src/atmosphere/textures/noise.res"))
	_mats.lights.render_priority = 2
	_mats.sky_glow.render_priority = -2
	_glows()
	_task = WorkerThreadPool.add_task(_build, false, "vegas horizon")

func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
	if is_instance_valid(_sky) and "light_dome" in _sky:
		_sky.light_dome = Vector3.ZERO

func _build() -> void:
	var pack := Pack.new("res://data/vegas/horizon")
	for key: String in pack.index:
		var d := pack.read(key)
		var n := key.get_slice(".", 0)
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = d[n + ".v"].to_vector3_array()
		var m := ArrayMesh.new()
		if n == "lamp":
			var c: PackedFloat32Array = d["lamp.c"].to_float32_array()
			var col := PackedColorArray()
			var kind := PackedFloat32Array()
			for i in c.size() / 4:
				col.append(Color(c[i * 4], c[i * 4 + 1], c[i * 4 + 2]))
				kind.append(c[i * 4 + 3])
			# Vertex colours are stored as bytes, so the power goes into the second custom channel.
			var cust := PackedFloat32Array()
			for i in kind.size():
				var p := maxf(maxf(col[i].r, col[i].g), maxf(col[i].b, 0.001))
				col[i] = Color(col[i].r / p, col[i].g / p, col[i].b / p)
				cust.append_array([kind[i], p])
			a[Mesh.ARRAY_COLOR] = col
			a[Mesh.ARRAY_CUSTOM0] = d["lamp.p"].to_float32_array()
			a[Mesh.ARRAY_CUSTOM1] = cust
			m.add_surface_from_arrays(Mesh.PRIMITIVE_POINTS, a, [], {}, (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RG_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT))
		else:
			a[Mesh.ARRAY_NORMAL] = d[n + ".n"].to_vector3_array()
			a[Mesh.ARRAY_COLOR] = d[n + ".c"].to_color_array()
			if d.has(n + ".u"):
				a[Mesh.ARRAY_TEX_UV] = d[n + ".u"].to_vector2_array()
				a[Mesh.ARRAY_TEX_UV2] = d[n + ".w"].to_vector2_array()
			a[Mesh.ARRAY_INDEX] = d[n + ".i"].to_int32_array()
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		_parts.append([m, {"land": "land", "suburb": "land", "tower": "tower", "lamp": "lights"}[n]])

## Quads for the dome (white and warm layers) and the beam.
func _glows() -> void:
	var v := PackedVector3Array()
	var u := PackedVector2Array()
	var c := PackedColorArray()
	var k := PackedFloat32Array()
	for g: Array in [[Vector3(400, 150, -1200), Color(1.0, 0.80, 0.58), [13000.0, 3400.0, 0.20, 0.0]], [Vector3(300, 150, -700), Color(0.92, 0.94, 1.0), [4200.0, 1900.0, 0.22, 0.0]],
			[Vector3(-14000, 370, 37000), Color(1.0, 0.72, 0.42), [900.0, 260.0, 0.07, 0.0]], [BEAM, Color(0.86, 0.92, 1.0), [9.0, 5200.0, 1.5, 1.0]]]:
		for q: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 0), Vector2(1, 1), Vector2(-1, 1)]:
			v.append(g[0])
			u.append(q)
			c.append(g[1])
			k.append_array(g[2])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_TEX_UV] = u
	a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_CUSTOM0] = k
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	_show(m, "sky_glow")

func _show(m: ArrayMesh, mat: String) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = _mats[mat]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	# The shaders reach past the far plane; the box only has to get through the engine's culling.
	mi.custom_aabb = AABB(Vector3(-2e5, -1e4, -2e5), Vector3(4e5, 2e4, 4e5))
	add_child(mi)

func _process(dt: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		for p: Array in _parts:
			_show(p[0], p[1])
		_parts.clear()
	if not is_instance_valid(_sky):
		_sky = get_tree().root.find_child("atmosphere", true, false)
	_env = get_viewport().find_world_3d().environment
	_t -= dt
	if _t > 0.0:
		return
	_t = 0.2
	var haze := Vector3(0.05, 0.03, 0.045)
	if is_instance_valid(_sky) and "haze_color" in _sky:
		haze = _sky.haze_color
	elif _env:
		var c := _env.fog_light_color
		haze = Vector3(c.r, c.g, c.b) * _env.fog_light_energy
	var strip := Vector3(300.0, 150.0, -300.0) + global_position
	for m: ShaderMaterial in _mats.values():
		m.set_shader_parameter("haze", haze)
		m.set_shader_parameter("glow_at", strip)
		if is_instance_valid(_sky) and "sun_dir" in _sky:
			m.set_shader_parameter("sun_dir", _sky.sun_dir)
			var low := 1.0 - smoothstep(0.05, 0.45, _sky.sun_dir.y)
			m.set_shader_parameter("sun_side", Vector3(0.55, 0.20, 0.10) * low * smoothstep(-0.22, 0.02, _sky.sun_dir.y))
	var cam := get_viewport().get_camera_3d()
	if cam and is_instance_valid(_sky) and "light_dome" in _sky:
		var d := strip - cam.global_position
		d.y = 0.0
		var l := d.length()
		var want := d / maxf(l, 1.0) * 0.62 * smoothstep(3000.0, 11000.0, l) * smoothstep(60000.0, 16000.0, l)
		_sky.light_dome = _sky.light_dome.lerp(want, 0.2)
