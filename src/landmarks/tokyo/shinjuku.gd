extends RefCounted
## Shinjuku skyscrapers. -Z is the heading given in tokyo_landmarks.gd.
const M := preload("res://src/landmarks/tokyo/tk_mesh.gd")
const GRANITE := Color(0.62, 0.62, 0.61)
const COOL := Color(0.82, 1.0, 0.92)
const WARM := Color(1.0, 0.78, 0.48)

static func roof_plant(m: M, w: float, d: float, y: float, h := 5.0, cx := 0.0, cz := 0.0) -> void:
	if m.lod > 1:
		return
	var keep := m.tint
	m.tint = Color(0.42, 0.42, 0.42)
	m.prism(M.rect(w * 0.62, d * 0.55, cx, cz), y, y + h, "louver")
	if m.lod == 0:
		for i in 4:
			var x := cx + (i - 1.5) * w * 0.16
			m.lathe(PackedVector2Array([Vector2(1.7, y + h), Vector2(1.7, y + h + 1.8), Vector2(1.2, y + h + 2.0)]), 8, "metal", x, cz)
	m.tint = keep

static func corner_beacons(m: M, x: float, z: float, y: float, cx := 0.0, cz := 0.0, r := 0.8) -> void:
	for a: float in [-1.0, 1.0]:
		for b: float in [-1.0, 1.0]:
			m.beacon(Vector3(cx + x * a, y + 1.0, cz + z * b), r)

## Plans of the government towers as surveyed on the map, centred on each tower.
const TMG_LOW: PackedFloat32Array = [-23.5, 7, -20.5, 7.5, -20.5, 10, -16.5, 10.5, -16.5, 17, -10.5, 17, -10.5, 20, -7.5, 20, -7.5, 23, 7.5, 23, 7.5, 20, 10.5, 20, 10.5, 17, 16.5, 17, 16.5, 10.5, 20.5, 10, 20.5, 7.5, 23.5, 7, 23.5, -7, 20.5, -7.5, 20.5, -10, 16.5, -10.5, 16.5, -17, 10.5, -17, 10.5, -20, 7.5, -20, 7.5, -23, -7.5, -23, -7.5, -20, -10.5, -20, -10.5, -17, -16.5, -17, -16.5, -10.5, -20.5, -10, -20.5, -7.5, -23.5, -7]
const TMG_MID: PackedFloat32Array = [-22.5, -3, -19.5, 0, -22.5, 3, -16.5, 9, -16.5, 17, -9, 17, -3, 22, 0, 19, 3, 22, 9, 17, 16.5, 17, 16.5, 9, 22.5, 3, 19.5, 0, 22.5, -3, 16.5, -9, 16.5, -17, 9, -17, 3, -22, 0, -19, -3, -22, -9, -17, -16.5, -17, -16.5, -9]
const TMG_TOP: PackedFloat32Array = [-22.5, -3, -19.5, 0, -22.5, 3, -3, 22, 0, 19, 3, 22, 22.5, 3, 19.5, 0, 22.5, -3, 3, -22, 0, -19, -3, -22]

static func plan(f: PackedFloat32Array, cx := 0.0, k := 1.0) -> PackedVector2Array:
	var o := PackedVector2Array()
	for i in range(0, f.size(), 2):
		o.append(Vector2(cx + f[i] * k, f[i + 1] * k))
	return o

## Dark glazed slots up the middle of the four faces of a tower.
static func slots(m: M, cx: float, hx: float, hz: float, y0: float, y1: float) -> void:
	if m.lod > 1:
		return
	m.tint = Color(0.30, 0.33, 0.36)
	m.flood = Vector2.ZERO
	for q: float in [-1.0, 1.0]:
		m.wall(Vector2(cx - 3.2, q * hz), Vector2(cx + 3.2, q * hz), y0, y1, Vector2(0, q), "tmg_v")
		m.wall(Vector2(cx + q * hx, -3.2), Vector2(cx + q * hx, 3.2), y0, y1, Vector2(q, 0), "tmg_v")
	m.tint = GRANITE

