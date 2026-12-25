class_name HouseLot
## The yard around a planned building, laid out in the street frame: x to the right seen from the street,
## z towards the street.

const LAWN := 0.0
const PAVE := 1.0
const BRICK := 2.0
const MULCH := 3.0
const WATER := 4.0
const FLAG := 5.0
const GRAVEL := 7.0
const DECK := 8.0
const COPING := 9.0

const CAR_PAINT := ["b9b2a3", "8c1f1c", "24344f", "d8d3c4", "5a4632", "3f5a4c", "a88a52", "6c7478", "c9a227", "7d93a6", "1e1f21", "e9e6df", "6e2a2a", "9aa79a"]

class Ctx:
	var p: Dictionary
	var f: Vector2
	var r: Vector2
	var y: float
	var at: Callable
	var g: HouseBatch.Surf
	func h(q: Vector2) -> float:
		return at.call(q.x, q.y) if at.is_valid() else y
	func w(x: float, z: float) -> Vector2:
		return r * x + f * z
	func v(x: float, z: float, up: float) -> Vector3:
		var q := r * x + f * z
		return Vector3(q.x, h(q) + up, q.y)
	## A paved strip in the frame, split so that it follows a slope.
	func rect(x0: float, x1: float, z0: float, z1: float, up: float, kind: float, col: Color, extra := 0.0) -> void:
		var n := 1 if not at.is_valid() else clampi(int(absf(z1 - z0) / 3.0) + 1, 1, 10)
		var m := 1 if not at.is_valid() else clampi(int(absf(x1 - x0) / 5.0) + 1, 1, 5)
		for i in n:
			var a := lerpf(z0, z1, float(i) / n)
			var b := lerpf(z0, z1, float(i + 1) / n)
			for j in m:
				var c := lerpf(x0, x1, float(j) / m)
				var d := lerpf(x0, x1, float(j + 1) / m)
				g.quad(v(c, b, up), v(d, b, up), v(d, a, up), v(c, a, up), Vector3.UP, col, Rect2(c - x0, z1 - b, d - c, b - a), Vector2(kind, extra))

