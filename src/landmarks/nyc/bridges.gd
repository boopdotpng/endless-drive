extends RefCounted
## East River and Hudson bridges: towers, cables, stays, trusses and lamps. The road deck itself comes from the city bake.
## Anchor: origin on the bridge axis midway between the main towers, y = 0 at river level, -Z along `heading`.
## s below is metres along -Z. Road heights come from opts.deck (points of (s, y)) or from DECK, sampled from the city's roads.
## Lanes stay clear: every part near the road lies outside the carriageways listed as LANES (offset right of the axis, half width).
const M := preload("res://src/landmarks/nyc/lm_mesh.gd")
const LAMP := Color(1.0, 0.80, 0.44)       ## Warm amber-champagne suspension necklace lamps.
const PEARL := Color(1.0, 0.88, 0.64)      ## Warm pearl-amber necklace lamps (GWB / Queensboro).
const SODIUM := Color(1.0, 0.60, 0.24)

const DECK := {
	"brooklyn": [Vector2(-650, 15.1), Vector2(-600, 17.9), Vector2(-500, 23.3), Vector2(-400, 28.8), Vector2(-300, 34.4), Vector2(-250, 37.1), Vector2(-200, 39.6), Vector2(-150, 40.7), Vector2(-100, 41.0), Vector2(100, 41.0), Vector2(150, 40.4), Vector2(200, 38.6), Vector2(250, 36.0), Vector2(300, 33.2), Vector2(400, 27.7), Vector2(500, 22.3), Vector2(600, 16.7), Vector2(650, 14.7)],
	"manhattan": [Vector2(-600, 18.4), Vector2(-500, 23.8), Vector2(-400, 29.2), Vector2(-300, 34.8), Vector2(-250, 37.6), Vector2(-200, 39.8), Vector2(-150, 40.8), Vector2(-100, 41.0), Vector2(100, 40.9), Vector2(150, 40.2), Vector2(200, 38.2), Vector2(250, 35.5), Vector2(300, 32.8), Vector2(400, 27.3), Vector2(500, 21.7), Vector2(600, 18.0)],
	"williamsburg": [Vector2(-650, 14.6), Vector2(-600, 17.5), Vector2(-500, 22.8), Vector2(-400, 28.3), Vector2(-300, 33.8), Vector2(-250, 36.5), Vector2(-200, 39.2), Vector2(-150, 40.7), Vector2(-100, 41.0), Vector2(100, 41.0), Vector2(150, 40.7), Vector2(200, 39.2), Vector2(250, 36.6), Vector2(300, 33.9), Vector2(400, 28.4), Vector2(500, 23.0), Vector2(600, 17.7), Vector2(650, 16.0)],
	"queensboro": [Vector2(-700, 23.0), Vector2(-600, 28.4), Vector2(-500, 34.0), Vector2(-450, 36.6), Vector2(-400, 38.4), Vector2(-350, 38.9), Vector2(-300, 39.0), Vector2(300, 38.9), Vector2(350, 38.6), Vector2(400, 37.2), Vector2(450, 34.7), Vector2(500, 31.9), Vector2(600, 26.4), Vector2(700, 20.9)],
	"gwb": [Vector2(-900, 66.2), Vector2(-650, 57.6), Vector2(-600, 57.0), Vector2(-550, 56.2), Vector2(-500, 56.8), Vector2(-450, 59.3), Vector2(-400, 61.1), Vector2(-350, 61.9), Vector2(-300, 62.0), Vector2(300, 61.9), Vector2(350, 61.7), Vector2(400, 60.5), Vector2(450, 58.1), Vector2(500, 55.4), Vector2(600, 49.9), Vector2(700, 44.3), Vector2(750, 41.7)],
}
const LANES := {
	"brooklyn": [Vector2(-8, 6.2), Vector2(8, 6.2)], "manhattan": [Vector2(-11.5, 4.2), Vector2(0, 5.9), Vector2(11.5, 4.2)],
	"williamsburg": [Vector2(-14, 3.2), Vector2(-7.6, 3.2), Vector2(7.6, 3.2), Vector2(14, 3.2)],
	"queensboro": [Vector2(-7, 4.2), Vector2(7, 4.2)], "gwb": [Vector2(-6.8, 7.9), Vector2(6.8, 7.9)],
}

class Deck:
	var p: Array
	func y(s: float) -> float:
		if s <= p[0].x:
			return p[0].y
		for i in p.size() - 1:
			if s <= p[i + 1].x:
				return lerpf(p[i].y, p[i + 1].y, (s - p[i].x) / (p[i + 1].x - p[i].x))
		return p[p.size() - 1].y

static func _deck(id: String, opts: Dictionary) -> Deck:
	var d := Deck.new()
	d.p = Array(opts.deck) if opts.has("deck") else DECK[id]
	return d

static func at(s: float, x: float, y: float) -> Vector3: return Vector3(x, y, -s)

## Three-sided wire: cheap, and round enough at arm's length.
static func wire(m: M, a: Vector3, b: Vector3, w: float) -> void:
	var d := (b - a).normalized()
	var x := d.cross(Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT).normalized()
	var y := x.cross(d)
	for i in 3:
		var u := TAU * i / 3
		var v := TAU * (i + 1) / 3
		var p := (x * cos(u) + y * sin(u)) * w * 0.577
		var q := (x * cos(v) + y * sin(v)) * w * 0.577
		m.bq(a + p, b + p, b + q, a + q, (p + q).normalized(), "steelwork")

