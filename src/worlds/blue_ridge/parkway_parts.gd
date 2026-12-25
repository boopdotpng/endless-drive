class_name ParkwayParts
## Parkway structures for one road chunk, built on a worker thread: guard walls, split rail, bridges, viaduct, tunnels.

const MASONRY := Color(1, 1, 1, 0.0)
const COPING := Color(1.12, 1.1, 1.06, 0.0)
const CONCRETE := Color(1, 1, 1, 0.25)
const TIMBER := Color(1, 1, 1, 0.5)
const LINING := Color(1, 1, 1, 0.75)
const BORE := 4.62                     ## Half width of a tunnel.
const SPRING := 3.3                    ## Height where the vault starts.
const CROWN := 5.75
const HEAD_W := 8.9                    ## Portal wall half width.
const HEAD_H := 8.5

## Mesh collector with UVs in metres.
class M extends RefCounted:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var t := PackedVector2Array()
	var t2 := PackedVector2Array()     ## Optional; shorter than v means zero for the rest.

	## Corners in order round the face. Its normal follows (p1-p0) x (p3-p0); "out" flips it when needed.
	func quad(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, out: Vector3, col: Color, uv: Rect2) -> void:
		var nn := (p2 - p0).cross(p3 - p1)
		if nn.length_squared() < 1e-10:
			return
		nn = nn.normalized()
		var a := [p0, p1, p2, p3]
		var u := [uv.position, Vector2(uv.end.x, uv.position.y), uv.end, Vector2(uv.position.x, uv.end.y)]
		var order := [0, 1, 2, 0, 2, 3]
		if nn.dot(out) > 0.0:
			order = [0, 2, 1, 0, 3, 2]         # Godot's front face is clockwise
		else:
			nn = -nn
		for i: int in order:
			v.append(a[i])
			n.append(nn)
			c.append(col)
			t.append(u[i])

	## Box from p to q with half size r sideways and heights lo..hi above the line.
	func bar(p: Vector3, q: Vector3, r0: Vector3, r1: Vector3, lo: float, hi: float, col: Color, s: float, caps := false) -> void:
		var L := p.distance_to(q)
		var l := Vector3.UP * lo
		var h := Vector3.UP * hi
		var w := r0.length() * 2.0
		quad(p + r0 + l, q + r1 + l, q + r1 + h, p + r0 + h, r0, col, Rect2(s, -lo, L, lo - hi))
		quad(p - r0 + l, q - r1 + l, q - r1 + h, p - r0 + h, -r0, col, Rect2(s, -lo, L, lo - hi))
		quad(p - r0 + h, q - r1 + h, q + r1 + h, p + r0 + h, Vector3.UP, col, Rect2(s, 0, L, w))
		quad(p - r0 + l, q - r1 + l, q + r1 + l, p + r0 + l, Vector3.DOWN, col, Rect2(s, 0, L, w))
		if caps:
			var f := (q - p).normalized()
			quad(p - r0 + l, p + r0 + l, p + r0 + h, p - r0 + h, -f, col, Rect2(0, -lo, w, lo - hi))
			quad(q - r1 + l, q + r1 + l, q + r1 + h, q - r1 + h, f, col, Rect2(0, -lo, w, lo - hi))

	func post(p: Vector3, h: float, r: Vector3, f: Vector3, col: Color) -> void:
		bar(p - f, p + f, r, r, 0.0, h, col, p.x + p.z, true)

	func add_to(mesh: ArrayMesh, mat: Material) -> void:
		if v.is_empty():
			return
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_TEX_UV] = t
		t2.resize(v.size())
		arr[Mesh.ARRAY_TEX_UV2] = t2
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)

class F extends RefCounted:            ## Road frame at a station.
	var p: Vector3
	var r: Vector3                     ## Right, banked.
	var flat: Vector3
	var t: Vector3
	func at(x: float, y: float) -> Vector3:
		return p + r * x + Vector3.UP * y

static func frame(d: RouteData, k: RouteRoad.Chunk, i: int) -> F:
	var f := F.new()
	i = clampi(i, 0, d.count - 1)
	f.p = d.rel(i, k.ox, k.oz)
	f.r = d.right(i)
	f.flat = Vector3(f.r.x, 0, f.r.z).normalized()
	f.t = d.tangent(i)
	return f

