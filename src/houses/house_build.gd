class_name HouseBuild
## Turns a HousePlan into geometry. lod 0 full, 1 shell (same roof and openings, no trim), 2 block.

const S := preload("res://src/houses/house_style.gd")

static func _shade(c: Color, k: float, seed: float) -> Color:
	return Color(clampf(c.r * k, 0, 1), clampf(c.g * k, 0, 1), clampf(c.b * k, 0, 1), seed)

static func emit(p: Dictionary, lod: int, b: HouseBatch) -> void:
	if p.is_empty():
		return
	var r: Dictionary = p.r
	var wall := b.s[HouseBatch.WALL]
	var hs: float = p.hs / 63.0
	var body := _shade(r.body, 1.0, hs)
	var trim := _shade(r.trim, 1.0, hs)
	var y: float = p.y + p.base
	p.top = 0.0
	for vi in p.vols.size():
		var vol: Dictionary = p.vols[vi]
		_walls(p, vol, lod, wall, body, y)
		if vol.form == "flat":
			_flat_roof(p, vol, lod, b, body, trim, y)
		else:
			_pitched(p, vol, lod, b, body, trim, y)
	if lod >= 2:
		_far_openings(p, b, y)
		return
	if p.style == "tower":
		_tower(p, lod, b, body, trim, y)
	_openings(p, lod, b, body, trim, y)
	_porch(p, lod, b, body, trim, y)
	if not p.chim.is_empty():
		_chimney(p, lod, b, y)
	if lod == 0 and p.style == "hero": # Heroes place their own lamps and ornament.
		if p.r.deco != "" and not p.vols.is_empty():
			_deco(p, b, body, trim, y)
	elif lod == 0:
		_deco(p, b, body, trim, y)
		_lamps(p, b, y)
		_roof_bits(p, b, y)
	elif not p.door.is_empty():
		var q: Vector2 = p.door.p + p.door.d * (p.door.w * 0.5 + 0.35)
		_halo(b, Vector3(q.x, y + 1.85, q.y), p.door.d, p.door.n, 1.7, _lamp_col(p))

static func _walls(p: Dictionary, vol: Dictionary, lod: int, wall: HouseBatch.Surf, body: Color, y: float) -> void:
	var poly: PackedVector2Array = vol.poly
	var n := poly.size()
	var lo: float = vol.y0 if vol.y0 > 0.5 else -p.base - p.drop
	var hi: float = vol.y1 + vol.parapet
	var r: Dictionary = p.r
	for i in n:
		var a := poly[i]
		var c := poly[(i + 1) % n]
		var k: int = vol.kinds[i]
		var col: Color = vol.get("col", body) if k == r.wall or vol.has("col") else _shade(r.clad.get(k, r.body), 1.0, body.a)
		if vol.has("cols"):
			col = vol.cols.get(i, col)
		wall.quad(Vector3(a.x, y + lo, a.y), Vector3(c.x, y + lo, c.y), Vector3(c.x, y + hi, c.y), Vector3(a.x, y + hi, a.y),
			Vector3(vol.n[i].x, 0, vol.n[i].y), col, Rect2(0, lo, vol.len[i], hi - lo), Vector2(k, hi))
	if vol.y0 > 0.5 and (vol.y0 < 2.6 or vol.has("under")) and lod < 2:
		wall.flat(poly, y + lo, body, Vector2(S.STUCCO, 50.0), false)
	if lod > 0:
		return
	# Corner boards on timber walls.
	if r.corner and r.wall in [S.LAP, S.SHINGLE_W, S.BATTEN]:
		var tc := _shade(r.trim, 1.0, body.a)
		for i in n:
			var h := (i + n - 1) % n
			if vol.d[h].cross(vol.d[i]) < -0.8 and vol.n[i].dot(p.f) > -0.5 and minf(vol.len[h], vol.len[i]) > 0.8:
				var q: Vector2 = poly[i] + (vol.n[i] + vol.n[h]) * 0.025
				var o := Vector3(q.x, y - 0.25, q.y)
				var u := Vector3(0, hi - 0.05 + 0.25, 0)
				var d3 := Vector3(vol.d[i].x, 0, vol.d[i].y) * 0.13
				var e3 := Vector3(-vol.d[h].x, 0, -vol.d[h].y) * 0.13
				wall.quad(o, o + d3, o + d3 + u, o + u, Vector3(vol.n[i].x, 0, vol.n[i].y), tc, Rect2(0, 0, 0.13, u.y), Vector2(S.PAINT, 50))
				wall.quad(o + e3, o, o + u, o + e3 + u, Vector3(vol.n[h].x, 0, vol.n[h].y), tc, Rect2(0, 0, 0.13, u.y), Vector2(S.PAINT, 50))
	# Wainscot of brick or stone along the street faces, between the doors.
	if r.wains >= 0 and vol.y0 < 0.5:
		var wc := _shade(r.clad.get(r.wains, r.body), 1.0, body.a)
		var vi: int = p.vols.find(vol)
		for i in n:
			if vol.n[i].dot(p.f) < 0.7 or vol.len[i] < 0.8 or vol.kinds[i] == r.wains:
				continue
			var cuts := [[-0.06, -0.06]]
			for o: Array in p.ops:
				if o[0] == vi and o[1] == i and o[3] < 0.5:
					cuts.append([o[2] - o[4] * 0.5 - 0.12, o[2] + o[4] * 0.5 + 0.12])
			cuts.append([vol.len[i] + 0.06, vol.len[i] + 0.06])
			cuts.sort_custom(func(m: Array, k: Array) -> bool: return m[0] < k[0])
			for j in cuts.size() - 1:
				var x0: float = cuts[j][1]
				var x1: float = cuts[j + 1][0]
				if x1 - x0 > 0.1:
					var q: Vector2 = poly[i] + vol.d[i] * (x0 + x1) * 0.5 + vol.n[i] * 0.03
					wall.box(Vector3(q.x, y - p.base - 0.3, q.y), Vector3(vol.d[i].x, 0, vol.d[i].y) * (x1 - x0) * 0.5, Vector3(vol.n[i].x, 0, vol.n[i].y) * 0.035, 0.52 + p.base + 0.3, wc, Vector2(r.wains, 50), 1 | 4 | 8 | 16)

static func _v3(q: Vector2, y: float) -> Vector3:
	return Vector3(q.x, y, q.y)

