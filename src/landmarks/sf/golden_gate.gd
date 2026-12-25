extends RefCounted
## Golden Gate Bridge at true size. Model -Z points along the bridge to Marin, +X to the bay; y = 0 is sea level, origin mid-span.
## s = metres along the bridge from mid-span, positive to Marin (z = -s). Towers at s = +-640, side spans of 343 m.
const M := preload("res://src/landmarks/sf/sf_mesh.gd")
const ORANGE := Color(0.76, 0.265, 0.175)
const DEEP := Color(0.66, 0.225, 0.155)
const CONCRETE := Color(0.70, 0.655, 0.575)
const ASPHALT := Color(0.24, 0.235, 0.24)
const LAMP := Color(1.0, 0.56, 0.18)
const MAIN := 640.0
const SIDE := 983.0                    ## Pylons S1 and N1.
const PYLON2 := 1094.0                 ## Pylon S2 past the arch over the fort; N2 past the north anchorage.
const S_END := -1312.0
const N_END := 1394.0
const SECTIONS := 16
const CX := 13.72                      ## Cables, trusses and tower legs.
const ROAD := 9.45                     ## Half roadway.
const TOP := 227.4
const SAG_Y := 84.0
const PANEL := 7.62
const ROPE := 15.24
const TOWERS: Array[float] = [-640.0, 640.0]

## Centre line of the approaches (x, s) where they leave the straight.
const SOUTH: PackedFloat32Array = [0, -1128, 0.6, -1141, 1.4, -1153, 2.8, -1165.5, 4.6, -1177.2, 6.7, -1189, 10, -1202.3, 14.1, -1216.8, 18.6, -1230.2, 23.8, -1243.7, 29.3, -1256.3, 35.7, -1269.5, 42.8, -1284.4, 58.8, -1312]
const NORTH: PackedFloat32Array = [0, 1087, -0.4, 1177, -0.6, 1210, -1.3, 1224, -2.3, 1238.5, -3.8, 1253.9, -6.1, 1268.3, -9.2, 1283.1, -12.7, 1297.3, -17.1, 1312, -22.1, 1325.8, -28.5, 1341.3, -35.2, 1355.2, -41.6, 1367.6, -49.6, 1380.4, -57, 1394]

## Road surface above the sea: follows the baked SF road profile when opts.deck is given, otherwise the standalone arch.
static func road_y(s: float, deck := {}) -> float:
	if not deck.is_empty():
		var t: PackedFloat32Array = deck.t
		var y: PackedFloat32Array = deck.y
		var q: float = s + float(deck.ds)
		if q <= t[0]:
			return y[0]
		if q >= t[t.size() - 1]:
			return y[y.size() - 1]
		var lo := 0
		var hi := t.size() - 1
		while hi - lo > 1:
			var mid := (lo + hi) >> 1
			if t[mid] <= q:
				lo = mid
			else:
				hi = mid
		return lerpf(y[lo], y[hi], (q - t[lo]) / maxf(t[hi] - t[lo], 1e-4))
	var a := absf(s)
	if a <= MAIN:
		return 79.2 - 4.0 * (a / MAIN) ** 2
	return 75.2 - (a - MAIN) * (0.0165 if a < 1100.0 else 0.0165) + (maxf(a - 1000.0, 0.0) ** 2 * (0.000022 if s < 0.0 else 0.00006))

static func cable_y(s: float, deck := {}) -> float:
	var a := absf(s)
	if a <= MAIN:
		var sag := minf(SAG_Y, road_y(0.0, deck) + 4.8) if not deck.is_empty() else SAG_Y
		return lerpf(sag, TOP - 1.0, (a / MAIN) ** 2)
	var t := (a - MAIN) / (SIDE - MAIN)
	return lerpf(TOP - 1.0, road_y(SIDE, deck) + 2.0, t) - 41.0 * t * (1.0 - t)

## Point on the centre line at road height, and the unit vector to the right (+x side).
static func at(s: float, deck := {}) -> Transform3D:
	var x := 0.0
	var d := Vector2(0, 1)
	var c := SOUTH if s < 0.0 else NORTH
	for i in range(0, c.size() - 2, 2):
		var lo := minf(c[i + 1], c[i + 3])
		var hi := maxf(c[i + 1], c[i + 3])
		if s >= lo and s <= hi and hi > lo:
			x = lerpf(c[i], c[i + 2], (s - c[i + 1]) / (c[i + 3] - c[i + 1]))
			var k := Vector2(c[i + 2] - c[i], c[i + 3] - c[i + 1]).normalized()
			d = k if k.y > 0.0 else -k
	var f := Vector3(d.x, 0, -d.y)
	return Transform3D(Basis(f.cross(Vector3.UP), Vector3.UP, -f), Vector3(x, road_y(s, deck), -s))

