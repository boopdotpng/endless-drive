extends RefCounted
## The endless city plan: a warped lattice of curved streets, as pure functions of (seed, i, j).
## Nothing is stored, so any cell can be rebuilt at any time, on any thread, and match its neighbours.
## Axis 0 streets run +x along row j; axis 1 streets run +z along column i.
## Local positions are Vector2(x, z) relative to the lattice point (i0, j0) * S.

const Stream := preload("res://src/worlds/shared_gen/stream_world.gd")
const S := 140.0
const UP := 5.7               ## Skyway deck height above the street.
const DOWN := -5.5            ## Underpass depth.
const W_AVE := 15.0
const W_STREET := 7.0
const W_LANE := 4.6
const W_ALLEY := 3.4
const WALK := 3.6             ## Pavement width.
const KERB := 0.11
const LANE_U := {W_AVE: [1.875, 5.625, 9.375, 13.125], W_STREET: [1.75, 5.25], W_LANE: [2.3], W_ALLEY: []}
const CROSS := {W_AVE: [-15.0, -7.5, 0.0, 7.5, 15.0], W_STREET: [-7.0, 0.0, 7.0], W_LANE: [-4.6, 0.0, 4.6], W_ALLEY: [-3.4, 0.0, 3.4]}
const DNAMES: Array[String] = ["core", "market", "glow", "old", "stacks"]

var sd: int
var i0: int
var j0: int

func _init(s: int, i: int, j: int) -> void:
	sd = s
	i0 = i
	j0 = j

func h(a: int, b: int, c: int, salt: int) -> float:
	return Stream.h01(sd * 31 + a, b, c, salt)

# --- Ground -------------------------------------------------------------------
## Gentle hills, from true map metres.
static func hill(x: float, z: float) -> float:
	return 3.4 * sin(x * 0.0052 + 0.7) * cos(z * 0.0046) + 2.0 * sin((x + z) * 0.0078)

func y(p: Vector2) -> float:
	return hill(i0 * S + p.x, j0 * S + p.y)

func v3(p: Vector2, up := 0.0) -> Vector3:
	return Vector3(p.x, y(p) + up, p.y)

# --- Lattice --------------------------------------------------------------------
## Exactly one avenue in every three lines.
func is_avenue(axis: int, line: int) -> bool:
	var g := floori(line / 3.0)
	return line - g * 3 == Stream.hi(sd, g, axis, 41) % 3

func width(axis: int, i: int, j: int) -> float:
	var line := j if axis == 0 else i
	if is_avenue(axis, line):
		return W_AVE
	# Only one of the two edges per axis at a node may be an alley, so traffic always has a way out.
	if (posmod(i + j, 2) == 0) and h(i, j, axis, 42) < 0.4:
		return W_ALLEY
	return W_STREET if h(line, axis, 0, 43) < 0.6 else W_LANE

func node(i: int, j: int) -> Vector2:
	var a := sin(j * 0.71 + sd % 13 + 0.9 * sin(i * 0.23))
	var b := sin(i * 0.63 + sd % 17 + 0.9 * sin(j * 0.27))
	return Vector2((i - i0) * S + 46.0 * a + 13.0 * sin(i * 1.3 + j * 0.9) + (h(i, j, 0, 44) - 0.5) * 16.0,
		(j - j0) * S + 46.0 * b + 13.0 * sin(j * 1.17 - i * 0.8) + (h(i, j, 1, 44) - 0.5) * 16.0)

## Street tangent through a node: continuous from one edge to the next.
func tangent(axis: int, i: int, j: int) -> Vector2:
	return (node(i + 1, j) - node(i - 1, j)) * 0.5 if axis == 0 else (node(i, j + 1) - node(i, j - 1)) * 0.5

## Level of the avenue's middle lanes at a node: UP, DOWN or 0. Never both axes at once.
func level(axis: int, i: int, j: int) -> float:
	var line := j if axis == 0 else i
	if not is_avenue(axis, line):
		return 0.0
	var other := is_avenue(1 - axis, i if axis == 0 else j)
	if other and Stream.hi(sd, i, j, 45) % 2 != axis:
		return 0.0
	var along := i if axis == 0 else j
	var off := Stream.hi(sd, line, axis, 46) % 4
	var g := floori((along + off) / 4.0)
	if h(line, g, axis, 47) < 0.42:
		return UP if posmod(along + off, 4) != 3 else 0.0
	return DOWN if posmod(along + off, 4) == 1 and h(i, j, axis, 48) < 0.45 else 0.0

