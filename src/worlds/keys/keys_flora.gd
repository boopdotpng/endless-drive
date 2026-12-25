## Palms, Australian pines and mangroves, added to RouteFlora's shared species tables.

static func add(mats: Dictionary) -> void:
	RouteFlora.near.palm = _palm(mats, 15, 3, 6, 5)
	RouteFlora.far.palm = _palm(mats, 9, 2, 3, 3)
	RouteFlora.near.pine = _pine(mats, 11)
	RouteFlora.far.pine = _pine(mats, 0)
	RouteFlora.near.mangrove = _mangrove(mats, true)
	RouteFlora.far.mangrove = _mangrove(mats, false)

static func _palm(mats: Dictionary, fronds: int, segs: int, sides: int, rings: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var h := 9.5
	var tr := RouteMesh.new()
	var at := func(t: float) -> Vector3: return Vector3(1.9 * t * t, h * t - 0.4, 0.5 * sin(t * 2.4))
	for i in rings:
		var a: Vector3 = at.call(float(i) / rings)
		var b: Vector3 = at.call(float(i + 1) / rings)
		var r0 := lerpf(0.27 if i == 0 else 0.19, 0.12, float(i) / rings)
		RouteFlora._trunk(tr, a, b, r0, lerpf(0.19, 0.12, float(i + 1) / rings), sides, Color(0.33, 0.29, 0.23, 0.95))
	var top: Vector3 = at.call(1.0)
	var m := RouteMesh.new()
	for i in fronds:
		var u := float(i) / fronds
		var ang := i * 2.39996
		var o := Vector3(cos(ang), 0, sin(ang))
		var side := Vector3(-o.z, 0, o.x)
		var pitch := lerpf(1.15, -0.55, u) + rng.randf_range(-0.12, 0.12)       # young ones stand, old ones hang
		var l := rng.randf_range(3.5, 4.3) * lerpf(0.8, 1.0, minf(u * 3.0, 1.0))
		var w := 0.98
		var p := top
		var shade := lerpf(1.18, 0.62, u)
		var dead := 1.0 if u < 0.9 else 0.75
		for s in segs:
			var t0 := float(s) / segs
			var t1 := float(s + 1) / segs
			var dir := (o * cos(pitch) + Vector3.UP * sin(pitch)).normalized()
			var q := p + dir * l / segs
			pitch -= 1.15 / segs * (1.0 + t0)
			var up := side.cross(dir).normalized()
			var c := Color(shade * lerpf(1.35, 1.0, dead), shade * dead, shade * dead * 0.95, 0.12 + 0.75 * t1)
			# Two leaves folded along the stem, so a frond never vanishes edge-on.
			for e: float in [-1.0, 1.0]:
				var n0 := m.v.size()
				var drop := side * e * w - up * -0.34
				m.quad(p, q, q + drop, p + drop, c, Rect2(t0, 0.5, t1 - t0, 0.5 * e))
				for k in 6:
					m.n[n0 + k] = (up * (1.0 if up.y > 0 else -1.0) * 0.6 + o * 0.35 + Vector3.UP * 0.5 + side * e * 0.25).normalized()
			p = q
	var a := RouteFlora._mesh(m, mats.frond)
	if rings > 3:                                    # coconuts
		for i in 6:
			var ang := i * 1.05
			tr.post(top + Vector3(cos(ang) * 0.24, -0.42, sin(ang) * 0.24), 0.3, Vector3(0.12, 0, 0), Vector3(0, 0, -0.12), Color(0.20, 0.19, 0.07, 0.8))
	tr.add_to(a, mats.concrete)
	return a

static func _pine(mats: Dictionary, sprays: int) -> ArrayMesh:
	var m := RouteMesh.new()
	var h := 19.0
	for i in 3 if sprays > 0 else 2:
		var a := PI * i / 3.0
		var x := Vector3(cos(a), 0, sin(a)) * 4.6
		m.quad(-x + Vector3.UP * h, x + Vector3.UP * h, x - Vector3.UP * 0.3, -x - Vector3.UP * 0.3, Color(0.95, 0.95, 0.95, 0.35))
	for i in sprays:
		var t := (i + 0.5) / sprays
		var a := i * 2.4
		var o := Vector3(cos(a), 0, sin(a))
		var s := Vector3(-o.z, 0, o.x) * 1.7
		var c := o * (2.5 - t * 1.6) + Vector3.UP * (4.5 + t * 12.0)
		m.quad(c - s + Vector3.UP * 3.4, c + s + Vector3.UP * 3.4, c + s - Vector3.UP * 2.4, c - s - Vector3.UP * 2.4, Color(1.05, 1.05, 1.0, 0.7))
	RouteFlora._round(m, Vector3(0, 5, 0), 0.35)
	var mesh := RouteFlora._mesh(m, mats.pine)
	if sprays > 0:
		var tr := RouteMesh.new()
		RouteFlora._trunk(tr, Vector3(0, -0.6, 0), Vector3(0, h * 0.9, 0), 0.34, 0.05, 6, Color(0.22, 0.17, 0.14, 0.95))
		tr.add_to(mesh, mats.concrete)
	return mesh

static func _mangrove(mats: Dictionary, near: bool) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var m := RouteMesh.new()
	var n := 9 if near else 4
	for i in n:
		var a := i * 2.4
		var q := sqrt((i + 0.5) / n)
		var c := Vector3(cos(a) * 1.7 * q, 2.5 - q * q * 0.75 + rng.randf_range(-0.2, 0.3), sin(a) * 1.7 * q)
		var s := (1.35 if near else 1.9) * rng.randf_range(0.85, 1.15)
		var yaw := a + 1.3
		var x := Vector3(cos(yaw), 0.1, sin(yaw)) * s
		var u := (Vector3.UP * 0.8 + Vector3(-sin(yaw), 0, cos(yaw)) * rng.randf_range(0.2, 0.7)).normalized() * s * 0.85
		var k := rng.randf_range(0.62, 0.95)
		m.quad(c - x + u, c + x + u, c + x - u, c - x - u, Color(k * 0.62, k * 0.92, k * 0.62, 0.12))
	RouteFlora._round(m, Vector3(0, 0.6, 0))
	var mesh := RouteFlora._mesh(m, mats.leaves)
	if near:                                          # arched prop roots
		var tr := RouteMesh.new()
		var bark := Color(0.23, 0.15, 0.11, 0.9)
		for i in 9:
			var a := i * 0.7 + rng.randf() * 0.3
			var o := Vector3(cos(a), 0, sin(a))
			var r := rng.randf_range(0.9, 1.7)
			var hi := Vector3.UP * rng.randf_range(1.1, 1.7) + o * 0.1
			var k := o * r * 0.7 + Vector3.UP * hi.y * 0.72
			tr.beam(hi, k, Vector3(0.03, 0, 0), Vector3(0, 0, 0.03), bark, false)
			tr.beam(k, o * r - Vector3.UP * 0.7, Vector3(0.028, 0, 0), Vector3(0, 0, 0.028), bark, false)
		tr.add_to(mesh, mats.concrete)
	return mesh