static func _flat_roof(p: Dictionary, vol: Dictionary, lod: int, b: HouseBatch, body: Color, trim: Color, y: float) -> void:
	var poly: PackedVector2Array = vol.poly
	var n := poly.size()
	var roof := b.s[HouseBatch.ROOF]
	var wall := b.s[HouseBatch.WALL]
	var rc := _shade(p.r.roof_c, 1.0, body.a)
	var top: float = y + vol.y1
	p.top = maxf(p.top, vol.y1)
	if vol.has("hidden"):
		return
	var rk := Vector2(S.GRAVEL, 0)
	if vol.over > 0.05:
		var od := PackedFloat32Array()
		od.resize(n)
		od.fill(vol.over)
		var e := HouseRoof.eaves(poly, od)
		var th := 0.26
		for i in n:
			var a := e[i]
			var c := e[(i + 1) % n]
			wall.quad(_v3(a, top), _v3(c, top), _v3(c, top + th), _v3(a, top + th), Vector3(vol.n[i].x, 0, vol.n[i].y), trim, Rect2(0, 0, a.distance_to(c), th), Vector2(S.PAINT, 50))
		if not roof.flat(e, top + th, rc, rk):
			roof.flat(poly, top + th, rc, rk)
		if lod < 2:
			wall.flat(e, top, _shade(p.r.trim, 0.9, body.a), Vector2(S.PAINT, 50), false)
		return
	var par: float = vol.parapet
	if lod >= 1 or par < 0.05 or n > 60:
		roof.flat(poly, top + par - 0.02, rc, rk)
		return
	var od := PackedFloat32Array()
	od.resize(n)
	od.fill(-0.2)
	var inner := HouseRoof.eaves(poly, od)
	od.fill(0.05)
	var outer := HouseRoof.offset(poly, od)
	roof.flat(poly, top, rc, rk)
	var cap := trim if p.r.deco != "modern" else _shade(p.r.trim, 1.0, body.a)
	for i in n:
		var j := (i + 1) % n
		var nn := Vector3(vol.n[i].x, 0, vol.n[i].y)
		var u := Vector3(0, par + 0.06, 0)
		var l: float = vol.len[i]
		wall.quad(_v3(inner[j], top), _v3(inner[i], top), _v3(inner[i], top) + u, _v3(inner[j], top) + u, -nn, body, Rect2(0, 0, l, par), Vector2(S.STUCCO, 50))
		wall.quad(_v3(outer[i], top) + u, _v3(outer[j], top) + u, _v3(inner[j], top) + u, _v3(inner[i], top) + u, Vector3.UP, cap, Rect2(0, 0, l, 0.25), Vector2(S.PAINT, 50))
		var lo := Vector3(0, par - 0.06, 0)
		wall.quad(_v3(outer[i], top) + lo, _v3(outer[j], top) + lo, _v3(outer[j], top) + u, _v3(outer[i], top) + u, nn, cap, Rect2(0, 0, l, 0.12), Vector2(S.PAINT, 50))

static func _pitched(p: Dictionary, vol: Dictionary, lod: int, b: HouseBatch, body: Color, trim: Color, y: float) -> void:
	var poly: PackedVector2Array = vol.poly
	var n := poly.size()
	var r: Dictionary = p.r
	var roof := b.s[HouseBatch.ROOF]
	var wall := b.s[HouseBatch.WALL]
	var w: PackedFloat32Array = vol.weights
	var pitch: float = vol.pitch
	var over: float = vol.get("eave", r.over)
	var cover: int = vol.get("roof", r.roof)
	trim = vol.get("trim", trim)
	body = vol.get("col", body)
	var rake: float = over * 0.7
	var od := PackedFloat32Array()
	od.resize(n)
	for i in n:
		od[i] = over if w[i] > 0.0 else rake
	var e := HouseRoof.eaves(poly, od)
	for i in n: # Short edges may have forced narrower eaves.
		if w[i] > 0.0: over = od[i]
		else: rake = od[i]
	vol.over = over
	var ye: float = y + vol.y1 - pitch * over
	var sw := HouseRoof.sweep(e, w, minf(vol.tmax + over, 4.4 / pitch))
	var rc := _shade(vol.get("roof_c", r.roof_c), 1.0, body.a)
	var kind := Vector2(cover, 0)
	var slope := sqrt(1.0 + pitch * pitch)
	p.top = maxf(p.top, vol.y1 + pitch * (sw.top - over))
	var gk: int = vol.get("gable", r.gable_wall if r.gable_wall >= 0 else r.wall)
	for fc: Array in sw.faces:
		var i: int = fc[0]
		var a0: Vector2 = fc[1]
		var b0: Vector2 = fc[2]
		var b1: Vector2 = fc[3]
		var a1: Vector2 = fc[4]
		var t0: float = fc[5]
		var t1: float = fc[6]
		var d: Vector2 = vol.d[i]
		var o: Vector2 = vol.n[i]
		var y0 := ye + pitch * t0
		var y1 := ye + pitch * t1
		var n3 := Vector3(o.x, 0, o.y)
		if fc[7] > 0.0:
			var nn := Vector3(o.x * pitch, 1.0, o.y * pitch) / slope
			var org := e[i]
			var v0 := t0 * slope
			var v1 := t1 * slope
			var xa1 := (a1 - org).dot(d)
			var xb1 := (b1 - org).dot(d)
			if xb1 - xa1 < 0.02:
				roof.tri(_v3(a0, y0), _v3(b0, y0), _v3(a1, y1), nn, rc, Vector2((a0 - org).dot(d), v0), Vector2((b0 - org).dot(d), v0), Vector2(xa1, v1), kind)
			elif b0.distance_squared_to(a0) < 0.0004:
				roof.tri(_v3(a0, y0), _v3(b1, y1), _v3(a1, y1), nn, rc, Vector2((a0 - org).dot(d), v0), Vector2(xb1, v1), Vector2(xa1, v1), kind)
			else:
				roof.quad_uv(_v3(a0, y0), _v3(b0, y0), _v3(b1, y1), _v3(a1, y1), nn, rc, Vector2((a0 - org).dot(d), v0), Vector2((b0 - org).dot(d), v0), Vector2(xb1, v1), Vector2(xa1, v1), kind)
			if t0 < 0.001 and lod < 2:
				var l := a0.distance_to(b0)
				wall.quad(_v3(a0, y0 - 0.2), _v3(b0, y0 - 0.2), _v3(b0, y0 + 0.015), _v3(a0, y0 + 0.015), n3, trim, Rect2(0, 0, l, 0.2), Vector2(S.PAINT, 50))
				if lod == 0:
					var j := (i + 1) % n
					wall.quad(_v3(poly[i], y0 - 0.02), _v3(poly[j], y0 - 0.02), _v3(b0, y0 - 0.2), _v3(a0, y0 - 0.2), Vector3.DOWN, trim, Rect2(0, 0, l, over), Vector2(S.PAINT, 50))
			if lod == 0 and cover != S.GRAVEL and (a1 - a0).dot(d) > 0.06 * (t1 - t0):
				_cap(roof, _v3(a0, y0), _v3(a1, y1), rc, cover)
		else:
			var both: bool = w[(i + n - 1) % n] == 0.0 and w[(i + 1) % n] == 0.0
			var tt := t1 - rake if both else t1
			var ts := maxf(t0, over)
			if tt > ts:
				var k0 := (ts - t0) / (t1 - t0)
				var k1 := (tt - t0) / (t1 - t0)
				var sh := o * rake
				var qa0 := a0.lerp(a1, k0) - sh
				var qb0 := b0.lerp(b1, k0) - sh
				var qa1 := a0.lerp(a1, k1) - sh
				var qb1 := b0.lerp(b1, k1) - sh
				if both:
					qa0 = poly[i]; qa1 = poly[i]; qb0 = poly[(i + 1) % n]; qb1 = qb0
				var yy0 := ye + pitch * ts
				var yy1 := ye + pitch * tt
				var k: int = gk
				var gc: Color = body
				if vol.has("gable_c"):
					gc = vol.gable_c
				elif k != r.wall:
					gc = _shade(r.trim if r.trim.get_luminance() > 0.6 and p.hs % 2 == 0 else r.body, 1.0 if p.hs % 3 else 0.88, body.a)
				elif vol.kinds[i] != r.wall:
					k = vol.kinds[i]
					gc = _shade(r.clad.get(k, r.body), 1.0, body.a)
				var x0 := (qa0 - poly[i]).dot(d)
				var x1 := (qb0 - poly[i]).dot(d)
				var z0 := (qa1 - poly[i]).dot(d)
				var z1 := (qb1 - poly[i]).dot(d)
				var h0 := yy0 - y
				var h1 := yy1 - y
				if z1 - z0 < 0.02:
					wall.tri(_v3(qa0, yy0), _v3(qb0, yy0), _v3(qa1, yy1), n3, gc, Vector2(x0, h0), Vector2(x1, h0), Vector2(z0, h1), Vector2(k, 50))
				else:
					wall.quad_uv(_v3(qa0, yy0), _v3(qb0, yy0), _v3(qb1, yy1), _v3(qa1, yy1), n3, gc, Vector2(x0, h0), Vector2(x1, h0), Vector2(z1, h1), Vector2(z0, h1), Vector2(k, 50))
				if lod == 0 and t0 < 0.001 and yy1 - yy0 > 0.7:
					_gable(p, wall, vol, i, qa0, qb0, yy0, (tt - ts) * pitch, trim, both)
			if lod < 2:
				var up := Vector3(0, 0.03, 0)
				var dn := Vector3(0, -0.2, 0)
				if a0.distance_squared_to(a1) > 0.01:
					wall.quad(_v3(a0, y0) + dn, _v3(a1, y1) + dn, _v3(a1, y1) + up, _v3(a0, y0) + up, n3, trim, Rect2(0, 0, a0.distance_to(a1), 0.2), Vector2(S.PAINT, 50))
				if b0.distance_squared_to(b1) > 0.01:
					wall.quad(_v3(b1, y1) + dn, _v3(b0, y0) + dn, _v3(b0, y0) + up, _v3(b1, y1) + up, n3, trim, Rect2(0, 0, b0.distance_to(b1), 0.2), Vector2(S.PAINT, 50))
				if both:
					wall.quad(_v3(a1, y1) + dn, _v3(b1, y1) + dn, _v3(b1, y1) + up, _v3(a1, y1) + up, n3, trim, Rect2(0, 0, a1.distance_to(b1), 0.2), Vector2(S.PAINT, 50))
	for c: Array in sw.caps:
		roof.flat(c[0], ye + pitch * c[1], rc if cover != S.CLAY else _shade(Color("a09a90"), 1.0, body.a), Vector2(S.GRAVEL, 0))
	if lod == 0 and cover != S.GRAVEL:
		for g: Array in sw.ridges:
			var h: float = ye + pitch * g[2]
			_cap(roof, _v3(g[0], h), _v3(g[1], h), rc, cover)

