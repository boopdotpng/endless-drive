extends RefCounted
## Things on the hills: Coit Tower, Sutro Tower, the Nob Hill group and the church on Washington Square. Front is -Z.
const M := preload("res://src/landmarks/sf/sf_mesh.gd")
const WARM := Color(1.0, 0.74, 0.42)
const FRONT := Vector3(0, 0, -1)

static func turned(m: M, a: float, at := Vector3.ZERO) -> void: m.xf = Transform3D(Basis(Vector3.UP, a), at)

static func coit(m: M) -> void:
	m.tint = Color(0.88, 0.865, 0.80)
	var n: int = [24, 16, 10][m.lod]
	m.flood = Vector2(0.45, 0.35)
	m.prism(M.ngon(n, 12.5), -3.0 - m.drop, 1.6, "stone", "stone")
	m.prism(M.cham(20, 20, 2.5), 1.6, 9.2, "stone", "stone")
	m.prism(M.cham(16, 16, 2.0), 9.2, 11.6, "stone", "stone")
	m.cornice(M.cham(20, 20, 2.5), 8.4, 0.8, 0.35)
	m.flood = Vector2(0.62, 0.34)
	if m.lod == 0:   # Real hollows, so that light rakes the flutes.
		var rings := []
		for e: Array in [[11.6, 5.75], [30.0, 5.55], [51.0, 5.35]]:
			var r := PackedVector3Array()
			for i in 72:
				var k: float = e[1] - (0.42 if i % 3 != 0 else 0.0)
				r.append(Vector3(cos(TAU * i / 72.0) * k, e[0], sin(TAU * i / 72.0) * k))
			rings.append(r)
		m.loft(rings, "stone")
	else:
		m.lathe(PackedVector2Array([Vector2(5.6, 11.6), Vector2(5.25, 51.0)]), n, "stone")
	m.lathe(PackedVector2Array([Vector2(5.7, 50.8), Vector2(5.7, 51.8), Vector2(5.15, 51.8), Vector2(5.15, 58.8), Vector2(5.7, 59.0), Vector2(5.7, 60.0), Vector2(5.1, 60.0), Vector2(5.1, 63.6), Vector2(5.35, 63.6), Vector2(5.35, 64.0), Vector2(4.6, 64.0)]), n, "stone", 0, 0, false)
	m.cap(M.ngon(n, 4.7), 63.0, "roof")
	if m.lod < 2:
		for i in 8:
			turned(m, TAU * (i + 0.5) / 8.0)
			m.arch_window(Vector3(0, 52.2, -5.2), Vector3(-1, 0, 0), 2.1, 5.6, WARM, 0.9, 0.2)
			turned(m, TAU * i / 8.0)
			m.box(Vector3(0, 55.3, -5.25), Vector3(1.4, 7.0, 0.8), "stone")
			m.arch_window(Vector3(0, 60.5, -5.15), Vector3(-1, 0, 0), 1.2, 2.5, WARM, 0.6)
		m.xf = Transform3D.IDENTITY
		for x: float in [-5.0, 0.0, 5.0]:
			m.arch_window(Vector3(x, 2.6, -10.02), Vector3(-1, 0, 0), 1.6, 4.6, WARM, 0.9, 0.2)
		for i in 6:
			m.pt(Vector3(cos(i * 1.047) * 9.2, 9.8, sin(i * 1.047) * 9.2), 0.25, WARM, 6.0)
	m.beacon(Vector3(0, 64.8, 0), 0.4)

## Three legs lean in to a waist and open again to a crown of masts, painted in aviation bands.
static func _leg(i: int, y: float) -> Vector3:
	var r := lerpf(26.4, 10.7, 1.0 - pow(1.0 - y / 172.0, 1.25)) if y < 172.0 else lerpf(10.7, 17.7, pow((y - 172.0) / 60.0, 1.15))
	var a := -PI / 2 + TAU * i / 3.0
	return Vector3(cos(a) * r, y, sin(a) * r)

