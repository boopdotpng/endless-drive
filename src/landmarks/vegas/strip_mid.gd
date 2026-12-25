extends RefCounted
## Middle of the Strip: iron tower, lake, glass centre.
const Kit := preload("res://src/landmarks/vegas/vg_kit.gd")
const South := preload("res://src/landmarks/vegas/strip_south.gd")

# Outer and inner half width of the iron tower at half scale.
const TOWER := [[0.0, 30.0, 18.0], [10.0, 25.0, 13.6], [20.0, 20.4, 9.8], [28.5, 17.4, 7.6], [40.0, 13.4, 5.4], [50.0, 10.8, 3.9], [57.5, 9.4, 3.2]]
static func _w(y: float, col: int) -> float:
	for i in TOWER.size() - 1:
		if y <= TOWER[i + 1][0]:
			return lerpf(TOWER[i][col], TOWER[i + 1][col], (y - TOWER[i][0]) / (TOWER[i + 1][0] - TOWER[i][0]))
	return TOWER[-1][col]
static func _top(y: float) -> float: return 1.5 + 7.4 * pow(1.0 - (y - 57.5) / 81.0, 1.65)

static func half_eiffel(k: Kit, _R: Dictionary) -> void:
	k.xf = Transform3D(Basis(Vector3.UP, PI / 4), Vector3.ZERO)
	var iron := Color(0.76, 0.54, 0.28, 0.49)
	var dark := Color(0.60, 0.42, 0.22, 0.44)
	k.rough = 0.42
	k.metal = 0.55
	var ys := [0.0, 7.0, 14.0, 21.0, 28.5, 36.0, 43.5, 50.5, 57.5] if k.lod == 0 else ([0.0, 14.0, 28.5, 43.0, 57.5] if k.lod == 1 else [0.0, 28.5, 57.5])
	for q in 4:
		var s := Vector2(1 if q in [0, 3] else -1, 1 if q < 2 else -1)
		for i in ys.size() - 1:
			var y0: float = ys[i]
			var y1: float = ys[i + 1]
			var c := []
			for y: float in [y0, y1]:
				var o := _w(y, 1)
				var n := _w(y, 2)
				c.append([Vector3(o * s.x, y, o * s.y), Vector3(n * s.x, y, o * s.y), Vector3(n * s.x, y, n * s.y), Vector3(o * s.x, y, n * s.y)])
			if k.lod == 2:
				for j in 4:
					k.flat("solid", c[0][j], c[0][(j + 1) % 4], c[1][(j + 1) % 4], c[1][j], (c[0][j] + c[0][(j + 1) % 4]) * 0.5 - (c[0][0] + c[0][2]) * 0.5, dark)
				continue
			for j in 4:
				var e := (j + 1) % 4
				k.bar(c[0][j], c[1][j], 1.15, iron)
				k.bar(c[0][j], c[1][e], 0.42, dark)
				k.bar(c[0][e], c[1][j], 0.42, dark)
				k.bar(c[1][j], c[1][e], 0.5, dark)
				if k.lod == 0: # Second, finer lattice.
					var m0: Vector3 = (c[0][j] + c[0][e]) * 0.5
					var m1: Vector3 = (c[1][j] + c[1][e]) * 0.5
					var a: Vector3 = (c[0][j] + c[1][j]) * 0.5
					var b: Vector3 = (c[0][e] + c[1][e]) * 0.5
					for p: Array in [[m0, a], [m0, b], [m1, a], [m1, b]]:
						k.bar(p[0], p[1], 0.24, dark)
			var out := Vector3(s.x, 0.4, s.y).normalized()
			k.run(c[0][0] + out * 0.7, c[1][0] + out * 0.7, out, Kit.GOLD, "sparkle", 0.9, 1, 9.0, y0)
		k.prism("solid", Kit.rect(7.2, 7.2, s * 24.0), -1.5, 1.6, Color(0.6, 0.54, 0.45, 0.35), Color(0.6, 0.54, 0.45, 0.2))
	# Decks with their restaurants.
	for d: Array in [[28.5, 18.6, 3.2], [57.5, 10.6, 2.6]]:
		k.prism("wall", Kit.rect(d[1] - 1.6, d[1] - 1.6), d[0], d[0] + d[2])
		k.box(Vector3(0, d[0] - 0.4, 0), Vector3(d[1], 0.7, d[1]), iron)
		k.box(Vector3(0, d[0] + d[2] + 0.2, 0), Vector3(d[1] - 0.6, 0.3, d[1] - 0.6), iron)
		k.outline(Kit.rect(d[1], d[1]), d[0] - 0.4, Kit.GOLD, "wave", 0.6, 1, 6.0)
	# Great arches between the feet, rimmed with warm champagne-gold Parisian lamp lines.
	if k.lod < 2:
		for q in 4:
			var b := Basis(Vector3.UP, PI / 2 * q)
			var last := []
			for i in 13:
				var a := PI * i / 12.0
				var p := b * Vector3(cos(a) * 17.6, 8.0 + sin(a) * 16.4, 21.0 - sin(a) * 3.4)
				var o := b * Vector3(cos(a) * 19.2, 8.0 + sin(a) * 18.4, 21.0 - sin(a) * 3.4)
				if i > 0:
					k.bar(last[0], p, 0.5, iron)
					k.bar(last[1], o, 0.5, iron)
					k.bar(last[0], o, 0.22, dark)
					var out_n := b * Vector3(0.0, 0.15, 1.0).normalized()
					k.run(last[1] + out_n * 0.45, o + out_n * 0.45, out_n, Kit.GOLD, "wave", 0.75, 1, 6.5, i * 3.0)
				last = [p, o]
	# The single shaft above.
	var n := k.pick(13, 7, 3)
	for i in n:
		var y0 := 60.0 + (138.0 - 60.0) * i / n
		var y1 := 60.0 + (138.0 - 60.0) * (i + 1) / n
		for j in 4:
			var u := Vector2(1, 1).rotated(PI / 2 * j)
			var v := Vector2(1, 1).rotated(PI / 2 * (j + 1))
			var a := Kit._v(u * _top(y0), y0)
			var b := Kit._v(v * _top(y0), y0)
			var c := Kit._v(v * _top(y1), y1)
			var d := Kit._v(u * _top(y1), y1)
			if k.lod == 2:
				k.flat("solid", a, b, c, d, a + b, dark)
				continue
			k.bar(a, d, 0.8, iron)
			k.bar(a, c, 0.34, dark)
			k.bar(b, d, 0.34, dark)
			k.bar(d, c, 0.4, dark)
			var out := Vector3(u.x, 0, u.y).normalized()
			k.run(a + out * 0.5, d + out * 0.5, out, Kit.GOLD, "sparkle", 0.9, 1, 9.0, y0 * 3.0)
	k.box(Vector3(0, 139.4, 0), Vector3(3.6, 1.5, 3.6), iron)
	k.outline(Kit.rect(3.6, 3.6), 141.0, Kit.WHITE, "wave", 0.5, 1, 7.0)
	k.lathe(Kit.pts([2.4, 141, 2.2, 145, 1.0, 148, 0.35, 149, 0.15, 164.6]), k.pick(10, 6, 4), Vector2.ZERO, iron)
	k.beacon(Vector3(0, 164.8, 0))
	k.glow(Vector3(0, 146, 0), 3.0, Kit.GOLD, 0.0, 0.95)
	k.glow(Vector3(0, 58.0, 0), 3.8, Kit.WARM, 0.0, 0.75)
	k.rough = 0.75
	k.metal = 0.0
	k.xf = Transform3D.IDENTITY
	k.spill(Vector3(-24, 14, 0), Vector3.LEFT, 34, 26, Kit.GOLD, 4.5, 72.0)

