extends RefCounted
## Statue of Liberty (relit in July 1986) and the New Jersey side of the river.
const M := preload("res://src/landmarks/nyc/lm_mesh.gd")
const WHITE := Color(1.0, 0.96, 0.88)
const WARM := Color(1.0, 0.60, 0.27)
const SODIUM := Color(1.0, 0.58, 0.22)

static func liberty(m: M) -> void:
	# Model y counts from the water. Fort Wood: an eleven-pointed star.
	m.tint = Color(0.36, 0.42, 0.28)
	m.prism(M.ngon(18 if m.lod == 0 else 10, 105, 15, 35), -2, 2.6, "roof", "stone")      # lawn of the island tip
	m.tint = Color(0.58, 0.54, 0.47)
	m.flood = Vector2(0.55, 0.30)
	var fort := PackedVector2Array([Vector2(-46, 15), Vector2(-38, 1), Vector2(-46, -9), Vector2(-31, -15), Vector2(-37, -30), Vector2(-22, -30), Vector2(-14, -48), Vector2(-1, -38), Vector2(23, -45), Vector2(31, -20), Vector2(46, -16), Vector2(37, 2), Vector2(46, 13), Vector2(31, 17), Vector2(35, 33), Vector2(21, 32), Vector2(14, 46), Vector2(-1, 38), Vector2(-12, 47), Vector2(-16, 36), Vector2(-32, 38), Vector2(-31, 23)])
	m.prism(fort, 0, 11.5, "granite", "stone")
	m.cornice(fort, 10.8, 1.2, 0.4, "granite")
	m.prism(M.rect(39.5, 39.5), 11.5, 17.5, "granite", "stone")
	# Pedestal, tapering, with loggias.
	m.tint = Color(0.70, 0.64, 0.55)
	m.flood = Vector2(0.72, 0.6)
	m.frustum(M.rect(22, 22), 17.5, M.rect(19.4, 19.4), 24, "granite", "granite")
	m.frustum(M.rect(17.6, 17.6), 24, M.rect(14.6, 14.6), 41, "granite")
	m.prism(M.rect(16.4, 16.4), 41, 43.2, "granite", "granite")
	m.cornice(M.rect(14.6, 14.6), 40, 1.4, 1.3, "granite")
	m.prism(M.rect(13.2, 13.2), 43.2, 46.9, "granite", "granite")
	if m.lod < 2:
		for a in 4:
			m.xf = Transform3D(Basis(Vector3.UP, TAU * a / 4), Vector3.ZERO)
			m.gq(Vector3(-4.2, 29.5, 8.35), Vector3(4.2, 29.5, 8.35), Vector3(4.2, 37.5, 7.7), Vector3(-4.2, 37.5, 7.7), Vector3(0, 0, 1), WARM, 0.6)
			for i in 5:
				m.bar(Vector3(-4.4 + i * 2.2, 29.2, 8.7), Vector3(-4.4 + i * 2.2, 38, 8.1), 0.8, "stone")
			m.box(Vector3(0, 38.6, 8.2), Vector3(11, 1.2, 1.2), "stone", true)
		m.xf = Transform3D.IDENTITY
	# The figure faces -Z. Copper, 46 m from feet to flame.
	m.tint = Color(0.46, 0.66, 0.58)
	m.flood = Vector2(0.80, 0.72)
	var n := 28 if m.lod == 0 else (14 if m.lod == 1 else 8)
	# Robe: rings with folds that soften upwards. [y, half width, half depth, x shift, z shift, fold depth]
	var body := [[46.9, 5.6, 5.0, 0.0, 0.3, 0.14], [49.5, 5.2, 4.7, 0.0, 0.3, 0.17], [54.0, 4.9, 4.3, 0.1, 0.2, 0.18], [59.0, 4.7, 4.0, 0.1, 0.1, 0.18], [64.0, 4.6, 3.8, 0.1, 0.0, 0.15], [68.0, 4.3, 3.5, 0.0, 0.0, 0.10], [71.5, 4.2, 3.3, 0.0, 0.0, 0.08], [74.5, 4.5, 3.2, 0.0, 0.0, 0.06], [76.8, 4.0, 2.8, 0.0, 0.1, 0.04], [78.2, 2.4, 2.0, 0.0, 0.1, 0.02], [79.0, 1.4, 1.4, 0.0, 0.0, 0.0]]
	var rings := []
	for r: Array in body:
		var q := PackedVector3Array()
		for i in n:
			var a := TAU * i / n
			var f := 1.0 + float(r[5]) * sin(a * 9.0 + float(r[0]) * 0.10) + float(r[5]) * 0.5 * sin(a * 4.0 - float(r[0]) * 0.16)
			q.append(Vector3(float(r[3]) + cos(a) * float(r[1]) * f, r[0], float(r[4]) + sin(a) * float(r[2]) * f))
		rings.append(q)
	m.loft(rings, "stone", m.lod == 0)
	# Mantle falling from the left shoulder across the front.
	if m.lod < 2:
		for i in 6:
			var u := i / 5.0
			m.bar(Vector3(3.6 - u * 1.2, 76.5 - u * 0.6, -1.6 - u), Vector3(-4.4 + u * 1.4, 60.0 + u * 3.0, -2.6 - u * 0.9), 0.8, "stone")
	# Head, hair, crown with seven rays.
	m.lathe(PackedVector2Array([Vector2(1.15, 78.6), Vector2(1.25, 80.0), Vector2(1.65, 81.0), Vector2(1.8, 82.6), Vector2(1.7, 84.2), Vector2(1.0, 85.4), Vector2(0.05, 85.8)]), 12 if m.lod == 0 else 7, "stone", 0, -0.1)
	if m.lod < 2:
		m.box(Vector3(0, 82.0, -1.85), Vector3(0.45, 1.3, 0.5), "stone", true)      # nose and brow
		m.box(Vector3(0, 83.1, -1.7), Vector3(2.0, 0.35, 0.5), "stone", true)
	m.lathe(PackedVector2Array([Vector2(1.95, 83.7), Vector2(2.35, 84.2), Vector2(2.45, 85.1), Vector2(1.9, 85.3)]), 14 if m.lod == 0 else 8, "stone", 0, -0.1)
	for i in 7:
		var a := PI * (i + 0.5) / 7
		var o := Vector3(cos(a) * 2.2, 84.8, -sin(a) * 1.7 - 0.3)
		var dir := Vector3(cos(a), 0.62, -sin(a) * 0.75).normalized()
		m.bar(o, o + dir * 3.0, 0.34, "stone")
		if m.lod < 2:
			m.pt(Vector3(cos(a) * 2.42, 84.6, -sin(a) * 2.42 - 0.1), 0.14, WARM, 9.0)
	# Right arm raised: the viewer sees it on the left. -Z is forward, so her right is +X... seen from the front, left.
	var arm := [[Vector3(3.5, 75.5, 0.0), 1.55], [Vector3(4.6, 78.5, -0.1), 1.45], [Vector3(5.2, 82.5, -0.3), 1.05], [Vector3(5.4, 86.4, -0.4), 0.7], [Vector3(5.4, 88.0, -0.4), 0.75]]
	var ar := []
	for r: Array in arm:
		var q := PackedVector3Array()
		for i in 8:
			q.append((r[0] as Vector3) + Vector3(cos(TAU * i / 8), 0, sin(TAU * i / 8)) * float(r[1]))
		ar.append(q)
	m.loft(ar, "stone", true)
	m.lathe(PackedVector2Array([Vector2(0.45, 87.0), Vector2(0.7, 88.6), Vector2(1.8, 89.6), Vector2(1.9, 90.5), Vector2(0.9, 90.5), Vector2(0.9, 91.2)]), 10 if m.lod == 0 else 6, "stone", 5.4, -0.4)
	# Gilded flame, new that year.
	m.tint = Color(1.0, 0.74, 0.28)
	m.flood = Vector2(2.4, 2.4)
	m.lathe(PackedVector2Array([Vector2(0.8, 91.0), Vector2(1.15, 91.8), Vector2(0.95, 92.8), Vector2(0.45, 93.8), Vector2(0.05, 94.6)]), 8, "gold", 5.4, -0.4)
	m.pt(Vector3(5.4, 92.4, -0.4), 1.5, Color(1.0, 0.75, 0.35), 16.0)
	# Left arm and the tablet.
	m.tint = Color(0.46, 0.66, 0.58)
	m.flood = Vector2(1.1, 1.1)
	m.bar(Vector3(-3.9, 75.5, 0.0), Vector3(-5.2, 70.6, -0.8), 2.1, "stone")
	m.bar(Vector3(-5.2, 70.6, -0.8), Vector3(-4.2, 69.8, -3.4), 1.8, "stone")
	m.obox(Vector3(-4.6, 73.0, -2.9), Vector3(2.0, 0.25, 0.75), Vector3(0.45, 3.5, 0.1), Vector3(-0.12, 0, 0.32), "stone")
	for i in 11:
		var a := TAU * i / 11
		m.pt(Vector3(cos(a) * 42, 12.6, sin(a) * 40), 0.3, WHITE, 9.0)