static func sutro(m: M) -> void:
	var band := func(y: float) -> Color: return Color(0.74, 0.23, 0.155) if int(y / 26.0) % 2 == 0 else Color(0.90, 0.88, 0.85)
	m.tint = Color(0.62, 0.6, 0.56)
	m.flood = Vector2(0.2, 0.1)
	m.prism(M.rect(26, 22, 4, 4), -3.0 - m.drop, 11.0, "concrete", "roof")
	for i in 3:
		m.tint = Color(0.62, 0.6, 0.56)
		m.prism(M.rect(7, 7, _leg(i, 0).x, _leg(i, 0).z), -4.0 - m.drop, 1.2, "concrete", "concrete")
		var r := (_leg(i, 0) as Vector3).normalized()
		var t := r.cross(Vector3.UP)
		for k in 9:
			var y0 := 26.0 * k
			var y1 := minf(y0 + 26.0, 232.0)
			var a := _leg(i, y0)
			var b := _leg(i, y1)
			var w0 := lerpf(4.6, 2.5, minf(y0 / 156.0, 1.0)) * 0.5
			var w1 := lerpf(4.6, 2.5, minf(y1 / 156.0, 1.0)) * 0.5
			m.tint = band.call(y0 + 1.0)
			m.flood = Vector2(0.24, 0.24)
			if m.lod == 2:
				m.bar(a, b, w0 + w1, "steelwork")
				continue
			for q: Vector3 in [r + t, r - t, -r - t, -r + t]:
				m.bar(a + q * w0, b + q * w1, 0.7, "steelwork")
			for f: Array in [[r, t], [-r, t], [t, r], [-t, r]]:
				m.panel(a + (f[0] - f[1]) * w0, a + (f[0] + f[1]) * w0, b + (f[0] + f[1]) * w1, b + (f[0] - f[1]) * w1, f[0], 1, roundf(13.0 / w0), 0, 0.14, 0.24)
	for y: float in [56.0, 104.0, 156.0, 182.0, 208.0, 232.0]:
		var deep := 5.0 if y < 200.0 else 3.4
		m.tint = band.call(y - 1.0)
		m.flood = Vector2(0.25, 0.25)
		var floor_ := PackedVector2Array()
		for i in 3:
			var a := _leg(i, y)
			var b := _leg((i + 1) % 3, y)
			floor_.append(Vector2(a.x, a.z))
			var dn := Vector3.DOWN * deep
			if m.lod == 2:
				m.bar(a + dn / 2, b + dn / 2, 1.1, "steelwork", 2.6)
				continue
			m.bar(a, b, 0.8, "steelwork")
			m.bar(a + dn, b + dn, 0.7, "steelwork")
			m.panel(a + dn, b + dn, b, a, ((a + b) * Vector3(0.5, 0, 0.5)).normalized(), maxf(roundf(a.distance_to(b) / deep), 2.0), 1, 0, 0.12, 0.25)
		if m.lod < 2 and y > 100.0:
			m.tint = Color(0.42, 0.40, 0.38)
			m.cap(floor_, y + 0.1, "steelwork")
			m.cap(floor_, y - 0.1, "steelwork", false)
	for e: Array in [[4.0, 50.0], [57.0, 98.0], [105.0, 150.0]]:
		for i in 3:
			for q: Array in [[i, (i + 1) % 3], [(i + 1) % 3, i]]:
				m.wire(_leg(q[0], e[0]), _leg(q[1], e[1]), 0.08 if m.lod < 2 else 0.13, Color(0.55, 0.45, 0.42), 0.15)
	for i in 3:
		var a := _leg(i, 232.0)
		for k in 5:
			m.tint = band.call(26.0 * (k + 1) + 1.0)
			m.flood = Vector2(0.25, 0.25)
			var r0: float = [1.5, 1.2, 0.9, 0.62, 0.42][k]
			m.lathe(PackedVector2Array([Vector2(r0, 232.0 + 13.16 * k), Vector2(r0 * 0.85, 232.0 + 13.16 * (k + 1))]), 8 if m.lod == 0 else 4, "steelwork", a.x, a.z)
		m.beacon(Vector3(a.x, 298.4, a.z), 1.2)
		m.beacon(_leg(i, 182.0) * Vector3(1.2, 1, 1.2), 1.0)
		m.beacon_steady(_leg(i, 104.0) * Vector3(1.15, 1, 1.15), 0.5)
		m.beacon_steady(_leg(i, 232.0) * Vector3(1.15, 1, 1.15), 0.5)

