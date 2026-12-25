extends RefCounted
## Museum, gates, wheel, resort and metro shells.
const Kit := preload("res://src/landmarks/dubai/dubai_kit.gd")
const IDS := ["museum", "gate", "frame", "atlantis", "wheel", "metro_station"]
const STEEL := Color(0.82, 0.84, 0.86, 0.10)
const GOLD := Color(0.90, 0.70, 0.30, 0.22)

static func has_id(id: String) -> bool: return id in IDS

static func build(id: String, b: Kit) -> void:
	match id:
		"museum": museum(b)
		"gate": gate(b)
		"frame": frame(b)
		"atlantis": atlantis(b)
		"wheel": wheel(b)
		"metro_station": metro_station(b)

## Eccentric ring on a planted mound. +X is the heavy end.
static func museum(b: Kit) -> void:
	var nu := b.pick(96, 40, 16)
	var nv := b.pick(28, 14, 6)
	var base := 9.0
	var rows: Array[PackedVector3Array] = []
	var uvs: Array[PackedVector2Array] = []
	for i in nu + 1:
		var a := TAU * i / nu - PI * 0.5
		var o := Vector2(cos(a) * 54.0, base + 34.0 + sin(a) * 34.0)
		var h := Vector2(-6.0 + cos(a) * 27.5, base + 37.0 + sin(a) * 15.5)
		var m := (o + h) * 0.5
		var r := (o - h) * 0.5
		var d := lerpf(12.0, 18.5, 0.5 + 0.5 * cos(a))
		var row := PackedVector3Array()
		var uv := PackedVector2Array()
		for j in nv + 1:
			var t := TAU * j / nv
			# A section flatter than an ellipse, with firm edges.
			var ct := signf(cos(t)) * pow(absf(cos(t)), 0.8)
			var st := signf(sin(t)) * pow(absf(sin(t)), 0.8)
			row.append(Vector3(m.x + r.x * ct, m.y + r.y * ct, d * st))
			uv.append(Vector2(a * 38.0, t * 13.0))
		rows.append(row)
		uvs.append(uv)
	var mid := rows[nu / 2]
	b.grid("script", rows, uvs, (mid[0] + mid[nv / 2]) * 0.5, Color.WHITE)
	# Mound with a cut-in entrance ring.
	b.rough = 1.0
	var n := b.pick(48, 20, 10)
	var prof := [[66.0, 44.0, -0.5], [58.0, 37.0, 6.0], [48.0, 29.0, 11.5], [36.0, 20.0, 15.5], [22.0, 11.0, 17.0]]
	for i in prof.size() - 1:
		b.wall("solid", Kit.ellipse(prof[i][0], prof[i][1], n), prof[i][2], Kit.ellipse(prof[i + 1][0], prof[i + 1][1], n), prof[i + 1][2], Color(0.33, 0.37, 0.22, 0.08))
	b.cap(Kit.ellipse(22.0, 11.0, n), 17.0, Color(0.33, 0.37, 0.22, 0.08))
	if b.lod < 2:
		b.rough = 0.4
		b.band(Kit.ellipse(66.0, 44.0, n), -0.6, 1.0, 0.8, Color(0.7, 0.7, 0.68, 0.10))

## Square arch in line with the Emirates pair; the passage runs along Z.
static func gate(b: Kit) -> void:
	b.style = "stone"
	b.rough = 0.7
	b.up_base = 0.0
	var h := 31.0
	var e := PackedVector2Array([Vector2(-h, 0), Vector2(-h, 60), Vector2(h, 60), Vector2(h, 0), Vector2(15.5, 0), Vector2(15.5, 44), Vector2(-15.5, 44), Vector2(-15.5, 0)])
	b.slab("glass", e, -h, h, "glass", Color(0.62, 0.60, 0.57, 0.16))
	var st := Color(0.72, 0.70, 0.66, 0.16)
	if b.lod < 2:
		for z: float in [-h, h]:
			var o := signf(z) * 0.6
			b.box(Vector3(0, 45.4, z + o), Vector3(15.5, 1.4, 0.7), st)
			b.box(Vector3(0, 58.6, z + o), Vector3(h, 1.4, 0.7), st)
			for x: float in [-h + 0.8, -15.5, 15.5, h - 0.8]:
				b.box(Vector3(x, 29, z + o), Vector3(0.9, 29, 0.7), st)
		b.style = "clear"
		b.flat("glass", Vector3(-15.5, 8, -h + 4), Vector3(15.5, 8, -h + 4), Vector3(15.5, 44, -h + 4), Vector3(-15.5, 44, -h + 4), Vector3.FORWARD, b._glass_col())
		b.prism("solid", Kit.rect(40, 40), -0.5, 0.6, st, st)
	if b.lod == 0:
		for z: float in [-h, h]:
			for i in 5:
				for x: float in [-23.2, 23.2]:
					b.box(Vector3(x, 8.0 + i * 11.0, z + signf(z) * 0.3), Vector3(7.0, 0.45, 0.4), st)

