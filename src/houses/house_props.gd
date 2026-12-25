class_name HouseProps
## Shared yard props by name, built once by prepare(). Instance colour tints foliage and car paint.
## Origin at the ground; cars, hoops and mailboxes face -Z.

static var _mesh := {}
static var _mat := {}
const CARS := ["car_sedan", "car_wagon", "car_coupe", "car_pickup", "car_van"]
const TREES := ["tree_round", "tree_tall", "tree_small", "jacaranda", "cypress", "palm_tall", "palm_coco", "pine"]
const PLANTS := {
	"tree_round": ["live_oak", 0.75], "tree_tall": ["maple", 0.95], "tree_small": ["garden_tree", 0.78],
	"jacaranda": ["jacaranda", 0.80], "pine": ["white_pine", 0.66], "cypress": ["italian_cypress", 0.90],
	"palm_tall": ["fan_palm", 0.80], "palm_coco": ["coconut", 0.86], "palm_short": ["palmetto", 1.0],
	"shrub": ["shrub", 0.80], "shrub_flower": ["flowering_shrub", 0.80], "agave": ["agave", 0.95],
}

static func mesh(name: String) -> Mesh:
	return _mesh[name]

static func reach(name: String) -> float:
	return 450.0 if name in TREES else (220.0 if name in CARS else 90.0)

static func casts(name: String) -> bool:
	return name in TREES or name in CARS or name.begins_with("shrub")

