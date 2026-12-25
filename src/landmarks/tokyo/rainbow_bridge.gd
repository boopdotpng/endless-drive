extends RefCounted
## Rainbow Bridge. Model -Z points along the bridge to Daiba, +X to the south-west; y = 0 is sea level.
## The two roads run in the same truss: expressway above, ordinary road and the guideway below.
const M := preload("res://src/landmarks/tokyo/tk_mesh.gd")
const WHITE := Color(0.90, 0.91, 0.90)
const CONCRETE := Color(0.60, 0.59, 0.56)
const LAMP := Color(1.0, 0.95, 0.84)
const MAIN := 285.0                    ## Towers at z = -MAIN (Daiba) and +MAIN (Shibaura).
const END := 399.0                     ## Suspended length to each anchorage.
const TOP := 126.0
const DECK_HALF := 14.6
const DROP := 8.6                      ## Upper road to lower road.
const CX := 14.4                       ## Cable planes.

## Road surface height of the upper (expressway) and lower deck, by distance along the bridge from mid-span.
static func upper_road(s: float) -> float: return 65.0 - 3.76e-5 * minf(absf(s), 520.0) ** 2
static func lower_road(s: float) -> float: return upper_road(s) - DROP

static func cable_y(s: float) -> float:
	var a := absf(s)
	if a <= MAIN:
		return lerpf(upper_road(0) + 3.4, TOP + 0.5, (a / MAIN) ** 2)
	var t := (a - MAIN) / (END - MAIN)
	return lerpf(TOP + 0.5, upper_road(END) + 1.0, t) - 9.0 * t * (1.0 - t)

static func build(m: M) -> void:
	deck(m)
	for sg: float in [-1.0, 1.0]:
		tower(m, sg * MAIN)
		anchorage(m, sg)
	cables(m)

