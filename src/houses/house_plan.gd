class_name HousePlan
## Turns a footprint and its facts into a design: volumes, roofs, openings, garage, door, porch.
## Edges run left to right seen from outside. Openings: [volume, edge, u centre, y bottom, w, h, kind, flags].

const TRIM := 1
const SILL := 2
const SHUT := 4
const AWN := 8
const BROW := 16
const BALC := 32
const BAY := 64
const FULL_BALC := 128

static func make(footprint: PackedVector2Array, height: float, info: Dictionary, seed: int) -> Dictionary:
	var v := RandomNumberGenerator.new()
	v.seed = hash(seed)
	var a := RandomNumberGenerator.new()
	var index: int = info.get("index", seed)
	var tract: int = info.get("tract", seed)
	var rebuilt := v.randf() < 0.12 # Someone renovated.
	var plan_no := posmod(index * 3 + index / 5, 4)
	a.seed = hash(seed if rebuilt else tract * 31 + plan_no)
	var poly := HouseRoof.clean(footprint)
	if poly.size() < 3 or absf(HouseRoof.area(poly)) < 3.0:
		return {}
	poly = HouseRoof.square_up(poly)
	var area := -HouseRoof.area(poly)
	var f: Vector2 = info.get("street", Vector2(0, 1))
	f = f.normalized() if f.length() > 0.01 else Vector2(0, 1)
	var rt := Vector2(f.y, -f.x)
	var style := HouseStyle.pick(info, area, height, a)
	var r := HouseStyle.rules(style, info.get("region", "valley"), a, v, index)
	var p := {"style": style, "r": r, "f": f, "rt": rt, "poly": poly, "area": area, "seed": seed, "info": info, "vols": [], "ops": [], "garage": {}, "door": {}, "porch": {},
		"y": info.get("ground", 0.0), "base": r.base, "drop": 0.7 + info.get("slope", 0.0), "hs": posmod(seed * 7 + 13, 63), "chim": [], "carport": 0.0, "flip": v.randf() < 0.5}
	var fh: float = r.floor_h
	var floors: int = info.get("levels", 0)
	if floors <= 0:
		if r.form == "flat":
			floors = maxi(1, int(roundf((height - 0.6) / fh)))
		else:
			floors = 2 if height > 6.6 else 1
			if height > 11.0:
				floors = 3
	if style == "shed":
		floors = 1
	elif style == "shop":
		floors = clampi(floors, 1, 3)
	floors = clampi(floors, 1, 60)
	p.floors = floors
	if poly.size() > 44 and r.form != "flat":
		r.form = "flat"
	if style in ["deco", "deco_house", "mimo"]:
		poly = _round_front(poly, f, 2.4 if style == "deco" else 1.4, v)
	var top := floors * fh + 0.15
	# A smaller upper storey rising through the lower roof reads better than a full box on big plans.
	var pop: bool = floors >= 2 and r.form != "flat" and area > 150.0 and not r.has("estate") and (r.deco == "pop" or v.randf() < 0.6)
	if pop:
		var up := _upper(poly, f, rt, v, area)
		if up.size() >= 4:
			_volume(p, poly, 0.0, fh + 0.1, r, v, 2.6)
			_volume(p, up, fh - 0.3, fh * 2.0 + 0.2, r, v, 1e9)
		else:
			pop = false
	if not pop:
		if style == "dingbat" and floors >= 2:
			_dingbat(p, poly, top, r, v)
		elif style in ["concrete", "eighties"] and area > 120.0:
			_stacked(p, poly, floors, fh, r, v, area)
		else:
			_volume(p, poly, 0.0, top, r, v, 1e9)
	_facade(p, r, v, a)
	if r.chimney > 0.0 and v.randf() < r.chimney:
		_chimney(p, r, v)
	return p