## Height of a main cable. Parabolas over the main span; straight-ish curve down to the anchorage outside it.
static func sag(s: float, half: float, top: float, low: float, side: float, anchor_y: float, slack: float) -> float:
	var a := absf(s)
	if a <= half:
		return low + (top - low) * (a / half) * (a / half)
	var t := (a - half) / side
	return lerpf(top, anchor_y, t) - slack * 4.0 * t * (1.0 - t)

## Main cables, suspenders and lamps. xs: cable offsets. deck_out: where hangers land, height added to the road.
static func suspend(m: M, d: Deck, xs: Array, half: float, top: float, low: float, sides: Array, ends: Array, slack: float, r: float, step: float, hang_side := true, land := 1.0, lamps: Array = [], lamp_col := LAMP) -> void:
	var seg := 18.0 if m.lod == 0 else (34.0 if m.lod == 1 else 64.0)
	for x: float in xs:
		var path := PackedVector3Array()
		var s := -half - float(sides[0])
		var stop := half + float(sides[1])
		var marks := [s]
		var k := maxi(roundi(float(sides[0]) / seg), 2)
		for i in range(1, k + 1):
			marks.append(-half - float(sides[0]) * (1.0 - float(i) / k))
		k = roundi(2 * half / seg)
		for i in range(1, k + 1):
			marks.append(-half + 2 * half * i / k)
		k = maxi(roundi(float(sides[1]) / seg), 2)
		for i in range(1, k + 1):
			marks.append(half + float(sides[1]) * i / k)
		var f := func(q: float) -> float:
			return sag(q, half, top, low, sides[0] if q < 0.0 else sides[1], ends[0] if q < 0.0 else ends[1], slack)
		for q: float in marks:
			path.append(at(q, x, f.call(q)))
		m.cable(path, r if m.lod < 2 else r * 1.7, 5 if m.lod == 0 else (4 if m.lod == 1 else 3))
		if m.lod < 2:
			var st := step if m.lod == 0 else step * 2.5
			var q := -half - float(sides[0]) + st
			while q < stop - st * 0.5:
				if absf(absf(q) - half) > st * 0.4 and (hang_side or absf(q) < half):
					var y0 := d.y(q) + land
					var y1: float = f.call(q)
					if y1 - y0 > 1.0:
						wire(m, at(q, x, y0), at(q, x, y1), 0.11 if m.lod == 0 else 0.22)
				q += st
	for x: float in lamps:
		var gap := 13.0 if m.lod == 0 else (20.0 if m.lod == 1 else 32.0)
		var n := int((2 * half + float(sides[0]) + float(sides[1])) / gap)
		for i in n:
			var q := -half - float(sides[0]) + gap * (i + 0.5)
			var y := sag(q, half, top, low, sides[0] if q < 0.0 else sides[1], ends[0] if q < 0.0 else ends[1], slack)
			if y > d.y(q) + 0.5:
				m.pt(at(q, x, y + 0.9), 0.34 if m.lod < 2 else 0.58, lamp_col, 11.5)

## Stiffening truss along the deck at offset x.
static func truss(m: M, d: Deck, x: float, s0: float, s1: float, h: float, panel: float, w: float, drop := 0.6) -> void:
	if m.lod == 2:
		panel = 90.0
	elif m.lod == 1:
		panel *= 3.0
	var n := maxi(roundi((s1 - s0) / panel), 1)
	for i in n:
		var a := lerpf(s0, s1, float(i) / n)
		var b := lerpf(s0, s1, float(i + 1) / n)
		var ya := d.y(a) - drop
		var yb := d.y(b) - drop
		m.bar(at(a, x, ya), at(b, x, yb), w, "steelwork", w * 1.5)
		m.bar(at(a, x, ya + h), at(b, x, yb + h), w, "steelwork", w * 1.2)
		if m.lod < 2:
			m.bar(at(a, x, ya), at(a, x, ya + h), w * 0.6)
			if m.lod == 0:
				if i % 2 == 0:
					m.bar(at(a, x, ya), at(b, x, yb + h), w * 0.5)
				else:
					m.bar(at(a, x, ya + h), at(b, x, yb), w * 0.5)

## Floor system under the road: edge girders and cross beams.
static func floor_beams(m: M, d: Deck, hw: float, s0: float, s1: float, depth: float, step: float, base := -0.95) -> void:
	var n := maxi(roundi((s1 - s0) / (24.0 if m.lod < 2 else 90.0)), 1)
	for x: float in [-hw, hw]:
		for i in n:
			var a := lerpf(s0, s1, float(i) / n)
			var b := lerpf(s0, s1, float(i + 1) / n)
			m.bar(at(a, x, d.y(a) + base - depth / 2), at(b, x, d.y(b) + base - depth / 2), 0.5, "steelwork", depth)
	if m.lod == 0:
		n = roundi((s1 - s0) / step)
		for i in n:
			var q := lerpf(s0, s1, (i + 0.5) / n)
			var y := d.y(q) + base - depth * 0.35
			m.bar(at(q, -hw, y), at(q, hw, y), 0.35, "steelwork", depth * 0.6)

## Under-deck navigation and roadway lamps on short masts.
static func road_lamps(m: M, d: Deck, xs: Array, s0: float, s1: float, step: float, h := 7.0) -> void:
	if m.lod == 2:
		step *= 2.0
	var n := roundi((s1 - s0) / step)
	for i in n:
		var q := lerpf(s0, s1, (i + 0.5) / n)
		var x: float = xs[i % xs.size()]
		var y := d.y(q)
		if m.lod == 0:
			m.bar(at(q, x, y), at(q, x, y + h), 0.14)
		m.pt(at(q, x, y + h + 0.1), 0.28, SODIUM, 8.0)