static func deck(m: M) -> void:
	var step: float = [9.5, 28.5, 57.0][m.lod]
	var n := roundi(END * 2 / step)
	var w := DECK_HALF
	for i in n:
		var s0 := -END + step * i
		var s1 := s0 + step
		var u0 := upper_road(s0) - 0.25
		var u1 := upper_road(s1) - 0.25
		var l0 := u0 - DROP
		var l1 := u1 - DROP
		var bot := 2.4
		m.tint = Color(0.20, 0.20, 0.21)
		m.flood = Vector2(0.10, 0.10)
		m.bq(Vector3(-w, u0, s0), Vector3(w, u0, s0), Vector3(w, u1, s1), Vector3(-w, u1, s1), Vector3.UP, "roof")
		m.bq(Vector3(-w, l0, s0), Vector3(w, l0, s0), Vector3(w, l1, s1), Vector3(-w, l1, s1), Vector3.UP, "roof")
		m.tint = Color(0.55, 0.56, 0.56)
		m.flood = Vector2(0.30, 0.30)
		if m.lod < 2:
			m.bq(Vector3(-w, u0 - 1.6, s0), Vector3(w, u0 - 1.6, s0), Vector3(w, u1 - 1.6, s1), Vector3(-w, u1 - 1.6, s1), Vector3.DOWN, "bridge_white")
		m.bq(Vector3(-w, l0 - bot, s0), Vector3(w, l0 - bot, s0), Vector3(w, l1 - bot, s1), Vector3(-w, l1 - bot, s1), Vector3.DOWN, "bridge_white")
		m.tint = WHITE
		m.flood = Vector2(0.58, 0.52)
		for sg: float in [-1.0, 1.0]:
			var x := sg * w
			var out := Vector3(sg, 0, 0)
			# Chords: deep plate edges on both decks.
			m.bq(Vector3(x, u0 - 1.6, s0), Vector3(x, u1 - 1.6, s1), Vector3(x, u1 + 1.1, s1), Vector3(x, u0 + 1.1, s0), out, "bridge_white")
			m.bq(Vector3(x, l0 - bot, s0), Vector3(x, l1 - bot, s1), Vector3(x, l1 + 0.9, s1), Vector3(x, l0 + 0.9, s0), out, "bridge_white")
			if m.lod < 2:
				var xi := x - sg * 0.5
				m.bq(Vector3(xi, u0, s0), Vector3(xi, u1, s1), Vector3(xi, u1 + 1.1, s1), Vector3(xi, u0 + 1.1, s0), -out, "bridge_white")
				m.bq(Vector3(xi, u0 + 1.1, s0), Vector3(xi, u1 + 1.1, s1), Vector3(x, u1 + 1.1, s1), Vector3(x, u0 + 1.1, s0), Vector3.UP, "bridge_white")
			if m.lod == 0:
				var xm := x - sg * 0.45
				var a := Vector3(xm, l0 + 0.6, s0)
				var b := Vector3(xm, u0 - 1.4, s0)
				var c := Vector3(xm, l1 + 0.6, s1)
				var d := Vector3(xm, u1 - 1.4, s1)
				m.bar(a, b, 0.55, "bridge_white")
				m.bar(a if i % 2 == 0 else b, d if i % 2 == 0 else c, 0.75, "bridge_white")
				if sg > 0.0:
					m.bar(Vector3(-w, u0 - 2.4, s0), Vector3(w, u0 - 2.4, s0), 0.6, "bridge_white", 1.2)
				if i % 2 == 0:
					# Walkway lamps under the edge of the lower deck and strip lights over the lower road.
					m.gq(Vector3(sg * 5.6 - 0.3, u0 - 1.75, s0 + 1), Vector3(sg * 5.6 + 0.3, u0 - 1.75, s0 + 1), Vector3(sg * 5.6 + 0.3, u1 - 1.75, s1 - 5), Vector3(sg * 5.6 - 0.3, u1 - 1.75, s1 - 5), Vector3.DOWN, Color(0.86, 1.0, 0.92), 3.0)
			else:
				m.quad(m.lattice, Vector3(x, l0 + 0.5, s0), Vector3(x, l1 + 0.5, s1), Vector3(x, u1 - 1.5, s1), Vector3(x, u0 - 1.5, s0), [out],
					[Vector2(0, 0), Vector2(step / 19.0, 0), Vector2(step / 19.0, 1), Vector2(0, 1)], [Vector2(0.24, 0.32)], Color(WHITE, m.seed))
		# Expressway lamps: twin heads on masts in the middle of each edge.
		if m.lod > 0 or i % 4 == 0:
			for sg: float in [-1.0, 1.0]:
				var foot := Vector3(sg * (w - 0.3), u0, s0 + step * 0.5)
				var head := foot + Vector3(-sg * 2.4, 9.5, 0)
				if m.lod == 0:
					m.tint = Color(0.75, 0.76, 0.76)
					m.bar(foot, foot + Vector3.UP * 9.3, 0.18, "metal")
					m.bar(foot + Vector3.UP * 9.3, head, 0.14, "metal")
				m.pt(head, 0.40, LAMP, 10.0)

static func tower(m: M, z: float) -> void:
	var lx := 17.0
	m.tint = CONCRETE
	m.flood = Vector2(0.5, 0.3)
	m.prism(M.cham(56, 30, 6, 0, z), -8.0, 5.5, "plaster", "plaster")
	m.tint = WHITE
	# Legs step in twice on the way up; warm architectural uplighting models the chamfered white piers.
	var ds := [[5.5, 9.0, 7.6], [56.0, 8.0, 6.8], [96.0, 7.2, 6.0], [TOP, 6.6, 5.4]]
	for sg: float in [-1.0, 1.0]:
		for i in ds.size() - 1:
			var a: Array = ds[i]
			var b: Array = ds[i + 1]
			var xa := sg * lerpf(lx + 1.6, lx - 1.6, (a[0] - 5.5) / (TOP - 5.5))
			var xb := sg * lerpf(lx + 1.6, lx - 1.6, (b[0] - 5.5) / (TOP - 5.5))
			m.flood = Vector2(1.18 - 0.18 * i, 0.92 - 0.16 * i)
			var pa := M.cham(a[2] - 1.0, a[1], 1.1, xa, z) if m.lod < 2 else M.rect(a[2] - 1.0, a[1], xa, z)
			var pb := M.cham(a[2] - 1.4, a[1] - 0.4, 1.1, xb, z) if m.lod < 2 else M.rect(a[2] - 1.4, a[1] - 0.4, xb, z)
			m.frustum(pa, a[0], pb, b[0], "bridge_white", "bridge_white")
		m.flood = Vector2(0.95, 0.85)
		m.box(Vector3(sg * CX, TOP + 0.9, z), Vector3(4.6, 1.8, 5.0), "bridge_white")
	# Cross beams with haunched soffits: warm uplight wash at the crown and under the roadway.
	beam(m, z, TOP - 9.5, 7.5, 13.6, 7.0, 1.25)
	beam(m, z, 28.0, 5.0, 15.2, 5.0, 1.20)
	for sg: float in [-1.0, 1.0]:
		m.beacon(Vector3(sg * CX, TOP + 3.0, z), 0.9)
		m.beacon(Vector3(sg * (CX + 3.0), 78, z), 0.6)
		if m.lod < 2:
			for q: float in [-1.0, 1.0]:
				m.pt(Vector3(sg * 23.0, 7.0, z + q * 9.0), 0.55, Color(1.0, 0.86, 0.62), 11.0)
				# Subtle warm uplights at the deck-level and upper crossbeam haunches.
				m.pt(Vector3(sg * 13.2, 66.5, z + q * 4.4), 0.36, Color(1.0, 0.88, 0.66), 8.5)
				m.pt(Vector3(sg * 11.4, TOP - 10.2, z + q * 3.0), 0.34, Color(1.0, 0.92, 0.74), 8.0)

