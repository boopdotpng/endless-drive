extends RefCounted
## Individually modelled places: the 1986 downtown skyline, the river rail bridge, bascule spans, Star Island houses.
## Everything is written into a Geo in map metres (x east, z south), ground at G.

const Geo := preload("res://src/worlds/miami/geo.gd")
const Look := preload("res://src/worlds/miami/look.gd")
const Letters := preload("res://src/worlds/miami/letters.gd")
const G := 2.2
const RED := Color(1.0, 0.06, 0.03)

static func spark(k: Geo, p: Vector3, size: float, col: Color, e := 1.0, blink := -1.0) -> void:
	var f := k.s("spark")
	var i := f.v.size()
	for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		f.vert(p, Vector3.UP, c, Vector2(size, blink), Color(col, e))
	f.idx.append_array([i, i + 1, i + 2, i, i + 2, i + 3])

static func _rect(x0: float, x1: float, z0: float, z1: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)])

## Tower walls. mode "facade": tint and style feed the city shader; "flood": tint is the light, `throw` its reach.
static func prism(k: Geo, poly: PackedVector2Array, y0: float, y1: float, total: float, tint: Color, style := 0.8, mode := "facade", reach := 60.0, bay := 3.0) -> void:
	var cw := Geometry2D.is_polygon_clockwise(poly)
	var f := k.s(mode)
	var s := 0.0
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var d := b - a
		var l := d.length()
		if l < 0.05: continue
		d /= l
		var n := Vector2(-d.y, d.x) if cw else Vector2(d.y, -d.x)
		var p := [k.at(a.x, y0, a.y), k.at(b.x, y0, b.y), k.at(b.x, y1, b.y), k.at(a.x, y1, a.y)]
		if mode == "facade":
			f.quad(p[0], p[1], p[2], p[3], k.dir(n.x, n.y), Vector2(s, y0), Vector2(s + l, y0), Vector2(s + l, y1), Vector2(s, y1), Vector2(total, style), tint)
		else:
			var t := (y1 - y0) / reach
			var i0 := f.v.size()
			for q in [[p[0], 0.0, y0, s], [p[1], 0.0, y0, s + l], [p[2], t, y1, s + l], [p[3], t, y1, s]]:
				f.vert(q[0], k.dir(n.x, n.y), Vector2(q[1], q[2]), Vector2(bay, q[3]), tint)
			f.tri(i0, i0 + 1, i0 + 2)
			f.tri(i0, i0 + 2, i0 + 3)
		if y0 < 8.0: k.face_quad(p[0], p[1], p[1] + Vector3.UP * 12.0, p[0] + Vector3.UP * 12.0)
		s += l
	var idx := Geometry2D.triangulate_polygon(poly)
	var g := k.s("facade")
	var base := g.v.size()
	for q in poly: g.vert(k.at(q.x, y1, q.y), Vector3.UP, q, Vector2(total, -1), Color(0.5, 0.5, 0.5, 0.5))
	for i in range(0, idx.size(), 3): g.tri(base + idx[i], base + idx[i + 1], base + idx[i + 2])

static func hip(k: Geo, x0: float, x1: float, z0: float, z1: float, y: float, rise: float, col: Color, over := 0.7) -> void:
	x0 -= over; x1 += over; z0 -= over; z1 += over
	var f := k.s("stucco")
	var r := minf(x1 - x0, z1 - z0) * 0.5
	var a: Vector2
	var b: Vector2
	if x1 - x0 >= z1 - z0: a = Vector2(x0 + r, (z0 + z1) * 0.5); b = Vector2(x1 - r, (z0 + z1) * 0.5)
	else: a = Vector2((x0 + x1) * 0.5, z0 + r); b = Vector2((x0 + x1) * 0.5, z1 - r)
	var pa := k.at(a.x, y + rise, a.y)
	var pb := k.at(b.x, y + rise, b.y)
	var c := [k.at(x0, y, z0), k.at(x1, y, z0), k.at(x1, y, z1), k.at(x0, y, z1)]
	var tops := [[pb, pa], [pb, pb], [pa, pb], [pa, pa]] if x1 - x0 >= z1 - z0 else [[pa, pa], [pb, pa], [pb, pb], [pa, pb]]
	for i in 4:
		var u: Vector3 = c[i]
		var v: Vector3 = c[(i + 1) % 4]
		var nn := (v - u).cross(tops[i][1] - u).normalized()
		if nn.y < 0.0: nn = -nn
		f.flat(u, v, tops[i][0], tops[i][1], nn, Vector2(0.85, 0), col)

static func corner_beacons(k: Geo, poly: PackedVector2Array, y: float, size := 0.9) -> void:
	for i in poly.size():
		if i % maxi(1, poly.size() / 4) == 0: spark(k, k.at(poly[i].x, y + 1.5, poly[i].y), size, RED, 1.6, fmod(poly[i].x * 0.37 + y * 0.11, 1.0))