## Wall panel z = +-half pierced by one pointed arch between x0 and x1 (road level y0, springing ys, apex ya, top yt).
static func gothic(m: M, x0: float, x1: float, y0: float, ys: float, ya: float, yt: float, half: float) -> void:
	var n := 12 if m.lod == 0 else (8 if m.lod == 1 else 4)
	var c := (x0 + x1) / 2
	var w := (x1 - x0) / 2
	# Two circle arcs meeting at the apex.
	var h := ya - ys
	var r := (w * w + h * h) / (2.0 * w)
	var pts: Array[Vector2] = []
	for i in n + 1:
		var x := x0 + (x1 - x0) * i / n
		var u := w - absf(x - c)               # distance in from the springing
		pts.append(Vector2(x, ys + sqrt(maxf(r * r - (r - u) * (r - u), 0.0))))
	for i in n:
		var a := pts[i]
		var b := pts[i + 1]
		for s: float in [-1.0, 1.0]:
			var z := s * half
			m.bq(Vector3(a.x, a.y, z), Vector3(b.x, b.y, z), Vector3(b.x, yt, z), Vector3(a.x, yt, z), Vector3(0, 0, s), "granite")
			if m.lod == 0:                      # projecting hood moulding
				var o := Vector3(0, 0, s * 0.35)
				var na := Vector2(a.x - c, a.y - ys + 2.0).normalized() * 1.1
				var nb := Vector2(b.x - c, b.y - ys + 2.0).normalized() * 1.1
				m.bq(Vector3(a.x, a.y, z) + o, Vector3(b.x, b.y, z) + o, Vector3(b.x + nb.x, b.y + nb.y, z) + o, Vector3(a.x + na.x, a.y + na.y, z) + o, Vector3(0, 0, s), "granite")
		var nn := Vector3(c - (a.x + b.x) / 2, -w, 0).normalized()
		m.bq(Vector3(a.x, a.y, -half), Vector3(b.x, b.y, -half), Vector3(b.x, b.y, half), Vector3(a.x, a.y, half), nn, "granite")

static func brooklyn(m: M, opts: Dictionary) -> void:
	var d := _deck("brooklyn", opts)
	var half := 243.15
	var top := 81.4
	for t: float in [-1.0, 1.0]:
		var s := t * half
		var o := at(s, 0, 0)
		m.xf = Transform3D(Basis(), o)
		m.tint = Color(0.60, 0.53, 0.44)
		var road := d.y(s)
		# Pier below the road, battered in steps, washed with warm golden-stone uplighting.
		m.flood = Vector2(0.14, 0.34)
		m.prism(M.rect(46, 22), -14, 5, "granite", "granite")
		m.prism(M.rect(43.5, 18.5), 5, road - 9, "granite", "granite")
		m.flood = Vector2(0.45, 0.48)
		m.prism(M.rect(42.0, 16.8), road - 9, road - 1.0, "granite", "granite")
		# Three shafts and two pointed Gothic arches over the roadways with warm architectural uplighting.
		var ys := road + 21.0
		var ya := road + 32.5
		m.flood = Vector2(0.82, 0.36)
		for sh: Array in [[-20.7, -14.6], [-1.45, 1.45], [14.6, 20.7]]:
			m.prism(M.rect(sh[1] - sh[0], 13.6, (sh[0] + sh[1]) / 2, 0), road - 1.0, 74, "granite", "")
			# Buttresses on both faces.
			if m.lod < 2:
				for z: float in [-1.0, 1.0]:
					var bw := 3.4 if absf(sh[0]) > 2.0 else 2.4
					m.prism(M.rect(bw, 1.6, (sh[0] + sh[1]) / 2, z * 7.6), road - 1.0, 70.5, "granite", "granite")
		m.flood = Vector2(0.62, 0.38)
		for x: float in [-1.0, 1.0]:
			var a := minf(x * 1.45, x * 14.6)
			gothic(m, a, a + 13.15, road, ys, ya, 74, 6.8)
			if m.lod < 2:
				# Subtle warm uplight fixtures tucked at the Gothic arch springings & roadway piers.
				for z: float in [-1.0, 1.0]:
					m.pt(Vector3(x * 14.3, road + 3.2, z * 7.4), 0.34, LAMP, 9.0)
					m.pt(Vector3(x * 8.0, ya - 2.0, z * 6.9), 0.36, LAMP, 7.5)
		# Entablature, cornice and saddle courses.
		m.flood = Vector2(0.48, 0.36)
		m.prism(M.rect(41.4, 13.6), 74, 79.5, "granite", "")
		m.cornice(M.rect(41.4, 13.6), 73.2, 1.1, 0.5, "granite")
		m.cornice(M.rect(41.4, 13.6), 78.7, 1.5, 1.3, "granite")
		m.cornice(M.rect(41.4, 13.6), 80.2, 1.2, 2.0, "granite")
		m.prism(M.rect(41.4, 13.6), 79.5, 82.4, "granite", "granite")
		m.prism(M.rect(38, 10), 82.4, 84.3, "granite", "granite")
		m.xf = Transform3D.IDENTITY
		m.beacon(at(s, -12, 85.5), 0.5)
		m.beacon(at(s, 12, 85.5), 0.5)
	# Four cables: two outside, two along the promenade.
	m.tint = Color(0.62, 0.58, 0.50)
	m.flood = Vector2(0.18, 0.18)
	var xs := [-15.4, -1.3, 1.3, 15.4]
	suspend(m, d, xs, half, top, 43.2, [284, 284], [d.y(-half - 284) + 0.5, d.y(half + 284) + 0.5], 4.0, 0.22, 8.8, true, 0.9, [-15.4, 15.4], LAMP)
	# The fan of stays that gives the bridge its web (12 stays per fan keeps the iconic silhouette lean).
	if m.lod < 2:
		var n := 12 if m.lod == 0 else 6
		for x: float in xs:
			for t: float in [-1.0, 1.0]:
				for dir: float in [-1.0, 1.0]:
					for i in n:
						var reach := 128.0 * (i + 1) / n
						var q := t * half + dir * reach
						wire(m, at(t * half + dir * 5.0, x, 80.2), at(q, x, d.y(q) + 0.9), 0.09 if m.lod == 0 else 0.18)
	m.tint = Color(0.55, 0.50, 0.42)
	for x: float in [-15.4, 15.4]:
		truss(m, d, x, -half - 284, -half - 7, 4.6, 8.5, 0.26)
		truss(m, d, x, -half + 7, half - 7, 4.6, 8.5, 0.26)
		truss(m, d, x, half + 7, half + 284, 4.6, 8.5, 0.26)
	floor_beams(m, d, 14.6, -half - 284, half + 284, 1.6, 12.0)
	# Boardwalk between the roadways, above the traffic.
	var steps := 56 if m.lod == 0 else (24 if m.lod == 1 else 0)
	m.tint = Color(0.42, 0.33, 0.24)
	for i in steps:
		var a := lerpf(-half - 200, half + 200, float(i) / steps)
		var b := lerpf(-half - 200, half + 200, float(i + 1) / steps)
		if absf(absf((a + b) / 2) - half) < 9.0:
			continue
		m.bar(at(a, 0, d.y(a) + 4.6), at(b, 0, d.y(b) + 4.6), 2.5, "stone", 0.25)
		if m.lod == 0:
			for x: float in [-1.2, 1.2]:
				m.bar(at(a, x, d.y(a) + 5.8), at(b, x, d.y(b) + 5.8), 0.08)
			if i % 2 == 0:
				m.bar(at(a, 0, d.y(a)), at(a, 0, d.y(a) + 4.6), 0.35)
			if i % 3 == 0:
				m.pt(at(a, 0, d.y(a) + 8.0), 0.22, LAMP, 9.5)
	# Granite anchorages.
	m.tint = Color(0.58, 0.51, 0.43)
	for t: float in [-1.0, 1.0]:
		var s := t * (half + 284 + 18)
		for x: float in [-1.0, 1.0]:
			m.prism(M.rect(6.0, 36, x * 18.0, -s), -4, d.y(s) + 1.2, "granite", "granite")
		m.prism(M.rect(30, 34, 0, -s), -4, d.y(s) - 1.6, "granite", "granite")
	road_lamps(m, d, [-15.0, 15.0], -half - 280, half + 280, 24)