## Ridge and hip caps: a low tent along the line.
static func _cap(roof: HouseBatch.Surf, a: Vector3, c: Vector3, col: Color, kind: int) -> void:
	var l := a.distance_to(c)
	if l < 0.25:
		return
	var d := (c - a) / l
	var side := d.cross(Vector3.UP).normalized()
	var big := kind == S.CLAY or kind == S.FLAT_TILE
	var hw := 0.17 if big else 0.13
	var up := Vector3(0, 0.12 if big else 0.045, 0)
	var dn := side * hw - Vector3(0, 0.03 if big else 0.05, 0)
	var dm := -side * hw - Vector3(0, 0.03 if big else 0.05, 0)
	var k := Vector2(kind + 8, 0)
	roof.quad(a + dn, c + dn, c + up, a + up, (side + Vector3(0, 0.6, 0)).normalized(), col, Rect2(0, 0, l, hw), k)
	roof.quad(c + dm, a + dm, a + up, c + up, (-side + Vector3(0, 0.6, 0)).normalized(), col, Rect2(0, 0, l, hw), k)

static func _gable(p: Dictionary, wall: HouseBatch.Surf, vol: Dictionary, i: int, a: Vector2, c: Vector2, y: float, rise: float, trim: Color, both: bool) -> void:
	var n3 := Vector3(vol.n[i].x, 0, vol.n[i].y)
	var d3 := Vector3(vol.d[i].x, 0, vol.d[i].y)
	var l := a.distance_to(c)
	var m := _v3((a + c) * 0.5, y)
	if p.r.deco == "timber":
		var k := Vector2(S.PAINT, 50)
		wall.box(m + n3 * 0.03 - Vector3(0, 0.1, 0), d3 * l * 0.5, n3 * 0.035, 0.2, trim, k, 1 | 16)
		var cnt := maxi(2, int(l / 0.95))
		for j in range(1, cnt):
			var x := (float(j) / cnt - 0.5) * l
			var h := rise * (1.0 - absf(x) / (l * 0.5)) - 0.1
			if h > 0.25:
				wall.box(m + d3 * x + n3 * 0.03, d3 * 0.07, n3 * 0.03, h, trim, k, 1 | 4 | 8)
		if rise > 1.6:
			wall.box(m + n3 * 0.035 + Vector3(0, rise * 0.45, 0), d3 * l * 0.27, n3 * 0.035, 0.14, trim, k, 1 | 16)
		return
	if both or rise < 0.9:
		return
	if p.r.deco == "spanish":
		for j in 3:
			wall.box(m + n3 * 0.02 + d3 * (j - 1) * 0.24 + Vector3(0, rise * 0.42 + (0.18 if j == 1 else 0.0), 0), d3 * 0.07, n3 * 0.02, 0.14, Color(0.12, 0.07, 0.05, 0.5), Vector2(S.PAINT, 50), 1)
		return
	wall.box(m + n3 * 0.03 + Vector3(0, rise * 0.4, 0), d3 * 0.24, n3 * 0.03, minf(0.55, rise * 0.35), trim, Vector2(S.LOUVER, 50), 1 | 4 | 8 | 16)

