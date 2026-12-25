extends RefCounted
## Lower Manhattan landmarks as they stood in 1986.
const M := preload("res://src/landmarks/nyc/lm_mesh.gd")
const Mid := preload("res://src/landmarks/nyc/midtown.gd")
const WHITE := Color(1.0, 0.93, 0.80)
const WARM := Color(1.0, 0.60, 0.27)

## Twin tower: 63.4 m square, 59 columns a side at 1.016 m, three equipment bands, pointed arches at the foot.
static func _tower(m: M, h: float) -> void:
	var w := 63.4
	var c := 2.1
	var p := M.cham(w, w, c)
	m.tint = Color(0.74, 0.73, 0.70)
	# Lobby: set-back glass behind the arcade.
	m.prism(R(w - 5, w - 5), -2, 21, "lobby", "")
	var bands := [[21.5, 28.5, 0], [28.5, 33.5, 1], [33.5, 158.0, 0], [158.0, 165.5, 1], [165.5, 283.0, 0], [283.0, 290.5, 1], [290.5, h - 9.0, 0], [h - 9.0, h - 2.0, 1], [h - 2.0, h, 2]]
	for b: Array in bands:
		m.tint = Color(0.74, 0.73, 0.70) if b[2] != 1 else Color(0.50, 0.49, 0.48)
		m.prism(p, b[0], b[1], "wtc" if b[2] == 0 else ("louver" if b[2] == 1 else "metal"), "")
	m.tint = Color(0.74, 0.73, 0.70)
	m.cap(p, h, "roof")
	for a in 4:
		m.xf = Transform3D(Basis(Vector3.UP, TAU * a / 4), m.xf.origin)
		var z := w / 2
		var span := w - 2 * c
		if m.lod == 0:
			# Three columns gather into one: 19 stems, each opening into a pointed fork.
			var n := 19
			var s := span / n
			for i in n + 1:
				var x := -span / 2 + i * s
				m.box(Vector3(x, 6.0, z - 0.45), Vector3(0.86, 16.0, 0.9), "metal")
				for k: float in [-1.0, 1.0]:
					if (i == 0 and k < 0.0) or (i == n and k > 0.0):
						continue
					var q := [Vector2(0.43, 14.0), Vector2(0.50, 16.0), Vector2(0.72, 18.0), Vector2(1.08, 19.8), Vector2(s / 2, 21.0)]
					for j in 4:
						var u: Vector2 = q[j]
						var v: Vector2 = q[j + 1]
						m.bq(Vector3(x, u.y, z), Vector3(x + k * u.x, u.y, z), Vector3(x + k * v.x, v.y, z), Vector3(x, v.y, z), Vector3(0, 0, 1), "metal")
						m.bq(Vector3(x + k * u.x, u.y, z), Vector3(x + k * v.x, v.y, z), Vector3(x + k * v.x, v.y, z - 0.9), Vector3(x + k * u.x, u.y, z - 0.9), Vector3(k, -0.5, 0).normalized(), "metal")
			m.box(Vector3(0, 21.3, z - 0.45), Vector3(span, 0.7, 0.9), "metal")
			# Real relief for the columns that a driver can see from the street.
			m.piers(Vector2(-span / 2, z), Vector2(span / 2, z), 33.5, 158, Vector2(0, 1), span / 59.0, 0.42, 0.26, "metal")
			m.piers(Vector2(-span / 2, z), Vector2(span / 2, z), 21.5, 28.5, Vector2(0, 1), span / 59.0, 0.42, 0.26, "metal")
		elif m.lod == 1:
			for i in 20:
				m.box(Vector3(-span / 2 + i * span / 19.0, 9.5, z - 0.4), Vector3(1.2, 23, 0.8), "metal")
	m.xf = Transform3D(Basis(), m.xf.origin)
	# Roof: parapet lamps and equipment.
	m.prism(R(28, 28), h, h + 3.5, "louver")
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			m.beacon(Vector3(sx * 30.5, h + 1.5, sz * 30.5), 0.7)

static func R(w: float, d: float, x := 0.0, z := 0.0) -> PackedVector2Array: return M.rect(w, d, x, z)

