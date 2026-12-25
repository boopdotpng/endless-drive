class_name RouteRoad
## Builds one stretch of road on a worker thread: pavement, shoulders, rails, posts, bridges, collision.

const LEN := 96               ## Stations per chunk (288 m).
const UV_WRAP := 16           ## Chunks before the along-road texture coordinate restarts.
const STEEL := Color(0.42, 0.44, 0.46, 0.4)
const DARK := Color(0.06, 0.06, 0.07, 0.5)
const TEAL := Color(0.1, 0.9, 1.0, 0.55)
const AMBER := Color(1.0, 0.42, 0.06, 0.55)
const PINK := Color(1.0, 0.04, 0.3, 0.5)

class Chunk extends RefCounted:
	var id := 0
	var ox := 0                       ## Map origin, multiples of 128 m.
	var oz := 0
	var near: ArrayMesh
	var far: ArrayMesh
	var faces := PackedVector3Array()
	var lamps: Array[Transform3D] = []
	var lamp_colors: Array[Color] = []
	var signs: Array = []             ## [Transform3D, sign dictionary]
	var node: Node3D
	var body: StaticBody3D

static func chunk_count(d: RouteData) -> int:
	return ceili((d.count - 1) / float(LEN))

static func build(d: RouteData, id: int, mats: Dictionary) -> Chunk:
	var k := Chunk.new()
	k.id = id
	var a := id * LEN
	var b := mini(a + LEN, d.count - 1)
	var mid := (a + b) / 2
	k.ox = roundi(d.x(mid) / 128.0) * 128
	k.oz = roundi(d.z(mid) / 128.0) * 128
	k.near = ArrayMesh.new()
	k.far = ArrayMesh.new()
	_surface(d, k, a, b, 1, k.near, mats, true)
	_surface(d, k, a, b, 4, k.far, mats, false)
	var solid := RouteMesh.new()
	solid.washing = true
	var glow := RouteMesh.new()
	_rails(d, k, a, b, solid, glow)
	_lamps(d, k, a, b, solid, glow)
	for br: Dictionary in d.meta.bridges:
		if br.a < b and br.b > a:
			RouteBridge.build(d, k, br, a, b, solid, glow)
	if a == 0:
		_circle(d, k, d.meta.pads[0], 0, -1.0, mats, solid, glow)
	if b == d.count - 1:
		_circle(d, k, d.meta.pads[1], b, 1.0, mats, solid, glow)
	solid.add_to(k.near, mats.concrete)
	glow.add_to(k.near, mats.glow)
	var far_solid := RouteMesh.new()
	far_solid.washing = true
	for br: Dictionary in d.meta.bridges:
		if br.a < b and br.b > a:
			RouteBridge.build(d, k, br, a, b, far_solid, null)
	far_solid.add_to(k.far, mats.concrete)
	return k

static func up_of(t: Vector3, r: Vector3) -> Vector3:
	return r.cross(t).normalized()