static func _openings(p: Dictionary, lod: int, b: HouseBatch, body: Color, trim: Color, y: float) -> void:
	var r: Dictionary = p.r
	var g := b.s[HouseBatch.OPENING]
	var wall := b.s[HouseBatch.WALL]
	var hs: float = p.hs * 32.0
	var pk := Vector2(S.PAINT, 50)
	var idx := 0
	for o: Array in p.ops:
		idx += 1
		var vol: Dictionary = p.vols[o[0]]
		var i: int = o[1]
		var d: Vector2 = vol.d[i]
		var nn: Vector2 = vol.n[i]
		var d3 := Vector3(d.x, 0, d.y)
		var n3 := Vector3(nn.x, 0, nn.y)
		var w: float = o[4]
		var h: float = o[5]
		var kind: int = o[6]
		var fl: int = o[7]
		var q: Vector2 = vol.poly[i] + d * o[2]
		var c := _v3(q, y + o[3])
		var sd := float((idx * 73 + p.seed * 31) & 255) / 255.0
		var col: Color = trim
		if kind in [S.DOOR, S.DOOR_FLUSH, S.DOOR_ARCH]:
			col = r.door_c
		elif kind == S.GARAGE or kind == S.GARAGE_WOOD:
			col = r.trim if p.hs % 3 else r.body
			if kind == S.GARAGE_WOOD:
				col = r.trim if p.hs % 2 else r.door_c
		elif r.win == S.SHEET or kind == S.SLIDER or kind == S.PATIO:
			col = Color("8d8a84") if p.hs % 3 else Color("4a3a2e")
			if r.deco in ["mimo"]:
				col = Color("d8d8d4")
		if o.size() > 8: # Hero houses choose their own frame colour and light.
			if o[9] != null:
				col = o[9]
			if o[8] > 0.0:
				sd = o[8]
		col.a = sd
		var k2 := Vector2((kind + (32 if r.recess else 0)) * 64.0 + w, hs + h)
		var out := 0.03
		if lod == 0:
			if fl & BAY_F and w > 1.4:
				wall.box(c - Vector3(0, 0.35, 0), d3 * (w * 0.5 + 0.12), n3 * 0.45, h + 0.5, trim, Vector2(S.PAINT, 50), 1 | 4 | 8)
				b.s[HouseBatch.ROOF].quad(c + Vector3(0, h + 0.15, 0) - d3 * (w * 0.5 + 0.2) + n3 * 0.6, c + Vector3(0, h + 0.15, 0) + d3 * (w * 0.5 + 0.2) + n3 * 0.6, c + Vector3(0, h + 0.5, 0) + d3 * w * 0.45, c + Vector3(0, h + 0.5, 0) - d3 * w * 0.45, (Vector3.UP + n3 * 0.5).normalized(), _shade(r.roof_c, 1, body.a), Rect2(0, 0, w, 0.7), Vector2(r.roof, 0))
				out = 0.47
			elif fl & HousePlan.TRIM:
				wall.box(c - Vector3(0, 0.0 if o[3] < 0.3 else 0.07, 0), d3 * (w * 0.5 + 0.09), n3 * 0.045, h + (0.09 if o[3] < 0.3 else 0.16), trim, pk, 1 | 4 | 8 | 16)
				out = 0.055
			if fl & HousePlan.SILL and o[3] > 0.3:
				wall.box(c - Vector3(0, 0.12, 0), d3 * (w * 0.5 + 0.14), n3 * 0.1, 0.07, trim, pk, 1 | 4 | 8 | 16)
			if fl & HousePlan.SHUT and w < 2.6:
				var sw := minf(0.42, w * 0.3)
				var sc := _shade(r.door_c, 0.9, sd)
				for s: float in [-1.0, 1.0]:
					var x: float = o[2] + s * (w * 0.5 + 0.12 + sw * 0.5)
					if x > sw * 0.5 and x < vol.len[i] - sw * 0.5:
						wall.box(c + d3 * s * (w * 0.5 + 0.12 + sw * 0.5) - Vector3(0, 0.04, 0), d3 * sw * 0.5, n3 * 0.05, h + 0.08, sc, Vector2(S.LOUVER, 50), 1 | 4 | 8 | 16)
			if fl & HousePlan.AWN:
				_awning(wall, c + Vector3(0, h + 0.2, 0), d3, n3, w + 0.3, _shade(r.door_c, 1.0, sd))
			if fl & HousePlan.BROW:
				wall.box(c + Vector3(0, h + 0.16, 0) + n3 * 0.3, d3 * (w * 0.5 + 0.35), n3 * 0.3, 0.13, trim, pk, 63)
		if fl & HousePlan.BALC:
			_balcony(b, c, d3, n3, w + 0.9, 1.25, trim, body, sd, lod)
		var a := c + n3 * out - d3 * w * 0.5
		var u := Vector3(0, h, 0)
		g.quad(a, a + d3 * w, a + d3 * w + u, a + u, n3, col, Rect2(0, 0, w, h), k2)

const BAY_F := 64

static func _awning(wall: HouseBatch.Surf, c: Vector3, d3: Vector3, n3: Vector3, w: float, col: Color) -> void:
	var a := c - d3 * w * 0.5
	var e := c + d3 * w * 0.5
	var o := n3 * 0.85 - Vector3(0, 0.55, 0)
	var k := Vector2(16, 50)
	wall.quad(a + o, e + o, e, a, (Vector3.UP + n3 * 0.6).normalized(), col, Rect2(0, 0, w, 1.0), k)
	wall.quad(a + o - Vector3(0, 0.18, 0), e + o - Vector3(0, 0.18, 0), e + o, a + o, n3, col, Rect2(0, 0, w, 0.18), k)
	wall.tri(e + o, e + Vector3(0, -0.55, 0), e, d3, col, Vector2.ZERO, Vector2(0.1, 0), Vector2(0.1, 0.1), k)
	wall.tri(a + Vector3(0, -0.55, 0), a + o, a, -d3, col, Vector2.ZERO, Vector2(0.1, 0), Vector2(0.1, 0.1), k)

static func _balcony(b: HouseBatch, c: Vector3, d3: Vector3, n3: Vector3, w: float, depth: float, trim: Color, body: Color, sd: float, lod: int) -> void:
	var wall := b.s[HouseBatch.WALL]
	wall.box(c - Vector3(0, 0.2, 0) + n3 * depth * 0.5, d3 * w * 0.5, n3 * depth * 0.5, 0.18, _shade(body, 0.96, body.a), Vector2(S.STUCCO, 50), 63)
	var g := b.s[HouseBatch.OPENING]
	var u := Vector3(0, 1.02, 0)
	var a := c - d3 * w * 0.5 + n3 * (depth - 0.05)
	var e := a + d3 * w
	var k := Vector2(S.RAIL * 64.0 + minf(w, 60.0), 1.02)
	var col := Color(trim.r, trim.g, trim.b, sd)
	g.quad(a, e, e + u, a + u, n3, col, Rect2(0, 0, w, 1.02), k)
	if lod == 0:
		k = Vector2(S.RAIL * 64.0 + depth, 1.02)
		g.quad(a - n3 * depth, a, a + u, a - n3 * depth + u, -d3, col, Rect2(0, 0, depth, 1.02), k)
		g.quad(e, e - n3 * depth, e - n3 * depth + u, e + u, d3, col, Rect2(0, 0, depth, 1.02), k)

static func _tower(p: Dictionary, lod: int, b: HouseBatch, body: Color, trim: Color, y: float) -> void:
	var g := b.s[HouseBatch.OPENING]
	var fh: float = p.r.floor_h
	var vol: Dictionary = p.vols[0]
	var hs: float = p.hs * 32.0
	for i in vol.poly.size():
		var l: float = vol.len[i]
		if l < 2.0:
			continue
		var d3 := Vector3(vol.d[i].x, 0, vol.d[i].y)
		var n3 := Vector3(vol.n[i].x, 0, vol.n[i].y)
		var a := _v3(vol.poly[i], y) + n3 * 0.03 + d3 * 0.4
		var e := a + d3 * (l - 0.8)
		var u0 := Vector3(0, fh, 0)
		var u1 := Vector3(0, fh * p.floors, 0)
		var col := Color(trim.r, trim.g, trim.b, float((i * 37 + p.seed) & 255) / 255.0)
		g.quad(a + u0, e + u0, e + u1, a + u1, n3, col, Rect2(0, 0, l - 0.8, fh * (p.floors - 1)), Vector2(S.GRID_WALL * 64.0 + minf(l - 0.8, 60.0), hs + fh))
		if l > 9.0 and absf(vol.n[i].dot(p.f)) > 0.6:
			for k in range(1, p.floors):
				_balcony(b, _v3(vol.poly[i] + vol.d[i] * l * 0.5, y + k * fh), d3, n3, l * 0.86, 1.5, trim, body, col.a, lod if p.floors < 12 else 1)

static func _far_openings(p: Dictionary, b: HouseBatch, y: float) -> void:
	# Only what reads at 400 m: the two biggest street openings.
	var g := b.s[HouseBatch.OPENING]
	var left := 6
	for o: Array in p.ops:
		var vol: Dictionary = p.vols[o[0]]
		if o[4] * o[5] < 1.4 or vol.n[o[1]].dot(p.f) < 0.5 or left <= 0:
			continue
		left -= 1
		var n3 := Vector3(vol.n[o[1]].x, 0, vol.n[o[1]].y)
		var d3 := Vector3(vol.d[o[1]].x, 0, vol.d[o[1]].y)
		var a := _v3(vol.poly[o[1]] + vol.d[o[1]] * (o[2] - o[4] * 0.5), y + o[3]) + n3 * 0.05
		var u := Vector3(0, o[5], 0)
		var col: Color = p.r.trim
		col.a = float((left * 73 + p.seed * 31) & 255) / 255.0
		g.quad(a, a + d3 * o[4], a + d3 * o[4] + u, a + u, n3, col, Rect2(0, 0, o[4], o[5]), Vector2(o[6] * 64.0 + o[4], p.hs * 32.0 + o[5]))

