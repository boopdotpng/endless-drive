extends RefCounted
## Bay Bridge, west span: two suspension bridges back to back with one concrete anchorage between them, then the tunnel through
## Yerba Buena. Model -Z points to the island, +X to the south-east; y = 0 is sea level. s = metres from the model origin, positive
## to the island (z = -s). Two road decks in one truss: "upper" runs to the city, "lower" to Oakland.
const M := preload("res://src/landmarks/sf/sf_mesh.gd")
const SILVER := Color(0.62, 0.64, 0.655)
const DARK := Color(0.47, 0.49, 0.51)
const CONCRETE := Color(0.66, 0.63, 0.57)
const ASPHALT := Color(0.24, 0.235, 0.24)
const AMBER := Color(1.0, 0.70, 0.36)
const PEARL := Color(1.0, 0.93, 0.80)
const W1 := -1282.0
const W4 := 154.4
const W7 := 1591.0
## [s, height of the top]
const TOWERS := [[-928.8, 144.5], [-224.7, 158.0], [532.7, 158.0], [1237.0, 144.5]]
const S_END := -1593.0
const PORTAL := 1722.0
const N_END := 1896.0
const SECTIONS := 20
const CX := 10.06
const ROAD := 8.85
const DROP := 7.6                      ## Upper road to lower road.
const PANEL := 9.144
const KNOTS := [[-1900.0, 33.0], [-1593.0, 40.0], [-1282.0, 50.0], [-928.8, 60.0], [-224.7, 69.5], [154.4, 71.5], [532.7, 69.5], [1237.0, 61.5], [1591.0, 56.0], [1722.0, 54.5], [1896.0, 54.0], [2100.0, 54.0]]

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
	for i in range(1, KNOTS.size() - 2):
		if s <= KNOTS[i + 1][0] or i == KNOTS.size() - 3:
			var a: Array = KNOTS[i]
			var b: Array = KNOTS[i + 1]
			var w: float = b[0] - a[0]
			var t: float = (s - a[0]) / w
			var ma: float = (b[1] - KNOTS[i - 1][1]) / (b[0] - KNOTS[i - 1][0]) * w
			var mb: float = (KNOTS[i + 2][1] - a[1]) / (KNOTS[i + 2][0] - a[0]) * w
			var t2 := t * t
			var t3 := t2 * t
			return (2 * t3 - 3 * t2 + 1) * a[1] + (t3 - 2 * t2 + t) * ma + (3 * t2 - 2 * t3) * b[1] + (t3 - t2) * mb
	return 40.0

## The cable, as [[s0, y0, s1, y1, lowest y or side sag], ...] pieces: W1 - W2 - W3 - W4 and its mirror image.
static func cable_y(s: float, deck := {}) -> float:
	var a := [W1, TOWERS[0][0], TOWERS[1][0], W4, TOWERS[2][0], TOWERS[3][0], W7]
	var h := [road_y(W1, deck) + 2.0, TOWERS[0][1], TOWERS[1][1], road_y(W4, deck) + 4.0, TOWERS[2][1], TOWERS[3][1], road_y(W7, deck) + 2.0]
	for i in 6:
		if s <= a[i + 1] or i == 5:
			var t: float = clampf((s - a[i]) / (a[i + 1] - a[i]), 0.0, 1.0)
			var l: float = a[i + 1] - a[i]
			var sag := 68.0 * (l / 704.0) ** 2
			return lerpf(h[i], h[i + 1], t) - 4.0 * sag * t * (1.0 - t)
	return 0.0

static func road_lines() -> Dictionary:
	var up := PackedVector3Array()
	var low := PackedVector3Array()
	var s := S_END
	while s <= N_END + 1.0:
		up.append(Vector3(0, road_y(s), -s))
		low.append(Vector3(0, road_y(s) - DROP, -s))
		s += 25.0
	up.reverse()
	return {"upper": up, "lower": low}