static func road_lines() -> Dictionary:
	var a := PackedVector3Array()
	var b := PackedVector3Array()
	var s := S_END
	while s < N_END + 1.0:
		var t := at(minf(s, N_END))
		a.append(t * Vector3(4.7, 0, 0))
		b.append(t * Vector3(-4.7, 0, 0))
		s += 12.0 if absf(s) > 1080.0 else 24.0
	b.reverse()
	return {"south_to_north": a, "north_to_south": b}

static func build(m: M) -> void:
	var lo := S_END
	var hi := N_END
	if m.opts.has("section"):
		var w := (N_END - S_END) / SECTIONS
		lo = S_END + w * m.opts.section
		hi = lo + w
	deck(m, lo, hi)
	for sg in TOWERS:
		if sg >= lo and sg < hi:
			tower(m, sg)
	cables(m, lo, hi)
	lamps(m, lo, hi)
	approaches(m, lo, hi)

static func deck(m: M, lo: float, hi: float) -> void:
	var step: float = [PANEL, PANEL * 3, PANEL * 9][m.lod]
	var i0 := ceili((lo - S_END) / step)
	var i := i0
	while S_END + step * i < hi and S_END + step * i < N_END - 1.0:
		var s0 := S_END + step * i
		var s1 := minf(s0 + step, N_END)
		_bay(m, s0, s1, i)
		i += 1