static func emit(p: Dictionary, lod: int, b: HouseBatch) -> void:
	if p.is_empty() or p.style in ["shed", "tower"]:
		return
	var info: Dictionary = p.info
	var c := Ctx.new()
	c.p = p
	c.f = p.f
	c.r = p.rt
	c.y = p.y
	c.at = info.get("ground_at", Callable())
	c.g = b.s[HouseBatch.GROUND]
	var v := RandomNumberGenerator.new()
	v.seed = hash(p.seed * 17 + 5)
	var region: String = info.get("region", "valley")
	var bb := HousePlan._bounds(p.poly, p.f, p.rt)
	var zf := bb.end.y
	var kerb: float = zf + clampf(info.get("setback", 8.0), 0.5, 40.0)
	var x0: float = bb.position.x - clampf(info.get("left", 2.0), 0.3, 12.0)
	var x1: float = bb.end.x + clampf(info.get("right", 2.0), 0.3, 12.0)
	var zb: float = bb.position.y - clampf(info.get("back", 8.0), 0.5, 25.0)
	var deep := kerb - zf
	if p.r.pack == "units":
		_public(p, c, v, b, lod, bb, x0, x1, kerb, region)
		return
	# Lawn. alpha carries thirst.
	var thirst := v.randf() if region == "valley" else v.randf() * 0.5
	if v.randf() < 0.12 and region == "valley":
		thirst = 1.0
	var green := Color("5d7a35").lerp(Color("4c6b30"), v.randf())
	green.a = thirst
	if lod < 2:
		if v.randf() < 0.07 and region == "valley" and p.style in ["midcentury", "spanish", "eighties", "concrete"]:
			c.rect(x0, x1, zb, kerb, 0.03, GRAVEL, Color("b8a07c"))
		else:
			c.rect(x0, x1, zb, kerb, 0.03, LAWN, green)
	# Driveway.
	var dx := 0.0
	var dw := 0.0
	var pave := PAVE
	var pcol := Color("b5afa4")
	if p.style in ["spanish", "med", "mansion"] or info.get("tag", "") == "mansion":
		pave = [PAVE, BRICK, FLAG][v.randi() % 3]
		pcol = [Color("b9a68c"), Color("9c6a52"), Color("b3a48c")][v.randi() % 3]
	var zg := zf
	if not p.garage.is_empty():
		dx = p.garage.p.dot(p.rt)
		dw = p.garage.w + 0.7
		zg = p.garage.p.dot(p.f)
	else:
		dw = 2.7
		var gl: float = bb.position.x - x0
		var gr: float = x1 - bb.end.x
		if maxf(gl, gr) > 2.2:
			dx = x0 + gl * 0.5 if gl > gr else x1 - gr * 0.5
			zg = bb.position.y - 2.0
		else:
			dx = x0 + 1.6 if v.randf() < 0.5 else x1 - 1.6
	if lod < 2 and deep > 1.0:
		c.rect(dx - dw * 0.5, dx + dw * 0.5, zg, kerb + 0.4, 0.06, pave, Color(pcol.r, pcol.g, pcol.b, 0.5), dw)
	# Path to the door.
	var door_x := 1e9
	if not p.door.is_empty() and lod < 2 and deep > 2.0:
		door_x = p.door.p.dot(p.rt)
		var dz: float = p.door.p.dot(p.f) + (p.porch.depth if not p.porch.is_empty() else 1.0) + maxf(p.base - 0.17, 0.0) / 0.17 * 0.3
		var kind := FLAG if v.randf() < 0.3 else pave
		if p.garage.is_empty() or v.randf() < 0.45 or absf(dx - door_x) > 11.0:
			c.rect(door_x - 0.6, door_x + 0.6, dz, kerb, 0.05, kind, pcol)
		else:
			var z1 := maxf(dz, zf + 0.9) + 1.2
			c.rect(door_x - 0.6, door_x + 0.6, dz, z1, 0.05, kind, pcol)
			c.rect(minf(door_x - 0.6, dx), maxf(door_x + 0.6, dx), z1 - 1.2, z1, 0.05, kind, pcol)
	v.seed = hash(p.seed * 17 + 11) # Reseeded so every lod places the same things.
	_cars(p, c, v, b, lod, dx, dw, zg, kerb, deep)
	if lod == 0:
		_beds(p, c, v, b, region)
	v.seed = hash(p.seed * 17 + 12)
	_edges(p, c, v, b, lod, region, bb, x0, x1, zb, kerb, dx, dw)
	v.seed = hash(p.seed * 17 + 13)
	_trees(p, c, v, b, lod, region, bb, x0, x1, zb, kerb, dx, dw, door_x)
	v.seed = hash(p.seed * 17 + 14)
	_pools(p, c, v, b, lod)
	if lod == 0:
		_clutter(p, c, v, b, region, dx, dw, zg, kerb, deep, x0, x1, zf, thirst)

static func _turn(d: Vector2) -> Basis: # -Z of the prop points along d.
	return Basis(Vector3.UP, atan2(-d.x, -d.y))

static func _cars(p: Dictionary, c: Ctx, v: RandomNumberGenerator, b: HouseBatch, lod: int, dx: float, dw: float, zg: float, kerb: float, deep: float) -> void:
	if deep < 5.6 or lod > 1:
		return
	var n := 0
	var x := v.randf()
	if x < 0.72: n = 1
	if x < 0.26 and dw > 5.0: n = 2
	for j in n:
		var side := 0.0 if dw < 4.0 else ((-1.0 if j == 0 else 1.0) * dw * 0.24 * (1.0 if v.randf() < 0.5 or n == 2 else -1.0))
		var z := minf(maxf(zg, kerb - deep) + 3.0 + v.randf() * 0.9, kerb - 2.4)
		var q := c.w(dx + side, z)
		var t := _turn(-p.f if v.randf() < 0.8 else p.f) * Basis(Vector3.UP, v.randf_range(-0.03, 0.03))
		b.prop(HouseProps.CARS[mini(v.randi() % 7, 4)] if v.randf() < 0.75 else "car_wagon", Transform3D(t, Vector3(q.x, c.h(q) + 0.07, q.y)), Color.html(CAR_PAINT[v.randi() % CAR_PAINT.size()]))