## Rose window: petals of coloured glass round a warm eye.
static func rose(m: M, c: Vector3, r: float) -> void:
	var cols := [Color(0.35, 0.50, 1.0), Color(1.0, 0.45, 0.30), Color(0.55, 0.40, 1.0), Color(1.0, 0.78, 0.36)]
	var at := func(a: float, k: float) -> Vector3: return c + Vector3(cos(a), sin(a), 0) * r * k - Vector3(0, 0, 0.1)
	for i in 12:
		var a := TAU * i / 12.0
		var b := TAU * (i + 0.82) / 12.0
		m.gq(at.call(a, 0.36), at.call(b, 0.36), at.call(b, 0.94), at.call(a, 0.94), FRONT, cols[i % 4], 0.9, 5.0)
		if m.lod == 0:
			var e := TAU * (i + 1) / 12.0
			m.bq(at.call(a, 0.98), at.call(e, 0.98), at.call(e, 1.16), at.call(a, 1.16), FRONT, "stone")
	for i in 3:
		var a := TAU * i / 3.0
		m.gq(at.call(a, 0.0), at.call(a, 0.27), at.call(a + 1.047, 0.27), at.call(a + 2.094, 0.27), FRONT, cols[3], 0.9, 5.0)

static func pinnacle(m: M, x: float, z: float, y: float, w: float, h: float) -> void:
	m.prism(M.rect(w, w, x, z), y, y + h * 0.4, "stone", "")
	m.frustum(M.rect(w * 1.15, w * 1.15, x, z), y + h * 0.4, M.rect(0.05, 0.05, x, z), y + h, "stone")

static func grace(m: M) -> void:
	var stone := Color(0.735, 0.715, 0.665)
	var lead := Color(0.36, 0.40, 0.40)
	var y0 := -3.0 - m.drop
	m.tint = stone
	m.flood = Vector2(0.45, 0.25)
	m.prism(M.rect(26, 88, 0, 4), y0, 13.0, "stone", "roof")
	m.prism(M.rect(14, 88, 0, 4), 13.0, 25.0, "stone", "")
	m.prism(M.rect(42, 14, 0, 20), y0, 25.0, "stone", "")
	m.prism(M.ngon(10, 7.0, 0, 48), y0, 23.0, "stone", "")
	m.gable(0, 4, 14, 88, 25.0, 8.5, true, lead, "slate", "stone")
	m.gable(0, 20, 42, 14, 25.0, 8.5, false, lead, "slate", "stone")
	m.tint = lead
	m.frustum(M.ngon(10, 7.2, 0, 48), 23.0, M.ngon(10, 0.1, 0, 46), 32.0, "slate")
	m.tint = stone
	if m.lod < 2:
		for i in 9:
			var z := -30.0 + i * 9.2
			for sg: float in [-1.0, 1.0]:
				if absf(z - 20.0) < 9.0:
					continue
				m.box(Vector3(sg * 13.6, 7.5, z), Vector3(2.2, 17.0, 1.3), "stone")
				pinnacle(m, sg * 13.9, z, 15.5, 1.1, 5.0)
				m.bar(Vector3(sg * 13.4, 15.5, z), Vector3(sg * 7.2, 21.5, z), 0.7, "stone", 1.1)
				m.arch_window(Vector3(sg * 13.05, 3.0, z + 4.6), Vector3(0, 0, -sg), 2.6, 8.0, Color(0.62, 0.52, 1.0) if i % 2 == 0 else Color(1.0, 0.62, 0.36), 0.6)
				m.arch_window(Vector3(sg * 7.05, 17.6, z + 4.6), Vector3(0, 0, -sg), 3.0, 6.6, Color(1.0, 0.68, 0.40), 0.7)
	rose(m, Vector3(0, 21.0, -40.1), 3.9)
	m.flood = Vector2(0.75, 0.4)
	for sg: float in [-1.0, 1.0]:
		var x := sg * 12.4
		m.prism(M.rect(11.2, 11.2, x, -36.4), y0, 36.0, "stone", "stone")
		m.prism(M.rect(9.4, 9.4, x, -36.4), 36.0, 50.4, "stone", "roof")
		m.cornice(M.rect(11.2, 11.2, x, -36.4), 35.0, 1.0, 0.5)
		if m.lod == 2:
			continue
		for f in 4:
			turned(m, PI * 0.5 * f, Vector3(x, 0, -36.4))
			for q: float in [-1.0, 1.0]:
				m.arch_window(Vector3(q * 1.9, 37.2, -4.72), Vector3(-1, 0, 0), 2.2, 11.0, WARM, 0.42, 0.2)
			m.arch_window(Vector3(0, 20.0, -5.62), Vector3(-1, 0, 0), 2.6, 10.0, WARM, 0.3, 0.25)
			m.prism(M.rect(2.4, 2.4, 5.0, 5.0), y0, 38.0, "stone", "stone")
			pinnacle(m, 4.3, 4.3, 48.5, 1.5, 5.6)
		m.xf = Transform3D.IDENTITY
		m.arch_window(Vector3(x, 0.6, -42.1), Vector3(-1, 0, 0), 3.2, 7.0, WARM, 0.35, 0.6)
	m.arch_window(Vector3(0, 0.6, -40.1), Vector3(-1, 0, 0), 4.6, 9.4, Color(1.0, 0.70, 0.30), 1.3, 0.9)
	m.tint = Color(0.40, 0.55, 0.49)
	m.flood = Vector2(0.45, 0.2)
	m.prism(M.ngon(8, 1.7, 0, 20), 31.0, 43.0, "stone", "")
	m.frustum(M.ngon(8, 2.1, 0, 20), 43.0, M.ngon(8, 0.08, 0, 20), 73.0, "slate")
	m.bar(Vector3(0, 73, 20), Vector3(0, 75.3, 20), 0.2, "metal")