## Metropolitan Government Building No. 1: a granite body that parts into two towers whose heads turn 45 degrees.
static func tmg1(m: M) -> void:
	m.tint = GRANITE
	m.flood = Vector2(0.10, 0.02)
	m.prism(M.rect(30, 34), -2, 9, "lobby", "")
	m.flood = Vector2(0.05, 0.0)
	m.prism(M.rect(20, 33), 9, 158, "tmg")
	m.prism(M.rect(16, 24), 158, 165, "louver")
	for sg: float in [-1.0, 1.0]:
		var x := sg * 31.7
		m.flood = Vector2(0.10, 0.02)
		m.prism(plan(TMG_LOW, x), -2, 9, "lobby", "")
		m.flood = Vector2(0.05, 0.0)
		m.prism(plan(TMG_LOW, x), 9, 176, "tmg")
		m.ribs(plan(TMG_LOW, x), 9, 176, 3.2, 0.5, 0.3)
		slots(m, x, 23.65, 23.15, 12, 172)
		m.flood = Vector2(0.03, 0.12)
		m.prism(plan(TMG_MID, x), 176, 199, "tmg")
		# Observatory floor glows between two stone belts; above it the crown is a square set diagonally.
		m.flood = Vector2(0.45, 0.38)
		m.cornice(plan(TMG_MID, x), 198.0, 1.6, 0.7)
		m.prism(plan(TMG_MID, x, 0.97), 199, 207, "lobby")
		m.cornice(plan(TMG_MID, x), 206.6, 1.2, 0.5)
		m.flood = Vector2(0.68, 0.42)
		m.prism(plan(TMG_TOP, x), 207.8, 228, "tmg_v", "stone")
		m.flood = Vector2(0.88, 0.62)
		m.prism(plan(TMG_TOP, x, 0.76), 228, 236, "tmg_v", "stone")
		m.prism(M.ngon(8, 10.5, x, 0, 0.5), 236, 243.4, "louver")
		if m.lod < 2:
			for sg2: float in [-1.0, 1.0]:
				m.pt(Vector3(x + sg2 * 15.0, 208.5, 0), 0.35, WARM, 7.5)
				m.pt(Vector3(x, 208.5, sg2 * 15.0), 0.35, WARM, 7.5)
		if m.lod == 0:
			# Microwave dishes stand on the terraces of the crown.
			m.tint = Color(0.82, 0.82, 0.8)
			for i in 8:
				var a := TAU * i / 8.0
				m.lathe(PackedVector2Array([Vector2(0.3, 228), Vector2(1.6, 229.6), Vector2(1.6, 230.4), Vector2(0.2, 230.8)]), 8, "metal", x + cos(a) * 17.6, sin(a) * 17.6)
			m.tint = GRANITE
		m.bar(Vector3(x, 243, 0), Vector3(x, 252, 0), 0.5, "metal")
		corner_beacons(m, 9, 9, 236, x, 0, 0.9)

## No. 2: three linked towers, all turned 45 degrees at the head, rising to the south.
static func tmg2(m: M) -> void:
	m.tint = GRANITE
	m.flood = Vector2(0.08, 0.0)
	m.prism(M.notch(96, 46, 12, 12), -2, 9, "lobby", "")
	m.prism(M.rect(76, 26), 9, 96, "tmg")
	for t: Array in [[-26.5, 115.0], [0.0, 138.0], [26.5, 163.3]]:
		var x: float = t[0]
		var h: float = t[1]
		m.flood = Vector2(0.05, 0.0)
		m.prism(plan(TMG_LOW, x, 0.96), 9, h - 38, "tmg")
		m.ribs(plan(TMG_LOW, x, 0.96), 9, h - 38, 3.2, 0.5, 0.3)
		slots(m, x, 22.75, 22.25, 12, h - 42)
		m.flood = Vector2(0.05, 0.14)
		m.prism(plan(TMG_TOP, x), h - 38, h - 9, "tmg", "stone")
		m.flood = Vector2(0.30, 0.20)
		m.prism(plan(TMG_TOP, x, 0.72), h - 9, h, "tmg_v", "stone")
		corner_beacons(m, 8, 8, h, x)

## Assembly building: council block in front, thin curved colonnade arms round a sunken plaza that opens to the towers.
static func assembly(m: M) -> void:
	m.tint = GRANITE
	m.flood = Vector2(0.20, 0.05)
	m.prism(M.rect(116, 36, 0, -67), -2, 25, "tmg")
	m.prism(M.rect(53, 40, -1, -66), 25, 41, "tmg_v")
	m.cornice(M.rect(53, 40, -1, -66), 39.4, 1.6, 0.8)
	var n := [36, 18, 9][m.lod] as int
	for sg: float in [-1.0, 1.0]:
		var last := Vector2.ZERO
		var last_o := Vector2.ZERO
		for i in n + 1:
			var a := PI / 2 * i / n
			var p := Vector2(sg * sin(a) * 51.0, -cos(a) * 49.0)
			var o := Vector2(sg * sin(a) * 64.0, -cos(a) * 58.0)
			if i > 0:
				m.flood = Vector2(0.35, 0.10)
				var nn := -((last + p) / 2).normalized()
				m.wall(last, p, 15, 25, nn, "tmg")
				m.wall(last_o, o, 15, 25, -nn, "tmg")
				m.bq(Vector3(last.x, 25, last.y), Vector3(p.x, 25, p.y), Vector3(o.x, 25, o.y), Vector3(last_o.x, 25, last_o.y), Vector3.UP, "stone")
				m.bq(Vector3(last.x, 15, last.y), Vector3(p.x, 15, p.y), Vector3(o.x, 15, o.y), Vector3(last_o.x, 15, last_o.y), Vector3.DOWN, "stone")
			if m.lod < 2:
				m.column(p * 1.02, -1, 15, 0.9, 8)
			last = p
			last_o = o
		m.prism(M.rect(13, 84, sg * 57.5, 42), 15, 25, "tmg", "stone", true)
		if m.lod < 2:
			for i in 14:
				m.column(Vector2(sg * 52.2, 3.0 + i * 5.8), -1, 15, 0.9, 8)
				m.column(Vector2(sg * 62.8, 3.0 + i * 5.8), -1, 15, 0.9, 8)