# ------------------------------------------------------------------ downtown
## Quarter-round tower in three receding drums, each washed by its own floodlights from the terrace below.
static func tiered_tower(k: Geo, o: Vector3, face: Vector3) -> void:
	k.frame(o, face)
	var plan := func(r: float, flat: float) -> PackedVector2Array:
		var p := PackedVector2Array([Vector2(flat, -flat), Vector2(-flat, -flat)])
		p.append_array(Geo.arc(0, -flat, r, PI, 0.0, 18))
		return p
	prism(k, plan.call(34.0, 34.0), 0, 14, 14, Look.lin("c9c4bb"), 0.75)
	var hues := [Color(0.10, 0.62, 1.0, 0.0), Color(0.95, 0.12, 0.62, 1.0), Color(1.0, 0.46, 0.18, 0.0)]
	var tiers := [[14.0, 112.0, 31.0], [112.0, 150.0, 26.0], [150.0, 184.0, 20.5]]
	for i in 3:
		var t: Array = tiers[i]
		var p: PackedVector2Array = plan.call(t[2], t[2] * 0.94)
		prism(k, p, t[0], t[1], 191, hues[i], 0.8, "flood", [70.0, 42.0, 40.0][i], 2.4)
		# Terrace lip with the lamps, bright from below.
		k.wall(p.slice(2), t[1] - 1.4, t[1] + 0.6, Color(0.7, 0.7, 0.7), false)
	var top: PackedVector2Array = plan.call(20.0, 19.0)
	prism(k, plan.call(15.0, 14.0), 184, 191, 191, hues[2], 0.8, "flood", 14.0, 2.4)
	k.column(0, -12, 191, 206, 0.35, 0.1, Color(0.6, 0.6, 0.6), "stucco", 6)
	spark(k, k.at(0, 206, -12), 1.2, RED, 2.0, 0.2)
	corner_beacons(k, top, 184)

## 55 floors of pale granite whose bay corner climbs down in nine steps.
static func finance_tower(k: Geo, o: Vector3, face: Vector3) -> void:
	k.frame(o, face)
	var stone := Color(0.78, 0.76, 0.72, 0.42)
	prism(k, _rect(-24, 24, -20, 20), 0, 188, 233, stone, 0.86)
	for i in 9:
		var c := 3.4 * (i + 1)
		var y0 := 188.0 + i * 5.0
		var p := PackedVector2Array([Vector2(-24, -20), Vector2(24, -20), Vector2(24, 20 - c), Vector2(24 - c * 0.45, 20 - c), Vector2(24 - c * 0.45, 20 - c * 0.45), Vector2(24 - c, 20 - c * 0.45), Vector2(24 - c, 20), Vector2(-24, 20)])
		prism(k, p, y0, y0 + 5.0, 233, stone, 0.86)
		# Crisp architectural warm uplighting along each sawtooth crown terrace.
		k.halo(k.at(24 - c, y0 + 0.4, 20.1), k.at(24, y0 + 0.4, 20 - c), Vector3.UP * 2.4, Color(1.0, 0.78, 0.48), 0.65)
	prism(k, _rect(-34, -25, -20, 26), 0, 58, 58, stone, 0.86)
	for q: Vector2 in [Vector2(-23, -19), Vector2(23, -19), Vector2(-23, 19)]: spark(k, k.at(q.x, 234.5, q.y), 1.3, RED, 2.0, fmod(absf(q.x + q.y) * 0.13, 1.0))

static func _chamfer(hw: float, hd: float, ch: float) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(-hw + ch, -hd), Vector2(hw - ch, -hd), Vector2(hw, -hd + ch), Vector2(hw, hd - ch),
		Vector2(hw - ch, hd), Vector2(-hw + ch, hd), Vector2(-hw, hd - ch), Vector2(-hw, -hd + ch),
	])

## Modern Brickell glass skyscraper: chamfered curtain-wall prism, sky-terrace glow band, luminous vertical fins and crown.
static func brickell_glass_tower(k: Geo, o: Vector3, face: Vector3, hw: float, hd: float, h: float, tint: Color, accent: String, accent_col: Color, stepped := true) -> void:
	k.frame(o, face)
	var podium := _chamfer(hw * 1.18, hd * 1.14, 3.2)
	prism(k, podium, 0.0, 22.0, h, Color(tint.r * 0.85, tint.g * 0.88, tint.b * 0.92, tint.a), 0.92)
	var mid_h := h * (0.72 if stepped else 0.86)
	var shaft := _chamfer(hw, hd, 4.2)
	prism(k, shaft, 22.0, mid_h, h, tint, 0.96)
	# Illuminated recessed sky-terrace band.
	var terrace := _chamfer(hw * 0.95, hd * 0.95, 3.8)
	prism(k, terrace, mid_h, mid_h + 4.5, h, Color(accent_col.r, accent_col.g, accent_col.b, 0.3), 0.9, "flood", 14.0, 2.8)
	# Upper receding crown prism with architectural flood wash.
	var top_hw := hw * (0.82 if stepped else 0.92)
	var top_hd := hd * (0.82 if stepped else 0.92)
	var crown := _chamfer(top_hw, top_hd, 3.8)
	prism(k, crown, mid_h + 4.5, h - 10.0, h, tint, 0.96)
	prism(k, _chamfer(top_hw * 0.94, top_hd * 0.94, 3.4), h - 10.0, h, h, Color(accent_col.r, accent_col.g, accent_col.b, 0.6), 0.92, "flood", 18.0, 2.6)
	# Sleek vertical architectural light fins along the four corners.
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var fx := sx * (hw - 2.1)
			var fz := sz * (hd - 2.1)
			k.tube(PackedVector3Array([k.at(fx, 22.0, fz), k.at(fx, mid_h, fz)]), accent, 0.14)
			var cx := sx * (top_hw - 1.9)
			var cz := sz * (top_hd - 1.9)
			k.tube(PackedVector3Array([k.at(cx, mid_h + 4.5, cz), k.at(cx, h, cz)]), accent, 0.14)
	# Crisp crown perimeter ring + aviation beacons.
	var ring := PackedVector3Array()
	for q: Vector2 in crown: ring.append(k.at(q.x, h - 0.5, q.y))
	ring.append(ring[0])
	k.tube(ring, accent, 0.16)
	corner_beacons(k, crown, h, 1.1)