func trim(axis: int, i: int, j: int) -> float:
	var ta := tangent(0, i, j).normalized()
	var tb := tangent(1, i, j).normalized()
	var co := absf(ta.dot(tb))
	var si := maxf(absf(ta.cross(tb)), 0.4)
	var wh := maxf(width(0, i, j), width(0, i - 1, j))
	var wv := maxf(width(1, i, j), width(1, i, j - 1))
	var round := 5.0 if h(i, j, 0, 49) > 0.12 else 15.0 # Some corners are cut wide for sliding through.
	return ((wv + wh * co) if axis == 0 else (wh + wv * co)) / si + round

func district(i: int, j: int) -> String:
	var g := 6.0
	var bi := floori(i / g)
	var bj := floori(j / g)
	var best := INF
	var out := 0
	for a in range(bi - 1, bi + 2):
		for b in range(bj - 1, bj + 2):
			var p := Vector2(a + 0.15 + h(a, b, 0, 50) * 0.7, b + 0.15 + h(a, b, 1, 50) * 0.7) * g
			var d := p.distance_squared_to(Vector2(i + 0.5, j + 0.5))
			if d < best:
				best = d
				out = posmod(a + b * 2, 5)
	return DNAMES[out]

## "plaza", "parking" or "lots" for the block south-east of node (i, j).
func block_kind(i: int, j: int) -> String:
	var q := h(i, j, 3, 51)
	if q < 0.09:
		return "plaza"
	if q < 0.3:
		var c := Vector2((i + 0.5) * S, (j + 0.5) * S)
		var lo := INF
		var hi := -INF
		for d: Vector2 in [Vector2(-34, -22), Vector2(34, -22), Vector2(34, 22), Vector2(-34, 22)]:
			var v := hill(c.x + d.x, c.y + d.y)
			lo = minf(lo, v)
			hi = maxf(hi, v)
		if hi - lo < 0.8:
			return "parking"
	return "lots"

# --- Edges ----------------------------------------------------------------------
class Edge:
	const M := 24
	var axis: int
	var i: int
	var j: int
	var w: float
	var a: Vector2
	var b: Vector2
	var ta: Vector2
	var tb: Vector2
	var cum := PackedFloat32Array()
	var length := 0.0
	var t0 := 0.0             ## Metres of the edge swallowed by the junction at each end.
	var t1 := 0.0
	var ea := 0.0             ## Middle-lane level at each end.
	var eb := 0.0

	func hermite(t: float) -> Vector2:
		var t2 := t * t
		var t3 := t2 * t
		return a * (2 * t3 - 3 * t2 + 1) + ta * (t3 - 2 * t2 + t) + b * (3 * t2 - 2 * t3) + tb * (t3 - t2)

	func slope(t: float) -> Vector2:
		var t2 := t * t
		return a * (6 * t2 - 6 * t) + ta * (3 * t2 - 4 * t + 1) + b * (6 * t - 6 * t2) + tb * (3 * t2 - 2 * t)

	func param(s: float) -> float:
		if s <= 0.0:
			return 0.0
		var k := clampi(cum.bsearch(s) - 1, 0, M - 1)
		return minf((k + (s - cum[k]) / (cum[k + 1] - cum[k])) / M, 1.0)

	## Position s metres along, u metres to the right.
	func at(s: float, u := 0.0) -> Vector2:
		var t := param(s)
		var d := slope(t).normalized()
		return hermite(t) + Vector2(-d.y, d.x) * u

	func dir(s: float) -> Vector2:
		return slope(param(s)).normalized()

	func split() -> bool:
		return ea != 0.0 or eb != 0.0

	## Height of the middle lanes above the street.
	func rise(s: float) -> float:
		if ea == eb:
			return ea
		var lo := t0 + (0.0 if ea == 0.0 else 5.0)
		var hi := length - t1 - (0.0 if eb == 0.0 else 5.0)
		return lerpf(ea, eb, smoothstep(lo, hi, s))

	## Stations shared by road, kerb and junction so their vertices always meet.
	func stations() -> PackedFloat32Array:
		var n := maxi(int(ceil((length - t0 - t1) / 5.0)), 2)
		var o := PackedFloat32Array()
		for k in n + 1:
			o.append(lerpf(t0, length - t1, float(k) / n))
		return o

