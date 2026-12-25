class_name MountainTrees
## Tree, shrub and fern meshes for the mountain kit, made once from the foliage atlas.
## Card kinds: 0..2 hardwoods, 3 spruce, 4 fir, 5 white pine. All stand 18 m at scale 1 except the understory.

const HARDWOODS := 3
const KINDS := 6
const CELL := Vector2(0.25, 0.5)

static var near: Array[ArrayMesh] = []       ## By kind.
static var rhododendron: ArrayMesh
static var fern: ArrayMesh
static var sapling: ArrayMesh
static var card: QuadMesh

class B extends RefCounted:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var t := PackedVector2Array()
	var t2 := PackedVector2Array()
	var kind := 0.0

	func quad(o: Vector3, x: Vector3, y: Vector3, cell: Vector2, col: Color, centre: Vector3, squash := 1.0) -> void:
		var p := [o - x + y, o + x + y, o + x - y, o - x - y]
		var u := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		for i: int in [0, 1, 2, 0, 2, 3]:
			v.append(p[i])
			var d: Vector3 = p[i] - centre
			n.append(Vector3(d.x, d.y * squash + 1.2, d.z).normalized())
			c.append(col)
			t.append((cell + u[i] * 0.985 + Vector2(0.0075, 0.0075)) * CELL)
			t2.append(Vector2(kind, 0))

	func tube(a: Vector3, b: Vector3, r0: float, r1: float, sides: int, shade0 := 1.0, shade1 := 1.0, v0 := 0.0) -> void:
		var f := (b - a).normalized()
		var x := f.cross(Vector3.FORWARD if absf(f.z) < 0.8 else Vector3.RIGHT).normalized()
		var y := f.cross(x)
		var len := a.distance_to(b)
		for i in sides:
			var q0 := TAU * i / sides
			var q1 := TAU * (i + 1) / sides
			var d0 := x * cos(q0) + y * sin(q0)
			var d1 := x * cos(q1) + y * sin(q1)
			var p := [a + d0 * r0, b + d0 * r1, b + d1 * r1, a + d1 * r0]
			var nn := [d0, d0, d1, d1]
			var uv := [Vector2(q0 * r0, v0), Vector2(q0 * r0, v0 + len), Vector2(q1 * r0, v0 + len), Vector2(q1 * r0, v0)]
			for k: int in [0, 2, 1, 0, 3, 2]:
				v.append(p[k])
				n.append(nn[k])
				var s := shade0 if k == 0 or k == 3 else shade1
				c.append(Color(s, 0, 0, 0))
				t.append(uv[k])
				t2.append(Vector2.ZERO)

	func mesh(mat: Material) -> ArrayMesh:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_TEX_UV] = t
		arr[Mesh.ARRAY_TEX_UV2] = t2
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		m.surface_set_material(0, mat)
		return m

static func prepare(kit: MountainKit) -> void:
	if not near.is_empty() and near[0].surface_get_material(0) == kit.tree:
		return
	near = [_hardwood(kit.tree, 21, 0, 5.1, 0.30), _hardwood(kit.tree, 34, 1, 4.1, 0.21), _hardwood(kit.tree, 47, 2, 4.7, 0.26),
		_spruce(kit.tree, 5, 3.9, 1.0), _spruce(kit.tree, 8, 3.0, 0.7), _pine(kit.tree, 13)]
	rhododendron = _rhodo(kit.tree)
	fern = _fern(kit.tree)
	sapling = _sapling(kit.tree)
	card = QuadMesh.new()
	card.size = Vector2(13.0, 19.5)
	card.center_offset = Vector3(0, 9.75, 0)
	card.material = kit.card