static func _bay(m: M, s0: float, s1: float, i: int) -> void:
	var dk: Dictionary = m.opts.get("deck", {})
	var a := at(s0 + 0.01, dk)
	var b := at(s1 - 0.01, dk)
	var p := func(x: float, y: float, end: int) -> Vector3: return (a if end == 0 else b) * Vector3(x, y, 0)
	var lit := 0.10
	m.flood = Vector2(0.16, 0.16)
	m.tint = ASPHALT
	m.bq(p.call(-ROAD, -0.25, 0), p.call(ROAD, -0.25, 0), p.call(ROAD, -0.25, 1), p.call(-ROAD, -0.25, 1), Vector3.UP, "roof")
	if m.opts.get("road", false):
		var u := [Vector2(-ROAD, s0), Vector2(ROAD, s0), Vector2(ROAD, s1), Vector2(-ROAD, s1)]
		m.quad(m.road, p.call(-ROAD, 0, 0), p.call(ROAD, 0, 0), p.call(ROAD, 0, 1), p.call(-ROAD, 0, 1), [Vector3.UP], u, [Vector2(ROAD, 6)], Color(0, 0, 0))
	for sg: float in [-1.0, 1.0]:
		var side: Vector3 = a.basis.x * sg
		# Sidewalk outside the kerb, and the deep steel edge below it.
		m.tint = Color(0.62, 0.55, 0.49)
		m.flood = Vector2(0.14, 0.14)
		m.bq(p.call(sg * ROAD, 0.17, 0), p.call(sg * 13.2, 0.17, 0), p.call(sg * 13.2, 0.17, 1), p.call(sg * ROAD, 0.17, 1), Vector3.UP, "stone")
		if m.lod == 0:
			m.bq(p.call(sg * ROAD, -0.25, 0), p.call(sg * ROAD, 0.17, 0), p.call(sg * ROAD, 0.17, 1), p.call(sg * ROAD, -0.25, 1), -side, "stone")
		m.tint = ORANGE
		m.flood = Vector2(lit, 0.2)
		m.bq(p.call(sg * 13.2, -1.5, 0), p.call(sg * 13.2, -1.5, 1), p.call(sg * 13.2, 0.45, 1), p.call(sg * 13.2, 0.45, 0), side, "gg")
		# Railings.
		if m.lod < 2:
			var n := roundf((s1 - s0) / 0.155)
			m.panel(p.call(sg * 13.1, 0.17, 0), p.call(sg * 13.1, 0.17, 1), p.call(sg * 13.1, 1.52, 1), p.call(sg * 13.1, 1.52, 0), side, n, 1, 1, 0.34, 0.22)
			m.panel(p.call(sg * 9.75, 0.17, 0), p.call(sg * 9.75, 0.17, 1), p.call(sg * 9.75, 1.30, 1), p.call(sg * 9.75, 1.30, 0), side, n, 1, 1, 0.22, 0.24)
		else:
			m.bq(p.call(sg * 13.2, 0.45, 0), p.call(sg * 13.2, 0.45, 1), p.call(sg * 13.2, 1.1, 1), p.call(sg * 13.2, 1.1, 0), side, "gg")
		if m.lod == 0:
			for r: Array in [[13.1, 1.56, 0.14], [9.75, 1.32, 0.11]]:
				var q0: Vector3 = p.call(sg * r[0], r[1], 0)
				var q1: Vector3 = p.call(sg * r[0], r[1], 1)
				var w: Vector3 = a.basis.x * r[2] * 0.5
				m.bq(q0 - w, q0 + w, q1 + w, q1 - w, Vector3.UP, "gg")
				m.bq(q0 - w - Vector3.UP * 0.1, q1 - w - Vector3.UP * 0.1, q1 - w, q0 - w, -a.basis.x, "gg")
				m.bq(q0 + w - Vector3.UP * 0.1, q1 + w - Vector3.UP * 0.1, q1 + w, q0 + w, a.basis.x, "gg")
				m.bar(p.call(sg * r[0], 0.1, 0), p.call(sg * r[0], r[1], 0), 0.15, "gg")
	# Stiffening trusses: the bridge's long lattice line from the water.
	var deep := 7.62
	var y1 := -1.35
	var y0 := y1 - deep
	m.tint = DEEP
	m.ao = Vector2(0.35, 0.35)
	m.flood = Vector2(0.05, 0.05)
	m.bq(p.call(-13.2, -1.5, 0), p.call(13.2, -1.5, 0), p.call(13.2, -1.5, 1), p.call(-13.2, -1.5, 1), Vector3.DOWN, "gg_plate")
	m.ao = Vector2.ONE
	for sg: float in [-1.0, 1.0]:
		var x := sg * CX
		var out: Vector3 = a.basis.x * sg
		m.tint = ORANGE
		if m.lod == 0:
			m.flood = Vector2(0.10, 0.16)
			m.bar(p.call(x, y1, 0), p.call(x, y1, 1), 0.75, "gg", 0.95)
			m.bar(p.call(x, y0, 0), p.call(x, y0, 1), 0.75, "gg", 0.95)
			m.bar(p.call(x, y0, 0), p.call(x, y1, 0), 0.42, "gg")
			var up := i % 2 == 0
			m.bar(p.call(x, y0 if up else y1, 0), p.call(x, y1 if up else y0, 1), 0.52, "gg")
		else:
			for y: float in [y1, y0]:
				m.bq(p.call(x, y - 0.5, 0), p.call(x, y - 0.5, 1), p.call(x, y + 0.5, 1), p.call(x, y + 0.5, 0), out, "gg")
			var k := roundf((s1 - s0) / (PANEL * 2.0) + 0.01) if m.lod == 2 else (s1 - s0) / (PANEL * 2.0)
			m.panel(p.call(x, y0, 0), p.call(x, y0, 1), p.call(x, y1, 1), p.call(x, y1, 0), out, k, 1, 0, 0.055, 0.10)
	if m.lod == 0:
		m.tint = DEEP
		m.ao = Vector2(0.5, 0.5)
		m.flood = Vector2(0.03, 0.03)
		m.bar(p.call(-CX, -2.3, 0), p.call(CX, -2.3, 0), 0.5, "gg", 1.7)
		m.bar(p.call(-CX, y0, 0), p.call(CX, y0, 0), 0.4, "gg", 0.5)
		m.bar(p.call(-CX if i % 2 == 0 else CX, y0, 0), p.call(CX if i % 2 == 0 else -CX, y0, 1), 0.35, "gg", 0.4)
		for x: float in [-6.5, 0.0, 6.5]:
			m.bar(p.call(x, -1.9, 0), p.call(x, -1.9, 1), 0.4, "gg", 0.7)
		m.ao = Vector2.ONE
	elif m.lod == 1:
		m.panel(p.call(-CX, y0, 0), p.call(CX, y0, 0), p.call(CX, y0, 1), p.call(-CX, y0, 1), Vector3.DOWN, 2, (s1 - s0) / 14.0, 0, 0.05, 0.03)