func edge(axis: int, i: int, j: int) -> Edge:
	var e := Edge.new()
	e.axis = axis
	e.i = i
	e.j = j
	e.w = width(axis, i, j)
	var i1 := i + (1 if axis == 0 else 0)
	var j1 := j + (1 if axis == 1 else 0)
	e.a = node(i, j)
	e.b = node(i1, j1)
	e.ta = tangent(axis, i, j)
	e.tb = tangent(axis, i1, j1)
	var prev := e.a
	e.cum.append(0.0)
	for k in range(1, Edge.M + 1):
		var p := e.hermite(float(k) / Edge.M)
		e.length += p.distance_to(prev)
		e.cum.append(e.length)
		prev = p
	e.t0 = trim(axis, i, j)
	e.t1 = trim(axis, i1, j1)
	e.ea = level(axis, i, j)
	e.eb = level(axis, i1, j1)
	return e

## Arms of a node, clockwise from east: [edge, true if the edge starts here].
func arms(i: int, j: int) -> Array:
	return [[edge(0, i, j), true], [edge(1, i, j), true], [edge(0, i - 1, j), false], [edge(1, i, j - 1), false]]

static func meet(p: Vector2, d: Vector2, q: Vector2, e: Vector2) -> Vector2:
	var x := d.cross(e)
	return (p + q) * 0.5 if absf(x) < 0.05 else p + d * (q - p).cross(e) / x

## Kerb curve from arm a to the next arm clockwise, endpoints included.
func corner(a: Array, b: Array) -> PackedVector2Array:
	var ea: Edge = a[0]
	var eb: Edge = b[0]
	var sa := ea.t0 if a[1] else ea.length - ea.t1
	var sb := eb.t0 if b[1] else eb.length - eb.t1
	var p := ea.at(sa, ea.w if a[1] else -ea.w)
	var q := eb.at(sb, -eb.w if b[1] else eb.w)
	var m := meet(p, ea.dir(sa), q, eb.dir(sb))
	var o := PackedVector2Array()
	for k in 7:
		var t := k / 6.0
		o.append(p.lerp(m, t).lerp(m.lerp(q, t), t))
	return o

# --- Lanes ----------------------------------------------------------------------
static func lane_id(i: int, j: int, local: int) -> int:
	return ((((i + (1 << 20)) << 21) | (j + (1 << 20))) << 8) | local

static func edge_lane(e: Edge, dir: int, k: int) -> int:
	return lane_id(e.i, e.j, e.axis * 16 + dir * 8 + k)

## Every movement through a node: [from lane id, to lane id, connector id or -1 if the lanes touch,
## arm in, lane in, arm out, lane out].
func links(i: int, j: int, ar: Array) -> Array:
	var out := []
	var n := []
	var first := []           # First at-grade lane per arm.
	for a in 4:
		var e: Edge = ar[a][0]
		n.append(LANE_U[e.w].size())
		first.append(2 if (e.ea if ar[a][1] else e.eb) != 0.0 else 0)
	var cid := 32
	for a in 4:
		var e: Edge = ar[a][0]
		var din := 1 if ar[a][1] else 0
		for k: int in n[a]:
			var from := edge_lane(e, din, k)
			var to := []
			var ahead := (a + 2) % 4
			var right := (a + 3) % 4
			var left := (a + 1) % 4
			if k < first[a]:
				var eo: Edge = ar[ahead][0]
				out.append([from, edge_lane(eo, 0 if ar[ahead][1] else 1, k), -1, a, k, ahead, k])
				continue
			if n[ahead] > 0:
				to.append([ahead, clampi(k - first[a] + first[ahead], first[ahead], n[ahead] - 1)])
			if n[right] > 0 and (k == n[a] - 1 or (n[ahead] == 0 and n[left] == 0)):
				to.append([right, n[right] - 1])
			if n[left] > 0 and (k == first[a] or (to.is_empty())):
				to.append([left, first[left]])
			for t: Array in to:
				var eo: Edge = ar[t[0]][0]
				out.append([from, edge_lane(eo, 0 if ar[t[0]][1] else 1, t[1]), lane_id(i, j, cid), a, k, t[0], t[1]])
				cid += 1
	return out