## Planting beds under the street windows.
static func _beds(p: Dictionary, c: Ctx, v: RandomNumberGenerator, b: HouseBatch, region: String) -> void:
	var vol: Dictionary = p.vols[0]
	var mix_: Array = [["shrub"], ["shrub", "shrub_flower"], ["shrub", "agave"], ["shrub", "shrub", "palm_short"]][v.randi() % 4]
	if region == "miami":
		mix_ = [["palm_short", "shrub"], ["shrub", "shrub_flower", "palm_short"]][v.randi() % 2]
	elif region != "valley":
		mix_ = [["shrub"], ["shrub", "shrub_flower"]][v.randi() % 2]
	var clipped := v.randf() < 0.3
	for i in vol.poly.size():
		if vol.n[i].dot(p.f) < 0.7 or vol.len[i] < 1.6 or v.randf() < 0.12:
			continue
		var cuts := [[0.0, 0.0]]
		for o: Array in p.ops:
			if o[0] == 0 and o[1] == i and o[3] < 0.3 and o[6] != HouseStyle.SHEET:
				cuts.append([o[2] - o[4] * 0.5 - 0.4, o[2] + o[4] * 0.5 + 0.4])
		if not p.porch.is_empty() and p.door.e == i and p.door.v == 0:
			cuts.append([p.porch.x0 - 0.2, p.porch.x1 + 0.2])
		cuts.append([vol.len[i], vol.len[i]])
		cuts.sort_custom(func(m: Array, k: Array) -> bool: return m[0] < k[0])
		var reach: float = 0.0
		for j in cuts.size() - 1:
			reach = maxf(reach, cuts[j][1])
			var a: float = reach
			var e: float = cuts[j + 1][0]
			if e - a < 0.9:
				continue
			var d: Vector2 = vol.d[i]
			var n: Vector2 = vol.n[i]
			var q0: Vector2 = vol.poly[i] + d * a
			var q1: Vector2 = vol.poly[i] + d * e
			var o2 := n * 1.0
			var y := c.h((q0 + q1) * 0.5) + 0.07
			b.s[HouseBatch.GROUND].quad(Vector3(q0.x + o2.x, y, q0.y + o2.y), Vector3(q1.x + o2.x, y, q1.y + o2.y), Vector3(q1.x, y, q1.y), Vector3(q0.x, y, q0.y), Vector3.UP, Color("5b4230"), Rect2(0, 0, e - a, 1.0), Vector2(MULCH, 0))
			if clipped:
				var m := (q0 + q1) * 0.5 + n * 0.5
				b.s[HouseBatch.LEAF].box(Vector3(m.x, y - 0.1, m.y), Vector3(d.x, 0, d.y) * (e - a) * 0.48, Vector3(n.x, 0, n.y) * 0.36, 0.72, Color("4c6632"), Vector2(0, 0), 31)
				continue
			var s := a + 0.5
			while s < e - 0.3:
				var q: Vector2 = vol.poly[i] + d * s + n * v.randf_range(0.42, 0.62)
				var k := v.randf_range(0.7, 1.15)
				b.prop(mix_[v.randi() % mix_.size()], Transform3D(Basis(Vector3.UP, v.randf() * TAU).scaled(Vector3(k, k * v.randf_range(0.8, 1.1), k)), Vector3(q.x, y - 0.05, q.y)))
				s += v.randf_range(0.75, 1.2)

static func _run(b: HouseBatch, c: Ctx, x0: float, z0: float, x1: float, z1: float, h: float, half: float, surf: int, col: Color, k: Vector2) -> void:
	var a := c.w(x0, z0)
	var e := c.w(x1, z1)
	var l := a.distance_to(e)
	if l < 0.4:
		return
	var d := (e - a) / l
	var n := 1 if not c.at.is_valid() else clampi(int(l / 4.0) + 1, 1, 8)
	for j in n:
		var q := a.lerp(e, (j + 0.5) / n)
		b.s[surf].box(Vector3(q.x, c.h(q) - 0.3, q.y), Vector3(d.x, 0, d.y) * l * 0.5 / n, Vector3(-d.y, 0, d.x) * half, h + 0.3, col, k, 31)