# ------------------------------------------------------------------ towers
## Legs: [from, to, across the bridge, along the bridge, flood at the foot, flood at the top].
const LEGS := [[13.4, 21.0, 10.2, 16.4, 0.20, 0.20], [21.0, 74.0, 8.8, 14.6, 0.16, 0.34], [74.0, 123.0, 8.4, 12.8, 0.92, 0.52],
	[123.0, 162.0, 7.5, 11.2, 0.66, 0.40], [162.0, 195.0, 6.6, 9.6, 0.50, 0.30], [195.0, 224.6, 5.8, 8.2, 0.40, 0.26]]
## Portal struts above the road: [underside, top].
const STRUTS := [[110.5, 122.0], [151.0, 161.2], [184.6, 194.2], [213.8, 223.2]]

static func tower(m: M, s: float) -> void:
	var z := -s
	# Foundations.
	m.tint = CONCRETE
	m.ao = Vector2(0.45, 1.0)
	m.flood = Vector2(0.25, 0.12)
	if s < 0.0:
		var ring := PackedVector2Array()
		var n := 28 if m.lod == 0 else 14
		for i in n:
			ring.append(Vector2(cos(TAU * i / n) * 45.0, z + sin(TAU * i / n) * 23.5))
		m.prism(ring, -10.0, 4.6, "concrete", "concrete")
		m.cornice(ring, 3.6, 1.2, 0.6, "stone")
		m.prism(M.cham(46, 26, 6, 0, z), 4.0, 11.0, "flute", "stone")
	else:
		m.prism(M.cham(50, 27, 6, 0, z), -10.0, 11.0, "flute", "stone")
	m.prism(M.cham(43, 21, 4, 0, z), 11.0, 13.4, "stone", "stone")
	m.ao = Vector2.ONE
	for sg: float in [-1.0, 1.0]:
		_leg(m, sg * CX, z)
		m.beacon(Vector3(sg * CX, TOP + 1.6, z), 0.9)
		m.tint = ORANGE
	_below(m, z)
	for i in STRUTS.size():
		_strut(m, z, STRUTS[i][0], STRUTS[i][1], LEGS[i + 2][2], i)
	# Walkways round the outside of the legs, at the sidewalk.
	var y := road_y(s, m.opts.get("deck", {}))
	m.tint = ORANGE
	m.flood = Vector2(0.3, 0.3)
	for sg: float in [-1.0, 1.0]:
		var x := sg * (CX + 5.6)
		m.box(Vector3(x, y - 0.25, z), Vector3(3.4, 0.8, 21.0), "gg", true)
		for q: float in [-1.0, 1.0]:
			m.box(Vector3(sg * (CX + 3.0), y - 0.25, z + q * 8.8), Vector3(6.0, 0.8, 3.2), "gg", true)
			if m.lod == 0:
				var c := Vector3(sg * (CX + 6.0), y + 0.15, z + q * 10.4)
				m.panel(c, Vector3(sg * (CX - 0.6), c.y, c.z), Vector3(sg * (CX - 0.6), c.y + 1.35, c.z), c + Vector3.UP * 1.35, Vector3(0, 0, q), 42, 1, 1, 0.34, 0.25)
		if m.lod == 0:
			var o := Vector3(sg * (CX + 7.2), y + 0.15, z)
			m.panel(o + Vector3(0, 0, -10.4), o + Vector3(0, 0, 10.4), o + Vector3(0, 1.35, 10.4), o + Vector3(0, 1.35, -10.4), Vector3(sg, 0, 0), 134, 1, 1, 0.34, 0.25)
		# Flood lamps at the foot of the legs, aimed up.
		if m.lod < 2:
			for q: float in [-1.0, 1.0]:
				m.pt(Vector3(sg * (CX + 5.4), y + 0.9, z + q * 7.6), 0.25, Color(1.0, 0.80, 0.52), 9.0)
				m.pool(Vector3(sg * CX, y + 13.0, z + q * 6.5), Vector3(4.0, 0, 0), Vector3(0, 13.0, 0), Color(1.0, 0.62, 0.36), 0.5)