static func steel_leg(m: M, c: Vector2, w: float, dd: float, y0: float, y1: float, panels: int, t: float) -> void:
	## Lattice column: four corner chords, cross-braced on every face.
	var cs := [Vector2(c.x - w / 2, c.y - dd / 2), Vector2(c.x + w / 2, c.y - dd / 2), Vector2(c.x + w / 2, c.y + dd / 2), Vector2(c.x - w / 2, c.y + dd / 2)]
	for i in 4:
		var a: Vector2 = cs[i]
		var b: Vector2 = cs[(i + 1) % 4]
		m.bar(Vector3(a.x, y0, a.y), Vector3(a.x, y1, a.y), t)
		for p in panels:
			var ya := lerpf(y0, y1, float(p) / panels)
			var yb := lerpf(y0, y1, float(p + 1) / panels)
			m.bar(Vector3(a.x, yb, a.y), Vector3(b.x, yb, b.y), t * 0.6)
			m.bar(Vector3(a.x, ya, a.y), Vector3(b.x, yb, b.y), t * 0.45)
			m.bar(Vector3(b.x, ya, b.y), Vector3(a.x, yb, a.y), t * 0.45)

static func manhattan(m: M, opts: Dictionary) -> void:
	var d := _deck("manhattan", opts)
	var half := 224.0
	var blue := Color(0.44, 0.50, 0.57)
	for t: float in [-1.0, 1.0]:
		var s := t * half
		m.xf = Transform3D(Basis(), at(s, 0, 0))
		var road := d.y(s)
		m.tint = Color(0.58, 0.54, 0.48)
		m.flood = Vector2(0.2, 0.2)
		m.prism(M.cham(46, 21, 6), -14, 7, "granite", "granite")
		m.tint = blue
		m.flood = Vector2(0.54, 0.42)
		# Slender two-dimensional towers: outer legs from the pier, inner pair riding on the portal over the roads.
		for x: float in [-1.0, 1.0]:
			m.prism(M.rect(2.9, 9.0, x * 17.8), 7, 60, "metal", "metal")
			m.prism(M.rect(2.6, 6.4, x * 17.8), 60, 95.5, "metal", "metal")
			m.prism(M.rect(2.3, 6.4, x * 6.6), road + 9.5, 95.5, "metal", "metal")
			if m.lod < 2:
				for y: float in [24.0, road - 4.0, road + 10.0, 60.0, 72.0, 84.0]:
					m.cornice(M.rect(2.9 if y < 60.0 else 2.6, 9.0 if y < 60.0 else 6.4, x * 17.8), y, 0.7, 0.3, "metal")
		for b: Array in [[road - 6.0, 4.2], [road + 9.0, 4.0]]:
			m.box(Vector3(0, float(b[0]) + float(b[1]) / 2 - 1.0, 0), Vector3(38, b[1], 5.6), "metal", true)
		if m.lod < 2:
			# Bracing below the road and between the upper legs.
			for z: float in [-3.6, 3.6]:
				m.bar(Vector3(-16.4, 8, z), Vector3(16.4, road - 7, z), 0.7)
				m.bar(Vector3(16.4, 8, z), Vector3(-16.4, road - 7, z), 0.7)
				for g: Array in [[-16.6, -7.8], [-5.5, 5.5], [7.8, 16.6]]:
					for k in 3:
						var y0 := road + 12.0 + k * 12.5
						var y1 := y0 + 12.5
						m.bar(Vector3(g[0], y0, z * 0.8), Vector3(g[1], y1, z * 0.8), 0.45)
						m.bar(Vector3(g[1], y0, z * 0.8), Vector3(g[0], y1, z * 0.8), 0.45)
						m.bar(Vector3(g[0], y1, z * 0.8), Vector3(g[1], y1, z * 0.8), 0.55)
			# Arched top portal between the outer legs.
			for i in 14:
				var a := PI * i / 14
				var b := PI * (i + 1) / 14
				m.bar(Vector3(cos(a) * 16.4, 84.5 + sin(a) * 9.5, 0), Vector3(cos(b) * 16.4, 84.5 + sin(b) * 9.5, 0), 1.0, "metal", 5.0)
		m.prism(M.rect(41, 7.6), 95.5, 98.2, "metal", "metal")
		m.cornice(M.rect(41, 7.6), 97.6, 1.0, 0.9, "metal")
		for x: float in [-17.8, -6.6, 6.6, 17.8]:
			m.lathe(PackedVector2Array([Vector2(1.7, 98.4), Vector2(1.2, 99.0), Vector2(1.75, 100.2), Vector2(1.5, 101.6), Vector2(0.5, 102.4), Vector2(0.06, 104.0)]), 8 if m.lod == 0 else 5, "metal", x, 0)
		m.xf = Transform3D.IDENTITY
		m.beacon(at(s, -17.8, 104.6), 0.5)
		m.beacon(at(s, 17.8, 104.6), 0.5)
	m.tint = blue
	m.flood = Vector2(0.10, 0.10)
	suspend(m, d, [-17.8, -6.6, 6.6, 17.8], half, 97.0, 46.5, [221, 221], [d.y(-half - 221) + 1, d.y(half + 221) + 1], 4.0, 0.28, 7.5, true, 1.0, [-17.8, 17.8])
	for x: float in [-17.8, 17.8]:
		truss(m, d, x, -half - 221, -half - 5, 7.3, 7.0, 0.34, 1.2)
		truss(m, d, x, -half + 5, half - 5, 7.3, 7.0, 0.34, 1.2)
		truss(m, d, x, half + 5, half + 221, 7.3, 7.0, 0.34, 1.2)
	floor_beams(m, d, 17.0, -half - 221, half + 221, 2.0, 8.5)
	m.tint = Color(0.58, 0.54, 0.48)
	for t: float in [-1.0, 1.0]:
		var s := t * (half + 221 + 24)
		for x: float in [-1.0, 1.0]:
			m.prism(M.rect(7.0, 48, x * 20.8, -s), -4, d.y(s) + 6.0, "granite", "granite")
			m.cornice(M.rect(7.0, 48, x * 20.8, -s), d.y(s) + 4.8, 1.2, 0.8, "granite")
		m.prism(M.rect(35, 46, 0, -s), -4, d.y(s) - 1.6, "granite", "granite")
	road_lamps(m, d, [-16.6, 16.6], -half - 215, half + 215, 26)