static func _edges(p: Dictionary, c: Ctx, v: RandomNumberGenerator, b: HouseBatch, lod: int, region: String, bb: Rect2, x0: float, x1: float, zb: float, kerb: float, dx: float, dw: float) -> void:
	if lod > 1:
		return
	var leaf := HouseBatch.LEAF
	var green := Color("48632f").lerp(Color("5a7338"), v.randf())
	var zf := bb.end.y
	var deep := kerb - zf
	var zm := lerpf(bb.position.y, zf, 0.72)
	# Side hedges in front, one side at a time so neighbours do not double up.
	if v.randf() < 0.28 and absf(x0 - dx) > dw * 0.5 + 0.9:
		_run(b, c, x0 + 0.35, zf, x0 + 0.35, kerb - 0.8, v.randf_range(0.7, 1.5), 0.36, leaf, green, Vector2(1 if v.randf() < 0.2 else 0, 0))
	# Low hedge or wall at the pavement, open at the drive.
	if deep > 4.0 and v.randf() < 0.16:
		var h := v.randf_range(0.55, 0.9)
		var sp := HouseBatch.WALL if region == "miami" or p.style == "spanish" else leaf
		var col: Color = green if sp == leaf else HouseBuild._shade(p.r.body, 1.0, 0.4)
		var k := Vector2(0, 0) if sp == leaf else Vector2(HouseStyle.STUCCO, 50)
		for s: Vector2 in [Vector2(x0 + 0.4, dx - dw * 0.5 - 0.5), Vector2(dx + dw * 0.5 + 0.5, x1 - 0.4)]:
			if s.y - s.x > 1.5:
				_run(b, c, s.x, kerb - 0.7, s.y, kerb - 0.7, h, 0.32 if sp == leaf else 0.11, sp, col, k)
	# Back garden walls and the gate beside the house.
	var wk := Vector2(HouseStyle.BLOCK, 50)
	var wc := Color(0.74, 0.68, 0.58, 0.3)
	var hh := 1.7
	if region == "miami":
		wk = Vector2(HouseStyle.STUCCO, 50)
		wc = Color(0.93, 0.90, 0.84, 0.3)
	elif region != "valley" or p.hs % 4 == 0:
		wk = Vector2(HouseStyle.BATTEN, 50)
		wc = Color(0.50, 0.40, 0.30, 0.3)
		if region == "blue_ridge" or region == "charlotte" and v.randf() < 0.5:
			return
	_run(b, c, x0, zb, x0, zm, hh, 0.08, HouseBatch.WALL, wc, wk)
	if lod == 0:
		_run(b, c, x0, zb, x1, zb, hh, 0.08, HouseBatch.WALL, wc, wk)
		var gate := Vector2(HouseStyle.BATTEN, 50)
		var gc := Color(0.46, 0.34, 0.24, 0.3)
		if x1 - bb.end.x > 0.6 and not (p.garage.is_empty() and dx > bb.end.x):
			_run(b, c, bb.end.x, zm, x1, zm, hh, 0.04, HouseBatch.WALL, gc, gate)
		if bb.position.x - x0 > 0.6 and not (p.garage.is_empty() and dx < bb.position.x):
			_run(b, c, x0, zm, bb.position.x, zm, hh, 0.04, HouseBatch.WALL, gc, gate)

