extends RefCounted
## Small meshes for dress.gd, all one surface with prop.gdshader. +Y up, model front is -Z.
## Main thread, once. meshes: kind -> [near mesh, far mesh or null, near range, far range, casts shadow].
var meshes := {}
var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _u := PackedVector2Array()
var _mat: ShaderMaterial
var _r := RandomNumberGenerator.new()

func _init() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://src/worlds/vegas/prop.gdshader")
	_r.seed = 11
	meshes = {
		"fan_palm": [_make(_fan_palm.bind(true)), _make(_fan_palm.bind(false)), 130.0, 1100.0, true],
		"date_palm": [_make(_date_palm.bind(true)), _make(_date_palm.bind(false)), 120.0, 1000.0, true],
		"mesquite": [_make(_mesquite.bind(true)), _make(_mesquite.bind(false)), 70.0, 420.0, true],
		"bush": [_make(_bush.bind(true)), _make(_bush.bind(false)), 34.0, 230.0, false],
		"yucca": [_make(_yucca.bind(true)), _make(_yucca.bind(false)), 80.0, 520.0, true],
		"rock": [_make(_rock), null, 160.0, 0.0, false],
		"post": [_make(_post), null, 420.0, 0.0, false],
		"pole": [_make(_pole), null, 700.0, 0.0, false],
		"pylon": [_make(_pylon), null, 2400.0, 0.0, false],
		"car": [ParkedCars.build("sedan", _mat, "vegas", true), ParkedCars.build("sedan", _mat, "vegas", false), 60.0, 300.0, true],
		"lot_lamp": [_make(_lot_lamp), null, 700.0, 0.0, false],
	}

func _make(f: Callable) -> ArrayMesh:
	_v.clear(); _n.clear(); _c.clear(); _u.clear()
	f.call()
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _v
	a[Mesh.ARRAY_NORMAL] = _n
	a[Mesh.ARRAY_COLOR] = _c
	a[Mesh.ARRAY_TEX_UV2] = _u
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	m.surface_set_material(0, _mat)
	return m

func _tri(a: Vector3, b: Vector3, c: Vector3, n: Vector3, col: Color, kind := 0.0, sway := Vector3.ZERO) -> void:
	# Godot fronts are clockwise.
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b
		b = c
		c = t
		sway = Vector3(sway.x, sway.z, sway.y)
	for q: Array in [[a, sway.x], [b, sway.y], [c, sway.z]]:
		_v.append(q[0])
		_n.append(n)
		_c.append(col)
		_u.append(Vector2(kind, q[1]))

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color, kind := 0.0, s0 := 0.0, s1 := 0.0) -> void:
	_tri(a, b, c, n, col, kind, Vector3(s0, s0, s1))
	_tri(a, c, d, n, col, kind, Vector3(s0, s1, s1))

func _box(lo: Vector3, hi: Vector3, col: Color, kind := 0.0) -> void:
	for ax in 3:
		for s in 2:
			var n := Vector3.ZERO
			n[ax] = s * 2.0 - 1.0
			var p := []
			for q: Array in [[0, 0], [1, 0], [1, 1], [0, 1]]:
				var v := Vector3.ZERO
				v[ax] = hi[ax] if s else lo[ax]
				v[(ax + 1) % 3] = hi[(ax + 1) % 3] if q[0] else lo[(ax + 1) % 3]
				v[(ax + 2) % 3] = hi[(ax + 2) % 3] if q[1] else lo[(ax + 2) % 3]
				p.append(v)
			_quad(p[0], p[1], p[2], p[3], n, col, kind)

func _trunk(pts: Array, sides: int, col: Color, sway := 0.0) -> void:
	# pts: [Vector3, radius]
	for i in pts.size() - 1:
		for j in sides:
			var a := TAU * j / sides
			var b := TAU * (j + 1) / sides
			var da := Vector3(cos(a), 0, sin(a))
			var db := Vector3(cos(b), 0, sin(b))
			var shade := col * (0.8 + 0.35 * float((i * 3 + j) % 2))
			shade.a = 0.0
			_quad(pts[i][0] + da * pts[i][1], pts[i][0] + db * pts[i][1], pts[i + 1][0] + db * pts[i + 1][1], pts[i + 1][0] + da * pts[i + 1][1], (da + db).normalized(), shade, 0.0, sway * i / pts.size(), sway * (i + 1) / pts.size())