## Cocoon Tower: a three-lobed shuttle wrapped in white ribbons that cross on the diagonal.
static func cocoon_r(a: float, y: float) -> float:
	var t := y / 203.65
	var r := 25.2 * (1.0 - 0.16 * pow(1.0 - minf(t / 0.38, 1.0), 2.0)) * pow(maxf(1.0 - pow(clampf((t - 0.38) / 0.62, 0, 1), 2.35), 0.0), 0.62)
	return maxf(r, 0.2) * (1.0 - 0.11 * pow(absf(sin(a * 1.5)), 8.0) + 0.02 * cos(a * 3.0))

static func cocoon_p(a: float, y: float, off := 0.0) -> Vector3:
	var r := cocoon_r(a, y) + off
	return Vector3(sin(a) * r, y, -cos(a) * r)

static func cocoon(m: M) -> void:
	var seg: int = [48, 24, 12][m.lod]
	var rows: int = [22, 12, 7][m.lod]
	var rings := []
	for j in rows + 1:
		var y := -1.0 + 204.0 * (1.0 - pow(1.0 - float(j) / rows, 1.25))
		var p := PackedVector3Array()
		for i in seg:
			p.append(cocoon_p(TAU * i / seg, minf(y, 203.2)))
		rings.append(p)
	m.tint = Color(0.30, 0.38, 0.46) if m.lod < 2 else Color(0.72, 0.75, 0.78)
	m.loft(rings, "cocoon", true)
	m.tint = Color(0.93, 0.94, 0.96)
	m.flood = Vector2(0.18, 0.38)
	# Ribbons: each lobe carries two families of curved stripes, wide apart below and tight at the crown.
	var lines: int = [11, 8, 0][m.lod]
	var steps := 20 if m.lod == 0 else 9
	var w := 0.75 if m.lod == 0 else 1.3
	for lobe in 3:
		var a0 := TAU * lobe / 3.0
		for dir: float in [-1.0, 1.0]:
			for l in lines * 2:
				var y0 := -100.0 + 300.0 * l / (lines * 2)
				var last := Vector3.ZERO
				var ok := false
				for s in steps + 1:
					var u := float(s) / steps
					var y := y0 + 100.0 * u
					if y < 4.0 or y > 200.0:
						ok = false
						continue
					var a := a0 + dir * (u - 0.5) * (TAU / 3.0 - 0.16)
					var p := cocoon_p(a, y, 0.35)
					if ok:
						var n := Vector3(p.x, 0.12 * p.length(), p.z).normalized()
						var t := (p - last).cross(n).normalized() * w * lerpf(1.25, 0.7, y / 200.0)
						m.bq(last - t, p - t, p + t, last + t, n, "plaster")
					last = p
					ok = true
		# The three glazed slots between the lobes, bright with the atriums behind them.
		var ag := a0 + PI / 3.0
		var k := 16 if m.lod < 2 else 6
		for j in k:
			var ya := 3.0 + 186.0 * j / k
			var yb := 3.0 + 186.0 * (j + 0.86) / k
			m.gq(cocoon_p(ag - 0.05, ya, 0.3), cocoon_p(ag + 0.05, ya, 0.3), cocoon_p(ag + 0.05, yb, 0.3), cocoon_p(ag - 0.05, yb, 0.3), Vector3(sin(ag), 0, -cos(ag)), COOL, 0.35 + 0.35 * fposmod(j * 0.618 + lobe * 0.3, 1.0))
	m.beacon(Vector3(0, 204.5, 0), 0.9)
	for i in 3:
		m.beacon(cocoon_p(TAU * i / 3.0, 165, 0.8), 0.7)
	# Glass annex dome at the foot.
	m.tint = Color(0.35, 0.42, 0.48)
	var prof := PackedVector2Array()
	for i in 7:
		var a := PI / 2 * i / 6
		prof.append(Vector2(cos(a) * 14.0, sin(a) * 15.0))
	m.lathe(prof, 20 if m.lod == 0 else 10, "cocoon", -26, 20)

## Clock tower at Yoyogi: a masonry-style tower that steps back to a spire, a 15 m clock on every side.
static func docomo(m: M) -> void:
	m.tint = Color(0.66, 0.62, 0.56)
	var tiers := [[-2.0, 104.0, 44.0, 36.0, 3.6], [104.0, 132.0, 39.0, 31.0, 3.2], [132.0, 171.0, 31.0, 27.0, 2.8], [171.0, 188.0, 25.0, 21.5, 2.4], [188.0, 202.0, 19.0, 16.5, 2.0], [202.0, 214.0, 13.0, 11.5, 1.6], [214.0, 223.0, 8.0, 7.4, 1.0]]
	for i in tiers.size():
		var t: Array = tiers[i]
		m.flood = Vector2([0.16, 0.45, 0.70, 0.95, 1.05, 1.10, 1.15][i], [0.04, 0.22, 0.38, 0.58, 0.72, 0.84, 0.95][i])
		var p := M.notch(t[2], t[3], t[4], t[4])
		m.prism(p, t[0], t[1], "docomo" if i < 3 else "stone", "stone")
		if m.lod < 2:
			m.cornice(p, t[1] - 1.6, 1.6, 0.5)
			if i < 5:
				for sg: float in [-1.0, 1.0]:
					var hx: float = t[2] / 2 - t[4]
					var hz: float = t[3] / 2 - t[4]
					m.piers(Vector2(-hx, sg * t[3] / 2), Vector2(hx, sg * t[3] / 2), t[0], t[1], Vector2(0, sg), 6.0, 1.3, 0.7, "stone")
					m.piers(Vector2(sg * t[2] / 2, -hz), Vector2(sg * t[2] / 2, hz), t[0], t[1], Vector2(sg, 0), 6.0, 1.3, 0.7, "stone")
	m.flood = Vector2(0.8, 0.8)
	m.frustum(M.rect(6, 5.6), 223, M.rect(1.6, 1.6), 240, "metal")
	m.bar(Vector3(0, 240, 0), Vector3(0, 272, 0), 0.7, "metal")
	if m.lod == 0:
		for y: float in [245.0, 250.0, 256.0]:
			m.box(Vector3(0, y, 0), Vector3(3.0, 0.3, 3.0), "metal", true)
	for f: Array in [[Vector3(0, 0, -1), 13.9], [Vector3(0, 0, 1), 13.9], [Vector3(1, 0, 0), 15.9], [Vector3(-1, 0, 0), 15.9]]:
		clock(m, f[0] * (f[1] + 0.5) + Vector3.UP * 151.0, f[0], 7.5, Color(0.97, 0.98, 0.90), 1.6)
	m.beacon(Vector3(0, 272.5, 0), 0.9)
	corner_beacons(m, 12.5, 10.5, 171)