static func _surface(d: RouteData, k: Chunk, a: int, b: int, stride: int, mesh: ArrayMesh, mats: Dictionary, near: bool) -> void:
	var s0 := (k.id / UV_WRAP) * UV_WRAP * LEN
	var hw := d.half
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var t := PackedVector2Array()
	var t2 := PackedVector2Array()
	var c := PackedColorArray()
	var sv := [PackedVector3Array(), PackedVector3Array()]
	var sn := [PackedVector3Array(), PackedVector3Array()]
	var st := [PackedVector2Array(), PackedVector2Array()]
	var sc := [PackedColorArray(), PackedColorArray()]
	var gaps := {}
	var row := 0
	var i := a
	var along := Vector2(hw, 2.0)
	while true:
		var p := d.rel(i, k.ox, k.oz)
		var r := d.right(i)
		var u := up_of(d.tangent(i), r)
		var s := (i - s0) * d.step
		for x: float in [-hw, 0.0, hw]:
			v.append(p + r * x)
			n.append(u)
			t.append(Vector2(x, s))
			t2.append(along)
			c.append(Color(0, 0, 0))
		var flat := Vector3(r.x, 0, r.z)
		for q in 2:
			var side := -1.0 if q == 0 else 1.0
			var w := d.shoulder(i, int(side))
			var e := p + r * (hw * side)
			var o := e + r * (w * side) - u * 0.06
			var skirt := 0.55 if near else 2.5
			var pts := [e, o, o + flat * side * skirt * 1.1 - Vector3.UP * skirt, o + flat * side * skirt * 1.8 - Vector3.UP * (2.6 if near else 9.0)]
			var nn := [u, u, (u + flat * side).normalized(), (u + flat * side).normalized()]
			if q == 0:
				pts.reverse()
				nn.reverse()
			for m in 4:
				sv[q].append(pts[m])
				sn[q].append(nn[m])
				st[q].append(Vector2.ZERO)
				sc[q].append(Color(0.2, 1.0, 0.0))
		if near and i < b and d.is_bridge(i) and d.is_bridge(i + 1):
			gaps[row] = true
		if not near and i < b and d.is_bridge(i) and d.is_bridge(mini(i + stride, b)):
			gaps[row] = true
		row += 1
		if i == b:
			break
		i = mini(i + stride, b)
	RouteMesh.ribbon(mesh, mats.road, 3, v, n, t, t2, c)
	for q in 2:
		RouteMesh.ribbon(mesh, mats.gravel, 4, sv[q], sn[q], st[q], st[q], sc[q], gaps)
	if not near:
		return
	# Collision: the same triangles, plus the upper skirt so wheels roll off softly.
	var f := k.faces
	for j in row - 1:
		for m in 2:
			var o := j * 3 + m
			f.append_array([v[o], v[o + 3], v[o + 4], v[o], v[o + 4], v[o + 1]])
		if gaps.has(j):
			continue
		for q in 2:
			for m in 3:
				var o := j * 4 + m
				f.append_array([sv[q][o], sv[q][o + 4], sv[q][o + 5], sv[q][o], sv[q][o + 5], sv[q][o + 1]])
	# A second sheet 3 mm down with its joints elsewhere: a ray that slips exactly between two triangles lands here.
	var back := PackedVector3Array()
	for j in range(maxi(a, 1) - 1, mini(b, d.count - 2) + 2):
		var q := mini(j + 1, d.count - 1)
		var p := (d.rel(j, k.ox, k.oz) + d.rel(q, k.ox, k.oz)) * 0.5 - Vector3.UP * 0.003
		var r := (d.right(j) + d.right(q)) * 0.5
		var wl := hw + d.shoulder(j, -1) * 0.8
		var wr := hw + d.shoulder(j, 1) * 0.8
		var dip := Vector3.UP * 0.06
		var pts: Array[Vector3] = [p - r * wl - dip, p - r * hw, p + r * hw * 0.37, p + r * hw, p + r * wr - dip]
		if j == 0 or j == d.count - 1:           # reach under the turning circle
			var on := d.tangent(j) * (-1.5 if j == 0 else 1.5)
			for x in pts:
				back.append(x + on)
			if j > 0:
				continue
		for x in pts:
			back.append(x)
	for j in range(0, back.size() - 5, 5):
		for m in 4:
			var o := j + m
			f.append_array([back[o], back[o + 5], back[o + 6], back[o], back[o + 6], back[o + 1]])
	k.faces = f

static func wall(k: Chunk, p: Vector3, q: Vector3, lo: float, hi: float) -> void:
	var l := Vector3.UP * lo
	var u := Vector3.UP * hi
	k.faces.append_array([p + l, p + u, q + u, p + l, q + u, q + l])