static func _round_front(poly: PackedVector2Array, f: Vector2, rad: float, v: RandomNumberGenerator) -> PackedVector2Array:
	var n := poly.size()
	var out := PackedVector2Array()
	var both := v.randf() < 0.45
	var side := v.randi() % 2
	for i in n:
		var a := poly[(i + n - 1) % n]
		var b := poly[i]
		var c := poly[(i + 1) % n]
		var d0 := (b - a).normalized()
		var d1 := (c - b).normalized()
		var n0 := Vector2(-d0.y, d0.x)
		var n1 := Vector2(-d1.y, d1.x)
		var first := n1.dot(f) > 0.8 # Left corner of a front wall.
		var last := n0.dot(f) > 0.8
		if d0.cross(d1) < -0.8 and (first or last) and (both or int(first) == side) and minf(a.distance_to(b), b.distance_to(c)) > rad * 2.2:
			for k in 6:
				var t := PI * 0.5 * k / 5.0
				out.append(b - d0 * rad * (1.0 - sin(t)) + d1 * rad * (1.0 - cos(t)))
		else:
			out.append(b)
	return out

static func _bounds(poly: PackedVector2Array, f: Vector2, rt: Vector2) -> Rect2:
	var b := Rect2(Vector2(poly[0].dot(rt), poly[0].dot(f)), Vector2.ZERO)
	for q in poly:
		b = b.expand(Vector2(q.dot(rt), q.dot(f)))
	return b

static func _clip(poly: PackedVector2Array, f: Vector2, rt: Vector2, x0: float, x1: float, y0: float, y1: float) -> PackedVector2Array:
	var rect := PackedVector2Array([rt * x0 + f * y0, rt * x1 + f * y0, rt * x1 + f * y1, rt * x0 + f * y1])
	var best := PackedVector2Array()
	var ba := 0.0
	for q: PackedVector2Array in Geometry2D.intersect_polygons(poly, rect):
		var ar := absf(HouseRoof.area(q))
		if ar > ba:
			ba = ar
			best = q
	return HouseRoof.clean(best, 0.3) if best.size() >= 3 else best

static func _upper(poly: PackedVector2Array, f: Vector2, rt: Vector2, v: RandomNumberGenerator, area: float) -> PackedVector2Array:
	var b := _bounds(poly, f, rt)
	var w := b.size.x * v.randf_range(0.48, 0.66)
	var x: float = b.position.x + [0.0, b.size.x - w, (b.size.x - w) * 0.5][v.randi() % 3]
	var inset := Geometry2D.offset_polygon(poly, -0.12, Geometry2D.JOIN_MITER)
	if inset.is_empty():
		return PackedVector2Array()
	var q := _clip(inset[0], f, rt, x, x + w, b.position.y + b.size.y * v.randf_range(0.0, 0.25), b.end.y - v.randf_range(1.0, 2.6))
	if q.size() < 4 or -HouseRoof.area(q) < maxf(35.0, area * 0.22):
		return PackedVector2Array()
	return q

static func _volume(p: Dictionary, poly: PackedVector2Array, y0: float, y1: float, r: Dictionary, v: RandomNumberGenerator, tmax: float, form := "") -> Dictionary:
	var n := poly.size()
	var d := PackedVector2Array()
	var nn := PackedVector2Array()
	var len := PackedFloat32Array()
	for i in n:
		var e := poly[(i + 1) % n] - poly[i]
		var l := e.length()
		e = e / maxf(l, 1e-4)
		d.append(e)
		nn.append(Vector2(-e.y, e.x))
		len.append(l)
	if form == "":
		form = r.form
	var kinds := PackedInt32Array()
	kinds.resize(n)
	kinds.fill(r.wall)
	if r.front != null and r.front >= 0 and r.front != r.wall:
		# The second cladding goes on some of the street faces, whole faces only.
		for i in n:
			if nn[i].dot(p.f) > 0.75 and v.randf() < (0.55 if len[i] < 7.5 else 0.3):
				kinds[i] = r.front
	var vol := {"poly": poly, "d": d, "n": nn, "len": len, "y0": y0, "y1": y1, "form": form, "kinds": kinds, "over": r.over, "tmax": tmax, "parapet": 0.0, "weights": PackedFloat32Array(), "pitch": r.pitch, "tall": PackedFloat32Array()}
	if form == "flat":
		vol.parapet = 0.0 if r.over > 0.1 else ([0.45, 0.75, 1.0][v.randi() % 3] if p.style != "shed" else 0.2)
	else:
		vol.weights = _weights(vol, p.f, form, r, v)
		if form == "low":
			vol.pitch = 0.13
	p.vols.append(vol)
	return vol

