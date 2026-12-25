## Everything the Keys add to one stretch of road: bridge decks and piers, the old railway bridges, poles and
## wires, houses, businesses, boats. Built on worker threads from data/routes/keys/keys.json.

const KeysMesh := preload("res://src/worlds/keys/keys_mesh.gd")
const CONC := Color(0.56, 0.54, 0.49, 0.85)
const OLD := Color(0.43, 0.40, 0.34, 0.9)
const RUST := Color(0.23, 0.115, 0.07, 0.75)
const STEEL := Color(0.25, 0.27, 0.27, 0.6)
const WOOD := Color(0.27, 0.215, 0.16, 0.85)
const WHITE := Color(0.80, 0.80, 0.76, 0.6)
const TIN := Color(0.52, 0.54, 0.54, 0.45)
const WARM := Color(1.0, 0.56, 0.24, 1.0)
const SODIUM := Color(1.0, 0.46, 0.12)
const MERCURY := Color(0.55, 0.95, 0.82)
const NEONS: Array[Color] = [Color(1.0, 0.16, 0.46), Color(0.10, 0.88, 1.0), Color(1.0, 0.45, 0.10), Color(0.30, 1.0, 0.55), Color(0.70, 0.32, 1.0), Color(1.0, 0.80, 0.18)]
const PASTEL: Array[Color] = [Color(0.78, 0.78, 0.74), Color(0.80, 0.66, 0.42), Color(0.55, 0.72, 0.70), Color(0.80, 0.52, 0.47), Color(0.58, 0.68, 0.78),
	Color(0.79, 0.74, 0.48), Color(0.66, 0.76, 0.60), Color(0.77, 0.62, 0.68), Color(0.75, 0.75, 0.72), Color(0.42, 0.62, 0.66)]
const TRIM: Array[Color] = [Color(0.10, 0.30, 0.28), Color(0.75, 0.75, 0.72), Color(0.12, 0.22, 0.36), Color(0.45, 0.12, 0.10), Color(0.10, 0.36, 0.40)]

class Part extends RefCounted:
	var near: ArrayMesh
	var far: ArrayMesh
	var walls := PackedVector3Array()      ## Collision triangles.
	var names: Array = []                  ## Neon lettering for build_stops: [Transform3D, text, style, em, colour, health]
	var stops := 0                         ## 0 not built, 1 on its way, 2 standing
	var texts: Array = []                  ## [Transform3D, String, Color, metres tall, energy]
	var lamps: Array[Vector3] = []
	var lamp_colors: Array[Color] = []
	var node: Node3D
	var body: StaticBody3D

var d: RouteData
var mats := {}
var bridges: Array = []                    ## Modern bridges as station ranges.
var old: Array = []
var by_chunk := {}                         ## chunk -> {"b": buildings, "o": [[bridge, point]...], "f": boats, "m": miles}
var poles: Array = []
var pole_step := 36
var mile0 := 113.0

func open(data: RouteData, file: String) -> Dictionary:
	d = data
	var j: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file))
	bridges = j.bridges
	old = j.old
	poles = j.poles
	pole_step = j.pole_step
	mile0 = j.mile0
	for b: Dictionary in j.buildings:
		_put(int(b.i), "b", b)
	for b: Array in j.boats:
		_put(int(b[5]), "f", b)
	for m in j.miles.size():
		_put(int(j.miles[m]), "m", [int(j.miles[m]), m + 1])
	for o in old.size():
		var br: Dictionary = old[o]
		for q in br.st.size() - 1:
			_put(int(br.st[q]), "o", [o, q])
	return j

func _put(station: int, what: String, item: Variant) -> void:
	var c := station / RouteRoad.LEN
	if not by_chunk.has(c):
		by_chunk[c] = {"b": [], "o": [], "f": [], "m": []}
	by_chunk[c][what].append(item)

func build(id: int) -> Part:
	var part := Part.new()
	var a := id * RouteRoad.LEN
	var b := mini(a + RouteRoad.LEN, d.count - 1)
	var mid := (a + b) / 2
	var ox := roundi(d.x(mid) / 128.0) * 128      # as in RouteRoad.build, so both share a node position
	var oz := roundi(d.z(mid) / 128.0) * 128
	part.near = ArrayMesh.new()
	part.far = ArrayMesh.new()
	var here: Dictionary = by_chunk.get(id, {"b": [], "o": [], "f": [], "m": []})
	for near: bool in [true, false]:
		var solid := RouteMesh.new()
		var glow := RouteMesh.new()
		var house: RouteMesh = KeysMesh.new()
		for br: Dictionary in bridges:
			if br.a < b and br.b > a:
				_deck(part, solid, glow, br, a, b, ox, oz, near)
		for e: Array in here.o:
			_old(solid, old[e[0]], e[1], ox, oz, near)
		_poles(solid, a, b, ox, oz, near)
		for h: Dictionary in here.b:
			if not h.has("fx"):
				_building(part, house, h, ox, oz, near)
			elif near:
				# Pre-baked Keys roadside stops throw a warm amber/neon pool onto the highway shoulder at night.
				var xf := Transform3D(Basis(Vector3.UP, float(h.yaw) + PI), Vector3(h.fx - ox, h.top, h.fz - oz))
				var s_id := int(h.s)
				part.lamps.append(xf * Vector3(0.0, 4.8, 3.6))
				part.lamp_colors.append(WARM.lerp(NEONS[s_id % NEONS.size()], 0.32))
		for f: Array in here.f:
			_boat(house, f, ox, oz, near)
		if near:
			for m: Array in here.m:
				_mile(part, solid, glow, m, ox, oz)
			_street(part, solid, glow, house, a, b, ox, oz)
			if b == d.count - 1:
				_finale(part, house, ox, oz)
		var mesh := part.near if near else part.far
		solid.add_to(mesh, mats.concrete)
		glow.add_to(mesh, mats.glow)
		house.add_to(mesh, mats.build)
	return part

# ---------------------------------------------------------------- the road's own bridges

func _frame(i: int, ox: int, oz: int) -> Array:
	var r := d.right(i)
	var t := d.tangent(i)
	return [d.rel(i, ox, oz), r, RouteRoad.up_of(t, r), t]

static func _ring(e: Array, x0: float, x1: float, y0: float, y1: float) -> Array:
	var o: Vector3 = e[0]
	return [o + e[1] * x0 + e[2] * y0, o + e[1] * x1 + e[2] * y0, o + e[1] * x1 + e[2] * y1, o + e[1] * x0 + e[2] * y1]

static func _trap(e: Array, x0: float, x1: float, y0: float, y1: float) -> Array:
	var o: Vector3 = e[0]
	return [o - e[1] * x0 + e[2] * y0, o + e[1] * x0 + e[2] * y0, o + e[1] * x1 + e[2] * y1, o - e[1] * x1 + e[2] * y1]