static func williamsburg(m: M, opts: Dictionary) -> void:
	var d := _deck("williamsburg", opts)
	var half := 243.85
	var grey := Color(0.52, 0.47, 0.44)
	for t: float in [-1.0, 1.0]:
		var s := t * half
		m.xf = Transform3D(Basis(), at(s, 0, 0))
		var road := d.y(s)
		m.tint = Color(0.56, 0.52, 0.46)
		m.flood = Vector2(0.15, 0.2)
		for x: float in [-1.0, 1.0]:
			m.prism(M.cham(17, 24, 4, x * 18.0), -14, 7, "granite", "granite")
		m.tint = grey
		m.flood = Vector2(0.28, 0.18)
		# Splayed steel legs, heavy lattice, straight to the saddles.
		for x: float in [-1.0, 1.0]:
			if m.lod == 2:
				m.loft([M.ring(M.rect(5, 11, x * 21.5), 7), M.ring(M.rect(5, 9, x * 20.6), road + 12), M.ring(M.rect(4, 6.5, x * 13), 101)], "steelwork")
			else:
				var pn := 9 if m.lod == 0 else 4
				var prev := [Vector2(21.8, 13.0), 7.0]
				for i in pn:
					var u := float(i + 1) / pn
					var y := lerpf(7.0, 100.0, u)
					var cx := lerpf(21.8, 20.6, minf(u * 1.8, 1.0)) if y < road + 14 else lerpf(20.6, 13.2, (y - road - 14) / (100.0 - road - 14))
					var dz := lerpf(13.0, 6.6, u)
					var a: Vector2 = prev[0]
					for z: float in [-0.5, 0.5]:
						for k: float in [-1.6, 1.6]:
							m.bar(Vector3(x * a.x + k, prev[1], z * a.y), Vector3(x * cx + k, y, z * dz), 0.75)
						m.bar(Vector3(x * a.x - 1.6, prev[1], z * a.y), Vector3(x * cx + 1.6, y, z * dz), 0.35)
						m.bar(Vector3(x * a.x + 1.6, prev[1], z * a.y), Vector3(x * cx - 1.6, y, z * dz), 0.35)
					for k: float in [-1.6, 1.6]:
						m.bar(Vector3(x * a.x + k, prev[1], -0.5 * a.y), Vector3(x * cx + k, y, 0.5 * dz), 0.4)
						m.bar(Vector3(x * a.x + k, prev[1], 0.5 * a.y), Vector3(x * cx + k, y, -0.5 * dz), 0.4)
						m.bar(Vector3(x * cx + k, y, -0.5 * dz), Vector3(x * cx + k, y, 0.5 * dz), 0.5)
					prev = [Vector2(cx, dz), y]
		# Cross frames above the trusses and at the top.
		for y: Array in [[road + 13.5, 20.2], [78.0, 17.0], [100.0, 13.2]]:
			m.box(Vector3(0, y[0], 0), Vector3(float(y[1]) * 2 + 2, 1.7, 5.0), "steelwork", true)
		if m.lod < 2:
			for z: float in [-2.4, 2.4]:
				m.bar(Vector3(-20, road + 14, z), Vector3(17, 78, z), 0.6)
				m.bar(Vector3(20, road + 14, z), Vector3(-17, 78, z), 0.6)
				m.bar(Vector3(-17, 78, z), Vector3(13, 100, z), 0.5)
				m.bar(Vector3(17, 78, z), Vector3(-13, 100, z), 0.5)
		for x: float in [-1.0, 1.0]:
			m.prism(M.rect(5, 8, x * 13.2), 100.8, 102.6, "metal", "metal")
		m.xf = Transform3D.IDENTITY
		m.beacon(at(s, 0, 104.0), 0.6)
	m.tint = grey
	m.flood = Vector2(0.08, 0.08)
	# Only the river span hangs; the backstays run straight.
	suspend(m, d, [-13.8, -11.8, 11.8, 13.8], half, 101.5, 55.0, [182, 182], [d.y(-half - 182) + 2, d.y(half + 182) + 2], 0.6, 0.24, 12.0, false, 11.0, [-13.8, 13.8])
	# Trusses twelve metres deep: the bridge's plain, heavy signature.
	for x: float in [-18.6, 18.6]:
		truss(m, d, x, -half - 182, half + 182, 12.0, 9.2, 0.5, 1.0)
	if m.lod == 0:
		for i in 54:
			var q := lerpf(-half - 175, half + 175, i / 53.0)
			m.bar(at(q, -18.6, d.y(q) + 10.9), at(q, 18.6, d.y(q) + 10.9), 0.35)
	floor_beams(m, d, 18.0, -half - 182, half + 182, 2.2, 9.0)
	m.tint = Color(0.50, 0.46, 0.42)
	# Trestle towers carry the end spans, then granite anchorages.
	for t: float in [-1.0, 1.0]:
		var q := t * (half + 92)
		for x: float in [-1.0, 1.0]:
			m.bar(at(q, x * 20.5, -3), at(q, x * 17.6, d.y(q) - 2.8), 1.5)
		var s := t * (half + 182 + 20)
		for x: float in [-1.0, 1.0]:
			m.prism(M.rect(6, 40, x * 21.2, -s), -4, d.y(s) + 3, "granite", "granite")
		m.prism(M.rect(36, 38, 0, -s), -4, d.y(s) - 1.6, "granite", "granite")
	road_lamps(m, d, [-17.6, 17.6], -half - 178, half + 178, 26)