## Backlit dial set to ten past ten.
static func clock(m: M, c: Vector3, n: Vector3, r: float, col: Color, e: float) -> void:
	var right := Vector3.UP.cross(n).normalized()
	var k: int = [28, 16, 8][m.lod]
	m.tint = Color(0.35, 0.34, 0.32)
	for i in range(0, k, 2):
		var p := []
		for j in 3:
			var a := TAU * (i + j) / k
			p.append(c + (right * cos(a) + Vector3.UP * sin(a)) * r)
		m.gq(c, p[0], p[1], p[2], n, col, e)
	if m.lod == 2:
		return
	var ink := Color(0.05, 0.05, 0.05)
	for i in k:
		var a := TAU * i / k
		var b := TAU * (i + 1) / k
		var da := right * cos(a) + Vector3.UP * sin(a)
		var db := right * cos(b) + Vector3.UP * sin(b)
		m.bq(c + da * r + n * 0.12, c + db * r + n * 0.12, c + db * r * 1.09 + n * 0.12, c + da * r * 1.09 + n * 0.12, n, "metal")
	for i in 12:
		var d := right * sin(TAU * i / 12) + Vector3.UP * cos(TAU * i / 12)
		m.gline(c + d * r * (0.72 if i % 3 == 0 else 0.80) + n * 0.08, c + d * r * 0.93 + n * 0.08, r * (0.055 if i % 3 == 0 else 0.03), n, ink, 0.1)
	for h: Array in [[-0.95, 0.50, 0.075], [1.05, 0.74, 0.05]]:
		var d := right * sin(h[0]) + Vector3.UP * cos(h[0])
		m.gline(c - d * r * 0.12 + n * 0.1, c + d * r * h[1] + n * 0.1, r * h[2], n, ink, 0.1)

## Black glass slab with the wind bracing shown on the gables.
static func mitsui(m: M) -> void:
	m.tint = Color(0.13, 0.13, 0.14)
	m.prism(M.rect(46, 60), 8, 210, "mitsui", "roof")
	m.tint = Color(0.16, 0.15, 0.15)
	m.prism(M.rect(40, 54), -2, 8, "lobby", "")
	m.tint = Color(0.10, 0.10, 0.11)
	m.prism(M.rect(40, 52), 210, 216, "louver", "roof")
	roof_plant(m, 34, 40, 216, 7.6)
	if m.lod < 2:
		for sg: float in [-1.0, 1.0]:
			m.piers(Vector2(sg * 23, -30), Vector2(sg * 23, 30), 8, 210, Vector2(sg, 0), 6.4 if m.lod == 0 else 20.0, 0.6, 0.4, "metal")
			var z := sg * 30.45
			m.tint = Color(0.34, 0.34, 0.35)
			for i in 5:
				var y0 := 10.0 + i * 40.0
				for col: float in [-1.0, 1.0]:
					var a := Vector3(col * 1.0, y0, z)
					var b := Vector3(col * 21.5, y0 + 20, z)
					var c := Vector3(col * 1.0, y0 + 40, z)
					m.bar(a, b, 1.1, "metal", 0.7)
					m.bar(b, c, 1.1, "metal", 0.7)
				m.bar(Vector3(-23, y0, z), Vector3(23, y0, z), 1.0, "metal", 0.6)
			for x: float in [-22.4, 0.0, 22.4]:
				m.bar(Vector3(x, 0, z), Vector3(x, 210, z), 1.2, "metal", 0.8)
			m.tint = Color(0.10, 0.10, 0.11)
	corner_beacons(m, 22, 29, 211)
	corner_beacons(m, 10, 14, 223)

## Triangle with cut corners round a light well that is open from the lobby to the sky.
static func sumitomo_plan(r: float, c: float) -> PackedVector2Array:
	var o := PackedVector2Array()
	for i in 3:
		var a := TAU * i / 3.0                   # corner directions, first at -Z
		var d := Vector2(sin(a), -cos(a))
		var s := Vector2(cos(a), sin(a))
		var h := (2.0 * r - c) * tan(PI / 6.0)
		o.append(d * c - s * h)
		o.append(d * c + s * h)
	return o