static func wtc_north(m: M) -> void:
	_tower(m, 417.0)
	# Television mast, 110 m, on its braced base.
	m.tint = Color(0.86, 0.85, 0.83)
	var n := 8 if m.lod == 0 else 4
	m.flood = Vector2(0.10, 0.0)
	m.lathe(PackedVector2Array([Vector2(5.0, 420.5), Vector2(4.6, 424), Vector2(1.9, 427.5)]), n, "steelwork", 0, 0, false)
	m.lathe(PackedVector2Array([Vector2(1.9, 427.5), Vector2(1.9, 452)]), n, "steelwork", 0, 0, false)
	m.lathe(PackedVector2Array([Vector2(1.55, 452), Vector2(1.55, 474)]), n, "steelwork", 0, 0, false)
	m.lathe(PackedVector2Array([Vector2(1.15, 474), Vector2(1.15, 496)]), n, "steelwork", 0, 0, false)
	m.lathe(PackedVector2Array([Vector2(0.7, 496), Vector2(0.6, 514), Vector2(0.18, 514.2), Vector2(0.12, 526.3)]), n, "steelwork", 0, 0, false)
	if m.lod == 0:
		for i in 18:
			var y := 430.0 + i * 4.5
			var r := 1.9 if y < 452 else (1.55 if y < 474 else 1.15)
			m.tint = Color(0.86, 0.85, 0.83) if (i / 3) % 2 == 0 else Color(0.62, 0.16, 0.12)
			m.lathe(PackedVector2Array([Vector2(r + 0.55, y), Vector2(r + 0.55, y + 0.9)]), 8, "steelwork", 0, 0, false)
	m.flood = Vector2.ZERO
	m.beacon(Vector3(0, 527, 0), 0.9)
	for y: float in [452.0, 474.0, 496.0]:
		m.beacon_steady(Vector3(2.0, y, 0), 0.4)
		m.beacon_steady(Vector3(-2.0, y, 0), 0.4)

static func wtc_south(m: M) -> void:
	_tower(m, 415.1)
	# Rooftop promenade, raised inside the parapet.
	m.tint = Color(0.55, 0.55, 0.54)
	m.prism(M.cham(47, 47, 5), 416.6, 419.0, "metal", "roof", true)
	for i in 12:
		var a := TAU * i / 12
		m.pt(Vector3(cos(a) * 23, 420, sin(a) * 23), 0.18, WHITE, 6.0)

## Plaza buildings of the centre: dark low blocks, the hotel between the towers. Origin is the plaza centre.
static func wtc_plaza(m: M) -> void:
	m.tint = Color(0.13, 0.12, 0.115)
	var o := Vector2(-110, -100)   # plan below is measured from the north tower's block
	var blocks := [
		[PackedVector2Array([Vector2(148, 28), Vector2(148, -42), Vector2(265, -42), Vector2(265, 48), Vector2(228, 48), Vector2(228, 5), Vector2(190, 5), Vector2(190, 28)]), 36.0],   # northeast, L plan
		[PackedVector2Array([Vector2(172, 160), Vector2(262, 160), Vector2(262, 236), Vector2(150, 236), Vector2(150, 205), Vector2(172, 205)]), 37.0],                          # southeast
		[PackedVector2Array([Vector2(-32, -38), Vector2(68, -38), Vector2(68, 32), Vector2(18, 32), Vector2(18, 42), Vector2(-32, 42)]), 32.0],                               # customs house
	]
	for b: Array in blocks:
		var p: PackedVector2Array = b[0]
		for i in p.size():
			p[i] += o
		m.prism(p, -1, 6, "lobby", "")
		m.prism(p, 6, b[1], "wtc_black")
	# Hotel: 22 storeys, slim, bright horizontal bands.
	m.tint = Color(0.62, 0.61, 0.58)
	var hp := PackedVector2Array([Vector2(8, 128), Vector2(30, 128), Vector2(38, 214), Vector2(14, 220)])
	for i in 4:
		hp[i] += o
	m.prism(hp, -1, 8, "lobby", "")
	m.prism(hp, 8, 73.7, "ribbon")
	# Fountain ring in the plaza, softly lit.
	m.tint = Color(0.45, 0.44, 0.42)
	m.lathe(PackedVector2Array([Vector2(15, 0), Vector2(15, 0.7), Vector2(13.6, 0.7), Vector2(13.6, 0.35), Vector2(0.1, 0.35)]), 24 if m.lod == 0 else 10, "granite", 0, 0, false)
	if m.lod < 2:
		for i in 16:
			m.pt(Vector3(cos(TAU * i / 16) * 13, 0.6, sin(TAU * i / 16) * 13), 0.16, WHITE, 8.0)

static func wtc_seven(m: M) -> void: ## Red granite trapezoid, structurally topped out during 1986.
	m.tint = Color(0.46, 0.27, 0.22)
	var p := PackedVector2Array([Vector2(-50, 22), Vector2(50, 22), Vector2(36, -22), Vector2(-39, -22)])
	m.prism(p, -1, 14, "lobby", "")
	m.prism(p, 14, 186, "ribbon")

