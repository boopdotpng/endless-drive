extends RefCounted
## Central Park West apartment houses, museums, the arch at Washington Square and the uptown theatre.
const M := preload("res://src/landmarks/nyc/lm_mesh.gd")
const Mid := preload("res://src/landmarks/nyc/midtown.gd")
const WHITE := Color(1.0, 0.93, 0.80)
const WARM := Color(1.0, 0.60, 0.27)

static func R(w: float, d: float, x := 0.0, z := 0.0) -> PackedVector2Array: return M.rect(w, d, x, z)

static func _apartment(m: M, p: PackedVector2Array, h: float, stone: Color, brick: Color) -> void:
	m.tint = stone
	m.prism(p, -2, 11.5, "hotel", "")
	m.cornice(p, 11, 0.8, 0.5)
	m.tint = brick
	m.prism(p, 11.5, h - 9, "brick_apt", "")
	m.cornice(p, h - 9.4, 0.6, 0.4)
	m.prism(p, h - 9, h, "brick_apt")
	m.cornice(p, h - 0.8, 1.6, 0.6)
	m.base(p, 4.8, 5.4)
	m.dentils(p, h - 0.8, 1.5, 0.45, 0.8)
	m.roof_stuff(Vector2(-12, -23), h, 0.9)
	m.roof_stuff(Vector2(-14, 22), h, 0.9)
	# Entrance canopy on the park side.
	if m.lod == 0:
		var x := 0.0
		for q in p:
			x = maxf(x, q.x)
		m.tint = Color(0.10, 0.22, 0.16)
		m.box(Vector3(x + 2.2, 3.3, 0), Vector3(4.4, 0.35, 2.6), "stone", true)
		m.gq(Vector3(x + 0.1, 0.2, -1.4), Vector3(x + 0.1, 0.2, 1.4), Vector3(x + 0.1, 3.0, 1.4), Vector3(x + 0.1, 3.0, -1.4), Vector3.RIGHT, WARM, 1.6)
		m.pt(Vector3(x + 3.6, 3.0, 0), 0.15, WARM, 9.0)

static func san_remo(m: M) -> void:
	var p := PackedVector2Array([Vector2(20, -31), Vector2(20, 30), Vector2(-25, 30), Vector2(-25, 12), Vector2(-21, 12), Vector2(-21, 4), Vector2(-5, 4), Vector2(-5, 13), Vector2(4, 13), Vector2(4, -14), Vector2(-6, -14), Vector2(-6, -6), Vector2(-18, -6), Vector2(-18, -14), Vector2(-22, -14), Vector2(-22, -31)])
	var brick := Color(0.72, 0.63, 0.50)
	var stone := Color(0.79, 0.74, 0.65)
	_apartment(m, p, 58, stone, brick)
	for s: float in [-1.0, 1.0]:
		var z := s * 21.0 - 0.5
		m.tint = brick
		Mid.step(m, R(28, 18.4, 5.5, z), 58, 66, "brick_apt", 0.4)
		Mid.step(m, R(17.5, 16.6, 8, z), 66, 97, "brick_apt", 0.6)
		m.tint = stone
		m.flood = Vector2(0.35, 0.2)
		if m.lod < 2:
			for sx: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					m.lathe(PackedVector2Array([Vector2(1.2, 97), Vector2(1.2, 101), Vector2(0.2, 104)]), 6, "stone", 8 + sx * 7.2, z + sz * 6.8, false)
		m.prism(M.cham(14, 13.5, 3.2, 8, z), 97, 102, "stone")
		# Round temple after a Greek choragic monument.
		m.flood = Vector2(1.0, 0.8)
		m.lathe(PackedVector2Array([Vector2(3.6, 102), Vector2(3.6, 111)]), 12, "stone", 8, z)
		var n := 10 if m.lod == 0 else 6
		for i in n:
			var a := TAU * i / n
			m.column(Vector2(8 + cos(a) * 4.9, z + sin(a) * 4.9), 102, 110.5, 0.48, 6)
		m.lathe(PackedVector2Array([Vector2(5.7, 110.5), Vector2(5.8, 112), Vector2(5.0, 112.4), Vector2(3.0, 115.2)]), 12, "stone", 8, z, false)
		m.tint = Color(0.38, 0.55, 0.46)
		m.lathe(PackedVector2Array([Vector2(3.0, 115.2), Vector2(1.6, 117), Vector2(1.1, 118), Vector2(1.1, 120), Vector2(0.1, 122)]), 10, "copper", 8, z, false)
		m.pt(Vector3(8, 119, z), 0.9, WARM, 14.0)
		m.flood = Vector2.ZERO