static func _porch(p: Dictionary, lod: int, b: HouseBatch, body: Color, trim: Color, y: float) -> void:
	if p.door.is_empty():
		return
	var dr: Dictionary = p.door
	var vol: Dictionary = p.vols[dr.v]
	var wall := b.s[HouseBatch.WALL]
	var roof := b.s[HouseBatch.ROOF]
	var d3 := Vector3(dr.d.x, 0, dr.d.y)
	var n3 := Vector3(dr.n.x, 0, dr.n.y)
	var r: Dictionary = p.r
	var pk := Vector2(S.PAINT, 50)
	var ck := Vector2(S.CONCRETE, 50)
	var cc := Color(0.72, 0.70, 0.66, body.a)
	var base: float = p.base
	if p.porch.is_empty():
		if lod == 0:
			var c := _v3(dr.p, y - base - 0.2) + n3 * 0.6
			wall.box(c, d3 * (dr.w * 0.5 + 0.4), n3 * 0.6, base + 0.18, cc, ck, 29)
			_steps(wall, c + n3 * 0.6, d3, n3, dr.w * 0.5 + 0.3, base, cc, ck)
		return
	var po: Dictionary = p.porch
	var x0: float = po.x0
	var x1: float = po.x1
	var dep: float = po.depth
	var w := x1 - x0
	var m := _v3(vol.poly[dr.e] + vol.d[dr.e] * (x0 + x1) * 0.5, y)
	if lod == 0:
		wall.box(m + n3 * dep * 0.5 - Vector3(0, base + 0.3, 0), d3 * w * 0.5, n3 * dep * 0.5, base + 0.28, cc, ck, 29)
		_steps(wall, _v3(dr.p, y - base - 0.2) + n3 * dep, d3, n3, dr.w * 0.5 + 0.4, base, cc, ck)
	var rc := _shade(r.roof_c, 1.0, body.a)
	var h1: float = minf(vol.y1 + 0.02, 3.0)
	var h0: float = h1 - 0.42
	var rk := Vector2(r.roof, 0)
	match po.kind:
		"portico", "gable":
			var g := w * 0.5 + 0.2
			var hb := 2.45 if po.kind == "portico" else 2.25
			var rise := g * (0.5 if po.kind == "portico" else 0.85)
			var o := m + Vector3(0, hb + 0.3, 0)
			var e := n3 * (dep + 0.15)
			var up := Vector3(0, rise, 0)
			var hk := Vector2(r.roof, 0)
			var sl := sqrt(g * g + rise * rise)
			roof.quad_uv(o - d3 * g, o - d3 * g + e, o + e + up, o + up, (Vector3.UP * g - d3 * rise).normalized(), rc, Vector2(0, 0), Vector2(dep, 0), Vector2(dep, sl), Vector2(0, sl), hk)
			roof.quad_uv(o + d3 * g + e, o + d3 * g, o + up, o + e + up, (Vector3.UP * g + d3 * rise).normalized(), rc, Vector2(0, 0), Vector2(dep, 0), Vector2(dep, sl), Vector2(0, sl), hk)
			var tc: Color = trim if po.kind == "portico" else body
			wall.tri(o - d3 * g + n3 * dep, o + d3 * g + n3 * dep, o + up + n3 * dep, n3, tc, Vector2.ZERO, Vector2(w, 0), Vector2(w * 0.5, rise), pk)
			wall.box(m + n3 * dep * 0.5 + Vector3(0, hb, 0), d3 * g, n3 * (dep * 0.5 + 0.06), 0.3, trim, pk, 47)
			if lod == 0:
				var cols := 4 if po.kind == "portico" and w > 3.4 else 2
				for j in cols:
					var x := (float(j) / (cols - 1) - 0.5) * (w - 0.4)
					var q := m + d3 * x + n3 * (dep - 0.2)
					if po.kind == "portico":
						wall.post(q, 0.15, 0.125, hb, 8, trim, pk, false)
						wall.box(q, d3 * 0.2, n3 * 0.2, 0.14, trim, pk, 31)
						wall.box(q + Vector3(0, hb - 0.12, 0), d3 * 0.18, n3 * 0.18, 0.12, trim, pk, 15)
					else:
						wall.box(q, d3 * 0.08, n3 * 0.08, hb, trim, pk, 15)
		"arcade":
			_arcade(b, m, d3, n3, w, dep, body, rc, r, lod)
		"stoop":
			wall.box(m + n3 * dep * 0.5 + Vector3(0, 2.42, 0), d3 * w * 0.5, n3 * dep * 0.5, 0.14, trim, pk, 63)
		_:
			var ov := 0.3
			var a := m - d3 * (w * 0.5 + ov)
			var c := m + d3 * (w * 0.5 + ov)
			var o := n3 * (dep + ov)
			var nn := (Vector3.UP * dep + n3 * 0.42).normalized()
			roof.quad(a + o + Vector3(0, h0, 0), c + o + Vector3(0, h0, 0), c + Vector3(0, h1, 0), a + Vector3(0, h1, 0), nn, rc, Rect2(0, 0, w + ov * 2.0, dep + ov), rk)
			wall.quad(a + o + Vector3(0, h0 - 0.2, 0), c + o + Vector3(0, h0 - 0.2, 0), c + o + Vector3(0, h0 + 0.01, 0), a + o + Vector3(0, h0 + 0.01, 0), n3, trim, Rect2(0, 0, w, 0.2), pk)
			if lod == 0:
				wall.tri(c + o + Vector3(0, h0 - 0.2, 0), c + Vector3(0, h0 - 0.2, 0), c + Vector3(0, h1, 0), d3, trim, Vector2.ZERO, Vector2(dep, 0), Vector2(dep, 0.5), pk)
				wall.tri(a + Vector3(0, h0 - 0.2, 0), a + o + Vector3(0, h0 - 0.2, 0), a + Vector3(0, h1, 0), -d3, trim, Vector2.ZERO, Vector2(dep, 0), Vector2(0, 0.5), pk)
				wall.box(m + n3 * dep * 0.5 + Vector3(0, h0 - 0.21, 0), d3 * (w * 0.5 + ov), n3 * (dep * 0.5 + ov), 0.02, trim, pk, 32)
				var cnt := maxi(2, int(roundf(w / 2.7)) + 1)
				for j in cnt:
					var x := (float(j) / (cnt - 1) - 0.5) * (w - 0.24)
					if absf(x - (dr.u - (x0 + x1) * 0.5)) < 0.75:
						continue
					var q := m + d3 * x + n3 * (dep - 0.12)
					if po.kind == "deep": # Tapered posts on masonry piers.
						wall.box(q - Vector3(0, 0.0, 0), d3 * 0.26, n3 * 0.26, 0.95, _shade(r.clad.get(r.chim, r.body), 1.0, body.a), Vector2(r.chim if r.chim != S.STUCCO else S.BRICK, 50), 31)
						wall.box(q + Vector3(0, 0.95, 0), d3 * 0.14, n3 * 0.14, h0 - 1.15, trim, pk, 15)
					else:
						wall.box(q, d3 * 0.06, n3 * 0.06, h0 - 0.2, trim, pk, 15)
				if base > 0.6:
					var g := b.s[HouseBatch.OPENING]
					var q := m - d3 * w * 0.5 + n3 * (dep - 0.12)
					var du: float = dr.u - x0
					var u := Vector3(0, 0.9, 0)
					for s: Vector2 in [Vector2(0.2, du - 0.8), Vector2(du + 0.8, w - 0.2)]:
						if s.y - s.x > 0.5:
							g.quad(q + d3 * s.x, q + d3 * s.y, q + d3 * s.y + u, q + d3 * s.x + u, n3, Color(trim.r, trim.g, trim.b, 0.1), Rect2(0, 0, s.y - s.x, 0.9), Vector2(S.RAIL * 64.0 + s.y - s.x, 0.9))