static func sumitomo(m: M) -> void:
	m.tint = Color(0.70, 0.71, 0.72)
	var p := sumitomo_plan(24.0, 38.5)
	m.prism(p, -2, 9, "lobby", "")
	m.prism(p, 9, 203, "sumitomo", "")
	m.ribs(p, 9, 203, 3.15, 0.35, 0.3, "metal")
	m.tint = Color(0.60, 0.61, 0.62)
	m.prism(M.grow(p, 0.3), 203, 206.5, "metal", "")
	# Roof ring and the lit well inside it.
	var q := sumitomo_plan(8.0, 13.0)
	m.tint = Color(0.45, 0.45, 0.45)
	for i in 6:
		var j := (i + 1) % 6
		m.bq(Vector3(p[i].x, 205, p[i].y), Vector3(p[j].x, 205, p[j].y), Vector3(q[j].x, 205, q[j].y), Vector3(q[i].x, 205, q[i].y), Vector3.UP, "roof")
		var n := -M.out_normal(q, i)
		m.tint = Color(0.72, 0.72, 0.7)
		m.wall(q[i], q[j], 120 if m.lod < 2 else 195, 207, n, "sumitomo")
		m.tint = Color(0.45, 0.45, 0.45)
		m.wall(q[i], q[j], 205, 207, -n, "metal")
	m.gq(Vector3(q[0].x, 121, q[0].y), Vector3(q[2].x, 121, q[2].y), Vector3(q[3].x, 121, q[3].y), Vector3(q[5].x, 121, q[5].y), Vector3.UP, COOL, 0.9)
	if m.lod < 2:
		for i in 3:
			var a := TAU * (i + 0.5) / 3.0
			var d := Vector2(sin(a), -cos(a))
			var s := Vector2(cos(a), sin(a))
			m.prism(PackedVector2Array([d * 9.5 - s * 10, d * 9.5 + s * 10, d * 21 + s * 10, d * 21 - s * 10]), 205, 210.3, "louver")
	# Glazed hall laid round the foot in the 2020 rebuild is left out: in 1986 this was an open plaza.
	for c in p:
		m.beacon(Vector3(c.x, 207.5, c.y), 0.7)

static func center(m: M) -> void:
	m.tint = Color(0.34, 0.30, 0.27)
	var p := M.cham(42, 61, 4.5)
	m.prism(p, -2, 9, "lobby", "")
	m.prism(p, 9, 209, "center", "")
	m.ribs(p, 9, 209, 3.0, 0.7, 0.45, "metal")
	m.tint = Color(0.26, 0.23, 0.21)
	m.prism(M.grow(p, 0.4), 209, 214, "metal", "roof")
	roof_plant(m, 36, 48, 214, 9.0)
	corner_beacons(m, 18, 27, 215)
	corner_beacons(m, 8, 10, 223)

static func nomura(m: M) -> void:
	m.tint = Color(0.60, 0.52, 0.44)
	var p := M.cham(34, 52, 2.0)
	m.prism(p, -2, 10, "lobby", "")
	m.prism(p, 10, 196, "nomura", "")
	m.flood = Vector2(0.0, 0.0)
	for sg: float in [-1.0, 1.0]:
		m.prism(M.rect(11, 3.6, 0, sg * 27.4), -2, 203, "stone", "stone")
	m.ribs(p, 10, 196, 4.8, 0.9, 0.7)
	m.prism(M.grow(p, 0.5), 196, 203, "stone", "roof")
	m.prism(M.rect(24, 36), 203, 209.9, "louver")
	corner_beacons(m, 15, 24, 203)

## White slab with a skirt that sweeps out to the street on the long sides.
static func sompo(m: M) -> void:
	m.tint = Color(0.80, 0.79, 0.76)
	var ys := [-2.0, 8.0, 18.0, 30.0, 44.0, 60.0, 78.0, 98.0] if m.lod < 2 else [-2.0, 14.0, 34.0, 70.0]
	for sg: float in [-1.0, 1.0]:
		for i in ys.size() - 1:
			var z0 := 14.5 + 15.5 * pow(1.0 - clampf(ys[i] / 98.0, 0, 1), 2.6)
			var z1 := 14.5 + 15.5 * pow(1.0 - clampf(ys[i + 1] / 98.0, 0, 1), 2.6)
			m.quad(m.body, Vector3(-26, ys[i], sg * z0), Vector3(26, ys[i], sg * z0), Vector3(26, ys[i + 1], sg * z1), Vector3(-26, ys[i + 1], sg * z1), [Vector3(0, (z0 - z1) / (ys[i + 1] - ys[i]), sg).normalized()],
				[Vector2(0, ys[i]), Vector2(51, ys[i]), Vector2(51, ys[i + 1]), Vector2(0, ys[i + 1])], [Vector2(m.style("sompo"), 0.02)], Color(m.tint, m.seed))
			for e: float in [-1.0, 1.0]:
				m.bq(Vector3(e * 26, ys[i], sg * 14.5), Vector3(e * 26, ys[i], sg * z0), Vector3(e * 26, ys[i + 1], sg * z1), Vector3(e * 26, ys[i + 1], sg * 14.5), Vector3(e, 0, 0), "stone")
		m.wall(Vector2(-26, sg * 14.5), Vector2(26, sg * 14.5), 98 if m.lod < 2 else 70, 193, Vector2(0, sg), "sompo")
		m.wall(Vector2(sg * 26, -14.5), Vector2(sg * 26, 14.5), -2, 193, Vector2(sg, 0), "stone")
		if m.lod < 2:
			m.wall(Vector2(sg * 26.1, -2.2), Vector2(sg * 26.1, 2.2), 6, 188, Vector2(sg, 0), "nomura")
	m.cap(M.rect(52, 29), 193, "roof")
	m.prism(M.rect(40, 18), 193, 200, "louver")
	corner_beacons(m, 25, 13.5, 194)