static func eldorado(m: M) -> void:
	var p := PackedVector2Array([Vector2(-29, -30), Vector2(27, -31), Vector2(27, 30), Vector2(-31, 30), Vector2(-31, 12), Vector2(-28, 12), Vector2(-28, 5), Vector2(-11, 5), Vector2(-11, 14), Vector2(10, 14), Vector2(10, 6), Vector2(3, 6), Vector2(3, -6), Vector2(10, -7), Vector2(10, -14), Vector2(-11, -14), Vector2(-11, -1), Vector2(-26, -1)])
	var brick := Color(0.76, 0.67, 0.52)
	_apartment(m, p, 56, Color(0.70, 0.64, 0.54), brick)
	m.tint = brick
	Mid.step(m, R(20, 58, 16, 0), 56, 64, "brick_apt", 0.3)
	for s: float in [-1.0, 1.0]:
		var z := s * 20.5
		m.tint = brick
		Mid.step(m, R(17, 17.5, 16, z), 64, 90, "brick_apt", 0.3)
		m.ribs(R(17, 17.5, 16, z), 64, 91.5, 4.3, 0.8, 0.45)
		m.flood = Vector2(0.4, 0.7)
		m.prism(M.notch(14, 14, 2.4, 2.4, 16, z), 90, 98, "brick_apt")
		m.tint = Color(0.82, 0.78, 0.68)
		m.flood = Vector2(0.9, 0.7)
		# Fluted, stepped finials.
		for t: Array in [[5.2, 98.0, 103.0], [3.9, 103.0, 107.5], [2.6, 107.5, 111.0]]:
			m.lathe(PackedVector2Array([Vector2(t[0], t[1]), Vector2(float(t[0]) * 0.94, t[2]), Vector2(float(t[0]) * 0.7, t[2])]), 8, "stone", 16, z, false)
		m.lathe(PackedVector2Array([Vector2(1.5, 111), Vector2(0.9, 113), Vector2(0.08, 117.5)]), 8, "metal", 16, z, false)
		m.pt(Vector3(16, 114, z), 0.8, WARM, 12.0)
		m.flood = Vector2.ZERO

static func beresford(m: M) -> void:
	var p := PackedVector2Array([Vector2(22, -30), Vector2(22, -14), Vector2(18, -14), Vector2(18, -4), Vector2(5, -4), Vector2(5, 6), Vector2(15, 6), Vector2(14, 15), Vector2(18, 15), Vector2(18, 32), Vector2(-20, 32), Vector2(-20, 15), Vector2(-16, 15), Vector2(-17, 6), Vector2(-4, 6), Vector2(-4, -5), Vector2(-17, -5), Vector2(-16, -17), Vector2(-20, -15), Vector2(-20, -30)])
	var brick := Color(0.74, 0.64, 0.50)
	_apartment(m, p, 60, Color(0.79, 0.74, 0.65), brick)
	# Three octagonal, domed corner towers.
	for c: Vector2 in [Vector2(14, -22.5), Vector2(11, 24.5), Vector2(-13, 24.5)]:
		m.tint = brick
		Mid.step(m, R(13, 13, c.x, c.y), 60, 70, "brick_apt", 0.5)
		m.tint = Color(0.80, 0.75, 0.66)
		m.flood = Vector2(0.6, 0.5)
		m.lathe(PackedVector2Array([Vector2(6.2, 70), Vector2(6.2, 78), Vector2(6.8, 78.3), Vector2(6.6, 79.4)]), 8, "stone", c.x, c.y, false)
		if m.lod < 2:
			for i in 8:
				var a := TAU * (i + 1.0) / 8
				var d := Vector3(cos(a), 0, sin(a))
				m.arch_window(Vector3(c.x, 71.2, c.y) + d * 5.75, Vector3.UP.cross(d), 2.2, 5.0, WARM, 1.3, 0.2)
		m.tint = Color(0.40, 0.42, 0.40)
		m.flood = Vector2(0.45, 0.25)
		m.lathe(PackedVector2Array([Vector2(6.0, 79.4), Vector2(5.5, 82.4), Vector2(4.0, 85.3), Vector2(1.6, 87.0), Vector2(1.3, 87.2), Vector2(1.3, 89.4), Vector2(0.1, 92)]), 12 if m.lod == 0 else 8, "copper", c.x, c.y)
		m.pt(Vector3(c.x, 88.4, c.y), 0.8, WARM, 12.0)
		m.flood = Vector2.ZERO