static func _steps(wall: HouseBatch.Surf, c: Vector3, d3: Vector3, n3: Vector3, hw: float, base: float, col: Color, k: Vector2) -> void:
	var cnt := int(base / 0.17)
	for j in cnt:
		var h := base - 0.17 * (j + 1) + 0.18
		wall.box(c + n3 * (0.15 + 0.3 * j), d3 * hw, n3 * 0.15, h, col, k, 29)

## A stucco porch with a round arch and a tiled lean-to roof.
static func _arcade(b: HouseBatch, m: Vector3, d3: Vector3, n3: Vector3, w: float, dep: float, body: Color, rc: Color, r: Dictionary, lod: int) -> void:
	var wall := b.s[HouseBatch.WALL]
	var k := Vector2(S.STUCCO, 50)
	var top := 2.75
	var f := m + n3 * dep
	var cnt := maxi(1, int(roundf(w / 2.1)))
	var bay := w / cnt
	var rad := minf(bay * 0.5 - 0.22, 0.95)
	var spring := top - 0.3 - rad
	var o := f - d3 * w * 0.5
	for j in cnt:
		var c := o + d3 * bay * (j + 0.5)
		var hb := bay * 0.5
		for s: float in [-1.0, 1.0]:
			var p0 := c + d3 * s * (rad + (hb - rad) * 0.5)
			wall.box(p0 - n3 * 0.14, d3 * (hb - rad) * 0.5, n3 * 0.14, top, body, k, 15)
		var seg := 8 if lod == 0 else 4
		for q in seg:
			var t0 := PI * q / seg
			var t1 := PI * (q + 1) / seg
			var a0 := c - d3 * cos(t0) * rad + Vector3(0, spring + sin(t0) * rad, 0)
			var a1 := c - d3 * cos(t1) * rad + Vector3(0, spring + sin(t1) * rad, 0)
			var u0 := Vector3(a0.x, m.y + top, a0.z)
			var u1 := Vector3(a1.x, m.y + top, a1.z)
			wall.quad(a0, a1, u1, u0, n3, body, Rect2(q * 0.2, 2.0, 0.2, 0.5), k)
			if lod == 0: # Thickness of the arch.
				var nn := (Vector3(c.x, m.y + spring, c.z) - (a0 + a1) * 0.5).normalized()
				wall.quad(a0 - n3 * 0.28, a1 - n3 * 0.28, a1, a0, nn, _shade(body, 0.92, body.a), Rect2(0, 0, 0.2, 0.28), k)
	for s: float in [-1.0, 1.0]: # Cheeks: a beam across the open side.
		wall.box(m + d3 * s * (w * 0.5 - 0.14) + n3 * dep * 0.5 + Vector3(0, top - 0.45, 0), d3 * 0.14, n3 * dep * 0.5, 0.45, body, k, 47)
	var ov := 0.25
	var a := m - d3 * (w * 0.5 + ov) + Vector3(0, top + 0.55, 0)
	var c2 := m + d3 * (w * 0.5 + ov) + Vector3(0, top + 0.55, 0)
	var e := n3 * (dep + ov) - Vector3(0, 0.62, 0)
	b.s[HouseBatch.ROOF].quad(a + e, c2 + e, c2, a, (Vector3.UP * dep + n3 * 0.6).normalized(), rc, Rect2(0, 0, w + ov * 2.0, dep + ov), Vector2(r.roof, 0))
	for s: float in [-1.0, 1.0]:
		var q := m + d3 * s * w * 0.5 + Vector3(0, top, 0)
		if s < 0.0: wall.tri(q, q + n3 * dep, q + Vector3(0, 0.5, 0), -d3, body, Vector2.ZERO, Vector2(dep, 0), Vector2(0, 0.5), k)
		else: wall.tri(q + n3 * dep, q, q + Vector3(0, 0.5, 0), d3, body, Vector2.ZERO, Vector2(dep, 0), Vector2(dep, 0.5), k)

static func _chimney(p: Dictionary, lod: int, b: HouseBatch, y: float) -> void:
	var c: Array = p.chim
	var wall := b.s[HouseBatch.WALL]
	var d3 := Vector3(c[1].x, 0, c[1].y)
	var n3 := Vector3(-c[1].y, 0, c[1].x)
	var o := _v3(c[0], y - p.base - 0.3)
	var kind: int = c[4]
	var a: float = p.hs / 63.0
	var col: Color = _shade(p.r.clad.get(kind, p.r.body), 0.95, a) if kind != S.STUCCO else _shade(p.r.body, 1.0, a)
	var h: float = p.top + p.base + 0.3 + 0.75
	if c[5] and lod == 0:
		wall.box(o, d3 * (c[2] + 0.35), n3 * c[3], 1.9 + p.base, col, Vector2(kind, 50), 31)
	wall.box(o, d3 * c[2] * 0.72, n3 * c[3], h, col, Vector2(kind, 50), 31)
	if lod == 0:
		wall.box(o + Vector3(0, h, 0), d3 * (c[2] * 0.72 + 0.07), n3 * (c[3] + 0.07), 0.12, Color(0.62, 0.6, 0.56, a), Vector2(S.CONCRETE, 50), 63)
		wall.box(o + Vector3(0, h + 0.12, 0), d3 * 0.16, n3 * 0.13, 0.26, Color(0.55, 0.32, 0.22, a) if kind != S.STUCCO else col, Vector2(S.PAINT, 50), 31)

static func _lamp_col(p: Dictionary) -> Color:
	var c := Color(1.0, 0.72, 0.42) if p.hs % 5 else Color(1.0, 0.86, 0.62)
	c.a = p.hs / 63.0
	return c

static func _halo(b: HouseBatch, c: Vector3, d: Vector2, n: Vector2, rad: float, col: Color) -> void:
	var g := b.s[HouseBatch.GLOW]
	var d3 := Vector3(d.x, 0, d.y) * rad
	var n3 := Vector3(n.x, 0, n.y)
	var u := Vector3(0, rad, 0)
	var o := c + n3 * 0.09
	g.quad(o - d3 - u, o + d3 - u, o + d3 + u, o - d3 + u, n3, col, Rect2(-1, -1, 2, 2), Vector2(0, 0))