static func mansard(k: Kit, r: PackedVector2Array, y: float, h: float, inset: float) -> void:
	var slate := Color(0.44, 0.52, 0.62, 0.5)
	var top := Kit.grow(r, -inset)
	k.wall("solid", r, y, top, y + h, slate)
	k.cap(top, y + h, Color(0.3, 0.33, 0.36, 0.0))
	k.band(r, y - 0.8, 1.2, 0.9, Color(0.86, 0.78, 0.64, 0.42))
	if k.lod < 2:
		for f: Array in Kit.along(r, k.pick(6, 12, 0)):
			var n := Vector3(f[1].x, 0, f[1].y)
			var b := Basis(Vector3.UP.cross(n), Vector3.UP, n)
			var o := Kit._v(f[0], y + h * 0.36) - n * inset * 0.25
			k.box(o, Vector3(1.0, h * 0.22, 0.9), Color(0.82, 0.75, 0.62, 0.3), b)
			k.light_quad(o + b * Vector3(-0.6, -h * 0.15, 0.95), o + b * Vector3(0.6, -h * 0.15, 0.95), o + b * Vector3(0.6, h * 0.15, 0.95), o + b * Vector3(-0.6, h * 0.15, 0.95), n, Kit.WARM, 2.4)

static func paris_hotel(k: Kit, R: Dictionary) -> void:
	k.podium(R.podium, 15.0, Color(0.72, 0.64, 0.52), "parisian", Kit.GOLD, "wave")
	k.mass("parisian", R.tower, 0, 98, 15)
	for y: float in [30.0, 84.0]:
		k.band(R.tower, y, 1.6, 0.7, Color(0.88, 0.80, 0.66, 0.4))
	mansard(k, R.tower, 98, 11.0, 4.0)
	k.outline_neon(R.tower, 97.0, Kit.GOLD, 0.3, 4.0, "steady", 1.1)
	k.lathe(Kit.pts([7, 109, 7, 114, 5.4, 118, 0.6, 121.5, 0.2, 128]), k.pick(16, 8, 5), Kit.centre(R.tower), Color(0.34, 0.42, 0.50, 0.4))
	k.beacon(Vector3(0, 128, 0))
	k.crown(R.tower, Vector2(-0.7, 0.7), 88.5, "La Lumière", 11.0, Kit.WHITE)
	k.crown(R.tower, Vector2(-0.7, -0.7), 88.5, "La Lumière", 11.0, Kit.WHITE)
	k.ribbon(R.podium, Vector2(-1, 0), 10.0, 13.6, 2)
	k.canopy(Vector3(-160, 0, 66), Vector3.LEFT, 26, 12, 6.2, Color(0.30, 0.24, 0.16, 0.2), Kit.WARM, "LA LUMIERE", Kit.PINK)
	# Opera and town-hall fronts on the pavement.
	var x := -178.0
	for f: Array in [[-28.0, 17.0, 26.0], [16.0, 15.0, 22.0], [46.0, 13.0, 25.0]]:
		var q := Kit.rect(9.0, f[1], Vector2(x + 12.0, f[0] - 12.0))
		k.mass("parisian", q, 0, f[2], 0)
		mansard(k, q, f[2], 6.0, 2.2)
		for i in 5:
			var z: float = f[0] - 12.0 + (i - 2) * f[1] * 0.36
			k.arch(Vector3(x + 2.9, 0, z), Vector3.BACK, Vector3.LEFT, f[1] * 0.24, 6.6, Kit.WARM, 3.0, 0.4)
	# Two-thirds triumphal arch.
	var a := Vector3(-101, 0, 96)
	k.xf = Transform3D(Basis.IDENTITY, a)
	var st := Color(0.84, 0.76, 0.62, 0.46)
	for s: float in [-1.0, 1.0]:
		k.box(Vector3(0, 9.0, s * 9.4), Vector3(6.4, 10.5, 4.6), st)
		k.box(Vector3(-6.9, 6.5, s * 9.4), Vector3(0.6, 4.0, 2.6), Color(0.78, 0.70, 0.56, 0.5))
	k.box(Vector3(0, 23.5, 0), Vector3(6.4, 4.4, 14.0), st)
	k.box(Vector3(0, 20.0, 0), Vector3(7.0, 0.5, 14.6), st)
	k.box(Vector3(0, 28.4, 0), Vector3(6.9, 0.6, 14.5), st)
	for s: float in [-1.0, 1.0]: # Side passages and attic panels.
		k.arch(Vector3(0, 0, s * 14.05), Vector3.UP.cross(Vector3(0, 0, s)), Vector3(0, 0, s), 5.2, 11.0, Color(0.9, 0.5, 0.22), 0.7, 0.8, st)
		k.box(Vector3(0, 23.8, s * 14.1), Vector3(4.4, 2.0, 0.25), Color(0.78, 0.70, 0.56, 0.5))
		for i in 5:
			k.box(Vector3(s * 6.5, 24.0, (i - 2) * 5.4), Vector3(0.25, 1.9, 1.9), Color(0.78, 0.70, 0.56, 0.5))
	if k.lod == 0: # Curved soffit.
		for i in 8:
			var p := PI * i / 8.0
			var q := PI * (i + 1) / 8.0
			var u := Vector3(0, 14.4 + sin(p) * 4.8, cos(p) * 4.8)
			var v := Vector3(0, 14.4 + sin(q) * 4.8, cos(q) * 4.8)
			var w := Vector3.RIGHT * 6.4
			k.flat("solid", u - w, v - w, v + w, u + w, Vector3(0, 14, 0) - u, st)
			for s: float in [-6.4, 6.4]:
				k.flat("solid", u + Vector3(s, 0, 0), v + Vector3(s, 0, 0), Vector3(s, 19.6, v.z), Vector3(s, 19.6, u.z), Vector3(s, 0, 0), st)
	k.xf = Transform3D.IDENTITY
	balloon(k, Vector2(-186, 117))
	k.spill(Vector3(-178, 10, 0), Vector3.LEFT, 90, 14, Kit.WARM, 5.0, 45.0)