## Iconic curved-prow waterfront sail skyscraper at the mouth of the Miami River facing Biscayne Bay.
static func brickell_sail_tower(k: Geo, o: Vector3, face: Vector3, h: float, tint: Color, accent: String, accent_col: Color) -> void:
	k.frame(o, face)
	var sail_plan := func(scale_x: float, scale_z: float) -> PackedVector2Array:
		var p := PackedVector2Array([Vector2(-24.0 * scale_x, -16.0 * scale_z), Vector2(10.0 * scale_x, -16.0 * scale_z)])
		for i in 11:
			var t := float(i) / 10.0
			var ang := lerpf(-PI * 0.48, PI * 0.48, t)
			p.append(Vector2(10.0 * scale_x + cos(ang) * 18.0 * scale_x, sin(ang) * 16.0 * scale_z))
		p.append(Vector2(-24.0 * scale_x, 16.0 * scale_z))
		return p
	var tiers := [[0.0, 20.0, 1.06, 1.04], [20.0, h * 0.42, 1.0, 1.0], [h * 0.42, h * 0.72, 0.90, 0.92], [h * 0.72, h - 14.0, 0.78, 0.84]]
	for t: Array in tiers:
		prism(k, sail_plan.call(t[2], t[3]), t[0], t[1], h, tint, 0.97)
	# Sweeping illuminated upper sail crown washed in cool aqua/champagne light.
	var top_p: PackedVector2Array = sail_plan.call(0.68, 0.76)
	prism(k, top_p, h - 14.0, h, h, Color(accent_col.r, accent_col.g, accent_col.b, 0.5), 0.94, "flood", 22.0, 2.4)
	# Luminous vertical spine tracing the bay-facing curved prow.
	var prow := PackedVector3Array([k.at(28.2, 20.0, 0.0), k.at(28.0, h * 0.42, 0.0), k.at(25.2, h * 0.72, 0.0), k.at(21.8, h - 14.0, 0.0), k.at(19.0, h, 0.0)])
	k.tube(prow, accent, 0.18)
	var top_ring := PackedVector3Array()
	for q: Vector2 in top_p: top_ring.append(k.at(q.x, h - 0.4, q.y))
	top_ring.append(top_ring[0])
	k.tube(top_ring, accent, 0.16)
	corner_beacons(k, top_p, h, 1.2)

## Tall slab with deep concrete ribs, and its near neighbour, a wedge in travertine.
static func ribbed_tower(k: Geo, o: Vector3, face: Vector3, hw: float, hd: float, h: float, tint: Color, ribs: int) -> void:
	k.frame(o, face)
	prism(k, _rect(-hw, hw, -hd, hd), 0, h, h, tint, 0.62)
	for i in ribs + 1:
		var x := lerpf(-hw, hw, float(i) / ribs)
		for z: float in [-hd - 0.5, hd + 0.5]: k.block(x - 0.45, x + 0.45, 6.0, h + 1.5, minf(z, z * 0.99), maxf(z, z * 0.99) + 0.5, Color(0.42, 0.40, 0.37))
	k.block(-hw * 0.6, hw * 0.6, h, h + 6, -hd * 0.6, hd * 0.6, Color(0.36, 0.35, 0.33))
	corner_beacons(k, _rect(-hw, hw, -hd, hd), h)

static func wedge_tower(k: Geo, o: Vector3, face: Vector3, h: float, tint: Color) -> void:
	k.frame(o, face)
	prism(k, PackedVector2Array([Vector2(-26, -14), Vector2(26, -14), Vector2(15, 16), Vector2(-15, 16)]), 0, h, h, tint, 0.55)
	prism(k, PackedVector2Array([Vector2(-14, -8), Vector2(14, -8), Vector2(9, 9), Vector2(-9, 9)]), h, h + 7, h + 7, tint, 0.3)
	corner_beacons(k, PackedVector2Array([Vector2(-26, -14), Vector2(26, -14), Vector2(15, 16), Vector2(-15, 16)]), h)

static func _warm_wash(k: Geo, x0: float, x1: float, z: float, y0: float, y1: float, col: Color, e: float) -> void:
	for sd: float in [-1.0, 1.0]:
		var o := k.fn * 0.06 * sd
		k.s("halo").quad(k.at(x0, y0, z * sd) + o, k.at(x1, y0, z * sd) + o, k.at(x1, y1, z * sd) + o, k.at(x0, y1, z * sd) + o, k.fn * sd, Vector2(0, 0), Vector2(0, 0), Vector2(1, 0), Vector2(1, 0), Vector2(e, 0), col)
		var q := k.fu * 0.06 * sd
		k.s("halo").quad(k.at(z * sd, y0, x0) + q, k.at(z * sd, y0, x1) + q, k.at(z * sd, y1, x1) + q, k.at(z * sd, y1, x0) + q, k.fu * sd, Vector2(0, 0), Vector2(0, 0), Vector2(1, 0), Vector2(1, 0), Vector2(e, 0), col)