static func beam(m: M, z: float, y: float, h: float, half: float, drop: float, flood: float) -> void:
	var n := 10 if m.lod == 0 else 4
	m.flood = Vector2(flood, flood)
	var d := 2.4
	for i in n:
		var x0 := lerpf(-half, half, float(i) / n)
		var x1 := lerpf(-half, half, float(i + 1) / n)
		var b0 := y - drop * absf(x0 / half) ** 3
		var b1 := y - drop * absf(x1 / half) ** 3
		for sg: float in [-1.0, 1.0]:
			m.bq(Vector3(x0, b0, z + d * sg), Vector3(x1, b1, z + d * sg), Vector3(x1, y + h, z + d * sg), Vector3(x0, y + h, z + d * sg), Vector3(0, 0, sg), "bridge_white")
		m.bq(Vector3(x0, b0, z - d), Vector3(x1, b1, z - d), Vector3(x1, b1, z + d), Vector3(x0, b0, z + d), Vector3.DOWN, "bridge_white")
		m.bq(Vector3(x0, y + h, z - d), Vector3(x1, y + h, z - d), Vector3(x1, y + h, z + d), Vector3(x0, y + h, z + d), Vector3.UP, "bridge_white")

static func anchorage(m: M, sg: float) -> void:
	# Concrete block 45 x 70 m that swallows the cables, road deck cut through its shoulders.
	var z0 := sg * END
	var z1 := sg * (END + 70.0)
	var y := lower_road(END)
	m.tint = CONCRETE
	m.flood = Vector2(0.30, 0.10)
	m.prism(M.rect(47, 70, 0, (z0 + z1) / 2), -6.0, 30.0, "plaster", "plaster")
	m.prism(M.rect(45, 45, 0, sg * (END + 22.5)), 30.0, y - 2.6, "plaster", "plaster")
	for s: float in [-1.0, 1.0]:
		m.prism(M.rect(4.5, 45, s * 19.8, sg * (END + 22.5)), y - 2.6, y + 6.0, "plaster", "plaster")
	if m.lod < 2:
		m.box(Vector3(0, y - 1.35, sg * (END + 35)), Vector3(29, 2.2, 70), "plaster", true)
		m.box(Vector3(0, upper_road(END) - 1.6, sg * (END + 35)), Vector3(22, 2.4, 70), "plaster", true)