## Shore from south to north: map x, z, height scale, building density, ground 10 / 250 / 700 m inland, own ground needed.
## North of z = 2000 the city's own terrain carries the west bank, so only buildings and lamps are added there.
const TOWNS := [
	[-6700.0, 10880.0, 0.7, 0.8, 3.0, 3.0, 4.0, 1.0], [-5950.0, 8660.0, 0.5, 0.4, 3.0, 3.0, 4.0, 1.0], [-5700.0, 6990.0, 0.3, 0.3, 3.0, 3.0, 4.0, 1.0], [-4600.0, 5660.0, 0.5, 0.5, 3.0, 3.0, 4.0, 1.0],
	[-4050.0, 4940.0, 1.0, 1.0, 3.0, 3.0, 4.0, 1.0], [-4130.0, 4440.0, 1.1, 1.2, 3.0, 3.0, 4.0, 1.0], [-4100.0, 3190.0, 0.7, 0.9, 3.0, 3.0, 4.0, 1.0], [-3700.0, 2560.0, 0.8, 1.0, 3.0, 3.0, 6.0, 0.0],
	[-3373.0, 2000.0, 0.9, 1.1, 4.0, 7.0, 7.0, 0.0], [-3193.0, 888.0, 0.7, 0.8, 4.0, 6.0, 8.0, 0.0], [-3068.0, -222.0, 0.7, 0.8, 15.0, 20.0, 28.0, 0.0], [-2477.0, -1332.0, 0.7, 0.9, 24.0, 32.0, 38.0, 0.0],
	[-1817.0, -2443.0, 0.8, 0.9, 16.0, 22.0, 35.0, 0.0], [-995.0, -3553.0, 0.9, 0.9, 21.0, 29.0, 44.0, 0.0], [-582.0, -4664.0, 0.8, 0.8, 22.0, 30.0, 44.0, 0.0], [162.0, -5774.0, 0.7, 0.7, 18.0, 22.0, 35.0, 0.0],
	[824.0, -6885.0, 0.7, 0.7, 27.0, 35.0, 49.0, 0.0], [1347.0, -7995.0, 0.8, 0.7, 25.0, 31.0, 50.0, 0.0], [1558.0, -9106.0, 0.8, 0.7, 31.0, 38.0, 55.0, 0.0], [2075.0, -10216.0, 1.2, 0.8, 53.0, 59.0, 68.0, 0.0],
	[2633.0, -11327.0, 0.4, 0.2, 39.0, 46.0, 60.0, 0.0], [2994.0, -12437.0, 0.2, 0.1, 52.0, 61.0, 71.0, 0.0]]