## Mexican fan palm: a very tall thin trunk, a skirt of dead leaves and a ball of stiff fans.
func _fan_palm(near: bool) -> void:
	var h := 13.0
	var bend := 0.5
	var pts := []
	var m := 6 if near else 2
	for i in m + 1:
		var t := float(i) / m
		pts.append([Vector3(bend * t * t, h * t, 0), lerpf(0.30, 0.15, t) + (0.12 if i == 0 else 0.0)])
	_trunk(pts, 7 if near else 4, Color(0.19, 0.145, 0.105), 0.10)
	var top := Vector3(bend, h, 0)
	for i in (9 if near else 5): # Skirt.
		var a := TAU * i / (9.0 if near else 5.0)
		var d := Vector3(cos(a), 0, sin(a))
		var s := d.cross(Vector3.UP) * (0.30 if near else 0.55)
		_quad(top + d * 0.16 + s * 0.4, top + d * 0.16 - s * 0.4, top + d * 0.62 - s - Vector3(0, 1.9, 0), top + d * 0.62 + s - Vector3(0, 1.9, 0), d, Color(0.23, 0.165, 0.09, 0), 1.0, 0.10, 0.12)
	var fans := 24 if near else 11
	for i in fans:
		var e := asin(lerpf(-0.45, 0.97, (i + 0.5) / fans))
		var a := i * 2.39996
		var d := Vector3(cos(a) * cos(e), sin(e), sin(a) * cos(e))
		var side := d.cross(Vector3.UP).normalized()
		var up := side.cross(d).normalized()
		var root := top + d * 0.95
		var green := Color(0.10, 0.15, 0.055, 0).lerp(Color(0.18, 0.205, 0.075, 0), _r.randf())
		if e < -0.2:
			green = Color(0.23, 0.19, 0.08, 0)
		if near:
			_quad(top + side * 0.03, top - side * 0.03, root - side * 0.03, root + side * 0.03, up, Color(0.17, 0.17, 0.07, 0), 1.0, 0.1, 0.13)
		var blades := 9 if near else 3
		for b in blades: # Pleated half disc.
			var g := lerpf(-1.25, 1.25, (b + 0.5) / blades)
			var w := 1.25 / blades * (0.72 if near else 1.0)
			var out0 := d * cos(g - w) + side * sin(g - w)
			var out1 := d * cos(g + w) + side * sin(g + w)
			var tip := (d * cos(g) + side * sin(g)) * (1.15 if near else 1.05) - Vector3(0, 0.22 + 0.15 * absf(g), 0) + up * (0.05 if b % 2 else -0.05)
			_tri(root, root + out0 * 0.72, root + tip, (up + out0 * 0.2).normalized(), green, 1.0, Vector3(0.13, 0.15, 0.24))
			_tri(root, root + tip, root + out1 * 0.72, (up + out1 * 0.2).normalized(), green, 1.0, Vector3(0.13, 0.24, 0.15))