static func queensboro(m: M, opts: Dictionary) -> void:
	var d := _deck("queensboro", opts)
	# Four towers; two cantilever river spans and a short island span. No suspended piece.
	var tw := [-456.0, -96.0, 96.0, 396.0]
	var a0 := -599.0
	var a1 := 536.0
	var tan := Color(0.60, 0.55, 0.46)
	m.flood = Vector2(0.14, 0.12)
	# Top chord height above the road: peaks over towers, sags to 14 m mid-river, 19 m over the island.
	var chord := func(s: float) -> float:
		var h := 13.0
		for i in 4:
			var u := absf(s - tw[i])
			var span: float = [143.0, 180.0, 96.0, 140.0][i] if s < tw[i] else [180.0, 96.0, 150.0, 140.0][i]
			var lowest: float = 13.0 if span > 100.0 else 20.0
			if u < span:
				h = maxf(h, lowest + (56.0 - lowest) * pow(1.0 - u / span, 1.7))
		return h
	m.tint = tan
	var panel := 13.0 if m.lod == 0 else (26.0 if m.lod == 1 else 36.0)
	var n := roundi((a1 - a0) / panel)
	for x: float in [-12.9, 12.9]:
		for i in n:
			var a := lerpf(a0, a1, float(i) / n)
			var b := lerpf(a0, a1, float(i + 1) / n)
			var ya := d.y(a) - 2.4
			var yb := d.y(b) - 2.4
			var ha: float = d.y(a) + chord.call(a)
			var hb: float = d.y(b) + chord.call(b)
			m.bar(at(a, x, ya), at(b, x, yb), 0.9, "steelwork", 1.3)
			m.bar(at(a, x, ha), at(b, x, hb), 0.8, "steelwork", 1.1)
			m.bar(at(a, x, ya), at(a, x, ha), 0.55)
			if m.lod < 2:
				var ma := (ya + ha) / 2
				var mb := (yb + hb) / 2
				if ha - ya > 26.0 and m.lod == 0:   # subdivided panels in the tall bays
					m.bar(at(a, x, ma), at(b, x, mb), 0.35)
					m.bar(at(a, x, ya), at(b, x, mb), 0.42)
					m.bar(at(a, x, mb), at(b, x, hb), 0.42)
				elif i % 2 == 0:
					m.bar(at(a, x, ya), at(b, x, hb), 0.5)
				else:
					m.bar(at(a, x, ha), at(b, x, yb), 0.5)
	if m.lod < 2:
		for i in range(0, n + 1, 1 if m.lod == 0 else 2):    # overhead sway frames, above the traffic
			var q := lerpf(a0, a1, float(i) / n)
			var y: float = d.y(q) + minf(chord.call(q), 13.0)
			m.bar(at(q, -12.9, y), at(q, 12.9, y), 0.4, "steelwork", 0.8)
	floor_beams(m, d, 12.0, a0, a1, 1.6, 9.0)
	for s: float in tw:
		m.xf = Transform3D(Basis(), at(s, 0, 0))
		var road := d.y(s)
		m.tint = Color(0.60, 0.56, 0.48)
		m.prism(M.rect(39, 19), -8, 12, "granite", "granite")
		for x: float in [-1.0, 1.0]:
			m.prism(M.rect(10, 14, x * 13.0), 12, road - 3.4, "granite", "granite")
			m.cornice(M.rect(10, 14, x * 13.0), road - 5, 1.2, 0.6, "granite")
		m.tint = tan
		for x: float in [-1.0, 1.0]:
			m.prism(M.rect(2.3, 7.5, x * 13.4), road - 3.4, road + 30, "steelwork", "steelwork")
			m.prism(M.rect(2.0, 5.0, x * 13.4), road + 30, road + 57, "steelwork", "steelwork")
			# Ball finials on tall spikes.
			m.lathe(PackedVector2Array([Vector2(1.9, road + 57), Vector2(1.5, road + 59), Vector2(0.75, road + 60), Vector2(0.65, road + 64), Vector2(1.1, road + 65), Vector2(0.7, road + 66), Vector2(0.06, road + 70)]), 8 if m.lod == 0 else 4, "steelwork", x * 13.4, 0)
			m.beacon(Vector3(x * 13.4, road + 70.6, 0), 0.45)
		for y: float in [13.0, 32.0, 52.0]:
			m.box(Vector3(0, road + y, 0), Vector3(26, 1.8, 3.4), "steelwork", true)
		if m.lod < 2:
			for z: float in [-1.5, 1.5]:
				for k: Array in [[14.0, 31.0], [33.0, 51.0]]:
					m.bar(Vector3(-12.4, road + k[0], z), Vector3(12.4, road + k[1], z), 0.55)
					m.bar(Vector3(12.4, road + k[0], z), Vector3(-12.4, road + k[1], z), 0.55)
		m.xf = Transform3D.IDENTITY
	# Lamps along the top chord read as three warm peaks at night.
	var ln := roundi((a1 - a0) / (13.0 if m.lod == 0 else (20.0 if m.lod == 1 else 30.0)))
	for x: float in [-12.9, 12.9]:
		for i in ln:
			var q := lerpf(a0, a1, (i + 0.5) / ln)
			m.pt(at(q, x, d.y(q) + chord.call(q) + 0.9), 0.32 if m.lod < 2 else 0.55, PEARL, 11.5)
	road_lamps(m, d, [-11.9, 11.9], a0, a1, 26)