static func prepare() -> void:
	if not _mesh.is_empty():
		return
	for t: String in ["leaves", "shrub", "branch", "cypress"]:
		var m := HouseKit.shader("card")
		m.set_shader_parameter("tex", load("res://src/worlds/route/textures/%s.png" % t))
		_mat[t] = m
	_mat.frond = HouseKit.shader("card")
	_mat.frond.set_shader_parameter("frond", true)
	_mat.car = HouseKit.shader("car")
	_mat.spray = HouseKit.shader("spray")
	_mesh.tree_round = _tree(5.6, 0.22, 3.1, 1.7, 72, Color(0.92, 1.0, 0.8), 11)
	_mesh.tree_tall = _tree(10.5, 0.32, 4.0, 3.3, 92, Color(0.95, 1.0, 0.82), 5)
	_mesh.tree_small = _tree(2.9, 0.09, 1.35, 0.95, 36, Color(0.75, 0.95, 0.62), 7)
	_mesh.jacaranda = _tree(6.2, 0.2, 3.5, 1.3, 72, Color(0.62, 0.46, 1.0), 3)
	_mesh.pine = _pine()
	_mesh.cypress = _cypress()
	_mesh.palm_tall = _palm(16.5, 0.22, 1.9, 34, true)
	_mesh.palm_coco = _palm(8.2, 0.15, 3.3, 24, false)
	_mesh.palm_short = _palm(0.4, 0.14, 1.25, 18, false)
	_mesh.shrub = _shrub(Color(0.85, 1.0, 0.75))
	_mesh.shrub_flower = _shrub(Color(1.6, 0.38, 0.85))
	_mesh.agave = _agave()
	for n: String in CARS:
		_mesh[n] = ParkedCars.build(n, _mat.car, "houses")
	_mesh.bin = _simple(func(w: HouseBatch.Surf) -> void:
		var k := Vector2(7, 50)
		w.post(Vector3.ZERO, 0.26, 0.31, 0.72, 10, Color(0.42, 0.44, 0.44, 0.3), k)
		w.post(Vector3(0, 0.72, 0), 0.33, 0.1, 0.1, 10, Color(0.36, 0.38, 0.38, 0.3), k))
	_mesh.mailbox = _simple(func(w: HouseBatch.Surf) -> void:
		var k := Vector2(7, 50)
		w.box(Vector3.ZERO, Vector3(0.05, 0, 0), Vector3(0, 0, 0.05), 1.05, Color(0.45, 0.34, 0.25, 0.2), k)
		w.box(Vector3(0, 1.05, 0), Vector3(0.09, 0, 0), Vector3(0, 0, 0.24), 0.2, Color(0.75, 0.76, 0.76, 0.2), k, 63)
		w.box(Vector3(0.1, 1.17, 0), Vector3(0.01, 0, 0), Vector3(0, 0, 0.06), 0.14, Color(0.8, 0.12, 0.08, 0.2), k))
	_mesh.hoop = _simple(func(w: HouseBatch.Surf) -> void:
		var k := Vector2(7, 50)
		w.post(Vector3.ZERO, 0.055, 0.05, 3.3, 7, Color(0.3, 0.32, 0.34, 0.2), k)
		w.box(Vector3(0, 3.1, -0.25), Vector3(0.04, 0, 0), Vector3(0, 0, 0.3), 0.06, Color(0.3, 0.32, 0.34, 0.2), k)
		w.box(Vector3(0, 2.95, -0.55), Vector3(0.62, 0, 0), Vector3(0, 0, 0.02), 0.9, Color(0.92, 0.91, 0.88, 0.2), k)
		w.box(Vector3(0, 3.12, -0.575), Vector3(0.25, 0, 0), Vector3(0, 0, 0.01), 0.38, Color(0.78, 0.2, 0.1, 0.2), k)
		for j in 8:
			var a := TAU * j / 8.0
			w.box(Vector3(cos(a) * 0.22, 3.04, -0.83 + sin(a) * 0.22), Vector3(-sin(a), 0, cos(a)) * 0.09, Vector3(cos(a), 0, sin(a)) * 0.012, 0.025, Color(0.95, 0.35, 0.08, 0.2), k, 63))
	_mesh.antenna = _simple(func(w: HouseBatch.Surf) -> void:
		var k := Vector2(7, 50)
		var c := Color(0.62, 0.62, 0.62, 0.2)
		w.box(Vector3.ZERO, Vector3(0.018, 0, 0), Vector3(0, 0, 0.018), 2.7, c, k)
		w.box(Vector3(0, 2.5, 0), Vector3(0.012, 0, 0), Vector3(0, 0, 0.95), 0.024, c, k, 63)
		for j in 8:
			w.box(Vector3(0, 2.51, -0.9 + j * 0.25), Vector3(0.3 + 0.075 * j, 0, 0), Vector3(0, 0, 0.008), 0.016, c, k, 63))
	_mesh.lounger = _simple(func(w: HouseBatch.Surf) -> void:
		var k := Vector2(16, 50)
		var c := Color(0.95, 0.72, 0.3, 0.9)
		w.box(Vector3(0, 0.28, 0.25), Vector3(0.3, 0, 0), Vector3(0, 0, 0.65), 0.05, c, k, 63)
		w.quad(Vector3(-0.3, 0.3, -0.4), Vector3(0.3, 0.3, -0.4), Vector3(0.3, 0.85, -0.85), Vector3(-0.3, 0.85, -0.85), Vector3(0, 0.6, 0.8), c, Rect2(0, 0, 0.6, 0.7), k)
		w.quad(Vector3(0.3, 0.3, -0.42), Vector3(-0.3, 0.3, -0.42), Vector3(-0.3, 0.85, -0.87), Vector3(0.3, 0.85, -0.87), Vector3(0, -0.6, -0.8), c, Rect2(0, 0, 0.6, 0.7), k)
		for s: Vector2 in [Vector2(-0.27, -0.35), Vector2(0.27, -0.35), Vector2(-0.27, 0.85), Vector2(0.27, 0.85)]:
			w.box(Vector3(s.x, 0, s.y), Vector3(0.02, 0, 0), Vector3(0, 0, 0.02), 0.28, Color(0.85, 0.85, 0.85, 0.2), Vector2(7, 50), 15))
	_mesh.umbrella = _simple(func(w: HouseBatch.Surf) -> void:
		w.post(Vector3.ZERO, 0.025, 0.025, 2.3, 5, Color(0.9, 0.9, 0.88, 0.2), Vector2(7, 50))
		for j in 8:
			var a := TAU * j / 8.0
			var e := TAU * (j + 1) / 8.0
			var p := Vector3(cos(a) * 1.35, 1.95, sin(a) * 1.35)
			var q := Vector3(cos(e) * 1.35, 1.95, sin(e) * 1.35)
			var t := Vector3(0, 2.45, 0)
			var col := Color(0.95, 0.9, 0.8, 0.0) if j % 2 else Color(0.85, 0.35, 0.2, 0.0)
			var nn := (p + q).normalized() * 0.4 + Vector3.UP
			w.tri(q, p, t, nn.normalized(), col, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2(7, 50))
			w.tri(p, q, t, -nn.normalized(), col, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2(7, 50)))
	var s := HouseBatch.Surf.new()
	for j in 3:
		var a := (j - 1) * 0.12
		var d := Vector3(sin(a), 0, -cos(a))
		var side := Vector3(cos(a), 0, sin(a)) * 0.6
		for q in 4:
			var t0 := q / 4.0
			var t1 := (q + 1) / 4.0
			var p0 := d * t0 * 4.6 + Vector3(0, 5.6 * t0 * (1.0 - t0) * 1.1 + 0.05, 0)
			var p1 := d * t1 * 4.6 + Vector3(0, 5.6 * t1 * (1.0 - t1) * 1.1 + 0.05, 0)
			s.quad(p0 - side * t0, p1 - side * t1, p1 + side * t1, p0 + side * t0, Vector3.UP, Color.WHITE, Rect2(t0, -1, t1 - t0, 2), Vector2.ZERO)
	_mesh.sprinkler = _commit([[s, _mat.spray]])