static func mix(a: F, b: F, u: float) -> F:
	var f := F.new()
	f.p = a.p.lerp(b.p, u)
	f.r = a.r.lerp(b.r, u)
	f.flat = a.flat.lerp(b.flat, u).normalized()
	f.t = a.t.lerp(b.t, u)
	return f

## Worker thread. Finishes a chunk made by RouteRoad.build.
static func dress(d: RouteData, k: RouteRoad.Chunk, mats: Dictionary) -> RouteRoad.Chunk:
	var a := k.id * RouteRoad.LEN
	var b := mini(a + RouteRoad.LEN, d.count - 1)
	for mesh: ArrayMesh in [k.near, k.far]:      # no reflector posts or neon on the parkway
		for i in range(mesh.get_surface_count() - 1, -1, -1):
			var m := mesh.surface_get_material(i)
			if m == mats.concrete or m == mats.glow:
				mesh.surface_remove(i)
	_verges(d, k.near, a, b, 1, mats.gravel)
	_verges(d, k.far, a, b, 4, mats.gravel)
	var near := M.new()
	var far := M.new()
	_edges(d, k, a, b, near)
	for br: Dictionary in d.meta.spans:
		if br.a < b and br.b > a:
			_bridge(d, k, br, a, b, near, true)
			_bridge(d, k, br, a, b, far, false)
	var inner := ArrayMesh.new()
	var lid := M.new()
	for tn: Dictionary in d.meta.tunnels:
		if tn.a < b and tn.b > a:
			_bore(d, k, tn, maxi(tn.a, a), mini(tn.b, b), near, far, k.near, mats)
		for e: int in [int(tn.a), int(tn.b)]:
			if e >= a and e < b:
				_portal(d, k, e, 1.0 if e == int(tn.a) else -1.0, near, lid, k)
				_portal(d, k, e, 1.0 if e == int(tn.a) else -1.0, far, null, null)
	near.add_to(k.near, mats.stone)
	lid.add_to(k.near, mats.gravel)
	far.add_to(k.far, mats.stone)
	_marks(d, k, a, b)
	return k

## The engine lays gravel shoulders. Turn them to grass, worn at the pavement edge, except on the overlooks.
static func _verges(d: RouteData, mesh: ArrayMesh, a: int, b: int, stride: int, gravel: Material) -> void:
	var redo: Array = []
	for i in range(mesh.get_surface_count() - 1, -1, -1):
		if mesh.surface_get_material(i) == gravel:
			var arr := mesh.surface_get_arrays(i)
			mesh.surface_remove(i)
			redo.push_front(arr)
	var rows := ceili((b - a) / float(stride)) + 1
	var side := -1
	for arr: Array in redo:
		var c: PackedColorArray = arr[Mesh.ARRAY_COLOR]
		if c.size() == rows * 4 and side < 2:
			for j in rows:
				var i := mini(a + j * stride, b)
				var paved := smoothstep(2.0, 3.5, d.shoulder(i, side))
				for q in 4:
					var from_edge := 3 - q if side < 0 else q
					c[j * 4 + q] = Color(0.0, maxf([0.62, 0.05, 0.0, 0.0][from_edge], paved * [1.0, 1.0, 0.7, 0.3][from_edge]), 0.0)
			arr[Mesh.ARRAY_COLOR] = c
			side = 1 if side < 0 else 2
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(mesh.get_surface_count() - 1, gravel)

# ---------------------------------------------------------------- walls and fences