## Tethered balloon sign, 46 m, teal and crimson gores with neon seams of our own.
static func balloon(k: Kit, c: Vector2) -> void:
	var prof := PackedVector2Array()
	for i in k.pick(15, 8, 5):
		var a := PI * i / float(k.pick(14, 7, 4))
		var y := -cos(a)
		prof.append(Vector2(maxf(sin(a) * 12.6 * (1.0 if y > 0.0 else 1.0 - 0.18 * y * y), 1.6 if y < 0.0 else 0.1), 31.0 + y * (15.0 if y > 0.0 else 17.0)))
	var n := 16
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var col := Color(0.05, 0.42, 0.50, 0.44) if i % 2 == 0 else Color(0.62, 0.06, 0.14, 0.44)
		for j in prof.size() - 1:
			var p := prof[j]
			var q := prof[j + 1]
			var d0 := Vector2(cos(a0), sin(a0))
			var d1 := Vector2(cos(a1), sin(a1))
			var sl := Vector2(q.y - p.y, p.x - q.x).normalized()
			var n0 := Vector3(d0.x * sl.x, sl.y, d0.y * sl.x)
			var n1 := Vector3(d1.x * sl.x, sl.y, d1.y * sl.x)
			k.quad("solid", [Kit._v(c + d0 * p.x, p.y), Kit._v(c + d1 * p.x, p.y), Kit._v(c + d1 * q.x, q.y), Kit._v(c + d0 * q.x, q.y)], [n0, n1, n1, n0], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], col)
			if k.lod < 2:
				k.neon(Kit._v(c + d0 * (p.x + 0.12), p.y), Kit._v(c + d0 * (q.x + 0.12), q.y), n0, Kit.GOLD if i % 2 == 0 else Kit.CYAN, 0.09, 6.0, "burst", p.y * 2.0)
	for y: float in [26.0, 33.0]:
		var r := 12.5 if y > 30.0 else 11.7
		k.outline(Kit.ellipse(r, r, 24, c), y, Kit.GOLD, "chase", 0.5, 2, 6.0, 0.35, 0.1)
	k.prism("solid", Kit.ellipse(6.5, 6.5, 12, c), -1.5, 5.0, Color(0.5, 0.42, 0.3, 0.3))
	var arc := PackedVector2Array()
	for i in 21:
		arc.append(c + Vector2(cos(TAU * i / 20.0), sin(TAU * i / 20.0)) * 6.7)
	k.screen_path(arc, 5.2, 12.0, 0, 0.85, true)
	for i in 8:
		var d := Vector2(cos(TAU * i / 8.0), sin(TAU * i / 8.0))
		k.bar(Kit._v(c + d * 6.0, 12.0), Kit._v(c + d * 2.4, 15.0), 0.2, Color(0.6, 0.5, 0.3, 0.4))
	k.spill(Kit._v(c, 18) + Vector3.LEFT * 12, Vector3.LEFT, 14, 20, Kit.GOLD, 6.0, 46.0)