## The 1925 newspaper tower by the port: ochre base, square shaft, arcaded belfry, cupola. Lit in amber.
static func freedom_tower(k: Geo, o: Vector3, face: Vector3) -> void:
	k.frame(o, face)
	var ochre := Look.lin("e8cf94")
	var cream := Look.lin("f7eed6")
	var amber := Color(1.0, 0.60, 0.22)
	k.block(-22, 22, 0, 13, -17, 17, ochre, "stucco", true)
	k.block(-22.6, 22.6, 12.4, 13.4, -17.6, 17.6, cream)
	k.block(-15, 15, 13.4, 18, -12, 12, ochre)
	k.block(-15.5, 15.5, 17.6, 18.4, -12.5, 12.5, cream)
	for i in 9:
		var x := -18.0 + i * 4.5
		for z: float in [17.02, -17.02]:
			k.pane(x, z, 0, signf(z), 2.2, 1.0, 5.6, Look.WARM, fmod(i * 0.37, 1.0))
			k.pane(x, z, 0, signf(z), 1.8, 8.2, 2.3, Look.WARM, fmod(i * 0.61, 1.0))
	var s := 7.2
	k.block(-s, s, 18, 53, -s, s, ochre)
	for f in 9:
		for i in 3:
			var x := (i - 1) * 4.0
			for sd: float in [-1.0, 1.0]:
				k.pane(x, sd * (s + 0.02), 0, sd, 1.5, 20.5 + f * 3.5, 2.0, Look.WARM, fmod(f * 0.31 + i * 0.17, 1.0))
				k.pane(sd * (s + 0.02), x, sd, 0, 1.5, 20.5 + f * 3.5, 2.0, Look.WARM, fmod(f * 0.43 + i * 0.29, 1.0))
	k.block(-s - 0.8, s + 0.8, 53, 54.2, -s - 0.8, s + 0.8, cream)
	_warm_wash(k, -s, s, s, 18.5, 46, amber, 2.2)
	_warm_wash(k, -s, s, s, 54, 66, amber, 0.0)
	# Belfry: four corner turrets round an open arcade.
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			k.block(x * 6.0 - 1.1, x * 6.0 + 1.1, 54.2, 60, z * 6.0 - 1.1, z * 6.0 + 1.1, ochre)
			k.column(x * 6.0, z * 6.0, 60, 62.6, 1.2, 0.1, cream, "stucco", 8)
	k.block(-4.6, 4.6, 54.2, 62, -4.6, 4.6, ochre)
	for sd: float in [-1.0, 1.0]:
		for i in 3:
			k.pane((i - 1) * 2.7, sd * 4.62, 0, sd, 1.6, 55.2, 4.8, Color(1.0, 0.72, 0.36), 0.031)
			k.pane(sd * 4.62, (i - 1) * 2.7, sd, 0, 1.6, 55.2, 4.8, Color(1.0, 0.72, 0.36), 0.031)
	k.block(-5.1, 5.1, 62, 62.9, -5.1, 5.1, cream)
	k.column(0, 0, 62.9, 69, 3.4, 3.2, ochre, "stucco", 8)
	k.column(0, 0, 63.4, 68, 3.44, 3.28, Color(1.0, 0.55, 0.2), "glow", 8, Vector2(0.55, 0), false)
	k.column(0, 0, 69, 69.7, 3.9, 3.9, cream, "stucco", 8)
	k.column(0, 0, 69.7, 73.6, 3.2, 1.0, Look.lin("b8703e"), "stucco", 12)
	k.column(0, 0, 73.6, 76, 0.9, 0.8, cream, "stucco", 8)
	k.column(0, 0, 76, 80, 0.5, 0.05, cream, "stucco", 6)
	spark(k, k.at(0, 80, 0), 0.8, RED, 1.2, 0.6)