static func woolworth(m: M) -> void:
	# Heading turns -Z along Broadway; the entrance front is -Z here (facing the park).
	var cream := Color(0.84, 0.81, 0.72)
	m.tint = cream
	var u := PackedVector2Array([Vector2(-22, -27), Vector2(22, -27), Vector2(22, 32), Vector2(6, 32), Vector2(6, 3), Vector2(-6, 3), Vector2(-6, 32), Vector2(-22, 32)])
	m.flood = Vector2(0.35, 0.10)
	m.prism(u, -2, 16, "arcade", "")
	m.base(u, 5.2, 4.4)
	m.ribs(u, 5, 15.5, 4.4, 1.0, 0.45)
	m.cornice(u, 15.4, 1.0, 0.6)
	m.flood = Vector2.ZERO
	m.prism(u, 16, 106, "gothic", "")
	m.ribs(u, 16, 106, 2.2, 0.55, 0.3)
	m.ribs(u, 16, 112, 6.6, 1.2, 0.7)
	for y: float in [46.0, 76.0]:
		m.cornice(u, y, 0.7, 0.5)
	# Ornate top storeys and steep copper roofs of the wings.
	m.flood = Vector2(0.25, 0.75)
	m.prism(u, 106, 116, "gothic", "roof")
	m.cornice(u, 115, 1.4, 1.0)
	m.dentils(u, 115, 1.1, 0.8, 1.6)
	m.roof_stuff(Vector2(0, -2), 116, 0.8)
	m.flood = Vector2(0.7, 0.4)
	m.tint = Color(0.36, 0.56, 0.47)
	for sx: float in [-1.0, 1.0]:
		var p := R(15.4, 28, sx * 14, 17.5)
		m.loft([M.ring(p, 116), M.ring(R(7, 24, sx * 14, 17.5), 126)], "copper")
		m.cap(R(7, 24, sx * 14, 17.5), 126, "copper")
	m.tint = cream
	# Tower, flush with the front, 26 m square with corner piers.
	var c := Vector2(0, -13.7)
	m.xf = Transform3D(Basis(), Vector3(c.x, 0, c.y))
	m.flood = Vector2(0.0, 0.10)
	m.prism(R(26.2, 26.2), 100, 183, "gothic", "")
	m.ribs(R(26.2, 26.2), 100, 183, 2.18, 0.6, 0.45)
	for y: float in [128.0, 156.0]:
		m.cornice(R(26.2, 26.2), y, 1.0, 0.7)
	if m.lod < 2:
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				m.prism(R(4.2, 4.2, sx * 11.8, sz * 11.8), 16 if sz < 0.0 else 116, 186, "stone")
	m.flood = Vector2(1.0, 0.7)
	m.cornice(R(26.2, 26.2), 182.4, 1.6, 0.9)
	_tourelles(m, 11.8, 184, 14, 1.9)
	step(m, M.cham(20.5, 20.5, 2.4), 183, 205, "gothic", 0.7)
	m.ribs(M.cham(20.5, 20.5, 2.4), 183, 205, 3.2, 0.7, 0.4)
	_tourelles(m, 9.2, 204, 12, 1.4)
	step(m, M.cham(16, 16, 3.4), 205, 212, "gothic", 0.5)
	# Copper pyramid with gables, then the lantern.
	m.tint = Color(0.40, 0.62, 0.52)
	m.flood = Vector2(1.25, 0.9)
	m.loft([M.ring(M.cham(15, 15, 4.2), 212), M.ring(M.cham(10, 10, 2.9), 222), M.ring(M.cham(5.2, 5.2, 1.5), 231)], "copper")
	if m.lod < 2:
		for a in 4:
			var o := m.xf.origin
			m.xf = Transform3D(Basis(Vector3.UP, TAU * a / 4), o)
			m.prism(PackedVector2Array([Vector2(-1.3, 3.0), Vector2(1.3, 3.0), Vector2(1.3, 7.7), Vector2(-1.3, 7.7)]), 212, 217, "copper", "copper")
			m.gq(Vector3(-0.8, 212.8, 7.76), Vector3(0.8, 212.8, 7.76), Vector3(0.8, 216.2, 7.76), Vector3(-0.8, 216.2, 7.76), Vector3(0, 0, 1), WARM, 2.6)
			m.gq(Vector3(-0.6, 222.8, 5.2), Vector3(0.6, 222.8, 5.2), Vector3(0.6, 225, 4.65), Vector3(-0.6, 225, 4.65), Vector3(0, 0, 1), WARM, 2.6)
			m.xf = Transform3D(Basis(), o)
	m.tint = Color(0.45, 0.66, 0.56)
	m.lathe(PackedVector2Array([Vector2(2.6, 231), Vector2(2.6, 236), Vector2(1.6, 237), Vector2(0.1, 241.4)]), 8, "copper", 0, 0, false)
	m.pt(Vector3(0, 234, 0), 1.6, WARM, 12.0)
	m.beacon(Vector3(0, 242, 0), 0.5)
	m.xf = Transform3D.IDENTITY
	if m.lod < 2:
		m.flood = Vector2.ZERO
		m.arch_window(Vector3(0, 0.5, -27.1), Vector3.LEFT, 7.0, 12.0, WARM, 1.8, 0.9)

