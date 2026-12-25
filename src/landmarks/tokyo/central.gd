extends RefCounted
## Marunouchi, Nagatacho, the moat, Shiodome and the far shore.
const M := preload("res://src/landmarks/tokyo/tk_mesh.gd")
const S := preload("res://src/landmarks/tokyo/shinjuku.gd")
const G := preload("res://src/landmarks/tokyo/shibuya_ginza.gd")
const BRICK := Color(0.52, 0.24, 0.17)
const CREAM := Color(0.86, 0.82, 0.74)
const SLATE := Color(0.23, 0.24, 0.26)
const WARM := Color(1.0, 0.72, 0.40)

# ------------------------------------------------------------------ Tokyo Station
## Red-brick front, 335 m long, white stone bands, an octagonal dome near each end. -Z faces the plaza.
static func station(m: M) -> void:
	var d := 20.0
	# [centre x, width, depth, wall height, roof height]
	for w: Array in [[0.0, 26.0, 27.0, 17.0, 7.0], [-62.0, 98.0, d, 14.4, 6.6], [62.0, 98.0, d, 14.4, 6.6], [-155.0, 25.0, 24.0, 14.4, 6.6], [155.0, 25.0, 24.0, 14.4, 6.6]]:
		wing(m, w[0], w[1], w[2], w[3], w[4])
	for sg: float in [-1.0, 1.0]:
		dome(m, sg * 127.0)
		wing(m, sg * 40.0, 9.0, 24.0, 17.0, 6.0)
		wing(m, sg * 84.0, 9.0, 24.0, 17.0, 6.0)
	# Imperial entrance: stone porch in the middle.
	m.tint = CREAM
	m.flood = Vector2(0.5, 0.35)
	m.prism(M.rect(15, 6, 0, -15), -0.5, 8.2, "stone", "stone")
	if m.lod < 2:
		m.arch_window(Vector3(0, 0.2, -18.02), Vector3.LEFT, 5.0, 6.4, WARM, 2.0, 0.5)
		for x: float in [-6.4, -4.2, 4.2, 6.4]:
			m.column(Vector2(x, -18.3), 0, 7.6, 0.45, 8)

static func wing(m: M, cx: float, w: float, d: float, h: float, rh: float) -> void:
	var p := M.rect(w, d, cx, 0)
	m.tint = Color(0.60, 0.58, 0.54)
	m.flood = Vector2(0.4, 0.4)
	m.prism(p, -1.5, 1.0, "block", "")
	m.tint = BRICK
	m.flood = Vector2(0.80, 0.30)
	m.prism(p, 1.0, h, "brick", "")
	m.tint = CREAM
	m.flood = Vector2(0.38, 0.38)
	if m.lod < 2:
		# White courses run round the building at sills and lintels.
		for y: float in [1.0, 5.3, 6.0, 9.9, 10.6]:
			m.cornice(p, y, 0.35, 0.12)
		m.cornice(p, h - 0.9, 0.9, 0.7)
		if m.lod == 0:
			for sg: float in [-1.0, 1.0]:
				m.piers(Vector2(cx - w / 2, sg * d / 2), Vector2(cx + w / 2, sg * d / 2), 1.0, h - 0.9, Vector2(0, sg), 12.6, 0.8, 0.3, "stone")
	else:
		for sg: float in [-1.0, 1.0]:
			m.wall(Vector2(cx - w / 2, sg * (d / 2 + 0.2)), Vector2(cx + w / 2, sg * (d / 2 + 0.2)), h - 1.2, h, Vector2(0, sg), "stone")
	# Slate mansard with dormers.
	m.tint = SLATE
	m.flood = Vector2(0.35, 0.12)
	var a := M.rect(w + 0.6, d + 0.6, cx, 0)
	var b := M.rect(w - 5.0, d - 6.5, cx, 0)
	m.frustum(a, h, b, h + rh, "slate", "roof")
	if m.lod == 0:
		var n := maxi(int(w / 8.4), 1)
		for i in n:
			var x := cx + (i - (n - 1) / 2.0) * w / n
			for sg: float in [-1.0, 1.0]:
				m.tint = CREAM
				m.box(Vector3(x, h + 1.9, sg * (d / 2 - 1.5)), Vector3(2.0, 2.4, 2.2), "stone")
				m.gq(Vector3(x - 0.55, h + 1.1, sg * (d / 2 - 0.36)), Vector3(x + 0.55, h + 1.1, sg * (d / 2 - 0.36)), Vector3(x + 0.55, h + 2.7, sg * (d / 2 - 0.36)), Vector3(x - 0.55, h + 2.7, sg * (d / 2 - 0.36)), Vector3(0, 0, sg), WARM, 0.5 if (i * 7 + int(x)) % 3 == 0 else 0.05)