static func _trees(p: Dictionary, c: Ctx, v: RandomNumberGenerator, b: HouseBatch, lod: int, region: String, bb: Rect2, x0: float, x1: float, zb: float, kerb: float, dx: float, dw: float, door_x: float) -> void:
	var front: Array
	var back: Array
	match region:
		"miami":
			front = ["palm_coco", "palm_coco", "tree_round", "palm_tall", "palm_coco"]
			back = ["palm_coco", "tree_round", "palm_coco"]
		"valley":
			front = ["tree_round", "tree_tall", "palm_tall", "tree_small", "jacaranda", "cypress", "tree_round", "tree_small"]
			back = ["tree_tall", "tree_small", "tree_round", "palm_tall", "cypress"]
		_:
			front = ["tree_round", "tree_tall", "tree_small", "pine"]
			back = ["pine", "tree_tall", "tree_tall", "pine"]
	var deep := kerb - bb.end.y
	if deep > 4.5 and v.randf() < 0.82:
		for j in (2 if v.randf() < 0.3 and x1 - x0 > 17.0 else 1):
			for tries in 5:
				var x := v.randf_range(x0 + 1.4, x1 - 1.4)
				var z := v.randf_range(bb.end.y + 2.8, kerb - 1.3) if deep > 4.8 else kerb - 1.3
				if absf(x - dx) < dw * 0.5 + 1.0 or absf(x - door_x) < 1.3:
					continue
				_tree(b, c, front[(p.hs + j) % front.size()] if p.hs % 3 else front[v.randi() % front.size()], x, z, v)
				break
	for j in v.randi_range(0, 3):
		var x := v.randf_range(x0 + 1.0, x1 - 1.0)
		var z := v.randf_range(zb + 0.8, bb.position.y - 1.6)
		if z < zb or bb.position.y - zb < 3.0:
			continue
		var q := c.w(x, z)
		var clash := false
		for pool: PackedVector2Array in p.info.get("pools", []):
			for k in pool:
				if k.distance_squared_to(q) < 6.0:
					clash = true
		if not clash:
			_tree(b, c, back[v.randi() % back.size()], x, z, v)

static func _tree(b: HouseBatch, c: Ctx, name: String, x: float, z: float, v: RandomNumberGenerator) -> void:
	var q := c.w(x, z)
	var s := v.randf_range(0.72, 1.18)
	b.prop(name, Transform3D(Basis(Vector3.UP, v.randf() * TAU).scaled(Vector3(s, s * v.randf_range(0.92, 1.15), s)), Vector3(q.x, c.h(q), q.y)))

static func _pools(p: Dictionary, c: Ctx, v: RandomNumberGenerator, b: HouseBatch, lod: int) -> void:
	for raw: PackedVector2Array in p.info.get("pools", []):
		var pool := HouseRoof.clean(raw)
		if pool.size() < 3:
			continue
		var m := Vector2.ZERO
		for q in pool:
			m += q / pool.size()
		var y := c.h(m) + 0.07
		var on := 1.0 if p.hs % 3 else 0.35
		if lod < 2:
			for ring: PackedVector2Array in Geometry2D.offset_polygon(pool, 1.3, Geometry2D.JOIN_ROUND):
				b.s[HouseBatch.GROUND].flat(HouseRoof.clean(ring), y, Color("c4bba9"), Vector2(PAVE, 0))
			for ring: PackedVector2Array in Geometry2D.offset_polygon(pool, 0.28, Geometry2D.JOIN_ROUND):
				b.s[HouseBatch.GROUND].flat(HouseRoof.clean(ring), y + 0.05, Color("e3dccd"), Vector2(COPING, 0))
		b.s[HouseBatch.GROUND].flat(pool, y + 0.08, Color(1, 1, 1, on), Vector2(WATER, 0))
		if on > 0.5:
			b.lights.append([Vector3(m.x, y + 0.6, m.y), Color(0.25, 0.9, 1.0), 7.0])
		if lod == 0:
			var far := 0.0
			for q in pool:
				far = maxf(far, q.distance_to(m))
			var d := Vector2.from_angle(v.randf() * TAU)
			for j in 2:
				var q := m + d.rotated(0.35 * j) * (far + 1.0)
				b.prop("lounger", Transform3D(_turn(-d), Vector3(q.x, y + 0.02, q.y)))
			if v.randf() < 0.5:
				var q := m + d.rotated(-0.4) * (far + 1.1)
				b.prop("umbrella", Transform3D(Basis(), Vector3(q.x, y, q.y)))