func _deck(part: Part, m: RouteMesh, glow: RouteMesh, br: Dictionary, a: int, b: int, ox: int, oz: int, near: bool) -> void:
	var first := int(br.a)
	var last := int(br.b)
	var i0 := maxi(first, a)
	var i1 := mini(last, b)
	var long := (last - first) * d.step > 700.0
	var span := 14 if long else 6
	var hw := d.half + 0.45
	var deep := 2.3 if long else 1.25
	var stride := 1 if near else 4
	var i := i0
	while i < i1:
		var j := mini(i + stride, i1)
		var p := _frame(i, ox, oz)
		var q := _frame(j, ox, oz)
		m.hull(_ring(p, -hw, hw, -0.34, -0.03), _ring(q, -hw, hw, -0.34, -0.03), CONC, i == first or j == last)
		m.hull(_trap(p, 1.7, 3.1, -deep, -0.3), _trap(q, 1.7, 3.1, -deep, -0.3), CONC * Color(0.86, 0.86, 0.86, 1), false)
		for side: float in [-1.0, 1.0]:
			var x := side * (hw - 0.2)
			m.hull(_ring(p, x - 0.2, x + 0.2, -0.1, 0.30), _ring(q, x - 0.2, x + 0.2, -0.1, 0.30), CONC, false)
			m.hull(_ring(p, x - 0.11, x + 0.11, 0.28, 0.68), _ring(q, x - 0.11, x + 0.11, 0.28, 0.68), CONC, i == first or j == last)
			if near:
				RouteRoad.wall(null_chunk(part), p[0] + p[1] * (x - side * 0.2), q[0] + q[1] * (x - side * 0.2), -0.3, 0.95)
				if (i - first) % 8 == 0:
					RouteRoad._reflector(glow, p[0] + p[1] * (x - side * 0.13) + p[2] * 0.48, p[1], p[3], RouteRoad.TEAL if side > 0 else RouteRoad.AMBER)
		i = j
	for s in range(i0, i1):
		if s <= first + 2 or s >= last - 2 or (s - first) % span != 0:
			continue
		var f := _frame(s, ox, oz)
		var r := Vector3(f[1].x, 0, f[1].z).normalized()
		var t := Vector3(f[3].x, 0, f[3].z).normalized()
		var o: Vector3 = f[0]
		var top := o.y - deep
		if long:
			# Leaning pairs of columns on a pile cap at the waterline.
			m.post(Vector3(o.x, -3.0, o.z), 4.1, r * 3.6, t * 1.5, CONC)
			for side: float in [-1.0, 1.0]:
				var lo := Vector3(o.x, 1.0, o.z) + r * side * 2.1
				var hi := Vector3(o.x, top + 0.1, o.z) + r * side * 1.5
				m.hull([lo - r * 0.55 + t * 0.7, lo + r * 0.55 + t * 0.7, lo + r * 0.55 - t * 0.7, lo - r * 0.55 - t * 0.7],
					[hi - r * 0.45 + t * 0.6, hi + r * 0.45 + t * 0.6, hi + r * 0.45 - t * 0.6, hi - r * 0.45 - t * 0.6], CONC, false)
			if top > 9.0:
				m.post(Vector3(o.x, top * 0.55, o.z), 0.9, r * 1.6, t * 0.5, CONC)
		else:
			m.post(Vector3(o.x, top - 0.75, o.z), 0.8, r * (hw - 0.7), t * 0.55, CONC)
			for x: float in [-3.6, 0.0, 3.6]:
				m.post(Vector3(o.x, -4.0, o.z) + r * x, top + 3.4, r * 0.38, t * 0.38, CONC)
	for e: int in [first, last]:
		if e >= i0 and e <= i1 and (e < b or b == d.count - 1):
			var f := _frame(e, ox, oz)
			var c: Vector3 = f[0]
			m.post(Vector3(c.x, -2.0, c.z), c.y + 1.9, Vector3(f[1].x, 0, f[1].z).normalized() * hw, Vector3(f[3].x, 0, f[3].z).normalized() * 1.6, CONC)

var _sink := {}
## RouteRoad.wall() appends to a chunk; give it one whose faces are copied into the part afterwards.
func null_chunk(part: Part) -> RouteRoad.Chunk:
	return part.get_meta("k") if part.has_meta("k") else _new_chunk(part)

func _new_chunk(part: Part) -> RouteRoad.Chunk:
	var k := RouteRoad.Chunk.new()
	part.set_meta("k", k)
	return k

# ---------------------------------------------------------------- the railway that went to sea

func _old(m: RouteMesh, br: Dictionary, q: int, ox: int, oz: int, near: bool) -> void:
	var at := func(k: int) -> Vector3:
		k = clampi(k, 0, br.st.size() - 1)
		return Vector3(br.pts[k * 2] - ox, br.y[k], br.pts[k * 2 + 1] - oz)
	var a: Vector3 = at.call(q)
	var b: Vector3 = at.call(q + 1)
	var t := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
	var r := Vector3(-t.z, 0, t.x)
	var u := Vector3.UP
	var last: int = br.st.size() - 2
	var hw := 3.4
	var ends := q == 0 or q == last
	match br.style:
		"plank":
			m.beam(a - u * 0.2, b - u * 0.2, r * 1.8, u * 0.18, WOOD, ends)
			if q % 2 == 0:
				for s: float in [-1.0, 1.0]:
					m.post(Vector3(a.x, -3, a.z) + r * s * 1.6, a.y + 4.1, r * 0.15, t * 0.15, WOOD)
			if near:
				for s: float in [-1.0, 1.0]:
					m.beam(a + r * s * 1.7 + u * 1.05, b + r * s * 1.7 + u * 1.05, r * 0.05, u * 0.05, WOOD, false)
		"arch":
			# Concrete spandrel arches, 15 m from pier to pier.
			m.beam(a - u * 0.28, b - u * 0.28, r * (hw + 0.25), u * 0.28, OLD, ends)
			for s: float in [-1.0, 1.0]:
				if near:
					m.beam(a + r * s * hw + u * 0.75, b + r * s * hw + u * 0.75, r * 0.07, u * 0.07, OLD, false)
					m.beam(a + r * s * hw + u * 0.4, b + r * s * hw + u * 0.4, r * 0.05, u * 0.05, OLD, false)
					m.post(a + r * s * hw, 0.85, r * 0.12, t * 0.12, OLD)
			var n := 3 if near else 2
			for g in n:
				var f0 := float(g) / n
				var f1 := float(g + 1) / n
				var p := a.lerp(b, f0)
				var o := a.lerp(b, f1)
				var y0 := _arch(q % 3 + f0, a.y)
				var y1 := _arch(q % 3 + f1, b.y)
				var pl := p - r * hw
				var pr := p + r * hw
				var ol := o - r * hw
				var orr := o + r * hw
				m.quad(pr - u * 0.5, Vector3(pr.x, y0, pr.z), Vector3(orr.x, y1, orr.z), orr - u * 0.5, OLD)
				m.quad(Vector3(pl.x, y0, pl.z), pl - u * 0.5, ol - u * 0.5, Vector3(ol.x, y1, ol.z), OLD)
				m.quad(Vector3(pr.x, y0, pr.z), Vector3(pl.x, y0, pl.z), Vector3(ol.x, y1, ol.z), Vector3(orr.x, y1, orr.z), OLD * Color(0.6, 0.6, 0.6, 1))
			if q % 3 == 0:
				m.post(Vector3(a.x, -4, a.z), 5.1, r * (hw + 0.55), t * 1.25, OLD)
				m.post(Vector3(a.x, 1.0, a.z), maxf(a.y - 1.3, 0.1), r * (hw + 0.12), t * 0.8, OLD)
		"truss":
			_truss(m, a, b, r, t, q, last, near)
		_:
			# Steel girders carried across from pier to pier, with the old rails as a parapet.
			m.beam(a - u * 0.2, b - u * 0.2, r * hw, u * 0.2, OLD, ends)
			for s: float in [-1.0, 1.0]:
				m.beam(a + r * s * 2.3 - u * 1.35, b + r * s * 2.3 - u * 1.35, r * 0.14, u * 0.95, RUST, ends)
				if near:
					m.beam(a + r * s * (hw - 0.1) + u * 0.85, b + r * s * (hw - 0.1) + u * 0.85, r * 0.045, u * 0.06, STEEL, false)
					m.beam(a + r * s * (hw - 0.1) + u * 0.45, b + r * s * (hw - 0.1) + u * 0.45, r * 0.045, u * 0.06, STEEL, false)
					m.post(a + r * s * (hw - 0.1), 0.92, r * 0.05, t * 0.07, STEEL)
					m.post(a + r * s * 2.45 - u * 2.25, 1.8, r * 0.04, t * 0.05, RUST)
			if q % 5 == 0 or q == last:
				var c := b if q == last else a
				m.post(Vector3(c.x, -4, c.z), 5.2, r * 3.7, t * 1.7, OLD)
				m.post(Vector3(c.x, 1.0, c.z), maxf(c.y - 3.3, 0.1), r * 3.0, t * 1.05, OLD)