static func dome(m: M, x: float) -> void:
	var p := M.cham(33, 33, 9.6, x, -1)
	m.tint = BRICK
	m.flood = Vector2(0.80, 0.35)
	m.prism(p, -1.5, 16.5, "brick", "roof")
	m.tint = CREAM
	m.flood = Vector2(0.42, 0.42)
	m.cornice(p, 5.4, 0.7, 0.25)
	m.cornice(p, 10.0, 0.5, 0.2)
	m.cornice(p, 15.4, 1.2, 0.9)
	if m.lod < 2:
		for z: float in [-17.55]:
			for q: float in [-4.6, 0.0, 4.6]:
				m.arch_window(Vector3(x + q, 0, z), Vector3.LEFT, 3.4, 5.0, WARM, 1.8, 0.35)
			m.arch_window(Vector3(x, 6.6, z), Vector3.LEFT, 7.0, 7.6, WARM, 0.9, 0.5)
		# Small turrets at the shoulders.
		for q: float in [-1.0, 1.0]:
			m.tint = BRICK
			m.prism(M.ngon(8, 2.3, x + q * 13.8, -15), 16.5, 20.5, "brickwall", "")
			m.tint = SLATE
			m.frustum(M.ngon(8, 2.7, x + q * 13.8, -15), 20.5, M.ngon(8, 0.2, x + q * 13.8, -15), 25.5, "slate")
	# Drum with round-headed lights, then the ribbed octagon.
	m.tint = CREAM
	m.flood = Vector2(0.5, 0.4)
	var dr := M.ngon(8, 12.6, x, -1, 0.5)
	m.prism(dr, 16.5, 20.6, "stone", "")
	m.cornice(dr, 20.0, 0.8, 0.6)
	if m.lod < 2:
		for i in 8:
			var a := dr[i].lerp(dr[(i + 1) % 8], 0.5)
			var n := M.out_normal(dr, i)
			var n3 := Vector3(n.x, 0, n.y)
			m.arch_window(Vector3(a.x, 17.2, a.y), Vector3.UP.cross(n3), 3.0, 2.7, WARM, 0.9, 0.3)
	m.tint = SLATE
	m.flood = Vector2(0.75, 0.25)
	var rings := []
	var k: int = [8, 5, 3][m.lod]
	for i in k + 1:
		var t := float(i) / k
		rings.append(M.ring(M.ngon(8, lerpf(12.9, 2.6, 1.0 - sqrt(maxf(1.0 - pow(t, 1.9), 0.0))), x, -1, 0.5), lerpf(20.8, 31.5, t)))
	m.loft(rings, "slate")
	m.tint = Color(0.45, 0.55, 0.48)
	if m.lod < 2:
		for i in 8:
			for j in k:
				m.bar(rings[j][i], rings[j + 1][i], 0.5, "metal")
	m.flood = Vector2(0.8, 0.8)
	m.prism(M.ngon(8, 2.5, x, -1, 0.5), 31.4, 34.0, "stone", "")
	m.frustum(M.ngon(8, 3.0, x, -1, 0.5), 34.0, M.ngon(8, 0.2, x, -1, 0.5), 38.5, "metal")
	m.bar(Vector3(x, 38.4, -1), Vector3(x, 45.0, -1), 0.22, "metal")