static func chevron(k: Kit, R: Dictionary) -> void:
	var tr := Color(0.70, 0.68, 0.76, 0.35)
	k.height = 122.0
	k.tower("chevron", R.tower, -1.5, 122, tr, [18.0], 5.0)
	k.tower("chevron", R.wa, -1.5, 80, tr, [], 3.0)
	k.tower("chevron", R.wb, -1.5, 80, tr, [], 3.0)
	k.outline_neon(R.tower, 117.5, Kit.VIOLET, 0.4, 6.0)
	k.crown(R.tower, Vector2(-1, 0.4), 101.0, "STARDRIFT", 8.0, Kit.VIOLET, false)
	k.crown(R.tower, Vector2(-1, -0.4), 101.0, "STARDRIFT", 8.0, Kit.VIOLET, false)
	# Wrap-round screens on the pavement side.
	k.mass("shop", Kit.pts([-108, -46, -36, -52, -36, 52, -108, 46]), -1.5, 22.0)
	k.screen_path(Kit.pts([-60, -50.6, -108.6, -46.6, -108.6, 46.6, -60, 50.6]), 6.0, 21.0, 5, 0.75)
	k.outline(Kit.pts([-108, -46, -36, -52, -36, 52, -108, 46]), 22.0, Kit.VIOLET, "chase", 0.6, 1, 6.0)
	k.spill(Vector3(-109, 13, 0), Vector3.LEFT, 92, 15, Color(0.7, 0.5, 1.0), 6.0, 60.0)