## 150 m by 95 m picture frame, clad in gold steel.
static func frame(b: Kit) -> void:
	b.rough = 0.32
	b.metal = 0.8
	var hx := 47.75
	var w := 5.6
	var d := 5.2
	b.style = "clear"
	for x: float in [-hx + w, hx - w]:
		b.box(Vector3(x, 75, 0), Vector3(w, 75, d), GOLD)
	b.box(Vector3(0, 143.6, 0), Vector3(hx - 2.0 * w, 6.4, d), GOLD)
	b.box(Vector3(0, 6.5, 0), Vector3(hx - 2.0 * w, 6.5, d + 4.0), GOLD)
	b.beacon(Vector3(hx - w, 151, 0))
	b.beacon(Vector3(-hx + w, 151, 0))
	if b.lod == 2:
		return
	for sg: float in [-1.0, 1.0]:
		var z := (d + 0.15) * sg
		for x: float in [-hx + w, hx - w]:
			b.flat("glass", Vector3(x - 1.8, 14, z), Vector3(x + 1.8, 14, z), Vector3(x + 1.8, 137, z), Vector3(x - 1.8, 137, z), Vector3(0, 0, sg), b._glass_col())
		b.flat("glass", Vector3(-36, 141, z), Vector3(36, 141, z), Vector3(36, 146.5, z), Vector3(-36, 146.5, z), Vector3(0, 0, sg), b._glass_col())
		# Inner light line around the opening.
		var l := Color(1.0, 0.86, 0.55, 0.72)
		b.box(Vector3(0, 136.9, z), Vector3(hx - 2.0 * w, 0.25, 0.2), l)
		for x: float in [-hx + 2.0 * w, hx - 2.0 * w]:
			b.box(Vector3(x, 75, z), Vector3(0.25, 62, 0.2), l)
		if b.lod == 0:
			# Interlaced rings and crossing straps over the cladding.
			var cells: Array[Vector2] = []
			for i in 13:
				cells.append(Vector2(-hx + w, 12.0 + i * 10.0))
				cells.append(Vector2(hx - w, 12.0 + i * 10.0))
			for i in range(-3, 4):
				cells.append(Vector2(i * 10.6, 143.6))
			for c in cells:
				for ring: Array in [[4.9, 0.0], [2.6, 0.2]]:
					var pr := PackedVector3Array()
					for j in 13:
						var a := TAU * j / 12.0
						pr.append(Vector3(c.x + cos(a) * ring[0], c.y + sin(a) * ring[0], z + sg * 0.15))
					b.path(pr, 0.28, 4, Color(0.98, 0.80, 0.42, 0.30))

## Coral resort: two stepped wings and a bridge around a pointed arch.
static func atlantis(b: Kit) -> void:
	b.style = "coral"
	b.rough = 0.85
	b.up_base = 0.0
	var c := Color(0.86, 0.60, 0.46, 0.20)
	# Arch block.
	var e := PackedVector2Array([Vector2(-46, 0), Vector2(-46, 78), Vector2(-30, 84), Vector2(30, 84), Vector2(46, 78), Vector2(46, 0), Vector2(14, 0), Vector2(14, 34)])
	var n := b.pick(8, 4, 2)
	for i in range(1, n):
		var k := float(i) / n
		e.append(Vector2(14.0 * cos(k * PI * 0.5), 34.0 + 25.0 * pow(sin(k * PI * 0.5), 0.8)))
	e.append(Vector2(0, 61))
	for i in range(n - 1, 0, -1):
		var k := float(i) / n
		e.append(Vector2(-14.0 * cos(k * PI * 0.5), 34.0 + 25.0 * pow(sin(k * PI * 0.5), 0.8)))
	e.append_array([Vector2(-14, 34), Vector2(-14, 0)])
	b.slab("glass", e, -12.0, 12.0, "glass", c)
	for sg: float in [-1.0, 1.0]:
		# Wings bend towards the sea and step down.
		var steps := [[66.0, 0.0, 22.0, 72.0], [106.0, 6.0, 22.0, 62.0], [144.0, 16.0, 20.0, 50.0], [178.0, 30.0, 18.0, 36.0]]
		for s: Array in steps:
			var r := Kit.rect(s[2], 11.0, Vector2(s[0] * sg, s[1]))
			b.prism("glass", r, 0.0, s[3], c, c)
			if b.lod < 2:
				b.band(r, s[3] - 0.5, 2.0, 0.6, c)
				var t := Kit.rect(3.2, 3.2, Vector2((s[0] + s[2]) * sg, s[1]))
				b.wall("solid", t, 0.0, t, s[3] + 7.0, c)
				b.wall("solid", t, s[3] + 7.0, Kit.xf(t, 0.04, 0, Vector2((s[0] + s[2]) * sg, s[1]) * 0.96), s[3] + 14.0, GOLD)
		for x: float in [22.0, 40.0]:
			var t := Kit.ellipse(4.0, 4.0, b.pick(12, 8, 4), Vector2(x * sg, 0))
			b.wall("solid", t, 80.0, t, 87.0, c)
			b.wall("solid", t, 87.0, Kit.xf(t, 0.05, 0, Vector2(x * sg, 0) * 0.95), 93.0, GOLD)
	b.box(Vector3(0, 6, 0), Vector3(196, 6, 24), c)