# ------------------------------------------------------------------ Diet
static func diet(m: M) -> void:
	m.tint = Color(0.72, 0.68, 0.60)
	m.flood = Vector2(0.30, 0.12)
	for sg: float in [-1.0, 1.0]:
		# Chambers either side: long wing, projecting end block, raised hall behind.
		m.prism(M.rect(76, 36, sg * 48, -4), -1.5, 18.5, "diet", "roof")
		m.prism(M.rect(20, 46, sg * 93, -4), -1.5, 20.9, "diet", "roof")
		m.prism(M.rect(56, 40, sg * 52, 24), -1.5, 22.0, "block", "roof")
		m.cornice(M.rect(76, 36, sg * 48, -4), 16.6, 1.9, 0.9)
		m.cornice(M.rect(20, 46, sg * 93, -4), 19.0, 1.9, 0.9)
		m.ribs(M.rect(76, 36, sg * 48, -4), 2.0, 16.4, 6.0, 1.3, 0.7)
	m.flood = Vector2(0.38, 0.18)
	m.prism(M.rect(32, 60, 0, -6), -1.5, 24, "diet", "roof")
	m.cornice(M.rect(32, 60, 0, -6), 22.4, 1.6, 0.8)
	# Portico.
	m.prism(M.rect(26, 9, 0, -40.5), 14.5, 18.0, "stone", "stone", true)
	if m.lod < 2:
		for i in 6:
			m.column(Vector2(-11 + i * 4.4, -43.5), 0.5, 14.5, 0.95, 10)
		for i in 5:
			m.box(Vector3(0, 0.25 - i * 0.3, -46.0 - i * 0.7), Vector3(34 + i, 0.5, 8), "block")
		m.gq(Vector3(-10, 1, -36.1), Vector3(10, 1, -36.1), Vector3(10, 11, -36.1), Vector3(-10, 11, -36.1), Vector3(0, 0, -1), WARM, 0.8)
	# Tower: square shaft, colonnaded lantern stage, then the stepped pyramid.
	m.flood = Vector2(0.55, 0.35)
	m.prism(M.rect(24, 23), 24, 36, "diet", "stone")
	m.cornice(M.rect(24, 23), 34.8, 1.2, 0.7)
	m.prism(M.rect(17, 16.5), 36, 46.5, "stone", "stone")
	if m.lod < 2:
		for f in 4:
			var b := Basis(Vector3.UP, f * PI / 2)
			for i in 6:
				var c := b * Vector3(-8.75 + i * 3.5, 0, 9.2)
				m.column(Vector2(c.x, c.z), 36.4, 45.4, 0.7, 8)
			for i in 5:
				var o := b * Vector3(-7 + i * 3.5, 0, 8.6 if f % 2 == 0 else 8.6)
				var n := b * Vector3.BACK
				var r := Vector3.UP.cross(n)
				m.gq(o - r * 0.8 + Vector3.UP * 37.5, o + r * 0.8 + Vector3.UP * 37.5, o + r * 0.8 + Vector3.UP * 44, o - r * 0.8 + Vector3.UP * 44, n, WARM, 0.35)
	m.prism(M.rect(20.4, 20), 45.4, 47.2, "stone", "stone", true)
	var steps: int = [9, 6, 3][m.lod]
	for i in steps:
		var t := float(i) / steps
		m.flood = Vector2(0.62 - 0.25 * t, 0.50 - 0.25 * t)
		var w := lerpf(18.0, 5.4, t)
		m.prism(M.rect(w, w), 47.2 + t * 12.4, 47.2 + (t + 1.0 / steps) * 12.4, "stone", "stone")
	m.prism(M.rect(4.6, 4.6), 59.6, 63.4, "stone", "stone")
	m.frustum(M.rect(5.2, 5.2), 63.4, M.rect(0.4, 0.4), 65.45, "stone")
	m.gq(Vector3(-1.2, 60.4, -2.36), Vector3(1.2, 60.4, -2.36), Vector3(1.2, 62.8, -2.36), Vector3(-1.2, 62.8, -2.36), Vector3(0, 0, -1), WARM, 1.6)
	m.beacon(Vector3(0, 66.2, 0), 0.6)