static func _arch(x: float, deck: float) -> float:
	var k := absf(x / 1.5 - 1.0)
	return deck - 1.35 - (deck - 2.35) * (1.0 - sqrt(maxf(1.0 - k * k * 0.98, 0.0)))

## Bahia Honda: the trains ran inside these trusses; the 1938 road went over the top.
func _truss(m: RouteMesh, a: Vector3, b: Vector3, r: Vector3, t: Vector3, q: int, last: int, near: bool) -> void:
	const PANELS := 11
	var u := Vector3.UP
	var k := q % PANELS
	var top := a.y - 0.75
	var bot := 7.6
	var hw := 3.0
	var col := RUST
	m.beam(a - u * 0.22, b - u * 0.22, r * 3.7, u * 0.22, OLD, q == 0 or q == last)
	# The middle spans arch their backs above the deck line.
	var camel := (q / PANELS) % 4 == 2
	for s: float in [-1.0, 1.0]:
		var o := r * s * hw
		var a0 := Vector3(a.x, bot, a.z) + o
		var b0 := Vector3(b.x, bot, b.z) + o
		var a1 := Vector3(a.x, top, a.z) + o
		var b1 := Vector3(b.x, top, b.z) + o
		m.beam(a0, b0, r * 0.22, u * 0.26, col, false)
		if k != 0:
			m.beam(a1 if k > 0 else a0, b1, r * 0.22, u * 0.24, col, false)
			m.beam(a0, a1, r * 0.14, t * 0.17, col, false)
		else:
			m.beam(a0, b1, r * 0.22, u * 0.24, col, false)
		if k == PANELS - 1:
			pass
		elif k > 0:
			if k < PANELS / 2:
				m.beam(a1, b0, r * 0.10, u * 0.13, col, false)
			else:
				m.beam(a0, b1, r * 0.10, u * 0.13, col, false)
		if camel:
			var rise := func(x: float) -> float: return 5.2 * sin(PI * clampf(x / PANELS, 0.0, 1.0))
			var c0: Vector3 = a + o * 1.2 + u * rise.call(k)
			var c1: Vector3 = b + o * 1.2 + u * rise.call(k + 1)
			m.beam(c0, c1, r * 0.2, u * 0.22, col, false)
			if k > 0:
				m.beam(a + o * 1.2, c0, r * 0.12, t * 0.14, col, false)
		if near:
			m.beam(a + r * s * 3.6 + u * 0.8, b + r * s * 3.6 + u * 0.8, r * 0.05, u * 0.06, STEEL, false)
			m.post(a + r * s * 3.6, 0.85, r * 0.05, t * 0.06, STEEL)
	if near and k > 0:
		m.beam(Vector3(a.x, top, a.z) - r * hw, Vector3(a.x, top, a.z) + r * hw, t * 0.14, u * 0.18, col, false)
		m.beam(Vector3(a.x, bot, a.z) - r * hw, Vector3(a.x, bot, a.z) + r * hw, t * 0.14, u * 0.18, col, false)
		m.beam(Vector3(a.x, bot + 6.6, a.z) - r * hw, Vector3(a.x, top, a.z) + r * hw, t * 0.08, u * 0.1, col, false)
	if k == 0 or q == last:
		var c := b if q == last and k != 0 else a
		m.post(Vector3(c.x, -5, c.z), 6.4, r * 5.0, t * 2.7, OLD)
		m.post(Vector3(c.x, 1.3, c.z), bot - 1.6, r * 4.1, t * 1.7, OLD)
		# Bents that carry the road between trusses.
		m.beam(Vector3(c.x, bot, c.z) - r * hw, Vector3(c.x, a.y - 0.4, c.z) - r * hw, r * 0.2, t * 0.24, col, false)
		m.beam(Vector3(c.x, bot, c.z) + r * hw, Vector3(c.x, a.y - 0.4, c.z) + r * hw, r * 0.2, t * 0.24, col, false)

# ---------------------------------------------------------------- poles, wires, markers

func _pole(n: int, ox: int, oz: int) -> Variant:
	if n < 0 or n >= poles.size() or poles[n] == null:
		return null
	return Vector3(poles[n][0] - ox, 0, poles[n][1] - oz)