static func _lamps(p: Dictionary, b: HouseBatch, y: float) -> void:
	var wall := b.s[HouseBatch.WALL]
	var col := _lamp_col(p)
	var spots := []
	if not p.door.is_empty():
		spots.append([p.door.p + p.door.d * (p.door.w * 0.5 + 0.35), p.door.n, p.door.d])
	if not p.garage.is_empty() and p.hs % 2 == 0:
		var gn: Vector2 = p.garage.n
		var gd := Vector2(gn.y, -gn.x)
		spots.append([p.garage.p + gd * (p.garage.w * 0.5 + 0.22), gn, gd])
	for s: Array in spots:
		var c := _v3(s[0], y + 1.75)
		var n3 := Vector3(s[1].x, 0, s[1].y)
		var d3 := Vector3(s[2].x, 0, s[2].y)
		wall.box(c + n3 * 0.08, d3 * 0.06, n3 * 0.06, 0.2, Color(col.r, col.g, col.b, p.hs / 63.0), Vector2(S.LAMP, 50), 31)
		wall.box(c + n3 * 0.08 + Vector3(0, 0.2, 0), d3 * 0.08, n3 * 0.08, 0.04, Color(0.1, 0.09, 0.08, 0), Vector2(S.PAINT, 50), 31)
		_halo(b, c, s[2], s[1], 1.7, col)
		var g := b.s[HouseBatch.GLOW]
		var o := _v3(s[0], y - p.base + 0.09) + n3 * 1.0
		g.quad(o - d3 * 2.6 + n3 * 2.6, o + d3 * 2.6 + n3 * 2.6, o + d3 * 2.6 - n3 * 0.9, o - d3 * 2.6 - n3 * 0.9, Vector3.UP, col, Rect2(-1, -1, 2, 1.35), Vector2(1, 0))
		b.lights.append([c + n3 * 0.5, col, 6.0])

static func _roof_bits(p: Dictionary, b: HouseBatch, y: float) -> void:
	var vol: Dictionary = p.vols[p.vols.size() - 1]
	var c := Vector2.ZERO
	for q: Vector2 in vol.poly:
		c += q
	c /= vol.poly.size()
	if not Geometry2D.is_point_in_polygon(c, vol.poly):
		return
	var wall := b.s[HouseBatch.WALL]
	var f: Vector2 = p.f
	var rt: Vector2 = p.rt
	var d3 := Vector3(rt.x, 0, rt.y)
	var n3 := Vector3(f.x, 0, f.y)
	var grey := Color(0.62, 0.61, 0.58, 0.3)
	if vol.form == "flat":
		if vol.has("hidden") or p.style in ["deco_house", "shed", "spanish"]:
			return
		var k: int = 1 + p.hs % 3
		for j in k:
			var q: Vector2 = c + rt * (j - (k - 1) * 0.5) * 3.2 - f * (1.0 + j % 2)
			if Geometry2D.is_point_in_polygon(q, vol.poly):
				wall.box(_v3(q, y + vol.y1 + 0.2), d3 * 0.6, n3 * 0.45, 0.8, grey, Vector2(S.LOUVER, 50), 31)
		return
	for j in 2:
		var q := c - f * (1.2 + j) + rt * (j * 2.4 - 0.9)
		if Geometry2D.is_point_in_polygon(q, vol.poly):
			wall.post(_v3(q, y + vol.y1), 0.05, 0.05, p.top - vol.y1 + 0.25, 5, grey, Vector2(S.PAINT, 50), false)
	if p.hs % 5 < 2 and p.style != "shed": # Rooftop aerial.
		b.prop("antenna", Transform3D(Basis(Vector3.UP, p.hs * 1.7), _v3(c, y + p.top - 0.3)))

static func _band(wall: HouseBatch.Surf, vol: Dictionary, i: int, y: float, h: float, out: float, col: Color, kind := 7) -> void:
	var q: Vector2 = vol.poly[i] + vol.d[i] * vol.len[i] * 0.5 + vol.n[i] * out * 0.5
	wall.box(_v3(q, y), Vector3(vol.d[i].x, 0, vol.d[i].y) * (vol.len[i] * 0.5 + out), Vector3(vol.n[i].x, 0, vol.n[i].y) * out * 0.5, h, col, Vector2(kind, 50), 49)

static func _deco(p: Dictionary, b: HouseBatch, body: Color, trim: Color, y: float) -> void:
	var r: Dictionary = p.r
	var wall := b.s[HouseBatch.WALL]
	var pk := Vector2(S.PAINT, 50)
	var main := -1
	var vol: Dictionary = p.vols[p.vols.size() - 1]
	for i in vol.poly.size():
		if vol.n[i].dot(p.f) > 0.7 and (main < 0 or vol.len[i] > vol.len[main]):
			main = i
	if main < 0:
		return
	var L: float = vol.len[main]
	var d3 := Vector3(vol.d[main].x, 0, vol.d[main].y)
	var n3 := Vector3(vol.n[main].x, 0, vol.n[main].y)
	var mid := _v3(vol.poly[main] + vol.d[main] * L * 0.5, y)
	match r.deco:
		"beams":
			if vol.form != "flat" or vol.over > 0.1:
				var cnt := int(L / 1.8)
				for j in cnt + 1:
					var x := (float(j) / maxf(cnt, 1) - 0.5) * (L - 0.2)
					wall.box(mid + d3 * x + n3 * vol.over * 0.45 + Vector3(0, vol.y1 - 0.36, 0), d3 * 0.05, n3 * vol.over * 0.5, 0.2, trim, pk, 45)
		"quoins":
			for i in vol.poly.size():
				var h: int = (i + vol.poly.size() - 1) % vol.poly.size()
				if vol.n[i].dot(p.f) > 0.7 and vol.d[h].cross(vol.d[i]) < -0.8 and vol.len[i] > 2.0:
					for s in int((vol.y1 - 0.3) / 0.42):
						var w := 0.42 if s % 2 else 0.28
						wall.box(_v3(vol.poly[i] + vol.d[i] * (w * 0.5 - 0.03) + vol.n[i] * 0.02, y + s * 0.42), d3 * w * 0.5, n3 * 0.03, 0.38, trim, pk, 1 | 4 | 8)
			_band(wall, vol, main, y + vol.y1 - 0.55, 0.18, 0.08, trim)
		"symmetry":
			_band(wall, vol, main, y + vol.y1 - 0.5, 0.26, 0.12, trim)
			if p.floors > 1:
				_band(wall, vol, main, y + r.floor_h - 0.05, 0.14, 0.05, trim)
		"timber":
			if p.floors > 1:
				_band(wall, vol, main, y + r.floor_h, 0.2, 0.06, trim)
		"shop":
			_band(wall, vol, main, y + 3.05, 0.75, 0.16, trim)
			_band(wall, vol, main, y + vol.y1 + vol.parapet - 0.25, 0.3, 0.12, trim)
		"dingbat":
			_dingbat_front(p, b, vol, main, mid, d3, n3, trim, y)
		"mimo":
			_band(wall, vol, main, y + vol.y1 + vol.parapet - 0.2, 0.34, 0.9, trim)
			for j in 3: # Angled pylons carrying a thin canopy.
				wall.box(mid + d3 * (j - 1) * 1.1 + n3 * 1.9, d3 * 0.05, n3 * 0.28, 3.0, trim, pk, 15)
			wall.box(mid + n3 * 1.3 + Vector3(0, 3.0, 0), d3 * 2.6, n3 * 1.3, 0.14, _shade(r.door_c, 1.05, body.a), pk, 63)
			_neon(b, mid + n3 * 2.62 + Vector3(0, 3.05, 0), d3 * 2.6, n3, p)
		"deco", "deco_small":
			_art_deco(p, b, vol, main, mid, d3, n3, L, body, trim, y)