# ------------------------------------------------------------------ Budokan
static func budokan(m: M) -> void:
	m.tint = Color(0.80, 0.79, 0.74)
	m.flood = Vector2(0.28, 0.12)
	m.prism(M.ngon(8, 46, 0, 0, 0.5), -1.5, 4.0, "block", "stone")
	var body := M.ngon(8, 41, 0, 0, 0.5)
	m.prism(body, 4.0, 17.5, "plaster", "")
	m.ribs(body, 4.0, 17.5, 4.4, 1.0, 1.0, "plaster")
	if m.lod < 2:
		for i in 8:
			var n := M.out_normal(body, i)
			var o := n * 0.12
			for k in 7:
				var a := body[i].lerp(body[(i + 1) % 8], (k + 0.18) / 7.0) + o
				var b := body[i].lerp(body[(i + 1) % 8], (k + 0.82) / 7.0) + o
				m.gq(Vector3(a.x, 5.0, a.y), Vector3(b.x, 5.0, b.y), Vector3(b.x, 9.0, b.y), Vector3(a.x, 9.0, a.y), Vector3(n.x, 0, n.y), WARM, 0.7)
	# The roof: eight slack-curved planes like the skirts of a mountain, tipped with a gilt onion.
	m.tint = Color(0.34, 0.41, 0.38)
	m.flood = Vector2(0.50, 0.12)
	var k: int = [12, 7, 4][m.lod]
	var rings := []
	for i in k + 1:
		var t := float(i) / k
		rings.append(M.ring(M.ngon(8, lerpf(53.5, 5.4, t), 0, 0, 0.5), 16.0 + 18.5 * pow(t, 1.75)))
	m.loft(rings, "slate")
	m.cap(M.ngon(8, 53.5, 0, 0, 0.5), 15.9, "plaster", false)
	if m.lod < 2:
		for i in 8:
			for j in k:
				m.bar(rings[j][i], rings[j + 1][i], 0.9, "metal")
	m.tint = Color(0.78, 0.62, 0.26)
	m.flood = Vector2(0.9, 0.9)
	m.lathe(PackedVector2Array([Vector2(5.6, 34.2), Vector2(5.6, 35.4), Vector2(2.4, 35.8), Vector2(2.0, 36.6), Vector2(3.0, 38.0), Vector2(2.8, 39.4), Vector2(1.1, 40.8), Vector2(0.1, 42.0)]), [18, 10, 6][m.lod], "metal")

# ------------------------------------------------------------------ capsule tower
## Two shafts hung with 140 concrete pods, each with one round window. It stood here from 1972 to 2022.
static func capsules(m: M) -> void:
	m.tint = Color(0.60, 0.59, 0.56)
	m.flood = Vector2(0.10, 0.10)
	m.prism(M.rect(24, 21), -1.5, 8.5, "shop", "stone")
	var i := 0
	for t: Array in [[-5.6, -3.2, 13, 53.0], [6.0, 3.4, 11, 46.0]]:
		var c := Vector2(t[0], t[1])
		m.tint = Color(0.40, 0.33, 0.27)
		m.prism(M.rect(5.2, 5.2, c.x, c.y), 8.5, t[3], "metal", "roof")
		m.frustum(M.rect(5.2, 5.2, c.x, c.y), t[3], M.rect(1.0, 5.2, c.x + 2.0, c.y), t[3] + 3.4, "metal", "metal")
		if m.lod == 2:
			m.tint = Color(0.66, 0.65, 0.61)
			m.prism(M.notch(12.6, 12.6, 3.4, 3.4, c.x, c.y), 10, t[3] - 3, "wako")
			continue
		for f in int(t[2]):
			for q in 6:
				# Pods sit in a pinwheel round the shaft, every other one slipped by a step.
				i += 1
				var y: float = 10.4 + f * 2.9 + [0.0, 1.1, 0.4, 1.6, 0.7, 2.0][q]
				var spec: Array = [[Vector2(-1.35, -4.7), 1], [Vector2(1.35, -4.7), 1], [Vector2(4.7, -0.4), 0], [Vector2(1.35, 4.7), -1], [Vector2(-1.35, 4.7), -1], [Vector2(-4.7, 0.4), 2]][q]
				var o: Vector2 = c + spec[0]
				var n: Vector3 = [Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 0, 1)][spec[1]]
				var r := Vector3.UP.cross(n)
				m.tint = Color(0.70, 0.69, 0.65) * (0.92 + 0.12 * fposmod(i * 0.618, 1.0))
				m.obox(Vector3(o.x, y + 1.25, o.y), r * 1.25, Vector3.UP * 1.25, n * 2.05, "plaster")
				var w := Vector3(o.x, y + 1.3, o.y) + n * 2.09
				var lit := fposmod(i * 0.7548, 1.0)
				porthole(m, w, r, n, 0.65, (WARM if lit > 0.2 else Color(0.8, 1.0, 0.92)) if lit < 0.55 else Color(0.02, 0.025, 0.03), 1.6 if lit < 0.55 else 0.4)