static func build(m: M) -> void:
	var lo := S_END
	var hi := N_END
	if m.opts.has("section"):
		var w := (N_END - S_END) / SECTIONS
		lo = S_END + w * m.opts.section
		hi = lo + w
	deck(m, lo, hi)
	for t: Array in TOWERS:
		if t[0] >= lo and t[0] < hi:
			tower(m, t[0], t[1])
	cables(m, lo, hi)
	supports(m, lo, hi)
	if m.lod < 2 or true:
		tunnel(m, lo, hi)

static func deck(m: M, lo: float, hi: float) -> void:
	var step: float = PANEL * [1.0, 3.0, 9.0][m.lod]
	var i := ceili((lo - S_END) / step)
	while S_END + step * i < minf(hi, PORTAL):
		var s0 := S_END + step * i
		var s1 := minf(s0 + step, PORTAL)
		_bay(m, s0, s1, i)
		i += 1

static func _bay(m: M, s0: float, s1: float, i: int) -> void:
	var dk: Dictionary = m.opts.get("deck", {})
	var u0 := road_y(s0, dk) - 0.25
	var u1 := road_y(s1, dk) - 0.25
	var p := func(x: float, y: float, end: int) -> Vector3: return Vector3(x, (u0 if end == 0 else u1) + y, -(s0 if end == 0 else s1))
	for d: float in [0.0, -DROP]:
		m.tint = ASPHALT
		m.flood = Vector2(0.16, 0.16) if d == 0.0 else Vector2(0.34, 0.34)
		m.bq(p.call(-ROAD, d, 0), p.call(ROAD, d, 0), p.call(ROAD, d, 1), p.call(-ROAD, d, 1), Vector3.UP, "roof")
		if m.opts.get("road", false):
			var uv := [Vector2(-ROAD, s0), Vector2(ROAD, s0), Vector2(ROAD, s1), Vector2(-ROAD, s1)]
			m.quad(m.road, p.call(-ROAD, d + 0.25, 0), p.call(ROAD, d + 0.25, 0), p.call(ROAD, d + 0.25, 1), p.call(-ROAD, d + 0.25, 1), [Vector3.UP], uv, [Vector2(ROAD, 5)], Color(1, 0, 0))
		m.tint = DARK
		m.ao = Vector2(0.4, 0.4)
		m.flood = Vector2(0.22, 0.22) if d == 0.0 else Vector2(0.03, 0.03)
		m.bq(p.call(-CX, d - 0.9, 0), p.call(CX, d - 0.9, 0), p.call(CX, d - 0.9, 1), p.call(-CX, d - 0.9, 1), Vector3.DOWN, "steelwork")
		m.ao = Vector2.ONE
		for sg: float in [-1.0, 1.0]:
			m.tint = CONCRETE
			m.flood = Vector2(0.18, 0.22)
			m.bq(p.call(sg * ROAD, d, 0), p.call(sg * ROAD, d, 1), p.call(sg * ROAD, d + 1.05, 1), p.call(sg * ROAD, d + 1.05, 0), Vector3(-sg, 0, 0), "stone")
			if m.lod < 2:
				m.bq(p.call(sg * ROAD, d + 1.05, 0), p.call(sg * (ROAD + 0.35), d + 1.05, 0), p.call(sg * (ROAD + 0.35), d + 1.05, 1), p.call(sg * ROAD, d + 1.05, 1), Vector3.UP, "stone")
			m.bq(p.call(sg * (ROAD + 0.35), d - 0.9, 0), p.call(sg * (ROAD + 0.35), d - 0.9, 1), p.call(sg * (ROAD + 0.35), d + 1.05, 1), p.call(sg * (ROAD + 0.35), d + 1.05, 0), Vector3(sg, 0, 0), "stone")
	# Trusses between the decks.
	var y1 := 0.2
	var y0 := -DROP - 1.5
	for sg: float in [-1.0, 1.0]:
		var x := sg * CX
		m.tint = SILVER
		m.flood = Vector2(0.16, 0.16)
		if m.lod == 0:
			m.bar(p.call(x, y1, 0), p.call(x, y1, 1), 0.6, "silver", 0.9)
			m.bar(p.call(x, y0, 0), p.call(x, y0, 1), 0.6, "silver", 0.9)
			m.bar(p.call(x, y0, 0), p.call(x, y1, 0), 0.4, "silver")
			m.bar(p.call(x, y0 if i % 2 == 0 else y1, 0), p.call(x, y1 if i % 2 == 0 else y0, 1), 0.55, "silver")
			m.panel(p.call(sg * (ROAD + 0.17), 1.05, 0), p.call(sg * (ROAD + 0.17), 1.05, 1), p.call(sg * (ROAD + 0.17), 1.45, 1), p.call(sg * (ROAD + 0.17), 1.45, 0), Vector3(sg, 0, 0), 5, 1, 1, 0.10, 0.2)
			if sg > 0.0:
				m.tint = DARK
				m.ao = Vector2(0.55, 0.55)
				m.bar(p.call(-CX, -1.5, 0), p.call(CX, -1.5, 0), 0.4, "silver", 1.2)
				m.bar(p.call(-CX, -DROP - 1.5, 0), p.call(CX, -DROP - 1.5, 0), 0.4, "silver", 1.3)
				m.ao = Vector2.ONE
		else:
			for y: float in [y1, y0]:
				m.bq(p.call(x, y - 0.5, 0), p.call(x, y - 0.5, 1), p.call(x, y + 0.5, 1), p.call(x, y + 0.5, 0), Vector3(sg, 0, 0), "silver")
			m.panel(p.call(x, y0, 0), p.call(x, y0, 1), p.call(x, y1, 1), p.call(x, y1, 0), Vector3(sg, 0, 0), (s1 - s0) / (PANEL * 2.0), 1, 0, 0.055, 0.14)
	# Lights: masts on the upper deck, amber strips over the lower road.
	if m.lod == 0:
		for x: float in [-5.4, 5.4]:
			m.gq(p.call(x - 0.12, -1.0, 0) + Vector3(0, 0, -3), p.call(x + 0.12, -1.0, 0) + Vector3(0, 0, -3), p.call(x + 0.12, -1.0, 1) + Vector3(0, 0, 3.4), p.call(x - 0.12, -1.0, 1) + Vector3(0, 0, 3.4), Vector3.DOWN, AMBER, 6.0)
			m.pool(p.call(x, -DROP + 0.27, 0) + Vector3(0, (u1 - u0) * 0.5, -(s1 - s0) * 0.5), Vector3(5.5, 0, 0), Vector3(0, (u1 - u0) * 0.8, -(s1 - s0) * 0.8), AMBER, 0.34)
	elif m.lod == 1:
		m.pt(p.call(0, -1.2, 0), 0.4, AMBER, 6.0)
	if m.lod > 0 or i % 5 == 0:
		for sg: float in [-1.0, 1.0]:
			var foot: Vector3 = p.call(sg * (ROAD + 0.2), 1.0, 0)
			var head := foot + Vector3(-sg * 2.6, 9.0, 0)
			if m.lod == 0:
				m.tint = SILVER
				m.bar(foot, foot + Vector3.UP * 8.7, 0.2, "silver")
				m.bar(foot + Vector3.UP * 8.7, head, 0.15, "silver")
				m.box(head, Vector3(0.9, 0.18, 0.4), "silver", true)
			m.pt(head - Vector3.UP * 0.15, 0.34 if m.lod < 2 else 0.6, AMBER, 10.0)
			m.pool(p.call(sg * 5.0, 0.27, 0), Vector3(9.0, 0, 0), Vector3(0, (u1 - u0) / (s1 - s0) * 26.0, -26.0), AMBER, 0.4)