static func lake_hotel(k: Kit, R: Dictionary) -> void:
	var trim := Color(0.90, 0.82, 0.68, 0.44)
	k.mass("tuscan", R.tower, -1.5, 118, 0)
	for y: float in [16.0, 60.0, 104.0]:
		k.band(R.tower, y, 1.8, 0.9, trim)
	k.band(R.tower, 117.0, 2.0, 1.6, trim)
	k.mass("tuscan", Kit.grow(R.tower, -4.0), 118, 130, 116)
	k.band(Kit.grow(R.tower, -4.0), 129.0, 1.6, 1.2, trim)
	k.outline_neon(R.tower, 119.4, Kit.GOLD, 0.34, 4.5)
	k.outline_neon(Kit.grow(R.tower, -4.0), 130.2, Kit.WARM, 0.28, 4.0)
	# Middle block with a columned lantern: 155 m.
	var c := Kit.centre(R.cupola)
	k.mass("tuscan", Kit.scaled(R.cupola, 1.7, c), 118, 138, 116)
	k.band(Kit.scaled(R.cupola, 1.7, c), 137.0, 1.6, 1.2, trim)
	if k.lod < 2:
		for i in 12:
			k.column(c + Vector2(cos(TAU * i / 12.0), sin(TAU * i / 12.0)) * 8.6, 138.6, 146.0, 0.6, trim)
	k.lathe(Kit.pts([6.6, 138, 6.6, 146, 9.6, 146.2, 9.6, 147.4, 8.0, 149, 5.2, 152, 1.0, 153.6, 0.25, 158]), k.pick(20, 10, 6), c, Color(0.80, 0.74, 0.62, 0.48))
	k.beacon(Kit._v(c, 158.0))
	k.crown(R.tower, Vector2(1, 0.4), 107.5, "Lago Sereno", 11.0, Kit.WARM)
	k.crown(R.tower, Vector2(1, -0.4), 107.5, "Lago Sereno", 11.0, Kit.WARM)
	k.tower("tuscan", R.spa, -1.5, 120, trim, [16.0, 104.0], 6.0)
	# Lakeside village: tiled roofs, arcades and little towers down to the water.
	var tile := Color(0.66, 0.34, 0.20, 0.28)
	var cream := [Color(0.90, 0.78, 0.58, 0.42), Color(0.86, 0.66, 0.46, 0.42), Color(0.92, 0.84, 0.68, 0.42), Color(0.80, 0.60, 0.46, 0.42)]
	for i in 14:
		var z := -104.0 + i * 15.6
		var x := 100.0 + 22.0 * sin(i * 0.72) + (i % 3) * 4.0
		var w := 6.6
		var h := 8.0 + (i * 7 % 5) * 1.8
		k.style = "tuscan"
		k.up_base = 0.0
		var q := Kit.rect(9.0, w, Vector2(x, z))
		k.wall("wall", q, -1.5, q, h)
		k.wall("solid", Kit.grow(q, 0.8), h, Kit.rect(1.4, 0.4, Vector2(x, z)), h + 4.0, tile)
		if k.lod == 0:
			k.arch(Vector3(x + 9.05, 0, z - 2.6), Vector3.FORWARD, Vector3.RIGHT, 3.2, 4.6, Kit.WARM, 2.8, 0.4, cream[i % 4])
			k.arch(Vector3(x + 9.05, 0, z + 2.6), Vector3.FORWARD, Vector3.RIGHT, 3.2, 4.6, Kit.WARM, 2.8, 0.4, cream[i % 4])
	for q: Array in [[118, -70, 24.0], [122, 60, 20.0]]:
		var b := Kit.rect(3.4, 3.4, Vector2(q[0], q[1]))
		k.mass("block", b, -1.5, q[2], 0)
		k.wall("solid", Kit.grow(b, 0.8), q[2], Kit.rect(0.1, 0.1, Vector2(q[0], q[1])), q[2] + 5.0, tile)
	# Drive-in canopy: glass and iron.
	k.box(Vector3(82, 11.0, 0), Vector3(22, 0.5, 16), Color(0.45, 0.40, 0.32, 0.4))
	k.outline(Kit.rect(22, 16, Vector2(82, 0)), 11.0, Kit.WARM, "wave", 0.5, 2, 5.0)