static func majestic(m: M) -> void:
	var p := PackedVector2Array([Vector2(28, -29), Vector2(28, 33), Vector2(-26, 33), Vector2(-26, 15), Vector2(-20, 15), Vector2(-20, 8), Vector2(-6, 8), Vector2(-6, 17), Vector2(10, 17), Vector2(10, -12), Vector2(0, -12), Vector2(0, -4), Vector2(-12, -4), Vector2(-12, -11), Vector2(-21, -11), Vector2(-21, -2), Vector2(-34, -2), Vector2(-34, -17), Vector2(-37, -17), Vector2(-37, -30)])
	var brick := Color(0.70, 0.60, 0.44)
	_apartment(m, p, 60, Color(0.76, 0.71, 0.62), brick)
	for s: float in [-1.0, 1.0]:
		var z := s * 21.0 + 2.0
		m.tint = brick
		Mid.step(m, R(26, 18.5, 14, z), 60, 74, "brick_apt", 0.2)
		Mid.step(m, R(19, 16.5, 17, z), 74, 101, "brick_apt", 0.2)
		m.ribs(R(19, 16.5, 17, z), 74, 103, 3.8, 1.2, 0.4)
		m.flood = Vector2(0.3, 0.5)
		Mid.step(m, R(14.5, 13, 17, z), 101, 108, "brick_apt", 0.2)
		m.tint = Color(0.80, 0.74, 0.62)
		m.prism(M.notch(9, 10, 1.8, 1.8, 17, z), 108, 114, "stone")
		m.flood = Vector2.ZERO