## Which edges stand up as gables.
static func _weights(vol: Dictionary, f: Vector2, form: String, r: Dictionary, v: RandomNumberGenerator) -> PackedFloat32Array:
	var n: int = vol.poly.size()
	var w := PackedFloat32Array()
	w.resize(n)
	w.fill(1.0)
	if form == "hip":
		return w
	var d: PackedVector2Array = vol.d
	var len: PackedFloat32Array = vol.len
	if form == "shed" and n <= 8:
		# One plane rising away from the longest side.
		var best := 0
		for i in n:
			if len[i] * (1.0 + 0.4 * absf(vol.n[i].dot(f))) > len[best] * (1.0 + 0.4 * absf(vol.n[best].dot(f))):
				best = i
		if n == 4:
			w.fill(0.0)
			w[best] = 1.0
			return w
	var order := []
	for i in n:
		var h := (i + n - 1) % n
		var j := (i + 1) % n
		if d[h].cross(d[i]) > -0.95 or d[i].cross(d[j]) > -0.95:
			continue
		if len[i] < 2.4 or len[i] > 13.5 or (len[i] > 8.6 and len[i] > 1.12 * minf(len[h], len[j])):
			continue
		if n == 4 and len[i] > len[h] * 1.05 and form != "front":
			continue
		var fr: float = vol.n[i].dot(f)
		var score := v.randf() * 0.2 - len[i] * 0.02
		if form == "cross":
			if fr < 0.7 and v.randf() < 0.45:
				continue
			score += fr * 2.0
		elif form == "front":
			score += 3.0 * absf(fr)
		else:
			score += 1.0 - absf(fr) * 0.4
		order.append([score, i])
	order.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	for o: Array in order:
		var i: int = o[1]
		if w[(i + n - 1) % n] > 0.0 and w[(i + 1) % n] > 0.0:
			w[i] = 0.0
	return w

static func _dingbat(p: Dictionary, poly: PackedVector2Array, top: float, r: Dictionary, v: RandomNumberGenerator) -> void:
	var b := _bounds(poly, p.f, p.rt)
	var depth := minf(5.6, b.size.y * 0.35)
	var back := _clip(poly, p.f, p.rt, b.position.x - 1.0, b.end.x + 1.0, b.position.y - 1.0, b.end.y - depth)
	if back.size() < 4 or b.size.x < 7.0:
		_volume(p, poly, 0.0, top, r, v, 1e9)
		return
	var g := _volume(p, back, 0.0, 2.55, r, v, 1e9, "flat")
	g.parapet = 0.0
	g.over = 0.0
	g.hidden = true
	_volume(p, poly, 2.5, top, r, v, 1e9)
	p.carport = depth

## Modern and eighties houses: two boxes that slide past each other.
static func _stacked(p: Dictionary, poly: PackedVector2Array, floors: int, fh: float, r: Dictionary, v: RandomNumberGenerator, area: float) -> void:
	var b := _bounds(poly, p.f, p.rt)
	var k := v.randf_range(0.42, 0.62)
	var left := v.randf() < 0.5
	var cut := b.position.x + b.size.x * (k if left else 1.0 - k)
	var qa := _clip(poly, p.f, p.rt, b.position.x - 1, cut, b.position.y - 1, b.end.y + 1)
	var qb := _clip(poly, p.f, p.rt, cut, b.end.x + 1, b.position.y - 1, b.end.y + 1)
	var whole := absf(HouseRoof.area(qa)) + absf(HouseRoof.area(qb)) if qa.size() > 3 and qb.size() > 3 else 0.0
	if whole < area * 0.96:
		_volume(p, poly, 0.0, floors * fh + 0.15, r, v, 1e9, "" if poly.size() == 4 or r.form == "flat" else "gable")
		return
	var ya := floors * fh + 0.2
	var yb := maxf(floors - 1, 1) * fh + (0.55 if floors == 1 else 0.2)
	var form := ""
	if left == (v.randf() < 0.7):
		_volume(p, qa, 0.0, ya, r, v, 1e9, form)
		_volume(p, qb, 0.0, yb, r, v, 1e9, form)
	else:
		_volume(p, qa, 0.0, yb, r, v, 1e9, form)
		_volume(p, qb, 0.0, ya, r, v, 1e9, form)

