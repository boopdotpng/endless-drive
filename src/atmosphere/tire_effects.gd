extends Node3D
## Tire smoke, wet spray and skid marks for Game.car. Both pools are ring-buffered MultiMeshes in
## this node's space, so an origin shift only moves the node.
const PUFFS := 320
const MARKS := 1600
const MARK_STEP := 0.35
var density := 1.0           ## Quality scale for smoke and spray.
var _now := 0.0
var _puffs := MultiMesh.new()
var _marks := MultiMesh.new()
var _puff_mat := ShaderMaterial.new()
var _mark_mat := ShaderMaterial.new()
var _pi := 0
var _mi := 0
var _owed: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _spray_owed := 0.0
var _last: Array[Vector3] = [Vector3.INF, Vector3.INF, Vector3.INF, Vector3.INF]
var _last_a: Array[float] = [0.0, 0.0, 0.0, 0.0]

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	_puff_mat.shader = load("res://src/atmosphere/shaders/puff.gdshader")
	_puff_mat.set_shader_parameter("noise_tex", load("res://src/atmosphere/textures/noise.res"))
	quad.material = _puff_mat
	_pool(_puffs, quad, PUFFS, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	var strip := PlaneMesh.new()
	strip.size = Vector2.ONE
	_mark_mat.shader = load("res://src/atmosphere/shaders/skid.gdshader")
	strip.material = _mark_mat
	_pool(_marks, strip, MARKS, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

func _pool(mm: MultiMesh, mesh: Mesh, count: int, shadow: int) -> void:
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = count
	for i in count:
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3.ZERO))
		mm.set_instance_custom_data(i, Color(-1e4, 0, 0, 0))
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.cast_shadow = shadow
	node.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
	add_child(node)

func clear() -> void:
	position = Vector3.ZERO
	_last.fill(Vector3.INF)
	for i in MARKS:
		_marks.set_instance_custom_data(i, Color(-1e4, 0, 0, 0))
	for i in PUFFS:
		_puffs.set_instance_custom_data(i, Color(-1e4, 0, 0, 0))

func shift(offset: Vector3) -> void:
	position += offset

func _process(dt: float) -> void:
	_now += dt
	_puff_mat.set_shader_parameter("now", _now)
	_mark_mat.set_shader_parameter("now", _now)
	var car := Game.car
	if car == null or car.freeze or dt <= 0.0:
		return
	var wet := Game.wetness
	var v := car.linear_velocity
	for i in 4:
		var slip := car.wheel_slip[i] if car.wheel_contact[i] else 0.0
		var p := car.wheel_points[i] - position
		_mark(i, p, slip, car, wet)
		var smoke := smoothstep(0.22, 0.75, slip) * (1.0 - 0.8 * wet) * (1.0 if i > 1 else 0.6)
		_owed[i] += smoke * 34.0 * density * dt
		while _owed[i] >= 1.0:
			_owed[i] -= 1.0
			_puff(p + Vector3(randf_range(-0.1, 0.1), 0.12, randf_range(-0.1, 0.1)),
				v * 0.35 + Vector3(randf_range(-0.7, 0.7), randf_range(0.3, 0.9), randf_range(-0.7, 0.7)),
				Vector3(0.30, randf_range(0.9, 1.4), randf_range(1.1, 1.9)), Vector3(1.8, 0.25, 0.34 * smoke), 0.6)
	var sp := absf(car.speed)
	var spray := smoothstep(0.3, 0.8, wet) * smoothstep(7.0, 32.0, sp)
	_spray_owed += spray * 105.0 * density * dt
	while _spray_owed >= 1.0:
		_spray_owed -= 1.0
		var i := randi() % 4
		if not car.wheel_contact[i]:
			continue
		var back := v * randf_range(0.30, 0.55)
		var out := car.global_basis.x * (-1.0 if i % 2 == 0 else 1.0) * randf_range(0.1, 1.3)
		_puff(car.wheel_points[i] - position + Vector3.UP * randf_range(0.08, 0.3) - v * dt * randf(),
			back + out + Vector3.UP * randf_range(0.6, 2.2),
			Vector3(0.14, randf_range(0.7, 1.2), randf_range(0.35, 0.75)), Vector3(3.0, -0.7, 0.11 * spray), 1.0)

func _puff(p: Vector3, vel: Vector3, size: Vector3, motion: Vector3, white: float) -> void:
	_puffs.set_instance_transform(_pi, Transform3D(Basis(vel, size, motion), p))
	_puffs.set_instance_custom_data(_pi, Color(_now, randf(), white, 0))
	_pi = (_pi + 1) % PUFFS

func _mark(i: int, p: Vector3, slip: float, car: Car, wet: float) -> void:
	var a := smoothstep(0.18, 0.7, slip) * lerpf(0.72, 0.18, wet)
	if a < 0.02 and _last_a[i] < 0.02:
		_last[i] = Vector3.INF
		_last_a[i] = 0.0
		return
	if _last[i] == Vector3.INF:
		_last[i] = p
		_last_a[i] = 0.0
		return
	var d := p - _last[i]
	var l := d.length()
	if l < MARK_STEP:
		return
	if l < 6.0:
		var up := car.global_basis.y
		var side := up.cross(d).normalized() * 0.21
		_marks.set_instance_transform(_mi, Transform3D(Basis(side, up, d * 1.04), _last[i] + d * 0.5 + up * 0.012))
		_marks.set_instance_custom_data(_mi, Color(_now, _last_a[i], a, 0))
		_mi = (_mi + 1) % MARKS
	_last[i] = p
	_last_a[i] = a