static func tower(m: M, s: float, top: float) -> void:
	var z := -s
	var y := road_y(s, m.opts.get("deck", {}))
	m.tint = CONCRETE
	m.ao = Vector2(0.5, 1.0)
	m.flood = Vector2(0.3, 0.2)
	m.prism(M.cham(44, 24, 4, 0, z), -8.0, 9.0, "concrete", "concrete")
	m.ao = Vector2.ONE
	var lx := func(h: float) -> float: return lerpf(14.2, CX, clampf((h - 9.0) / (top - 9.0), 0.0, 1.0))
	var cuts := [9.0, y - DROP - 4.0, y + 2.0, lerpf(y + 2.0, top, 0.36), lerpf(y + 2.0, top, 0.69), top - 1.5]
	var fl := [0.12, 0.14, 0.75, 0.5, 0.36, 0.26]
	for i in 5:
		for sg: float in [-1.0, 1.0]:
			var a: float = cuts[i]
			var b: float = cuts[i + 1]
			var w := 5.2 - 0.42 * i
			var d := 7.4 - 0.7 * i
			m.tint = SILVER
			m.flood = Vector2(fl[i], fl[i + 1])
			if m.lod == 2:
				m.frustum(M.rect(w - 0.8, d - 1.0, sg * lx.call(a), z), a, M.rect(w - 0.8, d - 1.0, sg * lx.call(b), z), b, "silver", "silver")
			else:
				m.frustum(M.rect(w, d - 2.6, sg * lx.call(a), z), a, M.rect(w, d - 2.6, sg * lx.call(b), z), b, "silver", "silver")
				m.frustum(M.rect(w - 2.2, d, sg * lx.call(a), z), a, M.rect(w - 2.2, d, sg * lx.call(b), z), b, "silver", "silver")
	# Crossed bracing the full height, struts at each step.
	var bays := [[11.0, lerpf(11.0, y - DROP - 5.0, 0.5)], [lerpf(11.0, y - DROP - 5.0, 0.5), y - DROP - 5.0], [y + 7.0, cuts[3]], [cuts[3], cuts[4]], [cuts[4], top - 3.0]]
	for i in bays.size():
		var a: float = bays[i][0]
		var b: float = bays[i][1]
		m.flood = Vector2.ONE * [0.12, 0.14, 0.55, 0.40, 0.30][i]
		m.tint = SILVER
		for sg: float in [-1.0, 1.0]:
			for q: float in ([-1.6, 1.6] if m.lod < 2 else [0.0]):
				m.bar(Vector3(-sg * lx.call(a), a, z + q), Vector3(sg * lx.call(b), b, z + q), 1.15 if m.lod < 2 else 1.8, "silver", 0.8)
		m.box(Vector3(0, b, z), Vector3(2 * lx.call(b), 2.6, 4.2), "silver", true)
	m.box(Vector3(0, y + 6.6, z), Vector3(2 * lx.call(y), 2.4, 4.4), "silver", true)
	for sg: float in [-1.0, 1.0]:
		m.box(Vector3(sg * CX, top - 0.4, z), Vector3(3.6, 2.2, 5.6), "silver")
		m.beacon(Vector3(sg * CX, top + 2.4, z), 0.9)
		if m.lod < 2:
			m.pt(Vector3(sg * (CX + 3.6), y + 1.6, z + 5.5), 0.25, PEARL, 9.0)