func _poles(m: RouteMesh, a: int, b: int, ox: int, oz: int, near: bool) -> void:
	for n in range(ceili(a / float(pole_step)) - 1, (b - 1) / pole_step):
		# Entry n stands at station (n + 1) * pole_step.
		var i := (n + 1) * pole_step
		if i < a or i >= b:
			continue
		var p: Variant = _pole(n, ox, oz)
		if p == null:
			continue
		var c: Vector3 = p
		var nx: Variant = _pole(n + 1, ox, oz)
		var lead: Vector3 = ((nx as Vector3) - c).normalized() if nx != null else d.tangent(i)
		lead = Vector3(lead.x, 0, lead.z).normalized()
		var r := Vector3(-lead.z, 0, lead.x)
		var h := 17.0
		var lo := c - Vector3.UP * 3.0
		var hi := c + Vector3.UP * h
		m.hull([lo - r * 0.32 + lead * 0.32, lo + r * 0.32 + lead * 0.32, lo + r * 0.32 - lead * 0.32, lo - r * 0.32 - lead * 0.32],
			[hi - r * 0.17 + lead * 0.17, hi + r * 0.17 + lead * 0.17, hi + r * 0.17 - lead * 0.17, hi - r * 0.17 - lead * 0.17], CONC, true)
		if near:
			for q: float in [15.6, 13.6]:
				m.beam(c + Vector3.UP * q - r * 1.5, c + Vector3.UP * q + r * 1.5, lead * 0.07, Vector3.UP * 0.08, STEEL)
		if nx == null:
			continue
		var e: Vector3 = nx
		var wires := [Vector2(-1.4, 15.8), Vector2(1.4, 15.8), Vector2(-1.4, 13.8), Vector2(1.4, 13.8)] if near else []
		for w: Vector2 in wires:
			var s := c + r * w.x + Vector3.UP * w.y
			var f := e + r * w.x + Vector3.UP * w.y
			var prev := s
			for g in range(1, 7):
				var x := g / 6.0
				var o := s.lerp(f, x) - Vector3.UP * 5.6 * x * (1.0 - x)
				m.quad(prev + Vector3.UP * 0.03, o + Vector3.UP * 0.03, o - Vector3.UP * 0.03, prev - Vector3.UP * 0.03, Color(0.05, 0.05, 0.06, 0.7))
				m.quad(o + Vector3.UP * 0.03, prev + Vector3.UP * 0.03, prev - Vector3.UP * 0.03, o - Vector3.UP * 0.03, Color(0.05, 0.05, 0.06, 0.7))
				prev = o

func _side(i: int, side: int, extra: float, ox: int, oz: int) -> Array:
	var r := d.right(i)
	var f := d.tangent(i)
	var flat := Vector3(r.x, 0, r.z).normalized() * side
	var edge := 0.0 if d.is_bridge(i) else d.shoulder(i, side)
	return [d.rel(i, ox, oz) + r * side * (d.half + edge + extra), flat, Vector3(f.x, 0, f.z).normalized()]

func _mile(part: Part, m: RouteMesh, glow: RouteMesh, e: Array, ox: int, oz: int) -> void:
	for side: int in [-1, 1]:
		var s := _side(e[0], side, 0.9 if not d.is_bridge(e[0]) else 0.2, ox, oz)
		var p: Vector3 = s[0]
		var y := 0.75 if d.is_bridge(e[0]) else 0.0
		p.y += y
		m.post(p - Vector3.UP * 0.4, 2.1, s[1] * 0.04, s[2] * 0.03, STEEL)
		m.post(p + Vector3.UP * 0.95, 0.95, s[1] * 0.27, s[2] * 0.02, Color(0.02, 0.17, 0.08, 0.5))
		for g: float in [-1.0, 1.0]:
			glow.post(p + Vector3.UP * 1.86 + s[2] * g * 0.02, 0.035, s[1] * 0.27, s[2] * 0.01, Color(0.4, 1.0, 0.6, 0.12))
		# Each board faces the traffic on its own side.
		var out: Vector3 = -s[2] * side
		part.texts.append([Transform3D(Basis(Vector3.UP.cross(out), Vector3.UP, out), p + Vector3.UP * 1.42 + out * 0.035), "MILE\n%d" % e[1], Color(0.85, 0.95, 0.88), 0.21, 0.9])

func _street(part: Part, solid: RouteMesh, glow: RouteMesh, house: RouteMesh, a: int, b: int, ox: int, oz: int) -> void:
	for i in range(a, b):
		if d.is_bridge(i) or i < 60 or i > d.count - 12:
			continue
		var left := d.count - 1 - i
		var town := left < 2350
		if (town and i % 13 == 0) or (not town and i % 17 == 0 and _in_town(i)):
			var side := 1 if (i / 13) % 2 == 0 else -1
			var s := _side(i, side, 0.5, ox, oz)
			var k := null_chunk(part)
			RouteRoad._lamp(k, solid, glow, s[0], -s[1], s[2], MERCURY if town and i % 4 == 0 else SODIUM)
		# Bulbs strung back and forth across the last blocks.
		if left < 170 and i % 5 == 0 and left > 6:
			var p := _side(i, 1 if i % 2 == 0 else -1, 0.6, ox, oz)
			var q := _side(mini(i + 5, d.count - 1), -1 if i % 2 == 0 else 1, 0.6, ox, oz)
			_bulbs(house, p[0] + Vector3.UP * 6.2, q[0] + Vector3.UP * 6.2, 16, 0.9)
			house.kind = KeysMesh.PLANK
			house.post(p[0] - Vector3.UP * 0.3, 6.6, p[1] * 0.06, p[2] * 0.06, WOOD)

func _in_town(i: int) -> bool:
	var c: Dictionary = by_chunk.get(i / RouteRoad.LEN, {})
	return c.has("b") and c.b.size() >= 5

static func _bulbs(m: RouteMesh, p: Vector3, q: Vector3, n: int, sag: float) -> void:
	var old: int = m.kind
	var prev := p
	for g in range(1, n + 1):
		var x := g / float(n)
		var o := p.lerp(q, x) - Vector3.UP * sag * 4.0 * x * (1.0 - x)
		m.kind = KeysMesh.STUCCO
		m.quad(prev, o, o - Vector3.UP * 0.02, prev - Vector3.UP * 0.02, Color(0.03, 0.03, 0.03, 0.8))
		m.quad(o, prev, prev - Vector3.UP * 0.02, o - Vector3.UP * 0.02, Color(0.03, 0.03, 0.03, 0.8))
		if g < n:
			m.kind = KeysMesh.LAMP
			m.post(o - Vector3.UP * 0.12, 0.10, Vector3(0.04, 0, 0), Vector3(0, 0, -0.04), Color(1.0, 0.62, 0.26))
		prev = o
	m.kind = old

# ---------------------------------------------------------------- buildings

func _building(part: Part, m: RouteMesh, h: Dictionary, ox: int, oz: int, near: bool) -> void:
	var g := maxf(float(h.y), 0.6)
	# Local frame: the front looks along -z.
	var xf := Transform3D(Basis(Vector3.UP, h.yaw), Vector3(h.x - ox, g, h.z - oz))
	m.xf = xf
	m.rand = fposmod(h.s * 0.6180339, 1.0)
	var s := int(h.s)
	var w: float = h.w
	var dd: float = h.d
	var tint: Color = PASTEL[s % PASTEL.size()]
	tint.a = 0.75
	var trim: Color = TRIM[(s / 7) % TRIM.size()]
	trim.a = 0.6
	var roof := TIN if s % 3 != 0 else Color(0.42, 0.44, 0.40, 0.5)
	match h.k:
		"conch", "duval":
			_conch(part, m, h, w, dd, tint, trim, roof, near)
		"stilt":
			_stilt(m, w, dd, tint, trim, roof, near)
		"tiki":
			_tiki(part, m, h, w, dd, near)
		_:
			_block(m, h, w, dd, tint, trim, near)
	m.xf = Transform3D.IDENTITY
	if near and h.k != "tiki":
		_box_walls(part, xf, w, dd, 5.0)

