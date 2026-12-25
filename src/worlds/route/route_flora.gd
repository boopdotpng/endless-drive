class_name RouteFlora
## Plant and rock meshes, made once. Each species has a near mesh and a far card mesh.

static var near := {}
static var far := {}
static var grass: ArrayMesh

static func prepare(mats: Dictionary) -> void:
	near = {"rock": _rock(mats, 2)}
	far = {"rock": _rock(mats, 1)}
	grass = Plants.grass_mesh()

static func _mesh(m: RouteMesh, mat: Material) -> ArrayMesh:
	var a := ArrayMesh.new()
	m.add_to(a, mat)
	return a

## Point every normal away from a centre so card trees shade like solid crowns.
static func _round(m: RouteMesh, c: Vector3, squash := 1.0, from := 0) -> void:
	for i in range(from, m.v.size()):
		var d := m.v[i] - c
		m.n[i] = Vector3(d.x, d.y * squash + 0.8, d.z).normalized()

static func _trunk(m: RouteMesh, base: Vector3, top: Vector3, r0: float, r1: float, sides: int, col: Color) -> void:
	for i in sides:
		var a := TAU * i / sides
		var b := TAU * (i + 1) / sides
		var va := Vector3(cos(a), 0, sin(a))
		var vb := Vector3(cos(b), 0, sin(b))
		var n0 := m.v.size()
		m.quad(top + va * r1, top + vb * r1, base + vb * r0, base + va * r0, col)
		for k in 6:
			m.n[n0 + k] = [va, vb, vb, va, vb, va][k]

static func _conifer(mats: Dictionary) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var m := RouteMesh.new()
	var h := 30.0
	var y := 5.0
	# A dark core so the crown reads as full, then drooping branches over it.
	for i in 2:
		var a := PI * i / 2.0 + 0.4
		var x := Vector3(cos(a), 0, sin(a)) * 3.1
		m.quad(-x + Vector3.UP * h, x + Vector3.UP * h, x + Vector3.UP * 2.0, -x + Vector3.UP * 2.0, Color(0.62, 0.62, 0.62, 0.0))
	_round(m, Vector3(0, 6, 0), 0.4)
	var core := ArrayMesh.new()
	m.add_to(core, mats.conifer_far)
	m = RouteMesh.new()
	while y < h - 1.0:
		var t := (y - 5.0) / (h - 5.0)
		var l := lerpf(4.6, 0.9, pow(t, 0.85))
		var n := 5 if t < 0.7 else 3
		var turn := rng.randf() * TAU
		for i in n:
			var a := turn + TAU * i / n + rng.randf_range(-0.3, 0.3)
			var o := Vector3(cos(a), 0, sin(a))
			var s := Vector3(-o.z, 0, o.x)
			var len := l * rng.randf_range(0.75, 1.15)
			var tip := o * len + Vector3(0, y - len * rng.randf_range(0.25, 0.6), 0)
			var root := Vector3(0, y + 0.35, 0)
			var w := len * 0.42
			var k := lerpf(0.75, 1.15, t)
			m.quad(root - s * w, tip - s * w, tip + s * w, root + s * w, Color(k, k, k, 0.25 + t * 0.6))
		y += lerpf(1.15, 0.8, t)
	_round(m, Vector3(0, 6, 0), 0.4)
	var a := core
	m.add_to(a, mats.branch)
	var tr := RouteMesh.new()
	_trunk(tr, Vector3(0, -1.0, 0), Vector3(0, h * 0.95, 0), 0.62, 0.08, 6, Color(0.17, 0.085, 0.05, 0.95))
	tr.add_to(a, mats.concrete)
	return a