# --- Blocks -----------------------------------------------------------------------
## Buildable patch inside a block: four curved sides blended into one (u, v) sheet.
class Patch:
	var side := []            ## Top, right, bottom, left, each 17 points, u or v increasing.
	var size := Vector2.ZERO  ## Mean metres along u and v.

	func _s(k: int, t: float) -> Vector2:
		var f := clampf(t, 0.0, 1.0) * 16.0
		var i := mini(int(f), 15)
		return side[k][i].lerp(side[k][i + 1], f - i)

	func at(u: float, v: float) -> Vector2:
		var c00: Vector2 = side[0][0]
		var c10: Vector2 = side[0][16]
		var c11: Vector2 = side[2][16]
		var c01: Vector2 = side[2][0]
		return _s(0, u) * (1 - v) + _s(2, u) * v + _s(3, v) * (1 - u) + _s(1, v) * u \
			- (c00 * (1 - u) + c10 * u) * (1 - v) - (c01 * (1 - u) + c11 * u) * v

func patch(i: int, j: int) -> Patch:
	var e := [edge(0, i, j), edge(1, i + 1, j), edge(0, i, j + 1), edge(1, i, j)]
	var sg := [1.0, 1.0, -1.0, -1.0]
	var off := []
	for k in 4:
		off.append((e[k].w + WALK + 0.15) * sg[k])
	# Corners, clockwise from the north-west.
	var ends := [[0, false, 3, false], [0, true, 1, false], [2, true, 1, true], [2, false, 3, true]]
	var c := []
	for q: Array in ends:
		var ea: Edge = e[q[0]]
		var eb: Edge = e[q[2]]
		var sa := ea.length if q[1] else 0.0
		var sb := eb.length if q[3] else 0.0
		c.append(meet(ea.at(sa, off[q[0]]), ea.dir(sa), eb.at(sb, off[q[2]]), eb.dir(sb)))
	var o := Patch.new()
	for k in 4:
		var ed: Edge = e[k]
		var p0: Vector2 = [c[0], c[1], c[3], c[0]][k]
		var p1: Vector2 = [c[1], c[2], c[2], c[3]][k]
		var s0 := (p0 - ed.a).dot(ed.dir(0.0))
		var s1 := ed.length - (ed.b - p1).dot(ed.dir(ed.length))
		var d0 := p0 - ed.at(s0, off[k])
		var d1 := p1 - ed.at(s1, off[k])
		var pts := PackedVector2Array()
		for q in 17:
			var t := q / 16.0
			pts.append(ed.at(lerpf(s0, s1, t), off[k]) + d0.lerp(d1, t))
		o.side.append(pts)
	o.size = Vector2(o._s(0, 0).distance_to(o._s(0, 1)) + o._s(2, 0).distance_to(o._s(2, 1)), o._s(3, 0).distance_to(o._s(3, 1)) + o._s(1, 0).distance_to(o._s(1, 1))) * 0.5
	return o

## Building lots of a block: [polygon, fronts, height, seed]. fronts lists [i0, i1] wall indices on a street.
func lots(i: int, j: int, p: Patch, d: Dictionary, r: RandomNumberGenerator) -> Array:
	var kind := block_kind(i, j)
	if kind == "parking":
		return []
	var rects: Array[Rect2] = []
	var whole := Rect2(Vector2.ZERO, p.size)
	if kind == "plaza":
		whole.size.y *= 0.26
	_split(whole, d.lot, 0, r, rects)
	var out := []
	for q in rects:
		if minf(q.size.x, q.size.y) < 6.0:
			continue
		var poly := PackedVector2Array()
		var fronts := []
		var cs := [q.position, Vector2(q.end.x, q.position.y), q.end, Vector2(q.position.x, q.end.y)]
		var front := [q.position.y < 0.5, q.end.x > p.size.x - 0.5, q.end.y > whole.size.y - 0.5, q.position.x < 0.5]
		for k in 4:
			var a: Vector2 = cs[k]
			var b: Vector2 = cs[(k + 1) % 4]
			var n := maxi(int(ceil(a.distance_to(b) / 21.0)), 1)
			for m in n:
				var t := a.lerp(b, float(m) / n)
				if front[k]:
					fronts.append([poly.size(), poly.size() + 1])
				poly.append(p.at(t.x / p.size.x, t.y / p.size.y))
		var f: float = pow(r.randf(), 1.8)
		var g := minf(q.size.x, q.size.y)
		var hh := minf(lerpf(d.h.x, d.h.y, f), g * 8.0)
		for w: Array in fronts:
			w[1] = w[1] % poly.size()
		out.append([poly, fronts, hh, r.randi()])
	return out

