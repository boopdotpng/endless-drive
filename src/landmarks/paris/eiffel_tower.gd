extends RefCounted
## The Eiffel Tower (Tour Eiffel, 330 m) — iconic exponential tapered wrought-iron lattice spire
## with 4 curved arched corner legs, 3 observation decks, golden night floodlighting,
## calm < 1 Hz golden sparkles, and red aviation beacon. (Sweeping summit searchlight added in paris.gd.)
const M := preload("res://src/landmarks/paris/paris_mesh.gd")

const IRON_BROWN := Color(0.56, 0.45, 0.36)
const IRON_DARK := Color(0.42, 0.34, 0.28)
const STONE_BASE := Color(0.76, 0.72, 0.64)
const GOLD_LIGHT := Color(1.0, 0.80, 0.38)
const WARM_GLOW := Color(1.0, 0.72, 0.28)

## Outer half-width (m) of the Eiffel Tower profile at height y (0..276 m).
static func _outer_r(y: float) -> float:
	if y <= 57.6:
		var t := y / 57.6
		return lerpf(62.5, 35.3, pow(t, 0.86))
	if y <= 115.7:
		var t := (y - 57.6) / (115.7 - 57.6)
		return lerpf(35.3, 20.3, pow(t, 0.88))
	var t := clampf((y - 115.7) / (276.1 - 115.7), 0.0, 1.0)
	return lerpf(20.3, 7.6, pow(t, 0.72))

## Inner half-width (m) of the leg opening below 120 m (legs merge above 2nd deck).
static func _inner_r(y: float) -> float:
	if y <= 57.6:
		var t := y / 57.6
		return lerpf(37.5, 20.5, pow(t, 0.84))
	if y <= 115.7:
		var t := (y - 57.6) / (115.7 - 57.6)
		return lerpf(20.5, 11.2, pow(t, 0.88))
	return 0.0