static func _op(p: Dictionary, vi: int, e: int, u: float, y: float, w: float, h: float, kind: int, flags := 0) -> void:
	p.ops.append([vi, e, u, y, w, h, kind, flags])

## A row of equal windows centred in [x0, x1].
static func _row(p: Dictionary, vi: int, e: int, x0: float, x1: float, y: float, w: float, h: float, kind: int, step: float, flags := 0) -> int:
	var l := x1 - x0
	if l < w + 0.5:
		if l < w * 0.6 + 0.5 or w < 0.8:
			return 0
		w = l - 0.5
	var k := maxi(1, int(l / maxf(step, w + 0.45)))
	for j in k:
		_op(p, vi, e, x0 + l * (j + 0.5) / k, y, w, h, kind, flags)
	return k

static func _facade(p: Dictionary, r: Dictionary, v: RandomNumberGenerator, a: RandomNumberGenerator) -> void:
	var f: Vector2 = p.f
	var rt: Vector2 = p.rt
	var fh: float = r.floor_h
	var units: bool = r.pack == "units"
	var bb := _bounds(p.poly, f, rt)
	# Street faces at ground level, as free spans.
	var spans := []
	for vi in p.vols.size():
		var vol: Dictionary = p.vols[vi]
		if vol.y0 > 0.5:
			continue
		for i in vol.poly.size():
			if vol.n[i].dot(f) > 0.7 and vol.len[i] > 1.2:
				var m: Vector2 = vol.poly[i] + vol.d[i] * vol.len[i] * 0.5
				spans.append({"v": vi, "e": i, "x0": 0.35, "x1": vol.len[i] - 0.35, "fwd": m.dot(f), "lat": m.dot(rt), "l": vol.len[i]})
	if p.style == "shed":
		_shed(p, spans, r, v)
		return
	if spans.is_empty():
		for i in p.vols[0].poly.size():
			if p.vols[0].len[i] > 3.0:
				spans.append({"v": 0, "e": i, "x0": 0.35, "x1": p.vols[0].len[i] - 0.35, "fwd": 0.0, "lat": 0.0, "l": p.vols[0].len[i]})
				break
	var mid := bb.get_center().x
	# Garage: the street wing nearest a side lot line, else the end of the longest wall.
	if p.info.get("garage", true) and not units and not spans.is_empty() and p.area > 75.0:
		var best: Dictionary = {}
		var bs := -1e9
		for s: Dictionary in spans:
			var room: float = s.x1 - s.x0
			if room < 2.9 or (room < 5.0 and p.info.get("year", 1955) > 1965):
				continue
			var sc: float = absf(s.lat - mid) / bb.size.x * 3.0 + (s.fwd - bb.end.y) * 0.25
			if room > 4.7 and room < 8.5:
				sc += 1.6
			elif room > 8.5:
				sc -= 0.3 if room > 10.5 else 1.5
			if sc > bs:
				bs = sc
				best = s
		if not best.is_empty():
			var room: float = best.x1 - best.x0
			var gw := 4.9 if room > 5.3 else 2.6
			var u: float
			if room < 8.4:
				u = (best.x0 + best.x1) * 0.5
				if room < gw + 2.4:
					best.x1 = best.x0
				elif (best.lat > mid):
					u = best.x1 - gw * 0.5 - 0.4
					best.x1 = u - gw * 0.5 - 0.3
				else:
					u = best.x0 + gw * 0.5 + 0.4
					best.x0 = u + gw * 0.5 + 0.3
			elif (best.lat > mid + 0.5) or (absf(best.lat - mid) <= 0.5 and p.flip):
				u = best.x1 - gw * 0.5 - 0.3
				best.x1 = u - gw * 0.5 - 0.5
			else:
				u = best.x0 + gw * 0.5 + 0.3
				best.x0 = u + gw * 0.5 + 0.5
			if p.base > 0.35:
				p.garage_low = p.base - 0.1
			_op(p, best.v, best.e, u, -p.base + 0.05, gw, 2.15 + (p.base - 0.2) * 0.5, r.garage, TRIM if r.casing else 0)
			var vol: Dictionary = p.vols[best.v]
			p.garage = {"p": vol.poly[best.e] + vol.d[best.e] * u, "w": gw, "n": vol.n[best.e], "side": 1.0 if (vol.poly[best.e] + vol.d[best.e] * u).dot(rt) > mid else -1.0}
	# Front door: a recessed or central street face.
	var ds: Dictionary = {}
	var dbest := -1e9
	for s: Dictionary in spans:
		var room: float = s.x1 - s.x0
		if room < 1.1:
			continue
		var sc: float = -absf(s.lat - mid) / bb.size.x * 2.0 - (s.fwd - bb.position.y) / maxf(bb.size.y, 1.0) * 1.2 + minf(room, 6.0) * 0.12 + v.randf() * 0.3
		if r.deco in ["symmetry", "deco", "mimo", "balcony"]:
			sc = room - absf(s.lat - mid) * 0.3
		if sc > dbest:
			dbest = sc
			ds = s
	if not ds.is_empty():
		var room: float = ds.x1 - ds.x0
		var dw := 1.0 if room < 2.0 or not r.has("estate") else 1.9
		if units:
			dw = minf(2.2, room - 0.2)
		var u: float
		if room < 3.4 or r.deco in ["symmetry", "deco", "mimo"]:
			u = (ds.x0 + ds.x1) * 0.5
		else:
			var gs: float = p.garage.get("side", 1.0 if p.flip else -1.0)
			u = ds.x1 - 1.0 if gs > 0.0 else ds.x0 + 1.0
		var vol: Dictionary = p.vols[ds.v]
		_op(p, ds.v, ds.e, u, 0.0, dw, 2.1 if not r.has("estate") else 2.5, r.door, TRIM if r.casing else 0)
		p.door = {"p": vol.poly[ds.e] + vol.d[ds.e] * u, "n": vol.n[ds.e], "d": vol.d[ds.e], "w": dw, "v": ds.v, "e": ds.e, "u": u, "x0": ds.x0, "x1": ds.x1}
		var spl := ds.duplicate()
		spl.x1 = u - dw * 0.5 - 0.25
		ds.x0 = u + dw * 0.5 + 0.25
		spans.append(spl)
		_porch(p, r, v)
	# Street windows on the ground floor.
	var trim: int = (TRIM if r.casing else 0) | (SILL if r.sills else 0)
	var shut := SHUT if v.randf() < r.shutter else 0
	var living := false
	var wide := spans.duplicate()
	wide.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x.x1 - x.x0 > y.x1 - y.x0)
	for s: Dictionary in wide:
		var room: float = s.x1 - s.x0
		if room < 1.0:
			continue
		if p.style == "shop":
			var k := maxi(1, int(room / 4.2))
			for j in k:
				_op(p, s.v, s.e, s.x0 + room * (j + 0.5) / k, 0.12, room / k - 0.45, 2.75, HouseStyle.STORE, AWN if v.randf() < 0.35 else 0)
			continue
		if r.deco in ["symmetry", "deco"]:
			_row(p, s.v, s.e, s.x0, s.x1, r.sill, r.win_w, r.win_h, r.win, r.win_w + (1.2 if r.deco == "symmetry" else 1.5), trim | shut | (BROW if r.deco == "deco" else 0))
			continue
		if not living and room > 2.7 and not units:
			living = true
			var pw := clampf(room * 0.55, 1.8, 3.4)
			var y0 := 0.55
			var ph := 1.6
			var fl := trim
			if r.big == HouseStyle.SHEET:
				y0 = 0.05
				ph = minf(fh - 0.35, 2.5)
				pw = clampf(room - 0.5, 1.8, 7.0)
			elif r.big == HouseStyle.ARCHED:
				ph = 1.95
				pw = clampf(room * 0.4, 1.4, 2.2)
			elif r.big == HouseStyle.LEADED:
				fl |= BAY
			elif v.randf() < 0.18:
				fl |= AWN
			if room > pw + 3.4:
				_op(p, s.v, s.e, s.x0 + pw * 0.5 + 0.7, y0, pw, ph, r.big, fl)
				_row(p, s.v, s.e, s.x0 + pw + 1.2, s.x1, r.sill, r.win_w, r.win_h, r.win, 3.1, trim | shut)
			else:
				_op(p, s.v, s.e, (s.x0 + s.x1) * 0.5, y0, pw, ph, r.big, fl | (shut if r.big == HouseStyle.HUNG else 0))
			continue
		_row(p, s.v, s.e, s.x0, s.x1, r.sill, minf(r.win_w, room - 0.5) if room < 2.2 else r.win_w, r.win_h, r.win, 3.0, trim | shut | (AWN if v.randf() < 0.06 else 0))
	_upper_rows(p, r, v, trim, shut, bb)
	_sides(p, r, v, trim)

