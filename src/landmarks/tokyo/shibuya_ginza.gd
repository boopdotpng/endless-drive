extends RefCounted
## Shibuya crossing and Ginza corners. Signs carry invented names only.
const M := preload("res://src/landmarks/tokyo/tk_mesh.gd")
const S := preload("res://src/landmarks/tokyo/shinjuku.gd")
const RED := Color(1.0, 0.06, 0.05)
const PINK := Color(1.0, 0.18, 0.55)
const BLUE := Color(0.15, 0.55, 1.0)
const WHITE := Color(1.0, 0.95, 0.86)
const AMBER := Color(1.0, 0.68, 0.22)

## Glass tower whose skin breaks into slanted facets; the roof deck has a lit rail.
static func scramble(m: M) -> void:
	m.tint = Color(0.50, 0.56, 0.60)
	m.prism(M.rect(69, 59), -2, 12, "lobby", "")
	m.prism(M.rect(69, 59), 12, 62, "glass_v", "roof")
	var a := M.cham(62, 54, 3)
	var b := M.cham(58, 50, 11)
	var c := M.cham(60, 52, 4)
	m.flood = Vector2(0.08, 0.38)
	m.loft([M.ring(a, 62), M.ring(b, 120), M.ring(c, 176), M.ring(M.cham(57, 49, 9), 229)], "glass")
	m.cap(M.cham(57, 49, 9), 227.5, "roof")
	m.flood = Vector2(0.45, 0.45)
	m.prism(M.rect(26, 20), 227.5, 232, "louver")
	S.corner_beacons(m, 26, 22, 229)
	if m.lod < 2:
		for i in 8:
			var p := M.cham(57, 49, 9)
			var q := (i + 1) % 8
			var n := M.out_normal(p, i)
			m.gline(Vector3(p[i].x, 229.2, p[i].y) + Vector3(n.x, 0, n.y) * 0.1, Vector3(p[q].x, 229.2, p[q].y) + Vector3(n.x, 0, n.y) * 0.1, 0.40, Vector3(n.x, 0, n.y), Color(0.86, 0.94, 1.0), 2.8)
		m.screen(Vector3(-14, 16, -29.8), Vector3(-30, 16, -29.8), Vector3(-30, 40, -29.8), Vector3(-14, 40, -29.8), Vector3(0, 0, -1))

## Fashion building on the fork: two street wings meeting in a tall silver cylinder with the name on it.
static func corner_cylinder(m: M) -> void:
	m.tint = Color(0.72, 0.72, 0.72)
	m.flood = Vector2(0.25, 0.10)
	var p := PackedVector2Array([Vector2(-22, 29), Vector2(-4, 31), Vector2(2, 29), Vector2(22, 2), Vector2(-9, -28), Vector2(-20, -28), Vector2(-22, 2)])
	m.prism(p, -1.5, 5.2, "shop", "")
	m.prism(p, 5.2, 33.6, "titanium", "roof")
	m.cornice(p, 5.0, 0.6, 1.5, "metal")
	var c := Vector2(-13.5, -25.5)
	var n: int = [32, 20, 10][m.lod]
	m.lathe(PackedVector2Array([Vector2(8.0, -1), Vector2(8.0, 4.6)]), n, "lobby", c.x, c.y)
	m.tint = Color(0.84, 0.85, 0.87)
	m.flood = Vector2(0.55, 0.35)
	m.lathe(PackedVector2Array([Vector2(8.4, 4.6), Vector2(8.4, 44.0), Vector2(7.9, 45.0), Vector2(7.9, 45.0), Vector2(0, 45.2)]), n, "titanium", c.x, c.y)
	if m.lod < 2:
		for y: float in [11.0, 17.0, 23.0, 29.0]:
			m.lathe(PackedVector2Array([Vector2(8.6, y), Vector2(8.6, y + 0.35)]), n, "metal", c.x, c.y)
	# Curved red name band, readable from the crossing.
	arc_text(m, "七番館", Vector3(c.x, 38.6, c.y), 8.75, 3.9, RED, 5.0)
	arc_text(m, "LUNA 7", Vector3(c.x, 32.6, c.y), 8.75, 2.4, WHITE, 3.0)
	for y: float in [35.4, 42.2]:
		ring(m, Vector3(c.x, y, c.y), 8.7, RED, 4.0)
	# Tall poster boxes and screens on the two street sides.
	for t: Array in [[Vector2(-9, -28), Vector2(22, 2), 0], [Vector2(-22, 2), Vector2(-20, -28), 1]]:
		var a: Vector2 = t[0]
		var b: Vector2 = t[1]
		var d := (b - a).normalized()
		var nn := Vector2(d.y, -d.x)
		if nn.dot((a + b) / 2) < 0:
			nn = -nn
		var n3 := Vector3(nn.x, 0, nn.y)
		var r := Vector3.UP.cross(n3)
		for i in 3:
			var q := a.lerp(b, 0.30 + 0.24 * i)
			var ctr := Vector3(q.x, 19.0, q.y) + n3 * 0.5
			if i == 0 and t[2] == 0:
				m.screen(ctr - r * 3.4 - Vector3.UP * 7, ctr + r * 3.4 - Vector3.UP * 7, ctr + r * 3.4 + Vector3.UP * 7, ctr - r * 3.4 + Vector3.UP * 7, n3)
			else:
				m.sign_box(["夏物語", "新作", "春の服"][i], ctr, r, 5.6, 15, n3, [Color(1.0, 0.86, 0.9), Color(0.3, 0.75, 1.0), Color(1.0, 0.85, 0.3)][i], 0.9, [PINK * 0.6, Color(0.02, 0.05, 0.3), RED * 0.7][i], 0.5, true)
	m.beacon(Vector3(c.x, 46.5, c.y), 0.4)