static func cables(m: M) -> void:
	var side := 5 if m.lod == 0 else 3
	for sg: float in [-1.0, 1.0]:
		for seg: Array in [[-END, -MAIN, 6], [-MAIN, MAIN, 30], [MAIN, END, 6]]:
			var n: int = seg[2] if m.lod == 0 else seg[2] / 2
			var p := PackedVector3Array()
			for i in n + 1:
				var s := lerpf(seg[0], seg[1], float(i) / n)
				p.append(Vector3(sg * CX, cable_y(s), s))
			m.tint = WHITE
			m.flood = Vector2(0.72, 0.72)
			m.cable(p, 0.42 if m.lod == 0 else 0.7, side, "bridge_white")
		# Hangers and the jewel-like necklace lamps on the main cables: warm pearl, coral-rose and seafoam-jade.
		var step := 9.5 if m.lod == 0 else (15.5 if m.lod == 1 else 28.5)
		var k := 0
		var s := -END + 9.5
		while s < END - 5.0:
			var y := cable_y(s)
			if absf(absf(s) - MAIN) > 5.0:
				if m.lod == 0 and y - upper_road(s) > 1.5:
					m.tint = Color(0.82, 0.82, 0.80)
					m.flood = Vector2(0.45, 0.45)
					m.bar(Vector3(sg * CX, upper_road(s) + 0.8, s), Vector3(sg * CX, y, s), 0.14, "bridge_white")
				var c: Color = [Color(1.0, 0.88, 0.66), Color(1.0, 0.58, 0.46), Color(0.56, 0.96, 0.78)][k % 3]
				m.pt(Vector3(sg * (CX + 0.5), y + 0.55, s), 0.46 if m.lod < 2 else 0.78, c, 14.5)
			s += step
			k += 1

# ------------------------------------------------------------------ approaches
## Shibaura approaches in metres (x east, z south) from the loop anchor, traced from the map. Heights follow the real gradients.
const LOOP: PackedFloat32Array = [236.5, -69.5, 186.4, -89.8, 135.7, -108.6, 112.8, -116.2, 78.4, -126.8, 43.4, -135.8, 13.9, -141.2, -10.1, -142.9, -28.7, -141.7, -41.7, -139.4, -54.5, -136.0, -66.9, -131.4, -78.9, -125.9, -90.3, -119.1, -106.0, -106.9, -120.0, -92.9, -128.1, -82.4, -135.0, -71.1, -143.4, -53.1, -147.3, -40.4, -150.9, -20.9, -151.7, -1.1, -150.4, 12.1, -147.8, 25.1, -141.9, 44.0, -136.3, 56.0, -125.7, 72.8, -117.6, 83.3, -103.5, 97.2, -87.5, 109.0, -75.9, 115.4, -57.4, 122.7, -44.7, 126.1, -31.6, 128.2, -18.4, 129.1, -5.1, 128.8, 8.0, 127.1, 20.9, 124.0, 33.4, 119.6, 45.5, 114.2, 56.9, 107.6, 67.7, 100.0, 82.5, 86.7, 91.6, 77.0, 102.8, 60.7, 111.7, 42.9, 118.5, 24.3, 122.7, 4.9, 124.2, -8.3, 125.2, -34.7, 124.5, -94.3, 124.4, -120.8, 123.9, -167.2, 122.0, -300.0, 121.5, -467.0]
const EXPRESS: PackedFloat32Array = [246.7, -66.5, 215.8, -84.2, 196.5, -98.0, 178.7, -113.7, 163.2, -131.7, 150.0, -151.4, 139.2, -172.5, 131.3, -194.9, 126.1, -218.1, 123.6, -241.7, 122.8, -265.4, 122.6, -384.3, 120.1, -728.8]

## Centre lines with road heights: {"lower": the 28 m wide loop (two roads and two guideway tracks), "upper": the expressway}.
static func approaches() -> Dictionary:
	return {"lower": _rise(LOOP, lower_road(END + 5), 8.0, 0.034), "upper": _rise(EXPRESS, upper_road(END + 5), 28.0, 0.042)}

static func _rise(f: PackedFloat32Array, y0: float, y1: float, grade: float) -> PackedVector3Array:
	var o := PackedVector3Array()
	var y := y0
	for i in range(0, f.size(), 2):
		if i > 0:
			y = maxf(y - grade * Vector2(f[i] - f[i - 2], f[i + 1] - f[i - 1]).length(), y1)
		o.append(Vector3(f[i], y, f[i + 1]))
	return o

static func loop(m: M) -> void:
	var a := approaches()
	ribbon(m, a.lower, 14.2, 2.6, 36.0, true)
	ribbon(m, a.upper, 9.6, 2.4, 45.0, false)