static func _edges(d: RouteData, k: RouteRoad.Chunk, a: int, b: int, m: M) -> void:
	for side: int in [-1, 1]:
		var stone := 8 if side < 0 else 16
		var rail := 32 if side < 0 else 64
		var off := func(i: int, x: float) -> Vector3:
			var f := frame(d, k, i)
			return f.p + f.r * side * (d.half + d.shoulder(i, side) + x)
		for i in range(a, b):
			var f0 := frame(d, k, i)
			var s := (i - a) * d.step
			if d.flags[i] & stone and d.flags[i + 1] & stone:
				var f1 := frame(d, k, i + 1)
				var p: Vector3 = off.call(i, -0.12)
				var q: Vector3 = off.call(i + 1, -0.12)
				var first: bool = i == 0 or d.flags[i - 1] & stone == 0
				var last: bool = i + 2 >= d.count or d.flags[i + 2] & stone == 0
				var wob := 0.05 * sin(i * 1.7)
				m.bar(p, q, f0.flat * 0.23, f1.flat * 0.23, -0.55, 0.46 + wob, MASONRY, s, first or last)
				# Coping stones: two per step, each a little different.
				for h in 2:
					var c0 := p.lerp(q, h * 0.5 + 0.01)
					var c1 := p.lerp(q, h * 0.5 + 0.49)
					var up := 0.60 + 0.05 * sin(i * 5.1 + h * 2.3)
					var shade := 0.9 + 0.2 * absf(sin(i * 3.3 + h * 1.9))
					m.bar(c0, c1, f0.flat * (0.27 + 0.02 * sin(i * 2.9 + h)), f1.flat * 0.27, 0.46 + wob, up, COPING * Color(shade, shade, shade, 1), s + h * 1.7, true)
				RouteRoad.wall(k, p - f0.flat * side * 0.25, q - f1.flat * side * 0.25, -0.4, 0.62)
			elif d.flags[i] & rail and d.flags[i + 1] & rail:
				var p: Vector3 = off.call(i, 1.5)
				var q: Vector3 = off.call(i + 1, 1.5)
				# Worm fence: rails cross at zig-zag corners, no posts.
				var z0 := f0.flat * side * (0.45 if i % 2 == 0 else -0.1)
				var z1 := f0.flat * side * (-0.1 if i % 2 == 0 else 0.45)
				var along := (q - p).normalized() * 0.28
				for h in 4:
					var y := -0.12 + h * 0.27 + (0.12 if i % 2 == 0 else 0.0)
					m.bar(p + z0 - along + Vector3.UP * y, q + z1 + along + Vector3.UP * (y + 0.02 * sin(i + h * 2.0)), f0.flat * 0.055, f0.flat * 0.045, -0.055, 0.055, TIMBER * Color(1, 1, 1, 1), s + h * 0.7, true)

# ---------------------------------------------------------------- bridges