static func step(m: M, p: PackedVector2Array, y0: float, y1: float, s: String, lip := 0.5) -> void:
	Mid.step(m, p, y0, y1, s, lip)

static func _tourelles(m: M, r: float, y: float, h: float, w: float) -> void:
	if m.lod > 1:
		return
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			m.lathe(PackedVector2Array([Vector2(w, y - 2), Vector2(w, y + h * 0.55), Vector2(w * 1.15, y + h * 0.58), Vector2(0.08, y + h)]), 8 if m.lod == 0 else 5, "stone", sx * r, sz * r, false)

static func wall40(m: M) -> void:
	# Plan follows the lot; Wall Street is towards +X here.
	m.tint = Color(0.72, 0.67, 0.58)
	var lot := PackedVector2Array([Vector2(-27, -24), Vector2(33, -30), Vector2(32, 14), Vector2(-6, 18), Vector2(-5, 39), Vector2(-27, 40)])
	m.prism(lot, -2, 22, "arcade", "")
	m.base(lot, 9, 6.0)
	m.ribs(lot, 9, 22, 6.0, 1.2, 0.4)
	m.ribs(lot, 22, 72, 5.2, 0.9, 0.3)
	step(m, lot, 22, 72, "office30", 0.4)
	step(m, R(50, 40, 2, -5), 72, 100, "office30", 0.4)
	step(m, R(42, 36, 2, -5), 100, 128, "office30", 0.4)
	m.xf = Transform3D(Basis(), Vector3(2, 0, -5))
	step(m, M.notch(35, 32, 3, 3), 128, 200, "office30", 0.4)
	m.ribs(R(29, 32), 128, 200, 2.6, 0.75, 0.35)
	m.flood = Vector2(0.15, 0.8)
	step(m, M.cham(29, 27, 3), 200, 222, "gothic", 0.7)
	_tourelles(m, 12.0, 220, 13, 1.5)
	# Steep green pyramid with a crystal ball lantern.
	m.tint = Color(0.36, 0.60, 0.50)
	m.flood = Vector2(1.2, 0.75)
	m.loft([M.ring(M.cham(25, 23.5, 3.5), 222), M.ring(M.cham(16, 15, 2.6), 242), M.ring(M.cham(6.5, 6.2, 1.4), 262)], "copper")
	if m.lod < 2:
		for a in 4:
			var o := m.xf.origin
			m.xf = Transform3D(Basis(Vector3.UP, TAU * a / 4), o)
			for r in 3:
				for i in 3 - r:
					var y := 224.0 + r * 9.0
					var z := lerpf(12.3, 3.2, (y - 222.0) / 40.0) + 0.35
					var x := (i - (2 - r) / 2.0) * 4.6
					m.gq(Vector3(x - 0.6, y, z), Vector3(x + 0.6, y, z), Vector3(x + 0.6, y + 2.4, z - 0.4), Vector3(x - 0.6, y + 2.4, z - 0.4), Vector3(0, 0, 1), WARM, 2.0)
			m.xf = Transform3D(Basis(), o)
	m.lathe(PackedVector2Array([Vector2(2.6, 262), Vector2(2.3, 268), Vector2(0.9, 271), Vector2(0.4, 278), Vector2(0.06, 282.5)]), 8, "copper", 0, 0, false)
	m.pt(Vector3(0, 266, 0), 1.6, WARM, 12.0)
	m.beacon(Vector3(0, 283, 0), 0.5)
	m.xf = Transform3D.IDENTITY