static func cables(m: M, lo: float, hi: float) -> void:
	var dk: Dictionary = m.opts.get("deck", {})
	var pts := [W1, TOWERS[0][0], TOWERS[1][0], W4, TOWERS[2][0], TOWERS[3][0], W7]
	for sg: float in [-1.0, 1.0]:
		var x := sg * CX
		for k in 6:
			var a := maxf(pts[k], lo)
			var b := minf(pts[k + 1], hi)
			if b - a < 0.5:
				continue
			var n := maxi(ceili((b - a) / [22.0, 40.0, 75.0][m.lod]), 1)
			var p := PackedVector3Array()
			for i in n + 1:
				var s := lerpf(a, b, float(i) / n)
				p.append(Vector3(x, cable_y(s, dk), -s))
			m.tint = SILVER
			m.flood = Vector2(0.2, 0.2)
			if m.lod < 2:
				m.cable(p, 0.37, 7 if m.lod == 0 else 4, "silver")
			else:
				m.wire_path(p, 0.5, SILVER, 0.2)
		# Hangers carry the lights: slow swells of white that travel along the bridge and follow the music.
		var step: float = PANEL * 2.0 * [1.0, 1.0, 3.0][m.lod]
		var j := ceili(maxf(lo, W1 + 9.0) / step)
		while j * step < minf(hi, W7 - 9.0):
			var s: float = j * step
			j += 1
			var y := cable_y(s, dk)
			var y0 := road_y(s, dk) + 0.6
			var near_tower := false
			for t: Array in TOWERS:
				near_tower = near_tower or absf(s - t[0]) < 7.0
			if near_tower or absf(s - W4) < 30.0 or y - y0 < 0.8:
				continue
			m.wire(Vector3(x, y0, -s), Vector3(x, y, -s), [0.045, 0.05, 0.12][m.lod], SILVER, 0.2, [2.4, 2.4, 2.8][m.lod], 1.0, s + 2000.0)
			# The necklace on the main cable.
			m.pt(Vector3(x + sg * 0.5, y + 0.55, -s), 0.26 if m.lod < 2 else 0.6, PEARL, 8.0)
			if m.lod < 2:
				m.pt(Vector3(x + sg * 0.5, cable_y(s + PANEL, dk) + 0.55, -s - PANEL), 0.26, PEARL, 8.0)

