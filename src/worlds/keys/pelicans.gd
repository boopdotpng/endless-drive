extends Node3D
## Brown pelicans in line, gliding beside the bridge rail or low over the shallows, a few slow beats now and then.

const COUNT := 7
var world: RouteWorld
var _birds: Array[MeshInstance3D] = []
var _mat: ShaderMaterial
var _s := 0.0                ## Station the leader is at, fractional.
var _side := -1.0
var _off := 13.0
var _t := 0.0
var _speed := 0.0
var _alive := false

func _ready() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://src/worlds/keys/pelican.gdshader")
	var mesh := _mesh()
	for i in COUNT:
		var b := MeshInstance3D.new()
		b.mesh = mesh
		b.material_override = _mat
		b.set_instance_shader_parameter("phase", i * 0.55)
		b.visible = false
		b.top_level = true
		add_child(b)
		_birds.append(b)

static func _mesh() -> ArrayMesh:
	var m := RouteMesh.new()
	var brown := Color(0.17, 0.135, 0.11, 0.0)
	var pale := Color(0.62, 0.57, 0.46, 0.0)
	# Body, tucked neck, long bill. The bird flies along -z.
	m.hull([Vector3(-0.13, -0.10, 0.45), Vector3(0.13, -0.10, 0.45), Vector3(0.10, 0.06, 0.5), Vector3(-0.10, 0.06, 0.5)],
		[Vector3(-0.12, -0.15, -0.35), Vector3(0.12, -0.15, -0.35), Vector3(0.10, 0.12, -0.35), Vector3(-0.10, 0.12, -0.35)], brown)
	m.hull([Vector3(-0.07, 0.0, -0.3), Vector3(0.07, 0.0, -0.3), Vector3(0.06, 0.2, -0.3), Vector3(-0.06, 0.2, -0.3)],
		[Vector3(-0.05, 0.03, -0.62), Vector3(0.05, 0.03, -0.62), Vector3(0.04, 0.17, -0.62), Vector3(-0.04, 0.17, -0.62)], pale)
	m.hull([Vector3(-0.035, 0.02, -0.6), Vector3(0.035, 0.02, -0.6), Vector3(0.025, 0.11, -0.6), Vector3(-0.025, 0.11, -0.6)],
		[Vector3(-0.015, -0.01, -1.05), Vector3(0.015, -0.01, -1.05), Vector3(0.012, 0.03, -1.05), Vector3(-0.012, 0.03, -1.05)], Color(0.45, 0.36, 0.22, 0.0))
	m.quad(Vector3(-0.09, 0.03, 0.45), Vector3(0.09, 0.03, 0.45), Vector3(0.14, 0.02, 0.75), Vector3(-0.14, 0.02, 0.75), brown)
	# Wings: COLOR.a carries the distance from the shoulder.
	var line: Array[Vector4] = [Vector4(0.1, -0.24, 0.24, 0), Vector4(0.55, -0.36, 0.14, 0), Vector4(1.05, -0.22, 0.20, 0), Vector4(1.32, 0.02, 0.24, 0)]
	for s: float in [-1.0, 1.0]:
		for i in 3:
			var a := line[i]
			var b := line[i + 1]
			var n0 := m.v.size()
			var p := [Vector3(s * a.x, 0.08, a.y), Vector3(s * b.x, 0.08, b.y), Vector3(s * b.x, 0.08, b.z), Vector3(s * a.x, 0.08, a.z)]
			m.quad(p[0], p[1], p[2], p[3], brown)
			for k in 6:
				m.n[n0 + k] = Vector3.UP
				m.c[n0 + k] = Color(brown.r, brown.g, brown.b, absf(m.v[n0 + k].x) / 1.32) if absf(m.v[n0 + k].x) < 1.2 else Color(0.06, 0.05, 0.05, 1.0)
	var mesh := ArrayMesh.new()
	m.add_to(mesh, null)
	return mesh

func _process(dt: float) -> void:
	if world == null or world.data.count == 0 or Game.car == null:
		return
	_t -= dt
	var d := world.data
	var i := world.station
	var f := -Game.car.global_basis.z
	var dir := 1.0 if f.dot(d.tangent(i)) >= 0.0 else -1.0
	var v := Game.car.linear_velocity.length()
	if not _alive:
		# Wait for open water ahead, by day.
		var ahead := clampi(i + int(dir) * 26, 5, d.count - 6)
		if _t < 0.0 and Game.night_amount() < 0.7 and d.is_bridge(ahead) and d.is_bridge(i):
			_alive = true
			_s = i + dir * 20.0
			_side = -1.0 if randf() < 0.6 else 1.0
			_off = randf_range(2.5, 6.0)
			_speed = v
			_t = randf_range(45.0, 90.0)
		return
	# They pace the car for a while, a little ahead, then are left behind.
	var gap := (_s - i) * dir * d.step
	var want := v + clampf((24.0 - gap) * 0.12, -4.0, 4.0) if _t > 0.0 else 11.0
	_speed = move_toward(_speed, clampf(want, 9.0, 33.0), dt * 5.0)
	_s += dir * _speed * dt / d.step
	var lead := int(_s)
	if gap < -260.0 or gap > 500.0 or lead < 12 or lead > d.count - 12 or not d.is_bridge(clampi(lead + int(dir) * 14, 0, d.count - 1)):
		_off += dt * 9.0                                     # peel away over the sea
		if _off > 120.0:
			_alive = false
			_t = randf_range(12.0, 40.0)
			for b in _birds:
				b.visible = false
			return
	var now := Time.get_ticks_msec() * 0.001
	for k in COUNT:
		var s := clampf(_s - dir * k * 0.95, 1.0, d.count - 3.0)
		var j := int(s)
		var p := world._scene(j).lerp(world._scene(j + 1), s - j)
		var r := d.right(j)
		var t := d.tangent(j) * dir
		var lift := 2.0 + sin(now * 0.45 + k * 0.33) * 0.7
		var b := _birds[k]
		var x := t.cross(Vector3.UP).normalized()
		var bank := sin(now * 0.4 + k * 0.3) * 0.12
		b.global_transform = Transform3D(Basis(x, Vector3.UP, -t).rotated(t, bank).orthonormalized(), p + r * _side * (d.half + _off + k * 0.7) + Vector3.UP * lift).scaled_local(Vector3.ONE * 1.3)
		b.visible = true