static func _rails(d: RouteData, k: Chunk, a: int, b: int, solid: RouteMesh, glow: RouteMesh) -> void:
	for side: int in [-1, 1]:
		var bit := 1 if side < 0 else 2
		for i in range(a, b):
			var on := d.flags[i] & bit != 0
			var r0 := d.right(i)
			var p0 := d.rel(i, k.ox, k.oz) + r0 * side * (d.half + d.shoulder(i, side) - 0.2)
			var f0 := d.tangent(i)
			var flat := Vector3(r0.x, 0, r0.z)
			if on and d.flags[i + 1] & bit != 0:
				var p1 := d.rel(i + 1, k.ox, k.oz) + d.right(i + 1) * side * (d.half + d.shoulder(i + 1, side) - 0.2)
				# Rail ends dive into the ground.
				var h0 := 0.62 if i > 0 and d.flags[i - 1] & bit != 0 else -0.1
				var h1 := 0.62 if d.flags[mini(i + 2, d.count - 1)] & bit != 0 else -0.1
				_wbeam(solid, p0 + Vector3.UP * h0, p1 + Vector3.UP * h1, -flat * side)
				wall(k, p0, p1, -0.4, minf(h0, h1) + 0.35)
				if i % 2 == 0:
					solid.post(p0 + flat * side * 0.12 - Vector3.UP * 0.5, 1.16, flat * 0.05, f0 * 0.07, Color(0.2, 0.15, 0.11, 0.9))
				if i % 4 == 0 and h0 > 0.0:
					_reflector(glow, p0 + Vector3.UP * 0.84 - flat * side * 0.02, flat, f0, TEAL if side > 0 else AMBER)
			elif not on and not d.is_bridge(i) and i % 8 == 0 and i > 12 and i < d.count - 12:
				var e := p0 + flat * side * 0.1
				solid.post(e - Vector3.UP * 0.3, 1.2, flat * 0.045, f0 * 0.025, Color(0.7, 0.7, 0.68, 0.6))
				_reflector(glow, e + Vector3.UP * 0.8, flat, f0, TEAL if side > 0 else AMBER)

static func _reflector(glow: RouteMesh, p: Vector3, r: Vector3, f: Vector3, col: Color) -> void:
	glow.post(p, 0.14, r * 0.05, f * 0.04, col)

## Steel W-beam, facing the road along "in".
static func _wbeam(m: RouteMesh, p: Vector3, q: Vector3, inward: Vector3) -> void:
	var prof: Array[Vector2] = [Vector2(0.0, -0.16), Vector2(0.07, -0.08), Vector2(0.01, 0.0), Vector2(0.07, 0.08), Vector2(0.0, 0.16)]
	var flip := (q - p).cross(Vector3.UP).dot(inward) < 0.0
	for i in 4:
		var a := inward * prof[i].x + Vector3.UP * prof[i].y
		var b := inward * prof[i + 1].x + Vector3.UP * prof[i + 1].y
		if flip:
			m.quad(p + a, p + b, q + b, q + a, STEEL)
			m.quad(p + a, q + a, q + b, p + b, STEEL * Color(0.6, 0.6, 0.6, 1.0))
		else:
			m.quad(p + a, q + a, q + b, p + b, STEEL)
			m.quad(p + a, p + b, q + b, q + a, STEEL * Color(0.6, 0.6, 0.6, 1.0))

static func _lamp(k: Chunk, solid: RouteMesh, glow: RouteMesh, base: Vector3, inward: Vector3, f: Vector3, col: Color) -> void:
	solid.post(base - Vector3.UP * 2.5, 9.5, inward * 0.07, f * 0.07, DARK)
	var top := base + Vector3.UP * 6.95
	solid.beam(top, top + inward * 2.6 + Vector3.UP * 0.35, f * 0.05, Vector3.UP * 0.05, DARK)
	var head := top + inward * 2.6 + Vector3.UP * 0.33
	solid.beam(head - inward * 0.5, head + inward * 0.5, f * 0.16, Vector3.UP * 0.06, DARK)
	var e := Color(col.r, col.g, col.b, 1.2)
	glow.beam(head - inward * 0.42 - Vector3.UP * 0.075, head + inward * 0.42 - Vector3.UP * 0.075, f * 0.11, Vector3.UP * 0.02, e)
	glow.beam(base + inward * 0.075 + Vector3.UP * 0.5, base + inward * 0.075 + Vector3.UP * 6.4, f * 0.02, inward * 0.012, Color(col.r, col.g, col.b, 0.35))
	k.lamps.append(Transform3D(Basis.IDENTITY, head - Vector3.UP * 0.2))
	k.lamp_colors.append(col)