## Oak, birch and maple shapes: a trunk that forks, limbs that rise, leaf clusters round the limb ends.
static func _hardwood(mat: Material, seed: int, leaf: int, spread: float, girth: float) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var b := B.new()
	var h := 18.0
	var bole := h * rng.randf_range(0.20, 0.27)
	var lean := Vector3(rng.randf_range(-0.6, 0.6), 0, rng.randf_range(-0.6, 0.6))
	var p0 := Vector3(0, -1.2, 0)
	var p1 := Vector3(0, bole, 0) + lean * 0.5
	var p2 := Vector3(0, h * 0.68, 0) + lean
	var p3 := Vector3(0, h * 0.86, 0) + lean * 1.2
	b.tube(p0, Vector3(0, 0.7, 0), girth * 1.7, girth * 1.05, 7, 0.5, 0.75, -1.2)
	b.tube(Vector3(0, 0.7, 0), p1, girth * 1.05, girth * 0.82, 7, 0.75, 0.75, 0.7)
	b.tube(p1, p2, girth * 0.82, girth * 0.42, 6, 0.75, 0.55, bole)
	b.tube(p2, p3, girth * 0.42, 0.05, 4, 0.55, 0.8)
	var centre := Vector3(0, h * 0.5, 0) + lean
	var tips: Array[Vector3] = [p3]
	var limbs := 11
	for i in limbs:
		var t := float(i) / (limbs - 1)
		var from := p1.lerp(p2, t * 0.95)
		var a := i * 2.4 + rng.randf() * 0.6
		var len := spread * lerpf(1.0, 0.58, t) * rng.randf_range(0.8, 1.05)
		var out := Vector3(cos(a), 0, sin(a))
		var knee := from + out * len * 0.5 + Vector3.UP * len * rng.randf_range(0.2, 0.38)
		var tip := from + out * len * 0.92 + Vector3.UP * len * rng.randf_range(0.5, 0.85)
		var r := girth * lerpf(0.42, 0.24, t)
		b.tube(from, knee, r, r * 0.6, 4, 0.55, 0.65)
		b.tube(knee, tip, r * 0.6, 0.035, 3, 0.65, 0.85)
		tips.append(tip)
		tips.append(knee + Vector3(rng.randf_range(-1.2, 1.2), rng.randf_range(0.4, 1.6), rng.randf_range(-1.2, 1.2)))
	# Short shoots fill the leader, or the top cluster would float.
	for i in 5:
		var from := p2.lerp(p3, i / 5.0)
		var a := i * 2.4 + 1.0
		var tip := from + Vector3(cos(a), 0.75, sin(a)) * spread * lerpf(0.42, 0.2, i / 5.0)
		b.tube(from, tip, 0.05, 0.02, 3, 0.7, 0.85)
		tips.append(tip)
	for q in tips:
		var out := (q - centre)
		out.y *= 0.4
		out = out.normalized()
		var shade := func(p: Vector3) -> float:
			var r2 := Vector2(p.x - lean.x, p.z - lean.z).length() / spread
			return clampf(0.42 + 0.34 * (p.y - bole) / (h - bole) + 0.34 * r2, 0.35, 1.05)
		# Twigs show in winter and through gaps.
		for k in 2:
			var a := rng.randf() * PI
			var s := rng.randf_range(1.5, 2.1)
			b.quad(q + out * 0.4 + Vector3.UP * 0.5, Vector3(cos(a), 0, sin(a)) * s, (Vector3.UP + out * 0.5).normalized() * s * 0.8, Vector2(3, 0), Color(0.9, 0, 0.5, 0.5), centre)
		for k in 6:
			var o := Vector3(clampf(rng.randfn(0, 1), -1.4, 1.4), clampf(rng.randfn(0, 0.8), -1.3, 1.1), clampf(rng.randfn(0, 1), -1.4, 1.4)) * 1.05
			var p := q + o + out * 0.5
			var a := rng.randf() * TAU
			var s := rng.randf_range(1.35, 2.05)
			var x := Vector3(cos(a), rng.randf_range(-0.25, 0.25), sin(a)).normalized()
			var up := (Vector3.UP * rng.randf_range(0.2, 1.0) + Vector3(-sin(a), 0, cos(a)) * rng.randf_range(-1.0, 1.0)).normalized()
			b.quad(p, x * s, up * s, Vector2(leaf, 0), Color(shade.call(p), rng.randf(), 1, 0.7), centre)
	return b.mesh(mat)

## Red spruce and fir: whorls of drooping sprays round a straight stem.
static func _spruce(mat: Material, seed: int, width: float, droop: float) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var b := B.new()
	var h := 18.0
	b.tube(Vector3(0, -1, 0), Vector3(0, 6, 0), 0.34, 0.22, 6, 0.5, 0.45, -1)
	b.tube(Vector3(0, 6, 0), Vector3(0, h, 0), 0.22, 0.02, 4, 0.45, 0.8, 6)
	b.kind = 1.0
	var y := 1.6
	while y < h - 0.6:
		var t := (y - 1.6) / (h - 1.6)
		var l := width * pow(1.0 - t, 0.8) * (1.0 if t > 0.12 else 0.75) + 0.35
		var n := 7 if t < 0.6 else 6 if t < 0.85 else 5
		var turn := rng.randf() * TAU
		for i in n:
			var a := turn + TAU * i / n + rng.randf_range(-0.25, 0.25)
			var o := Vector3(cos(a), 0, sin(a))
			var s := Vector3(-o.z, 0, o.x)
			var len := l * rng.randf_range(0.8, 1.12)
			var dir := (o + Vector3.UP * lerpf(-0.32 * droop, 0.45, t * t)).normalized()
			# The spray's base is the left edge of its cell, so it runs along "dir".
			b.quad(Vector3(0, y, 0) + dir * len * 0.5, dir * len * 0.52, s.rotated(dir, rng.randf_range(-0.8, 0.8)) * len * 0.62, Vector2(0, 1), Color(lerpf(0.5, 1.0, t), rng.randf(), 1, 0.12 + 0.4 * t), Vector3(0, y - 1.5, 0), 0.7)
		y += lerpf(0.68, 0.36, t)
	return b.mesh(mat)