## 250 m observation wheel; it turns in local X/Y. Static mesh: one lap takes about 38 minutes in life.
static func wheel(b: Kit) -> void:
	var c := Vector3(0, 126, 0)
	var r := 119.0
	b.rough = 0.45
	b.metal = 0.2
	var n := b.pick(96, 48, 24)
	var white := Color(0.88, 0.90, 0.92, 0.28)
	var led := Color(0.62, 0.86, 1.0, 0.86)
	var led_gold := Color(1.0, 0.82, 0.48, 0.84)
	for z: float in [-3.4, 3.4]:
		for i in n:
			var a0 := TAU * i / n
			var a1 := TAU * (i + 1) / n
			var p0 := c + Vector3(cos(a0) * r, sin(a0) * r, z)
			var p1 := c + Vector3(cos(a1) * r, sin(a1) * r, z)
			b.tube(p0, p1, 1.3, 1.3, b.pick(6, 4, 3), white)
			if b.lod < 2 and i % 2 == 0:
				b.tube(p0, c + Vector3(cos(a1) * r, sin(a1) * r, -z), 0.4, 0.4, 4, white)
	# Dual luminous rim rings (ice-blue inner + champagne-gold outer accent), seen from every distance.
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		b.tube(c + Vector3(cos(a0), sin(a0), 0) * (r - 2.2), c + Vector3(cos(a1), sin(a1), 0) * (r - 2.2), 0.9, 0.9, 4 if b.lod < 2 else 3, led)
		b.tube(c + Vector3(cos(a0), sin(a0), 0) * (r + 1.4), c + Vector3(cos(a1), sin(a1), 0) * (r + 1.4), 0.55, 0.55, 4 if b.lod < 2 else 3, led_gold)
	# Luminous hub rings on both faces of the axle.
	var hn := b.pick(24, 14, 8)
	for z: float in [-10.0, 10.0]:
		for i in hn:
			var a0 := TAU * i / hn
			var a1 := TAU * (i + 1) / hn
			b.tube(c + Vector3(cos(a0) * 6.4, sin(a0) * 6.4, z), c + Vector3(cos(a1) * 6.4, sin(a1) * 6.4, z), 0.5, 0.5, 4, led_gold)
	# Cable spokes run to alternate hub flanges.
	var sp := b.pick(96, 48, 12)
	for i in sp:
		var a := TAU * i / sp
		b.tube(c + Vector3(cos(a) * 5.0, sin(a) * 5.0, 9.0 if i % 2 == 0 else -9.0), c + Vector3(cos(a), sin(a), 0) * (r - 1.0), 0.12 if b.lod == 0 else 0.25, 0.12 if b.lod == 0 else 0.25, 3, white)
	b.tube(c + Vector3(0, 0, -20), c + Vector3(0, 0, 20), 5.0, 5.0, b.pick(20, 10, 6), white)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			b.tube(Vector3(52 * sx, 0, 44 * sz), c + Vector3(2.5 * sx, -1, 17 * sz), 4.2, 2.8, b.pick(16, 8, 4), Color(0.90, 0.90, 0.92, 0.36))
	# Glowing observation pods outside the rim.
	var pods := b.pick(48, 48, 24)
	for i in pods:
		var a := TAU * (i + 0.5) / pods
		var p := c + Vector3(cos(a), sin(a), 0) * (r + 3.6)
		if b.lod == 0:
			var ring := Kit.round_rect(2.1, 3.6, 1.8, 3, Vector2(p.x, p.z))
			b.style = "clear"
			b.wall("glass", ring, p.y - 1.4, ring, p.y + 1.4)
			b.cap(ring, p.y + 1.4, led_gold)
			b.cap(ring, p.y - 1.4, white, false)
			b.glow(p, 1.35, Color(1.0, 0.86, 0.58))
		elif b.lod == 1:
			b.box(p, Vector3(2.0, 1.6, 3.4), Color(0.95, 0.90, 0.80, 0.62))
			b.glow(p, 1.5, Color(1.0, 0.86, 0.58))
		else:
			b.glow(p, 2.0, Color(1.0, 0.86, 0.58))
	b.beacon(c + Vector3.UP * 125.0)
	b.wall("solid", Kit.ellipse(78, 56, b.pick(32, 16, 8)), -3.0, Kit.ellipse(76, 54, b.pick(32, 16, 8)), 5.0, Color(0.75, 0.73, 0.70, 0.06))
	b.cap(Kit.ellipse(76, 54, b.pick(32, 16, 8)), 5.0, Color(0.70, 0.68, 0.64, 0.06))