static func lake_show(k: Kit, R: Dictionary) -> void:
	k.water(R.lake, -0.35)
	k.wall("solid", R.lake, -2.0, R.lake, 0.25, Color(0.70, 0.62, 0.50, 0.25))
	k.wall("solid", Kit.grow(R.lake, 0.9), -2.0, Kit.grow(R.lake, 0.9), 0.75, Color(0.78, 0.70, 0.58, 0.25))
	if k.lod < 2:
		for f: Array in Kit.along(R.lake, 11.0): # Globe lamps on the balustrade.
			var b := Kit._v(f[0] + f[1] * 0.45, 0.5)
			k.box(b + Vector3.UP * 0.7, Vector3(0.3, 0.75, 0.3), Color(0.78, 0.70, 0.58, 0.3))
			k.glow(b + Vector3.UP * 1.75, 0.28, Kit.WARM, 0.0, 0.8)
	# Long bow of jets facing the Strip, two rings, and the tall cannons behind. lean = the way a jet sways.
	var n := k.pick(150, 60, 24)
	for i in n:
		var s := float(i) / (n - 1)
		var a := lerpf(-1.15, 1.15, s)
		var p := Vector3(-28.0 + cos(a) * 76.0, -0.3, sin(a) * 118.0)
		k.jet(p, Vector3(cos(a) * 0.4, 0, sin(a)).normalized() if i % 2 == 0 else Vector3(-cos(a), 0, 0.3).normalized(), s, 0)
	for z: float in [-52.0, 52.0]:
		var m := k.pick(28, 14, 6)
		for i in m:
			var a := TAU * i / m
			k.jet(Vector3(4.0 + cos(a) * 15.0, -0.3, z + sin(a) * 15.0), Vector3(cos(a), 0, sin(a)), float(i) / m, 1)
	var c := k.pick(25, 13, 9)
	for i in c:
		var s := float(i) / (c - 1)
		k.jet(Vector3(-6.0 + 10.0 * sin(PI * s), -0.3, lerpf(-88.0, 88.0, s)), Vector3.UP, s, 2)