static func peter_paul(m: M) -> void:
	var white := Color(0.905, 0.885, 0.84)
	var y0 := -3.0 - m.drop
	m.tint = white
	m.flood = Vector2(0.55, 0.3)
	m.prism(M.rect(24, 44, 0, 3), y0, 12.0, "stone", "roof")
	m.prism(M.rect(13, 44, 0, 3), 12.0, 20.0, "stone", "")
	m.gable(0, 3, 13, 44, 20.0, 5.0, true, Color(0.62, 0.36, 0.28), "tiles", "stone")
	m.flood = Vector2(0.95, 0.55)
	m.prism(M.rect(13, 4, 0, -20.6), y0, 22.0, "stone", "")
	m.gable(0, -20.6, 13, 4, 22.0, 6.4, true, white, "stone", "stone")
	rose(m, Vector3(0, 17.4, -22.6), 2.9)
	for x: float in [-4.1, 0.0, 4.1]:
		m.arch_window(Vector3(x, 0.4, -22.62), Vector3(-1, 0, 0), 2.9, 7.4 if x == 0.0 else 6.2, WARM, 1.1, 0.4)
	if m.lod < 2:
		for i in 7:
			for sg: float in [-1.0, 1.0]:
				m.arch_window(Vector3(sg * 12.05, 3.2, -11.0 + i * 5.3), Vector3(0, 0, -sg), 1.8, 6.0, WARM, 0.5)
				m.arch_window(Vector3(sg * 6.55, 15.6, -11.0 + i * 5.3), Vector3(0, 0, -sg), 1.6, 3.4, WARM, 0.5)
	for sg: float in [-1.0, 1.0]:
		var x := sg * 9.9
		m.flood = Vector2(1.0, 0.7)
		m.prism(M.rect(7.0, 7.0, x, -19.4), y0, 27.0, "stone", "stone")
		m.cornice(M.rect(7.0, 7.0, x, -19.4), 26.0, 1.0, 0.6)
		m.prism(M.rect(6.0, 6.0, x, -19.4), 27.0, 38.0, "stone", "stone")
		m.cornice(M.rect(6.0, 6.0, x, -19.4), 37.2, 0.8, 0.5)
		if m.lod < 2:
			for f in 4:
				turned(m, PI * 0.5 * f, Vector3(x, 0, -19.4))
				for q: float in [-1.35, 1.35]:
					m.arch_window(Vector3(q, 28.2, -3.02), Vector3(-1, 0, 0), 1.7, 7.6, WARM, 0.75, 0.2)
				m.arch_window(Vector3(0, 14.0, -3.52), Vector3(-1, 0, 0), 1.6, 8.0, WARM, 0.3, 0.2)
				pinnacle(m, 2.6, 2.6, 38.0, 1.0, 5.0)
			m.xf = Transform3D.IDENTITY
		m.flood = Vector2(0.8, 0.45)
		m.frustum(M.ngon(8, 2.6, x, -19.4, 0.5), 38.0, M.ngon(8, 0.1, x, -19.4, 0.5), 56.4, "stone")
		m.bar(Vector3(x, 56.2, -19.4), Vector3(x, 58.2, -19.4), 0.18, "gold")