## The 1928 courthouse: a stone shaft that steps in five times to a pyramid roof.
static func courthouse(k: Geo, o: Vector3, face: Vector3) -> void:
	k.frame(o, face)
	var stone := Color(0.72, 0.68, 0.60, 0.35)
	var steps := [[0.0, 12.0, 30.0, 24.0], [12.0, 58.0, 17.0, 14.5], [58.0, 74.0, 14.0, 12.0], [74.0, 86.0, 11.0, 9.5], [86.0, 95.0, 8.0, 7.0], [95.0, 101.0, 5.6, 5.0]]
	for i in steps.size():
		var t: Array = steps[i]
		prism(k, _rect(-t[2], t[2], -t[3], t[3]), t[0], t[1], 110, stone, 0.12)
		k.block(-t[2] - 0.35, t[2] + 0.35, t[1] - 0.9, t[1] + 0.3, -t[3] - 0.35, t[3] + 0.35, Color(0.66, 0.62, 0.55))
		if i > 1:
			for sd: float in [-1.0, 1.0]:
				for j in 4: k.block((j - 1.5) * t[2] * 0.52 - 0.4, (j - 1.5) * t[2] * 0.52 + 0.4, t[0], t[1] - 1.0, minf(sd * t[3], sd * (t[3] + 0.35)), maxf(sd * t[3], sd * (t[3] + 0.35)), Color(0.66, 0.62, 0.55))
			var g := k.s("halo")
			for sd: float in [-1.0, 1.0]:
				var a := k.fn * sd * 0.42
				g.quad(k.at(-t[2], t[0], sd * t[3]) + a, k.at(t[2], t[0], sd * t[3]) + a, k.at(t[2], t[1], sd * t[3]) + a, k.at(-t[2], t[1], sd * t[3]) + a, k.fn * sd, Vector2(0, 0), Vector2(0, 0), Vector2(0.8, 0), Vector2(0.8, 0), Vector2(2.6, 0), Color(1.0, 0.84, 0.60))
				var b := k.fu * sd * 0.1
				g.quad(k.at(sd * t[2], t[0], -t[3]) + b, k.at(sd * t[2], t[0], t[3]) + b, k.at(sd * t[2], t[1], t[3]) + b, k.at(sd * t[2], t[1], -t[3]) + b, k.fu * sd, Vector2(0, 0), Vector2(0, 0), Vector2(0.8, 0), Vector2(0.8, 0), Vector2(2.6, 0), Color(1.0, 0.84, 0.60))
	hip(k, -5.6, 5.6, -5.0, 5.0, 101.3, 8.0, Look.lin("9a6a4a"), 0.3)
	spark(k, k.at(0, 110.5, 0), 1.0, RED, 1.6, 0.85)

## Elevated rail over the river: concrete box girder on paired piers, a line of coloured tube along both flanks.
static func rail_bridge(k: Geo, a: Vector3, b: Vector3, h: float) -> void:
	var d := b - a
	var l := d.length()
	k.frame(a, d / l)
	var conc := Color(0.40, 0.39, 0.37)
	k.block(-4.2, 4.2, h, h + 0.5, 0, l, conc)
	k.block(-2.4, 2.4, h - 2.0, h, 0, l, conc * 0.9)
	for sd: float in [-1.0, 1.0]:
		k.block(sd * 4.1 - 0.12, sd * 4.1 + 0.12, h + 0.5, h + 1.5, 0, l, conc)
		var seg := int(l / 46.0)
		for i in seg:
			var m: String = ["neon_aqua", "neon_violet", "neon_pink", "neon_coral", "neon_lemon", "neon_mint"][i % 6]
			var p := k.at(sd * 4.3, h + 0.2, l * i / seg)
			var q := k.at(sd * 4.3, h + 0.2, l * (i + 0.97) / seg)
			k.tube(PackedVector3Array([p, q]), m, 0.09)
			k.halo(p - k.fu * sd * 0.02, q - k.fu * sd * 0.02, Vector3.UP * 1.3, Look.NEON[m], 1.3)
	var z := 14.0
	while z < l:
		k.block(-1.1, 1.1, -5.0, h - 2.0, z - 1.0, z + 1.0, conc, "stucco", true)
		k.block(-3.0, 3.0, h - 3.2, h - 2.0, z - 1.1, z + 1.1, conc)
		z += 34.0

## Sleek 4-car 1986 Metrorail train centered at local origin, heading +Z, sitting on y = 0.
static func rail_train(k: Geo, cars := 4) -> void:
	k.frame(Vector3.ZERO, Vector3.BACK)
	var car_len := 21.8
	var gap := 0.8
	var pitch := car_len + gap
	var total := cars * car_len + (cars - 1) * gap
	var z0 := -total * 0.5
	var steel := Color(0.60, 0.62, 0.64)
	var stripe := Look.lin("2fa7a0")
	var dark := Color(0.06, 0.07, 0.08)
	var win := Color(0.86, 1.0, 0.84)
	for i in cars:
		var a := z0 + i * pitch
		var b := a + car_len
		# Bogies / underframe + brushed stainless hull + 1986 turquoise accent stripe + roof AC pods.
		k.block(-1.15, 1.15, 0.0, 0.45, a + 1.2, b - 1.2, dark, "prop", false, Vector2(0.7, 0.2))
		k.block(-1.42, 1.42, 0.42, 3.55, a, b, steel, "prop", false, Vector2(0.24, 0.88))
		k.block(-1.45, 1.45, 1.10, 1.42, a + 0.1, b - 0.1, stripe, "stucco")
		k.block(-0.95, 0.95, 3.55, 3.85, a + 3.2, b - 3.2, steel * 0.82, "prop", false, Vector2(0.4, 0.7))
		if i < cars - 1:
			k.block(-0.95, 0.95, 0.65, 3.25, b, b + gap, dark, "prop", false, Vector2(0.8, 0.1))
		# Illuminated passenger window bands along both flanks.
		for sd: float in [-1.45, 1.45]:
			k.block(sd - 0.015, sd + 0.015, 1.75, 2.82, a + 0.9, b - 0.9, win, "glow", false, Vector2(1.6, 0))
	# Cab windshields, twin warm headlights (+Z nose) and ruby taillights (-Z tail).
	var nose := total * 0.5
	var tail := -total * 0.5
	k.block(-1.12, 1.12, 1.85, 2.95, nose - 0.02, nose + 0.04, Color(0.95, 0.92, 0.78), "glow", false, Vector2(0.9, 0))
	k.block(-1.12, 1.12, 1.85, 2.95, tail - 0.04, tail + 0.02, Color(0.18, 0.20, 0.22), "prop", false, Vector2(0.1, 0.4))
	for sx: float in [-0.85, 0.85]:
		k.block(sx - 0.16, sx + 0.16, 0.88, 1.14, nose, nose + 0.06, Color(1.0, 0.92, 0.72), "glow", false, Vector2(4.2, 0))
		k.block(sx - 0.16, sx + 0.16, 0.88, 1.14, tail - 0.06, tail, Color(1.0, 0.10, 0.06), "glow", false, Vector2(3.6, 0))

