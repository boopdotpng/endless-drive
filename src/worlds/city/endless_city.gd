extends "res://src/worlds/shared_gen/stream_world.gd"
## Endless downtown. city_map.gd decides what is where; this turns one lattice cell into geometry.
## --place= core market glow old stacks (districts) or
##          plaza parking skyway ramp underpass alley boulevard (nearest one to the origin).

const CityMap := preload("res://src/worlds/city/city_map.gd")
const Towers := preload("res://src/worlds/shared_gen/towers.gd")
const Garage := CityMap.Garage
const S := CityMap.S
const NEAR := 780.0           ## Full cells within this distance.
const FAR := 3800.0           ## Tower silhouettes out to here.
const GROUP := 4              ## Cells per side of one far chunk.

var _spawn := Transform3D.IDENTITY
var _spawn_cell := Vector2i.ZERO

func _ready() -> void:
	setup()
	_find_spawn(args.get("place", "glow"))

# --- Spawn ---------------------------------------------------------------------
func _find_spawn(place: String) -> void:
	for ring in 40:
		for i in range(-ring, ring + 1):
			for j in range(-ring, ring + 1):
				if maxi(absi(i), absi(j)) != ring:
					continue
				var m := CityMap.new(map_seed, i, j)
				if _try_spawn(m, i, j, place):
					_spawn.origin += Vector3(i * S, 0, j * S)
					_spawn_cell = Vector2i(i, j)
					return
	push_error("No spawn for place " + place)

func _try_spawn(m: CityMap, i: int, j: int, place: String) -> bool:
	if place == "plaza" and m.block_kind(i, j) == "plaza":
		var p := m.patch(i, j)
		var a := p.at(0.12, 0.86)
		_spawn = pose(m.v3(a, CityMap.KERB), m.v3(p.at(0.5, 0.6)) - m.v3(a))
		return true
	if place == "parking" and m.block_kind(i, j) == "parking":
		var g := m.garage(i, j, m.patch(i, j))
		_spawn = pose(g.p(-g.hx + 4.0, 0.0, Garage.FLOOR * 2.0), g.p(0, 0, 0) - g.p(-1, 0, 0))
		return true
	for axis in 2:
		var e := m.edge(axis, i, j)
		var ok := false
		var u := 1.75
		var s := e.t0 + 6.0
		match place:
			"skyway": ok = e.ea > 0.0 and e.eb > 0.0
			"ramp": ok = e.ea == 0.0 and e.eb > 0.0
			"underpass": ok = e.ea == 0.0 and e.eb < 0.0
			"alley": ok = e.w == CityMap.W_ALLEY
			"boulevard": ok = e.w == CityMap.W_AVE and not e.split() and absf(e.dir(0).angle_to(e.dir(e.length))) > 0.22
			_: ok = m.district(i, j) == place and m.district(i + 1, j + 1) == place and e.w >= CityMap.W_STREET and not e.split()
		if place == "alley":
			u = 0.0
		if ok:
			var a := e.at(s, u)
			_spawn = pose(m.v3(a, e.rise(s) if e.w == CityMap.W_AVE else 0.0), Vector3(e.dir(s).x, 0, e.dir(s).y))
			return true
	return false

func get_spawn() -> Transform3D:
	return Transform3D(_spawn.basis, _spawn.origin - Vector3(Game.origin_x, 0, Game.origin_z))

# --- Streaming -------------------------------------------------------------------
## Keys: Vector3i(i, j, 0) full cell; Vector3i(I, J, 1) group of far silhouettes.
func wanted_keys(x: float, z: float) -> Array:
	var ranked := []
	var ci := floori(x / S)
	var cj := floori(z / S)
	var n := int(NEAR / S) + 1
	var v: Vector3 = Game.car.linear_velocity if Game.car else Vector3.ZERO
	var fx := x + clampf(v.x, -60, 60) * 1.5
	var fz := z + clampf(v.z, -60, 60) * 1.5
	for i in range(ci - n, ci + n + 1):
		for j in range(cj - n, cj + n + 1):
			var d := Vector2((i + 0.5) * S - x, (j + 0.5) * S - z).length()
			# Hysteresis: a loaded cell is kept a little longer.
			if d < NEAR + (90.0 if chunks.has(Vector3i(i, j, 0)) else 0.0):
				ranked.append([Vector2((i + 0.5) * S - fx, (j + 0.5) * S - fz).length(), Vector3i(i, j, 0)])
	var gs := S * GROUP
	var gn := int(FAR / gs) + 1
	var gi := floori(x / gs)
	var gj := floori(z / gs)
	for i in range(gi - gn, gi + gn + 1):
		for j in range(gj - gn, gj + gn + 1):
			var d := Vector2((i + 0.5) * gs - x, (j + 0.5) * gs - z).length()
			if d < FAR + (300.0 if chunks.has(Vector3i(i, j, 1)) else 0.0):
				ranked.append([d * 0.45 + 120.0, Vector3i(i, j, 1)])
	ranked.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return ranked.map(func(a: Array) -> Vector3i: return a[1])

func spawn_keys() -> Array:
	var out := []
	for i in range(-1, 2):
		for j in range(-1, 2):
			out.append(Vector3i(_spawn_cell.x + i, _spawn_cell.y + j, 0))
	return out

func build(key: Variant) -> Chunk:
	var k: Vector3i = key
	var out := Chunk.new()
	if k.z == 1:
		_build_far(k, out)
		return out
	var b := Cell.new()
	b.mats = mats
	b.out = out
	b.m = CityMap.new(map_seed, k.x, k.y)
	out.ox = k.x * S
	out.oz = k.y * S
	out.radius = 170.0
	b.run(k.x, k.y)
	return out

func _build_far(k: Vector3i, out: Chunk) -> void:
	var gs := S * GROUP
	out.ox = k.x * gs
	out.oz = k.y * gs
	out.radius = gs * 0.8
	out.collide = false
	var kit := Kit.new()
	var m := CityMap.new(map_seed, k.x * GROUP, k.y * GROUP)
	for i in GROUP:
		for j in GROUP:
			var ci := m.i0 + i
			var cj := m.j0 + j
			var d: Dictionary = Towers.DISTRICTS[m.district(ci, cj)]
			for l: Array in m.lots(ci, cj, m.patch(ci, cj), d, m.lot_rng(ci, cj)):
				var r := RandomNumberGenerator.new()
				r.seed = l[3]
				var gy := m.y(Towers.center(l[0]))
				Towers.proxy(kit, l[0], gy, l[2], d, r)
				var vr := RandomNumberGenerator.new()
				vr.seed = l[3]
				var vols := Towers.volumes(l[0], l[2], d, vr)
				Cell.dress_skyscraper(kit, l[0], gy, l[2], d, vols, l[3], true)
	# Dark ground well below street level, so far gaps never show sky.
	kit.s("sidewalk").quad(Vector3(0, -12, 0), Vector3(gs, -12, 0), Vector3(gs, -12, gs), Vector3(0, -12, gs), Vector3.UP, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Color(0.2, 0.2, 0.22))
	out.meshes = [[kit.commit(mats), 0.0, false]]