static func ring(m: M, c: Vector3, r: float, col: Color, e: float) -> void:
	var n: int = [28, 16, 8][m.lod]
	for i in n:
		var a := TAU * i / n
		var b := TAU * (i + 1) / n
		var d := Vector3(sin((a + b) / 2), 0, -cos((a + b) / 2))
		m.gline(c + Vector3(sin(a), 0, -cos(a)) * r, c + Vector3(sin(b), 0, -cos(b)) * r, 0.22, d, col, e)

## Lettering bent round a cylinder, centred on -Z.
static func arc_text(m: M, t: String, c: Vector3, r: float, size: float, col: Color, e: float) -> void:
	if m.lod == 2:
		for i in 5:
			var a := (i - 2) * 0.35
			var d := Vector3(sin(a), 0, -cos(a))
			var s := Vector3.UP.cross(d) * r * 0.17
			m.gq(c + d * r - s - Vector3.UP * size * 0.4, c + d * r + s - Vector3.UP * size * 0.4, c + d * r + s + Vector3.UP * size * 0.4, c + d * r - s + Vector3.UP * size * 0.4, d, col, e * 0.3)
		return
	var step := size * (1.06 if t.unicode_at(0) > 255 else 0.72) / r
	for i in t.length():
		if t[i] == " ":
			continue
		var a := -(i - (t.length() - 1) * 0.5) * step
		var d := Vector3(sin(a), 0, -cos(a))
		m.text(t[i], c + d * r, Vector3.UP.cross(d), size, size * 0.12, d, col, e)

## Curved glass front with the great screen over the crossing. -Z faces it.
static func screen_front(m: M) -> void:
	m.tint = Color(0.45, 0.50, 0.54)
	var front := PackedVector2Array([Vector2(17, -2), Vector2(9, -8.5), Vector2(0, -12), Vector2(-9, -9.5), Vector2(-17, -6)])
	var p := front.duplicate()
	p.append_array(PackedVector2Array([Vector2(-16, 11), Vector2(15, 12)]))
	m.prism(p, -1, 8, "lobby", "")
	m.prism(p, 8, 43, "glass_v", "roof")
	m.prism(M.rect(20, 10, 0, 3), 43, 45.9, "louver")
	# Screen follows the curve: six storeys high, one texture across the four facets.
	var skin := M.grow(p, 0.45)
	for i in 4:
		var a := skin[i]
		var b := skin[i + 1]
		var n := M.out_normal(p, i)
		var o := Vector3.ZERO
		m.quad(m.screens, Vector3(a.x, 12, a.y) + o, Vector3(b.x, 12, b.y) + o, Vector3(b.x, 36, b.y) + o, Vector3(a.x, 36, a.y) + o, [Vector3(n.x, 0, n.y)],
			[Vector2(i / 4.0, 1), Vector2((i + 1) / 4.0, 1), Vector2((i + 1) / 4.0, 0), Vector2(i / 4.0, 0)], [Vector2.ZERO], Color.WHITE)
		m.gline(Vector3(a.x, 37.0, a.y) + o, Vector3(b.x, 37.0, b.y) + o, 0.3, Vector3(n.x, 0, n.y), BLUE, 4.0)
		m.gline(Vector3(a.x, 11.0, a.y) + o, Vector3(b.x, 11.0, b.y) + o, 0.3, Vector3(n.x, 0, n.y), BLUE, 4.0)
	m.sign_box("音楽と映画", Vector3(0, 40.2, -12.4), Vector3.LEFT, 14, 3.4, Vector3(0, 0, -1), Color(0.03, 0.06, 0.25), 0.5, WHITE, 4.0)
	m.sign_box("北口書店", Vector3(0, 9.4, -12.6), Vector3.LEFT, 13, 2.0, Vector3(0, 0, -1), Color(1.0, 0.9, 0.6), 1.2, RED * 0.6, 0.6)