## Cellular steel legs: a cross-shaped plan whose corners step back, slimmer at every portal, ribs down every face.
static func _leg(m: M, x: float, z: float) -> void:
	for i in LEGS.size():
		var l: Array = LEGS[i]
		m.tint = ORANGE
		m.flood = Vector2(l[4], l[5])
		m.ao = Vector2(0.72, 1.0)
		var w: float = l[2]
		var d: float = l[3]
		if m.lod == 2:
			m.prism(M.rect(w - 0.6, d - 0.8, x, z), l[0], l[1], "gg", "gg")
			continue
		# Three nested plans make two steps in each corner; the tallest is the core.
		m.prism(M.rect(w - 2.6, d, x, z), l[0], l[1] - 1.8, "gg_flute", "gg")
		m.prism(M.rect(w, d - 4.6, x, z), l[0], l[1] - 1.8, "gg_flute", "gg")
		if m.lod == 0:
			m.prism(M.rect(w - 1.2, d - 2.0, x, z), l[0], l[1], "gg_plate", "gg")
			# Raised bands where the plates join, and pilaster strips down the broad faces.
			var y: float = l[0] + 9.0
			m.ao = Vector2.ONE
			while y < l[1] - 4.0:
				m.flood = Vector2.ONE * lerpf(l[4], l[5], (y - l[0]) / (l[1] - l[0])) * 0.9
				for q: float in [-1.0, 1.0]:
					m.box(Vector3(x, y, z + q * (d / 2 - 0.02)), Vector3(w - 2.4, 0.35, 0.3), "gg")
					m.box(Vector3(x + q * (w / 2 - 0.02), y, z), Vector3(0.3, 0.35, d - 4.4), "gg")
				y += 9.0
			m.flood = Vector2(l[4], l[5])
			for q: float in [-1.0, 1.0]:
				for t: float in [-0.5, 0.5]:
					m.wall(Vector2(x + t * (w - 5.0) - 0.35, z + q * (d / 2 + 0.28)), Vector2(x + t * (w - 5.0) + 0.35, z + q * (d / 2 + 0.28)), l[0], l[1] - 2.6, Vector2(0, q), "gg")
					for e: float in [-1.0, 1.0]:
						m.wall(Vector2(x + t * (w - 5.0) + e * 0.35, z + q * (d / 2)), Vector2(x + t * (w - 5.0) + e * 0.35, z + q * (d / 2 + 0.28)), l[0], l[1] - 2.6, Vector2(e, 0), "gg")
		else:
			m.prism(M.rect(w - 1.2, d - 2.0, x, z), l[1] - 1.8, l[1], "gg", "gg")
	m.ao = Vector2.ONE
	# Saddle housing.
	m.flood = Vector2(0.28, 0.2)
	m.box(Vector3(x, 225.6, z), Vector3(4.4, 2.0, 6.6), "gg")
	m.box(Vector3(x, 226.9, z), Vector3(3.0, 1.0, 4.4), "gg")

## A portal strut with an Art Deco face: vertical ribs that step back from the middle, and stepped brackets in the corners below.
static func _strut(m: M, z: float, y0: float, y1: float, leg: float, i: int) -> void:
	var half := CX - leg / 2 + 0.6
	var t := 4.6 - 0.45 * i
	m.tint = ORANGE
	m.flood = Vector2(0.62, 0.42) * (1.0 - 0.13 * i)
	m.ao = Vector2(0.9, 1.0)
	m.box(Vector3(0, (y0 + y1) / 2, z), Vector3(half * 2, y1 - y0, t), "gg", true)
	m.ao = Vector2.ONE
	if m.lod == 2:
		for sg: float in [-1.0, 1.0]:
			m.box(Vector3(sg * (half - 1.2), y0 - 2.0, z), Vector3(2.4, 4.2, t - 0.6), "gg", true)
		return
	for q: float in [-1.0, 1.0]:
		var f := z + q * t / 2
		# Top and bottom bands.
		m.box(Vector3(0, y1 - 0.5, f + q * 0.35), Vector3(half * 2, 1.0, 0.8), "gg", true)
		m.box(Vector3(0, y0 + 0.4, f + q * 0.25), Vector3(half * 2, 0.8, 0.6), "gg", true)
		if m.lod == 0:
			# Chevron ribs: tallest and proudest in the middle.
			for k in range(-6, 7):
				var c := 1.0 - absf(k) / 7.0
				var x := k * half / 6.9
				var h := (y1 - y0) * (0.52 + 0.30 * c)
				var o := 0.22 + 0.34 * c
				m.box(Vector3(x, y1 - 1.0 - h / 2, f + q * o / 2), Vector3(half / 6.9 * 0.62, h, o), "gg", true)
		else:
			m.wall(Vector2(-half, f + q * 0.05), Vector2(half, f + q * 0.05), y0 + 0.8, y1 - 1.0, Vector2(0, q), "gg_flute")
	for sg: float in [-1.0, 1.0]:
		var n := 4 if m.lod == 0 else 2
		for k in n:
			var w := lerpf(3.6, 0.7, float(k) / (n - 1))
			var h := 5.6 / n
			m.box(Vector3(sg * (half - w / 2), y0 - h * (k + 0.5), z), Vector3(w, h + 0.02, t - 0.5 - k * 0.35), "gg", true)