## The Century (25 Central Park West, Irwin Chanin 1931): Art Deco twin-tower apartment house overlooking the park.
## Footprint wraps BIN 1076225 cleanly (+0.55 m margin) so there is no overlap on baked tiles or rebakes.
static func century(m: M) -> void:
	var raw_p := PackedVector2Array([
		Vector2(33.8, -31.5), Vector2(-39.2, -31.2), Vector2(-39.2, -12.7), Vector2(-36.7, -12.7),
		Vector2(-36.7, -8.9), Vector2(-20.2, -9.0), Vector2(-20.2, -16.3), Vector2(-12.5, -16.3),
		Vector2(-12.5, -8.7), Vector2(7.9, -8.8), Vector2(7.8, -16.6), Vector2(14.1, -16.6),
		Vector2(14.1, -14.2), Vector2(15.7, -14.2), Vector2(15.8, 15.8), Vector2(10.1, 15.8),
		Vector2(10.1, 17.2), Vector2(7.8, 17.2), Vector2(7.8, 8.3), Vector2(-12.7, 8.4),
		Vector2(-12.7, 15.9), Vector2(-20.1, 15.9), Vector2(-20.2, 8.3), Vector2(-36.9, 8.4),
		Vector2(-36.8, 12.3), Vector2(-39.1, 12.3), Vector2(-39.9, 31.3), Vector2(34.0, 31.0),
	])
	var p := M.grow(raw_p, 0.55)
	var stone := Color(0.82, 0.77, 0.67)
	var brick := Color(0.75, 0.63, 0.47)
	var deco_trim := Color(0.86, 0.80, 0.68)
	# Warm limestone Art Deco base along Central Park West (+X) and ochre-buff brick H-body.
	m.tint = stone
	m.flood = Vector2(0.26, 0.12)
	m.prism(p, -2.0, 12.5, "hotel", "")
	m.cornice(p, 12.0, 0.9, 0.55, "stone")
	m.base(p, 5.2, 5.6, "stone")
	m.tint = brick
	m.flood = Vector2(0.06, 0.0)
	m.prism(p, 12.5, 62.0, "deco_brick", "")
	m.cornice(p, 61.2, 0.9, 0.5, "stone")
	m.flood = Vector2(0.08, 0.24)
	m.prism(p, 62.0, 105.8, "deco_brick", "roof")
	m.cornice(p, 105.0, 1.2, 0.65, "stone")
	if m.lod == 0:
		# Art Deco vertical piers on the Central Park West (+X) frontage.
		m.tint = deco_trim
		m.piers(Vector2(34.55, -31.8), Vector2(34.55, 31.4), 12.5, 105.0, Vector2(1, 0), 4.6, 0.95, 0.36, "stone")
		# Park-side Art Deco bronze-and-glass marquee canopy.
		m.tint = Color(0.24, 0.20, 0.15)
		m.box(Vector3(36.8, 4.2, 0.0), Vector3(4.6, 0.55, 7.6), "metal", true)
		m.gq(Vector3(34.65, 0.3, -3.2), Vector3(34.65, 0.3, 3.2), Vector3(34.65, 3.9, 3.2), Vector3(34.65, 3.9, -3.2), Vector3.RIGHT, WARM, 1.8)
		m.gline(Vector3(39.15, 4.2, -3.8), Vector3(39.15, 4.2, 3.8), 0.18, Vector3.RIGHT, WHITE, 3.2)
		m.pt(Vector3(38.2, 3.7, 0.0), 0.18, WARM, 9.0)
	# Twin Art Deco stepped crowns rising from the north & south park-front wings (z = +-20.2 m).
	for s: float in [-1.0, 1.0]:
		var z := s * 20.2
		var cx := 19.5
		m.tint = brick
		m.flood = Vector2(0.32, 0.62)
		Mid.step(m, M.notch(22.0, 18.8, 2.8, 2.4, cx, z), 105.6, 112.5, "deco_brick", 0.35)
		m.ribs(M.notch(22.0, 18.8, 2.8, 2.4, cx, z), 105.6, 113.5, 3.8, 0.85, 0.45, "stone")
		m.tint = deco_trim
		m.flood = Vector2(0.75, 0.95)
		Mid.step(m, M.notch(15.6, 13.4, 2.2, 2.0, cx, z), 112.5, 117.8, "stone", 0.3)
		# Fluted Art Deco terrace fins & glowing amber penthouse lantern.
		m.flood = Vector2(0.95, 1.10)
		m.prism(M.cham(10.0, 8.8, 1.8, cx, z), 117.8, 121.2, "stone", "stone")
		if m.lod < 2:
			for f: Array in [[Vector3(1, 0, 0), 5.05, 2.4], [Vector3(-1, 0, 0), 5.05, 2.4], [Vector3(0, 0, 1), 4.45, 2.8], [Vector3(0, 0, -1), 4.45, 2.8]]:
				var n: Vector3 = f[0]
				var r := Vector3.UP.cross(n)
				var ctr := Vector3(cx, 119.5, z) + n * float(f[1])
				m.gq(ctr - r * float(f[2]) - Vector3.UP * 1.1, ctr + r * float(f[2]) - Vector3.UP * 1.1, ctr + r * float(f[2]) + Vector3.UP * 1.1, ctr - r * float(f[2]) + Vector3.UP * 1.1, n, WARM, 2.2)
		m.tint = Color(0.42, 0.48, 0.44)
		m.lathe(PackedVector2Array([Vector2(2.6, 121.2), Vector2(2.0, 122.6), Vector2(0.3, 124.2)]), 8, "copper", cx, z, false)
		m.pt(Vector3(cx, 122.4, z), 0.75, WARM, 11.0)
		m.beacon(Vector3(cx, 124.8, z), 0.5)
	m.flood = Vector2.ZERO