## Second building on the crossing: rooftop billboards, a corner screen and a wall of boards.
static func magnet(m: M) -> void:
	m.tint = Color(0.66, 0.66, 0.66)
	var p := PackedVector2Array([Vector2(-4, -30), Vector2(-12, 21), Vector2(-5, 30), Vector2(12, 30), Vector2(12, -23), Vector2(2, -24), Vector2(4, -29)])
	m.prism(p, -1, 5, "shop", "")
	m.prism(p, 5, 34.2, "dept", "roof")
	m.cornice(p, 4.8, 0.7, 1.4, "metal")
	for f: Array in [[Vector2(-12, 21), Vector2(-5, 30), 9.0, 26.0, true], [Vector2(-8, -4.5), Vector2(-11.7, 18.5), 10.0, 27.0, true], [Vector2(-4, 30), Vector2(11, 30), 9.0, 28.0, false]]:
		var a: Vector2 = f[0]
		var b: Vector2 = f[1]
		var d := (b - a).normalized()
		var nn := Vector2(d.y, -d.x)
		if nn.dot((a + b) / 2) < 0:
			nn = -nn
		var n := Vector3(nn.x, 0, nn.y)
		var r := Vector3.UP.cross(n)
		var c := Vector3((a.x + b.x) / 2, (f[2] + f[3]) / 2, (a.y + b.y) / 2) + n * 0.6
		var hw := a.distance_to(b) * 0.46
		var hh: float = (f[3] - f[2]) / 2
		if f[4]:
			m.screen(c - r * hw - Vector3.UP * hh, c + r * hw - Vector3.UP * hh, c + r * hw + Vector3.UP * hh, c - r * hw + Vector3.UP * hh, n)
		else:
			for i in 3:
				m.sign_box(["珈琲", "旅行", "冷麦酒"][i], c + Vector3.UP * (6.2 - 6.2 * i), r, hw * 2, 5.6, n, [Color(1.0, 0.85, 0.3), Color(0.15, 0.4, 1.0), Color(0.95, 0.12, 0.08)][i], 1.1, [Color(0.3, 0.05, 0.0), WHITE, WHITE][i], [0.4, 2.2, 2.2][i])
	# Roof frame with a long tube sign on the crossing side.
	var n2 := Vector3(-0.99, 0, -0.155)
	m.sign_box("渋谷の夜 ひかり電機", Vector3(-7.5, 39.0, 2) , Vector3.UP.cross(n2), 34, 6.5, n2, Color(0.03, 0.02, 0.05), 0.4, PINK, 5.0, false, false, 0.6)
	m.sign_box("ひかり", Vector3(3.5, 38.6, 29.0), Vector3.RIGHT, 14, 6.0, Vector3(0, 0, 1), Color(0.02, 0.03, 0.08), 0.4, BLUE, 5.0, false, false, 0.6, 0.0, 4.0)