## Park Tower: three linked shafts, each a step higher, each with a glazed pyramid that glows at night.
static func park_tower(m: M) -> void:
	m.tint = Color(0.62, 0.56, 0.50)
	for t: Array in [[37.7, -13.9, 235.0], [0.0, 0.0, 201.0], [-42.1, 13.0, 174.0]]:
		var x: float = t[0]
		var z: float = t[1]
		var h: float = t[2]
		var top := h - 19.0
		m.flood = Vector2(0.06, 0.0)
		m.prism(M.notch(41, 46, 7, 7, x, z), -2, 11, "lobby", "")
		m.prism(M.notch(41, 46, 7, 7, x, z), 11, top - 22, "park")
		m.ribs(M.notch(41, 46, 7, 7, x, z), 11, top - 22, 6.6, 0.8, 0.4)
		m.cornice(M.notch(41, 46, 7, 7, x, z), top - 23.5, 1.5, 0.5)
		m.flood = Vector2(0.18, 0.36)
		m.prism(M.notch(34, 38, 6, 6, x, z), top - 22, top - 6, "park")
		m.flood = Vector2(0.38, 0.52)
		m.prism(M.notch(27, 30, 4, 4, x, z), top - 6, top, "park", "stone")
		var a := M.rect(22, 24, x, z)
		var b := M.rect(0.8, 0.8, x, z)
		if m.lod == 2:
			glow_pyramid(m, a, b, top, h, 1)
		else:
			glow_pyramid(m, a, b, top, h, 5 if m.lod == 0 else 3)
		corner_beacons(m, 15, 17, top - 6, x, z, 0.6)
		m.beacon(Vector3(x, h + 1, z), 0.9)
	m.tint = Color(0.60, 0.55, 0.50)
	m.prism(M.rect(150, 62), -2, 20, "park")

## Lit glass pyramid with its glazing bars.
static func glow_pyramid(m: M, a: PackedVector2Array, b: PackedVector2Array, y0: float, y1: float, rows: int) -> void:
	for i in a.size():
		var j := (i + 1) % a.size()
		var n2 := M.out_normal(a, i)
		var n := Vector3(n2.x, 0.6, n2.y).normalized()
		for r in rows:
			var t0 := float(r) / rows
			var t1 := float(r + 1) / rows
			var p0 := a[i].lerp(b[i], t0)
			var p1 := a[j].lerp(b[j], t0)
			var p2 := a[j].lerp(b[j], t1)
			var p3 := a[i].lerp(b[i], t1)
			var ya := lerpf(y0, y1, t0)
			var yb := lerpf(y0, y1, t1)
			m.gq(Vector3(p0.x, ya, p0.y), Vector3(p1.x, ya, p1.y), Vector3(p2.x, yb, p2.y), Vector3(p3.x, yb, p3.y), n, Color(1.0, 0.90, 0.68), 0.75 - 0.25 * t0)
			if rows > 1:
				m.bar(Vector3(p0.x, ya, p0.y), Vector3(p1.x, ya, p1.y), 0.35, "metal")
		if rows > 1:
			m.bar(Vector3(a[i].x, y0, a[i].y), Vector3(b[i].x, y1, b[i].y), 0.5, "metal")
			m.bar(Vector3((a[i].x + a[j].x) / 2, y0, (a[i].y + a[j].y) / 2), Vector3(b[i].x, y1, b[i].y), 0.3, "metal")

static func iland(m: M) -> void:
	m.tint = Color(0.58, 0.60, 0.62)
	m.prism(PackedVector2Array([Vector2(25, 47), Vector2(25, -47), Vector2(-15, -47), Vector2(-15, 0), Vector2(-21, 3), Vector2(-26, 12), Vector2(-24, 22), Vector2(-16, 29), Vector2(-16, 47)]), -2, 22, "lobby")
	var p := M.notch(40, 58, 5, 5, 4, -14)
	m.prism(p, 22, 176, "iland", "roof")
	m.ribs(p, 22, 176, 9.6, 1.2, 0.6)
	m.prism(M.notch(32, 48, 6, 6, 4, -14), 176, 184, "iland", "roof")
	m.prism(M.rect(22, 34, 4, -14), 184, 189.4, "louver")
	corner_beacons(m, 17, 26, 177, 4, -14)