static func pine70(m: M) -> void:
	m.tint = Color(0.70, 0.60, 0.46)
	var lot := PackedVector2Array([Vector2(-18, -39), Vector2(17, -39), Vector2(21, 37), Vector2(-19, 39)])
	m.prism(lot, -2, 14, "arcade", "")
	m.base(lot, 8, 6.0)
	m.ribs(lot, 14, 48, 5.2, 0.9, 0.3)
	m.ribs(R(26, 66), 48, 80, 5.2, 0.9, 0.3)
	m.ribs(R(24, 54), 80, 104, 5.2, 0.9, 0.3)
	m.ribs(R(24, 42), 104, 136, 2.6, 0.75, 0.3)
	step(m, lot, 14, 48, "office30", 0.4)
	step(m, M.notch(36, 66, 5, 6), 48, 80, "office30", 0.4)
	step(m, M.notch(34, 54, 5, 6), 80, 104, "office30", 0.4)
	step(m, M.notch(32, 42, 4, 5), 104, 136, "office30", 0.4)
	# Slim shaft whose corners peel away towards the top; whiter stone as it rises.
	m.tint = Color(0.76, 0.68, 0.55)
	step(m, M.notch(29, 31, 3.0, 3.0), 136, 196, "chrysler_v", 0.4)
	m.ribs(R(23, 31), 136, 196, 2.75, 0.75, 0.3)
	m.tint = Color(0.84, 0.79, 0.69)
	m.flood = Vector2(0.15, 0.45)
	step(m, M.notch(26, 27, 3.4, 3.4), 196, 214, "chrysler_v", 0.4)
	m.flood = Vector2(0.55, 0.65)
	step(m, M.notch(22, 22, 3.4, 3.4), 214, 227, "chrysler_v", 0.4)
	step(m, M.notch(17.5, 17.5, 3.0, 3.0), 227, 238, "chrysler_v", 0.4)
	m.flood = Vector2(0.9, 0.8)
	step(m, M.cham(13, 13, 3.0), 238, 247, "chrysler_v", 0.3)
	# Glass observatory, lit from inside, then a stepped stainless spire.
	for i in 8:
		var a := TAU * (i + 0.5) / 8 - PI / 8
		var d := Vector3(cos(a), 0, sin(a))
		var r := Vector3(-d.z, 0, d.x)
		var c := Vector3(0, 247, 0) + d * 4.9
		m.gq(c - r * 1.75, c + r * 1.75, c + r * 1.6 + Vector3(0, 8, 0) - d * 0.4, c - r * 1.6 + Vector3(0, 8, 0) - d * 0.4, d, Color(1.0, 0.80, 0.50), 1.9)
	m.tint = Color(0.8, 0.8, 0.78)
	m.lathe(PackedVector2Array([Vector2(4.9, 255), Vector2(4.4, 257.5), Vector2(3.0, 258), Vector2(2.6, 263), Vector2(1.7, 263.5), Vector2(1.4, 269), Vector2(0.8, 270), Vector2(0.1, 290)]), 8, "metal", 0, 0, false)
	m.pt(Vector3(0, 251, 0), 2.6, Color(1.0, 0.80, 0.50), 0.7)
	m.beacon(Vector3(0, 290.6, 0), 0.5)

static func municipal(m: M) -> void:
	# C-shaped block open to the west (-X); triumphal arch over the street through the middle.
	m.tint = Color(0.78, 0.75, 0.68)
	var p := PackedVector2Array([Vector2(27, -8), Vector2(26, 25), Vector2(24, 25), Vector2(-1, 60), Vector2(-27, 60), Vector2(-27, 33), Vector2(-17, 33), Vector2(-11, 25), Vector2(-11, -24), Vector2(-17, -32), Vector2(-27, -32), Vector2(-27, -59), Vector2(0, -59), Vector2(24, -29), Vector2(26, -29)])
	m.flood = Vector2(0.4, 0.2)
	m.prism(p, -2, 6.2, "arcade", "")
	m.prism(p, 6.2, 21, "office30", "")
	m.base(p, 6.2, 5.6, "granite")
	m.ribs(p, 6.2, 20.4, 5.6, 1.7, 0.45, "granite")
	m.flood = Vector2.ZERO
	m.cornice(p, 20.2, 1.3, 0.8)
	m.prism(p, 21, 88, "office30", "")
	m.cornice(p, 87.2, 1.3, 1.1)
	m.flood = Vector2(0.3, 0.2)
	m.prism(p, 88, 101, "gothic")
	m.cornice(p, 100, 2.0, 1.9)
	m.dentils(p, 100, 1.9, 1.5, 1.3)
	m.ribs(p, 88.5, 99, 4.4, 0.9, 0.35)
	# Forecourt colonnade and the arch.
	if m.lod < 2:
		m.flood = Vector2(0.75, 0.5)
		for i in 9:
			if absi(i - 4) > 0:
				m.column(Vector2(-23.5, (i - 4) * 5.6), 0, 17, 0.95, 12)
		m.box(Vector3(-23.5, 18.7, 0), Vector3(4.0, 3.4, 50), "stone", true)
		m.arch_window(Vector3(-11.2, 0.2, 0), Vector3(0, 0, 1), 8.4, 17.0, WARM, 1.2, 1.2)
		for i in 9:
			m.pt(Vector3(-20, 15.5, (i - 4) * 5.6 + 2.8), 0.25, WARM, 9.0)
	m.xf = Transform3D(Basis(), Vector3(6, 0, 0))
	# Wedding-cake tower: square base, two colonnaded drums, gilt figure.
	m.flood = Vector2(0.85, 0.6)
	step(m, R(24, 30), 101, 113, "gothic", 1.0)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			m.lathe(PackedVector2Array([Vector2(2.3, 113), Vector2(2.3, 121), Vector2(2.8, 121.5), Vector2(2.3, 123), Vector2(0.1, 127)]), 8 if m.lod == 0 else 5, "stone", sx * 9.8, sz * 12.0, false)
	var drums := [[7.6, 113.0, 134.0, 16], [5.4, 136.0, 150.0, 12]]
	for d: Array in drums:
		m.flood = Vector2(1.0, 0.75)
		m.lathe(PackedVector2Array([Vector2(float(d[0]) - 1.5, d[1]), Vector2(float(d[0]) - 1.5, d[2])]), 16 if m.lod == 0 else 8, "stone")
		if m.lod < 2:
			for i in d[3]:
				var a: float = TAU * i / d[3]
				m.column(Vector2(cos(a), sin(a)) * float(d[0]), d[1], float(d[2]) - 1.2, 0.5, 6)
		m.lathe(PackedVector2Array([Vector2(float(d[0]) + 0.9, float(d[2]) - 1.2), Vector2(float(d[0]) + 1.3, float(d[2]) + 0.6), Vector2(float(d[0]) - 1.6, float(d[2]) + 1.4), Vector2(float(d[0]) - 1.9, float(d[2]) + 2.0)]), 16 if m.lod == 0 else 8, "stone", 0, 0, false)
	m.lathe(PackedVector2Array([Vector2(3.6, 151), Vector2(3.2, 156), Vector2(1.6, 160), Vector2(1.3, 165)]), 10, "stone")
	m.tint = Color(0.95, 0.74, 0.34)
	m.flood = Vector2(1.6, 1.6)
	m.lathe(PackedVector2Array([Vector2(1.2, 165), Vector2(1.5, 166), Vector2(1.0, 169), Vector2(0.75, 171), Vector2(1.0, 173.2), Vector2(0.4, 174.6), Vector2(0.55, 175.6), Vector2(0.1, 176.5)]), 8, "gold")
	if m.lod == 0:
		m.bar(Vector3(0, 173, 0), Vector3(0, 176.6, 1.9), 0.32, "gold")
		m.bar(Vector3(0, 173, 0), Vector3(-0.8, 171.5, -1.4), 0.32, "gold")
	m.xf = Transform3D.IDENTITY