static func build(m: M) -> void:
	m.tint = IRON_BROWN
	m.flood = Vector2(1.45, 1.85)

	# ---- 1. Four Massive Masonry Base Pedestals (grounding the 4 angled piers cleanly)
	m.tint = STONE_BASE
	m.flood = Vector2(0.85, 0.75)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var cx := sx * 50.0
			var cz := sz * 50.0
			m.prism(M.rect(25.5, 25.5, cx, cz), -2.5, 4.2, "limestone", "stone")
			m.pool(Vector3(cx, 0.25, cz), Vector3(18.0, 0, 0), Vector3(0, 0, 18.0), WARM_GLOW, 0.85)

	# ---- 2. Four Curved Open Wrought-Iron Lattice Legs (y = 3.5..115.7 m)
	m.tint = IRON_BROWN
	m.flood = Vector2(1.55, 1.85)
	var leg_ys: Array[float] = [3.5, 16.0, 30.0, 44.0, 57.6, 76.0, 96.0, 115.7]
	if m.lod == 2:
		leg_ys = [3.5, 29.0, 57.6, 86.0, 115.7]

	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			for k in leg_ys.size() - 1:
				var y0 := leg_ys[k]
				var y1 := leg_ys[k + 1]
				var o0 := _outer_r(y0)
				var i0 := _inner_r(y0)
				var o1 := _outer_r(y1)
				var i1 := _inner_r(y1)
				# 4 corner chords of this leg section
				var p0: Array[Vector3] = [
					Vector3(sx * o0, y0, sz * o0), Vector3(sx * i0, y0, sz * o0),
					Vector3(sx * i0, y0, sz * i0), Vector3(sx * o0, y0, sz * i0),
				]
				var p1: Array[Vector3] = [
					Vector3(sx * o1, y1, sz * o1), Vector3(sx * i1, y1, sz * o1),
					Vector3(sx * i1, y1, sz * i1), Vector3(sx * o1, y1, sz * i1),
				]
				var w_bar := 1.45 if y0 < 57.0 else 1.15
				for c in 4:
					m.bar(p0[c], p1[c], w_bar, "iron_brown")
					# Horizontal tie beams at segment ends
					var c2 := (c + 1) % 4
					if m.lod < 2:
						m.bar(p1[c], p1[c2], w_bar * 0.65, "iron_brown")
					# See-through X-braced lattice truss panels on all 4 sides of each leg!
					var mid_n := ((p0[c] + p0[c2] + p1[c] + p1[c2]) * 0.25 - Vector3(sx * (o0 + i0) * 0.5, (y0 + y1) * 0.5, sz * (o0 + i0) * 0.5))
					mid_n.y = 0.0
					mid_n = mid_n.normalized() if mid_n.length_squared() > 1e-4 else Vector3(sx, 0, sz).normalized()
					m.panel(p0[c], p0[c2], p1[c2], p1[c], mid_n, 2.0, 2.0, 0, 0.22, 1.35)
				# Warm floodlights & calm < 1 Hz sparkles climbing the outer edge of every leg
				var ph := fposmod(sx * 0.21 + sz * 0.37 + k * 0.143, 0.96)
				m.sparkle(p0[0].lerp(p1[0], 0.5), 0.65, ph)
				if m.lod < 2:
					m.sparkle(p0[1].lerp(p1[1], 0.35), 0.52, ph + 0.31)
					m.sparkle(p0[3].lerp(p1[3], 0.65), 0.52, ph + 0.63)

	# ---- 3. Iconic Decorative Semi-Circular Base Arches (connecting the 4 legs at y = 14..42 m)
	var arch_segs := 12 if m.lod < 2 else 6
	for side in 4:
		var a := side * PI * 0.5
		var n := Vector3(cos(a), 0, sin(a))
		var t := Vector3(-sin(a), 0, cos(a))
		var prev_top := Vector3.ZERO
		var prev_bot := Vector3.ZERO
		for s in arch_segs + 1:
			var u := float(s) / arch_segs
			var ang := lerpf(PI * 0.08, PI * 0.92, u)
			var span := cos(ang) * 37.0
			var y_bot := 12.0 + sin(ang) * 28.0
			var y_top := y_bot + lerpf(3.2, 7.2, 1.0 - sin(ang))
			var rad := _outer_r(y_bot) - 1.5
			var pt_bot := n * rad + t * span + Vector3(0, y_bot, 0)
			var pt_top := n * rad + t * span + Vector3(0, y_top, 0)
			if s > 0:
				m.bar(prev_bot, pt_bot, 1.35, "iron_brown")
				m.bar(prev_top, pt_top, 1.05, "iron_brown")
				m.panel(prev_bot, pt_bot, pt_top, prev_top, n, 1.5, 1.0, 2, 0.26, 1.45)
			if s > 0 and s < arch_segs and s % 2 == 0:
				m.pt(pt_bot + Vector3(0, 1.2, 0), 0.72, GOLD_LIGHT, 5.5)
			prev_bot = pt_bot
			prev_top = pt_top

	# ---- 4. First Observation Deck (y = 54..63 m, 74 m x 74 m cantilevered frieze & gallery)
	m.tint = IRON_BROWN
	m.flood = Vector2(1.7, 1.9)
	m.prism(M.rect(72.0, 72.0), 54.0, 57.8, "iron_brown", "iron_brown", true)
	m.cornice(M.rect(72.0, 72.0), 57.6, 2.2, 1.8, "iron_brown")
	# Warm glowing pavilion windows on 1st floor
	m.tint = IRON_DARK
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			m.box(Vector3(sx * 24.0, 61.5, sz * 24.0), Vector3(18.0, 6.2, 18.0), "palace")
	# Warm golden frieze lighting around all 4 sides of 1st deck
	for side in 4:
		var a := side * PI * 0.5
		var n := Vector3(cos(a), 0, sin(a))
		var t := Vector3(-sin(a), 0, cos(a))
		m.gline(n * 37.8 - t * 35.0 + Vector3(0, 56.2, 0), n * 37.8 + t * 35.0 + Vector3(0, 56.2, 0), 1.1, n, WARM_GLOW, 1.9)
		for k in range(-3, 4):
			m.pt(n * 38.2 + t * (k * 10.5) + Vector3(0, 58.6, 0), 0.72, GOLD_LIGHT, 5.8)

	# ---- 5. Second Observation Deck (y = 113..122 m, 42 m x 42 m double viewing gallery)
	m.tint = IRON_BROWN
	m.flood = Vector2(1.75, 1.95)
	m.prism(M.rect(42.4, 42.4), 113.0, 116.5, "iron_brown", "iron_brown", true)
	m.cornice(M.rect(42.4, 42.4), 116.4, 1.8, 1.4, "iron_brown")
	m.prism(M.rect(36.0, 36.0), 116.5, 121.8, "palace", "iron_brown")
	for side in 4:
		var a := side * PI * 0.5
		var n := Vector3(cos(a), 0, sin(a))
		var t := Vector3(-sin(a), 0, cos(a))
		m.gline(n * 22.4 - t * 20.0 + Vector3(0, 115.0, 0), n * 22.4 + t * 20.0 + Vector3(0, 115.0, 0), 1.0, n, WARM_GLOW, 2.1)
		for k in range(-2, 3):
			m.pt(n * 22.8 + t * (k * 9.0) + Vector3(0, 117.4, 0), 0.68, GOLD_LIGHT, 5.8)

	# ---- 6. Upper Tapered Open Wrought-Iron Shaft (y = 121.8..276.1 m)
	m.tint = IRON_BROWN
	m.flood = Vector2(1.65, 2.0)
	var up_ys: Array[float] = [121.8, 142.0, 165.0, 190.0, 218.0, 246.0, 276.1]
	if m.lod == 2:
		up_ys = [121.8, 170.0, 224.0, 276.1]
	for k in up_ys.size() - 1:
		var y0 := up_ys[k]
		var y1 := up_ys[k + 1]
		var r0 := _outer_r(y0)
		var r1 := _outer_r(y1)
		var c0: Array[Vector3] = [Vector3(-r0, y0, -r0), Vector3(r0, y0, -r0), Vector3(r0, y0, r0), Vector3(-r0, y0, r0)]
		var c1: Array[Vector3] = [Vector3(-r1, y1, -r1), Vector3(r1, y1, -r1), Vector3(r1, y1, r1), Vector3(-r1, y1, r1)]
		var w_c := lerpf(1.35, 0.85, float(k) / float(up_ys.size()))
		for i in 4:
			var j := (i + 1) % 4
			m.bar(c0[i], c1[i], w_c, "iron_brown")
			if m.lod < 2:
				m.bar(c1[i], c1[j], w_c * 0.65, "iron_brown")
			var fn := ((c0[i] + c0[j]) * 0.5)
			fn.y = 0.0
			fn = fn.normalized()
			m.panel(c0[i], c0[j], c1[j], c1[i], fn, 2.0, 3.0, 0, 0.24, 1.55)
			# Calm < 1 Hz golden sparkles up every edge & face of the spire!
			var ph := fposmod(k * 0.173 + i * 0.241, 0.97)
			m.sparkle(c0[i].lerp(c1[i], 0.35), 0.68, ph)
			m.sparkle(c0[i].lerp(c1[i], 0.78), 0.62, ph + 0.43)
			if m.lod == 0:
				var face_mid := (c0[i] + c0[j] + c1[i] + c1[j]) * 0.25
				m.sparkle(face_mid, 0.58, ph + 0.67)
		# Internal warm glowing elevator core shaft visible through the lattice!
		var ir0 := r0 * 0.36
		var ir1 := r1 * 0.36
		if m.lod < 2:
			m.frustum(M.rect(ir0 * 2.0, ir0 * 2.0), y0, M.rect(ir1 * 2.0, ir1 * 2.0), y1, "iron_brown")

	# ---- 7. Third Floor Summit Deck, Glass Observatory, Cupola & 330 m Antenna Spire
	m.tint = IRON_BROWN
	m.flood = Vector2(2.0, 2.2)
	m.prism(M.rect(18.6, 18.6), 273.5, 277.5, "iron_brown", "iron_brown", true)
	m.cornice(M.rect(18.6, 18.6), 277.2, 1.4, 1.0, "iron_brown")
	m.prism(M.rect(15.2, 15.2), 277.5, 285.0, "palace", "iron_brown")
	# Summit cupola & searchlight lantern chamber (y = 285..302 m)
	m.dome(0.0, 0.0, 285.0, 6.8, 7.5, 12 if m.lod < 2 else 8, "iron_brown", 6)
	m.lathe(PackedVector2Array([Vector2(3.2, 292.0), Vector2(3.2, 299.0), Vector2(2.0, 302.5), Vector2(0.85, 312.0), Vector2(0.32, 330.0)]), 8, "iron_brown", 0.0, 0.0, false)
	# Bright glowing summit lantern ring + golden gallery lights + red aviation beacon at 330 m!
	for i in 8:
		var a := TAU * i / 8.0
		m.pt(Vector3(cos(a) * 9.8, 278.5, sin(a) * 9.8), 1.4, GOLD_LIGHT, 14.0)
	m.pt(Vector3(0.0, 297.5, 0.0), 2.4, Color(1.0, 0.96, 0.84), 22.0)
	m.beacon(Vector3(0.0, 330.6, 0.0), 1.15)