## Oaks and Monterey cypress: a bent trunk under a cloud of leaf cards.
static func _crown(mats: Dictionary, leaf: String, h: float, tr0: float, width: float, tall: float, cards: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(leaf)
	var m := RouteMesh.new()
	var lean := Vector3(1.3, 0, 0.5) if leaf == "cypress" else Vector3(0.3, 0, -0.2)
	var tr := RouteMesh.new()
	var bark := Color(0.16, 0.13, 0.1, 0.95)
	var fork := Vector3(0, h * 0.42, 0) + lean * 0.4
	_trunk(tr, Vector3(0, -0.8, 0), fork, tr0, tr0 * 0.7, 6, bark)
	for i in cards:
		var a := i * 2.4
		var q := sqrt((i + 0.5) / cards)
		var c := Vector3(cos(a) * width * q * 0.72, h * 0.78 + rng.randf_range(-0.5, 0.5) * tall * (1.0 - q * 0.5) - q * q * tall * 0.4, sin(a) * width * q * 0.72) + lean
		if i % 3 == 0:
			_trunk(tr, fork, c, tr0 * 0.45, 0.05, 4, bark)
		var s := width * rng.randf_range(0.42, 0.62)
		var yaw := rng.randf() * TAU
		var x := Vector3(cos(yaw), rng.randf_range(-0.2, 0.2), sin(yaw)).normalized() * s
		var tilt := rng.randf_range(0.15, 1.1)
		var u := (Vector3.UP * sin(tilt) + Vector3(-sin(yaw), 0, cos(yaw)) * cos(tilt)).normalized() * s * (0.85 if leaf != "cypress" else 0.75)
		var k := rng.randf_range(0.8, 1.15)
		m.quad(c - x + u, c + x + u, c + x - u, c - x - u, Color(k, k, k, 0.35))
	_round(m, Vector3(0, h * 0.5, 0) + lean)
	var mesh := _mesh(m, mats[leaf])
	tr.add_to(mesh, mats.concrete)
	return mesh

static func _shrub(mats: Dictionary) -> ArrayMesh:
	var m := RouteMesh.new()
	for i in 6:
		var a := TAU * i / 6.0 + 0.2
		var o := Vector3(cos(a), 0, sin(a))
		var x := Vector3(-o.z, 0, o.x) * 1.05
		var c := o * 0.32 + Vector3(0, 0.62, 0)
		var u := (Vector3.UP + o * 0.45).normalized() * 0.95
		m.quad(c - x + u, c + x + u, c + x - u, c - x - u, Color(1, 1, 1, 0.15))
	_round(m, Vector3(0, 0.1, 0))
	return _mesh(m, mats.shrub)

static func _cards(mat: Material, h: float, w: float, n: int) -> ArrayMesh:
	var m := RouteMesh.new()
	for i in n:
		var a := PI * i / n
		var x := Vector3(cos(a), 0, sin(a)) * w * 0.5
		var u := Vector3.UP * h
		m.quad(-x + u, x + u, x - Vector3.UP * 0.3, -x - Vector3.UP * 0.3, Color(0.66, 0.68, 0.66, 0.0))
	for i in m.v.size():             # even light from root to tip
		m.n[i] = Vector3(m.v[i].x, w * 0.28, m.v[i].z).normalized()
	return _mesh(m, mat)

static func _rock(mats: Dictionary, detail: int) -> ArrayMesh:
	var sp := SphereMesh.new()
	sp.radius = 1.0
	sp.height = 2.0
	sp.radial_segments = 6 + detail * 3
	sp.rings = 2 + detail * 2
	var arr := sp.get_mesh_arrays()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ii: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var nz := FastNoiseLite.new()
	nz.seed = 3
	nz.frequency = 0.75
	var m := RouteMesh.new()
	var bend := func(p: Vector3) -> Vector3:
		var q := p * (1.0 + 0.55 * nz.get_noise_3dv(p * 1.3))
		return Vector3(roundf(q.x * 2.6) / 2.6 * 0.5 + q.x * 0.5, q.y * 0.72 + 0.15, q.z)
	for t in range(0, ii.size(), 3):
		m.tri(bend.call(v[ii[t]]), bend.call(v[ii[t + 1]]), bend.call(v[ii[t + 2]]), Color(0.27, 0.24, 0.21, 0.95))
	return _mesh(m, mats.concrete)

static func _grass(mats: Dictionary) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var m := RouteMesh.new()
	for i in 13:
		var a := rng.randf() * TAU
		var o := Vector3(rng.randf_range(-0.5, 0.5), 0, rng.randf_range(-0.5, 0.5))
		var x := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.014, 0.028)
		var lean := Vector3(rng.randf_range(-0.3, 0.3), 0, rng.randf_range(-0.3, 0.3))
		m.tri(o - x, o + lean + Vector3.UP * rng.randf_range(0.3, 0.72), o + x, Color(rng.randf(), 0, 0))
	return _mesh(m, mats.grass)