# ------------------------------------------------------------------ World Financial Center (Cesar Pelli, 1985-88)
## Shared granite-to-glass graded shaft wrapper (matches exact footprints grown by +0.55 m so there is no overlap).
static func _wfc_shaft(m: M, raw: PackedVector2Array, h: float) -> void:
	var p := M.grow(raw, 0.55)
	var granite := Color(0.76, 0.68, 0.60)
	var upper := Color(0.68, 0.65, 0.61)
	m.tint = granite
	m.flood = Vector2(0.24, 0.08)
	m.prism(p, -2.0, 14.0, "arcade", "")
	m.cornice(p, 13.4, 1.0, 0.6, "stone")
	m.flood = Vector2(0.06, 0.0)
	m.prism(p, 14.0, h * 0.55, "wfc_granite", "")
	m.cornice(p, h * 0.55 - 0.8, 1.0, 0.5, "stone")
	m.tint = upper
	m.flood = Vector2(0.08, 0.28)
	m.prism(p, h * 0.55, h + 0.4, "wfc_glass", "roof")
	m.tint = granite
	m.flood = Vector2(0.55, 0.45)
	m.cornice(p, h - 1.2, 1.6, 0.85, "stone")
	m.flood = Vector2.ZERO

## Glowing attic gallery strip right under each copper crown.
static func _wfc_gallery(m: M, p: PackedVector2Array, y0: float, y1: float) -> void:
	if m.lod == 2:
		return
	for i in p.size():
		var a := p[i]
		var b := p[(i + 1) % p.size()]
		var n := M.out_normal(p, i)
		var o := Vector3(n.x, 0, n.y) * 0.08
		m.gq(Vector3(a.x, y0, a.y) + o, Vector3(b.x, y0, b.y) + o, Vector3(b.x, y1, b.y) + o, Vector3(a.x, y1, a.y) + o, Vector3(n.x, 0, n.y), WARM, 1.55)