static func museum(m: M) -> void:
	m.tint = Color(0.74, 0.70, 0.62)
	var p := PackedVector2Array([Vector2(-84, -140), Vector2(-29, -140), Vector2(-24, -145), Vector2(38, -145), Vector2(40, -153), Vector2(83, -152), Vector2(83, -90), Vector2(72, -90), Vector2(72, 89), Vector2(83, 89), Vector2(84, 151), Vector2(40, 153), Vector2(38, 146), Vector2(-23, 146), Vector2(-26, 153), Vector2(-32, 153), Vector2(-30, 142), Vector2(-86, 141), Vector2(-86, 90), Vector2(-64, 90), Vector2(-63, 16), Vector2(-83, 28), Vector2(-106, 5), Vector2(-106, -5), Vector2(-83, -28), Vector2(-63, -15), Vector2(-62, -89), Vector2(-87, -91), Vector2(-87, -138)])
	m.flood = Vector2(0.45, 0.25)
	m.prism(p, -2, 19, "block")
	m.cornice(p, 18, 1.4, 0.8)
	m.flood = Vector2(0.15, 0.1)
	m.prism(R(60, 230, 30, 0), 19, 23, "stone")
	m.tint = Color(0.35, 0.40, 0.42)
	for z: float in [-60, 0, 60]: # skylights
		m.loft([M.ring(R(40, 44, 34, z), 23), M.ring(R(8, 40, 34, z), 28)], "lever")
	m.tint = Color(0.78, 0.74, 0.66)
	# Side pavilions towards the avenue: pilasters and windows.
	if m.lod < 2:
		m.flood = Vector2(0.55, 0.3)
		for s: float in [-1.0, 1.0]:
			for i in 9:
				var z := s * (37 + i * 6.2)
				m.box(Vector3(72.4, 9, z), Vector3(0.8, 18, 1.2), "stone")
				if i < 8:
					m.arch_window(Vector3(72.02, 4.0, z + s * 3.1), Vector3(0, 0, -1), 2.6, 9.0, WARM, 0.5)
	# Great Hall front: four pairs of columns, three arches, blocks left uncarved above.
	m.flood = Vector2(0.55, 0.36)
	m.prism(R(10, 62, 76, 0), -1, 23, "block")
	m.cornice(R(10, 62, 76, 0), 21.5, 1.6, 1.2)
	for i in 3:
		m.arch_window(Vector3(81.05, 5.2, (i - 1) * 17.5), Vector3(0, 0, -1), 8.6, 12.4, WARM, 1.0, 0.7)
	for i in 4:
		for k: float in [-1.5, 1.5]:
			m.column(Vector2(83.2, (i - 1.5) * 17.5 + k), 5.0, 18.5, 0.85, 12)
		if m.lod < 2:
			m.box(Vector3(82.8, 19.8, (i - 1.5) * 17.5), Vector3(4.0, 2.6, 6.4), "stone", true)
			m.box(Vector3(83.0, 4.0, (i - 1.5) * 17.5), Vector3(4.6, 2.0, 6.6), "block")
			m.prism(R(3, 5, 82.5, (i - 1.5) * 17.5), 21, 26.0, "block", "stone")
	# The steps, open on three sides.
	m.flood = Vector2(0.24, 0.24)
	var n := 22 if m.lod == 0 else 8
	for i in n:
		var t := float(i) / n
		var y1 := 5.0 * (1.0 - t)
		var reach := 85.0 + 15.0 * t
		var half := 25.0 + 9.0 * t
		m.prism(PackedVector2Array([Vector2(80, -half), Vector2(reach, -half), Vector2(reach, half), Vector2(80, half)]), y1 - 5.0 / n, y1, "stone", "stone")
	for z: float in [-36.0, 36.0]:   # fountains either side
		m.flood = Vector2(0.4, 0.4)
		m.prism(R(8, 22, 92, z * 1.55), -0.5, 0.6, "granite", "stone")
		if m.lod < 2:
			for i in 5:
				m.pt(Vector3(92, 1.2, z * 1.55 - 8 + i * 4), 0.3, WHITE, 6.0)