## Ginza corner house of 1932: granite, a rounded corner of tall windows and a clock turret on the roof. Corner at (+x, +z).
static func clock_corner(m: M) -> void:
	m.tint = Color(0.72, 0.65, 0.53)
	m.flood = Vector2(0.55, 0.22)
	var p := PackedVector2Array([Vector2(-16.5, -14), Vector2(16.5, -14), Vector2(16.5, 4)])
	var k := 8 if m.lod == 0 else 4
	for i in range(1, k + 1):
		var a := PI / 2 * i / k
		p.append(Vector2(6.5 + cos(a) * 10.0, 4 + sin(a) * 10.0))
	p.append(Vector2(-16.5, 14))
	m.prism(p, -1, 0.9, "block", "")
	m.prism(p, 0.9, 6.2, "block", "")
	m.prism(p, 6.2, 24.6, "wako", "")
	m.flood = Vector2(0.4, 0.4)
	m.prism(p, 24.6, 28.0, "stone", "roof")
	m.cornice(p, 6.0, 0.7, 0.6)
	m.cornice(p, 23.6, 1.1, 1.1)
	m.cornice(p, 27.4, 0.6, 0.4)
	if m.lod < 2:
		# Arched shop windows with warm light behind them.
		for e: Array in [[Vector2(16.5, -14), Vector2(16.5, 4), 4], [Vector2(-16.5, 14), Vector2(6.5, 14), 5]]:
			for i in int(e[2]):
				var q: Vector2 = (e[0] as Vector2).lerp(e[1], (i + 0.5) / e[2])
				var n := Vector3(1, 0, 0) if e[0].x > 0 else Vector3(0, 0, 1)
				m.arch_window(Vector3(q.x, 0.9, q.y), Vector3.UP.cross(n), 3.1, 4.5, Color(1.0, 0.66, 0.30), 0.85, 0.35)
		for i in 3:
			var a := PI / 2 * (i + 0.5) / 3
			var n := Vector3(cos(a), 0, sin(a))
			m.arch_window(Vector3(6.5, 0.9, 4) + n * 10.15, Vector3.UP.cross(n), 3.4, 4.7, Color(1.0, 0.68, 0.34), 1.1, 0.35)
			# Giant order between the corner windows.
		for i in 4:
			var a := PI / 2 * i / 3
			m.column(Vector2(6.5 + cos(a) * 10.4, 4 + sin(a) * 10.4), 6.8, 23.6, 0.55, 8)
	# Turret stands square to the crossing, a dial on every side.
	var c := Vector2(9.0, 6.5)
	var keep := m.xf
	m.xf = keep * Transform3D(Basis(Vector3.UP, PI / 4), Vector3(c.x, 0, c.y))
	m.tint = Color(0.74, 0.67, 0.55)
	m.flood = Vector2(0.82, 0.72)
	m.prism(M.rect(7.4, 7.4), 28, 29.6, "stone", "stone")
	m.prism(M.notch(5.8, 5.8, 0.6, 0.6), 29.6, 36.4, "stone", "stone")
	m.cornice(M.rect(5.8, 5.8), 36.0, 0.6, 0.5)
	m.lathe(PackedVector2Array([Vector2(2.9, 36.6), Vector2(2.6, 38.0), Vector2(1.5, 39.0), Vector2(0.5, 39.5)]), 12 if m.lod < 2 else 6, "stone")
	m.bar(Vector3(0, 39.4, 0), Vector3(0, 42.5, 0), 0.16, "metal")
	for n: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		S.clock(m, n * 2.95 + Vector3.UP * 33.2, n, 1.75, Color(1.0, 0.95, 0.80), 2.0)
	m.xf = keep