## 1 World Financial Center (200 Liberty St): stepped granite shaft + iconic truncated square copper-green pyramid.
static func wfc_1(m: M) -> void:
	var raw := PackedVector2Array([
		Vector2(21.6, -39.8), Vector2(8.6, -43.4), Vector2(10.9, -59.9), Vector2(1.5, -72.9),
		Vector2(-14.4, -75.1), Vector2(-27.2, -65.6), Vector2(-29.5, -49.7), Vector2(-18.8, -36.7),
		Vector2(-18.8, -25.6), Vector2(-29.3, -25.6), Vector2(-29.4, 35.7), Vector2(-24.9, 35.7),
		Vector2(-25.0, 61.9), Vector2(-14.7, 61.9), Vector2(-14.7, 59.4), Vector2(2.2, 61.9),
		Vector2(17.6, 59.5), Vector2(17.6, 61.8), Vector2(28.0, 61.8), Vector2(28.1, 35.9),
		Vector2(32.4, 35.9), Vector2(34.6, -1.0), Vector2(32.4, -4.3), Vector2(32.5, -25.8), Vector2(21.6, -25.8),
	])
	_wfc_shaft(m, raw, 175.1)
	var cx := 1.5
	var cz := 12.0
	var base := M.cham(46.0, 46.0, 4.0, cx, cz)
	m.tint = Color(0.76, 0.68, 0.60)
	m.flood = Vector2(0.70, 0.55)
	m.prism(base, 175.3, 179.0, "stone", "stone")
	_wfc_gallery(m, base, 176.2, 178.0)
	# Truncated copper-green pyramid (flat-topped mastaba crown).
	m.tint = Color(0.36, 0.58, 0.49)
	m.flood = Vector2(1.15, 0.85)
	var top := M.cham(22.0, 22.0, 2.2, cx, cz)
	m.frustum(base, 179.0, top, 193.5, "wfc_copper", "wfc_copper")
	m.cornice(top, 192.8, 0.9, 0.6, "wfc_copper")
	m.pt(Vector3(cx, 194.2, cz), 1.4, WARM, 9.0)
	m.beacon(Vector3(cx, 195.2, cz), 0.65)

## 2 World Financial Center (225 Liberty St): granite-and-glass tower + iconic ribbed copper-green dome.
static func wfc_2(m: M) -> void:
	var raw := PackedVector2Array([
		Vector2(23.3, -59.8), Vector2(14.4, -59.9), Vector2(8.7, -51.1), Vector2(-61.7, -50.6),
		Vector2(-70.9, -12.7), Vector2(-50.1, -7.9), Vector2(-49.2, 21.1), Vector2(-21.5, 20.8),
		Vector2(-20.4, 23.3), Vector2(-11.0, 25.2), Vector2(3.6, 20.5), Vector2(3.9, 50.7),
		Vector2(17.6, 52.6), Vector2(15.3, 69.8), Vector2(24.6, 82.9), Vector2(40.2, 85.0),
		Vector2(52.9, 75.6), Vector2(55.4, 59.9), Vector2(44.3, 46.7), Vector2(44.0, 18.0),
		Vector2(36.9, 15.0), Vector2(36.7, -2.8), Vector2(46.2, -2.9), Vector2(45.9, -35.4),
		Vector2(38.1, -35.4), Vector2(38.2, -31.2), Vector2(29.3, -34.2), Vector2(29.1, -54.0),
	])
	_wfc_shaft(m, raw, 197.2)
	var cx := 12.0
	var cz := 2.0
	var base := M.cham(48.0, 48.0, 5.0, cx, cz)
	m.tint = Color(0.76, 0.68, 0.60)
	m.flood = Vector2(0.75, 0.60)
	m.prism(base, 197.4, 201.5, "stone", "stone")
	_wfc_gallery(m, base, 198.4, 200.4)
	# Iconic ribbed copper-green dome with standing seams and glowing lantern oculus.
	m.tint = Color(0.36, 0.60, 0.50)
	m.flood = Vector2(1.25, 0.90)
	var prof := PackedVector2Array()
	var k := 10 if m.lod == 0 else (6 if m.lod == 1 else 4)
	for i in k + 1:
		var a := PI * 0.5 * float(i) / k
		prof.append(Vector2(maxf(cos(a) * 21.5, 0.25), 201.5 + sin(a) * 19.5))
	m.lathe(prof, 24 if m.lod == 0 else (16 if m.lod == 1 else 10), "wfc_copper", cx, cz, true)
	if m.lod < 2:
		m.tint = Color(0.28, 0.48, 0.40)
		for i in 12:
			var a := TAU * i / 12.0
			for j in k:
				var u := PI * 0.5 * float(j) / k
				var v := PI * 0.5 * float(j + 1) / k
				m.bar(Vector3(cx + cos(a) * cos(u) * 21.7, 201.5 + sin(u) * 19.5, cz + sin(a) * cos(u) * 21.7),
					Vector3(cx + cos(a) * cos(v) * 21.7, 201.5 + sin(v) * 19.5, cz + sin(a) * cos(v) * 21.7), 0.35, "wfc_copper")
	m.tint = Color(0.42, 0.64, 0.54)
	m.lathe(PackedVector2Array([Vector2(3.0, 220.6), Vector2(2.6, 222.4), Vector2(0.2, 225.0)]), 10, "wfc_copper", cx, cz, false)
	m.pt(Vector3(cx, 221.8, cz), 1.6, WARM, 11.0)
	m.beacon(Vector3(cx, 225.8, cz), 0.75)

