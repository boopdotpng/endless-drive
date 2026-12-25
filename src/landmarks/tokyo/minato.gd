extends RefCounted
## Roppongi, Toranomon and Azabudai towers: the modern accents of the map.
const M := preload("res://src/landmarks/tokyo/tk_mesh.gd")
const S := preload("res://src/landmarks/tokyo/shinjuku.gd")

static func rounded(hx: float, hz: float, r: float, seg: int, cx := 0.0, cz := 0.0) -> PackedVector2Array:
	var o := PackedVector2Array()
	for q in 4:
		var c := Vector2((hx - r) * [1, -1, -1, 1][q], (hz - r) * [1, 1, -1, -1][q])
		for i in seg + 1:
			var a := (q + float(i) / seg) * PI / 2
			o.append(Vector2(cx, cz) + c + Vector2(cos(a), sin(a)) * r)
	return o

static func tier(m: M, a: PackedVector2Array, y0: float, b: PackedVector2Array, y1: float, s: String, smooth := true) -> void:
	m.loft([M.ring(a, y0), M.ring(b, y1)], s, smooth)

## Slab edges standing out from a tapering wall: gives curtain walls and balconies real depth close up.
static func belts(m: M, a: PackedVector2Array, y0: float, b: PackedVector2Array, y1: float, step: float, h: float, out: float, s := "metal") -> void:
	if m.lod > 0:
		return
	var n := int((y1 - y0) / step)
	for i in range(1, n):
		var t := i * step / (y1 - y0)
		var p := PackedVector2Array()
		for k in a.size():
			p.append(a[k].lerp(b[k], t))
		m.cornice(p, y0 + i * step, h, out, s)

## Mori Tower: a broad drum of layered plates like armour, in steps towards the roof.
static func mori_plan(k: float) -> PackedVector2Array:
	var o := PackedVector2Array()
	for i in 48:
		var a := TAU * i / 48.0
		# Four swelling faces with seams between them; a little wider along x.
		var r := 1.0 / pow(pow(absf(cos(a)), 3.2) + pow(absf(sin(a)), 3.2), 1.0 / 3.2)
		r = lerpf(1.0, r, 0.55)
		o.append(Vector2(cos(a) * r * 41.0, sin(a) * r * 43.0) * k)
	return o

static func mori(m: M) -> void:
	m.tint = Color(0.50, 0.55, 0.60)
	m.flood = Vector2(0.05, 0.02)
	m.prism(M.scaled(mori_plan(1.0), 1.12, 1.12), -2, 24, "lobby")
	var steps := [[24.0, 1.0, 118.0, 1.0], [118.0, 0.975, 176.0, 0.965], [176.0, 0.93, 214.0, 0.90], [214.0, 0.86, 232.0, 0.82]]
	for i in steps.size():
		var t: Array = steps[i]
		tier(m, mori_plan(t[1]), t[0], mori_plan(t[3]), t[2], "mori")
		m.cap(mori_plan(t[3]), t[2], "roof")
		belts(m, mori_plan(t[1]), t[0], mori_plan(t[3]), t[2], 8.4, 0.5, 0.35)
	m.tint = Color(0.70, 0.73, 0.76)
	if m.lod < 2:
		# Raised metal seams between the plates.
		for q in 8:
			for t: Array in steps:
				var p := mori_plan(t[1] + 0.012)[int((q * 6 + 3) % 48)]
				var p2 := mori_plan(t[3] + 0.012)[int((q * 6 + 3) % 48)]
				m.bar(Vector3(p.x, t[0], p.y), Vector3(p2.x, t[2], p2.y), 1.8, "metal")
	m.flood = Vector2(0.55, 0.48)
	m.prism(M.ngon(24, 24), 232, 238, "louver")
	# Observation floor glows a little brighter than the offices.
	if m.lod < 2:
		var r := mori_plan(0.872)
		for i in 48:
			var j := (i + 1) % 48
			var n := M.out_normal(r, i)
			m.gq(Vector3(r[i].x, 214.5, r[i].y), Vector3(r[j].x, 214.5, r[j].y), Vector3(r[j].x, 218.5, r[j].y), Vector3(r[i].x, 218.5, r[i].y), Vector3(n.x, 0, n.y), Color(1.0, 0.86, 0.62), 0.95)
	S.corner_beacons(m, 22, 22, 232)

## Midtown Tower: a pale slab of fine vertical louvres with planes that fold at the corners.
static func midtown(m: M) -> void:
	m.tint = Color(0.64, 0.66, 0.67)
	m.prism(M.rect(78, 60), -2, 14, "lobby")
	var a := M.cham(74, 57, 7)
	var b := M.cham(70, 53, 9)
	tier(m, a, 14, b, 238, "midtown", false)
	m.cap(b, 238, "roof")
	m.ribs(M.cham(70.4, 53.4, 9), 14, 238, 8.4, 0.5, 1.2 if m.lod == 0 else 0.4, "metal")
	m.prism(M.rect(54, 38), 238, 248.1, "louver")
	S.corner_beacons(m, 32, 24, 239)