static func _bridge(d: RouteData, k: RouteRoad.Chunk, br: Dictionary, a: int, b: int, m: M, near: bool) -> void:
	var i0 := maxi(int(br.a), a)
	var i1 := mini(int(br.b), b)
	var first := int(br.a)
	var total := (int(br.b) - first) * d.step
	var ground: Array = br.ground
	var hw := d.half + 0.35
	var g_at := func(s: float) -> float:
		var u := clampf(s / d.step, 0.0, ground.size() - 1.001)
		return lerpf(ground[int(u)], ground[int(u) + 1], u - int(u))
	match br.style:
		"arch":
			var arches := maxi(1, roundi(total / 27.0))
			var bay := total / arches
			var pier := 1.7 if arches > 1 else 3.4
			var sub := 6 if near else 2
			for i in range(i0, i1):
				var f0 := frame(d, k, i)
				var f1 := frame(d, k, i + 1)
				for q in sub:
					var u0 := float(q) / sub
					var u1 := float(q + 1) / sub
					var fa := mix(f0, f1, u0)
					var fb := mix(f0, f1, u1)
					var s0 := (i - first + u0) * d.step
					var s1 := (i - first + u1) * d.step
					var ya := _under(s0, bay, pier, fa.p.y, g_at.call(s0))
					var yb := _under(s1, bay, pier, fb.p.y, g_at.call(s1))
					for side: float in [-1.0, 1.0]:
						var pa := fa.p + fa.r * side * (hw + 0.25)
						var pb := fb.p + fb.r * side * (hw + 0.25)
						var la := Vector3(pa.x, ya, pa.z)
						var lb := Vector3(pb.x, yb, pb.z)
						m.quad(la, lb, pb, pa, fa.flat * side, MASONRY, Rect2(s0, 0, s1 - s0, 0).merge(Rect2(s0, 0, s1 - s0, maxf(pa.y - ya, 0.1))))
						# Ring of dressed stones over the opening.
						if near and ya > g_at.call(s0) - 0.5 and yb > g_at.call(s1) - 0.5 and absf(ya - yb) < 1.6:
							var o := fa.flat * side * 0.12
							m.quad(la + o, lb + o, lb + o + Vector3.UP * 0.55, la + o + Vector3.UP * 0.55, fa.flat * side, COPING * Color(0.94, 0.94, 0.94, 1), Rect2(s0, 0, s1 - s0, 0.55))
					var c0 := fa.p - fa.r * (hw + 0.37)
					var c1 := fa.p + fa.r * (hw + 0.37)
					var e0 := fb.p - fb.r * (hw + 0.37)
					var e1 := fb.p + fb.r * (hw + 0.37)
					m.quad(Vector3(c0.x, ya, c0.z), Vector3(c1.x, ya, c1.z), Vector3(e1.x, yb, e1.z), Vector3(e0.x, yb, e0.z), Vector3.DOWN if absf(ya - yb) < 1.6 else fa.t * signf(ya - yb) * -1.0, MASONRY * Color(0.8, 0.8, 0.8, 1), Rect2(0, s0, 9, s1 - s0 + absf(ya - yb)))
				_parapet(d, k, f0, f1, hw, (i - first) * d.step, m, near)
		"linn_cove":
			# Precast segments: a trapezoid box under wide wings, on seven slim piers.
			for i in range(i0, i1):
				var f0 := frame(d, k, i)
				var f1 := frame(d, k, i + 1)
				var s := (i - first) * d.step
				var tone := 1.0 + 0.045 * sin(i * 2.7) - 0.02 * (i % 2)
				var col := CONCRETE * Color(1.02 * tone, 0.97 * tone, 0.90 * tone, 1)
				var ring := [Vector2(-hw - 0.45, -0.04), Vector2(-hw - 0.45, -0.38), Vector2(-3.0, -0.72), Vector2(-2.35, -2.75), Vector2(2.35, -2.75), Vector2(3.0, -0.72), Vector2(hw + 0.45, -0.38), Vector2(hw + 0.45, -0.04)]
				for q in ring.size() - 1:
					var e: Vector2 = ring[q]
					var g: Vector2 = ring[q + 1]
					var o := (f0.r * (e.x + g.x) + Vector3.UP * (e.y + g.y + 2.4)).normalized()
					m.quad(f0.at(e.x, e.y), f1.at(e.x, e.y), f1.at(g.x, g.y), f0.at(g.x, g.y), o, col, Rect2(s, q * 2.0, d.step, e.distance_to(g)))
				if near and i % 1 == 0:       # the joint between two segments
					var j0 := f0.t * 0.02
					for q in ring.size() - 1:
						var e: Vector2 = ring[q] * 1.002
						var g: Vector2 = ring[q + 1] * 1.002
						m.quad(f0.at(e.x, e.y) - j0, f0.at(e.x, e.y) + j0, f0.at(g.x, g.y) + j0, f0.at(g.x, g.y) - j0, (f0.r * (e.x + g.x) + Vector3.UP * (e.y + g.y + 2.4)).normalized(), CONCRETE * Color(0.35, 0.33, 0.3, 1), Rect2(0, 0, 0.1, 1))
				_curb_rail(k, f0, f1, hw, s, m, near)
				var bays := 8
				var bay := total / bays
				for q in range(1, bays):
					if roundi(q * bay / d.step) == i - first:
						_vase(m, f0, g_at.call(s))
		_:
			var bays := maxi(2, roundi(total / 34.0))
			for i in range(i0, i1):
				var f0 := frame(d, k, i)
				var f1 := frame(d, k, i + 1)
				var s := (i - first) * d.step
				m.bar(f0.at(0, 0), f1.at(0, 0), f0.r * (hw + 0.3), f1.r * (hw + 0.3), -0.42, -0.03, CONCRETE, s)
				for x: float in [-2.6, 0.0, 2.6]:
					m.bar(f0.at(x, 0), f1.at(x, 0), f0.flat * 0.24, f1.flat * 0.24, -1.85, -0.40, CONCRETE * Color(0.9, 0.9, 0.9, 1), s)
				_curb_rail(k, f0, f1, hw, s, m, near)
				for q in range(1, bays):
					if roundi(q * total / bays / d.step) == i - first:
						var gy: float = g_at.call(s) - 3.0
						var top := f0.p.y - 1.8
						var c := Vector3(f0.p.x, 0, f0.p.z)
						var t := Vector3(f0.t.x, 0, f0.t.z).normalized()
						m.bar(c - t * 0.75, c + t * 0.75, f0.flat * (hw - 0.3), f0.flat * (hw - 0.3), top - 1.3, top, CONCRETE, 0, true)
						if top - gy > 1.5:
							var wide := 1.5 + (top - gy) * 0.012
							m.bar(c - t * 0.6, c + t * 0.6, f0.flat * wide, f0.flat * wide, gy, top - 1.25, MASONRY, 0, true)
	for e: int in [int(br.a), int(br.b)]:
		if e >= i0 and e <= i1 and (e < i1 or e == int(br.b)):
			var f := frame(d, k, e)
			var back := Vector3(f.t.x, 0, f.t.z).normalized() * (-1.0 if e == int(br.a) else 1.0)
			m.bar(f.p - back * 0.4, f.p + back * 4.5, f.flat * (hw + 0.3), f.flat * (hw + 0.3), -9.0, -0.12, MASONRY, 0, true)
			if near:
				for side: float in [-1.0, 1.0]:
					m.post(f.at(side * (hw + 0.1), -0.6) - back * 0.3, 1.75, f.flat * 0.42, back * 0.55, MASONRY)
					m.post(f.at(side * (hw + 0.1), 1.15) - back * 0.3, 0.16, f.flat * 0.5, back * 0.63, COPING)