static func _lamps(d: RouteData, k: Chunk, a: int, b: int, solid: RouteMesh, glow: RouteMesh) -> void:
	var at := func(i: int, side: int, extra: float) -> Array:
		var r := d.right(i)
		var flat := Vector3(r.x, 0, r.z) * side
		var f := d.tangent(i)
		return [d.rel(i, k.ox, k.oz) + r * side * (d.half + d.shoulder(i, side) + extra), -flat, Vector3(f.x, 0, f.z).normalized()]
	for s: Dictionary in d.meta.signs:
		var i := int(s.i)
		var col := Color(s.color)
		if i >= a and i < b:
			var q: Array = at.call(i, int(s.side), 1.2)
			k.signs.append([Transform3D(Basis(q[1], Vector3.UP, (q[1] as Vector3).cross(Vector3.UP)), q[0]), s])
		var n := int(s.get("lamps", 2))
		for m in n:
			var j := i + int((m - (n - 1) * 0.5) * 13.0)
			if j >= a and j < b and not d.is_bridge(j):
				var side := int(s.side) * (1 if m % 2 == 0 else -1)
				var q: Array = at.call(j, side, 0.7)
				_lamp(k, solid, glow, q[0], q[1], q[2], Color(1.0, 0.62, 0.3) if m % 3 != 1 else col.lerp(Color.WHITE, 0.15))
	for p: float in d.meta.pullouts:
		var i := int(p)
		if i < a or i >= b or i % 3 == 0:
			continue
		var side := 1 if d.sh_r[i] > d.sh_l[i] else -1
		var q: Array = at.call(i, side, 0.4)
		_lamp(k, solid, glow, q[0], q[1], q[2], [Color(0.25, 0.85, 1.0), Color(1.0, 0.62, 0.3), Color(1.0, 0.25, 0.6)][i % 3])