## Below the road: two crossed panels between the legs, as a ship sees them.
static func _below(m: M, z: float) -> void:
	m.tint = ORANGE
	m.flood = Vector2(0.14, 0.2)
	var half := CX - 4.0
	for y: float in [25.0, 51.0]:
		m.box(Vector3(0, y, z), Vector3(half * 2, 2.6, 4.2), "gg", true)
	for p: Array in [[26.4, 49.8], [52.2, 66.6]]:
		for sg: float in [-1.0, 1.0]:
			if m.lod == 2:
				m.bar(Vector3(-half * sg, p[0], z), Vector3(half * sg, p[1], z), 1.7, "gg", 2.6)
			else:
				for q: float in [-1.4, 1.4]:
					m.bar(Vector3(-half * sg, p[0], z + q), Vector3(half * sg, p[1], z + q), 1.3, "gg", 1.0)
	m.box(Vector3(0, 68.2, z), Vector3(half * 2, 3.0, 5.0), "gg", true)

# ------------------------------------------------------------------ cables
static func cables(m: M, lo: float, hi: float) -> void:
	var dk: Dictionary = m.opts.get("deck", {})
	for sg: float in [-1.0, 1.0]:
		var x := sg * CX
		var step: float = ROPE * [1.0, 2.0, 4.0][m.lod]
		m.tint = ORANGE
		m.flood = Vector2(0.14, 0.14)
		for seg: Array in [[-SIDE, -MAIN], [-MAIN, MAIN], [MAIN, SIDE]]:
			var a: float = maxf(seg[0], lo)
			var b: float = minf(seg[1], hi)
			if b - a < 0.5:
				continue
			var n := maxi(ceili((b - a) / (step * 1.5)), 1)
			var p := PackedVector3Array()
			for i in n + 1:
				var s := lerpf(a, b, float(i) / n)
				p.append(Vector3(x, cable_y(s, dk), -s))
			if m.lod < 2:
				m.cable(p, 0.47, 8 if m.lod == 0 else 5, "gg")
				if m.lod == 0:
					for e: float in [-0.55, 0.55]:
						for i in n:
							m.wire(p[i] + Vector3(e, 1.35, 0), p[i + 1] + Vector3(e, 1.35, 0), 0.022, DEEP, 0.12)
			else:
				m.wire_path(p, 0.62, ORANGE, 0.16)
		var k := ceili(maxf(lo, -SIDE + 8.0) / step)
		while k * step < minf(hi, SIDE - 8.0):
			var s: float = k * step
			k += 1
			if absf(absf(s) - MAIN) < 8.0:
				continue
			var y := cable_y(s, dk)
			var y0 := road_y(s, dk) - 0.9
			if y - y0 < 1.2:
				continue
			if m.lod == 2:
				m.wire(Vector3(x, y0, -s), Vector3(x, y, -s), 0.085, ORANGE, 0.12)
				continue
			for q: float in ([-0.32, 0.32] if m.lod == 0 else [0.0]):
				for e: float in [-0.42, 0.42]:
					m.wire(Vector3(x + e, y0, -s + q), Vector3(x + e, y - 0.1, -s + q), 0.036 if m.lod == 0 else 0.05, ORANGE, 0.16)
			if m.lod == 0:
				# Cable band and the socket at the deck.
				var d := Vector3(0, cable_y(s + 0.5, dk) - cable_y(s - 0.5, dk), -1).normalized()
				var u := d.cross(Vector3.RIGHT)
				m.obox(Vector3(x, y, -s), Vector3(0.60, 0, 0), u * 0.60, d * 0.55, "gg")
				m.box(Vector3(x, y0 + 0.9, -s), Vector3(1.15, 0.5, 0.95), "gg")

# ------------------------------------------------------------------ lamps
const LAMP_EVERY := 45.72
static func lamp_list(lo := S_END, hi := N_END, deck := {}) -> Array:
	var out := []
	var i := ceili((lo - LAMP_EVERY * 0.5) / LAMP_EVERY)
	while LAMP_EVERY * (i + 0.5) < hi:
		var s := LAMP_EVERY * (i + 0.5)
		i += 1
		if absf(absf(s) - MAIN) > 12.0:
			var t := at(s, deck)
			for sg: float in [-1.0, 1.0]:
				out.append([t, sg])
	return out