## Corner building wrapped in tube signs, a glowing globe on the roof. Rounded corner at (-x, -z).
static func sukiyabashi(m: M) -> void:
	m.tint = Color(0.60, 0.60, 0.60)
	var p := PackedVector2Array([Vector2(10, -17), Vector2(10, 17), Vector2(-10, 17), Vector2(-10, -9)])
	var k := 6 if m.lod == 0 else 3
	for i in range(1, k + 1):
		var a := PI / 2 * i / k
		p.append(Vector2(-2 - cos(a) * 8.0, -9 - sin(a) * 8.0))
	m.prism(p, -1, 5, "shop", "")
	m.prism(p, 5, 31, "zakkyo", "roof")
	var band: Array[Color] = [RED, BLUE, AMBER, PINK, Color(0.2, 1.0, 0.5)]
	# Horizontal tubes race round the corner, floor by floor.
	for r in (11 if m.lod == 0 else 5):
		var y := 7.0 + r * (2.1 if m.lod == 0 else 4.6)
		for i in range(2, p.size() - 1):
			var n := M.out_normal(p, i)
			var o := Vector3(n.x, 0, n.y) * 0.35
			m.gline(Vector3(p[i].x, y, p[i].y) + o, Vector3(p[i + 1].x, y, p[i + 1].y) + o, 0.16, Vector3(n.x, 0, n.y), band[r % 5], 3.6, 3.0, r * 0.12 + i * 0.1)
	var n3 := Vector3(-0.7071, 0, -0.7071)
	m.sign_box("みゆき堂", Vector3(-8.6, 19, -15.6), Vector3.UP.cross(n3), 3.6, 17, n3, Color(0.95, 0.06, 0.05), 1.0, WHITE, 4.0, true)
	m.sign_box("洋菓子", Vector3(-10.5, 22, 5), Vector3.UP.cross(Vector3.LEFT), 15, 6, Vector3.LEFT, Color(1.0, 0.92, 0.8), 1.1, RED * 0.7, 0.5)
	m.sign_box("銀座の時計", Vector3(-10.5, 13, 5), Vector3.UP.cross(Vector3.LEFT), 15, 3.4, Vector3.LEFT, Color(0.03, 0.03, 0.08), 0.4, BLUE, 4.5)
	# Globe on a lattice stand.
	var c := Vector3(-2, 38.5, -9)
	m.tint = Color(0.4, 0.4, 0.4)
	for i in 4:
		var a := TAU * (i + 0.5) / 4
		m.bar(Vector3(c.x + cos(a) * 3.5, 31, c.z + sin(a) * 3.5), Vector3(c.x + cos(a) * 1.2, 34.4, c.z + sin(a) * 1.2), 0.3)
	m.tint = Color(0.10, 0.14, 0.30)
	var prof := PackedVector2Array()
	for i in 9:
		var a := -PI / 2 + PI * i / 8
		prof.append(Vector2(cos(a) * 4.2, c.y + sin(a) * 4.2))
	m.lathe(prof, [18, 12, 8][m.lod], "metal", c.x, c.z)
	for i in ([-2, -1, 0, 1, 2] if m.lod < 2 else [0]):
		var a: float = i * PI / 6
		ring(m, c + Vector3.UP * sin(a) * 4.3, cos(a) * 4.3, BLUE, 4.0)
	if m.lod < 2:
		for i in 8:
			var last := Vector3.ZERO
			for j in 9:
				var a := -PI / 2 + PI * j / 8
				var d := Vector3(cos(a) * sin(TAU * i / 8), sin(a), cos(a) * cos(TAU * i / 8))
				if j > 0:
					m.gline(last, c + d * 4.32, 0.12, d, BLUE, 3.5)
				last = c + d * 4.32