static func supports(m: M, lo: float, hi: float) -> void:
	var dk: Dictionary = m.opts.get("deck", {})
	var has := func(s: float) -> bool: return s >= lo and s < hi
	if has.call(W4):
		# The centre anchorage: a concrete ship moored in the bay.
		var y := road_y(W4, dk) - DROP - 3.4
		m.tint = CONCRETE
		m.flood = Vector2(0.42, 0.14)
		m.ao = Vector2(0.55, 1.0)
		m.prism(M.cham(34, 74, 5, 0, -W4), -8.0, 10.0, "concrete", "concrete")
		m.prism(M.cham(29, 60, 4, 0, -W4), 10.0, y, "concrete", "concrete")
		m.ao = Vector2.ONE
		if m.lod < 2:
			m.ribs(M.cham(29, 60, 4, 0, -W4), 10.0, y - 3.0, 6.5, 1.6, 0.9, "stone")
			m.cornice(M.cham(29, 60, 4, 0, -W4), y - 3.0, 2.6, 0.9, "stone")
			for sg: float in [-1.0, 1.0]:
				for q: float in [-1.0, 0.0, 1.0]:
					m.pt(Vector3(sg * 16.0, 11.2, -W4 + q * 24.0), 0.3, PEARL, 9.0)
		for sg: float in [-1.0, 1.0]:
			m.box(Vector3(sg * (CX + 1.4), road_y(W4, dk) - 1.0, -W4), Vector3(2.2, 8.0, 34.0), "stone", true)
	for e: Array in [[W1, 40.0, -1.0], [W7, 34.0, 1.0]]:
		var s: float = e[0] + e[2] * e[1] * 0.5
		if has.call(s):
			m.tint = CONCRETE
			m.flood = Vector2(0.12, 0.25)
			m.ao = Vector2(0.5, 1.0)
			m.prism(M.cham(30, e[1], 3, 0, -s), -2.0, road_y(s, dk) - DROP - 2.6, "concrete", "concrete")
			for sg: float in [-1.0, 1.0]:
				m.prism(M.rect(4.0, e[1], sg * 13.0, -s), road_y(s, dk) - DROP - 2.6, road_y(s, dk) + 3.0, "flute", "stone")
			m.ao = Vector2.ONE
	# Steel bents under the approach viaducts.
	for r: Array in [[S_END + 12.0, W1 - 44.0], [W7 + 50.0, PORTAL - 8.0]]:
		var s: float = r[0]
		while s < r[1]:
			if has.call(s):
				var y := road_y(s, dk) - DROP - 1.8
				m.tint = DARK
				m.flood = Vector2(0.12, 0.05)
				for sg: float in [-1.0, 1.0]:
					m.box(Vector3(sg * 9.0, y * 0.5 - 1.0, -s), Vector3(1.8, y + 2.0, 2.0), "silver")
					if m.lod < 2:
						m.bar(Vector3(-sg * 9.0, y * 0.45, -s), Vector3(sg * 9.0, y - 1.5, -s), 0.7, "silver")
				m.box(Vector3(0, y - 0.8, -s), Vector3(20.0, 1.8, 1.8), "silver", true)
			s += 44.0