## Turning circle at an end of the route: flat pavement with a planted island.
static func _circle(d: RouteData, k: Chunk, pad: Dictionary, i: int, sgn: float, mats: Dictionary, solid: RouteMesh, glow: RouteMesh) -> void:
	var c := Vector3(pad.x - k.ox, pad.y, pad.z - k.oz)
	var f := d.tangent(i) * sgn
	f = Vector3(f.x, 0, f.z).normalized()
	var r := f.cross(Vector3.UP)
	var rad: float = pad.r
	var open := asin(d.half / rad)          # half angle of the mouth, which stays a straight edge
	var m := RouteMesh.new()
	m.use_uv2 = true
	var rim := RouteMesh.new()
	var n := 64
	var pt := func(ang: float, q: float) -> Vector3:
		return c + (-f * cos(ang) + r * sin(ang)) * q
	var inner := 8.0
	var up := Vector3.UP
	var mark := Color(0, 1, 0)
	for j in n:
		var a0 := open + (TAU - 2.0 * open) * j / n
		var a1 := open + (TAU - 2.0 * open) * (j + 1) / n
		var p0: Vector3 = pt.call(a0, rad)
		var p1: Vector3 = pt.call(a1, rad)
		m.quad(pt.call(a0, inner - 0.5), pt.call(a1, inner - 0.5), p1, p0, mark)
		var d0 := (p0 - c).normalized()
		var d1 := (p1 - c).normalized()
		rim.quad(p0, p1, p1 + d1 * 1.6 - up * 0.1, p0 + d0 * 1.6 - up * 0.1, Color(0.2, 1, 0))
		rim.quad(p0 + d0 * 1.6 - up * 0.1, p1 + d1 * 1.6 - up * 0.1, p1 + d1 * 3.5 - up * 2.5, p0 + d0 * 3.5 - up * 2.5, Color(0.2, 1, 0))
		if j % 4 == 2:
			_reflector(glow, p0 + d0 * 1.9 + up * 0.7, d0.cross(up), d0, TEAL)
			solid.post(p0 + d0 * 1.9 - up * 0.3, 1.0, d0.cross(up) * 0.045, d0 * 0.025, Color(0.7, 0.7, 0.68, 0.6))
	# The slice between the ribbon's end and the circle.
	m.quad(pt.call(TAU - open, inner - 0.5), pt.call(TAU + open, inner - 0.5), pt.call(open, rad), pt.call(-open, rad), mark)
	for q in 24:
		var a0 := TAU * q / 24.0
		var a1 := TAU * (q + 1) / 24.0
		var k0: Vector3 = pt.call(a0, inner + 0.05)
		var k1: Vector3 = pt.call(a1, inner + 0.05)
		solid.quad(k0 + up * 0.18, k1 + up * 0.18, k1 - up * 0.2, k0 - up * 0.2, Color(0.5, 0.5, 0.48, 0.8))
		rim.tri(c + up * 1.1, k1 + up * 0.18, k0 + up * 0.18, Color(0.45, 0.1, 0))
	# Neon hoop on the island.
	for q in 40:
		var a0 := TAU * q / 40.0
		var a1 := TAU * (q + 1) / 40.0
		var h0 := c + up * 5.2 + (r * cos(a0) + up * sin(a0)) * 3.6
		var h1 := c + up * 5.2 + (r * cos(a1) + up * sin(a1)) * 3.6
		var w := (h0 - c - up * 5.2).normalized()
		solid.beam(h0, h1, f * 0.16, w * 0.12, DARK, false)
		glow.beam(h0 - w * 0.14, h1 - w * 0.14, f * 0.06, w * 0.04, Color(PINK, 0.9) if q % 20 < 10 else Color(TEAL, 0.9), false)
	for p in m.v:
		m.uv2.append(Vector2(rad, 2))
	for q in m.v.size():
		var e := m.v[q] - c
		m.uv[q] = Vector2(e.dot(r), e.dot(f))
	# Quads above are wound for either hand; make every pavement triangle face up.
	_face_up(m)
	_face_up(rim)
	m.add_to(k.near, mats.road)
	rim.add_to(k.near, mats.gravel)
	k.faces.append_array(m.v)
	k.faces.append_array(rim.v)
	for q in 24:
		var k0: Vector3 = pt.call(TAU * q / 24.0, inner + 0.05)
		var k1: Vector3 = pt.call(TAU * (q + 1) / 24.0, inner + 0.05)
		wall(k, k0, k1, -0.2, 0.18)
	for q in 3:
		var ang := PI * (0.5 + 0.5 * q)
		var e: Vector3 = pt.call(ang, rad + 2.2)
		_lamp(k, solid, glow, e, (c - e).normalized(), (c - e).normalized().cross(up), [Color(0.25, 0.85, 1.0), Color(1.0, 0.3, 0.6), Color(1.0, 0.62, 0.3)][q])

static func _face_up(m: RouteMesh) -> void:
	for t in range(0, m.v.size(), 3):
		if m.n[t].y < 0.0:
			var p := m.v[t + 1]
			m.v[t + 1] = m.v[t + 2]
			m.v[t + 2] = p
			var q := m.uv[t + 1]
			m.uv[t + 1] = m.uv[t + 2]
			m.uv[t + 2] = q
			for i in 3:
				m.n[t + i] = -m.n[t + i]