## Height of the underside of a stone arch bridge at arc length s.
static func _under(s: float, bay: float, pier: float, deck: float, ground: float) -> float:
	var x := fposmod(s, bay) - bay * 0.5
	var half := (bay - pier) * 0.5
	if absf(x) >= half:
		return ground - 2.5
	var rise := minf(half, maxf(deck - 1.05 - ground, 1.2) * 0.96)
	return deck - 1.05 - rise * (1.0 - sqrt(maxf(1.0 - (x / half) * (x / half), 0.0)))

static func _parapet(_d: RouteData, k: RouteRoad.Chunk, f0: F, f1: F, hw: float, s: float, m: M, near: bool) -> void:
	for side: float in [-1.0, 1.0]:
		m.bar(f0.at(side * (hw + 0.05), 0), f1.at(side * (hw + 0.05), 0), f0.flat * 0.2, f1.flat * 0.2, -0.3, 0.72, MASONRY, s)
		m.bar(f0.at(side * (hw + 0.05), 0), f1.at(side * (hw + 0.05), 0), f0.flat * 0.26, f1.flat * 0.26, 0.72, 0.86, COPING, s)
		if near:
			RouteRoad.wall(k, f0.at(side * (hw - 0.17), 0), f1.at(side * (hw - 0.17), 0), -0.3, 0.9)

static func _curb_rail(k: RouteRoad.Chunk, f0: F, f1: F, hw: float, s: float, m: M, near: bool) -> void:
	for side: float in [-1.0, 1.0]:
		var p := f0.at(side * (hw + 0.12), 0)
		var q := f1.at(side * (hw + 0.12), 0)
		m.bar(p, q, f0.flat * 0.2, f1.flat * 0.2, -0.2, 0.42, CONCRETE, s)
		if near:
			for y: float in [0.68, 0.92]:
				m.bar(p, q, f0.flat * 0.045, f1.flat * 0.045, y - 0.045, y + 0.045, CONCRETE * Color(0.42, 0.38, 0.33, 1), s)
			m.post(p + Vector3.UP * 0.4, 0.58, f0.flat * 0.05, f0.t * 0.07, CONCRETE * Color(0.42, 0.38, 0.33, 1))
			RouteRoad.wall(k, p - f0.flat * side * 0.2, q - f1.flat * side * 0.2, -0.3, 1.0)

## Pier that flares to meet the box above, tinted like the mountain's own rock.
static func _vase(m: M, f: F, gy: float) -> void:
	var top := f.p.y - 2.72
	var t := Vector3(f.t.x, 0, f.t.z).normalized()
	var col := CONCRETE * Color(0.86, 0.8, 0.72, 1)
	var sides := 12
	var prev: Array = []
	for level in 9:
		var u := level / 8.0
		var y := lerpf(gy - 3.0, top, u)
		var flare := 1.0 + 0.55 * pow(u, 7.0) + 0.12 * (1.0 - u)
		var ring: Array = []
		for q in sides:
			var a := TAU * q / sides
			ring.append(Vector3(f.p.x, y, f.p.z) + f.flat * cos(a) * 1.75 * flare + t * sin(a) * 1.05 * lerpf(flare, 1.0, 0.4))
		if not prev.is_empty():
			for q in sides:
				var w := (q + 1) % sides
				var o: Vector3 = ring[q] - Vector3(f.p.x, y, f.p.z)
				m.quad(prev[q], prev[w], ring[w], ring[q], o, col, Rect2(q * 0.75, y, 0.75, (top - gy + 3.0) / 8.0))
		prev = ring