## Portal and lining. The hill is the world's; leave it a hole 24 m wide from 15 m under the upper road to 9 m above it.
static func tunnel(m: M, lo: float, hi: float) -> void:
	var dk: Dictionary = m.opts.get("deck", {})
	var r := 11.2
	var n: int = [16, 10, 8][m.lod]
	var prof := func(y: float) -> PackedVector2Array:
		var o := PackedVector2Array([Vector2(r, y - DROP - 1.5), Vector2(r, y - 2.0)])
		for k in range(0, n + 1):
			var a := PI * k / n
			o.append(Vector2(cos(a) * r, y - 2.0 + sin(a) * (r - 0.6)))
		o.append(Vector2(-r, y - DROP - 1.5))
		return o
	for e: Array in [[PORTAL, 1.0], [N_END, -1.0]]:
		if (e[0] - 0.1 >= lo and e[0] - 0.1 < hi):
			# Concrete face with a stepped, banded arch.
			var y := road_y(e[0], dk)
			var z: float = -e[0]
			var out: float = e[1]
			m.tint = CONCRETE
			m.flood = Vector2(0.45, 0.16)
			var q: PackedVector2Array = prof.call(y)
			var nn := Vector3(0, 0, out)
			var sq := PackedVector2Array()
			for v in q:
				var c := v - Vector2(0, y - 3.0)
				var k := minf(17.5 / maxf(absf(c.x), 0.01), (13.5 if c.y > 0.0 else 9.0) / maxf(absf(c.y), 0.01))
				sq.append(Vector2(0, y - 3.0) + c * maxf(k, 1.0))
			for i in q.size() - 1:
				m.bq(Vector3(q[i].x, q[i].y, z), Vector3(q[i + 1].x, q[i + 1].y, z), Vector3(sq[i + 1].x, sq[i + 1].y, z), Vector3(sq[i].x, sq[i].y, z), nn, "concrete")
				if m.lod < 2:
					var a := Vector3(q[i].x, q[i].y, z + out * 0.7)
					var b := Vector3(q[i + 1].x, q[i + 1].y, z + out * 0.7)
					var c2 := Vector3(0, y - 3.0, z + out * 0.7)
					var a2 := a + (a - c2).normalized() * 1.5
					var b2 := b + (b - c2).normalized() * 1.5
					m.bq(a, b, b2, a2, nn, "stone")
					m.bq(a2, b2, b2 - nn * 0.7, a2 - nn * 0.7, (a2 - c2).normalized(), "stone")
			for sg: float in [-1.0, 1.0]:
				m.box(Vector3(sg * 16.2, y - 1.0, z + out * 0.6), Vector3(3.4, 24.0, 2.4), "flute")
				m.box(Vector3(sg * 16.2, y + 11.8, z + out * 0.6), Vector3(4.2, 1.6, 3.0), "stone")
			m.box(Vector3(0, y + 10.9, z + out * 0.4), Vector3(29.0, 1.4, 1.8), "stone", true)
	var s := maxf(lo, PORTAL)
	var end := minf(hi, N_END)
	if m.lod == 2 or end - s < 0.5:
		return
	var step := (end - s) / maxf(ceilf((end - s) / 12.0), 1.0)
	while s < end - 0.1:
		var y0 := road_y(s, dk)
		var y1 := road_y(s + step, dk)
		var a: PackedVector2Array = prof.call(y0)
		var b: PackedVector2Array = prof.call(y1)
		m.tint = Color(0.80, 0.74, 0.62)
		m.flood = Vector2(0.5, 0.5)
		for i in a.size() - 1:
			var c := Vector3((a[i].x + a[i + 1].x) * -0.5, y0 - 2.0 - (a[i].y + a[i + 1].y) * 0.5, 0).normalized()
			if i == 0 or i == a.size() - 2:
				c = Vector3(-signf(a[i].x + a[i + 1].x), 0, 0)
			m.bq(Vector3(a[i].x, a[i].y, -s), Vector3(a[i + 1].x, a[i + 1].y, -s), Vector3(b[i + 1].x, b[i + 1].y, -s - step), Vector3(b[i].x, b[i].y, -s - step), c, "stone")
		for d: float in [0.0, -DROP]:
			m.tint = ASPHALT
			m.flood = Vector2(0.4, 0.4)
			m.bq(Vector3(-r, y0 + d - 0.25, -s), Vector3(r, y0 + d - 0.25, -s), Vector3(r, y1 + d - 0.25, -s - step), Vector3(-r, y1 + d - 0.25, -s - step), Vector3.UP, "roof")
			if m.opts.get("road", false):
				var uv := [Vector2(-ROAD, s), Vector2(ROAD, s), Vector2(ROAD, s + step), Vector2(-ROAD, s + step)]
				m.quad(m.road, Vector3(-ROAD, y0 + d, -s), Vector3(ROAD, y0 + d, -s), Vector3(ROAD, y1 + d, -s - step), Vector3(-ROAD, y1 + d, -s - step), [Vector3.UP], uv, [Vector2(ROAD, 5)], Color(1, 0, 0))
			for sg: float in [-1.0, 1.0]:
				m.tint = CONCRETE
				m.box(Vector3(sg * (r + ROAD) * 0.5, (y0 + y1) / 2 + d + 0.15, -s - step / 2), Vector3(r - ROAD, 0.9, step), "stone")
				var lx := sg * 7.6 if d == 0.0 else sg * 5.4
				var ly := 4.9 if d == 0.0 else DROP - 1.3
				m.gq(Vector3(lx - 0.18, y0 + d + ly, -s - 1.0), Vector3(lx + 0.18, y0 + d + ly, -s - 1.0), Vector3(lx + 0.18, y1 + d + ly, -s - step + 1.0), Vector3(lx - 0.18, y1 + d + ly, -s - step + 1.0), Vector3(-sg * 0.6, -1, 0).normalized() if d == 0.0 else Vector3.DOWN, AMBER, 6.0)
				m.pool(Vector3(sg * 5.0, (y0 + y1) / 2 + d + 0.02, -s - step / 2), Vector3(6.0, 0, 0), Vector3(0, 0, step * 0.8), AMBER, 0.4)
		m.tint = DARK
		m.flood = Vector2(0.3, 0.3)
		m.bq(Vector3(-r, y0 - 1.1, -s), Vector3(r, y0 - 1.1, -s), Vector3(r, y1 - 1.1, -s - step), Vector3(-r, y1 - 1.1, -s - step), Vector3.DOWN, "concrete")
		s += step