static func keio(m: M) -> void:
	m.tint = Color(0.78, 0.76, 0.72)
	m.prism(M.rect(126, 56, 0, -6), -2, 14, "dept")
	for t: Array in [[-21.5, 7.0, 83.0, 22.0, 170.0], [44.5, -20.0, 41.0, 27.0, 150.0]]:
		var p := M.rect(t[2], t[3], t[0], t[1])
		m.prism(p, 14, t[4], "keio")
		m.ribs(p, 14, t[4], 7.2, 0.8, 0.5)
		m.prism(M.rect(t[2] * 0.7, t[3] * 0.4, t[0], t[1]), t[4], t[4] + 9.5, "louver")
		corner_beacons(m, t[2] * 0.45, t[3] * 0.46, t[4], t[0], t[1])

## Neon gateway across a nightlife street. Origin in the middle of the street, -Z looks out of the district.
static func gate(m: M) -> void:
	var red := Color(1.0, 0.06, 0.04)
	var white := Color(1.0, 0.95, 0.88)
	m.tint = Color(0.62, 0.08, 0.06)
	for sg: float in [-1.0, 1.0]:
		m.prism(M.rect(0.7, 0.7, sg * 5.2, 0), -0.5, 7.4, "metal")
		if m.lod < 2:
			for f: float in [-1.0, 1.0]:
				m.sign_box("夢見横丁", Vector3(sg * 5.2, 4.4, f * 0.5), Vector3.RIGHT * f, 0.9, 4.2, Vector3(0, 0, f), Color(1.0, 0.92, 0.75), 1.5, red, 1.2, true, false, 0.1)
	m.box(Vector3(0, 8.3, 0), Vector3(12.0, 3.0, 0.7), "metal", true)
	# Crown: stepped arch with a sunburst of tubes.
	for i in 5:
		var w := 10.0 - i * 1.9
		m.box(Vector3(0, 10.1 + i * 0.45, 0), Vector3(w, 0.5, 0.6), "metal")
	for f: float in [-1.0, 1.0]:
		var n := Vector3(0, 0, f)
		var r := Vector3.RIGHT * f
		var z := f * 0.42
		m.gq(Vector3(-5.7, 7.1, z), Vector3(5.7, 7.1, z), Vector3(5.7, 9.5, z), Vector3(-5.7, 9.5, z), n, red, 0.9)
		m.text("夢見町一番通り", Vector3(0, 8.3, z + f * 0.08), r, 1.5, 0.15, n, white, 4.0)
		for i in (22 if m.lod == 0 else 8):
			var t := -1.0 + 2.0 * i / float(21 if m.lod == 0 else 7)
			m.gline(Vector3(t * 5.2, 10.0, z), Vector3(t * 5.2 * 0.5, 10.4 + 1.9 * sqrt(1.0 - t * t), z), 0.09, n, [red, white, Color(1.0, 0.75, 0.1)][i % 3], 4.0, 3.0, i * 0.09)
		if m.lod == 0:
			for i in 40:
				m.pt(Vector3(-5.85 + 11.7 * i / 39.0, 6.95, z), 0.06, Color(1.0, 0.8, 0.45), 7.0, 3.0, i * 0.06)
				m.pt(Vector3(-5.85 + 11.7 * i / 39.0, 9.65, z), 0.06, Color(1.0, 0.8, 0.45), 7.0, 3.0, i * 0.06)