## Toranomon Hills, first tower: a faceted glass block whose top is cut on the slant, with the avenue running beneath.
static func tora_mori(m: M) -> void:
	m.tint = Color(0.42, 0.50, 0.56)
	m.prism(PackedVector2Array([Vector2(71, -47), Vector2(-6, -43), Vector2(-37, -27), Vector2(-64, -36), Vector2(-80, -7), Vector2(-74, 44), Vector2(80, 47)]), -2, 24, "lobby")
	var a := M.cham(74, 62, 8, 8, 4)
	var b := M.cham(66, 54, 12, 8, 4)
	tier(m, a, 24, b, 190, "glass", false)
	belts(m, a, 24, b, 190, 12.3, 0.35, 0.25)
	# Sloping crown: the roof drops from one corner.
	var top := PackedVector3Array()
	for p in b:
		top.append(Vector3(p.x, 238.5 + (p.x - 8.0) * 0.36 - (p.y - 4.0) * 0.36, p.y))
	m.loft([M.ring(b, 190), top], "glass")
	m.tint = Color(0.4, 0.42, 0.44)
	for i in range(1, 7):
		var n := (top[i] - top[0]).cross(top[i + 1] - top[0]).normalized()
		m.quad(m.body, top[0], top[i], top[i + 1], top[i + 1], [n if n.y > 0 else -n], [Vector2(0, 0)], [Vector2(m.style("metal"), 0.1)], Color(m.tint, m.seed))
	for p in top:
		m.beacon(p + Vector3.UP, 0.6)

static func tora_business(m: M) -> void:
	m.tint = Color(0.46, 0.52, 0.56)
	m.prism(M.rect(84, 80), -2, 26, "dept")
	var p := M.cham(60, 56, 5)
	m.prism(p, 26, 178, "glass")
	m.tint = Color(0.75, 0.76, 0.76)
	for i in 4:
		m.cornice(p, 60.0 + i * 38.0, 1.2, 0.6, "metal")
	m.prism(M.rect(40, 36), 178, 185.4, "louver")
	S.corner_beacons(m, 28, 26, 179)

static func tora_residence(m: M) -> void:
	m.tint = Color(0.50, 0.54, 0.56)
	m.prism(M.rect(60, 45), -2, 16, "lobby")
	var a := M.cham(46, 38, 6)
	var b := M.cham(40, 34, 9)
	m.prism(a, 16, 170, "flats", "")
	tier(m, a, 170, b, 214, "flats", false)
	belts(m, a, 16, a, 170, 3.2, 1.0, 0.9, "plaster")
	belts(m, a, 170, b, 214, 3.2, 1.0, 0.9, "plaster")
	m.cap(b, 214, "roof")
	m.prism(M.rect(24, 18), 214, 221.5, "louver")
	S.corner_beacons(m, 18, 14, 215)

## Station Tower: two tall blades that part near the top around a lit gap.
static func tora_station(m: M) -> void:
	m.tint = Color(0.44, 0.50, 0.55)
	m.prism(PackedVector2Array([Vector2(-40, -34), Vector2(-64, 41), Vector2(64, 41), Vector2(60, -38)]), -2, 30, "dept")
	for sg: float in [-1.0, 1.0]:
		var a := M.cham(34, 58, 6, sg * 19, 0)
		var b := M.cham(31, 50, 10, sg * 17, 0)
		tier(m, a, 30, b, 205, "glass", false)
		belts(m, a, 30, b, 205, 12.3, 0.35, 0.25)
		var c := M.cham(24, 40, 10, sg * 20, 0)
		tier(m, b, 205, c, 265.8 if sg > 0 else 250.0, "glass", false)
		m.cap(c, 265.8 if sg > 0 else 250.0, "roof")
		m.beacon(Vector3(sg * 20, 267, 0), 0.8)
	m.tint = Color(0.40, 0.42, 0.45)
	m.prism(M.rect(10, 44), 30, 232, "glass_v")
	m.gq(Vector3(-5, 232.2, -20), Vector3(5, 232.2, -20), Vector3(5, 232.2, 20), Vector3(-5, 232.2, 20), Vector3.UP, Color(1.0, 0.86, 0.62), 1.0)