static func porthole(m: M, c: Vector3, r: Vector3, n: Vector3, rad: float, col: Color, e: float) -> void:
	var k := 12 if m.lod == 0 else 6
	for i in range(0, k, 2):
		var p := []
		for j in 3:
			var a := TAU * (i + j) / k
			p.append(c + (r * cos(a) + Vector3.UP * sin(a)) * rad)
		m.gq(c, p[0], p[1], p[2], n, col, e)
	if m.lod == 0:
		m.tint = Color(0.35, 0.35, 0.34)
		for i in k:
			var a := TAU * i / k
			var b := TAU * (i + 1) / k
			var da := r * cos(a) + Vector3.UP * sin(a)
			var db := r * cos(b) + Vector3.UP * sin(b)
			m.bq(c + da * rad + n * 0.03, c + db * rad + n * 0.03, c + db * rad * 1.18 + n * 0.03, c + da * rad * 1.18 + n * 0.03, n, "metal")

# ------------------------------------------------------------------ sphere building
## Broadcaster-like megastructure across the bay: two slabs tied by glazed bridges, a titanium ball caught between them.
static func sphere_building(m: M) -> void:
	m.tint = Color(0.68, 0.71, 0.73)
	m.flood = Vector2(0.10, 0.04)
	m.prism(PackedVector2Array([Vector2(110, -27), Vector2(76, -35), Vector2(-104, -35), Vector2(-116, -17), Vector2(-116, 35), Vector2(-14, 31), Vector2(28, 17), Vector2(110, 16)]), -1.5, 18, "fuji")
	for t: Array in [[-88.0, 42.0, 34.0, 116.0], [66.0, 62.0, 30.0, 116.0]]:
		var p := M.rect(t[1], t[2], t[0], -4)
		m.prism(p, 18, t[3], "fuji")
		m.ribs(p, 18, t[3], 9.6, 1.5, 1.0, "metal")
		m.prism(M.rect(t[1] * 0.6, t[2] * 0.5, t[0], -4), t[3], 123, "louver")
		S.corner_beacons(m, t[1] * 0.45, t[2] * 0.4, t[3], t[0], -4)
	# Open frame between: four mast columns, corridors at three levels.
	for z: float in [-15.0, 7.0]:
		for x: float in ([-60.0, -28.0, -8.0, 14.0, 32.0] if m.lod < 2 else [-28.0, 14.0]):
			m.bar(Vector3(x, 18, z), Vector3(x, 112, z), 2.6, "metal")
	for y: float in [26.0, 52.0, 78.0, 104.0]:
		m.prism(M.rect(104, 8, -16, -4), y, y + 7, "fuji", "roof", true)
	# The ball, 32 m across, belted by the observation windows.
	var c := Vector3(-45.5, 113, 3.3)
	var prof := PackedVector2Array()
	var k: int = [18, 12, 8][m.lod]
	for i in k + 1:
		var a := -PI / 2 + PI * i / k
		prof.append(Vector2(cos(a) * 16.0, c.y + sin(a) * 16.0))
	m.tint = Color(0.78, 0.80, 0.82)
	m.flood = Vector2(0.45, 0.35)
	m.lathe(prof, [36, 20, 12][m.lod], "titanium", c.x, c.z)
	var n: int = [36, 20, 12][m.lod]
	for i in n:
		var a := TAU * i / n
		var b := TAU * (i + 0.85) / n
		var d := Vector3(sin((a + b) / 2), 0, -cos((a + b) / 2))
		var p := c + Vector3(sin(a), 0, -cos(a)) * 16.15
		var q := c + Vector3(sin(b), 0, -cos(b)) * 16.15
		m.gq(p - Vector3.UP * 1.3, q - Vector3.UP * 1.3, q + Vector3.UP * 1.3, p + Vector3.UP * 1.3, d, Color(0.75, 0.9, 1.0), 1.4)
	m.beacon(c + Vector3.UP * 17, 0.9)
	m.bar(Vector3(66, 123, -4), Vector3(66, 146, -4), 0.8, "metal")
	m.beacon(Vector3(66, 147, -4), 0.8)