func _box_walls(part: Part, xf: Transform3D, w: float, dd: float, high: float) -> void:
	var c := [Vector3(-w, 0, -dd) * 0.5, Vector3(w, 0, -dd) * 0.5, Vector3(w, 0, dd) * 0.5, Vector3(-w, 0, dd) * 0.5]
	for i in 4:
		RouteRoad.wall(null_chunk(part), xf * (c[i] as Vector3), xf * (c[(i + 1) % 4] as Vector3), -0.5, high)

func _conch(part: Part, m: RouteMesh, h: Dictionary, w: float, dd: float, tint: Color, trim: Color, roof: Color, near: bool) -> void:
	var n := int(h.n)
	var fl := 0.65
	var sh := 3.05
	var porch := 2.1
	var body := dd - porch
	var z0 := -dd * 0.5 + porch                 # front wall
	var zc := (z0 + dd * 0.5) * 0.5
	m.box(Vector3(0, -1.2, zc), w - 0.1, 1.2 + fl, body - 0.1, CONC, KeysMesh.STUCCO)
	m.box(Vector3(0, fl, zc), w, n * sh, body, tint, KeysMesh.CLAPBOARD)
	m.kind = KeysMesh.METAL
	var top := fl + n * sh
	var turn := w > body * 1.25
	if turn:
		var keep: Transform3D = m.xf
		m.xf = keep * Transform3D(Basis(Vector3.UP, PI / 2), Vector3(0, top, zc))
		m.gable(Vector3.ZERO, body, w, body * 0.34, 0.45, roof, tint)
		m.xf = keep
	else:
		m.gable(Vector3(0, top, zc), w, body, w * 0.36, 0.45, roof, tint)
	for q in n:
		var y := fl + q * sh
		# Porch deck, posts, rail and its own shed roof on top.
		m.box(Vector3(0, y - 0.16, z0 - porch * 0.5), w, 0.16, porch, WHITE, KeysMesh.PLANK)
		var bays := maxi(int(w / 2.4), 2)
		for b in bays + 1:
			var x := lerpf(-w * 0.5 + 0.1, w * 0.5 - 0.1, b / float(bays))
			m.box(Vector3(x, y, z0 - porch + 0.12), 0.13, sh - 0.15, 0.13, WHITE, KeysMesh.STUCCO)
		if near:
			m.box(Vector3(0, y + 0.85, z0 - porch + 0.12), w, 0.07, 0.08, WHITE, KeysMesh.STUCCO)
			for b in int(w / 0.55):
				var x := -w * 0.5 + 0.3 + b * 0.55
				if q > 0 or absf(x) > 0.8:
					m.box(Vector3(x, y, z0 - porch + 0.12), 0.05, 0.86, 0.05, WHITE, KeysMesh.STUCCO)
			var win := maxi(int((w - 1.4) / 2.3), 1)
			for b in win:
				var x := lerpf(-w * 0.5, w * 0.5, (b + 0.5) / win)
				if q == 0 and b == win / 2:
					m._pane(Vector3(x, y + 1.12, z0 - 0.04), 1.0, 2.2, -1.0, trim, KeysMesh.SHUTTER)
				else:
					m.window(Vector3(x, y + 1.55, z0), 0.95, 1.6, -1.0, WHITE, trim)
			var sw := maxi(int(body / 3.2), 1)
			for b in sw:
				var z := lerpf(z0, dd * 0.5, (b + 0.5) / sw)
				for s: float in [-1.0, 1.0]:
					m.side_pane(Vector3(s * (w * 0.5 + 0.03), y + 1.55, z), 1.15, 1.6, s, WHITE, KeysMesh.STUCCO)
					m.side_pane(Vector3(s * (w * 0.5 + 0.05), y + 1.55, z), 0.92, 1.38, s, Color(0.05, 0.07, 0.09), KeysMesh.WINDOW)
			if q == 0:
				m.box(Vector3(0, y + sh - 0.55, z0 - 0.3), 0.16, 0.22, 0.16, WARM, KeysMesh.LAMP)
	m.kind = KeysMesh.METAL
	var pt := fl + n * sh - 0.2
	m.quad(Vector3(w * 0.5 + 0.3, pt + 0.62, z0), Vector3(-w * 0.5 - 0.3, pt + 0.62, z0), Vector3(-w * 0.5 - 0.3, pt, z0 - porch - 0.35), Vector3(w * 0.5 + 0.3, pt, z0 - porch - 0.35), roof)
	m.quad(Vector3(-w * 0.5 - 0.3, pt + 0.60, z0), Vector3(w * 0.5 + 0.3, pt + 0.60, z0), Vector3(w * 0.5 + 0.3, pt - 0.02, z0 - porch - 0.35), Vector3(-w * 0.5 - 0.3, pt - 0.02, z0 - porch - 0.35), WHITE * Color(0.6, 0.7, 0.75, 1))
	if near:
		m.box(Vector3(0, 0.0, z0 - porch - 0.35), 1.7, fl * 0.5, 0.7, CONC, KeysMesh.STUCCO)
		m.box(Vector3(0, 0.0, z0 - porch + 0.05), 1.7, fl * 0.95, 0.3, CONC, KeysMesh.STUCCO)
		if h.k == "duval":
			_neon(part, m, String(h.name), Vector3(0, fl + sh + 0.45, z0 - porch - 0.1), minf(w * 0.92, 9.0), int(h.s))
			_bulbs(m, Vector3(-w * 0.5, fl + sh - 0.35, z0 - porch), Vector3(w * 0.5, fl + sh - 0.35, z0 - porch), 9, 0.12)
			part.lamps.append(m.xf * Vector3(0, fl + sh, z0 - porch - 1.5))
			part.lamp_colors.append(NEONS[int(h.s) % NEONS.size()].lerp(Color.WHITE, 0.25))