## Azabudai: 325 m, soft square plan with waisted sides; the crown opens in four petals.
static func azabu_plan(k: float, waist: float) -> PackedVector2Array:
	var o := PackedVector2Array()
	for i in 48:
		var a := TAU * i / 48.0
		var r := 1.0 / pow(pow(absf(cos(a)), 7.0) + pow(absf(sin(a)), 7.0), 1.0 / 7.0)
		r *= 1.0 - waist * pow(maxf(cos(a * 4.0), 0.0), 2.0)
		o.append(Vector2(cos(a), sin(a)) * r * 35.0 * k)
	return o

static func azabudai(m: M) -> void:
	m.tint = Color(0.52, 0.58, 0.62)
	m.prism(azabu_plan(1.06, 0.03), -2, 20, "lobby")
	var ks := [[20.0, 1.0, 0.03], [90.0, 1.03, 0.025], [190.0, 1.0, 0.03], [260.0, 0.94, 0.05], [296.0, 0.88, 0.08]]
	var rings := []
	for k: Array in ks:
		rings.append(M.ring(azabu_plan(k[1], k[2]), k[0]))
	m.loft(rings, "glass", true)
	m.cap(azabu_plan(0.88, 0.08), 296, "roof")
	for i in ks.size() - 1:
		belts(m, azabu_plan(ks[i][1], ks[i][2]), ks[i][0], azabu_plan(ks[i + 1][1], ks[i + 1][2]), ks[i + 1][0], 12.3, 0.4, 0.3)
	# Four petals curling in at the top, softly washed with champagne-pearl evening uplighting.
	var base := azabu_plan(0.88, 0.08)
	for q in 4:
		var lo := PackedVector3Array()
		var mi := PackedVector3Array()
		var hi := PackedVector3Array()
		for i in 11:
			var p := base[(q * 12 + 1 + i) % 48]
			var h := 1.0 - pow(absf(i - 5) / 5.0, 2.4)
			lo.append(Vector3(p.x, 296, p.y))
			mi.append(Vector3(p.x * 0.96, 296 + 16.0 * h, p.y * 0.96))
			hi.append(Vector3(p.x * 0.84, 296 + 29.2 * h, p.y * 0.84))
		m.flood = Vector2(0.45, 0.88)
		m.loft([lo, mi, hi], "glass_v", false, false)
		if m.lod < 2:
			m.tint = Color(0.88, 0.86, 0.82)
			m.flood = Vector2(0.95, 0.95)
			for i in 10:
				m.bar(hi[i], hi[i + 1], 0.8, "metal")
			m.tint = Color(0.52, 0.58, 0.62)
		m.pt(hi[5] + Vector3.UP * 0.4, 0.45, Color(1.0, 0.88, 0.68), 8.5)
		m.beacon(hi[5] + Vector3.UP, 0.9)
	m.flood = Vector2(0.35, 0.45)
	m.prism(M.rect(30, 30), 296, 308, "louver")
	if m.lod < 2:
		m.tint = Color(0.72, 0.74, 0.75)
		for q in 4:
			for o: int in [1, 11]:
				var j := (q * 12 + o) % 48
				for i in ks.size() - 1:
					m.bar(rings[i][j] * Vector3(1.006, 1, 1.006), rings[i + 1][j] * Vector3(1.006, 1, 1.006), 1.1, "metal")

static func azabu_home(m: M, hx: float, hz: float, h: float) -> void:
	m.tint = Color(0.56, 0.58, 0.58)
	m.prism(rounded(hx + 1, hz + 1, 5, 2), -2, 14, "lobby")
	var seg := 4 if m.lod == 0 else 2
	var rings := []
	for k: Array in [[14.0, 0.94], [h * 0.3, 1.0], [h * 0.62, 0.92], [h * 0.82, 0.96], [h - 6.0, 0.86]]:
		rings.append(M.ring(rounded(hx * k[1], hz * k[1], 7.0, seg), k[0]))
	m.loft(rings, "flats", true)
	if m.lod == 0:
		var ks := [[14.0, 0.94], [h * 0.3, 1.0], [h * 0.62, 0.92], [h * 0.82, 0.96], [h - 6.0, 0.86]]
		for i in 4:
			belts(m, rounded(hx * ks[i][1], hz * ks[i][1], 7.0, 2), ks[i][0], rounded(hx * ks[i + 1][1], hz * ks[i + 1][1], 7.0, 2), ks[i + 1][0], 6.4, 1.0, 0.8, "plaster")
	m.cap(rounded(hx * 0.86, hz * 0.86, 7.0, seg), h - 6, "roof")
	m.prism(M.rect(hx, hz), h - 6, h, "louver")
	S.corner_beacons(m, hx * 0.7, hz * 0.7, h - 5)

static func azabu_a(m: M) -> void: azabu_home(m, 28, 19, 237.2)
static func azabu_b(m: M) -> void: azabu_home(m, 31, 20.5, 262.8)