static func lamps(m: M, lo: float, hi: float) -> void:
	var dk: Dictionary = m.opts.get("deck", {})
	for e: Array in lamp_list(lo, hi, dk):
		var t: Transform3D = e[0]
		var sg: float = e[1]
		var foot := t * Vector3(sg * 9.95, 0.1, 0)
		var head := t * Vector3(sg * 7.6, 8.7, 0)
		if m.lod == 0:
			# A tapered post with a squared shoulder and an angular lantern: 1930s modern.
			m.tint = DEEP
			m.flood = Vector2(0.2, 0.5)
			m.obox(foot + Vector3.UP * 0.55, t.basis.x * 0.26, Vector3.UP * 0.55, t.basis.z * 0.26, "gg", false)
			m.bar(foot + Vector3.UP * 1.0, foot + Vector3.UP * 7.9, 0.24, "gg")
			var sh := t * Vector3(sg * 9.55, 8.75, 0)
			m.bar(foot + Vector3.UP * 7.8, sh, 0.22, "gg")
			m.bar(sh, t * Vector3(sg * 8.0, 9.05, 0), 0.20, "gg")
			var h := head + Vector3.UP * 0.32
			m.obox(h, t.basis.x * 0.50, Vector3.UP * 0.10, t.basis.z * 0.27, "gg", false)
			m.gq(h + t.basis.x * 0.42 + t.basis.z * 0.22 - Vector3.UP * 0.14, h - t.basis.x * 0.42 + t.basis.z * 0.22 - Vector3.UP * 0.14, h - t.basis.x * 0.42 - t.basis.z * 0.22 - Vector3.UP * 0.14, h + t.basis.x * 0.42 - t.basis.z * 0.22 - Vector3.UP * 0.14, Vector3.DOWN, LAMP, 3.6)
			for q: float in [-1.0, 1.0]:
				var c := h + t.basis.z * 0.27 * q - Vector3.UP * 0.20
				m.gq(c - t.basis.x * 0.42 - Vector3.UP * 0.10, c + t.basis.x * 0.42 - Vector3.UP * 0.10, c + t.basis.x * 0.5 + Vector3.UP * 0.12, c - t.basis.x * 0.5 + Vector3.UP * 0.12, t.basis.z * q, LAMP, 3.0)
		m.pt(head, 0.34 if m.lod < 2 else 0.5, LAMP, 11.0)
		if m.lod < 2:
			var along := Vector3(t.basis.z.x, 0, t.basis.z.z) * 32.0
			along.y = (road_y(-t.origin.z - 10.0, dk) - road_y(-t.origin.z + 10.0, dk)) * 1.6
			m.pool(t * Vector3(sg * 4.6, 0.04, 0), t.basis.x * 11.0, along, Color(1.0, 0.68, 0.38), 0.62)

# ------------------------------------------------------------------ shores
static func approaches(m: M, lo: float, hi: float) -> void:
	var dk: Dictionary = m.opts.get("deck", {})
	# Concrete pylons: S1 and S2 hold the arch over the fort, N1 and N2 the north anchorage.
	for s: float in [-SIDE, -PYLON2, SIDE + 1.5, PYLON2 - 6.0]:
		if s >= lo and s < hi:
			_pylons(m, s)
	if -1040.0 >= lo and -1040.0 < hi:
		_arch(m)
	if 1035.0 >= lo and 1035.0 < hi:
		m.tint = CONCRETE
		m.flood = Vector2(0.05, 0.12)
		m.ao = Vector2(0.6, 0.85)
		m.prism(M.rect(26, 96, 0, -1035), 24.0, maxf(road_y(1035, dk) - 9.5, 28.0), "concrete", "concrete")
		m.ao = Vector2.ONE
	# Steel trestles under both viaducts; the ground hides their feet.
	for r: Array in [[-1108.0, S_END + 60.0, -26.0], [1112.0, N_END - 20.0, 38.0]]:
		var s: float = r[0]
		while (s > r[1]) if r[2] < 0.0 else (s < r[1]):
			if s >= lo and s < hi:
				var t := at(s, dk)
				m.tint = DEEP
				m.flood = Vector2(0.02, 0.08)
				var y := road_y(s, dk) - 9.0
				for q: float in ([-3.0, 3.0] if m.lod == 0 else [0.0]):
					for sg: float in [-1.0, 1.0]:
						m.bar(t * Vector3(sg * 13.0, -9.0, q), t * Vector3(sg * 16.0, -road_y(s, dk) + 6.0, q), 0.9 if m.lod == 0 else 1.6, "gg")
						if m.lod < 2:
							for k in 2:
								m.bar(t * Vector3(sg * -(13.0 + 1.1 * k), -9.0 - k * y * 0.35, q), t * Vector3(sg * (14.1 + 1.1 * k), -9.0 - (k + 1) * y * 0.35, q), 0.5, "gg")
			s += r[2]