func _stilt(m: RouteMesh, w: float, dd: float, tint: Color, trim: Color, roof: Color, near: bool) -> void:
	var fl := 2.9
	for x: float in [-0.42, 0.0, 0.42]:
		for z: float in [-0.42, 0.0, 0.42]:
			m.box(Vector3(x * w, -1.5, z * dd), 0.42, fl + 1.4, 0.42, CONC, KeysMesh.STUCCO)
	m.box(Vector3(0, fl - 0.3, 0), w + 1.2, 0.3, dd + 1.2, CONC, KeysMesh.STUCCO)
	m.box(Vector3(0, fl, 0), w - 1.6, 2.9, dd - 1.6, tint, KeysMesh.STUCCO)
	m.kind = KeysMesh.METAL
	m.hip(Vector3(0, fl + 2.9, 0), w - 1.6, dd - 1.6, 1.9, 1.3, roof)
	if not near:
		return
	for s: float in [-1.0, 1.0]:
		m.box(Vector3(0, fl + 0.95, s * (dd * 0.5 + 0.5)), w + 1.2, 0.07, 0.07, WHITE, KeysMesh.STUCCO)
		m.box(Vector3(s * (w * 0.5 + 0.5), fl + 0.95, 0), 0.07, 0.07, dd + 1.2, WHITE, KeysMesh.STUCCO)
		for b in 12:
			var u := lerpf(-0.5, 0.5, b / 11.0)
			m.box(Vector3(u * (w + 1.1), fl, s * (dd * 0.5 + 0.5)), 0.05, 0.95, 0.05, WHITE, KeysMesh.STUCCO)
			m.box(Vector3(s * (w * 0.5 + 0.5), fl, u * (dd + 1.1)), 0.05, 0.95, 0.05, WHITE, KeysMesh.STUCCO)
		m.window(Vector3(-w * 0.24, fl + 1.5, s * (dd * 0.5 - 0.8)), 1.9, 1.5, s, WHITE)
		m.window(Vector3(w * 0.22, fl + 1.25, s * (dd * 0.5 - 0.8)), 2.4, 2.1, s, WHITE)
		m.side_pane(Vector3(s * (w * 0.5 - 0.76), fl + 1.5, 0), 1.5, 1.3, s, Color(0.05, 0.07, 0.09), KeysMesh.WINDOW)
	for q in 9:
		m.box(Vector3(w * 0.5 + 1.0, q * fl / 9.0, dd * 0.42 - q * 0.42), 1.1, 0.12, 0.42, WOOD, KeysMesh.PLANK)
	m.box(Vector3(0, fl - 0.45, -dd * 0.5), 0.2, 0.16, 0.2, WARM, KeysMesh.LAMP)
	m.box(Vector3(-w * 0.2, 0, dd * 0.1), 2.0, 1.2, 4.4, trim, KeysMesh.STUCCO)      # A boat or a truck under a cover.

## Roadside stops and neon lettering of one chunk: slow to build, so it runs apart from build() and only for nearby
## chunks. Returns [[[Transform3D, [ArrayMesh per level of detail]]...], collision triangles].
func build_stops(id: int, names: Array) -> Array:
	var stops: Array = []
	var walls := RouteRoad.Chunk.new()
	var mid := (id * RouteRoad.LEN + mini(id * RouteRoad.LEN + RouteRoad.LEN, d.count - 1)) / 2
	for h: Dictionary in by_chunk.get(id, {"b": []}).b:
		if h.has("fx"):
			_stop(stops, walls, h, roundi(d.x(mid) / 128.0) * 128, roundi(d.z(mid) / 128.0) * 128)
	for e: Array in names:
		var tube := RoadsideMesh.new(0)
		tube.word(e[1], e[2], e[3], e[4], Vector3.ZERO, e[5])
		stops.append([e[0], [_neon_mesh(tube)]])
	return [stops, walls.faces]

func has_stops(id: int, p: Part) -> bool:
	return not p.names.is_empty() or by_chunk.get(id, {"b": []}).b.any(func(h: Dictionary) -> bool: return h.has("fx"))

## A motel, bait shop or the like from the shared roadside kit.
func _stop(stops: Array, walls: RouteRoad.Chunk, h: Dictionary, ox: int, oz: int) -> void:
	var xf := Transform3D(Basis(Vector3.UP, float(h.yaw) + PI), Vector3(h.fx - ox, h.top, h.fz - oz))
	var meshes: Array[ArrayMesh] = []
	var solids: Array = []
	for lod in 3:
		var made := RoadsideKit.build(h.k, "keys", int(h.s), lod)
		meshes.append(RoadsideKit.to_mesh(made))
		if lod == 0:
			solids = made.solids
	stops.append([xf, meshes])
	for b: AABB in solids:
		var c := [b.position, b.position + Vector3(b.size.x, 0, 0), b.position + Vector3(b.size.x, 0, b.size.z), b.position + Vector3(0, 0, b.size.z)]
		for i in 4:
			RouteRoad.wall(walls, xf * (c[i] as Vector3), xf * (c[(i + 1) % 4] as Vector3), 0.0, b.size.y)