static func twin_slabs(k: Kit, R: Dictionary) -> void:
	var tr := Color(0.72, 0.73, 0.76, 0.2)
	k.podium(R.podium, 24.0, Color(0.34, 0.34, 0.37), "slab", Kit.WHITE, "wave")
	k.podium(R.mid, 24.0, Color(0.34, 0.34, 0.37), "slab", Kit.WHITE, "wave")
	k.tower("slab", R.east, 0, 184, tr, [], 5.0)
	k.tower("slab", R.west, 0, 184, tr, [], 5.0)
	if k.lod < 2: # Terraces: white slab edges all the way up.
		for q: PackedVector2Array in [R.east, R.west]:
			for i in k.pick(16, 8, 0):
				k.band(q, 32.0 + i * (144.0 / k.pick(16, 8, 1)), 0.5, 1.3, tr)
	k.crown(R.east, Vector2(1, 0), 172.0, "THE ORRERY", 6.0, Kit.WHITE, false)
	k.crown(R.west, Vector2(0, 1), 172.0, "THE ORRERY", 6.0, Kit.WHITE, false)
	k.outline_neon(R.east, 180.0, Kit.VIOLET, 0.3, 4.0)
	k.outline_neon(R.west, 180.0, Kit.VIOLET, 0.3, 4.0)
	# Screens along the pavement.
	k.mass("shop", Kit.pts([18, -26, 60, -26, 60, 86, 18, 86]), -1.5, 20.0)
	k.screen_path(Kit.pts([24, -26.4, 60.4, -26.4, 60.4, 86.4, 24, 86.4]), 6.0, 19.0, 3, 0.75, true)
	k.spill(Vector3(61, 13, 30), Vector3.RIGHT, 110, 13, Color(0.75, 0.75, 1.0), 6.0, 60.0)

