extends Node3D
## Rain streaks and ground splashes near the camera. Two draw calls, no particle state.
const FALL := Vector3(0.8, -9.5, 0.4)
const BOX := Vector3(32, 16, 32)
var tint := Color(0.1, 0.1, 0.12)
var _streaks := ShaderMaterial.new()
var _splash := ShaderMaterial.new()
var _travel := Vector3.ZERO
var _cam_pos := Vector3.ZERO
var _cam_vel := Vector3.ZERO
var _clock := 0.0
var _shelter := 0.0
var _shelter_at := 0.0
var _covered := false

func setup(streaks: int, splashes: int) -> void:
	for c in get_children():
		c.queue_free()
	_add(streaks, "rain", _streaks)
	_add(splashes, "splash", _splash)

func _add(count: int, shader: String, mat: ShaderMaterial) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in count:
		var p := Vector3(rng.randf(), rng.randf(), rng.randf())
		var r := Vector2(rng.randf(), (i + 0.5) / count)
		for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			v.append(p)
			uv.append(c)
			uv2.append(r)
		for k: int in [0, 1, 2, 0, 2, 3]:
			idx.append(i * 4 + k)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_TEX_UV2] = uv2
	a[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	mat.shader = load("res://src/atmosphere/shaders/%s.gdshader" % shader)
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func shift(offset: Vector3) -> void:
	_cam_pos += offset

func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	visible = Game.rain > 0.02 and cam != null
	if cam == null:
		return
	var p := cam.global_position
	var vel := (p - _cam_pos) / maxf(dt, 0.001)
	_cam_pos = p
	if vel.length() < 120.0: # Ignore teleports.
		_cam_vel = _cam_vel.lerp(vel, 1.0 - exp(-dt * 15.0))
	if not visible:
		return
	_clock += dt
	_travel = (_travel + FALL * dt).posmodv(BOX)
	_shelter_at -= dt
	if _shelter_at < 0.0:
		_shelter_at = 0.15
		var q := PhysicsRayQueryParameters3D.create(p, p + Vector3.UP * 40.0, 1)
		q.hit_back_faces = true
		_covered = not get_world_3d().direct_space_state.intersect_ray(q).is_empty()
	_shelter = move_toward(_shelter, 1.0 if _covered else 0.0, dt * 5.0)
	var amount := clampf(Game.rain, 0.0, 1.0) * (1.0 - _shelter)
	_streaks.set_shader_parameter("cam_vel", _cam_vel)
	_streaks.set_shader_parameter("travelled", _travel)
	_streaks.set_shader_parameter("amount", amount)
	_streaks.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	_splash.set_shader_parameter("clock", _clock)
	_splash.set_shader_parameter("amount", amount)
	_splash.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	if Game.car:
		_splash.set_shader_parameter("plane_point", Game.car.wheel_points[0] if Game.car.wheel_contact[0] else Game.car.global_position)
		_splash.set_shader_parameter("plane_normal", Game.car.global_basis.y)