## Tiled hip-and-gable roof over a rectangle; gable ends at +-x.
static func temple_roof(m: M, cx: float, cz: float, w: float, d: float, y: float, h: float, over := 2.4) -> void:
	var hx := w / 2 + over
	var hz := d / 2 + over
	var k: int = [7, 4, 2][m.lod]
	var keep := m.tint
	m.tint = Color(0.20, 0.21, 0.23)
	var gx := hx - minf(hz * 0.55, hx * 0.6)
	for sg: float in [-1.0, 1.0]:
		for i in k:
			var t0 := float(i) / k
			var t1 := float(i + 1) / k
			var za := hz * (1.0 - t0)
			var zb := hz * (1.0 - t1)
			var ya := y + h * pow(t0, 1.45)
			var yb := y + h * pow(t1, 1.45)
			var xa := maxf(hx - (hx - gx) * t0 / 0.5, gx)
			var xb := maxf(hx - (hx - gx) * t1 / 0.5, gx)
			var n := Vector3(0, zb - za, yb - ya)
			n = Vector3(0, absf(n.y), sg * absf(n.z)).normalized()
			m.bq(Vector3(cx - xa, ya, cz + sg * za), Vector3(cx + xa, ya, cz + sg * za), Vector3(cx + xb, yb, cz + sg * zb), Vector3(cx - xb, yb, cz + sg * zb), n, "tiles")
			if t0 < 0.5:
				var n2 := Vector3(sg * absf(yb - ya), absf(xa - xb), 0).normalized()
				m.quad(m.body, Vector3(cx + sg * xa, ya, cz - za), Vector3(cx + sg * xa, ya, cz + za), Vector3(cx + sg * xb, yb, cz + zb), Vector3(cx + sg * xb, yb, cz - zb), [n2],
					[Vector2(-za, 0), Vector2(za, 0), Vector2(zb, 1), Vector2(-zb, 1)], [Vector2(m.style("tiles"), m.flood.y)], m._col())
		# Gable triangle and the soffit.
		m.tint = Color(0.86, 0.83, 0.76)
		var ym := y + h * pow(0.5, 1.45)
		m.bq(Vector3(cx + sg * (gx - 0.6), ym, cz - hz * 0.5), Vector3(cx + sg * (gx - 0.6), ym, cz + hz * 0.5), Vector3(cx + sg * (gx - 0.6), y + h, cz), Vector3(cx + sg * (gx - 0.6), y + h, cz), Vector3(sg, 0, 0), "plaster")
		m.tint = Color(0.20, 0.21, 0.23)
	m.tint = Color(0.55, 0.50, 0.42)
	m.bq(Vector3(cx - hx, y, cz - hz), Vector3(cx + hx, y, cz - hz), Vector3(cx + hx, y, cz + hz), Vector3(cx - hx, y, cz + hz), Vector3.DOWN, "timber")
	m.tint = Color(0.24, 0.25, 0.27)
	m.box(Vector3(cx, y + h + 0.3, cz), Vector3(gx * 2, 1.0, 0.9), "tiles")
	if m.lod < 2:
		for sg: float in [-1.0, 1.0]:
			m.box(Vector3(cx + sg * gx, y + h + 0.9, cz), Vector3(0.6, 1.7, 0.8), "metal")
	m.tint = keep

## Undulating gable over an entrance, facing -Z.
static func karahafu(m: M, cx: float, z: float, w: float, y: float, h: float, depth: float) -> void:
	var k := 14 if m.lod == 0 else 6
	var last := Vector2.ZERO
	for i in k + 1:
		var t := -1.0 + 2.0 * i / k
		var p := Vector2(cx + t * w / 2, y + h * (0.5 + 0.5 * cos(t * PI)) + 0.35 * h * pow(absf(t), 6.0))
		if i > 0:
			var n := Vector3(-(p.y - last.y), p.x - last.x, 0).normalized()
			m.tint = Color(0.20, 0.21, 0.23)
			m.bq(Vector3(last.x, last.y + 0.6, z - depth), Vector3(p.x, p.y + 0.6, z - depth), Vector3(p.x, p.y + 0.6, z), Vector3(last.x, last.y + 0.6, z), n, "tiles")
			m.tint = Color(0.80, 0.64, 0.30)
			m.bq(Vector3(last.x, last.y - 0.1, z - depth), Vector3(p.x, p.y - 0.1, z - depth), Vector3(p.x, p.y + 0.6, z - depth), Vector3(last.x, last.y + 0.6, z - depth), Vector3(0, 0, -1), "plaster")
			m.tint = Color(0.88, 0.85, 0.78)
			m.bq(Vector3(last.x, y - 0.2, z - depth + 0.4), Vector3(p.x, y - 0.2, z - depth + 0.4), Vector3(p.x, p.y - 0.1, z - depth + 0.4), Vector3(last.x, last.y - 0.1, z - depth + 0.4), Vector3(0, 0, -1), "plaster")
		last = p