static func _ground(i: int, u: float, inland: float) -> float:
	var h := [0.0, 0.0, 0.0]
	for k in 3:
		h[k] = lerpf(TOWNS[i][4 + k], TOWNS[i + 1][4 + k], u)
	return lerpf(h[0], h[1], clampf(inland / 250.0, 0.0, 1.0)) if inland < 250.0 else lerpf(h[1], h[2], clampf((inland - 250.0) / 450.0, 0.0, 1.0))

static func _h(a: float, b: float) -> float: return fposmod(sin(a * 12.9898 + b * 78.233) * 43758.5453, 1.0)

static func _map(lat: float, lon: float) -> Vector2:
	var a := deg_to_rad(40.7580)
	return Vector2((lon + 73.9855) * (111412.84 * cos(a) - 93.5 * cos(3 * a)), -(lat - 40.7580) * (111132.95 - 559.85 * cos(2 * a)))

## A 25 km backdrop in map space: low industrial towns, a few towers and thousands of small lamps.
static func jersey(m: M) -> void:
	var pts: Array[Vector2] = []
	for t: Array in TOWNS:
		pts.append(Vector2(t[0], t[1]))
	var full := m.lod < 2
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var l := a.distance_to(b)
		var d := (b - a) / l
		var w := Vector2(d.y, -d.x)            # inland
		if w.x > 0.0:
			w = -w
		var t0: Array = TOWNS[i]
		var t1: Array = TOWNS[i + 1]
		m.seed = _h(i, 3.0)
		var foot := 250.0
		if t0[7] > 0.5:                        # low ground the city does not cover
			m.flood = Vector2(0.04, 0.0)
			m.tint = Color(0.16, 0.16, 0.13)
			m.bq(Vector3(a.x, -1, a.y), Vector3(b.x, -1, b.y), Vector3(b.x, 2.5, b.y), Vector3(a.x, 2.5, a.y), Vector3(-w.x, 0, -w.y), "granite")
			m.tint = Color(0.13, 0.15, 0.10)
			m.bq(Vector3(a.x, 2.5, a.y), Vector3(b.x, 2.5, b.y), Vector3(b.x + w.x * 1800, 4, b.y + w.y * 1800), Vector3(a.x + w.x * 1800, 4, a.y + w.y * 1800), Vector3.UP, "roof")
		# Buildings: warehouses and piers at the water, flats and offices behind or on the crest.
		var n := int(l / (52.0 if full else 95.0) * float(t0[3]) * 1.3)
		for j in n:
			var r := _h(i * 31.0 + j, 7.0)
			var q := _h(i * 17.0 + j, 11.0)
			var back := 40.0 + 170.0 * r if j % 3 != 0 else foot + 60.0 + 500.0 * r
			var gy := _ground(i, clampf((j + q) / n, 0.0, 1.0), back)
			var c := a.lerp(b, (j + q) / n) + w * back
			var hh: float = (8.0 + 26.0 * r * r + (34.0 if q > 0.93 else 0.0)) * lerpf(float(t0[2]), 1.0, 0.3)
			var sz := Vector2(18 + 40 * q, 14 + 26 * r)
			m.seed = q
			m.tint = Color(0.42 + 0.2 * r, 0.32 + 0.2 * r, 0.26 + 0.2 * q)
			m.xf = Transform3D(Basis(Vector3.UP, -d.angle()), Vector3(c.x, gy, c.y))
			m.prism(M.rect(sz.x, sz.y), -6, hh, "brick_apt" if q < 0.7 else "ribbon")
			if hh > 45.0:
				m.beacon(Vector3(0, hh + 2, 0), 0.7)
		m.xf = Transform3D.IDENTITY
		# Waterfront road and pier lamps, windows of row houses on the hill.
		var ln := int(l / (22.0 if full else 50.0))
		for j in ln:
			var c := a.lerp(b, (j + 0.5) / ln)
			var o := w * (18.0 + 30.0 * _h(j, i))
			var uu := (j + 0.5) / ln
			m.pt(Vector3(c.x + o.x, _ground(i, uu, o.length()) + 8.0, c.y + o.y), 0.55, SODIUM if _h(j, i + 5) < 0.7 else Color(0.70, 1.0, 0.88), 11.0)
			if _h(j, i + 9.0) < 0.7:
				var o2 := w * (foot + 70 + 900.0 * _h(j, i + 2.0))
				m.pt(Vector3(c.x + o2.x, _ground(i, uu, o2.length()) + 6.0 + 9.0 * _h(j, i + 3.0), c.y + o2.y), 0.5, SODIUM if j % 3 > 0 else WARM, 8.0)
	# Named shapes on the skyline: [map x, z, w, d, h, ground, style].
	for t: Array in [
		[-4330, 4820, 34, 30, 74, 3, "office30"], [-4430, 4570, 40, 28, 60, 3, "office30"], [-6490, 2890, 44, 30, 78, 14, "office30"], [-6620, 2700, 30, 30, 62, 14, "ribbon"],
		[-1420, -3310, 34, 34, 126, 27, "ribbon"], [-1370, -3400, 34, 34, 126, 27, "ribbon"], [-1310, -3490, 34, 34, 126, 27, "ribbon"],
		[-2700, -1830, 60, 20, 66, 26, "brick_apt"], [-760, -5050, 70, 20, 80, 27, "brick_apt"], [540, -7330, 60, 22, 76, 33, "brick_apt"],
		[1620, -10100, 70, 22, 88, 62, "ribbon"], [1500, -10270, 60, 22, 92, 64, "ribbon"], [1420, -9930, 50, 24, 78, 60, "brick_apt"], [1900, -10900, 66, 22, 84, 58, "ribbon"]]:
		var c := Vector2(t[0], t[1])
		m.seed = _h(t[0], 2.0)
		m.tint = Color(0.58, 0.52, 0.45)
		m.xf = Transform3D(Basis(Vector3.UP, -deg_to_rad(25)), Vector3(c.x, t[5], c.y))
		m.prism(M.cham(t[2], t[3], 5.0), -10, t[4], t[6])
		m.beacon(Vector3(0, float(t[4]) + 2.0, 0), 0.9)
	m.xf = Transform3D.IDENTITY
	# Rail and ferry terminal at Hoboken: long copper shed front with a lit name facing the river.
	var hb := Vector2(-3560, 2590)
	var east := Transform3D(Basis(Vector3.UP, deg_to_rad(90 - 12)), Vector3(hb.x, 2, hb.y))
	m.xf = east
	m.tint = Color(0.34, 0.50, 0.43)
	m.flood = Vector2(0.45, 0.35)
	m.prism(M.rect(180, 30), -3, 16, "arcade", "copper")
	m.loft([M.ring(M.rect(60, 30), 16), M.ring(M.rect(48, 14), 25)], "copper")
	m.text_c("HOBOKEN", Vector3(0, 17.5, 16.5), Vector3.RIGHT, 9.0, 1.3, Vector3(0, 0, 1), Color(1.0, 0.18, 0.08), 4.0)
	# Old immigrant rail terminal at the park, with its cupola.
	var cr := Vector2(-4560, 5560)
	m.xf = Transform3D(Basis(Vector3.UP, deg_to_rad(50)), Vector3(cr.x, 2, cr.y))
	m.tint = Color(0.46, 0.29, 0.22)
	m.flood = Vector2(0.4, 0.25)
	m.prism(M.rect(86, 40), -3, 15, "office30")
	m.loft([M.ring(M.rect(60, 34), 15), M.ring(M.rect(30, 8), 28)], "copper")
	m.lathe(PackedVector2Array([Vector2(3.5, 26), Vector2(3.5, 34), Vector2(0.2, 41)]), 6, "copper", 0, 0, false)
	# Great octagonal factory clock at Paulus Hook, face to the river.
	var ck := Vector2(-4120, 5080)
	m.xf = Transform3D(Basis(Vector3.UP, deg_to_rad(65)), Vector3(ck.x, 2, ck.y))
	m.tint = Color(0.40, 0.28, 0.23)
	m.flood = Vector2.ZERO
	m.prism(M.rect(70, 30), -3, 30, "office30")
	var cc := Vector3(0, 40, 15.6)
	for k in 8:
		var u := TAU * (k + 0.5) / 8
		var v := TAU * (k + 1.5) / 8
		var p0 := cc + Vector3(cos(u), sin(u), 0) * 7.6
		var p1 := cc + Vector3(cos(v), sin(v), 0) * 7.6
		m.bq(cc, p0, p1, cc, Vector3(0, 0, 1), "stone")
		m.gline(p0 + Vector3(0, 0, 0.3), p1 + Vector3(0, 0, 0.3), 0.7, Vector3(0, 0, 1), Color(1.0, 0.16, 0.08), 5.0)
	m.gline(cc + Vector3(0, 0, 0.3), cc + Vector3(-3.4, 2.6, 0.3), 0.8, Vector3(0, 0, 1), WHITE, 4.0)
	m.gline(cc + Vector3(0, 0, 0.3), cc + Vector3(4.4, 4.0, 0.3), 0.6, Vector3(0, 0, 1), WHITE, 4.0)
	# Tank farm flares far to the south-west.
	m.xf = Transform3D.IDENTITY
	for k in 14:
		var c := _map(40.652 + 0.002 * _h(k, 1), -74.095 + 0.002 * k)
		m.pt(Vector3(c.x, 14 + 34 * _h(k, 2), c.y), 0.9, SODIUM if k % 4 else M.RED, 12.0, 0.0 if k % 5 else 1.0)