# ------------------------------------------------------------------ Hamarikyu
static func pine(m: M, x: float, z: float, h: float, sd: float) -> void:
	# Old black pine: leaning trunk, flat cloud-pruned pads.
	var lean := Vector3(sin(sd * 9.0), 0, cos(sd * 7.0)) * h * 0.18
	m.tint = Color(0.20, 0.15, 0.11)
	var base := Vector3(x, -0.4, z)
	if m.lod < 2:
		m.bar(base, base + lean * 0.5 + Vector3.UP * h * 0.5, 0.5, "timber")
		m.bar(base + lean * 0.5 + Vector3.UP * h * 0.5, base + lean + Vector3.UP * h * 0.9, 0.34, "timber")
	var n: int = [4, 2, 1][m.lod]
	for i in n:
		var t := float(i + 1) / n
		var a := sd * 20.0 + i * 2.4
		var r := h * lerpf(0.40, 0.20, t) * (1.0 if n > 1 else 1.6)
		var c := base + lean * t + Vector3(cos(a), 0, sin(a)) * h * 0.24 * (1.0 - t) + Vector3.UP * h * lerpf(0.42, 0.95, t) * (1.0 if n > 1 else 0.6)
		m.tint = Color(0.13, 0.20, 0.10).lerp(Color(0.18, 0.24, 0.12), fposmod(sd * 7.0 + t, 1.0))
		m.lathe(PackedVector2Array([Vector2(0.1, c.y - r * 0.16), Vector2(r * 0.9, c.y - r * 0.05), Vector2(r, c.y + r * 0.08), Vector2(r * 0.55, c.y + r * 0.34), Vector2(0.05, c.y + r * 0.42)]), 7 if m.lod == 0 else 5, "leaf", c.x, c.z)

static func pavilion(m: M, x: float, z: float, w: float, d: float) -> void:
	m.tint = Color(0.45, 0.32, 0.22)
	m.flood = Vector2(0.25, 0.15)
	m.prism(M.rect(w + 2.4, d + 2.4, x, z), 0.2, 0.9, "timber", "timber", true)
	m.prism(M.rect(w, d, x, z), 0.9, 4.2, "timber", "")
	for sg: float in [-1.0, 1.0]:
		var n := int(w / 2.0)
		for i in n:
			var a := x - w / 2 + (i + 0.08) * w / n
			var b := x - w / 2 + (i + 0.92) * w / n
			m.gq(Vector3(a, 1.1, z + sg * (d / 2 + 0.06)), Vector3(b, 1.1, z + sg * (d / 2 + 0.06)), Vector3(b, 3.5, z + sg * (d / 2 + 0.06)), Vector3(a, 3.5, z + sg * (d / 2 + 0.06)), Vector3(0, 0, sg), Color(1.0, 0.76, 0.42), 0.9)
	G.temple_roof(m, x, z, w, d, 4.2, 3.6, 1.6)