static func washington(m: M, opts: Dictionary) -> void:
	var d := _deck("gwb", opts)
	var half := 533.4
	var steel := Color(0.64, 0.66, 0.67)
	for t: float in [-1.0, 1.0]:
		var s := t * half
		var o := at(s, 0, 0)
		m.xf = Transform3D(Basis(), o)
		var road := d.y(s)
		m.tint = Color(0.60, 0.57, 0.51)
		m.flood = Vector2(0.1, 0.15)
		for x: float in [-1.0, 1.0]:
			m.prism(M.rect(20, 28, x * 24), -20, 6, "granite", "granite")
		m.tint = steel
		m.flood = Vector2(0.56, 0.44)
		# Bare steel: each leg is a bold braced cage that narrows as it climbs (unified cage saves ~16k tris without hurting silhouette).
		for x: float in [-1.0, 1.0]:
			if m.lod == 2:
				m.loft([M.ring(M.rect(13.5, 17, x * 24.5), 6), M.ring(M.rect(12.0, 15, x * 23.6), road + 38), M.ring(M.rect(11, 13.5, x * 22.6), 172)], "steelwork")
			else:
				var pn := 9 if m.lod == 0 else 5
				for i in pn:
					var y0 := lerpf(6, 172, float(i) / pn)
					var y1 := lerpf(6, 172, float(i + 1) / pn)
					_cage(m, x, 0.0, y0, y1, 11.6 if m.lod == 0 else 12.0, 1.35 if m.lod == 0 else 1.55)
		# Portals: pointed-round arches of lattice over the road and near the top.
		_steel_arch(m, 17.2, road + 15.0, 26.0, road + 45.0, 13.5)
		_steel_arch(m, 16.4, 137.0, 20.0, 160.0, 12.5)
		if m.lod < 2:
			for x2: float in [-1.0, 1.0]:
				for z2: float in [-1.0, 1.0]:
					m.pt(Vector3(x2 * 19.5, road + 14.0, z2 * 7.8), 0.45, PEARL, 9.5)
					m.pt(Vector3(x2 * 18.5, 138.0, z2 * 7.0), 0.42, PEARL, 8.5)
		m.box(Vector3(0, road - 13, 0), Vector3(38, 4.0, 13), "steelwork", true)
		for z: float in [-6.4, 6.4]:
			if m.lod < 2:
				m.bar(Vector3(-17, 8, z), Vector3(17, road - 16, z), 1.1)
				m.bar(Vector3(17, 8, z), Vector3(-17, road - 16, z), 1.1)
		m.prism(M.rect(59, 15.5), 172, 176.5, "steelwork", "steelwork", true)
		m.cornice(M.rect(59, 15.5), 176, 1.2, 1.0, "steelwork")
		for x: float in [-1.0, 1.0]:
			m.prism(M.rect(12, 12, x * 21), 177, 181, "steelwork", "steelwork")
		m.xf = Transform3D.IDENTITY
		m.beacon(at(s, -21, 183.5), 0.9)
		m.beacon(at(s, 21, 183.5), 0.9)
		m.beacon_steady(at(s, -30, 100), 0.5)
		m.beacon_steady(at(s, 30, 100), 0.5)
	m.tint = steel
	m.flood = Vector2(0.16, 0.16)
	suspend(m, d, [-19.4, -16.4, 16.4, 19.4], half, 178.5, 73.0, [186, 198], [d.y(-half - 186) + 12, d.y(half + 198) + 14], 4.0, 0.46, 22.0, true, 0.8, [-19.4, 19.4], PEARL)
	# Two-deck stiffening truss: road above, second deck nine metres below.
	for x: float in [-17.9, 17.9]:
		truss(m, d, x, -half - 186, half + 198, 8.6, 18.0, 0.6, 9.6)
	floor_beams(m, d, 17.0, -half - 186, half + 198, 1.3, 26.0)
	floor_beams(m, d, 17.0, -half - 186, half + 198, 1.2, 48.0, -8.9)
	if m.lod < 2:
		var ln := roundi((2 * half + 384) / 27.0)
		for i in ln:                            # lamps of the lower deck, seen through the lattice
			var q := lerpf(-half - 186, half + 198, (i + 0.5) / ln)
			for x: float in [-13.0, 13.0]:
				m.pt(at(q, x, d.y(q) - 2.4), 0.24, SODIUM, 9.0)
	m.tint = Color(0.60, 0.57, 0.51)
	for t: float in [-1.0, 1.0]:
		var s := t * (half + (186.0 if t < 0.0 else 198.0) + 28)
		for x: float in [-1.0, 1.0]:
			m.prism(M.rect(9, 56, x * 22.5, -s), -4, d.y(s) + 11, "granite", "granite")
	road_lamps(m, d, [-15.6, 15.6], -half - 180, half + 192, 30)