func _split(q: Rect2, size: float, depth: int, r: RandomNumberGenerator, out: Array[Rect2]) -> void:
	var along_x := q.size.x > q.size.y
	var l := maxf(q.size.x, q.size.y)
	if l < size * 1.45 or depth > 7:
		out.append(q)
		return
	# The first cuts are often alleys wide enough to drive.
	var gap := 0.0
	if depth < 2 and l > 50.0 and r.randf() < 0.75:
		gap = r.randf_range(5.5, 8.5)
	elif r.randf() < 0.3:
		gap = 1.6
	var at := l * r.randf_range(0.36, 0.64)
	var a := q
	var b := q
	if along_x:
		a.size.x = at - gap * 0.5
		b.position.x += at + gap * 0.5
		b.size.x -= at + gap * 0.5
	else:
		a.size.y = at - gap * 0.5
		b.position.y += at + gap * 0.5
		b.size.y -= at + gap * 0.5
	_split(a, size, depth + 1, r, out)
	_split(b, size, depth + 1, r, out)

## Random stream for a block's lots. Full buildings and far proxies must both use this.
func lot_rng(i: int, j: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = Stream.hi(sd, i, j, 60)
	return r

# --- Parking structure --------------------------------------------------------------
class Garage:
	var c: Vector2            ## Deck centre.
	var x: Vector2            ## Unit, towards the helix.
	var z: Vector2
	var hx: float             ## Deck half sizes.
	var hz: float
	var base: float
	const RI := 6.4
	const RO := 13.4
	const FLOOR := 3.5
	const LEVELS := 5
	const FLAT := 0.6         ## Half angle of the level landing, radians.
	func p(a: float, b: float, up: float) -> Vector3:
		var q := c + x * a + z * b
		return Vector3(q.x, base + up, q.y)
	## Helix: angle 0 faces the deck and grows as you climb.
	func spiral(ang: float, rad: float, up := 0.0) -> Vector3:
		var cx := hx + RO
		return p(cx - cos(ang) * rad, sin(ang) * rad, climb(ang) + up)
	static func climb(ang: float) -> float:
		var t := floorf((ang + FLAT) / TAU)
		return (t + smoothstep(FLAT, TAU - FLAT, ang - t * TAU)) * FLOOR

func garage(_i: int, _j: int, p: Patch) -> Garage:
	var g := Garage.new()
	g.x = (p.at(1, 0.5) - p.at(0, 0.5)).normalized()
	if p.size.y > p.size.x:
		g.x = (p.at(0.5, 1) - p.at(0.5, 0)).normalized()
	g.z = Vector2(-g.x.y, g.x.x)
	var l := maxf(p.size.x, p.size.y)
	g.hx = clampf((l - Garage.RO * 2.0 - 18.0) * 0.5, 13.0, 25.0)
	g.hz = clampf((minf(p.size.x, p.size.y) - 18.0) * 0.5, 13.0, 18.0)
	g.c = p.at(0.5, 0.5) - g.x * Garage.RO
	g.base = -INF
	for a: float in [-1.0, 0.0, 1.0]:
		for b: float in [-1.0, 0.0, 1.0]:
			g.base = maxf(g.base, y(g.c + g.x * a * (g.hx + (Garage.RO * 2.0 if a > 0.0 else 0.0)) + g.z * b * g.hz))
	g.base += KERB + 0.1
	return g