# ------------------------------------------------------------------ drawbridge
## Bascule machinery beside an existing deck: tender houses, leaf girders, raised gates, channel lights.
static func bascule(k: Geo, mid: Vector3, d: Vector3, half: float, span := 34.0) -> void:
	k.frame(mid, d)
	var green := Look.lin("5d8f86")
	var cream := Look.lin("f0e2c0")
	for sd: float in [-1.0, 1.0]:
		var x := sd * (half + 0.55)
		# Steel leaves, deeper towards the trunnions, meeting mid-channel.
		for e: float in [-1.0, 1.0]:
			for i in 6:
				var z0 := e * span * 0.5 * i / 6.0
				var z1 := e * span * 0.5 * (i + 1) / 6.0
				var h0 := 0.7 + 1.9 * pow(i / 6.0, 1.6)
				k.block(x - 0.16, x + 0.16, -0.3 - h0, 0.9, minf(z0, z1), maxf(z0, z1), green, "prop", false, Vector2(0.5, 0.3))
				k.block(x - 0.24, x + 0.24, -0.3 - h0, 0.9, z1 - 0.12, z1 + 0.12, green * 0.8, "prop", false, Vector2(0.5, 0.3))
			# Barrier arms, up. Striped, with a lamp that sleeps.
			var g := k.at(sd * (half + 0.9), 0.9, e * (span * 0.5 + 9.0))
			for i in 8: k.s("prop").strut(g + Vector3.UP * i * 0.8 + k.fu * sd * i * 0.05, g + Vector3.UP * (i + 1) * 0.8 + k.fu * sd * (i + 1) * 0.05, 0.12, Vector2(0.6, 0), Color(0.75, 0.75, 0.72) if i % 2 == 0 else Color(0.55, 0.03, 0.02))
			k.block(sd * (half + 0.9) - 0.3, sd * (half + 0.9) + 0.3, -1.0, 1.3, e * (span * 0.5 + 9.0) - 0.3, e * (span * 0.5 + 9.0) + 0.3, cream)
			spark(k, g + Vector3.UP * 0.7, 0.16, RED, 0.8)
		# Piers.
		for e: float in [-1.0, 1.0]: k.block(minf(sd * (half + 0.2), sd * (half + 5.4)), maxf(sd * (half + 0.2), sd * (half + 5.4)), -mid.y - 3.0, -0.2, e * (span * 0.5 + 2.6) - 2.6, e * (span * 0.5 + 2.6) + 2.6, Color(0.42, 0.40, 0.37))
	# Two tender houses on opposite corners: octagonal, tiled cap, green lamp light.
	for q: Vector2 in [Vector2(1, 1), Vector2(-1, -1)]:
		var x := q.x * (half + 3.0)
		var z := q.y * (span * 0.5 + 2.6)
		k.column(x, z, -0.2, 3.4, 2.1, 2.0, cream, "stucco", 8)
		k.column(x, z, 3.4, 3.7, 2.6, 2.6, green, "stucco", 8)
		k.column(x, z, 3.7, 6.2, 1.9, 1.9, Color(0.02, 0.03, 0.03), "prop", 8, Vector2(0.06, 0))
		k.column(x, z, 4.3, 5.7, 1.93, 1.93, Color(1.0, 0.72, 0.40), "glow", 8, Vector2(0.8, 0), false)
		for i in 8: k.s("prop").strut(k.at(x + cos(TAU * i / 8) * 1.98, 3.7, z + sin(TAU * i / 8) * 1.98), k.at(x + cos(TAU * i / 8) * 1.98, 6.2, z + sin(TAU * i / 8) * 1.98), 0.16, Vector2(0.6, 0), cream)
		k.column(x, z, 6.2, 8.4, 2.9, 0.1, Look.lin("b8623e"), "stucco", 8)
		k.column(x, z, 8.4, 9.8, 0.05, 0.03, cream, "stucco", 5)
		spark(k, k.at(x, 9.9, z), 0.25, Color(0.1, 1.0, 0.5), 1.2)