static func _neon(b: HouseBatch, c: Vector3, r: Vector3, n: Vector3, p: Dictionary) -> void:
	var cols := [Color(1.0, 0.16, 0.5), Color(0.1, 0.85, 0.95), Color(0.3, 0.45, 1.0), Color(1.0, 0.45, 0.12), Color(0.25, 1.0, 0.6)]
	var col: Color = cols[p.hs % 5]
	col.a = p.hs / 63.0
	b.s[HouseBatch.WALL].box(c, r, n * 0.03, 0.05, col, Vector2(S.NEON, 50), 49)
	var g := b.s[HouseBatch.GLOW]
	var u := Vector3(0, 0.9, 0)
	var o := c - n * 0.02 + Vector3(0, 0.025, 0)
	g.quad(o - r - u, o + r - u, o + r + u, o - r + u, n, col, Rect2(-1, -1, 2, 2), Vector2(2, 0))

static func _art_deco(p: Dictionary, b: HouseBatch, vol: Dictionary, main: int, mid: Vector3, d3: Vector3, n3: Vector3, L: float, body: Color, trim: Color, y: float) -> void:
	var wall := b.s[HouseBatch.WALL]
	var pk := Vector2(S.PAINT, 50)
	var sk := Vector2(S.STUCCO, 50)
	var top: float = vol.y1 + vol.parapet
	var fh: float = p.r.floor_h
	var small: bool = p.r.deco == "deco_small"
	var n: int = vol.poly.size()
	# Speed lines wrap the front, curved corners included.
	for i in n:
		if vol.n[i].dot(p.f) > -0.2:
			for s in 3:
				_band(wall, vol, i, y + top - 0.42 - s * 0.2, 0.08, 0.04, trim)
			if not small:
				_band(wall, vol, i, y - 0.35, 0.5, 0.06, _shade(trim, 0.85, trim.a), S.TERRAZZO)
	# Stepped centre rising through the parapet, with fins.
	var cw := clampf(L * 0.3, 1.8, 5.0)
	var steps := 3 if L > 9.0 and not small else 2
	for s in steps:
		var hw := cw * (0.5 - 0.13 * s)
		wall.box(mid + n3 * (0.1 + 0.03 * s) + Vector3(0, top - 0.9, 0), d3 * hw, n3 * (0.16 + 0.03 * s), 0.9 + 0.38 * (s + 1), body, sk, 31)
	var fins := 3 if not small else 1
	var fy := fh - 0.1 if p.floors > 1 else 2.6
	for j in fins:
		var x := (j - (fins - 1) * 0.5) * cw * 0.2
		var tall := top - fy + 0.4 * steps + (0.45 if j == fins / 2 else 0.1)
		wall.box(mid + d3 * x + n3 * 0.32 + Vector3(0, fy, 0), d3 * 0.09, n3 * 0.14, tall, trim, pk, 31)
	if not small:
		_neon(b, mid + n3 * 0.35 + Vector3(0, top - 0.12, 0) - d3 * (cw * 0.5 + (L * 0.5 - cw * 0.5) * 0.5), d3 * (L - cw) * 0.24, n3, p)
		_neon(b, mid + n3 * 0.35 + Vector3(0, top - 0.12, 0) + d3 * (cw * 0.5 + (L * 0.5 - cw * 0.5) * 0.5), d3 * (L - cw) * 0.24, n3, p)
		# Vertical tube on the middle fin.
		var col := Color(1.0, 0.16, 0.5) if p.hs % 2 else Color(0.1, 0.85, 0.95)
		col.a = 0.5
		wall.box(mid + n3 * 0.48 + Vector3(0, fy + 0.1, 0), d3 * 0.03, n3 * 0.03, top - fy + 0.4 * steps, col, Vector2(S.NEON, 50), 13)
		# Canopy over the entrance, porch terrace in front.
		wall.box(mid + n3 * 1.1 + Vector3(0, 2.75, 0), d3 * cw * 0.6, n3 * 1.1, 0.16, trim, pk, 63)
		_neon(b, mid + n3 * 2.23 + Vector3(0, 2.8, 0), d3 * cw * 0.6, n3, p)
		p.sign = [mid + n3 * 0.55 + Vector3(0, top + 0.3, 0), n3, cw]
	# Portholes either side of the top.
	var g := b.s[HouseBatch.OPENING]
	for s: float in [-1.0, 1.0]:
		var busy := false # No porthole through a garage door or a window.
		for o: Array in p.ops:
			var u0: float = L * 0.5 + s * (cw * 0.5 + 0.75)
			var y0: float = top - 1.75 if not small else 1.45
			if p.vols[o[0]] == vol and o[1] == main and absf(o[2] - u0) < o[4] * 0.5 + 0.5 and o[3] < y0 + 0.8 and o[3] + o[5] > y0 - 0.1:
				busy = true
		if not busy and L > cw + 2.4 and (small or p.hs % 2 == 0):
			var c := mid + d3 * s * (cw * 0.5 + 0.75) + n3 * 0.04 + Vector3(0, top - 1.75 if not small else 1.45, 0)
			if small and absf(s * (cw * 0.5 + 0.75)) < 1.4:
				continue
			if not small and p.floors < 2:
				continue
			var u := Vector3(0, 0.7, 0)
			g.quad(c - d3 * 0.35, c + d3 * 0.35, c + d3 * 0.35 + u, c - d3 * 0.35 + u, n3, Color(trim.r, trim.g, trim.b, 0.3), Rect2(0, 0, 0.7, 0.7), Vector2(S.PORTHOLE * 64.0 + 0.7, p.hs * 32.0 + 0.7))

static func _dingbat_front(p: Dictionary, b: HouseBatch, vol: Dictionary, main: int, mid: Vector3, d3: Vector3, n3: Vector3, trim: Color, y: float) -> void:
	var wall := b.s[HouseBatch.WALL]
	var pk := Vector2(S.PAINT, 50)
	var L: float = vol.len[main]
	if p.carport > 0.0:
		var cnt := maxi(2, int(L / 5.2))
		for j in cnt + 1:
			var x := (float(j) / cnt - 0.5) * (L - 0.3)
			wall.box(mid + d3 * x - n3 * 0.25 - Vector3(0, p.base + 0.2, 0), d3 * 0.055, n3 * 0.055, 2.7 + p.base, trim, pk, 15)
		_band(wall, vol, main, y + 2.45, 0.32, 0.05, trim)
	# The starburst.
	var spots := [0.0, L] # The widest blank stretch of the top floor.
	var vi: int = p.vols.find(vol)
	for o: Array in p.ops:
		if o[0] == vi and o[1] == main and o[3] + o[5] > vol.y1 - 1.6:
			spots.append(o[2])
	spots.sort()
	var at := L * 0.5
	var wide := 0.0
	for j in spots.size() - 1:
		if spots[j + 1] - spots[j] > wide:
			wide = spots[j + 1] - spots[j]
			at = (spots[j] + spots[j + 1]) * 0.5
	var c := mid + d3 * (at - L * 0.5) + n3 * 0.07 + Vector3(0, vol.y1 - 1.2, 0)
	var gold := _shade(p.r.door_c, 1.1, 0.5)
	for j in 4:
		var a := PI * j / 4.0 + 0.2
		var ax := d3 * cos(a) + Vector3.UP * sin(a)
		var px := d3 * -sin(a) + Vector3.UP * cos(a)
		var l := 0.95 if j % 2 == 0 else 0.6
		wall.quad(c - ax * l, c - px * 0.045, c + ax * l, c + px * 0.045, n3, gold, Rect2(0, 0, 1, 0.1), pk)
	b.lights.append([mid + n3 * -2.0 + Vector3(0, 2.2, 0), Color(0.8, 1.0, 0.85), 8.0])