static func _neon_mesh(r: RoadsideMesh) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, r.arrays()[1], [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	mesh.surface_set_material(0, RoadsideKit.materials()[1])
	return mesh

## Glowing name over a front that looks along -z.
func _neon(part: Part, m: RouteMesh, text: String, c: Vector3, w: float, s: int) -> void:
	var col: Color = NEONS[s % NEONS.size()]
	var tall := minf(0.95, w / maxf(text.length() * 0.62, 1.0))
	m.box(c + Vector3(0, -tall * 0.7, 0.05), w, tall * 1.4, 0.1, Color(0.035, 0.04, 0.05, 0.5), KeysMesh.STUCCO)
	m.box(c + Vector3(0, -tall * 0.72, -0.02), w, 0.05, 0.05, NEONS[(s + 2) % NEONS.size()], KeysMesh.NEON)
	m.box(c + Vector3(0, tall * 0.68, -0.02), w, 0.05, 0.05, NEONS[(s + 2) % NEONS.size()], KeysMesh.NEON)
	# The lettering itself is bent tube from the shared sign shop.
	part.names.append([m.xf * Transform3D(Basis(Vector3.UP, PI), c + Vector3(0, 0, -0.05)), text.capitalize(), ["script", "casual", "deco"][s % 3], tall * 1.25, Color(col, 0.35), 0.8 if s % 5 == 0 else 1.0])

func _tiki(part: Part, m: RouteMesh, h: Dictionary, w: float, dd: float, near: bool) -> void:
	var thatch := Color(0.44, 0.34, 0.20, 0.95)
	var ww := w * 0.72
	var wd := dd * 0.72
	m.box(Vector3(0, -0.8, 0), w, 1.0, dd, WOOD, KeysMesh.PLANK)
	for x: float in [-0.5, 0.0, 0.5]:
		for z: float in [-0.5, 0.5]:
			m.box(Vector3(x * ww, 0.2, z * wd), 0.24, 2.7, 0.24, WOOD, KeysMesh.STUCCO)
	m.kind = KeysMesh.THATCH
	m.hip(Vector3(0, 2.55, 0), ww, wd, 3.5, 1.25, thatch)
	m.hip(Vector3(0, 4.7, 0), ww * 0.42, wd * 0.42, 1.8, 0.3, thatch * Color(1.1, 1.1, 1.05, 1))
	if not near:
		return
	for s: float in [-1.0, 1.0]:
		m.box(Vector3(0, 0.2, s * wd * 0.22), ww * 0.6, 1.05, 0.3, WOOD, KeysMesh.PLANK)
		m.box(Vector3(0, 1.25, s * (wd * 0.22 + 0.08)), ww * 0.66, 0.09, 0.62, Color(0.36, 0.22, 0.12, 0.35), KeysMesh.PLANK)
		m.box(Vector3(0, 1.12, s * (wd * 0.22 + 0.2)), ww * 0.6, 0.05, 0.05, Color(1.0, 0.35, 0.55), KeysMesh.NEON)
		for q in 5:
			m.box(Vector3((q - 2) * ww * 0.13, 0.2, s * (wd * 0.22 + 0.85)), 0.3, 0.75, 0.3, WOOD * Color(0.7, 0.7, 0.7, 1), KeysMesh.PLANK)
	for q in 9:
		m.box(Vector3((q - 4) * 0.5, 1.7, 0), 0.12, 0.34, 0.12, NEONS[q % NEONS.size()], KeysMesh.LAMP)
	m.box(Vector3(0, 1.62, 0), 5.0, 0.06, 0.3, WOOD, KeysMesh.PLANK)
	var corner := []
	for q in 4:
		var c := Vector3([-1, 1, 1, -1][q] * (w * 0.5 + 1.2), 0, [-1, -1, 1, 1][q] * (dd * 0.5 + 1.2))
		corner.append(c + Vector3.UP * 3.4)
		m.box(c - Vector3.UP * 0.8, 0.12, 4.3, 0.12, WOOD, KeysMesh.STUCCO)
		m.box(c + Vector3.UP * 3.55, 0.16, 0.32, 0.16, Color(1.0, 0.42, 0.10), KeysMesh.LAMP)
	for q in 4:
		_bulbs(m, corner[q], corner[(q + 1) % 4], 13, 0.55)
		_bulbs(m, corner[q], Vector3(0, 5.6, 0), 9, 0.4)
	_neon(part, m, String(h.name), Vector3(0, 3.0, -wd * 0.5 - 1.75), minf(ww, 8.0), int(h.s))
	for z: float in [-1.0, 1.0]:
		part.lamps.append(m.xf * Vector3(0, 4.2, z * dd * 0.45))
		part.lamp_colors.append(WARM if z > 0.0 else NEONS[int(h.s) % NEONS.size()].lerp(WARM, 0.5))

func _block(m: RouteMesh, h: Dictionary, w: float, dd: float, tint: Color, trim: Color, near: bool) -> void:
	var high := 3.9 if int(h.n) < 2 else 7.0
	m.box(Vector3(0, -1.0, 0), w, high + 1.0, dd, tint, KeysMesh.STUCCO)
	m.box(Vector3(0, high, 0), w + 0.3, 0.35, dd + 0.3, WHITE, KeysMesh.STUCCO)
	if not near:
		return
	var bays := maxi(int(w / 4.2), 1)
	for b in bays:
		var x := lerpf(-w * 0.5, w * 0.5, (b + 0.5) / bays)
		m.window(Vector3(x, 1.4, -dd * 0.5), w / bays - 1.1, 2.1, -1.0, WHITE)
		if high > 5.0:
			m.window(Vector3(x, 5.2, -dd * 0.5), 1.6, 1.5, -1.0, WHITE, trim)
		if int(h.s) % 2 == 0:
			var cw := (w / bays - 0.6) * 0.5
			m.kind = KeysMesh.STUCCO
			for q in 4:
				var x0 := x - cw + q * cw * 0.5
				var c := trim if q % 2 == 0 else WHITE
				m.quad(Vector3(x0 + cw * 0.5, 3.1, -dd * 0.5), Vector3(x0, 3.1, -dd * 0.5), Vector3(x0, 2.55, -dd * 0.5 - 1.2), Vector3(x0 + cw * 0.5, 2.55, -dd * 0.5 - 1.2), c)
				m.quad(Vector3(x0, 3.08, -dd * 0.5), Vector3(x0 + cw * 0.5, 3.08, -dd * 0.5), Vector3(x0 + cw * 0.5, 2.53, -dd * 0.5 - 1.2), Vector3(x0, 2.53, -dd * 0.5 - 1.2), c * Color(0.6, 0.6, 0.6, 1))

# ---------------------------------------------------------------- boats

func _boat(m: RouteMesh, f: Array, ox: int, oz: int, near: bool) -> void:
	var seed := int(f[4]) / 255.0
	var yaw: float = f[3] + (seed - 0.5) * 0.35      # At anchor they all look into the trade wind.
	m.xf = Transform3D(Basis(Vector3.UP, -yaw - PI / 2), Vector3(f[0] - ox, 0, f[1] - oz))
	m.rand = seed
	var hull: Color = [Color(0.82, 0.82, 0.78, 0.3), Color(0.12, 0.2, 0.32, 0.3), Color(0.5, 0.68, 0.66, 0.35), Color(0.8, 0.78, 0.7, 0.4)][int(f[4]) % 4]
	const AF := 16
	match int(f[2]):
		0:                                             # sloop
			_hull(m, 10.0, 3.1, 1.15, hull)
			m.box(Vector3(0, 1.15, 0.4), 1.7, 0.5, 3.6, WHITE, AF)
			m.box(Vector3(0, 1.15, -0.8), 0.13, 12.5, 0.13, TIN, AF)
			m.box(Vector3(0, 2.35, 1.4), 0.3, 0.34, 4.4, Color(0.10, 0.22, 0.36, 0.8), AF)
			m.box(Vector3(0, 13.65, -0.8), 0.2, 0.2, 0.2, Color(1.0, 0.93, 0.8), AF + KeysMesh.LAMP)
			if near:
				m.kind = AF
				for e: Vector3 in [Vector3(0, 1.2, -4.9), Vector3(0, 1.2, 4.7), Vector3(1.4, 1.1, -0.6), Vector3(-1.4, 1.1, -0.6)]:
					m.beam(Vector3(0, 13.4, -0.8), e, Vector3(0.018, 0, 0), Vector3(0, 0, 0.018), STEEL, false)
				for s: float in [-1.0, 1.0]:
					m.side_pane(Vector3(s * 0.87, 1.42, 0.2), 1.6, 0.2, s, Color(0.05, 0.05, 0.05), AF + KeysMesh.WINDOW)
		1:                                             # flats skiff with a poling platform
			_hull(m, 6.2, 2.2, 0.7, hull)
			m.box(Vector3(0, 0.7, 0.4), 0.8, 0.95, 0.7, WHITE, AF)
			for s: float in [-1.0, 1.0]:
				m.box(Vector3(s * 0.7, 0.7, 2.3), 0.06, 1.6, 0.06, TIN, AF)
				m.box(Vector3(s * 0.55, 0.7, 0.4), 0.05, 1.9, 0.05, TIN, AF)
			m.box(Vector3(0, 2.3, 2.3), 1.5, 0.06, 0.9, WHITE, AF)
			m.box(Vector3(0, 2.6, 0.4), 1.5, 0.06, 1.8, Color(0.12, 0.35, 0.42, 0.8), AF)
			m.box(Vector3(0, 0.2, 3.2), 0.45, 1.3, 0.55, Color(0.08, 0.08, 0.09, 0.4), AF)
		_:                                             # shrimper with its outriggers up
			_hull(m, 17.0, 5.4, 2.3, hull)
			m.box(Vector3(0, 2.2, -3.0), 3.4, 2.3, 4.6, WHITE, AF)
			m.box(Vector3(0, 4.5, -3.4), 2.8, 1.9, 2.6, WHITE, AF)
			m.window(Vector3(0, 5.5, -4.7), 2.3, 0.9, -1.0, WHITE)
			m.box(Vector3(0, 2.2, 0.8), 0.24, 9.5, 0.24, TIN, AF)
			m.kind = AF
			for s: float in [-1.0, 1.0]:
				m.beam(Vector3(s * 1.0, 2.6, 0.6), Vector3(s * 4.6, 12.0, 0.6), Vector3(0.08, 0, 0), Vector3(0, 0, 0.08), TIN, false)
				m.beam(Vector3(0, 11.4, 0.8), Vector3(s * 4.6, 12.0, 0.6), Vector3(0, 0.03, 0), Vector3(0, 0, 0.03), STEEL, false)
				m.box(Vector3(s * 2.0, 6.5, -3.4), 0.2, 0.2, 0.2, Color(0.2, 1.0, 0.4) if s > 0 else Color(1.0, 0.2, 0.15), AF + KeysMesh.LAMP)
			m.box(Vector3(0, 11.6, 0.8), 0.3, 0.25, 0.3, Color(1.0, 0.9, 0.7), AF + KeysMesh.LAMP)
			m.box(Vector3(0, 4.2, 0.4), 1.2, 0.1, 0.3, Color(1.0, 0.85, 0.6), AF + KeysMesh.LAMP)
	m.xf = Transform3D.IDENTITY
	m.kind = KeysMesh.STUCCO

static func _hull(m: RouteMesh, l: float, w: float, h: float, col: Color) -> void:
	m.kind = 16
	var rows: Array[Vector3] = [Vector3(-0.5, 0.02, 1.22), Vector3(-0.32, 0.62, 1.08), Vector3(-0.05, 1.0, 1.0), Vector3(0.28, 0.97, 0.96), Vector3(0.5, 0.78, 0.98)]
	for i in 4:
		var a := rows[i]
		var b := rows[i + 1]
		var za := a.x * l
		var zb := b.x * l
		var wa := a.y * w * 0.5
		var wb := b.y * w * 0.5
		for s: float in [-1.0, 1.0]:
			var p0 := Vector3(s * wa, a.z * h, za)
			var p1 := Vector3(s * wb, b.z * h, zb)
			var q0 := Vector3(s * wa * 0.7, -0.45, za * 0.92)
			var q1 := Vector3(s * wb * 0.7, -0.45, zb * 0.98)
			if s > 0.0:
				m.quad(p1, p0, q0, q1, col)
			else:
				m.quad(p0, p1, q1, q0, col)
		m.quad(Vector3(-wa, a.z * h - 0.12, za), Vector3(wa, a.z * h - 0.12, za), Vector3(wb, b.z * h - 0.12, zb), Vector3(-wb, b.z * h - 0.12, zb), Color(0.6, 0.56, 0.48, 0.6))
	var e := rows[4]
	m.quad(Vector3(-e.y * w * 0.5, e.z * h, l * 0.5), Vector3(e.y * w * 0.5, e.z * h, l * 0.5), Vector3(e.y * w * 0.35, -0.45, l * 0.49), Vector3(-e.y * w * 0.35, -0.45, l * 0.49), col)

# ---------------------------------------------------------------- the end of the road

func _finale(part: Part, m: RouteMesh, ox: int, oz: int) -> void:
	var pad: Dictionary = d.meta.pads[1]
	var f := d.tangent(d.count - 1)
	f = Vector3(f.x, 0, f.z).normalized()
	var c := Vector3(pad.x - ox, pad.y, pad.z - oz) + f * (float(pad.r) + 7.5)
	m.xf = Transform3D(Basis(f.cross(Vector3.UP), Vector3.UP, -f), c)      # +z looks back up the street
	m.rand = 0.3
	m.kind = KeysMesh.STUCCO
	m.box(Vector3(0, -3.5, 0), 12, 3.55, 12, CONC)
	for s: float in [-1.0, 1.0]:                                        # sea wall
		m.box(Vector3(0, 0, -5.8), 12, 0.7, 0.4, CONC)
		m.box(Vector3(s * 5.8, 0, 0), 0.4, 0.7, 12, CONC)
	# A channel buoy hauled ashore: bands of colour, bellied and lit from below.
	var prof: Array[Vector3] = [Vector3(1.75, 0.0, 0), Vector3(1.75, 0.55, 1), Vector3(1.62, 1.25, 1), Vector3(1.60, 2.75, 2), Vector3(1.45, 3.35, 3), Vector3(1.0, 3.85, 1), Vector3(0.42, 4.15, 0), Vector3(0.30, 4.9, 0)]
	var band: Array[Color] = [Color(0.03, 0.03, 0.035, 0.45), Color(0.80, 0.62, 0.06, 0.4), Color(0.62, 0.05, 0.04, 0.4), Color(0.03, 0.03, 0.035, 0.45)]
	var n := 28
	for i in prof.size() - 1:
		var p := prof[i]
		var q := prof[i + 1]
		for k in n:
			var a0 := TAU * k / n
			var a1 := TAU * (k + 1) / n
			var u0 := Vector3(cos(a0), 0, sin(a0))
			var u1 := Vector3(cos(a1), 0, sin(a1))
			m.quad(u1 * q.x + Vector3.UP * q.y, u0 * q.x + Vector3.UP * q.y, u0 * p.x + Vector3.UP * p.y, u1 * p.x + Vector3.UP * p.y, band[int(q.z)])
	m.box(Vector3(0, 4.9, 0), 0.5, 0.45, 0.5, Color(1.0, 0.35, 0.12), KeysMesh.LAMP)
	for k in n:
		var a0 := TAU * k / n
		var a1 := TAU * (k + 1) / n
		m.kind = KeysMesh.NEON
		m.beam(Vector3(cos(a0), 0, sin(a0)) * 2.15 + Vector3.UP * 0.12, Vector3(cos(a1), 0, sin(a1)) * 2.15 + Vector3.UP * 0.12, Vector3.UP * 0.04, Vector3(cos(a0), 0, sin(a0)) * 0.04, NEONS[1], false)
	m.kind = KeysMesh.STUCCO
	for e: Array in [["LAST LIGHT", 3.02, 0.44, Color(1, 0.95, 0.85)], ["END OF THE ROAD", 2.35, 0.34, Color(1, 0.95, 0.85)], ["ALL WATER FROM HERE", 1.85, 0.22, Color(1.0, 0.8, 0.3)], ["KEY WEST", 0.92, 0.42, Color(0.05, 0.05, 0.05)]]:
		part.texts.append([m.xf * Transform3D(Basis.IDENTITY, Vector3(0, e[1], 1.72)), e[0], e[3], e[2], 1.0])
	part.lamps.append(m.xf * Vector3(0, 6.5, 3.0))
	part.lamp_colors.append(WARM)
	m.xf = Transform3D.IDENTITY