# ---------------------------------------------------------------- tunnels

static func profile(steps := 10) -> PackedVector2Array:
	var p := PackedVector2Array([Vector2(-BORE, -0.35), Vector2(-BORE, SPRING * 0.5)])
	for i in steps + 1:
		var a := PI * (1.0 - float(i) / steps)
		p.append(Vector2(cos(a) * BORE, SPRING + sin(a) * (CROWN - SPRING)))
	p.append(Vector2(BORE, SPRING * 0.5))
	p.append(Vector2(BORE, -0.35))
	return p

static func _bore(d: RouteData, k: RouteRoad.Chunk, tn: Dictionary, i0: int, i1: int, near: M, far: M, mesh: ArrayMesh, mats: Dictionary) -> void:
	var prof := profile()
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var t := PackedVector2Array()
	var t2 := PackedVector2Array()
	var c := PackedColorArray()
	for i in range(i0, i1 + 1):
		var f := frame(d, k, i)
		var s := (i - int(tn.a)) * d.step
		for x: float in [-BORE, 0.0, BORE]:
			v.append(f.at(x, 0.015))
			n.append(Vector3.UP)
			t.append(Vector2(x, s))
			t2.append(Vector2(mini(i - int(tn.a), int(tn.b) - i) * d.step, 0))
			c.append(Color.WHITE)
		if i == i1:
			break
		var g := frame(d, k, i + 1)
		var arc := 0.0
		for q in prof.size() - 1:
			var a := prof[q]
			var b := prof[q + 1]
			# Slight unevenness: the bores were blasted, then sealed.
			var r0 := 1.0 + 0.018 * sin(i * 1.9 + q * 2.3) * (0.0 if i == int(tn.a) or i == int(tn.b) else 1.0)
			var r1 := 1.0 + 0.018 * sin((i + 1) * 1.9 + q * 2.3) * (0.0 if i + 1 == int(tn.a) or i + 1 == int(tn.b) else 1.0)
			var w0 := 1.0 + 0.018 * sin(i * 1.9 + (q + 1) * 2.3) * (0.0 if i == int(tn.a) or i == int(tn.b) else 1.0)
			var w1 := 1.0 + 0.018 * sin((i + 1) * 1.9 + (q + 1) * 2.3) * (0.0 if i + 1 == int(tn.a) or i + 1 == int(tn.b) else 1.0)
			var pts := [f.at(a.x * r0, a.y), g.at(a.x * r1, a.y), g.at(b.x * w1, b.y), f.at(b.x * w0, b.y)]
			var inward := f.at(0, 2.6) - f.at((a.x + b.x) * 0.5, (a.y + b.y) * 0.5)
			var deep0 := mini(i - int(tn.a), int(tn.b) - i) * d.step
			var deep1 := mini(i + 1 - int(tn.a), int(tn.b) - i - 1) * d.step
			for m: M in [near, far]:
				var n0 := m.v.size()
				m.quad(pts[0], pts[1], pts[2], pts[3], inward, LINING, Rect2(s, arc, d.step, a.distance_to(b)))
				m.t2.resize(m.v.size())
				for w in range(n0, m.v.size()):
					m.t2[w] = Vector2(deep0 if absf(m.t[w].x - s) < 0.01 else deep1, 0)
			arc += a.distance_to(b)
			k.faces.append_array([pts[0], pts[1], pts[2], pts[0], pts[2], pts[3]])
	RouteMesh.ribbon(mesh, mats.tunnel_road, 3, v, n, t, t2, c)