## Date palm: thick patterned trunk, long arching feathers, hanging fruit.
func _date_palm(near: bool) -> void:
	var h := 7.5
	_trunk([[Vector3.ZERO, 0.46], [Vector3(0, 0.6, 0), 0.34], [Vector3(0, h * 0.8, 0), 0.31], [Vector3(0, h, 0), 0.48], [Vector3(0, h + 0.5, 0), 0.2]] if near else [[Vector3.ZERO, 0.4], [Vector3(0, h, 0), 0.4]], 8 if near else 4, Color(0.20, 0.145, 0.09), 0.02)
	var top := Vector3(0, h + 0.35, 0)
	var fronds := 26 if near else 12
	for i in fronds:
		var e := lerpf(1.25, -0.35, float(i) / fronds)
		var a := i * 2.39996
		var flat := Vector3(cos(a), 0, sin(a))
		var side := flat.cross(Vector3.UP)
		var len := lerpf(2.8, 4.1, smoothstep(0.0, 0.5, float(i) / fronds))
		var green := Color(0.115, 0.15, 0.07, 0).lerp(Color(0.16, 0.18, 0.10, 0), _r.randf())
		var prev := top
		var seg := 5 if near else 2
		for s in seg:
			var t := (s + 1.0) / seg
			var p := top + (flat * cos(e) + Vector3.UP * sin(e)) * len * t - Vector3(0, 1.5 * t * t * (0.6 + 0.5 * cos(e)), 0)
			var w0 := 0.62 * sin(PI * clampf(t - 1.0 / seg + 0.12, 0.05, 1.0))
			var w1 := 0.62 * sin(PI * clampf(t + 0.02, 0.05, 0.97))
			for q: float in [-1.0, 1.0]: # Two halves folded into a shallow V.
				var o0 := side * q * w0 - Vector3(0, w0 * 0.45, 0)
				var o1 := side * q * w1 - Vector3(0, w1 * 0.45, 0)
				var n := (Vector3.UP + side * q * 0.5).normalized()
				if near:
					for k in 3: # Leaflets with gaps.
						var u0 := k / 3.0
						var u1 := u0 + 0.21
						_quad(prev.lerp(p, u0), prev.lerp(p, u1), prev.lerp(p, minf(u1 + 0.22, 1.15)) + o0.lerp(o1, u1), prev.lerp(p, u0 + 0.22) + o0.lerp(o1, u0), n, green, 1.0, 0.16 * t, 0.2 * t)
				else:
					_quad(prev, p, p + o1, prev + o0, n, green, 1.0, 0.16 * t, 0.2 * t)
			prev = p

func _mesquite(near: bool) -> void:
	_trunk([[Vector3.ZERO, 0.16], [Vector3(0.15, 1.3, 0.05), 0.11], [Vector3(-0.1, 2.4, 0.1), 0.06]], 5 if near else 3, Color(0.13, 0.095, 0.07))
	for i in (150 if near else 40):
		var d := Vector3(_r.randfn(), _r.randfn() * 0.7, _r.randfn()).normalized() * _r.randf_range(0.6, 1.0)
		var p := Vector3(0, 3.0, 0) + d * Vector3(1.9, 1.15, 1.9)
		_leaf(p, 0.34 if near else 0.7, Color(0.085, 0.12, 0.045, 0).lerp(Color(0.16, 0.18, 0.07, 0), clampf(d.y * 0.5 + 0.5, 0, 1)), d)

func _leaf(p: Vector3, s: float, c: Color, n: Vector3) -> void:
	var a := Vector3(_r.randfn(), _r.randfn(), _r.randfn()).normalized()
	var u := a.cross(Vector3(0.3, 1, 0.2)).normalized() * s
	var v := a.cross(u).normalized() * s * 0.6
	_tri(p - u, p + v, p + u, (n + Vector3.UP * 0.4).normalized(), c, 1.0, Vector3(0.03, 0.05, 0.03))
	_tri(p - u, p + u, p - v, (n + Vector3.UP * 0.4).normalized(), c, 1.0, Vector3(0.03, 0.03, 0.05))

## Creosote: a fan of thin stems with small olive leaves near the tips.
func _bush(near: bool) -> void:
	var stems := 15 if near else 5
	for i in stems:
		var a := i * 2.39996
		var lean := _r.randf_range(0.25, 0.95)
		var h := _r.randf_range(0.7, 1.25)
		var tip := Vector3(cos(a) * lean, h, sin(a) * lean)
		var s := Vector3(-sin(a), 0, cos(a))
		var n := Vector3(cos(a), 0.6, sin(a)).normalized()
		if near:
			_tri(s * 0.015, -s * 0.015, tip, n, Color(0.13, 0.10, 0.075, 0), 0.0)
			for k in 5:
				var p := tip * lerpf(0.5, 1.05, k / 4.0) + Vector3(_r.randfn(), _r.randfn(), _r.randfn()) * 0.09
				_leaf(p, 0.17, Color(1, 1, 1, 1), n)
		else:
			_tri(tip * 0.2, tip + s * 0.38, tip - s * 0.38, n, Color(0.85, 0.85, 0.85, 1), 1.0)
			_tri(tip * 0.55 + s * 0.4, tip * 1.1, tip * 0.55 - s * 0.4, n, Color(1, 1, 1, 1), 1.0)