# ------------------------------------------------------------------ Star Island
static func _arches(k: Geo, x0: float, x1: float, z: float, y: float, h: float, n: int, wall: Color, lamp: Color) -> void:
	var sp := (x1 - x0) / n
	for i in n:
		var c := x0 + sp * (i + 0.5)
		var r := sp * 0.36
		k.pane(c, z, 0, 1, r * 2.0, y, h - r, lamp, fmod(i * 0.173 + 0.03, 1.0))
		var g := k.s("glow")
		for j in 6:
			var a := PI * j / 6
			var b := PI * (j + 1) / 6
			g.flat(k.at(c, y + h - r, z + 0.03), k.at(c + cos(a) * r, y + h - r + sin(a) * r, z + 0.03), k.at(c + cos(b) * r, y + h - r + sin(b) * r, z + 0.03), k.at(c, y + h - r, z + 0.03), k.fn, Vector2(0.5, 0), lamp)
			k.s("stucco").strut(k.at(c + cos(a) * r * 1.1, y + h - r + sin(a) * r * 1.1, z + 0.08), k.at(c + cos(b) * r * 1.1, y + h - r + sin(b) * r * 1.1, z + 0.08), 0.2, Geo.MATTE, wall)
	for i in n + 1: k.column(x0 + sp * i, z + 0.05, y, y + h - sp * 0.36, 0.16, 0.13, wall, "stucco", 8)