## Rounded evergreen crowns for the belts of old trees.
static func grove(m: M, x: float, z: float, r: float, sd: float) -> void:
	m.tint = Color(0.12, 0.19, 0.09).lerp(Color(0.20, 0.25, 0.12), sd)
	var h := r * (1.5 + 0.7 * sd)
	m.lathe(PackedVector2Array([Vector2(r * 0.55, 0.6), Vector2(r, h * 0.42), Vector2(r * 0.72, h * 0.80), Vector2(0.05, h)]), [7, 5, 4][m.lod], "leaf", x, z)

## Garden by the bay: stone-faced sea wall on the real outline, tea houses on the tidal pond, bridges, pines. y = 0 is the lawn.
const HAMA_OUT: PackedFloat32Array = [-355, 127, -340, 104, -51, -336, 73, -227, 317, -1, 306, 11, 322, 26, 334, 15, 369, 47, 307, 104, 294, 117, 241, 151, 237, 150, -53, 340, -213, 232]

static func hamarikyu(m: M) -> void:
	var p := PackedVector2Array()
	for i in range(0, HAMA_OUT.size(), 2):
		p.append(Vector2(HAMA_OUT[i], HAMA_OUT[i + 1]))
	m.tint = Color(0.42, 0.41, 0.38)
	var q := M.grow(p, -2.2)
	for i in p.size():
		var j := (i + 1) % p.size()
		m.wall(p[i], p[j], -6.0, 0.6, M.out_normal(p, i), "wall_stone")
		m.bq(Vector3(p[i].x, 0.6, p[i].y), Vector3(p[j].x, 0.6, p[j].y), Vector3(q[j].x, 0.6, q[j].y), Vector3(q[i].x, 0.6, q[i].y), Vector3.UP, "wall_stone")
		if m.lod < 2:
			m.wall(q[i], q[j], -0.5, 0.6, -M.out_normal(p, i), "wall_stone")
	# Tea house in the pond, reached by long plank bridges (pond centre from the map).
	pavilion(m, -124, 179, 14, 12)
	if m.lod < 2:
		pavilion(m, -76, 83, 12, 9)
		pavilion(m, -98, 87, 10, 8)
		pavilion(m, -45, 122, 11, 8)
		m.tint = Color(0.46, 0.33, 0.22)
		m.flood = Vector2(0.10, 0.10)
		for s: Array in [[Vector2(-116, 171), Vector2(-86, 132)], [Vector2(-130, 171), Vector2(-150, 128)]]:
			var a: Vector2 = s[0]
			var b: Vector2 = s[1]
			var d := (b - a).normalized()
			var o := Vector2(-d.y, d.x) * 1.4
			m.bq(Vector3(a.x + o.x, 0.75, a.y + o.y), Vector3(b.x + o.x, 0.75, b.y + o.y), Vector3(b.x - o.x, 0.75, b.y - o.y), Vector3(a.x - o.x, 0.75, a.y - o.y), Vector3.UP, "timber")
			for sg: float in [-1.0, 1.0]:
				m.bar(Vector3(a.x + o.x * sg, 1.6, a.y + o.y * sg), Vector3(b.x + o.x * sg, 1.6, b.y + o.y * sg), 0.14, "timber")
				for i in 9:
					var c := a.lerp(b, i / 8.0) + o * sg
					m.bar(Vector3(c.x, -1.8, c.y), Vector3(c.x, 1.7, c.y), 0.18, "timber")
	# Great gate enclosure on the city side: battered stone blocks.
	m.tint = Color(0.44, 0.43, 0.40)
	m.flood = Vector2(0.12, 0.02)
	for b: Array in [[-262, 18, 30, 9], [-232, 42, 9, 30], [-286, 52, 9, 26]]:
		m.frustum(M.rect(b[2] + 2.5, b[3] + 2.5, b[0], b[1]), -1.0, M.rect(b[2], b[3], b[0], b[1]), 6.0, "wall_stone", "wall_stone")
	# Pines: scattered by a fixed rule, thick on the rim, clear of the pond.
	m.flood = Vector2.ZERO
	var i := 0
	var pines: int = [70, 60, 30][m.lod]
	var crowns: int = [320, 260, 150][m.lod]
	while pines + crowns > 0 and i < 2200:
		i += 1
		var v := Vector2(-350.0 + 715.0 * fposmod(i * 0.754877666, 1.0), -335.0 + 670.0 * fposmod(i * 0.569840296, 1.0))
		if not Geometry2D.is_point_in_polygon(v, q) or v.distance_to(Vector2(-100, 135)) < 62.0 or v.distance_to(Vector2(-258, 38)) < 38.0:
			continue
		var rim := 1e9
		for k in q.size():
			rim = minf(rim, v.distance_to(Geometry2D.get_closest_point_to_segment(v, q[k], q[(k + 1) % q.size()])))
		var sd := fposmod(i * 0.618034, 1.0)
		# A belt of broad crowns along the walls and in copses; single pines stand in the open lawns.
		if (rim < 34.0 or sin(v.x * 0.021) * cos(v.y * 0.027) > 0.35) and rim > 5.0:
			if crowns > 0:
				crowns -= 1
				grove(m, v.x, v.y, 4.5 + 4.5 * fposmod(i * 0.317, 1.0), sd)
		elif pines > 0 and rim > 6.0:
			pines -= 1
			pine(m, v.x, v.y, 8.0 + 7.0 * fposmod(i * 0.317, 1.0), sd)