static func _shed(p: Dictionary, spans: Array, r: Dictionary, v: RandomNumberGenerator) -> void:
	var best := {}
	for s: Dictionary in spans:
		if best.is_empty() or s.l > best.l:
			best = s
	if best.is_empty():
		return
	var vol: Dictionary = p.vols[0]
	var u: float = best.l * 0.5
	if best.l > 5.5:
		_op(p, 0, best.e, u, 0.0, 4.9, 2.1, r.garage, TRIM)
	elif best.l > 3.1:
		_op(p, 0, best.e, u, 0.0, 2.6, 2.1, r.garage, TRIM)
	elif best.l > 1.3:
		_op(p, 0, best.e, u, 0.0, 0.85, 2.0, r.door, TRIM)
	if best.l > 3.1:
		p.garage = {"p": vol.poly[best.e] + vol.d[best.e] * u, "w": minf(best.l - 0.6, 4.9), "n": vol.n[best.e], "side": 1.0}

static func _porch(p: Dictionary, r: Dictionary, v: RandomNumberGenerator) -> void:
	var d: Dictionary = p.door
	if r.porch == "" or r.porch == "eave" and v.randf() < 0.35:
		return
	var w := 0.0
	var depth := 1.5
	var x0: float = d.x0 - 0.2
	var x1: float = d.x1 + 0.2
	match r.porch:
		"eave", "deep":
			depth = 1.7 if r.porch == "eave" else 2.3
			if x1 - x0 > 9.5:
				if d.u - x0 < x1 - d.u: x1 = x0 + 8.0
				else: x0 = x1 - 8.0
		"shed", "arcade", "gable":
			w = 3.0 if r.porch != "arcade" else 4.2
			x0 = maxf(x0, d.u - w * 0.5)
			x1 = minf(x1, d.u + w * 0.5)
			depth = 1.6 if r.porch != "arcade" else 2.0
		"portico":
			x0 = maxf(x0, d.u - 2.0)
			x1 = minf(x1, d.u + 2.0)
			depth = 1.8
		"stoop":
			x0 = maxf(x0, d.u - 0.9)
			x1 = minf(x1, d.u + 0.9)
			depth = 1.1
	if x1 - x0 < 1.4:
		return
	p.porch = {"kind": r.porch, "x0": x0, "x1": x1, "depth": depth}