static func _cage(m: M, side: float, dx: float, y0: float, y1: float, w: float, t: float) -> void:
	var f := func(y: float) -> Vector2: return Vector2(lerpf(24.5, 22.4, (y - 6.0) / 166.0), lerpf(17.0, 13.5, (y - 6.0) / 166.0))
	var a: Vector2 = f.call(y0)
	var b: Vector2 = f.call(y1)
	for z: float in [-0.5, 0.5]:
		for k: float in [-0.5, 0.5]:
			m.bar(Vector3(side * a.x + dx + k * w, y0, z * a.y), Vector3(side * b.x + dx + k * w, y1, z * b.y), t)
		m.bar(Vector3(side * b.x + dx - w / 2, y1, z * b.y), Vector3(side * b.x + dx + w / 2, y1, z * b.y), t * 0.6)
		m.bar(Vector3(side * a.x + dx - w / 2, y0, z * a.y), Vector3(side * b.x + dx + w / 2, y1, z * b.y), t * 0.5)
		m.bar(Vector3(side * a.x + dx + w / 2, y0, z * a.y), Vector3(side * b.x + dx - w / 2, y1, z * b.y), t * 0.5)
	for k: float in [-0.5, 0.5]:
		var xa := side * a.x + dx + k * w
		var xb := side * b.x + dx + k * w
		if absf(dx) > 0.1 and signf(k) != signf(dx):
			continue
		m.bar(Vector3(xa, y0, -0.5 * a.y), Vector3(xb, y1, 0.5 * b.y), t * 0.55)
		m.bar(Vector3(xa, y0, 0.5 * a.y), Vector3(xb, y1, -0.5 * b.y), t * 0.55)
		m.bar(Vector3(xb, y1, -0.5 * b.y), Vector3(xb, y1, 0.5 * b.y), t * 0.6)

## Lattice arch between the legs: two ribs, webbing, and a spandrel up to a level beam.
static func _steel_arch(m: M, r: float, ys: float, rise: float, top: float, depth: float) -> void:
	var n := 10 if m.lod == 0 else 6
	for z: float in [-depth / 2, depth / 2]:
		var prev := Vector3.ZERO
		var pup := Vector3.ZERO
		for i in n + 1:
			var a := PI * i / n
			var c := Vector3(cos(a) * r, ys + sin(a) * rise * 0.88, z)
			var u := Vector3(cos(a) * r * 1.0, minf(ys + sin(a) * rise * 0.88 + 4.2, top), z)
			if i > 0:
				m.bar(prev, c, 0.9)
				m.bar(pup, u, 0.7)
				if m.lod < 2:
					m.bar(prev, u, 0.4)
					m.bar(c, u, 0.4)
					m.bar(Vector3(c.x, u.y, z), Vector3(c.x, top, z), 0.45)
			prev = c
			pup = u
		m.bar(Vector3(-r, top, z), Vector3(r, top, z), 1.2, "steelwork", 2.4)
	m.box(Vector3(0, top + 1.0, 0), Vector3(r * 2, 2.4, depth), "steelwork", true)