## Kabuki theatre: white Momoyama front with three gables and red lanterns; the office tower stands behind.
static func kabuki(m: M) -> void:
	m.tint = Color(0.90, 0.87, 0.80)
	m.flood = Vector2(0.38, 0.20)
	m.prism(M.rect(78, 46, 0, -11), -1, 15.0, "plaster", "roof")
	m.prism(M.rect(50, 36, 0, -9), 15.0, 21.0, "plaster", "roof")
	var fz := -34.0
	if m.lod < 2:
		# Timber frame, lattice windows, stone foot.
		m.tint = Color(0.35, 0.22, 0.14)
		for i in 17:
			var x := -38.6 + i * 4.825
			m.box(Vector3(x, 7.0, fz - 0.15), Vector3(0.5, 16, 0.5), "timber")
		for y: float in [5.2, 9.4, 14.2]:
			m.box(Vector3(0, y, fz - 0.15), Vector3(77.6, 0.5, 0.45), "timber")
		for i in 16:
			var x := -36.2 + i * 4.825
			if absf(x) > 10.0:
				m.gq(Vector3(x - 1.7, 6.0, fz - 0.1), Vector3(x + 1.7, 6.0, fz - 0.1), Vector3(x + 1.7, 8.6, fz - 0.1), Vector3(x - 1.7, 8.6, fz - 0.1), Vector3(0, 0, -1), Color(1.0, 0.74, 0.40), 0.9)
			if m.lod == 0 and absf(x) > 10.0:
				for q in 5:
					m.box(Vector3(x - 1.4 + q * 0.7, 7.3, fz - 0.2), Vector3(0.16, 2.6, 0.12), "timber")
		m.tint = Color(0.90, 0.87, 0.80)
	temple_roof(m, 0, -9, 52, 38, 21.0, 8.2)
	temple_roof(m, -28, -24, 22, 20, 15.0, 6.2, 1.8)
	temple_roof(m, 28, -24, 22, 20, 15.0, 6.2, 1.8)
	# Porch under the curved gable.
	m.tint = Color(0.90, 0.87, 0.80)
	m.prism(M.rect(19, 5, 0, -36.5), 8.4, 9.6, "plaster", "plaster", true)
	karahafu(m, 0, -34, 21, 9.8, 4.4, 6.0)
	m.tint = Color(0.50, 0.08, 0.06)
	for x: float in [-8.6, -3.0, 3.0, 8.6]:
		m.column(Vector2(x, -38.4), -0.5, 8.4, 0.45, 8, "steelwork")
	m.gq(Vector3(-9, 0, fz - 0.1), Vector3(9, 0, fz - 0.1), Vector3(9, 5.2, fz - 0.1), Vector3(-9, 5.2, fz - 0.1), Vector3(0, 0, -1), Color(1.0, 0.78, 0.45), 1.5)
	# Lantern rows, banners and the painted programme boards.
	var n: int = [26, 13, 6][m.lod]
	for r in 2:
		for i in n:
			var c := Vector3(-34 + 68.0 * i / (n - 1), 10.6 + r * 1.7, fz - 0.9)
			if absf(c.x) < 10.8:
				continue
			if m.lod == 0:
				var q := M.ngon(6, 0.42, c.x, c.z)
				for j in 6:
					var on := M.out_normal(q, j)
					m.gq(Vector3(q[j].x, c.y - 0.6, q[j].y), Vector3(q[(j + 1) % 6].x, c.y - 0.6, q[(j + 1) % 6].y), Vector3(q[(j + 1) % 6].x, c.y + 0.6, q[(j + 1) % 6].y), Vector3(q[j].x, c.y + 0.6, q[j].y), Vector3(on.x, 0, on.y), Color(1.0, 0.10, 0.03), 1.3)
			else:
				m.pt(c, 0.5, Color(1.0, 0.25, 0.12), 3.0)
	if m.lod < 2:
		for i in 6:
			var x := -31.0 + i * 12.4
			if absf(x) > 11.0:
				m.sign_box(["春", "夢", "花", "月", "雪", "松"][i], Vector3(x, 3.2, fz - 0.5), Vector3.LEFT, 6.4, 3.4, Vector3(0, 0, -1), Color(1.0, 0.88, 0.62), 1.1, Color(0.35, 0.05, 0.05), 0.4)
		m.sign_box("夢舞台", Vector3(0, 12.0, -40.2), Vector3.LEFT, 6.5, 2.0, Vector3(0, 0, -1), Color(0.95, 0.90, 0.75), 1.0, Color(0.1, 0.05, 0.05), 0.2, false, false, 0.2)
	# Office tower: slim lattice-like piers, set well back.
	m.flood = Vector2(0.05, 0.03)
	m.tint = Color(0.78, 0.77, 0.74)
	var p := M.rect(74, 32, 0, 6 + 14)
	m.prism(p, 21, 138, "nomura", "roof")
	m.ribs(p, 21, 138, 3.2, 0.6, 0.6)
	m.prism(M.rect(50, 16, 0, 20), 138, 145, "louver")
	S.corner_beacons(m, 35, 14, 139, 0, 20)