static func glass_arcs(k: Kit, R: Dictionary) -> void:
	k.podium(R.podium, 20.0, Color(0.45, 0.45, 0.46), "slab", Kit.WHITE, "ripple")
	var tr := Color(0.62, 0.64, 0.66, 0.2)
	for q: Array in [["a", 183.0], ["d", 163.0], ["e", 100.0], ["b", 65.0], ["c", 65.0]]:
		var r: PackedVector2Array = R[q[0]]
		k.height = q[1]
		k.tower("arcglass", r, 0, q[1], tr, [], 4.0)
		if k.lod < 2:
			for i in k.pick(int(q[1] / 7.2), int(q[1] / 18.0), 0):
				k.band(r, 24.0 + i * k.pick(7, 18, 9) * 1.0, 0.35, 0.7, tr)
	k.ribbon(R.podium, Vector2(1, 0), 11.0, 17.0, 7)
	k.crown(R.a, Vector2(1, 0), 172.0, "MERIDIAN", 7.0, Kit.WHITE, false)
	k.crown(R.d, Vector2(1, 0.3), 152.0, "MERIDIAN", 7.0, Kit.WHITE, false)

static func leaning_pair(k: Kit, R: Dictionary) -> void:
	k.height = 132.0
	for q: Array in [[R.east, 1.0], [R.west, -1.0]]:
		var r: PackedVector2Array = q[0]
		var t := PackedVector2Array()
		for p in r:
			t.append(p + Vector2(0, 11.0 * q[1]))
		k.style = "yellowfrit"
		k.up_base = 0.0
		k.wall("wall", r, -1.5, t, 132.0)
		k.cap(t, 132.0)
		k.outline_neon(t, 132.2, Color(1.0, 0.86, 0.35), 0.28, 5.0)
		k.beacon(Kit._v(Kit.centre(t), 134.0))

static func shard_mall(k: Kit, R: Dictionary) -> void:
	k.height = 34.0
	k.slant("arcglass", R.base, -1.5, 13.0, Vector2(0.03, -0.02))
	k.slant("arcglass", R.s1, 8.0, 27.0, Vector2(0.32, 0.18))
	k.slant("arcglass", R.s2, 6.0, 25.0, Vector2(-0.24, 0.26))
	k.slant("arcglass", R.s3, 6.0, 26.0, Vector2(0.30, -0.22))
	# Folded crystal hall: tilted wedges crossing each other.
	for q: Array in [[24, -2, 26, 13, 0.4, 24, 0.42, -0.2], [54, 30, 24, 15, -0.5, 26, 0.5, 0.2], [60, -22, 22, 16, 0.2, 30, 0.45, 0.3], [6, 24, 26, 11, -0.2, 21, -0.4, 0.2], [58, 60, 18, 12, 0.7, 24, 0.5, -0.3]]:
		k.slant("arcglass", Kit.rect(q[2], q[3], Vector2(q[0], q[1]), q[4]), 0.0, q[5], Vector2(q[6], q[7]))
		k.outline_neon(Kit.rect(q[2], q[3], Vector2(q[0], q[1]), q[4]), 9.0, Kit.WHITE, 0.14, 4.0)
	k.letters("PRISM ARCADE", Vector3(84.5, 9.6, 26), Vector3.FORWARD, Vector3.RIGHT, 3.0, Kit.WHITE, "neon", 5.0)
	k.screen(Vector3(84.6, 17.5, 26), Vector3.FORWARD, Vector3.RIGHT, 24, 9, 1, 0.75)
	k.spill(Vector3(85, 12, 24), Vector3.RIGHT, 46, 14, Kit.WHITE, 5.0, 50.0)

static func slate_tower(k: Kit, R: Dictionary) -> void:
	k.tower("slate", R.tower, -1.5, 164, Color(0.42, 0.45, 0.48, 0.2), [24.0, 84.0], 9.0)
	k.outline_neon(R.tower, 155.5, Kit.WHITE, 0.25, 3.5)

static func triple_arc(k: Kit, R: Dictionary) -> void:
	for q: Array in [["a", 140.0], ["b", 174.0], ["c", 165.0]]:
		k.height = q[1]
		k.tower("slate", R[q[0]], -1.5, q[1], Color(0.5, 0.52, 0.54, 0.2), [], 4.0)
		k.outline_neon(R[q[0]], q[1] - 3.8, Kit.WHITE, 0.22, 3.0)