static func guggenheim(m: M) -> void:
	# The museum before its 1992 tower. The avenue is on -X.
	m.tint = Color(0.84, 0.81, 0.73)
	m.flood = Vector2(0.38, 0.30)
	m.prism(PackedVector2Array([Vector2(-20, 31), Vector2(18, 31), Vector2(18, -30), Vector2(-19, -30)]), -1, 5.4, "stone")
	var n := 40 if m.lod == 0 else (20 if m.lod == 1 else 12)
	var c := Vector2(0, 11)
	# Each turn of the ramp is wider than the one below, with a lit slot between.
	for i in 4:
		var r0 := 14.4 + i * 1.25
		var y := 6.6 + i * 5.0
		m.lathe(PackedVector2Array([Vector2(r0 - 1.5, y - 1.2), Vector2(r0, y - 0.9), Vector2(r0 + 0.85, y + 3.5), Vector2(r0 + 0.5, y + 3.7), Vector2(r0 - 1.0, y + 3.7)]), n, "stone", c.x, c.y, false)
		for j in n:
			var a := TAU * j / n
			var b := TAU * (j + 1) / n
			var r := r0 - 0.9
			var u := Vector3(cos(a) * r + c.x, 0, sin(a) * r + c.y)
			var v := Vector3(cos(b) * r + c.x, 0, sin(b) * r + c.y)
			m.gq(u + Vector3(0, y - 1.7, 0), v + Vector3(0, y - 1.7, 0), v + Vector3(0, y - 0.9, 0), u + Vector3(0, y - 0.9, 0), Vector3(cos(a), 0, sin(a)), WARM, 1.6)
	m.tint = Color(0.55, 0.60, 0.60)
	m.lathe(PackedVector2Array([Vector2(16, 25.2), Vector2(9.5, 25.4), Vector2(8.5, 26.6), Vector2(4, 28.0), Vector2(0.1, 28.4)]), 12, "lever", c.x, c.y, false)
	# Smaller round house and the long parapet joining them.
	m.tint = Color(0.84, 0.81, 0.73)
	m.lathe(PackedVector2Array([Vector2(8.0, 5.4), Vector2(8.2, 9), Vector2(8.4, 13), Vector2(8.9, 13.2), Vector2(8.9, 16.5), Vector2(0.1, 16.6)]), n, "stone", -6, -20, false)
	m.prism(PackedVector2Array([Vector2(-20.6, 30), Vector2(-20.0, 30), Vector2(-20.0, -30), Vector2(-20.6, -30)]), 5.4, 8.0, "stone", "stone")
	if m.lod < 2:
		for i in 12:
			m.gq(Vector3(-20.05, 0.6, 26 - i * 4.6), Vector3(-20.05, 0.6, 22.6 - i * 4.6), Vector3(-20.05, 3.6, 22.6 - i * 4.6), Vector3(-20.05, 3.6, 26 - i * 4.6), Vector3.LEFT, WARM, 0.8)