static func ribbon(m: M, path: PackedVector3Array, half: float, depth: float, span: float, rails: bool) -> void:
	var p := path
	if m.lod == 2:
		p = PackedVector3Array()
		for i in path.size():
			if i % 3 == 0 or i == path.size() - 1:
				p.append(path[i])
	var side := PackedVector3Array()
	for i in p.size():
		var t := p[mini(i + 1, p.size() - 1)] - p[maxi(i - 1, 0)]
		side.append(Vector3(-t.z, 0, t.x).normalized())
	var run := 0.0
	var next := span * 0.5
	for i in p.size() - 1:
		var a := p[i] - Vector3.UP * 0.25
		var b := p[i + 1] - Vector3.UP * 0.25
		var u := side[i] * half
		var v := side[i + 1] * half
		var dn := Vector3.UP * depth
		m.tint = Color(0.22, 0.22, 0.23)
		m.flood = Vector2(0.18, 0.18)
		m.bq(a - u, a + u, b + v, b - v, Vector3.UP, "roof")
		m.tint = Color(0.66, 0.66, 0.64)
		m.flood = Vector2(0.16, 0.16)
		m.bq(a - u * 0.8 - dn, a + u * 0.8 - dn, b + v * 0.8 - dn, b - v * 0.8 - dn, Vector3.DOWN, "plaster")
		for sg: float in [-1.0, 1.0]:
			var n := side[i] * sg
			m.bq(a + u * sg - dn * 0.45, b + v * sg - dn * 0.45, b + v * sg + Vector3.UP * 1.2, a + u * sg + Vector3.UP * 1.2, n, "plaster")
			m.bq(a + u * sg * 0.8 - dn, b + v * sg * 0.8 - dn, b + v * sg - dn * 0.45, a + u * sg - dn * 0.45, (n - Vector3.UP).normalized(), "plaster")
			if m.lod < 2:
				var k := (half - 0.35) / half
				m.bq(a + u * sg * k, b + v * sg * k, b + v * sg * k + Vector3.UP * 1.2, a + u * sg * k + Vector3.UP * 1.2, -n, "plaster")
				m.bq(a + u * sg * k + Vector3.UP * 1.2, b + v * sg * k + Vector3.UP * 1.2, b + v * sg + Vector3.UP * 1.2, a + u * sg + Vector3.UP * 1.2, Vector3.UP, "plaster")
			if rails and m.lod == 0:
				# Concrete guideway beams for the rubber-tyred line in the middle.
				m.tint = Color(0.5, 0.5, 0.49)
				for o: float in [0.8, 4.0]:
					var q := side[i] * sg * o
					var r := side[i + 1] * sg * o
					m.bq(a + q + Vector3.UP * 0.9, b + r + Vector3.UP * 0.9, b + r * (1 + 0.4 / o) + Vector3.UP * 0.9, a + q * (1 + 0.4 / o) + Vector3.UP * 0.9, Vector3.UP, "plaster")
					for g: float in [1.0, 1 + 0.4 / o]:
						m.bq(a + q * g, b + r * g, b + r * g + Vector3.UP * 0.9, a + q * g + Vector3.UP * 0.9, n if g > 1.0 else -n, "plaster")
				m.tint = Color(0.66, 0.66, 0.64)
		var l := a.distance_to(b)
		while run + l > next:
			var t := (next - run) / l
			var c := a.lerp(b, t)
			var s := side[i].lerp(side[i + 1], t).normalized()
			var f := s.cross(Vector3.UP)
			m.tint = CONCRETE
			m.flood = Vector2(0.12, 0.05)
			var y := c.y - depth
			m.obox(Vector3(c.x, y - 1.2, c.z), s * half * 0.82, Vector3.UP * 1.2, f * 1.4, "plaster")
			for sg: float in ([-0.55, 0.55] if half > 12.0 else [0.0]):
				m.obox(Vector3(c.x, (y - 2.4) / 2 - 0.5, c.z) + s * half * sg, s * 1.5, Vector3.UP * ((y - 2.4) / 2 + 0.5), f * 1.2, "plaster", false)
			for sg: float in [-1.0, 1.0]:
				var foot := c + s * sg * (half - 0.2)
				if m.lod == 0:
					m.tint = Color(0.7, 0.71, 0.71)
					m.bar(foot, foot + Vector3.UP * 8.5, 0.18, "metal")
					m.bar(foot + Vector3.UP * 8.5, foot + Vector3.UP * 8.8 - s * sg * 2.0, 0.14, "metal")
				m.pt(foot + Vector3.UP * 8.7 - s * sg * 2.0, 0.28, Color(1.0, 0.62, 0.26), 9.0)
			next += span
		run += l