static func _clutter(p: Dictionary, c: Ctx, v: RandomNumberGenerator, b: HouseBatch, region: String, dx: float, dw: float, zg: float, kerb: float, deep: float, x0: float, x1: float, zf: float, thirst: float) -> void:
	var s: float = p.garage.get("side", 1.0)
	if not p.garage.is_empty() and v.randf() < 0.5:
		for j in v.randi_range(1, 2):
			var q := c.w(dx - s * (dw * 0.5 + 0.35 + j * 0.62), zg + 0.45)
			if not Geometry2D.is_point_in_polygon(q, p.poly):
				b.prop("bin", Transform3D(Basis(Vector3.UP, v.randf() * 6.0), Vector3(q.x, c.h(q) + 0.05, q.y)))
	if deep > 4.0 and (region != "valley" and region != "miami" or v.randf() < 0.4):
		var q := c.w(dx + s * (dw * 0.5 + 0.45) * (1.0 if dx + s * (dw * 0.5 + 0.5) < x1 and dx + s * (dw * 0.5 + 0.5) > x0 else -1.0), kerb - 0.5)
		b.prop("mailbox", Transform3D(_turn(p.f), Vector3(q.x, c.h(q), q.y)))
	if deep > 7.0 and v.randf() < 0.13:
		var q := c.w(dx + s * (dw * 0.5 + 0.3), zg + 2.2)
		b.prop("hoop", Transform3D(_turn(-p.rt * s), Vector3(q.x, c.h(q), q.y)))
	if thirst < 0.45 and deep > 5.0 and v.randf() < 0.6:
		for j in 2:
			var x := v.randf_range(x0 + 2.0, x1 - 2.0)
			if absf(x - dx) > dw * 0.5 + 1.2:
				var q := c.w(x, zf + deep * 0.5)
				b.prop("sprinkler", Transform3D(_turn(p.f if v.randf() < 0.5 else p.rt), Vector3(q.x, c.h(q), q.y)))

## Apartments, hotels and shops: forecourt, planting strip, palms.
static func _public(p: Dictionary, c: Ctx, v: RandomNumberGenerator, b: HouseBatch, lod: int, bb: Rect2, x0: float, x1: float, kerb: float, region: String) -> void:
	var zf := bb.end.y
	var deep := kerb - zf
	if deep < 0.8 or lod > 1:
		return
	var deco: bool = p.r.deco in ["deco", "mimo"]
	c.rect(bb.position.x - 0.5, bb.end.x + 0.5, zf - (p.carport if p.carport > 0.0 else 0.5), kerb, 0.05, PAVE, Color("d8cdbb") if deco else Color("a8a297"))
	if p.carport > 0.0:
		var l := bb.size.x
		var n := int(l / 2.7)
		for j in n:
			if v.randf() < 0.6:
				var q := c.w(bb.position.x + l * (j + 0.5) / n, zf - p.carport * 0.5 + 0.2)
				b.prop(HouseProps.CARS[v.randi() % 5], Transform3D(_turn(-p.f), Vector3(q.x, c.h(q) + 0.06, q.y)), Color.html(CAR_PAINT[v.randi() % CAR_PAINT.size()]))
	elif deep > 1.6 and p.style != "shop":
		var door_x: float = p.door.p.dot(p.rt) if not p.door.is_empty() else bb.get_center().x
		for s: Vector2 in [Vector2(bb.position.x, door_x - 1.8), Vector2(door_x + 1.8, bb.end.x)]:
			if s.y - s.x < 1.5:
				continue
			_run(b, c, s.x, zf + 0.55, s.y, zf + 0.55, 0.65, 0.38, HouseBatch.LEAF, Color("4c6a34"), Vector2(1 if v.randf() < 0.3 else 0, 0))
	if deep > 2.6 or p.style == "shop" and deep > 1.8:
		var x := bb.position.x + v.randf_range(1.0, 3.0)
		while x < bb.end.x:
			if v.randf() < 0.75 and (p.door.is_empty() or absf(p.door.p.dot(p.rt) - x) > 1.8):
				var name := "palm_tall" if region == "valley" else "palm_coco"
				if region not in ["valley", "miami"]:
					name = "tree_small"
				_tree(b, c, name, x, zf + minf(deep - 0.7, 3.0), v)
			x += v.randf_range(4.5, 8.0)