static func _pylons(m: M, s: float) -> void:
	var z := -s
	var y := road_y(s, m.opts.get("deck", {}))
	m.tint = CONCRETE
	for sg: float in [-1.0, 1.0]:
		var x := sg * 17.2
		m.ao = Vector2(0.6, 1.0)
		m.flood = Vector2(0.06, 0.32)
		m.prism(M.rect(6.4, 12.4, x, z), 2.0, y - 14.0, "concrete", "stone")
		m.prism(M.rect(5.4, 10.8, x, z), y - 14.0, y + 5.4, "flute" if m.lod < 2 else "stone", "stone")
		m.ao = Vector2.ONE
		if m.lod < 2:
			# Stepped crown and one tall recess on the outer face.
			m.prism(M.rect(4.4, 8.8, x, z), y + 5.4, y + 7.0, "stone", "stone")
			m.prism(M.rect(3.2, 6.6, x, z), y + 7.0, y + 8.2, "stone", "stone")
			m.ao = Vector2(0.45, 0.55)
			m.wall(Vector2(x + sg * 2.73, z - 1.4), Vector2(x + sg * 2.73, z + 1.4), y - 12.0, y + 3.4, Vector2(sg, 0), "stone")
			m.ao = Vector2.ONE
			for q: float in [-1.0, 1.0]:
				m.box(Vector3(x, y + 3.9, z + q * 5.45), Vector3(3.6, 1.0, 0.5), "stone")
	# Portal wall under the road ties each pair together.
	m.flood = Vector2(0.03, 0.08)
	m.ao = Vector2(0.55, 0.7)
	m.box(Vector3(0, y - 13.0, z), Vector3(30, 7.0, 7.0), "concrete", true)
	m.box(Vector3(0, 12.0, z), Vector3(30, 22.0, 7.0), "concrete", true)
	m.ao = Vector2.ONE

## The steel arch over the fort: two trussed ribs and spandrel posts up to the deck trusses.
static func _arch(m: M) -> void:
	var s0 := -SIDE - 6.0
	var s1 := -PYLON2 + 6.0
	var n: int = [14, 7, 7][m.lod]
	var rib := func(t: float, d: float) -> float: return 17.0 + d + (36.0 - d * 0.55) * (1.0 - (2.0 * t - 1.0) ** 2)
	for sg: float in [-1.0, 1.0]:
		var x := sg * CX
		m.tint = ORANGE
		m.flood = Vector2(0.10, 0.12)
		for i in n:
			var t0 := float(i) / n
			var t1 := float(i + 1) / n
			var z0 := -lerpf(s0, s1, t0)
			var z1 := -lerpf(s0, s1, t1)
			var a := Vector3(x, rib.call(t0, 0.0), z0)
			var b := Vector3(x, rib.call(t1, 0.0), z1)
			var c := Vector3(x, rib.call(t0, 6.0), z0)
			var d := Vector3(x, rib.call(t1, 6.0), z1)
			var w: float = [0.9, 1.0, 1.4][m.lod]
			m.bar(a, b, w, "gg")
			m.bar(c, d, w, "gg")
			if m.lod < 2:
				m.bar(a if i % 2 == 0 else c, d if i % 2 == 0 else b, 0.55, "gg")
				m.bar(a, c, 0.5, "gg")
			var top := road_y(lerpf(s0, s1, t0), m.opts.get("deck", {})) - 9.0
			if i > 0 and top - c.y > 1.0:
				m.bar(c, Vector3(x, top, z0), 0.7, "gg")
			if sg > 0.0 and m.lod < 2:
				m.bar(a, a - Vector3(2 * CX, 0, 0), 0.5, "gg")
				if i % 2 == 0:
					m.bar(a, b - Vector3(2 * CX, 0, 0), 0.4, "gg")