## kind 0 Mediterranean villa, 1 streamline moderne, 2 Venetian palazzo, 3 concrete and glass, 1986. Front faces the island road.
static func mansion(k: Geo, kind: int, o: Vector3, face: Vector3, w: float) -> void:
	k.frame(o, face)
	var h := w * 0.5
	var warm := Look.WARM
	var tile := Look.lin("b0573a")
	match kind:
		0:
			var c := Look.lin("f3d9b4")
			var t := Look.lin("fbf6ea")
			k.block(-h, h * 0.45, 0, 7.2, -14, 0, c, "stucco", true)
			hip(k, -h, h * 0.45, -14, 0, 7.2, 3.0, tile)
			k.block(h * 0.45, h, 0, 4.2, -11, 2.5, c, "stucco", true)
			hip(k, h * 0.45, h, -11, 2.5, 4.2, 2.2, tile)
			k.block(h * 0.12, h * 0.45, 0, 12.4, -5.0, 1.4, c, "stucco", true)
			hip(k, h * 0.12, h * 0.45, -5.0, 1.4, 12.4, 2.6, tile, 0.9)
			_arches(k, h * 0.14, h * 0.43, 1.42, 9.2, 2.3, 3, t, warm)
			_arches(k, -h + 0.6, h * 0.05, 0.03, 0.4, 3.0, 5, t, warm)
			for i in 5: k.pane(lerpf(-h + 1.6, -0.6, i / 4.0), 0.02, 0, 1, 1.4, 4.4, 1.8, warm, fmod(i * 0.29, 1.0))
			k.pane(h * 0.285, 1.42, 0, 1, 1.9, 0.2, 2.8, Color(1.0, 0.74, 0.44), 0.031)
			_arches(k, h * 0.5, h * 0.95, 2.52, 0.4, 2.6, 2, t, warm)
		1:
			var c := Look.lin("f7f5ee")
			var a := Look.lin("6cc3c1")
			var p := PackedVector2Array([Vector2(-h, -12)])
			p.append_array(Geo.arc(-h + 4.5, -4.5, 4.5, PI, PI * 0.5, 9))
			p.append(Vector2(h * 0.3, 0))
			p.append(Vector2(h * 0.3, -12))
			k.wall(p, 0, 7.4, c, true)
			k.plate(p, 7.4, c)
			var q := PackedVector2Array([Vector2(h * 0.3, -11), Vector2(h * 0.3, 1.5)])
			q.append_array(Geo.arc(h - 2.5, -1.0, 2.5, PI * 0.5, 0.0, 6))
			q.append(Vector2(h, -11))
			k.wall(q, 0, 4.1, c, true)
			k.plate(q, 4.1, c)
			for y: float in [2.9, 6.3]:
				k.ledge(p, y, y + 0.16, 0.9 if y > 3.0 else 0.7, a)
				k.neon_line(p, y + 0.08, 0.94 if y > 3.0 else 0.74, "neon_aqua", 0.0)
			k.ledge(q, 3.2, 3.35, 0.8, a)
			k.neon_line(q, 3.27, 0.84, "neon_pink", 0.0)
			for i in range(1, p.size() - 3):
				var m := (p[i] + p[i + 1]) * 0.5
				var d := (p[i + 1] - p[i]).normalized()
				for y: float in [0.7, 4.1]: k.pane(m.x, m.y, -d.y, d.x, minf(p[i].distance_to(p[i + 1]) * 0.96, 3.0), y, 2.0, warm, fmod(i * 0.11 + y, 1.0))
			# Glass-brick stair drum with a mast.
			k.column(h * 0.3, 0.6, 0, 9.4, 1.7, 1.7, Color(0.55, 0.85, 0.85), "glow", 16, Vector2(0.55, 0))
			for i in 12: k.ring(h * 0.3, 0.6, 0.8 + i * 0.75, 1.72, "stucco", 16, 0.045)
			k.column(h * 0.3, 0.6, 9.4, 9.7, 2.1, 2.1, a, "stucco", 16)
			for i in 3: k.ring(-h + 6.0 + i * 1.6, 0.03, 0, 0, "stucco", 3)
			for i in 3:
				for j in 8:
					var u := TAU * j / 8
					var v := TAU * (j + 1) / 8
					var x := h * 0.5 + i * 1.7
					k.s("glow").flat(k.at(x, 2.0, 1.54), k.at(x + cos(u) * 0.5, 2.0 + sin(u) * 0.5, 1.54), k.at(x + cos(v) * 0.5, 2.0 + sin(v) * 0.5, 1.54), k.at(x, 2.0, 1.54), k.fn, Vector2(0.7, 0), warm)
		2:
			var c := Look.lin("eda6a6")
			var t := Look.lin("fbf6ea")
			k.block(-h, h, 0, 8.4, -13, 0, c, "stucco", true)
			for y: float in [4.2, 8.0]: k.block(-h - 0.15, h + 0.15, y, y + 0.3, -13.1, 0.2, t)
			for i in int(w / 0.9): k.block(-h + i * 0.9 + 0.15, -h + i * 0.9 + 0.55, 8.4, 9.1, -0.35, 0.05, t)
			_arches(k, -h * 0.42, h * 0.42, 0.05, 0.3, 3.4, 5, t, warm)
			_arches(k, -h * 0.42, h * 0.42, 0.05, 4.7, 2.9, 7, t, warm)
			for sd: float in [-1.0, 1.0]:
				for y: float in [1.0, 5.2]:
					for i in 2: k.pane(sd * h * (0.58 + i * 0.26), 0.02, 0, 1, 1.4, y, 2.2, warm, fmod(i * 0.3 + y * 0.13 + sd * 0.07 + 1.0, 1.0))
				k.block(sd * h * 0.86 - 1.9, sd * h * 0.86 + 1.9, 8.4, 11.6, -4.2, -0.2, c)
				hip(k, sd * h * 0.86 - 1.9, sd * h * 0.86 + 1.9, -4.2, -0.2, 11.6, 1.6, tile, 0.5)
				_arches(k, sd * h * 0.86 - 1.5, sd * h * 0.86 + 1.5, -0.18, 9.0, 1.9, 2, t, warm)
		_:
			var c := Color(0.50, 0.49, 0.47)
			k.block(-h, h * 0.2, 0, 3.6, -12, 0, c, "stucco", true)
			k.block(-h * 0.7, h, 3.6, 7.4, -13, 2.2, Look.lin("f4f1ea"), "stucco", false)
			k.block(h * 0.55, h * 0.62, 0, 3.6, -11, 1.8, c, "stucco", true)
			# A room-sized void through the upper floor: yellow walls, red spiral, one palm would fit.
			k.block(h * 0.1, h * 0.55, 3.75, 7.41, 1.2, 2.24, Look.lin("f2c230"), "stucco")
			var pts := PackedVector3Array()
			for i in 26: pts.append(k.at(h * 0.32 + cos(i * 0.7) * 0.9, 3.8 + i * 0.13, 2.5 + sin(i * 0.7) * 0.25))
			k.tube(pts, "neon_coral", 0.09)
			k.halo(k.at(h * 0.1, 5.5, 2.27), k.at(h * 0.55, 5.5, 2.27), Vector3.UP * 1.8, Color(1.0, 0.6, 0.15), 1.4)
			for i in 6: k.pane(lerpf(-h + 1.8, h * 0.2 - 1.6, i / 5.0), 0.02, 0, 1, (h * 1.2 - 2.0) / 6.0, 0.15, 3.1, warm, 0.031 + i * 0.09)
			for i in 4: k.pane(lerpf(-h * 0.7 + 1.6, -0.4, i / 3.0), 2.22, 0, 1, (h * 0.7) / 4.0 + 0.4, 4.2, 2.6, Color(0.95, 0.75, 0.5), 0.4 + i * 0.13)
			k.block(-h * 0.7 - 0.1, h + 0.1, 7.4, 7.65, -13.1, 2.4, Look.lin("4fb0b8"))
	# Drive, gates, garden lights.
	k.block(-2.4, 2.4, 0.03, 0.06, 0.5, 15.0, Look.lin("c9a68c"))
	for sd: float in [-1.0, 1.0]:
		k.block(sd * 3.0 - 0.45, sd * 3.0 + 0.45, 0, 2.4, 14.6, 15.5, Look.lin("f7eed6"), "stucco", true)
		k.block(minf(sd * 3.4, sd * h * 1.05), maxf(sd * 3.4, sd * h * 1.05), 0, 1.5, 14.85, 15.2, Look.lin("f7eed6"), "stucco", true)
		k.column(sd * 3.0, 15.05, 2.4, 2.85, 0.2, 0.2, Color(1.0, 0.7, 0.38), "glow", 8, Vector2(4, 0))
		k.pool(k.at(sd * 3.0, 0.16, 15.6), k.fu * 3.2, k.fn * 3.2, Look.WARM, 0.5)
		for i in 4: k.pool(k.at(sd * h * (0.25 + i * 0.22), 0.16, 1.4), k.fu * 2.0, k.fn * 1.8, Look.WARM, 0.35)
	# Warm light grazing up the front.
	for i in 5:
		var x := lerpf(-h * 0.9, h * 0.9, i / 4.0)
		k.halo(k.at(x, 0.1, 0.08 if kind != 3 else 0.1), k.at(x, 3.6, 0.08 if kind != 3 else 0.1), k.fu * 1.4, Look.WARM, 0.35)