## Joshua tree: forked arms with balls of daggers.
func _yucca(near: bool) -> void:
	var bark := Color(0.17, 0.135, 0.10)
	var heads := []
	_trunk([[Vector3.ZERO, 0.26], [Vector3(0.05, 1.7, 0), 0.17]], 6 if near else 3, bark)
	for arm: Array in [[0.3, 1.0, 1.25], [2.5, 0.85, 1.7], [4.4, 1.15, 0.9]]:
		var o := Vector3(0.05, 1.6, 0)
		var d := Vector3(cos(arm[0]) * arm[1], 0, sin(arm[0]) * arm[1])
		var mid := o + d * 0.7 + Vector3(0, arm[2] * 0.5, 0)
		var end := o + d + Vector3(0, arm[2] * 1.2, 0)
		_trunk([[o, 0.13], [mid, 0.11], [end, 0.10]], 5 if near else 3, bark)
		heads.append(end)
		var fork := mid + Vector3(-d.z, 1.1, d.x) * 0.6
		_trunk([[mid, 0.10], [fork, 0.09]], 5 if near else 3, bark)
		heads.append(fork)
	for p: Vector3 in heads:
		for i in (22 if near else 6):
			var e := asin(lerpf(-0.5, 0.98, (i + 0.5) / (22.0 if near else 6.0)))
			var a := i * 2.39996
			var d := Vector3(cos(a) * cos(e), sin(e), sin(a) * cos(e))
			var s := d.cross(Vector3(0.1, 1, 0)).normalized() * (0.05 if near else 0.17)
			_tri(p + s, p - s, p + d * 0.5, (d + Vector3.UP * 0.5).normalized(), Color(0.15, 0.175, 0.075, 0) if e > -0.1 else Color(0.22, 0.18, 0.10, 0), 1.0)

func _rock() -> void:
	var p := []
	for i in 6:
		var a := TAU * i / 6.0
		p.append(Vector3(cos(a) * _r.randf_range(0.7, 1.1), _r.randf_range(0.25, 0.5), sin(a) * _r.randf_range(0.6, 1.0)))
	var top := Vector3(0.1, 0.8, 0.0)
	for i in 6:
		var a: Vector3 = p[i]
		var b: Vector3 = p[(i + 1) % 6]
		var c := Color(0.27, 0.205, 0.15, 0) * _r.randf_range(0.75, 1.1)
		c.a = 0.0
		_tri(a, b, top, -(b - a).cross(top - a).normalized() if (b - a).cross(top - a).y < 0 else (b - a).cross(top - a).normalized(), c)
		var out := (a + b).normalized()
		_quad(a, b, b * Vector3(1.05, 0, 1.05) - Vector3(0, 0.3, 0), a * Vector3(1.05, 0, 1.05) - Vector3(0, 0.3, 0), out, c * 0.85)

func _post() -> void:
	_box(Vector3(-0.045, 0, -0.03), Vector3(0.045, 1.05, 0.03), Color(0.55, 0.55, 0.52, 0))
	for z: float in [-0.035, 0.035]:
		_quad(Vector3(-0.04, 0.84, z), Vector3(0.04, 0.84, z), Vector3(0.04, 1.0, z), Vector3(-0.04, 1.0, z), Vector3(0, 0, signf(z)), Color.WHITE, 5.0)