## Stone portal at station e. sgn: +1 when the tunnel lies ahead along the route.
static func _portal(d: RouteData, k: RouteRoad.Chunk, e: int, sgn: float, m: M, lid: M, solid: RouteRoad.Chunk) -> void:
	var f := frame(d, k, e)
	var inn := Vector3(f.t.x, 0, f.t.z).normalized() * sgn
	var r := f.flat
	var up := Vector3.UP
	var o := f.p
	var at := func(x: float, y: float, z: float) -> Vector3:
		return o + r * x + up * y + inn * z
	var prof := profile(12)
	var count := prof.size()
	# Face of the wall: strips from the opening out to the edge of the wall.
	var top := func(x: float) -> float:
		return HEAD_H - 1.7 * smoothstep(5.0, HEAD_W, absf(x)) + 0.35 * (1.0 - smoothstep(0.0, 5.0, absf(x)))
	var outer: Array[Vector2] = []
	for q in count:
		var p := prof[q]
		if p.y < SPRING - 0.01:
			outer.append(Vector2(signf(p.x) * HEAD_W, maxf(p.y, -1.0) if p.y > 0.0 else -1.2))
		else:
			var a := atan2(p.y - SPRING, p.x / BORE * (CROWN - SPRING))
			var x := cos(a) * HEAD_W * 1.25
			x = clampf(x, -HEAD_W, HEAD_W)
			outer.append(Vector2(x, lerpf(SPRING, top.call(x), smoothstep(0.0, 0.5, sin(a))) if absf(x) >= HEAD_W - 0.01 else top.call(x)))
	for q in count - 1:
		var a := prof[q]
		var b := prof[q + 1]
		var c := outer[q + 1]
		var g := outer[q]
		var n0 := m.v.size()
		m.quad(at.call(a.x, a.y, 0.0), at.call(b.x, b.y, 0.0), at.call(c.x, c.y, 0.0), at.call(g.x, g.y, 0.0), -inn, MASONRY, Rect2(0, 0, 1, 1))
		for w in range(n0, m.v.size()):
			var e2 := m.v[w] - o
			m.t[w] = Vector2(e2.dot(r), -e2.y)
		# Voussoirs: a proud ring of long stones round the arch, with a keystone.
		var ca := a.normalized() if a.y > SPRING else Vector2(signf(a.x), 0)
		var cb := b.normalized() if b.y > SPRING else Vector2(signf(b.x), 0)
		var key := q == count / 2 or q == count / 2 - 1
		var deep := 1.05 if key else 0.78
		var pr := -0.26 if key else -0.17
		var a2 := a + ca * deep
		var b2 := b + cb * deep
		if a.y > -0.2 or b.y > -0.2:
			var shade := 0.95 + 0.12 * sin(q * 2.1)
			var col := COPING * Color(shade, shade, shade, 1)
			m.quad(at.call(a.x, a.y, pr), at.call(b.x, b.y, pr), at.call(b2.x, b2.y, pr), at.call(a2.x, a2.y, pr), -inn, col, Rect2(q * 1.31, 0.3, 0.8, 0.8))
			m.quad(at.call(a2.x, a2.y, pr), at.call(b2.x, b2.y, pr), at.call(b2.x, b2.y, 0.0), at.call(a2.x, a2.y, 0.0), up * (ca.y + 0.1) + r * ca.x, col, Rect2(q, 0, 1, 0.2))
			m.quad(at.call(a.x, a.y, pr), at.call(b.x, b.y, pr), at.call(b.x, b.y, 0.9), at.call(a.x, a.y, 0.9), at.call(0, 2.6, 0) - at.call(a.x, a.y, 0), col, Rect2(q, 0, 1, 1.1))
	# Coping along the top, and the wall's thickness.
	var steps := 14
	for q in steps:
		var x0 := lerpf(-HEAD_W, HEAD_W, float(q) / steps)
		var x1 := lerpf(-HEAD_W, HEAD_W, float(q + 1) / steps)
		var y0: float = top.call(x0)
		var y1: float = top.call(x1)
		var col := COPING * Color(1, 1, 1, 1)
		m.quad(at.call(x0, y0 - 0.1, -0.22), at.call(x1, y1 - 0.1, -0.22), at.call(x1, y1 + 0.28, -0.22), at.call(x0, y0 + 0.28, -0.22), -inn, col, Rect2(x0, 0, x1 - x0, 0.38))
		m.quad(at.call(x0, y0 + 0.28, -0.22), at.call(x1, y1 + 0.28, -0.22), at.call(x1, y1 + 0.28, 1.0), at.call(x0, y0 + 0.28, 1.0), up, col, Rect2(x0, 0, x1 - x0, 1.2))
		m.quad(at.call(x0, y0 - 0.1, -0.22), at.call(x1, y1 - 0.1, -0.22), at.call(x1, y1 - 0.1, 0.0), at.call(x0, y0 - 0.1, 0.0), -up, col, Rect2(x0, 0, x1 - x0, 0.2))
	# Wing walls step down along the cutting.
	for side: float in [-1.0, 1.0]:
		var dir := (-inn * 0.86 + r * side * 0.5).normalized()
		var p0: Vector3 = at.call(side * HEAD_W, 0, 0.3)
		for q in 5:
			var a := p0 + dir * q * 2.1
			var b := p0 + dir * (q + 1) * 2.1
			var h: float = lerpf(6.4, 1.0, (q + 0.5) / 5.0)
			var side_v := dir.cross(up).normalized() * 0.35
			m.bar(a, b, side_v, side_v, -2.0, h, MASONRY, q * 2.1, true)
			m.bar(a, b, side_v * 1.2, side_v * 1.2, h, h + 0.2, COPING, q * 2.1, true)
	if lid:
		# Turf over the first metres of the bore, where the ground mesh is cut away.
		var cg := Color(0.2, 0.0, 0.0)
		for q in 7:
			var x0 := lerpf(-HEAD_W, HEAD_W, q / 7.0)
			var x1 := lerpf(-HEAD_W, HEAD_W, (q + 1) / 7.0)
			lid.quad(at.call(x0, top.call(x0) - 0.05, 0.6), at.call(x1, top.call(x1) - 0.05, 0.6), at.call(x1, 9.0, 15.0), at.call(x0, 9.0, 15.0), up, cg, Rect2(0, 0, 0, 0))
		for side: float in [-1.0, 1.0]:
			lid.quad(at.call(side * HEAD_W, top.call(HEAD_W) - 0.05, 0.6), at.call(side * HEAD_W, 9.0, 15.0), at.call(side * (HEAD_W + 1.0), -1.0, 15.0), at.call(side * (HEAD_W + 1.0), -1.0, 0.6), r * side, cg, Rect2(0, 0, 0, 0))
	if solid:
		for side: float in [-1.0, 1.0]:
			RouteRoad.wall(k, at.call(side * BORE, 0, 0), at.call(side * HEAD_W, 0, 0), -1.0, 8.0)
			var dir := (-inn * 0.86 + r * side * 0.5).normalized()
			var p0: Vector3 = at.call(side * HEAD_W, 0, 0)
			RouteRoad.wall(k, p0, p0 + dir * 10.0, -2.0, 3.0)