static func _upper_rows(p: Dictionary, r: Dictionary, v: RandomNumberGenerator, trim: int, shut: int, bb: Rect2) -> void:
	var fh: float = r.floor_h
	var units: bool = r.pack == "units"
	for vi in p.vols.size():
		var vol: Dictionary = p.vols[vi]
		var top: int = int(roundf((vol.y1 - 0.15) / fh))
		if p.style == "tower":
			continue
		for i in vol.poly.size():
			var fr: float = vol.n[i].dot(p.f)
			if fr < 0.7 or vol.len[i] < 1.8:
				continue
			for k in range(1, top):
				var y := k * fh
				if y < vol.y0 - 0.2:
					continue
				var fl := trim | shut
				var kind: int = r.win
				var step: float = 2.7
				match r.deco:
					"deco": fl |= BROW; step = r.win_w + 1.5
					"symmetry": step = r.win_w + 1.2
					"mimo", "balcony":
						if vol.len[i] > 6.0 and (vi + i + (0 if r.deco == "mimo" else k)) % 2 == 0:
							kind = HouseStyle.PATIO
							var c := maxi(1, int(vol.len[i] / 4.6))
							for j in c:
								_op(p, vi, i, vol.len[i] * (j + 0.5) / c, y + 0.05, 2.4, 2.1, kind, BALC)
							continue
						step = 3.6
					"block":
						if v.randf() < 0.4:
							kind = HouseStyle.GLASSBLOCK
					"modern":
						if vol.len[i] > 4.0:
							_op(p, vi, i, vol.len[i] * 0.5, y + 0.1, vol.len[i] - 1.2, 2.5, HouseStyle.SHEET, BALC if v.randf() < 0.4 else 0)
							continue
					"dingbat":
						step = 3.4
				_row(p, vi, i, 0.35, vol.len[i] - 0.35, y + r.sill, r.win_w, r.win_h, kind, step, fl)
			# Tall eighties walls get a high window under the slope; deco gets portholes.
			if r.deco == "block" and top == 1 and vol.weights.size() > 0 and vol.weights[i] == 0.0 and vol.len[i] > 3.0 and vol.len[i] < 9.0:
				_op(p, vi, i, vol.len[i] * 0.5, vol.y1 + 0.15, minf(vol.len[i] * 0.4, 2.4), 0.7, HouseStyle.SHEET, 0)