static func fairmont(m: M) -> void:
	var y0 := -3.0 - m.drop
	m.tint = Color(0.84, 0.815, 0.755)
	m.flood = Vector2(0.70, 0.35)
	m.prism(M.rect(80, 40, 0, -34), y0, 26.4, "hotel", "roof")
	m.cornice(M.rect(80, 40, 0, -34), 5.4, 0.8, 0.5)
	m.cornice(M.rect(80, 40, 0, -34), 25.4, 1.3, 1.3)
	for x: float in [-31.0, 0.0, 31.0]:
		m.prism(M.rect(19, 44, x, -35), y0, 29.0, "hotel", "roof")
		m.cornice(M.rect(19, 44, x, -35), 27.8, 1.2, 1.2)
	m.prism(M.rect(58, 40, -4, 6), y0, 12.0, "hotel", "roof")
	if m.lod < 2:
		for i in 6:
			m.column(Vector2((i - 2.5) * 3.6, -58.4), 6.4, 21.6, 0.75, 10)
			m.column(Vector2((i - 2.5) * 3.6, -63.0), -0.5, 5.4, 0.4, 8)
		m.box(Vector3(0, 5.9, -61.0), Vector3(24, 1.0, 8.0), "stone", true)
		m.box(Vector3(0, 22.2, -58.2), Vector3(21, 1.4, 2.4), "stone", true)
		m.gq(Vector3(-10, 5.3, -64.6), Vector3(10, 5.3, -64.6), Vector3(10, 5.3, -57.4), Vector3(-10, 5.3, -57.4), Vector3.DOWN, WARM, 2.2)
	m.pool(Vector3(0, 0.1, -66.0), Vector3(16, 0, 0), Vector3(0, 0, 9), WARM, 0.8)
	m.tint = Color(0.82, 0.79, 0.73)
	m.flood = Vector2(0.18, 0.10)
	m.prism(M.rect(20, 40, 21, 53), y0, 92.0, "hotel_tall", "roof")
	m.prism(M.rect(17, 36, 21, 53), 92.0, 95.5, "lobby", "roof")
	m.prism(M.rect(10, 16, 21, 53), 95.5, 99.0, "louver", "roof")
	m.beacon(Vector3(21, 100.5, 53), 0.6)

static func mark(m: M) -> void:
	var tile := Color(0.60, 0.34, 0.25)
	var y0 := -3.0 - m.drop
	m.tint = Color(0.82, 0.755, 0.64)
	m.flood = Vector2(0.45, 0.22)
	m.prism(M.rect(40, 33, 12, 7.3), y0, 23.0, "hotel", "roof")
	for w: Array in [[20.0, 40.0, -17.6, 6.0], [31.0, 19.0, 10.0, -18.2]]:
		var p := M.rect(w[0], w[1], w[2], w[3])
		m.prism(p, y0, 62.0, "hotel", "roof")
		m.cornice(p, 60.8, 1.4, 0.9)
		m.hip(w[2], w[3], w[0], w[1], 62.2, 4.5, tile)
	turned(m, deg_to_rad(-44), Vector3(-6.8, 0, -7.0))   # The tower turns to the street corner.
	m.flood = Vector2(0.35, 0.55)
	m.prism(M.cham(27, 21, 3.5), y0, 74.0, "hotel", "stone")
	m.cornice(M.cham(27, 21, 3.5), 72.6, 1.6, 1.1)
	m.prism(M.cham(24, 18, 3.5), 74.0, 79.0, "lobby", "stone")
	m.prism(M.cham(20, 15, 3), 79.0, 83.5, "hotel", "stone")
	m.cornice(M.cham(20, 15, 3), 82.6, 1.2, 0.8)
	m.hip(0, 0, 14, 10, 83.5, 4.6, tile)
	if m.lod < 2:
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				pinnacle(m, sx * 8.6, sz * 6.2, 83.5, 1.6, 5.0)
	m.bar(Vector3(0, 87.5, 0), Vector3(0, 93, 0), 0.25, "metal")
	m.pt(Vector3(0, 93, 0), 0.5, WARM, 8.0)
	m.xf = Transform3D.IDENTITY