func _pole() -> void:
	var wood := Color(0.13, 0.09, 0.06)
	_trunk([[Vector3(0, -0.4, 0), 0.17], [Vector3(0, 11.0, 0), 0.11]], 6, wood)
	_box(Vector3(-1.3, 10.1, -0.06), Vector3(1.3, 10.24, 0.06), Color(wood.r, wood.g, wood.b, 0))
	for x: float in [-1.15, 0.0, 1.15]:
		_box(Vector3(x - 0.05, 10.24, -0.05), Vector3(x + 0.05, 10.42, 0.05), Color(0.25, 0.3, 0.28, 0), 3.0)
	for x: float in [-1.15, 0.0, 1.15]: # Wires to the next pole, 58 m on, with their sag.
		for i in 6:
			var a := i / 6.0
			var b := (i + 1) / 6.0
			var pa := Vector3(x, 10.4 - 3.2 * a * (1 - a), -58.0 * a)
			var pb := Vector3(x, 10.4 - 3.2 * b * (1 - b), -58.0 * b)
			_quad(pa, pb, pb + Vector3(0, 0.025, 0), pa + Vector3(0, 0.025, 0), Vector3.RIGHT, Color(0.03, 0.03, 0.03, 0))

func _pylon() -> void:
	var c := Color(0.30, 0.31, 0.32, 0)
	var lv := [[0.0, 4.2], [14.0, 2.4], [26.0, 1.1], [42.0, 0.7]]
	for i in 3:
		var a: Array = lv[i]
		var b: Array = lv[i + 1]
		for q: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]:
			_bar(Vector3(q.x * a[1], a[0], q.y * a[1]), Vector3(q.x * b[1], b[0], q.y * b[1]), 0.16, c)
			var r := Vector2(-q.y, q.x)
			_bar(Vector3(q.x * a[1], a[0], q.y * a[1]), Vector3(r.x * b[1], b[0], r.y * b[1]), 0.09, c)
			_bar(Vector3(r.x * a[1], a[0], r.y * a[1]), Vector3(q.x * b[1], b[0], q.y * b[1]), 0.09, c)
	for y: Array in [[28.0, 9.0], [34.0, 11.0], [40.0, 8.0]]:
		_bar(Vector3(-y[1], y[0], 0), Vector3(y[1], y[0], 0), 0.22, c)
		_bar(Vector3(-y[1], y[0], 0), Vector3(0, y[0] + 2.0, 0), 0.1, c)
		_bar(Vector3(y[1], y[0], 0), Vector3(0, y[0] + 2.0, 0), 0.1, c)
		for s: float in [-1.0, 1.0]:
			for i in 8:
				var a := i / 8.0
				var b := (i + 1) / 8.0
				_bar(Vector3(s * y[1], y[0] - 2.2 - 28.0 * a * (1 - a), -330.0 * a), Vector3(s * y[1], y[0] - 2.2 - 28.0 * b * (1 - b), -330.0 * b), 0.035, Color(0.05, 0.05, 0.05, 0))

func _bar(a: Vector3, b: Vector3, r: float, c: Color) -> void:
	var d := (b - a).normalized()
	var s := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized() * r
	var t := d.cross(s)
	_quad(a - s, a + s, b + s, b - s, t.normalized(), c)
	_quad(a - t, a + t, b + t, b - t, s.normalized(), c)

func _lot_lamp() -> void:
	var c := Color(0.16, 0.15, 0.14)
	_trunk([[Vector3.ZERO, 0.3], [Vector3(0, 0.8, 0), 0.3]], 6, Color(0.4, 0.39, 0.37))
	_trunk([[Vector3(0, 0.8, 0), 0.1], [Vector3(0, 10.0, 0), 0.07]], 5, c)
	for s: float in [-1.0, 1.0]:
		_box(Vector3(minf(s * 0.1, s * 1.3), 9.9, -0.05), Vector3(maxf(s * 0.1, s * 1.3), 10.0, 0.05), Color(c.r, c.g, c.b, 0))
		_box(Vector3(s * 1.25 - 0.3, 9.78, -0.28), Vector3(s * 1.25 + 0.3, 9.96, 0.28), Color(c.r, c.g, c.b, 0))
		_box(Vector3(s * 1.25 - 0.24, 9.72, -0.22), Vector3(s * 1.25 + 0.24, 9.79, 0.22), Color.WHITE, 4.0)