## Sides and back: fewer, smaller, plainer.
static func _sides(p: Dictionary, r: Dictionary, v: RandomNumberGenerator, trim: int) -> void:
	var fh: float = r.floor_h
	var units: bool = r.pack == "units"
	if p.style == "tower":
		return
	for vi in p.vols.size():
		var vol: Dictionary = p.vols[vi]
		var top: int = int(roundf((vol.y1 - 0.15) / fh))
		for i in vol.poly.size():
			var fr: float = vol.n[i].dot(p.f)
			if fr > 0.7 or vol.len[i] < 1.9:
				continue
			for k in top:
				var y := k * fh
				if y < vol.y0 - 0.2:
					continue
				if fr < -0.7 and vol.len[i] > 4.5 and not units:
					_op(p, vi, i, vol.len[i] * 0.35, y + 0.05, 2.4, 2.05, HouseStyle.PATIO, trim & TRIM)
					_row(p, vi, i, vol.len[i] * 0.35 + 1.7, vol.len[i] - 0.3, y + r.sill, minf(r.win_w, 1.4), minf(r.win_h, 1.2), r.win if r.win != HouseStyle.SHEET else HouseStyle.SLIDER, 3.6, trim & TRIM)
				elif p.style == "shop":
					if v.randf() < 0.25:
						_op(p, vi, i, vol.len[i] * 0.5, 0.0, 0.95, 2.05, HouseStyle.DOOR_FLUSH, 0)
				else:
					var ww: float = minf(r.win_w, 1.3)
					var kind: int = r.win if r.win != HouseStyle.SHEET else HouseStyle.SLIDER
					_row(p, vi, i, 0.5, vol.len[i] - 0.5, y + r.sill + (0.35 if v.randf() < 0.3 else 0.0), ww, minf(r.win_h, 1.2) * (0.6 if v.randf() < 0.25 else 1.0), kind, 3.4 if units else 4.6, trim & TRIM)

static func _chimney(p: Dictionary, r: Dictionary, v: RandomNumberGenerator) -> void:
	# Against an outer side wall, or through the roof near the middle.
	var vol: Dictionary = p.vols[0]
	var best := -1
	var bs := 0.0
	for i in vol.poly.size():
		var side := 1.0 - absf(vol.n[i].dot(p.f))
		if side > 0.7 and vol.len[i] > 3.5 and vol.len[i] * v.randf_range(0.7, 1.0) > bs:
			bs = vol.len[i]
			best = i
	if best < 0:
		return
	var inside := v.randf() < 0.45
	var u: float = vol.len[best] * v.randf_range(0.35, 0.65)
	if not inside: # Leave no window behind the stack.
		p.ops = p.ops.filter(func(o: Array) -> bool: return not (o[0] == 0 and o[1] == best and absf(o[2] - u) < o[4] * 0.5 + 0.9))
	var q: Vector2 = vol.poly[best] + vol.d[best] * u + vol.n[best] * (0.28 if not inside else -2.2)
	p.chim = [q, vol.d[best], v.randf_range(0.6, 0.95), 0.3 if not inside else 0.35, r.chim, not inside]