static func arch(m: M) -> void:
	m.tint = Color(0.84, 0.82, 0.76)
	m.flood = Vector2(0.50, 0.26)
	var hw := 9.4
	var r := 4.55
	var d := 3.9
	for s: float in [-1.0, 1.0]:
		m.prism(R(hw - r, d * 2, s * (hw + r) / 2, 0), -1, 9.8, "block", "")
		m.prism(R(hw - r + 0.8, d * 2 + 0.8, s * (hw + r) / 2, 0), -1, 2.2, "stone", "stone")
		m.cornice(R(hw - r, d * 2, s * (hw + r) / 2, 0), 9.0, 0.9, 0.45)
	var n := 16 if m.lod == 0 else 8
	for i in n:
		var a := PI * i / n
		var b := PI * (i + 1) / n
		var pa := Vector3(cos(a) * r, 9.8 + sin(a) * r, 0)
		var pb := Vector3(cos(b) * r, 9.8 + sin(b) * r, 0)
		for s: float in [-1.0, 1.0]:
			var z := Vector3(0, 0, s * d)
			m.bq(pa + z, pb + z, Vector3(pb.x, 16.4, 0) + z, Vector3(pa.x, 16.4, 0) + z, Vector3(0, 0, s), "block")
			var o := Vector3(0, 0, s * 0.25)
			m.bq(pa + z + o, pb + z + o, pb * 1.0 + Vector3(cos(b), sin(b), 0) * 0.9 + z + o, pa + Vector3(cos(a), sin(a), 0) * 0.9 + z + o, Vector3(0, 0, s), "stone")
		m.bq(pa - Vector3(0, 0, d), pb - Vector3(0, 0, d), pb + Vector3(0, 0, d), pa + Vector3(0, 0, d), Vector3(-cos(a), -sin(a), 0), "block")
	for s: float in [-1.0, 1.0]:
		m.prism(R(hw - r, d * 2, s * (hw + r) / 2, 0), 9.8, 16.4, "block", "")
		# Figures on the piers and the keystone eagle.
		if m.lod < 2:
			for x: float in [-7.0, 7.0]:
				m.lathe(PackedVector2Array([Vector2(0.8, 2.2), Vector2(0.75, 5.2), Vector2(0.55, 6.4), Vector2(0.65, 7.2), Vector2(0.3, 7.9), Vector2(0.38, 8.4), Vector2(0.05, 8.9)]), 7, "stone", x, s * (d + 0.55))
			m.box(Vector3(0, 15.0, s * (d + 0.4)), Vector3(1.5, 2.4, 0.9), "stone", true)
	m.cornice(R(hw * 2, d * 2), 16.0, 1.4, 0.9)
	m.prism(R(hw * 2, d * 2), 16.4, 22.2, "block")
	m.cornice(R(hw * 2, d * 2), 21.6, 1.0, 0.7)
	m.prism(R(hw * 2 - 1, d * 2 - 1), 22.2, 23.5, "stone", "stone")
	m.gq(Vector3(-4.4, 0.05, -d), Vector3(4.4, 0.05, -d), Vector3(4.4, 0.05, d), Vector3(-4.4, 0.05, d), Vector3.UP, WARM, 0.12)

static func theatre(m: M) -> void:
	# Lobby front on 125th Street (+Z), auditorium behind.
	m.tint = Color(0.46, 0.30, 0.23)
	m.prism(PackedVector2Array([Vector2(1, 2), Vector2(1, 36), Vector2(-13, 36.4), Vector2(-14, -24), Vector2(21, -24), Vector2(21, 2)]), -1, 20, "block")
	m.tint = Color(0.70, 0.66, 0.58)
	m.prism(R(14.4, 1.0, -6, 36.3), -1, 20.6, "stone", "stone")
	m.xf = Transform3D(Basis(), Vector3(-6, 0, 36.8))
	m.flood = Vector2(0.5, 0.3)
	for i in 3:
		m.arch_window(Vector3((i - 1) * 4.2, 10.5, 0.05), Vector3.RIGHT, 2.6, 6.0, WARM, 1.2, 0.25)
	m.cornice(R(14, 1, 0, 0), 18.4, 1.4, 0.8)
	var T: Script = load("res://src/landmarks/nyc/times_square.gd")
	T.marquee(m, 13.0, 5.6, "ORPHEUS", ["AMATEUR NIGHT WEDNESDAY", "SOUL REVUE  8 & 11"], Color(1.0, 0.10, 0.08), Color(1.0, 0.75, 0.15))
	T.blade(m, Vector3(3.6, 8.6, 0), 15.5, "ORPHEUS", Color(1.0, 0.08, 0.06), Color(1.0, 0.72, 0.12))