# ------------------------------------------------------------------ Mount Fuji
## Ridge as unit directions from the viewer: 97.9 km away on bearing 250.5, lowered by the curve of the earth.
static func fuji(m: M) -> void:
	var half := [[0.0, 3650], [250.0, 3690], [430.0, 3776], [520.0, 3700], [1000, 3330], [1800, 2860], [2800, 2380], [4000, 1950], [5600, 1560], [8000, 1180], [11500, 870], [16000, 660], [20000, 560]]
	var dist := 97931.0
	var drop := dist * dist / (2.0 * 6371000.0 * 7.0 / 6.0)
	var az := deg_to_rad(250.517)
	var ridge := []
	for i in range(half.size() - 1, -1, -1):
		ridge.append([-half[i][0], half[i][1]])
	for i in range(1, half.size()):
		# South flank carries the shoulder of the 1707 crater.
		ridge.append([half[i][0], half[i][1] - 60.0 if i < 4 else half[i][1] + (170.0 if half[i][0] == 2800.0 else 0.0)])
	var f := m.lattice
	var rows := [0.0, 0.45, 0.72, 1.0]
	for r in rows.size():
		for q: Array in ridge:
			# Seen from the north-east the south flank lies to the left.
			var a := az - atan(q[0] / dist)
			var top: float = q[1] - drop
			var h: float = lerpf(minf(-250.0, top - 50.0), top, rows[r])
			var e := atan(h / dist)
			f.v.append(Vector3(sin(a) * cos(e), sin(e), -cos(a) * cos(e)))
			f.n.append(Vector3.UP)
			f.uv.append(Vector2.ZERO)
			f.uv2.append(Vector2.ZERO)
			var alt := h + drop
			f.c.append(Color(smoothstep(2350.0, 2900.0, alt + 260.0 * sin(q[0] * 0.004) + 180.0 * sin(q[0] * 0.011)), 0, 0, smoothstep(450.0, 1500.0, alt) if alt > 450.0 else 0.0))
	var w := ridge.size()
	for r in rows.size() - 1:
		for i in w - 1:
			var k := r * w + i
			f.i.append_array([k, k + 1, k + w + 1, k, k + w + 1, k + w])