# --- One cell (worker thread) --------------------------------------------------------
class Cell:
	const Garage := CityMap.Garage
	const KERB := CityMap.KERB
	const WALK := CityMap.WALK
	const PLAIN := Color(1, 1, 0, 1)
	const CONCRETE := Color(0.2, 0.2, 0.215)
	const STEEL := Color(0.09, 0.095, 0.11)
	const SODIUM := Color(1.0, 0.5, 0.16)
	const MERCURY := Color(0.55, 0.95, 0.85)
	var mats: Dictionary
	var out: Chunk
	var m: CityMap
	var i: int
	var j: int
	var k := Kit.new()
	var d := Kit.new()
	var walls := Kit.new()     ## Collision for buildings and props, separate from the road.
	var r := RandomNumberGenerator.new()
	var dist: Dictionary

	func run(ci: int, cj: int) -> void:
		i = ci
		j = cj
		r.seed = CityMap.Stream.hi(m.sd, i, j, 61)
		dist = Towers.DISTRICTS[m.district(i, j)]
		var arms := m.arms(i, j)
		_junction(arms)
		for a in 2:
			_street(arms[a][0])
		_lanes(arms)
		_block()
		out.shapes = [k.faces, walls.faces] if not walls.faces.is_empty() else [k.faces]
		out.meshes = [[k.commit(mats), 0.0, true], [d.commit(mats), 460.0, false]]

	# --- Surfaces -----------------------------------------------------------------
	func vert(f: Kit.Surf, p: Vector3, t: Vector2, t2: Vector2, c: Color) -> int:
		return f.vert(p, Vector3.UP, t, t2, c)

	## Triangles for drawing and collision at once.
	func tri(f: Kit.Surf, a: int, b: int, c: int) -> void:
		f.tri(a, b, c)
		k.faces.append_array([f.v[a], f.v[b], f.v[c]])

	## Road strip along an edge through the given stations and offsets.
	func _strip(e: CityMap.Edge, st: PackedFloat32Array, us: Array, rise: bool, lanes: int, flags: Color) -> void:
		var f := k.s("road")
		var mid: float = (us[0] + us[-1]) * 0.5
		var hw: float = (us[-1] - us[0]) * 0.5
		var n := us.size()
		var base := f.v.size()
		for q in st.size():
			var up := e.rise(st[q]) if rise else 0.0
			var c := e.at(st[q])
			var t := e.dir(st[q])
			for u: float in us:
				var p := c + Vector2(-t.y, t.x) * u
				vert(f, m.v3(p, up), Vector2(u - mid, st[q]), Vector2(hw, lanes), flags)
			if q > 0:
				for w in n - 1:
					var a := base + (q - 1) * n + w
					tri(f, a, a + 1, a + n + 1)
					tri(f, a, a + n + 1, a + n)

	## Upright wall along an edge at offset u, between two heights over the street. face points across the road.
	func _wall(surf: String, e: CityMap.Edge, st: PackedFloat32Array, u: float, lo: Callable, hi: Callable, face: float, t: Vector2, col: Color, solid := 0.0) -> void:
		var f := k.s(surf)
		for q in st.size() - 1:
			var a := m.v3(e.at(st[q], u))
			var b := m.v3(e.at(st[q + 1], u))
			var tt := e.dir(st[q])
			var l0 := Vector3(0, lo.call(st[q]), 0)
			var l1 := Vector3(0, lo.call(st[q + 1]), 0)
			var h0 := Vector3(0, hi.call(st[q]), 0)
			var h1 := Vector3(0, hi.call(st[q + 1]), 0)
			if h0.y - l0.y < 0.01 and h1.y - l1.y < 0.01:
				continue
			f.flat(a + l0, b + l1, b + h1, a + h0, Vector3(-tt.y, 0, tt.x) * face, t, col)
			if solid > 0.0:
				k.face_quad(a + l0, b + l1, b + h1 + Vector3(0, solid, 0), a + h0 + Vector3(0, solid, 0))

	## Pool of light laid over the slope of the street.
	func _pool(o: Vector2, x: Vector2, z: Vector2, col: Color, e: float, up := 0.03) -> void:
		var f := d.s("pool")
		var i0 := f.v.size()
		for a: float in [-1.0, 0.0, 1.0]:
			for b: float in [-1.0, 0.0, 1.0]:
				f.vert(m.v3(o + x * a + z * b, up), Vector3.UP, Vector2(a, b), Vector2(e, 0), col)
		for a in 2:
			for b in 2:
				var q := i0 + a * 3 + b
				f.tri(q, q + 1, q + 4)
				f.tri(q, q + 4, q + 3)

	# --- Junction --------------------------------------------------------------------
	func _junction(arms: Array) -> void:
		var f := k.s("road")
		var loop := PackedVector2Array()
		var holes := [] # Trench mouths: no plate edge there, a guard wall instead.
		for a in 4:
			var e: CityMap.Edge = arms[a][0]
			var s: float = e.t0 if arms[a][1] else e.length - e.t1
			var us: Array = CityMap.CROSS[e.w].duplicate()
			if not arms[a][1]:
				us.reverse()
			for u: float in us:
				loop.append(e.at(s, u))
			var c := m.corner(arms[a], arms[(a + 1) % 4])
			for q in range(1, c.size() - 1):
				loop.append(c[q])
			var lv := e.ea if arms[a][1] else e.eb
			if lv < 0.0:
				holes.append([e, s, a])
			_crossing(e, s, arms[a][1], lv)
		var o := m.node(i, j)
		# Rings of inner points let the plate follow the hill; triangles outside the kerb line are dropped.
		var pts := loop.duplicate()
		pts.append(o)
		for sc: float in [0.72, 0.4]:
			for q in range(0, loop.size(), 2):
				var v := o + (loop[q] - o) * sc
				if Geometry2D.is_point_in_polygon(v, loop):
					pts.append(v)
		var base := f.v.size()
		for q in pts:
			vert(f, m.v3(q), q, Vector2(10, 1), PLAIN)
		var del := Geometry2D.triangulate_delaunay(pts)
		for q in range(0, del.size(), 3):
			if Geometry2D.is_point_in_polygon((pts[del[q]] + pts[del[q + 1]] + pts[del[q + 2]]) / 3.0, loop):
				tri(f, base + del[q], base + del[q + 1], base + del[q + 2])
		for hq: Array in holes:
			var e: CityMap.Edge = hq[0]
			var s: float = hq[1]
			var c := m.v3(e.at(s))
			var t := Vector3(e.dir(s).x, 0, e.dir(s).y)
			var x := Vector3(-t.z, 0, t.x)
			k.s("prop").box(c + Vector3(0, 0.45, 0), x * 7.5, Vector3(0, 0.55, 0), t * 0.2, Vector2(0.8, 0), CONCRETE)
			k.face_box(c + Vector3(0, 1.0, 0), x * 7.5, Vector3(0, 1.1, 0), t * 0.2)
			k.s("prop").box(c - Vector3(0, 0.55, 0), x * 7.5, Vector3(0, 0.5, 0), t * 0.3, Vector2(0.8, 0), CONCRETE, true)
			var inward := t * (-1.0 if arms[hq[2]][1] else 1.0) # From the street towards the node.
			k.s("strip_cyan").box(c - Vector3(0, 0.4, 0) - inward * 0.33, x * 7.2, Vector3(0, 0.07, 0), t * 0.03, Vector2.ZERO, Color.WHITE)
		if holes.is_empty() and r.randf() < dist.steam * 0.5:
			d.steam(m.v3(o + Vector2(r.randf_range(-4, 4), r.randf_range(-4, 4))), 3.2, 7.0, Color(Towers.neon(dist, r), r.randf()))

	## Zebra bars across the mouth of an arm.
	func _crossing(e: CityMap.Edge, s: float, starts: bool, lv: float) -> void:
		if e.w < CityMap.W_LANE:
			return
		var t := e.dir(s) * (1.0 if starts else -1.0)
		var o := e.at(s) - t * 2.2
		var x := Vector2(-t.y, t.x)
		var u := -e.w + 0.7
		while u < e.w - 0.5:
			if not (lv < 0.0 and absf(u) < 7.8):
				var c := o + x * u
				var q := [c - x * 0.27 - t * 1.5, c + x * 0.27 - t * 1.5, c + x * 0.27 + t * 1.5, c - x * 0.27 + t * 1.5]
				d.s("prop").flat(m.v3(q[0], 0.015), m.v3(q[1], 0.015), m.v3(q[2], 0.015), m.v3(q[3], 0.015), Vector3.UP, Vector2(0.6, 0), Color(0.36, 0.36, 0.34))
			u += 1.1

	# --- Streets -----------------------------------------------------------------------
	func _street(e: CityMap.Edge) -> void:
		var st := e.stations()
		var cross: Array = CityMap.CROSS[e.w]
		if e.w == CityMap.W_AVE and e.split():
			_split_avenue(e, st)
		elif e.w == CityMap.W_AVE:
			_strip(e, st, cross, false, 8, Color(0, 0, 0, 1))
		else:
			var lanes: int = CityMap.LANE_U[e.w].size() * 2
			_strip(e, st, cross, false, maxi(lanes, 1), PLAIN if lanes == 0 else Color(0, 0, 0, 1))
		_street_dressing(e)

	func _split_avenue(e: CityMap.Edge, st: PackedFloat32Array) -> void:
		_strip(e, st, [7.5, 15.0], false, 2, Color(1, 0, 0, 1))
		# Left frontage runs the other way; flipping u keeps the paint on the driver's side.
		_strip(e, st, [-15.0, -7.5], false, 2, Color(1, 0, 0, 1))
		var mid := PackedFloat32Array()
		if e.ea != 0.0:
			for q in int(e.t0 / 5.0) + 1:
				mid.append(e.t0 * q / (int(e.t0 / 5.0) + 1))
		mid.append_array(st)
		if e.eb != 0.0:
			var n := int(e.t1 / 5.0) + 1
			for q in range(1, n + 1):
				mid.append(e.length - e.t1 + e.t1 * q / n)
		_strip(e, mid, [-7.5, 0.0, 7.5], true, 4, Color(0, 0, 0, 1))
		var up := maxf(e.ea, e.eb) > 0.0
		var conc := Vector2(0.75, 0)
		var strip: String = dist.strip
		if up:
			# Deck: parapets, fascia, soffit where it is high, solid ramp walls where it is low.
			var lo := func(s: float) -> float: return e.rise(s) - 0.75 if e.rise(s) > 4.3 else -0.6
			for sg: float in [-1.0, 1.0]:
				_wall("prop", e, mid, 7.5 * sg, lo, func(s: float) -> float: return e.rise(s) + 0.9, sg, conc, CONCRETE, 1.3)
				_wall("prop", e, mid, 7.18 * sg, func(s: float) -> float: return e.rise(s), func(s: float) -> float: return e.rise(s) + 0.9, -sg, conc, CONCRETE)
				_wall(strip, e, mid, 7.16 * sg, func(s: float) -> float: return e.rise(s) + 0.66, func(s: float) -> float: return e.rise(s) + 0.74, -sg, conc, Color.WHITE)
				_wall(strip, e, mid, 7.53 * sg, func(s: float) -> float: return e.rise(s) - 0.35, func(s: float) -> float: return e.rise(s) - 0.2, sg, conc, Color.WHITE)
			var p := k.s("prop")
			var high := PackedFloat32Array()
			for q in mid.size() - 1:
				var a := mid[q]
				var b := mid[q + 1]
				for sg: float in [-1.0, 1.0]: # Parapet caps
					p.flat(m.v3(e.at(a, 7.18 * sg), e.rise(a) + 0.9), m.v3(e.at(b, 7.18 * sg), e.rise(b) + 0.9), m.v3(e.at(b, 7.5 * sg), e.rise(b) + 0.9), m.v3(e.at(a, 7.5 * sg), e.rise(a) + 0.9), Vector3.UP, conc, CONCRETE)
				if e.rise(a) > 4.3 and e.rise(b) > 4.3:
					p.flat(m.v3(e.at(a, -7.5), e.rise(a) - 0.75), m.v3(e.at(a, 7.5), e.rise(a) - 0.75), m.v3(e.at(b, 7.5), e.rise(b) - 0.75), m.v3(e.at(b, -7.5), e.rise(b) - 0.75), Vector3.DOWN, conc, CONCRETE * 0.6)
			for s in st:
				if e.rise(s) > 4.3:
					high.append(s)
			if high.size() > 1: # Street under the deck, and the wall that closes the solid ramp.
				_strip(e, high, [-7.5, 0.0, 7.5], false, 1, PLAIN)
				for s: float in [high[0], high[high.size() - 1]]:
					var at_end := (s == high[0] and e.ea == 0.0) or (s == high[high.size() - 1] and e.eb == 0.0)
					if at_end:
						var a := m.v3(e.at(s, -7.5))
						var b := m.v3(e.at(s, 7.5))
						var hh := Vector3(0, e.rise(s) - 0.7, 0)
						p.flat(a, b, b + hh, a + hh, Vector3(e.dir(s).x, 0, e.dir(s).y) * (1.0 if e.ea == 0.0 else -1.0), conc, CONCRETE * 0.7)
						k.face_quad(a, b, b + hh, a + hh)
				var s := high[0] + 8.0
				while s < high[high.size() - 1] - 4.0:
					var o := m.v3(e.at(s))
					var t := Vector3(e.dir(s).x, 0, e.dir(s).y)
					var x := Vector3(-t.z, 0, t.x)
					var top := e.rise(s) - 0.75
					p.box(o + Vector3(0, top * 0.5, 0), x * 0.6, Vector3(0, top * 0.5, 0), t * 0.9, conc, CONCRETE * 0.8)
					p.box(o + Vector3(0, top - 0.35, 0), x * 5.5, Vector3(0, 0.35, 0), t * 0.9, conc, CONCRETE * 0.8, true)
					walls.face_box(o + Vector3(0, 2, 0), x * 0.6, Vector3(0, 2, 0), t * 0.9)
					k.s(strip).box(o + Vector3(0, top * 0.5, 0) + x * 0.62, x * 0.02, Vector3(0, top * 0.36, 0), t * 0.07, Vector2.ZERO, Color.WHITE)
					k.s(strip).box(o + Vector3(0, top * 0.5, 0) - x * 0.62, x * 0.02, Vector3(0, top * 0.36, 0), t * 0.07, Vector2.ZERO, Color.WHITE)
					s += 22.0
			_nose(e, st, up)
		else:
			# Trench: retaining walls, a parapet at street level, lights along the sides.
			var ends := [e.t0 if e.ea != 0.0 else -1.0, e.length - e.t1 if e.eb != 0.0 else -1.0]
			for sg: float in [-1.0, 1.0]:
				_wall("prop", e, mid, 7.45 * sg, func(s: float) -> float: return e.rise(s), func(_s: float) -> float: return 0.0, -sg, Vector2(0.5, 0), CONCRETE * 0.9, 0.0)
				for q in mid.size() - 1:
					var a := m.v3(e.at(mid[q], 7.45 * sg))
					var b := m.v3(e.at(mid[q + 1], 7.45 * sg))
					k.face_quad(a + Vector3(0, e.rise(mid[q]) - 0.2, 0), b + Vector3(0, e.rise(mid[q + 1]) - 0.2, 0), b, a)
				_wall("strip_white", e, mid, 7.42 * sg, func(s: float) -> float: return e.rise(s) + 2.9 if e.rise(s) < -3.6 else 0.0, func(s: float) -> float: return e.rise(s) + 3.0 if e.rise(s) < -3.6 else 0.0, -sg, conc, Color.WHITE)
				_wall(strip, e, st, 7.43 * sg, func(s: float) -> float: return e.rise(s) + 0.5 if e.rise(s) < -0.8 else 0.0, func(s: float) -> float: return e.rise(s) + 0.6 if e.rise(s) < -0.8 else 0.0, -sg, conc, Color.WHITE)
				for w: Array in [[7.5, 1.0], [7.2, -1.0]]:
					_wall("prop", e, st, w[0] * sg, func(_s: float) -> float: return 0.0, func(_s: float) -> float: return 0.85, w[1] * sg, conc, CONCRETE, 1.4)
				for q in st.size() - 1:
					k.s("prop").flat(m.v3(e.at(st[q], 7.2 * sg), 0.85), m.v3(e.at(st[q + 1], 7.2 * sg), 0.85), m.v3(e.at(st[q + 1], 7.5 * sg), 0.85), m.v3(e.at(st[q], 7.5 * sg), 0.85), Vector3.UP, conc, CONCRETE)
			for q in mid.size() - 1: # Ceiling under the junction
				if (ends[0] > 0.0 and mid[q + 1] <= ends[0] + 0.01) or (ends[1] > 0.0 and mid[q] >= ends[1] - 0.01):
					var a := mid[q]
					var b := mid[q + 1]
					k.s("prop").flat(m.v3(e.at(a, -7.5), -0.5), m.v3(e.at(a, 7.5), -0.5), m.v3(e.at(b, 7.5), -0.5), m.v3(e.at(b, -7.5), -0.5), Vector3.DOWN, Vector2(0.7, 0), CONCRETE * 0.6)
					var c := (a + b) * 0.5
					var t := Vector3(e.dir(c).x, 0, e.dir(c).y)
					for u: float in [-3.5, 3.5]:
						k.s("strip_white").box(m.v3(e.at(c, u), -0.58), Vector3(-t.z, 0, t.x) * 0.1, Vector3(0, 0.04, 0), t * 1.3, Vector2.ZERO, Color.WHITE, true)
					out.lamps.append(m.v3(e.at(c), -1.6))
					out.lamp_colors.append(Color(0.72, 0.88, 1.0, 0.5))
			_nose(e, st, up)

	## Lit chevron cushions where the middle lanes leave the street.
	func _nose(e: CityMap.Edge, st: PackedFloat32Array, _up: bool) -> void:
		var s := st[0] if e.ea == 0.0 else st[st.size() - 1]
		if e.ea != 0.0 and e.eb != 0.0:
			return
		var t := Vector3(e.dir(s).x, 0, e.dir(s).y)
		for sg: float in [-1.0, 1.0]:
			var o := m.v3(e.at(s, 7.35 * sg), 0.5)
			k.s("prop").box(o, Vector3(-t.z, 0, t.x) * 0.3, Vector3(0, 0.5, 0), t * 0.7, Vector2(0.6, 0), Color(0.5, 0.33, 0.02))
			k.s("strip_amber").box(o + Vector3(0, 0.52, 0), Vector3(-t.z, 0, t.x) * 0.3, Vector3(0, 0.04, 0), t * 0.7, Vector2.ZERO, Color.WHITE)
			walls.face_box(o, Vector3(-t.z, 0, t.x) * 0.3, Vector3(0, 0.5, 0), t * 0.7)

	func _street_dressing(e: CityMap.Edge) -> void:
		# The block on each side: is there a building to hang things from?
		var right := m.block_kind(e.i, e.j)
		var left := m.block_kind(e.i, e.j - 1) if e.axis == 0 else m.block_kind(e.i - 1, e.j)
		if e.axis == 1:
			var q := right
			right = left
			left = q
		var both := right == "lots" and left == "lots"
		var g := k.s("glow")
		var p := k.s("prop")
		var x1 := e.length - e.t1
		var ave := e.w == CityMap.W_AVE
		var lamp := SODIUM if ave else (MERCURY if m.h(e.i, e.j, e.axis, 62) < 0.5 else SODIUM)
		var s := e.t0 + 4.0 + r.randf() * 4.0
		while s < x1 - 3.0:
			var o := e.at(s)
			var t := Vector3(e.dir(s).x, 0, e.dir(s).y)
			var x := Vector3(-t.z, 0, t.x)
			if ave:
				for sg: float in [-1.0, 1.0]:
					var f := m.v3(e.at(s, sg * (e.w + 0.7)), KERB)
					p.strut(f, f + Vector3(0, 8.6, 0), 0.2, Vector2(0.4, 0.7), STEEL)
					var tip := f + Vector3(0, 8.9, 0) - x * sg * 3.6
					p.strut(f + Vector3(0, 8.6, 0), tip, 0.14, Vector2(0.4, 0.7), STEEL)
					g.box(tip - Vector3(0, 0.08, 0), x * 0.42, Vector3(0, 0.06, 0), t * 0.17, Vector2(9, 0), lamp, true)
					walls.face_box(f + Vector3(0, 1.5, 0), x * 0.1, Vector3(0, 1.5, 0), t * 0.1)
					_pool(e.at(s, sg * 11.0), Vector2(x.x, x.z) * 8.0, Vector2(t.x, t.z) * 12.0, lamp, 0.12)
					out.lamps.append(tip - Vector3(0, 1.4, 0))
					out.lamp_colors.append(Color(lamp, 1))
				s += 33.0
			else:
				# Lamps strung across the street.
				var hh := 6.9
				var a := m.v3(e.at(s, -e.w - WALK), hh + 0.7)
				var b := m.v3(e.at(s, e.w + WALK), hh + 0.7)
				var c := m.v3(o, hh)
				if both:
					p.strut(a, c, 0.05, Vector2(0.6, 0.3), STEEL)
					p.strut(b, c, 0.05, Vector2(0.6, 0.3), STEEL)
				else:
					var f := m.v3(e.at(s, e.w + 0.6), KERB)
					p.strut(f, f + Vector3(0, hh, 0), 0.17, Vector2(0.4, 0.7), STEEL)
					p.strut(f + Vector3(0, hh, 0), c + Vector3(0, 0.1, 0), 0.12, Vector2(0.4, 0.7), STEEL)
					walls.face_box(f + Vector3(0, 1.5, 0), x * 0.1, Vector3(0, 1.5, 0), t * 0.1)
				g.box(c, x * 0.3, Vector3(0, 0.08, 0), t * 0.3, Vector2(8, 1 if r.randf() < 0.06 else 0), Color(lamp, r.randf()), true)
				_pool(o, Vector2(x.x, x.z) * (e.w + 2.5), Vector2(t.x, t.z) * 11.0, lamp, 0.11)
				out.lamps.append(c - Vector3(0, 0.9, 0))
				out.lamp_colors.append(Color(lamp, 1))
				s += 31.0
		# Cables and lantern strings.
		if both and not ave:
			for q in int(9.0 * dist.cables):
				var a0 := r.randf_range(e.t0, x1)
				var a1 := clampf(a0 + r.randf_range(-12, 12), e.t0, x1)
				var y0 := r.randf_range(7.5, 11.0)
				var lit := r.randf() < 0.35
				var a := m.v3(e.at(a0, -e.w - WALK), y0)
				var b := m.v3(e.at(a1, e.w + WALK), y0 + r.randf_range(-1, 1))
				var col := Towers.neon(dist, r)
				var prev := a
				for n in range(1, 9):
					var t := n / 8.0
					var v := a.lerp(b, t) - Vector3(0, 4.0 * t * (1 - t) * 1.1, 0)
					d.s("prop").strut(prev, v, 0.045, Vector2(0.7, 0), Color(0.02, 0.02, 0.022))
					if lit and n < 8:
						d.s("glow").box(v - Vector3(0, 0.26, 0), Vector3(0.17, 0, 0), Vector3(0, 0.22, 0), Vector3(0, 0, 0.17), Vector2(2.6, 0), col, true)
					prev = v
		# Footbridge between towers.
		if both and dist.lot > 25.0 and r.randf() < 0.4:
			var c := lerpf(e.t0, x1, r.randf_range(0.3, 0.7))
			var o := e.at(c)
			var t := e.dir(c)
			var x := Vector2(-t.y, t.x) * (e.w + WALK + 6.0)
			var y0 := r.randf_range(15, 26)
			Towers.prism(k, PackedVector2Array([o - x - t * 2.2, o + x - t * 2.2, o + x + t * 2.2, o - x + t * 2.2]), m.y(o), y0, y0 + 3.6, 40.0, 0.9, Color(0.5, 0.5, 0.6, r.randf()), true)
			for sg: float in [-1.0, 1.0]:
				k.s(dist.strip).strut(m.v3(o, y0 - 0.1) - Vector3(x.x, 0, x.y) + Vector3(t.x, 0, t.y) * 2.3 * sg, m.v3(o, y0 - 0.1) + Vector3(x.x, 0, x.y) + Vector3(t.x, 0, t.y) * 2.3 * sg, 0.14, Vector2.ZERO, Color.WHITE)
		if r.randf() < dist.steam:
			var a := r.randf_range(e.t0, x1)
			d.steam(m.v3(e.at(a, r.randf_range(-0.7, 0.7) * e.w)) if not e.split() else m.v3(e.at(a, e.w - 1.0)), r.randf_range(1.8, 3.2), r.randf_range(4, 8), Color(Towers.neon(dist, r).lerp(lamp, 0.5), r.randf()))

	# --- Lanes ---------------------------------------------------------------------------
	func _lanes(arms: Array) -> void:
		var here := m.links(i, j, arms)
		var ends := [m.links(i + 1, j, m.arms(i + 1, j)), m.links(i, j + 1, m.arms(i, j + 1))]
		for a in 2:
			var e: CityMap.Edge = arms[a][0]
			var us: Array = CityMap.LANE_U[e.w]
			for dir in 2:
				for q in us.size():
					var l := Lane.new()
					l.id = CityMap.edge_lane(e, dir, q)
					l.width = 3.75 if e.w == CityMap.W_AVE else (3.5 if e.w == CityMap.W_STREET else 4.0)
					var mid := e.split() and q < 2
					l.speed = [22.0, 21.0, 15.0, 14.0][q] if e.w == CityMap.W_AVE else (13.0 if e.w == CityMap.W_STREET else 9.0)
					var same := func(b: int) -> bool: return b >= 0 and b < us.size() and (not e.split() or (b < 2) == (q < 2))
					l.left = CityMap.edge_lane(e, dir, q - 1) if same.call(q - 1) else -1
					l.right = CityMap.edge_lane(e, dir, q + 1) if same.call(q + 1) else -1
					var s0 := 0.0 if mid and e.ea != 0.0 else e.t0
					var s1 := e.length if mid and e.eb != 0.0 else e.length - e.t1
					var n := maxi(int(ceil((s1 - s0) / 6.0)), 2)
					var u: float = us[q] * (1.0 if dir == 0 else -1.0)
					var pts := PackedVector3Array()
					for w in n + 1:
						var s := lerpf(s0, s1, float(w) / n)
						pts.append(m.v3(e.at(s, u), e.rise(s) if mid else 0.0))
					if dir == 1:
						pts.reverse()
					l.points = pts
					for t: Array in (ends[a] if dir == 0 else here):
						if t[0] == l.id:
							l.next.append(t[2] if t[2] >= 0 else t[1])
					out.lanes.append(l)
		for t: Array in here:
			if t[2] < 0:
				continue
			var ei: CityMap.Edge = arms[t[3]][0]
			var eo: CityMap.Edge = arms[t[5]][0]
			var si := ei.t0 if arms[t[3]][1] else ei.length - ei.t1
			var so := eo.t0 if arms[t[5]][1] else eo.length - eo.t1
			var p := ei.at(si, CityMap.LANE_U[ei.w][t[4]] * (-1.0 if arms[t[3]][1] else 1.0))
			var q := eo.at(so, CityMap.LANE_U[eo.w][t[6]] * (1.0 if arms[t[5]][1] else -1.0))
			var di := ei.dir(si) * (-1.0 if arms[t[3]][1] else 1.0)
			var dq := eo.dir(so) * (1.0 if arms[t[5]][1] else -1.0)
			var c := p.distance_to(q) * 0.4
			var l := Lane.new()
			l.id = t[2]
			l.width = 3.4
			l.speed = lerpf(6.0, 13.0, clampf(di.dot(dq), 0.0, 1.0))
			l.next.append(t[1])
			var pts := PackedVector3Array()
			var c0 := p + di * c
			var c1 := q - dq * c
			var bend := CityMap.meet(p, di, q, dq)
			if absf(di.cross(dq)) > 0.3 and (bend - p).dot(di) > 0.0 and (q - bend).dot(dq) > 0.0:
				c0 = p.lerp(bend, 2.0 / 3.0) # Same curve as the kerb, so turns keep an even gap to it.
				c1 = q.lerp(bend, 2.0 / 3.0)
			for w in 9:
				pts.append(m.v3(p.bezier_interpolate(c0, c1, q, w / 8.0)))
			l.points = pts
			out.lanes.append(l)

	# --- Block -------------------------------------------------------------------------------
	## Kerb outline, clockwise seen from above, sharing every vertex with the road around it.
	func _outline() -> PackedVector2Array:
		var o := PackedVector2Array()
		var es := [m.edge(0, i, j), m.edge(1, i + 1, j), m.edge(0, i, j + 1), m.edge(1, i, j)]
		var nodes := [Vector2i(i + 1, j), Vector2i(i + 1, j + 1), Vector2i(i, j + 1), Vector2i(i, j)]
		var arm := [1, 2, 3, 0] # The corner at each node lies between this arm and the next, clockwise.
		for q in 4:
			var e: CityMap.Edge = es[q]
			var st := e.stations()
			if q >= 2:
				st.reverse()
			for s in st:
				o.append(e.at(s, e.w if q < 2 else -e.w))
			var ar := m.arms(nodes[q].x, nodes[q].y)
			var c := m.corner(ar[arm[q]], ar[(arm[q] + 1) % 4])
			for w in range(c.size() - 2, 0, -1):
				o.append(c[w])
		return o

	func _ring(f: Kit.Surf, pts: PackedVector2Array, up: float, col: Color) -> int:
		var base := f.v.size()
		for q in pts:
			vert(f, m.v3(q, up), q, Vector2(10, 1), col)
		return base

	func _bridge_rings(f: Kit.Surf, a: int, b: int, n: int) -> void:
		for q in n:
			var w := (q + 1) % n
			tri(f, a + q, a + w, b + w)
			tri(f, a + q, b + w, b + q)

	func _block() -> void:
		var kind := m.block_kind(i, j)
		var loop := _outline()
		var n := loop.size()
		var inner := []
		for off: float in [0.32, WALK]:
			var o := PackedVector2Array()
			for q in n:
				var t := (loop[(q + 1) % n] - loop[(q + n - 1) % n]).normalized()
				o.append(loop[q] + Vector2(-t.y, t.x) * off)
			inner.append(o)
		var f := k.s("sidewalk")
		var white := Color.WHITE
		var r0 := _ring(f, loop, 0.0, white)
		var r1 := _ring(f, inner[0], KERB, white) # A sloped kerb: rideable, never a jolt.
		var r2 := _ring(f, inner[1], KERB, white)
		_bridge_rings(f, r0, r1, n)
		_bridge_rings(f, r1, r2, n)
		var g := f if kind == "plaza" else k.s("road")
		var c := Towers.center(inner[1])
		var last := _ring(g, inner[1], KERB, white if kind == "plaza" else PLAIN)
		for sc: float in [0.66, 0.33]:
			var o := PackedVector2Array()
			for q: Vector2 in inner[1]:
				o.append(c + (q - c) * sc)
			var nx := _ring(g, o, KERB, white if kind == "plaza" else PLAIN)
			_bridge_rings(g, last, nx, n)
			last = nx
		var cv := vert(g, m.v3(c, KERB), c, Vector2(10, 1), white if kind == "plaza" else PLAIN)
		for q in n:
			tri(g, last + q, last + (q + 1) % n, cv)

		var patch := m.patch(i, j)
		for l: Array in m.lots(i, j, patch, dist, m.lot_rng(i, j)):
			var lot: PackedVector2Array = l[0]
			var lr := RandomNumberGenerator.new()
			lr.seed = l[3]
			var gy := m.y(Towers.center(lot))
			var vols := Towers.build(k, lot, gy, l[2], dist, lr)
			Cell.dress_skyscraper(k, lot, gy, l[2], dist, vols, l[3], false)
			var sgn := 1.0 if Towers.is_ccw(lot) else -1.0
			for w: Array in l[1]:
				var a := Towers.street_wall(lot, vols, w[0], w[1])
				var t: Vector2 = (a[1] - a[0]).normalized()
				Towers.dress_wall(d, a[0], a[1], Vector2(t.y, -t.x) * sgn, m.y((a[0] + a[1]) * 0.5) + KERB, a[2], dist, r)
			# Walls stop the car up to skyway height.
			var foot: PackedVector2Array = vols[0][0]
			for q in foot.size():
				var a := foot[q]
				var b := foot[(q + 1) % foot.size()]
				var top := minf(vols[0][2], 14.0)
				walls.face_quad(Vector3(a.x, gy - 2, a.y), Vector3(b.x, gy - 2, b.y), Vector3(b.x, gy + top, b.y), Vector3(a.x, gy + top, a.y))
			if r.randf() < 0.25 and l[2] > 18.0 and l[2] < 90.0 and dist.ads > 0.1: # Rooftop hologram
				var q := Towers.center(lot)
				var s := r.randf_range(8, 15)
				var ang := r.randf() * TAU
				d.panel("holo", Vector3(q.x, gy + l[2] + s * 0.6 + 1.0, q.y), Vector3(cos(ang), 0, sin(ang)), s, s, Kit.ad(r.randi() % 8), Color(1, 1, 1, r.randf()), 0.8)
		if kind == "plaza":
			_plaza(patch)
		elif kind == "parking":
			_garage(patch)

	func _plaza(p: CityMap.Patch) -> void:
		var o := p.at(0.5, 0.64)
		var g := k.s("glow")
		var pr := k.s("prop")
		var y := m.y(o) + KERB
		var col := Towers.neon(dist, r)
		var col2 := Towers.neon(dist, r)
		# Drum with a turning-light sculpture; round, so slides glance off it.
		var n := 20
		for tier: Array in [[5.0, 0.0, 0.75], [3.6, 0.75, 1.3], [1.1, 1.3, 11.0]]:
			for q in n:
				var a := Vector3(cos(TAU * q / n), 0, sin(TAU * q / n))
				var b := Vector3(cos(TAU * (q + 1) / n), 0, sin(TAU * (q + 1) / n))
				var c := Vector3(o.x, y, o.y)
				var lo := Vector3(0, tier[1] - (0.6 if tier[1] == 0.0 else 0.0), 0)
				var hi := Vector3(0, tier[2], 0)
				pr.flat(c + a * tier[0] + lo, c + b * tier[0] + lo, c + b * tier[0] + hi, c + a * tier[0] + hi, (a + b).normalized(), Vector2(0.35, 0.2), Color(0.1, 0.1, 0.12))
				pr.flat(c + a * tier[0] + hi, c + b * tier[0] + hi, c + hi, c + hi, Vector3.UP, Vector2(0.35, 0.2), Color(0.12, 0.12, 0.14))
				g.flat(c + a * (tier[0] + 0.03) + hi * 0.9, c + b * (tier[0] + 0.03) + hi * 0.9, c + b * (tier[0] + 0.03) + hi, c + a * (tier[0] + 0.03) + hi, (a + b).normalized(), Vector2(2.4, 0), col)
				if tier[0] == 5.0:
					walls.face_quad(c + a * 5.0 - Vector3(0, 0.6, 0), c + b * 5.0 - Vector3(0, 0.6, 0), c + b * 5.0 + Vector3(0, 3, 0), c + a * 5.0 + Vector3(0, 3, 0))
		for q in 3: # Halo rings
			var rad := 4.5 + q * 1.6
			var yy := y + 5.5 + q * 2.4
			for w in 28:
				var a := TAU * w / 28.0
				var b := TAU * (w + 1) / 28.0
				g.strut(Vector3(o.x + cos(a) * rad, yy + sin(a + q) * 0.8, o.y + sin(a) * rad), Vector3(o.x + cos(b) * rad, yy + sin(b + q) * 0.8, o.y + sin(b) * rad), 0.16, Vector2(2.4, 0), col if q % 2 == 0 else col2)
		for q in 2:
			var a := q * PI * 0.5 + 0.6
			d.panel("holo", Vector3(o.x, y + 19.0, o.y), Vector3(cos(a), 0, sin(a)), 13, 13, Kit.ad(r.randi() % 8), Color(1, 1, 1, r.randf()), 0.7)
		_pool(o, Vector2(17, 0), Vector2(0, 17), col, 0.2, KERB + 0.03)
		# Neon inlays run out from the centre; posts and stalls stay at the rim to keep the floor open.
		for q in 12:
			var a := TAU * q / 12.0
			var c0 := o + Vector2(cos(a), sin(a)) * 7.0
			var c1 := o + Vector2(cos(a), sin(a)) * 21.0
			var t := (c1 - c0).normalized().orthogonal() * 0.09
			d.s("glow").flat(m.v3(c0 - t, KERB + 0.02), m.v3(c1 - t, KERB + 0.02), m.v3(c1 + t, KERB + 0.02), m.v3(c0 + t, KERB + 0.02), Vector3.UP, Vector2(1.3, 0), col2)
		for q in 7:
			var v := p.at(lerpf(0.04, 0.96, q / 6.0), 0.985)
			var c := m.v3(v, KERB)
			pr.strut(c, c + Vector3(0, 5, 0), 0.16, Vector2(0.4, 0.6), STEEL)
			g.box(c + Vector3(0, 5.1, 0), Vector3(0.28, 0, 0), Vector3(0, 0.28, 0), Vector3(0, 0, 0.28), Vector2(6, 0), Color(1, 0.72, 0.42))
			_pool(v, Vector2(7, 0), Vector2(0, 7), Color(1, 0.65, 0.35), 0.14, KERB + 0.03)
			out.lamps.append(c + Vector3(0, 4.4, 0))
			out.lamp_colors.append(Color(1, 0.7, 0.4, 1))
		for q in 4: # Food stalls
			var v := p.at(0.2 + q * 0.2, 0.34)
			var c := m.v3(v, KERB)
			var t2 := p.at(0.25 + q * 0.2, 0.34) - p.at(0.15 + q * 0.2, 0.34)
			var t := Vector3(t2.x, 0, t2.y).normalized()
			var x := Vector3(-t.z, 0, t.x)
			var cc := Towers.neon(dist, r)
			pr.box(c + Vector3(0, 0.55, 0), t * 1.9, Vector3(0, 0.55, 0), x * 1.0, Vector2(0.6, 0.1), Color(cc * 0.2 + Color(0.03, 0.03, 0.03), 1))
			pr.box(c + Vector3(0, 2.7, 0), t * 2.3, Vector3(0, 0.1, 0), x * 1.5, Vector2(0.7, 0), Color(cc * 0.3, 1), true)
			for v2: Vector2 in [Vector2(-1.8, -0.9), Vector2(1.8, -0.9), Vector2(1.8, 0.9), Vector2(-1.8, 0.9)]:
				pr.strut(c + t * v2.x + x * v2.y, c + t * v2.x + x * v2.y + Vector3(0, 2.7, 0), 0.09, Vector2(0.4, 0.6), STEEL)
			g.box(c + Vector3(0, 2.5, 0), t * 1.8, Vector3(0, 0.05, 0), x * 0.1, Vector2(5, 0), Color(1, 0.75, 0.45), true)
			d.panel("sign", c + x * 1.52 + Vector3(0, 2.95, 0), x, 3.4, 0.85, Kit.shop(r.randi() % 28), cc, 2.4)
			d.panel("sign", c - x * 1.52 + Vector3(0, 2.95, 0), -x, 3.4, 0.85, Kit.shop(r.randi() % 28), cc, 2.4)
			_pool(v, Vector2(5, 0), Vector2(0, 5), cc.lerp(Color(1, 0.7, 0.4), 0.5), 0.25, KERB + 0.03)
			d.steam(c + Vector3(0, 2.8, 0), 1.2, 3.5, Color(1, 0.7, 0.4, r.randf()))
			walls.face_box(c + Vector3(0, 1, 0), t * 1.9, Vector3(0, 1, 0), x * 1.0)

	# --- Parking structure -----------------------------------------------------------------------
	func _garage(patch: CityMap.Patch) -> void:
		var g := m.garage(i, j, patch)
		var f := k.s("road")
		var p := k.s("prop")
		var hx := g.hx
		var hz := g.hz
		var top := (Garage.LEVELS - 1)
		var strip: String = dist.strip
		var gap := sin(Garage.FLAT) * Garage.RO # Half width of the opening onto the helix.
		var deck := func(a0: float, a1: float, b0: float, b1: float, up: float, lanes: int) -> void:
			var q := f.v.size()
			for v: Vector2 in [Vector2(a0, b0), Vector2(a1, b0), Vector2(a1, b1), Vector2(a0, b1)]:
				vert(f, g.p(v.x, v.y, up), Vector2(v.y - (b0 + b1) * 0.5, v.x), Vector2((b1 - b0) * 0.5, lanes), PLAIN)
			tri(f, q, q + 1, q + 2)
			tri(f, q, q + 2, q + 3)
		for l in Garage.LEVELS:
			var up := l * Garage.FLOOR
			deck.call(-hx, hx, -hz, hz, up, 1)
			# Landing between the deck edge and the ring.
			var arc := 6
			for q in arc:
				var a := lerpf(-Garage.FLAT, Garage.FLAT, float(q) / arc)
				var b := lerpf(-Garage.FLAT, Garage.FLAT, float(q + 1) / arc)
				var v := f.v.size()
				for w: Vector3 in [g.p(hx, sin(a) * Garage.RO, up), g.p(hx, sin(b) * Garage.RO, up), g.spiral(b, Garage.RO, up), g.spiral(a, Garage.RO, up)]:
					vert(f, w, Vector2(w.x, w.z), Vector2(5, 1), PLAIN)
				tri(f, v, v + 1, v + 2)
				tri(f, v, v + 2, v + 3)
			if l > 0:
				# Slab edge, soffit and guard rail.
				p.flat(g.p(-hx, -hz, up - 0.3), g.p(hx, -hz, up - 0.3), g.p(hx, hz, up - 0.3), g.p(-hx, hz, up - 0.3), Vector3.DOWN, Vector2(0.8, 0), CONCRETE * 0.7)
				var rim := [[Vector2(-hx, -hz), Vector2(hx, -hz)], [Vector2(hx, -hz), Vector2(hx, -gap)], [Vector2(hx, gap), Vector2(hx, hz)], [Vector2(hx, hz), Vector2(-hx, hz)], [Vector2(-hx, hz), Vector2(-hx, -hz)]]
				for e: Array in rim:
					var a := g.p(e[0].x, e[0].y, up)
					var b := g.p(e[1].x, e[1].y, up)
					var nn := (b - a).cross(Vector3.UP).normalized()
					p.box((a + b) * 0.5 + Vector3(0, 0.3, 0), (b - a) * 0.5, Vector3(0, 0.62, 0), nn * 0.12, Vector2(0.8, 0), CONCRETE, true)
					k.s(strip).box((a + b) * 0.5 + nn * 0.14 + Vector3(0, -0.12, 0), (b - a) * 0.5, Vector3(0, 0.06, 0), nn * 0.02, Vector2.ZERO, Color.WHITE)
					k.face_quad(a, b, b + Vector3(0, 2.0, 0), a + Vector3(0, 2.0, 0))
			if l < top: # Columns and tube lights
				var a := -hx + 2.0
				while a < hx:
					for b: float in [-hz + 0.5, -hz * 0.36, hz * 0.36, hz - 0.5]:
						p.box(g.p(a, b, up + Garage.FLOOR * 0.5), Vector3(g.x.x, 0, g.x.y) * 0.28, Vector3(0, Garage.FLOOR * 0.5, 0), Vector3(g.z.x, 0, g.z.y) * 0.28, Vector2(0.8, 0), CONCRETE)
						walls.face_box(g.p(a, b, up + 1.2), Vector3(g.x.x, 0, g.x.y) * 0.28, Vector3(0, 1.2, 0), Vector3(g.z.x, 0, g.z.y) * 0.28)
					for b: float in [-hz * 0.68, 0.0, hz * 0.68]:
						k.s("strip_white").box(g.p(a + 4.0, b, up + Garage.FLOOR - 0.38), Vector3(g.x.x, 0, g.x.y) * 1.1, Vector3(0, 0.04, 0), Vector3(g.z.x, 0, g.z.y) * 0.08, Vector2.ZERO, Color.WHITE, true)
					out.lamps.append(g.p(a + 4.0, 0, up + 2.6))
					out.lamp_colors.append(Color(0.8, 1.0, 0.9, 0.5))
					a += 8.4
				if l > 0 or true: # Bay lines
					var b := -hx + 3.0
					while b < hx - 2.0:
						for sg: float in [-1.0, 1.0]:
							d.s("prop").flat(g.p(b, sg * (hz - 5.2), up + 0.012), g.p(b + 0.1, sg * (hz - 5.2), up + 0.012), g.p(b + 0.1, sg * (hz - 0.4), up + 0.012), g.p(b, sg * (hz - 0.4), up + 0.012), Vector3.UP, Vector2(0.7, 0), Color(0.5, 0.5, 0.45))
						b += 2.6
		# Aprons ease the slab down into the ground on the three open sides.
		var ramp := [[Vector2(-hx, -hz), Vector2(hx, -hz), Vector2(0, -1)], [Vector2(-hx, hz), Vector2(hx, hz), Vector2(0, 1)], [Vector2(-hx, -hz), Vector2(-hx, hz), Vector2(-1, 0)]]
		for e: Array in ramp:
			var row := []
			for q in 9: # Level at the slab, steepening outward, so there is no lip to hit.
				var t := q / 8.0
				var h := -1.3 * t * t
				row.append([g.p(e[0].x + e[2].x * 14.0 * t, e[0].y + e[2].y * 14.0 * t, h), g.p(e[1].x + e[2].x * 14.0 * t, e[1].y + e[2].y * 14.0 * t, h)])
			for q in 8:
				var v := f.v.size()
				for w: Vector3 in [row[q][0], row[q][1], row[q + 1][1], row[q + 1][0]]:
					vert(f, w, Vector2(w.x, w.z), Vector2(5, 1), PLAIN)
				tri(f, v, v + 1, v + 2)
				tri(f, v, v + 2, v + 3)
		_helix(g, f, p, top)
		# Lamps on the open roof and over the forecourt.
		var spots := [[Vector2(-hx * 0.5, 0), top * Garage.FLOOR], [Vector2(hx * 0.5, 0), top * Garage.FLOOR]]
		for v: Vector2 in [Vector2(0.06, 0.06), Vector2(0.94, 0.06), Vector2(0.94, 0.94), Vector2(0.06, 0.94), Vector2(0.5, 0.03), Vector2(0.5, 0.97)]:
			spots.append([patch.at(v.x, v.y), -1.0])
		for e: Array in spots:
			var on_roof: bool = e[1] >= 0.0
			var c: Vector3 = g.p(e[0].x, e[0].y, e[1]) if on_roof else m.v3(e[0], KERB)
			var hh := 5.0 if on_roof else 8.0
			var lamp := MERCURY if on_roof else SODIUM
			p.strut(c, c + Vector3(0, hh, 0), 0.2, Vector2(0.4, 0.7), STEEL)
			walls.face_box(c + Vector3(0, 1, 0), Vector3(0.12, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 0.12))
			k.s("glow").box(c + Vector3(0, hh, 0), Vector3(0.6, 0, 0), Vector3(0, 0.08, 0), Vector3(0, 0, 0.6), Vector2(8, 0), lamp, true)
			if on_roof:
				d.pool(c + Vector3(0, 0.03, 0), Vector3(g.x.x, 0, g.x.y) * hx * 0.5, Vector3(g.z.x, 0, g.z.y) * hz, lamp, 0.4)
			else:
				_pool(e[0], Vector2(16, 0), Vector2(0, 16), lamp, 0.35, KERB + 0.03)
			out.lamps.append(c + Vector3(0, hh - 1.0, 0))
			out.lamp_colors.append(Color(lamp, 1))
		# Sign tower on the street side.
		var o := g.p(-hx - 0.4, -hz + 1.6, top * Garage.FLOOR + 3.2)
		var nn := -Vector3(g.x.x, 0, g.x.y)
		k.panel("sign", o, nn, 5.0, 5.0, Kit.icon(0), Color(0.1, 0.6, 1.0, 0.3), 3.0)
		p.box(o - nn * 0.3, Vector3(g.z.x, 0, g.z.y) * 2.6, Vector3(0, 2.6, 0), nn * 0.25, Vector2(0.5, 0.4), Color(0.02, 0.03, 0.05), true)
		k.panel("sign", g.p(0, hz + 0.2, Garage.FLOOR * 2.0 - 1.0), Vector3(g.z.x, 0, g.z.y), 9.0, 2.25, Kit.shop(28), Color(0.2, 0.8, 1.0, 0.3), 2.2)

	func _helix(g: Garage, f: Kit.Surf, p: Kit.Surf, top: int) -> void:
		var a0 := -Garage.FLAT
		var a1 := TAU * top + Garage.FLAT
		var n := top * 72 + 14
		var strip: String = dist.strip
		var prev := -1
		for q in n + 1:
			var a := lerpf(a0, a1, float(q) / n)
			var v := vert(f, g.spiral(a, Garage.RI), Vector2(-3.5, a * 10.0), Vector2(3.5, 2), PLAIN)
			vert(f, g.spiral(a, (Garage.RI + Garage.RO) * 0.5), Vector2(0, a * 10.0), Vector2(3.5, 2), PLAIN)
			vert(f, g.spiral(a, Garage.RO), Vector2(3.5, a * 10.0), Vector2(3.5, 2), PLAIN)
			if prev >= 0:
				for w in 2:
					tri(f, prev + w, prev + w + 1, v + w + 1)
					tri(f, prev + w, v + w + 1, v + w)
				var b := lerpf(a0, a1, float(q - 1) / n)
				var mid := (a + b) * 0.5
				var out_n := (g.spiral(mid, 2.0) - g.spiral(mid, 1.0)).normalized()
				var rail := Vector3(0, 0.9, 0)
				var drop := Vector3(0, -0.35, 0)
				var i0 := g.spiral(b, Garage.RI)
				var i1 := g.spiral(a, Garage.RI)
				var o0 := g.spiral(b, Garage.RO)
				var o1 := g.spiral(a, Garage.RO)
				p.flat(i0 + drop, i1 + drop, i1 + rail, i0 + rail, out_n, Vector2(0.8, 0), CONCRETE)
				p.flat(i0 + drop, i1 + drop, i1 + rail, i0 + rail, -out_n, Vector2(0.8, 0), CONCRETE)
				k.face_quad(i0, i1, i1 + rail * 2.2, i0 + rail * 2.2)
				p.flat(i0 + drop, i1 + drop, o1 + drop, o0 + drop, Vector3.DOWN, Vector2(0.8, 0), CONCRETE * 0.7)
				k.s(strip).flat(i0 + out_n * 0.03 + rail * 0.75, i1 + out_n * 0.03 + rail * 0.75, i1 + out_n * 0.03 + rail * 0.87, i0 + out_n * 0.03 + rail * 0.87, out_n, Vector2.ZERO, Color.WHITE)
				var level_a := absf(wrapf(mid, -PI, PI))
				if level_a > Garage.FLAT: # Outer rail everywhere but the landings
					p.flat(o0 + drop, o1 + drop, o1 + rail, o0 + rail, -out_n, Vector2(0.8, 0), CONCRETE)
					p.flat(o0 + drop, o1 + drop, o1 + rail, o0 + rail, out_n, Vector2(0.8, 0), CONCRETE)
					k.face_quad(o0, o1, o1 + rail * 2.2, o0 + rail * 2.2)
					k.s(strip).flat(o0 + out_n * 0.03 - rail * 0.2, o1 + out_n * 0.03 - rail * 0.2, o1 + out_n * 0.03 - rail * 0.06, o0 + out_n * 0.03 - rail * 0.06, out_n, Vector2.ZERO, Color.WHITE)
				if q % 18 == 0:
					out.lamps.append(g.spiral(mid, 10.0, 2.7))
					out.lamp_colors.append(Color(0.85, 0.95, 1.0, 0.5))
			prev = v
		# Close the two loose ends of the ring.
		for a: float in [a0, a1]:
			var x := g.spiral(a, Garage.RI)
			var y := g.spiral(a, Garage.RO)
			var t := (g.spiral(a, 10.0) - g.spiral(a + 0.1, 10.0)).normalized() * (1.0 if a == a0 else -1.0)
			p.box((x + y) * 0.5 + Vector3(0, 0.3, 0), (y - x) * 0.5, Vector3(0, 0.65, 0), t * 0.12, Vector2(0.8, 0), CONCRETE, true)
			k.s("strip_amber").box((x + y) * 0.5 + Vector3(0, 0.97, 0), (y - x) * 0.5, Vector3(0, 0.04, 0), t * 0.12, Vector2.ZERO, Color.WHITE)
			k.face_quad(x, y, y + Vector3(0, 2.2, 0), x + Vector3(0, 2.2, 0))

	# --- 3D Skyscraper Architectural Crowns, Setbacks, Penthouses & Spires ----------------
	static func _chamfer(p: PackedVector2Array, k: float) -> PackedVector2Array:
		var n := p.size()
		if n != 4:
			return p
		var o := PackedVector2Array()
		for q in n:
			var a := p[(q + n - 1) % n]
			var b := p[q]
			var c := p[(q + 1) % n]
			var d1 := minf(k, a.distance_to(b) * 0.28)
			var d2 := minf(k, c.distance_to(b) * 0.28)
			o.append(b + (a - b).normalized() * d1)
			o.append(b + (c - b).normalized() * d2)
		return o

	static func _beacon(g: Kit.Surf, at: Vector3, phase: float, size := 0.42) -> void:
		g.box(at, Vector3(size, 0, 0), Vector3(0, size, 0), Vector3(0, 0, size), Vector2(9.0, 2.0), Color(1.0, 0.06, 0.04, phase), true)

	static func _crown_band(kit: Kit, p: PackedVector2Array, y: float, h: float, col: Color, e: float) -> void:
		var g := kit.s("glow")
		var c := Towers.center(p)
		var n := p.size()
		for q in n:
			var a := p[q]
			var b := p[(q + 1) % n]
			var nn := Vector2(b.y - a.y, a.x - b.x).normalized()
			if nn.dot((a + b) * 0.5 - c) < 0.0:
				nn = -nn
			a += nn * 0.12
			b += nn * 0.12
			g.flat(Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), Vector3(b.x, y + h, b.y), Vector3(a.x, y + h, a.y), Vector3(nn.x, 0, nn.y), Vector2(e, 0), col)

	## Adds architectural silhouette richness to tall towers (near and far silhouettes stay in sync).
	static func dress_skyscraper(kit: Kit, _lot: PackedVector2Array, ground: float, height: float, d: Dictionary, vols: Array, lot_seed: int, is_far := false) -> void:
		if height < 36.0 or vols.is_empty():
			return
		var ar := RandomNumberGenerator.new()
		ar.seed = lot_seed ^ 0x51a7c3
		var top_v: Array = vols[mini(vols.size() - 1, 2)]
		var tp: PackedVector2Array = top_v[0]
		var top_h: float = float(top_v[2])
		var tg := Towers.girth(tp)
		if tg < 8.5:
			return
		var tc := Towers.center(tp)
		var ty := ground + top_h
		var style := ar.randf_range(d.style.x, d.style.y)
		var col := Towers.tint(d, ar)
		var accent: Color = d.neon[ar.randi() % d.neon.size()]
		var warm := Color(1.0, 0.78, 0.44)
		var crown_glow := accent if ar.randf() < 0.55 else warm
		var prop := kit.s("prop")
		var glow := kit.s("glow")
		var dark_metal := Color(0.11, 0.12, 0.145)
		var trim_metal := Color(0.24, 0.25, 0.28)
		var kind := ar.randi() % 5
		# Main axis of the top footprint for oriented penthouses & portal crowns.
		var dir2 := (tp[1] - tp[0]).normalized() if tp.size() >= 2 else Vector2(1, 0)
		var side2 := Vector2(-dir2.y, dir2.x)
		var d3 := Vector3(dir2.x, 0, dir2.y)
		var s3 := Vector3(side2.x, 0, side2.y)
		var inset := 0.94 if is_far else 1.0

		match kind:
			0: # Multi-tier Art Deco / stepped ziggurat setbacks + tapered spire & beacon
				var ch1 := clampf(height * ar.randf_range(0.06, 0.10), 4.5, 14.0)
				var ch2 := clampf(height * ar.randf_range(0.045, 0.08), 3.5, 11.0)
				var p1 := _chamfer(Towers.scaled(tp, 0.76 * inset), minf(2.2, tg * 0.14))
				var p2 := _chamfer(Towers.scaled(tp, 0.48 * inset), minf(1.6, tg * 0.10))
				var full_h := top_h + ch1 + ch2
				Towers.prism(kit, p1, ground, top_h, top_h + ch1, full_h, style, col)
				Towers.prism(kit, p2, ground, top_h + ch1, full_h, full_h, style, col)
				if not is_far:
					_crown_band(kit, p1, ty + ch1 - 0.55, 0.35, crown_glow, 2.4)
					_crown_band(kit, p2, ty + ch1 + ch2 - 0.50, 0.35, crown_glow, 2.8)
				var spire_h := clampf(height * ar.randf_range(0.11, 0.20), 9.0, 28.0)
				var sy := ty + ch1 + ch2
				prop.strut(Vector3(tc.x, sy, tc.y), Vector3(tc.x, sy + spire_h * 0.45, tc.y), 1.15, Vector2(0.35, 0.75), trim_metal)
				prop.strut(Vector3(tc.x, sy + spire_h * 0.42, tc.y), Vector3(tc.x, sy + spire_h, tc.y), 0.45, Vector2(0.3, 0.8), trim_metal)
				glow.box(Vector3(tc.x, sy + spire_h * 0.44, tc.y), Vector3(0.75, 0, 0), Vector3(0, 0.35, 0), Vector3(0, 0, 0.75), Vector2(3.5, 0), crown_glow, true)
				_beacon(glow, Vector3(tc.x, sy + spire_h + 0.3, tc.y), ar.randf(), 0.48 if is_far else 0.42)
			1: # Sculpted chamfered crown with twin flanking parapet fins & mechanical core
				var ch := clampf(height * ar.randf_range(0.055, 0.095), 4.5, 13.0)
				var core_p := _chamfer(Towers.scaled(tp, 0.66 * inset), minf(1.8, tg * 0.12))
				Towers.prism(kit, core_p, ground, top_h, top_h + ch * 0.75, top_h + ch, style, col)
				var span := tg * 0.36 * inset
				var fw := tg * 0.32 * inset
				for sg: float in [-1.0, 1.0]:
					var o := Vector3(tc.x, ty + ch * 0.62, tc.y) + s3 * (span * sg)
					prop.box(o, d3 * fw, Vector3(0, ch * 0.62, 0), s3 * 0.55, Vector2(0.4, 0.55), trim_metal)
					if not is_far:
						glow.box(o - s3 * (0.58 * sg) + Vector3(0, ch * 0.38, 0), d3 * (fw * 0.86), Vector3(0, 0.22, 0), s3 * 0.06, Vector2(3.0, 0), crown_glow, true)
				if height > 60.0:
					_beacon(glow, Vector3(tc.x, ty + ch * 1.28, tc.y) + s3 * span, ar.randf())
					_beacon(glow, Vector3(tc.x, ty + ch * 1.28, tc.y) - s3 * span, ar.randf())
			2: # Rooftop mechanical penthouse + twin asymmetric lattice antennas
				var ph := clampf(height * 0.055, 3.8, 8.5)
				var hw := tg * 0.28 * inset
				var hd := tg * 0.22 * inset
				prop.box(Vector3(tc.x, ty + ph * 0.5, tc.y), d3 * hw, Vector3(0, ph * 0.5, 0), s3 * hd, Vector2(0.55, 0.45), dark_metal)
				if not is_far:
					# Horizontal louver rim around the mechanical penthouse.
					prop.box(Vector3(tc.x, ty + ph * 0.86, tc.y), d3 * (hw + 0.35), Vector3(0, 0.45, 0), s3 * (hd + 0.35), Vector2(0.35, 0.7), trim_metal)
					glow.box(Vector3(tc.x, ty + ph + 0.14, tc.y), d3 * (hw * 0.92), Vector3(0, 0.12, 0), s3 * (hd * 0.92), Vector2(2.0, 0), warm, true)
				var m1_h := clampf(height * ar.randf_range(0.12, 0.21), 10.0, 30.0)
				var m2_h := m1_h * ar.randf_range(0.62, 0.80)
				var b1 := Vector3(tc.x, ty + ph, tc.y) + d3 * (hw * 0.42)
				var b2 := Vector3(tc.x, ty + ph, tc.y) - d3 * (hw * 0.45)
				prop.strut(b1, b1 + Vector3(0, m1_h, 0), 0.55, Vector2(0.4, 0.75), trim_metal)
				prop.strut(b2, b2 + Vector3(0, m2_h, 0), 0.42, Vector2(0.4, 0.75), trim_metal)
				if not is_far:
					prop.strut(b1 + Vector3(0, m1_h * 0.35, 0), b2 + Vector3(0, m2_h * 0.45, 0), 0.22, Vector2(0.4, 0.7), dark_metal)
				_beacon(glow, b1 + Vector3(0, m1_h + 0.25, 0), ar.randf(), 0.46 if is_far else 0.40)
				_beacon(glow, b2 + Vector3(0, m2_h + 0.25, 0), ar.randf(), 0.42 if is_far else 0.36)
			3: # Architectural sky-frame / portal crown (cantilevered crown beam on corner piers)
				var ch := clampf(height * ar.randf_range(0.06, 0.10), 5.5, 13.5)
				var span := tg * 0.36 * inset
				var pw := clampf(tg * 0.11, 1.1, 2.8)
				for sg: float in [-1.0, 1.0]:
					var po := Vector3(tc.x, ty + ch * 0.5, tc.y) + d3 * (span * sg)
					prop.box(po, d3 * pw, Vector3(0, ch * 0.5, 0), s3 * (tg * 0.28 * inset), Vector2(0.4, 0.6), trim_metal)
				# Heavy top portal lintel bridging the two piers.
				prop.box(Vector3(tc.x, ty + ch + 1.1, tc.y), d3 * (span + pw), Vector3(0, 1.15, 0), s3 * (tg * 0.30 * inset), Vector2(0.35, 0.65), dark_metal, true)
				if not is_far:
					glow.box(Vector3(tc.x, ty + ch - 0.12, tc.y), d3 * (span - pw * 0.8), Vector3(0, 0.16, 0), s3 * (tg * 0.20), Vector2(3.2, 0), crown_glow, true)
					prop.box(Vector3(tc.x, ty + 2.2, tc.y), d3 * (span * 0.45), Vector3(0, 2.2, 0), s3 * (tg * 0.18), Vector2(0.65, 0.3), dark_metal)
				if height > 55.0:
					_beacon(glow, Vector3(tc.x, ty + ch + 2.5, tc.y) + d3 * span, ar.randf())
					_beacon(glow, Vector3(tc.x, ty + ch + 2.5, tc.y) - d3 * span, ar.randf())
			4: # Stepped parapet lantern / helipad crown
				var ch := clampf(height * 0.045, 3.2, 6.8)
				var p1 := _chamfer(Towers.scaled(tp, 0.84 * inset), minf(2.0, tg * 0.12))
				Towers.prism(kit, p1, ground, top_h, top_h + ch, top_h + ch, style, col)
				if not is_far:
					_crown_band(kit, p1, ty + ch - 0.45, 0.32, crown_glow, 2.5)
					if tg > 16.0:
						# Lit rooftop helipad ring + H.
						var hy := ty + ch + 0.08
						var hr := minf(tg * 0.26, 6.5)
						prop.box(Vector3(tc.x, hy - 0.04, tc.y), d3 * (hr + 0.8), Vector3(0, 0.06, 0), s3 * (hr + 0.8), Vector2(0.75, 0.1), dark_metal)
						for q in 8:
							var a := TAU * q / 8.0
							var lp := Vector3(tc.x, hy + 0.08, tc.y) + (d3 * cos(a) + s3 * sin(a)) * hr
							glow.box(lp, d3 * 0.22, Vector3(0, 0.10, 0), s3 * 0.22, Vector2(3.6, 0), Color(1.0, 0.65, 0.15))
						glow.box(Vector3(tc.x, hy + 0.04, tc.y) + d3 * (hr * 0.35), d3 * 0.22, Vector3(0, 0.03, 0), s3 * (hr * 0.42), Vector2(1.8, 0), warm)
						glow.box(Vector3(tc.x, hy + 0.04, tc.y) - d3 * (hr * 0.35), d3 * 0.22, Vector3(0, 0.03, 0), s3 * (hr * 0.42), Vector2(1.8, 0), warm)
						glow.box(Vector3(tc.x, hy + 0.04, tc.y), d3 * (hr * 0.35), Vector3(0, 0.03, 0), s3 * 0.20, Vector2(1.8, 0), warm)
					else:
						var lh := clampf(height * 0.11, 7.0, 18.0)
						prop.box(Vector3(tc.x, ty + ch + lh * 0.5, tc.y), d3 * 1.1, Vector3(0, lh * 0.5, 0), s3 * 1.1, Vector2(0.3, 0.75), trim_metal)
						glow.box(Vector3(tc.x, ty + ch + lh * 0.5, tc.y), d3 * 1.18, Vector3(0, lh * 0.42, 0), s3 * 0.24, Vector2(2.8, 0), crown_glow)
						_beacon(glow, Vector3(tc.x, ty + ch + lh + 0.3, tc.y), ar.randf())
				elif height > 65.0:
					_beacon(glow, Vector3(tc.x, ty + ch + 0.5, tc.y), ar.randf(), 0.46)

		# Hero 3D vertical corner fins / structural buttresses on tall near towers.
		if not is_far and height >= 68.0 and ar.randf() < 0.62:
			var fp: PackedVector2Array = top_v[0]
			var fc := Towers.center(fp)
			var y0 := ground + float(top_v[1])
			var y1 := ty + 1.4
			var fh := (y1 - y0) * 0.5
			var step_i := 1 if fp.size() <= 6 else maxi(fp.size() / 4, 2)
			for q in range(0, fp.size(), step_i):
				var out := (fp[q] - fc).normalized()
				var side := Vector2(-out.y, out.x)
				var pos := Vector3(fp[q].x + out.x * 0.35, y0 + fh, fp[q].y + out.y * 0.35)
				prop.box(pos, Vector3(out.x, 0, out.y) * 0.55, Vector3(0, fh, 0), Vector3(side.x, 0, side.y) * 0.28, Vector2(0.35, 0.65), trim_metal)