## 3 World Financial Center (200 Vesey St): tallest WFC tower, crowned by its iconic steep pointed copper-green pyramid.
static func wfc_3(m: M) -> void:
	var raw := PackedVector2Array([
		Vector2(-34.9, -42.4), Vector2(-34.9, -38.9), Vector2(-38.9, -38.9), Vector2(-44.4, -32.9),
		Vector2(-44.4, -24.7), Vector2(-40.3, -19.3), Vector2(-35.4, -19.3), Vector2(-35.3, 39.2),
		Vector2(-6.9, 39.2), Vector2(-6.9, 42.0), Vector2(6.5, 42.0), Vector2(6.5, 45.0),
		Vector2(33.0, 42.9), Vector2(37.7, 35.1), Vector2(33.5, 15.6), Vector2(40.5, 12.2),
		Vector2(44.5, 6.6), Vector2(40.2, -11.6), Vector2(35.0, -13.8), Vector2(29.1, -40.4),
	])
	_wfc_shaft(m, raw, 225.4)
	var base := M.cham(50.0, 50.0, 4.5)
	m.tint = Color(0.76, 0.68, 0.60)
	m.flood = Vector2(0.80, 0.65)
	m.prism(base, 225.6, 230.0, "stone", "stone")
	_wfc_gallery(m, base, 226.8, 228.8)
	# Steep four-sided pointed copper-green pyramid with corner ribs & warm attic dormer glow.
	m.tint = Color(0.34, 0.58, 0.48)
	m.flood = Vector2(1.30, 0.95)
	m.loft([M.ring(M.cham(48.0, 48.0, 4.0), 230.0), M.ring(M.cham(26.0, 26.0, 2.2), 242.5), M.ring(M.cham(2.6, 2.6, 0.4), 254.0)], "wfc_copper")
	m.cap(M.cham(2.6, 2.6, 0.4), 254.0, "wfc_copper")
	if m.lod < 2:
		for a in 4:
			m.xf = Transform3D(Basis(Vector3.UP, TAU * a / 4), Vector3.ZERO)
			for i in 3:
				var x := (i - 1.0) * 8.0
				m.gq(Vector3(x - 1.1, 233.5, 20.6), Vector3(x + 1.1, 233.5, 20.6), Vector3(x + 0.9, 236.5, 17.8), Vector3(x - 0.9, 236.5, 17.8), Vector3(0, 0.65, 0.76).normalized(), WARM, 1.9)
		m.xf = Transform3D.IDENTITY
	m.pt(Vector3(0, 254.4, 0), 1.5, WARM, 10.5)
	m.beacon(Vector3(0, 255.6, 0), 0.8)

## 4 World Financial Center (250 Vesey St): stepped granite shaft + iconic five-tier stepped copper-green ziggurat.
static func wfc_4(m: M) -> void:
	var raw := PackedVector2Array([
		Vector2(16.1, -43.7), Vector2(-53.1, -45.3), Vector2(-55.8, 38.8), Vector2(55.7, 38.7),
		Vector2(55.7, 42.4), Vector2(60.7, 42.4), Vector2(60.6, -18.6), Vector2(55.8, -18.6),
		Vector2(51.6, -24.0), Vector2(51.6, -29.1), Vector2(24.8, -28.9), Vector2(24.8, -32.4),
		Vector2(18.9, -38.5), Vector2(16.1, -38.5),
	])
	_wfc_shaft(m, raw, 152.7)
	var cx := 2.0
	var cz := -2.0
	var base := M.cham(48.0, 48.0, 3.8, cx, cz)
	m.tint = Color(0.76, 0.68, 0.60)
	m.flood = Vector2(0.70, 0.55)
	m.prism(base, 152.9, 156.2, "stone", "stone")
	_wfc_gallery(m, base, 153.8, 155.4)
	# Iconic stepped copper-green ziggurat (5 terraced steps climbing to the summit).
	var tiers := [[46.0, 156.2, 159.4], [38.0, 159.4, 162.6], [30.0, 162.6, 165.8], [22.0, 165.8, 169.0], [14.0, 169.0, 172.2]]
	for i in tiers.size():
		var t: Array = tiers[i]
		m.tint = Color(0.35, 0.58, 0.49).lerp(Color(0.42, 0.65, 0.55), float(i) / 4.0)
		m.flood = Vector2(1.10 + 0.08 * i, 0.90 + 0.08 * i)
		var p := M.cham(t[0], t[0], float(t[0]) * 0.08, cx, cz)
		m.prism(p, t[1], t[2], "wfc_copper", "wfc_copper")
		if m.lod < 2 and i < 4:
			m.cornice(p, float(t[2]) - 0.45, 0.5, 0.45, "wfc_copper")
	m.pt(Vector3(cx, 173.0, cz), 1.3, WARM, 9.0)
	m.beacon(Vector3(cx, 174.2, cz), 0.65)