## Tokyu Kabukicho Tower (Yuko Nagayama): sculpted silver-white pleated shaft rising into a cascading fountain crown.
## Footprint wraps OSM way 852000385 cleanly (48 x 68.6 m) so there is no overlap on baked tiles or rebakes.
static func kabukicho_tower(m: M) -> void:
	var silver := Color(0.86, 0.88, 0.91)
	var pearl := Color(0.93, 0.94, 0.96)
	var ice := Color(0.76, 0.86, 0.96)
	# Cultural podium (cinema / theater / live-house plaza): glazed lower hall with glowing outdoor screen & warm soffit.
	var pod := M.cham(48.0, 68.6, 3.0)
	m.tint = Color(0.54, 0.58, 0.64)
	m.flood = Vector2(0.28, 0.14)
	m.prism(pod, -2.0, 14.0, "lobby", "")
	m.tint = silver
	m.flood = Vector2(0.22, 0.16)
	m.prism(pod, 14.0, 52.0, "kabukicho_pleat", "roof")
	# Warm glowing podium entrance canopy & plaza media screen facing Kabukicho (-Z and +Z).
	if m.lod < 2:
		m.cornice(pod, 13.4, 1.2, 1.4, "kabukicho_fin")
		for sg: float in [-1.0, 1.0]:
			var z := sg * 34.8
			var n := Vector3(0, 0, sg)
			m.gq(Vector3(-18.0, 13.2, z - sg * 0.4), Vector3(18.0, 13.2, z - sg * 0.4), Vector3(18.0, 13.2, z + sg * 0.9), Vector3(-18.0, 13.2, z + sg * 0.9), Vector3.DOWN, WARM, 1.8)
			m.gline(Vector3(-20.0, 14.4, z + sg * 0.2), Vector3(20.0, 14.4, z + sg * 0.2), 0.22, n, Color(1.0, 0.82, 0.52), 2.4)
		m.screen(Vector3(-13.0, 18.0, -34.6), Vector3(13.0, 18.0, -34.6), Vector3(13.0, 34.0, -34.6), Vector3(-13.0, 34.0, -34.6), Vector3(0, 0, -1))
		m.screen(Vector3(13.0, 18.0, 34.6), Vector3(-13.0, 18.0, 34.6), Vector3(-13.0, 34.0, 34.6), Vector3(13.0, 34.0, 34.6), Vector3(0, 0, 1))
	# Main pleated hotel & theater tower shaft (52..225.5 m): subtle stepped setbacks with pleated silver aluminum ribbons.
	var shaft := M.cham(47.4, 67.8, 3.6)
	m.tint = silver
	m.flood = Vector2(0.16, 0.28)
	m.prism(shaft, 52.0, 148.0, "kabukicho_pleat", "roof")
	m.flood = Vector2(0.32, 0.58)
	m.prism(shaft, 148.0, 225.6, "kabukicho_pleat", "roof")
	# Luminous horizontal setback ribbons that evoke cascading water terraces.
	for band: Array in [[52.0, WARM, 1.4], [104.0, ice, 1.1], [148.0, ice, 1.5], [192.0, pearl, 1.8], [225.2, pearl, 2.2]]:
		var y: float = band[0]
		if m.lod < 2:
			m.tint = pearl
			m.flood = Vector2(0.55, 0.55)
			m.cornice(shaft, y - 0.9, 1.1, 0.85, "kabukicho_fin")
		for i in shaft.size():
			var a := shaft[i]
			var b := shaft[(i + 1) % shaft.size()]
			var n := M.out_normal(shaft, i)
			var off := Vector3(n.x, 0, n.y) * (0.92 if m.lod < 2 else 0.25)
			m.gline(Vector3(a.x, y + 0.1, a.y) + off, Vector3(b.x, y + 0.1, b.y) + off, 0.24 if m.lod < 2 else 0.45, Vector3(n.x, 0, n.y), band[1], band[2])
	# Sculpted vertical pleated silver fins wrapping the main shaft & spraying upward into the iconic fountain crown.
	var fins_x: int = [9, 6, 3][m.lod]
	var fins_z: int = [11, 7, 4][m.lod]
	m.tint = pearl
	for sg: float in [-1.0, 1.0]:
		# North & South faces (-Z / +Z): undulating wave profile across the width.
		for i in fins_x:
			var t := -1.0 + 2.0 * (i + 0.5) / fins_x
			var x := t * 20.0
			var wave := 0.5 + 0.5 * cos(t * PI * 0.95)
			var top_y := 228.0 + 17.0 * wave + (3.0 if sg < 0.0 else -2.0) * t
			var proj := 1.1 + 0.8 * wave
			m.flood = Vector2(0.24, 0.92)
			m.box(Vector3(x, (52.0 + top_y) * 0.5, sg * (33.9 + proj * 0.5)), Vector3(1.15, top_y - 52.0, proj), "kabukicho_fin")
			if m.lod < 2 and i % 2 == 0:
				m.pt(Vector3(x, 226.4, sg * (34.4 + proj)), 0.28, ice, 7.5)
		# East & West faces (+X / -X): cascading fountain steps rising higher toward the center-north.
		for i in fins_z:
			var t := -1.0 + 2.0 * (i + 0.5) / fins_z
			var z := t * 29.0
			var wave := pow(maxf(0.0, cos((t + 0.12) * PI * 0.55)), 1.35)
			var top_y := 227.0 + 18.0 * wave
			var proj := 1.05 + 0.85 * wave
			m.flood = Vector2(0.22, 0.95)
			m.box(Vector3(sg * (23.7 + proj * 0.5), (52.0 + top_y) * 0.5, z), Vector3(proj, top_y - 52.0, 1.25), "kabukicho_fin")
	# Cascading fountain crown tiers rising above 225.6 m (225.6..245 m) with pearlescent evening uplighting.
	var crown_tiers := [
		[40.0, 56.0, 0.0, -2.0, 225.6, 232.0, 0.85, 1.05],
		[31.0, 44.0, 0.0, -4.0, 232.0, 238.5, 1.00, 1.20],
		[21.0, 30.0, 0.0, -5.5, 238.5, 244.5, 1.15, 1.35],
	]
	for ct: Array in crown_tiers:
		m.tint = pearl
		m.flood = Vector2(ct[6], ct[7])
		var p := M.cham(ct[0], ct[1], 3.2, ct[2], ct[3])
		m.prism(p, ct[4], ct[5], "kabukicho_fin", "roof")
		if m.lod < 2:
			for i in p.size():
				var a := p[i]
				var b := p[(i + 1) % p.size()]
				var n := M.out_normal(p, i)
				var off := Vector3(n.x, 0, n.y) * 0.12
				m.gline(Vector3(a.x, float(ct[5]) - 0.25, a.y) + off, Vector3(b.x, float(ct[5]) - 0.25, b.y) + off, 0.28, Vector3(n.x, 0, n.y), Color(0.92, 0.95, 1.0), 2.4)
	# Twin crown floodlight points & aviation beacons.
	m.pt(Vector3(-8.5, 245.2, -5.5), 0.55, Color(0.92, 0.96, 1.0), 9.0)
	m.pt(Vector3(8.5, 245.2, -5.5), 0.55, Color(0.92, 0.96, 1.0), 9.0)
	m.beacon(Vector3(0.0, 246.2, -16.0), 0.85)
	m.beacon(Vector3(0.0, 246.2, 6.0), 0.85)
	corner_beacons(m, 21.0, 31.0, 226.0, 0.0, 0.0, 0.65)