static func _commit(parts: Array) -> ArrayMesh:
	var m := ArrayMesh.new()
	for p: Array in parts:
		if not p[0].i.is_empty():
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, p[0].arrays())
			m.surface_set_material(m.get_surface_count() - 1, p[1])
	return m

static func _simple(f: Callable) -> ArrayMesh:
	var w := HouseBatch.Surf.new()
	f.call(w)
	return _commit([[w, HouseKit.material("wall")]])

static func _limb(w: HouseBatch.Surf, a: Vector3, b: Vector3, r0: float, r1: float, col: Color, sides := 6, kind := 7) -> void:
	var d := (b - a).normalized()
	var x := d.cross(Vector3.FORWARD if absf(d.z) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(d)
	var k := Vector2(kind, 50)
	for j in sides:
		var a0 := TAU * j / sides
		var a1 := TAU * (j + 1) / sides
		var e0 := x * cos(a0) - z * sin(a0)
		var e1 := x * cos(a1) - z * sin(a1)
		w.quad(a + e0 * r0, a + e1 * r0, b + e1 * r1, b + e0 * r1, e0, col, Rect2(j * 0.2, a.y, 0.2, a.distance_to(b)), k)
		var s := w.n.size() - 4
		w.n[s + 1] = e1
		w.n[s + 2] = e1

static func _card(s: HouseBatch.Surf, c: Vector3, x: Vector3, u: Vector3, nn: Vector3, col: Color) -> void:
	s.quad(c - x - u, c + x - u, c + x + u, c - x + u, nn, col, Rect2(0, 1, 1, -1), Vector2.ZERO)

## A crown of leaf cards on an egg-shaped shell, with rounded normals, denser below the skyline.
static func _tree(h: float, tr: float, width: float, tall: float, cards: int, col: Color, sd: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = sd
	var s := HouseBatch.Surf.new()
	var w := HouseBatch.Surf.new()
	var bark := Color(0.38, 0.34, 0.30, 0.5)
	var c := Vector3(rng.randf_range(-0.2, 0.2), h * 0.72, rng.randf_range(-0.2, 0.2))
	var fork := Vector3(c.x * 0.4, h * 0.36, c.z * 0.4)
	_limb(w, Vector3(0, -0.4, 0), fork, tr, tr * 0.75, bark)
	for i in cards:
		var y := 1.0 - 2.0 * (i + 0.5) / cards
		var a := i * 2.39996
		var rr := sqrt(1.0 - y * y)
		var q := rng.randf_range(0.55, 1.0)
		var o := Vector3(cos(a) * rr * width * q, y * (tall + width * 0.25) * q + 0.1 * tall, sin(a) * rr * width * q)
		if i % 6 == 2:
			_limb(w, fork, c + o * 0.75, tr * 0.42, 0.03, bark, 4)
		var nn := (o.normalized() * 0.75 + Vector3(0, 0.75, 0)).normalized()
		# Cards face mostly sideways: a flat one seen edge-on is a spike.
		var yaw := a + rng.randf_range(-0.9, 0.9)
		var x := Vector3(-sin(yaw), rng.randf_range(-0.35, 0.35), cos(yaw)).normalized()
		var u := (Vector3.UP + Vector3(cos(yaw), 0, sin(yaw)) * rng.randf_range(-0.5, 0.5)).normalized()
		var z := width * rng.randf_range(0.27, 0.42)
		var k := lerpf(0.62, 1.12, clampf(o.y / tall * 0.5 + 0.5, 0, 1)) * rng.randf_range(0.9, 1.1)
		_card(s, c + o, x * z, u * z, nn, Color(minf(col.r * k, 1.0), minf(col.g * k, 1.0), minf(col.b * k, 1.0), 0.4))
	return _commit([[w, HouseKit.material("wall")], [s, _mat.leaves]])

static func _pine() -> ArrayMesh:
	var s := HouseBatch.Surf.new()
	var w := HouseBatch.Surf.new()
	_limb(w, Vector3(0, -0.5, 0), Vector3(0, 12.0, 0), 0.24, 0.05, Color(0.34, 0.26, 0.2, 0.5))
	var y := 2.6
	var i := 0
	while y < 12.4:
		var t := (y - 2.6) / 9.8
		var l := lerpf(2.9, 0.5, t)
		for j in 6:
			var a := i * 1.1 + TAU * j / 6.0
			var o := Vector3(cos(a), -0.12 - 0.3 * ((i + j) % 3), sin(a))
			var side := Vector3(-sin(a), 0, cos(a)) * l * 0.5
			var k := lerpf(0.6, 0.95, t)
			var b := Vector3(0, y, 0)
			s.quad(b - side, b + o * l - side, b + o * l + side, b + side, Vector3(o.x, 1.1, o.z).normalized(), Color(k, k, k, 0.3), Rect2(0, 0, 1, 1), Vector2.ZERO)
		y += lerpf(0.62, 0.40, t)
		i += 1
	return _commit([[w, HouseKit.material("wall")], [s, _mat.branch]])

static func _cypress() -> ArrayMesh:
	var s := HouseBatch.Surf.new()
	for i in 26:
		var t := (i + 0.5) / 26.0
		var r := 0.52 * sin(pow(1.0 - t, 0.75) * PI * 0.62 + 0.15)
		var a := i * 2.4
		var o := Vector3(cos(a), 0, sin(a))
		var k := 0.6 + 0.35 * t
		_card(s, o * r * 0.55 + Vector3(0, 0.4 + t * 5.8, 0), Vector3(-o.z, 0, o.x) * (r + 0.18), (Vector3.UP + o * 0.12).normalized() * 0.62, (o + Vector3(0, 0.35, 0)).normalized(), Color(k * 0.8, k, k * 0.85, 0.12))
	return _commit([[s, _mat.leaves]])

static func _shrub(col: Color) -> ArrayMesh:
	var s := HouseBatch.Surf.new()
	for i in 9:
		var a := i * 2.4
		var o := Vector3(cos(a), 0, sin(a))
		var up := 0.36 + 0.24 * (i % 3) * 0.5
		var k := 0.62 + 0.13 * (i % 3)
		_card(s, o * 0.26 + Vector3(0, up, 0), Vector3(-o.z, 0, o.x) * 0.52, (Vector3.UP + o * 0.5).normalized() * 0.46, (o + Vector3(0, 0.8, 0)).normalized(), Color(minf(col.r * k, 1), minf(col.g * k, 1), minf(col.b * k, 1), 0.06))
	return _commit([[s, _mat.leaves]])

static func _agave() -> ArrayMesh:
	var w := HouseBatch.Surf.new()
	for i in 16:
		var a := i * 2.4
		var o := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-o.z, 0, o.x) * 0.06
		var lift := 0.35 + 0.045 * i
		var tip := o * (0.75 - 0.03 * i) + Vector3(0, lift, 0)
		var m := o * 0.32 + Vector3(0, lift * 0.42, 0)
		var c := Color(0.42, 0.52, 0.42, 0.3)
		var nn := (Vector3.UP - o * 0.4).normalized()
		w.quad(side, -side, m - side, m + side, nn, c, Rect2(0, 0, 0.1, 0.4), Vector2(7, 50))
		w.tri(m + side, m - side, tip, nn, c, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2(7, 50))
		w.quad(-side, side, m + side, m - side, -nn, c, Rect2(0, 0, 0.1, 0.4), Vector2(7, 50))
		w.tri(m - side, m + side, tip, -nn, c, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2(7, 50))
	return _commit([[w, HouseKit.material("wall")]])

static func _palm(h: float, r: float, len: float, fronds: int, fan: bool) -> ArrayMesh:
	var s := HouseBatch.Surf.new()
	var w := HouseBatch.Surf.new()
	var bark := Color(0.50, 0.46, 0.41, 0.5)
	var seg := 4
	var bend := 0.0 if fan else h * 0.12
	var top := Vector3(bend, h, 0)
	for j in seg:
		var t0 := float(j) / seg
		var t1 := float(j + 1) / seg
		_limb(w, Vector3(bend * t0 * t0, h * t0 - (0.4 if j == 0 else 0.0), 0), Vector3(bend * t1 * t1, h * t1, 0), r * lerpf(1.25, 0.8, t0), r * lerpf(1.25, 0.8, t1), bark, 7, 17)
	if fan: # The dead skirt under the crown.
		for j in 12:
			var a := TAU * j / 12.0
			var o := Vector3(cos(a), 0, sin(a))
			var b := top - Vector3(0, 0.1, 0)
			var e := top + o * 0.75 - Vector3(0, 1.9, 0)
			var sd := Vector3(-o.z, 0, o.x) * 0.5
			s.quad(b - sd * 0.5, b + sd * 0.5, e + sd, e - sd, (o + Vector3(0, 0.2, 0)).normalized(), Color(0.50, 0.38, 0.24, 0.1), Rect2(0.15, -1, 0.7, 2), Vector2.ZERO)
	for i in fronds:
		var a := i * 2.39996
		var o := Vector3(cos(a), 0, sin(a))
		var lift := lerpf(1.25, -0.55, float(i) / fronds)
		var sd := Vector3(-o.z, 0, o.x) * len * (0.17 if not fan else 0.34)
		var p := top
		var dir := (o + Vector3(0, lift, 0)).normalized()
		var n := 4
		var k := lerpf(1.0, 0.6, float(i) / fronds)
		var col := Color(0.27 * k, 0.40 * k, 0.13 * k, 0.5)
		for q in n:
			var e := p + dir * len / n
			var nn := dir.cross(sd).normalized()
			if nn.y < 0.0:
				nn = -nn
			var drop := Vector3(0, -0.10 * len, 0)
			# Two halves folded along the rib.
			s.quad_uv(p, e, e + sd + drop, p + sd + drop, (nn + sd.normalized() * 0.4).normalized(), Color(col.r, col.g, col.b, 0.3 + 0.2 * q), Vector2(float(q) / n, 0), Vector2(float(q + 1) / n, 0), Vector2(float(q + 1) / n, 1), Vector2(float(q) / n, 1), Vector2.ZERO)
			s.quad_uv(e, p, p - sd + drop, e - sd + drop, (nn - sd.normalized() * 0.4).normalized(), Color(col.r, col.g, col.b, 0.3 + 0.2 * q), Vector2(float(q + 1) / n, 0), Vector2(float(q) / n, 0), Vector2(float(q) / n, -1), Vector2(float(q + 1) / n, -1), Vector2.ZERO)
			p = e
			dir = (dir + Vector3(0, -0.36, 0)).normalized()
	return _commit([[w, HouseKit.material("wall")], [s, _mat.frond]])