## White pine: tall, open, layered shelves of needles.
static func _pine(mat: Material, seed: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var b := B.new()
	var h := 18.0
	b.tube(Vector3(0, -1, 0), Vector3(0, 9, 0), 0.4, 0.26, 6, 0.6, 0.6, -1)
	b.tube(Vector3(0, 9, 0), Vector3(0, h - 0.6, 0), 0.26, 0.04, 4, 0.6, 0.8, 9)
	b.kind = 1.0
	var y := 5.5
	while y < h:
		var t := (y - 5.5) / (h - 5.5)
		var l := 4.4 * (1.0 - t * 0.72) * rng.randf_range(0.7, 1.1)
		var turn := rng.randf() * TAU
		for i in 5:
			var a := turn + TAU * i / 5.0 + rng.randf_range(-0.3, 0.3)
			var o := Vector3(cos(a), 0.16 + 0.3 * t, sin(a)).normalized()
			var s := Vector3(-sin(a), 0, cos(a))
			for k in 2:
				var c := Vector3(0, y, 0) + o * l * (0.42 + 0.38 * k)
				b.quad(c, o * l * 0.38, s.rotated(o, rng.randf_range(-0.5, 0.5)) * l * 0.46, Vector2(0, 1), Color(lerpf(0.6, 1.0, t), rng.randf(), 1, 0.3), Vector3(0, y - 2, 0), 0.7)
		y += rng.randf_range(0.75, 1.1)
	return b.mesh(mat)

static func _rhodo(mat: Material) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var b := B.new()
	b.kind = 2.0
	for i in 13:
		var a := i * 2.4
		var r := sqrt(i / 13.0) * 1.35
		var o := Vector3(cos(a) * r, 0.75 + (1.0 - r / 1.6) * 1.15 + rng.randf_range(-0.15, 0.15), sin(a) * r)
		var yaw := rng.randf() * TAU
		var x := Vector3(cos(yaw), 0, sin(yaw))
		var up := (Vector3.UP * 0.9 + Vector3(o.x, 0, o.z) * 0.5 + Vector3(-x.z, 0, x.x) * rng.randf_range(-0.6, 0.6)).normalized()
		b.quad(o, x * 0.95, up.cross(x).cross(x).normalized() * -0.8 if i % 3 == 0 else up * 0.8, Vector2(1, 1), Color(clampf(0.4 + o.y * 0.3, 0.4, 1.0), rng.randf(), 1, 0.08), Vector3(0, 0.3, 0))
	return b.mesh(mat)

static func _fern(mat: Material) -> ArrayMesh:
	var b := B.new()
	b.kind = 3.0
	for i in 3:
		var a := PI * i / 3.0 + 0.3
		b.quad(Vector3(-sin(a) * 0.12, 0.24, cos(a) * 0.12), Vector3(cos(a), 0, sin(a)) * 0.36, Vector3(-sin(a) * 0.7, 1, cos(a) * 0.7).normalized() * 0.32, Vector2(2, 1), Color(0.85, 0.5, 1, 0.1), Vector3(0, -0.4, 0))
	return b.mesh(mat)

## Young growth and dogwood along the forest edge, so trunks do not stand bare to the road.
static func _sapling(mat: Material) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var b := B.new()
	b.tube(Vector3(0, -0.4, 0), Vector3(0.2, 3.6, 0.1), 0.06, 0.015, 3, 0.7, 0.8)
	for i in 12:
		var a := i * 2.4
		var t := i / 11.0
		var o := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.3, 1.2) * (1.15 - t) + Vector3(0, 0.9 + t * 3.0, 0)
		var x := Vector3(cos(a * 1.7), rng.randf_range(-0.2, 0.2), sin(a * 1.7)).normalized()
		b.quad(o, x * 0.85, (Vector3.UP + Vector3(-x.z, 0, x.x) * rng.randf_range(-0.8, 0.8)).normalized() * 0.85, Vector2(1 if i % 2 else 3 if i % 5 == 0 else 2, 0), Color(0.6 + 0.4 * t, rng.randf(), 0.5 if i % 2 == 0 and i % 5 == 0 else 1.0, 0.35), Vector3(0, 1.4, 0))
	return b.mesh(mat)