## Golden mother-of-pearl shell over an elevated platform. X runs along the track; rails sit at y = 11.
static func metro_station(b: Kit) -> void:
	b.rough = 0.30
	b.metal = 0.75
	var nu := b.pick(48, 20, 8)
	var nv := b.pick(18, 8, 4)
	var gold := Color(0.80, 0.62, 0.36, 0.17)
	var len_h := 60.0
	var shape := func(u: float, v: float, off: float) -> Vector3:
		var k := pow(maxf(1.0 - u * u, 0.0), 0.62)
		var a := v * 1.95
		return Vector3(u * len_h, 8.4 + (12.6 * pow(maxf(1.0 - u * u, 0.0), 0.45) + off) * (cos(a) * 0.5 + 0.5) * 1.0 + 0.4, (13.4 * k + off) * sin(a) / sin(1.6))
	# Overlapping leaves: a long shell over the middle and a lower one towards each end, with lit slits between them.
	for leaf: Array in [[-0.62, 0.62, 0.8], [-0.985, -0.58, 0.0], [0.58, 0.985, 0.0]]:
		for inside in 2:
			var rows: Array[PackedVector3Array] = []
			var uvs: Array[PackedVector2Array] = []
			var m := maxi(int(nu * (leaf[1] - leaf[0]) * 0.5), 3)
			for i in m + 1:
				var u := lerpf(leaf[0], leaf[1], float(i) / m)
				var row := PackedVector3Array()
				var uv := PackedVector2Array()
				for j in nv + 1:
					var v := 2.0 * j / nv - 1.0
					row.append(shape.call(u, v, leaf[2] - 0.25 * inside))
					uv.append(Vector2(u * 60.0, v * 14.0))
				rows.append(row)
				uvs.append(uv)
			b.grid("solid", rows, uvs, Vector3((leaf[0] + leaf[1]) * 30.0, 8, 0), gold if inside == 0 else Color(0.95, 0.80, 0.55, 0.34), inside == 1)
			if inside == 0 and b.lod == 0:
				for i in range(0, m + 1, 3):
					b.path(rows[i], 0.16, 4, Color(0.92, 0.78, 0.52, 0.12))
			if b.lod == 2:
				break
	# Platform, concourse and piers.
	b.rough = 0.7
	b.metal = 0.0
	var conc := Color(0.76, 0.74, 0.70, 0.06)
	b.box(Vector3(0, 9.4, 0), Vector3(49, 0.9, 8.6), conc)
	if b.lod < 2:
		b.style = "clear"
		b.up_base = -1000.0
		var g := Kit.round_rect(46.0, 8.4, 8.0, b.pick(6, 3, 1))
		b.wall("glass", g, 4.6, g, 8.6)
		b.cap(g, 4.6, conc, false)
		var g2 := Kit.round_rect(50.0, 9.6, 9.0, b.pick(6, 3, 1))
		b.wall("glass", g2, 10.3, g2, 13.0)
		for x: float in [-45.0, -15.0, 15.0, 45.0]:
			b.tube(Vector3(x, 0, 0), Vector3(x, 6.5, 0), 1.1, 1.1, b.pick(14, 8, 4), conc)
			b.tube(Vector3(x, 6.5, 0), Vector3(x, 8.6, 0), 1.1, 3.6, b.pick(14, 8, 4), conc)