# ---------------------------------------------------------------- signs

static func _marks(d: RouteData, k: RouteRoad.Chunk, a: int, b: int) -> void:
	# Keep all named overlooks; thin generic unnamed "OVERLOOK" signs so the parkway stays calm and uncrowded.
	var last_generic := -99999
	for q: Dictionary in d.meta.overlooks:
		var i := int(q.i)
		var named: bool = q.name != ""
		if not named:
			if i - last_generic < 1800:
				continue
			var near_named := false
			for other: Dictionary in d.meta.overlooks:
				if other.name != "" and absi(int(other.i) - i) < 600:
					near_named = true
					break
			if near_named:
				continue
			last_generic = i
		if i < a or i >= b:
			continue
		var side := int(q.side)
		var j := clampi(i - 7, 0, d.count - 1)
		var f := frame(d, k, j)
		# On the grass side of the pull-off, just before it, square to traffic on that side.
		var p := f.p + f.r * side * (d.half + d.shoulder(j, side) + 1.6)
		var face := -Vector3(f.t.x, 0, f.t.z).normalized() * side
		k.signs.append([Transform3D(Basis(Vector3.UP.cross(face).normalized(), Vector3.UP, face), p), {"parkway": true, "text": q.name if named else "OVERLOOK", "sub": "ELEV. %s FT" % _comma(int(q.elev))}])

static func _comma(n: int) -> String:
	return "%d,%03d" % [n / 1000, n % 1000] if n >= 1000 else str(n)
