extends RefCounted
## South end of the Strip. Every function builds one site around its anchor; rings are the real footprints (vg_sites.gd).
const Kit := preload("res://src/landmarks/vegas/vg_kit.gd")
const E3 := Vector3.RIGHT
const SAND := Color(0.80, 0.66, 0.44, 0.42)

static func black_pyramid(k: Kit, R: Dictionary) -> void:
	k.style = "blackglass"
	k.up_base = 0.0
	var b: PackedVector2Array = R.base
	var h := 107.0
	var top := Kit.scaled(b, 0.012, Vector2.ZERO)
	k.wall("wall", b, -1.5, top, h)
	# Steel edges and the lamps that run up them, one long wave every few seconds.
	for i in 4:
		var c0 := Kit._v(b[i], 0.0)
		var c1 := Vector3(0, h, 0)
		var out := Vector3(c0.x, 60, c0.z).normalized()
		k.bar(c0, c1, 1.1, Color(0.16, 0.15, 0.15, 0.0))
		for s: float in [-1.0, 1.0]:
			var n := out.rotated((c1 - c0).normalized(), s * 0.75)
			k.run(c0 + n * 0.8, c1 + n * 0.8, n, Kit.WARM, "wave", 1.6, 1, 7.5)
	# Lit tip and the beam.
	k.lathe(Kit.pts([1.6, h - 1.5, 0.1, h + 0.6]), 4, Vector2.ZERO, Color(1.0, 0.94, 0.76, 1.0))
	k.glow(Vector3(0, h, 0), 6.5, Color(1.0, 0.96, 0.88), 0.0, 1.0)
	k.beam(Vector3(0, h, 0), 5.2, 2600.0, Color(0.92, 0.95, 1.0), 2.2)
	# Link hall and twin stepped towers behind.
	k.mass("shop", R.link, -1.5, 11.0)
	for q: Array in [[R.tw, -1.0], [R.te, 1.0]]:
		var c := Kit.centre(q[0])
		k.mass("ziggurat", q[0], -1.5, 80.0, 0.0)
		k.outline(q[0], 80.0, Kit.GOLD, "wave", 0.9, 1, 5.0)
		k.beacon(Kit._v(c, 83.0))
		for i in 5:
			for s: float in [-1.0, 1.0]:
				k.mass("ziggurat", Kit.rect(4.6, 10.0, c + Vector2(s * (15.0 + i * 9.0), 0)), -1.5, 72.0 - i * 10.0, 0.0)
	# The guardian: a reclining lion with a pharaoh's striped cloth, 34 m tall, entrance between its paws.
	var gold := Color(0.93, 0.70, 0.26, 0.45)
	var blue := Color(0.10, 0.26, 0.55, 0.42)
	k.box(Vector3(132, 1.6, 0), Vector3(47, 3.1, 17), Color(0.66, 0.55, 0.40, 0.3))
	# Body lofted along its length: haunch, belly, rib cage, shoulders.
	var body := []
	for v: Array in [[84.0, 1.0, 1.0, 9.0], [86.0, 6.0, 5.5, 9.5], [92.0, 9.4, 8.0, 10.5], [100.0, 9.6, 8.2, 10.8], [110.0, 7.6, 7.2, 10.6], [122.0, 8.2, 8.4, 11.6], [131.0, 8.8, 10.2, 13.4], [137.0, 7.4, 10.4, 13.6], [141.0, 4.0, 7.0, 11.0], [142.0, 0.6, 1.0, 10.0]]:
		var row := PackedVector3Array()
		for i in k.pick(16, 10, 6):
			var a := TAU * i / k.pick(16, 10, 6)
			row.append(Vector3(v[0], maxf(v[3] + sin(a) * v[2], 3.0), cos(a) * v[1]))
		body.append(row)
	k.skin(body, SAND)
	for s: float in [-1.0, 1.0]:
		k.blob(Vector3(95, 9.5, s * 8.6), Basis.from_scale(Vector3(9.5, 8.6, 4.2)), SAND, 14)
		k.blob(Vector3(106, 4.6, s * 11.6), Basis.from_scale(Vector3(11, 2.2, 2.6)), SAND, 10)
		k.box(Vector3(154, 5.4, s * 9.0), Vector3(20, 2.6, 3.0), SAND)
		k.blob(Vector3(173.6, 5.4, s * 9.0), Basis.from_scale(Vector3(4.6, 3.1, 3.6)), SAND, 12)
		k.run(Vector3(136, 8.3, s * 12.1), Vector3(174, 8.3, s * 12.1), Vector3(0, 0, s), Kit.GOLD, "chase", 0.5, 1, 6.0)
	# Head: striped cloth in alternating bands, spreading to the shoulders; face in front.
	var hd := [[16.5, 5.6, 9.2, 134.0], [18.5, 5.4, 9.0, 134.2], [20.5, 5.0, 8.6, 134.6], [22.5, 4.8, 8.2, 135.0], [24.5, 4.7, 7.7, 135.4], [26.5, 4.7, 7.2, 135.7], [28.5, 4.7, 6.6, 135.9], [30.5, 4.6, 6.0, 136.0], [32.2, 3.9, 4.9, 136.0], [33.4, 2.6, 3.2, 135.8], [34.0, 0.3, 0.4, 135.6]]
	for j in hd.size() - 1:
		var pair := []
		for q in 2:
			var v: Array = hd[j + q]
			var row := PackedVector3Array()
			for p in Kit.ellipse(v[1], v[2], k.pick(18, 10, 6), Vector2(v[3], 0)):
				row.append(Vector3(p.x, v[0], p.y))
			pair.append(row)
		k.skin(pair, blue if j % 2 == 0 else gold)
	var face := Color(0.88, 0.68, 0.45, 0.5)
	k.blob(Vector3(139.2, 25.6, 0), Basis.from_scale(Vector3(3.7, 5.0, 4.0)), face, 16)
	k.blob(Vector3(137.8, 19.4, 0), Basis.from_scale(Vector3(2.4, 3.4, 2.6)), face, 10)
	k.lathe(Kit.pts([4.95, 29.6, 5.0, 30.8]), k.pick(18, 10, 6), Vector2(136.6, 0), gold)
	if k.lod == 0:
		k.blob(Vector3(142.8, 25.0, 0), Basis.from_scale(Vector3(0.75, 1.5, 0.6)), face, 8)
		k.blob(Vector3(142.0, 22.9, 0), Basis.from_scale(Vector3(0.7, 0.35, 1.2)), Color(0.55, 0.26, 0.2, 0.3), 8)
		for s: float in [-1.0, 1.0]:
			k.blob(Vector3(142.05, 26.4, s * 1.55), Basis.from_scale(Vector3(0.55, 0.42, 0.95)), Color(0.95, 0.93, 0.88, 0.5), 8)
			k.blob(Vector3(142.4, 26.4, s * 1.55), Basis.from_scale(Vector3(0.35, 0.36, 0.36)), Color(0.02, 0.02, 0.03, 0.0), 6)
			k.box(Vector3(142.0, 27.5, s * 1.6), Vector3(0.35, 0.18, 1.15), blue)
	for i in 5:
		k.arch(Vector3(179.2, 0, (i - 2) * 6.0), Vector3.FORWARD, E3, 4.2, 5.4, Kit.WARM, 2.0, 0.5, SAND)
	k.box(Vector3(177, 3, 0), Vector3(2.0, 3.6, 17), Color(0.66, 0.55, 0.40, 0.35))
	k.spill(Vector3(180, 8, 0), E3, 30, 14, Kit.GOLD, 5.0, 60.0)

static func obelisk(k: Kit, _R: Dictionary) -> void:
	var c := Color(0.74, 0.60, 0.42, 0.42)
	k.prism("solid", Kit.rect(5, 5), -1.5, 3.0, c, c)
	k.wall("solid", Kit.rect(3.1, 3.1), 3.0, Kit.rect(2.1, 2.1), 38.0, c)
	k.wall("solid", Kit.rect(2.1, 2.1), 38.0, Kit.rect(0.05, 0.05), 42.7, Color(1.0, 0.78, 0.3, 0.8))
	var i := 0
	for n: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var r := Vector3.UP.cross(n)
		for s: float in [-1.0, 1.0]:
			k.neon(n * 3.2 + r * s * 2.7 + Vector3.UP * 4, n * 2.25 + r * s * 1.7 + Vector3.UP * 37, n, Kit.GOLD, 0.12, 5.0)
		if k.lod == 0: # Invented marks, one above the other.
			for q in 9:
				var y := 6.5 + q * 3.3
				var o := n * (3.28 - q * 0.095) + Vector3.UP * y
				match (q + i) % 5:
					0: k.neon_path([o - r * 0.9, o + Vector3.UP * 1.6, o + r * 0.9, o - r * 0.9], n, Kit.CYAN, 0.07, 5.0)
					1: k.neon_path([o - r * 1.1 + Vector3.UP * 0.4, o - r * 0.4 + Vector3.UP, o + r * 0.3 + Vector3.UP * 0.4, o + r * 1.1 + Vector3.UP], n, Kit.CYAN, 0.07, 5.0)
					2: k.neon_path([o + Vector3.UP * 1.8, o, o + r * 0.8 + Vector3.UP * 0.9, o + Vector3.UP * 1.8], n, Kit.GOLD, 0.07, 5.0)
					3: k.neon_path([o - r, o + r, o + r + Vector3.UP * 1.3, o - r + Vector3.UP * 1.3, o - r], n, Kit.CYAN, 0.07, 5.0)
					4: k.neon_path([o - r + Vector3.UP * 1.5, o, o + r + Vector3.UP * 1.5], n, Kit.GOLD, 0.07, 5.0)
		i += 1

static func castle(k: Kit, R: Dictionary) -> void:
	var trim := Color(0.90, 0.87, 0.82, 0.35)
	for q: PackedVector2Array in [R.tw, R.te]:
		k.mass("castlewall", q, -1.5, 76.0, 0.0)
		k.band(q, 74.0, 2.5, 1.0, trim)
		k.outline(q, 76.8, Kit.WARM, "wave", 1.0, 1, 4.0)
		# Corner turrets with red cones on the hotel blocks.
		var b := Kit.centre(q)
		for i in q.size():
			var p := q[i]
			if (p - b).length() > 58.0 and (i == 0 or p.distance_to(q[i - 1]) > 14.0):
				turret(k, p, 86.0, 4.4, Color(0.72, 0.10, 0.09, 0.32), 14.0)
	# The keep: walls, gatehouse and a crowd of coloured spires.
	var wallc := Color(0.86, 0.83, 0.78, 0.40)
	k.mass("shop", Kit.pts([-88, -84, 74, -84, 74, 72, -74, 72, -88, 40]), -1.5, 12.0)
	k.mass("block", Kit.pts([-44, -58, 26, -72, 66, -34, 44, 30, -40, 44, -66, 0]), 0.0, 24.0, 0.0)
	k.mass("block", Kit.pts([-22, -44, 22, -54, 46, -22, 20, 20, -24, 22]), 24.0, 40.0, 24.0)
	if k.lod < 2:
		for w: Array in [[Kit.pts([-44, -58, 26, -72, 66, -34, 44, 30, -40, 44, -66, 0]), 24.0], [Kit.pts([-22, -44, 22, -54, 46, -22, 20, 20, -24, 22]), 40.0]]:
			for f: Array in Kit.along(w[0], k.pick(4, 8, 0)):
				var n: Vector2 = f[1]
				k.box(Kit._v(f[0], w[1] + 1.0), Vector3(1.0, 1.1, 0.6), wallc, Basis(Vector3.UP, atan2(n.x, n.y)))
	var cols := [Color(0.80, 0.10, 0.10, 0.42), Color(0.08, 0.24, 0.68, 0.45), Color(0.92, 0.62, 0.10, 0.42), Color(0.10, 0.48, 0.56, 0.42)]
	var t := [[15, -63, 56, 5.0], [-6, -56, 44, 3.6], [50, -83, 40, 4.0], [60, -47, 62, 5.6], [75, -47, 48, 4.4], [30, -34, 74, 6.4], [55, -33, 52, 4.0], [65, -14, 44, 4.4], [-65, 14, 48, 4.6], [-53, 35, 60, 5.2],
		[-13, 37, 50, 4.6], [-15, 64, 42, 3.8], [-35, 51, 36, 3.6], [-67, 46, 34, 3.8], [0, -6, 82, 6.8], [-20, 4, 66, 4.6], [20, 6, 58, 4.4], [87, -110, 36, 4.0], [112, -86, 32, 4.0]]
	for i in t.size():
		if k.lod == 2 and i % 2 == 1:
			continue
		turret(k, Vector2(t[i][0], t[i][1]), t[i][2], t[i][3], cols[i % 4], t[i][3] * 2.9)
	# Gate towards the crossing in the north-east, moat bridge and banner sign.
	var n := Vector3(0.76, 0, -0.65)
	var r := Vector3.UP.cross(n)
	var g := Vector3(100, 0, -98)
	k.xf = Transform3D(Basis(r, Vector3.UP, n), g)
	k.box(Vector3(0, 9, 0), Vector3(9, 10.5, 4), wallc)
	k.arch(Vector3(0, 0, 4.0), Vector3.RIGHT, Vector3.BACK, 9, 11, Kit.WARM, 3.2, 1.2)
	k.letters("CASTLE ROSE", Vector3(0, 13.6, 4.4), Vector3.RIGHT, Vector3.BACK, 2.0, Kit.GOLD, "bulb", 7.0, "steady")
	k.frame(Vector3(0, 14.6, 4.35), Vector3.RIGHT, Vector3.BACK, 17, 4.4, Kit.RED, "chase", 0.35, 1, 6.0)
	k.box(Vector3(0, 0.2, 18), Vector3(6, 0.5, 14), Color(0.42, 0.30, 0.20, 0.2))
	k.spill(Vector3(0, 10, 4), Vector3.BACK, 18, 14, Kit.GOLD, 5.0, 45.0)
	k.xf = Transform3D.IDENTITY

static func turret(k: Kit, c: Vector2, h: float, r: float, roof: Color, cone: float) -> void:
	var w := Color(0.90, 0.87, 0.82, 0.42)
	var n := k.pick(12, 6, 4)
	k.lathe(Kit.pts([r, 0, r, h - r * 1.6, r * 1.28, h - r * 1.1, r * 1.28, h]) if k.lod < 2 else Kit.pts([r, 0, r * 1.2, h]), n, c, w)
	k.lathe(Kit.pts([r * 1.42, h, r * 0.1, h + cone]), n, c, roof)
	k.lathe(Kit.pts([r * 1.33, h - 0.35, r * 1.33, h]), n, c, Color(1.0, 0.8, 0.5, 0.8))
	k.glow(Kit._v(c, h + cone + 0.4), 0.5, Kit.WARM, 0.0, 0.7)
	if k.lod == 0:
		for i in 3:
			var a := TAU * i / 3.0 + r
			var d := Vector3(cos(a), 0, sin(a))
			k.arch(Kit._v(c, h - r * 3.2) + d * (r + 0.02), Vector3.UP.cross(d), d, 1.2, 2.6, Kit.WARM, 2.6)

static func skyline(k: Kit, R: Dictionary) -> void:
	k.podium(R.podium, 13.0, Color(0.58, 0.46, 0.38), "brick", Kit.WARM, "wave")
	var stone := Color(0.80, 0.76, 0.68, 0.4)
	k.ribbon(R.podium, Vector2(1, 0.35).normalized(), 8.4, 12.0, 4)
	k.canopy(Vector3(148, 0, -8), Vector3.RIGHT, 26, 10, 5.6, Color(0.14, 0.13, 0.15, 0.1), Kit.WARM, "EMPIRE ROW", Kit.WHITE)
	# Low blocks of a street scene in front.
	if k.lod < 2:
		var fr := [[118, -92, 10, 20, "brick"], [132, -70, 11, 26, "setback"], [138, -46, 10, 18, "brick"], [140, -22, 11, 24, "greystrip"], [138, 4, 12, 20, "brick"], [120, 30, 13, 28, "setback"], [92, 52, 12, 22, "brick"], [60, 40, 12, 26, "setback"]]
		for f: Array in fr:
			var q := Kit.rect(f[2], f[2] * 0.9, Vector2(f[0], f[1]))
			k.mass(f[4], q, 13.0, f[3] + 6.0, 13.0)
			k.band(q, f[3] + 4.6, 1.4, 0.8, stone)
	k.tower("greystrip", R.p28, 0, 96, stone, [20.0], 6.0)
	k.tower("brick", R.p35a, 0, 118, stone, [22.0, 100.0], 5.0)
	k.tower("darkgrid", R.p40a, 0, 136, stone, [], 5.0)
	k.tower("setback", R.p35b, 0, 118, stone, [18.0, 96.0], 6.0)
	k.tower("greystrip", R.p23, 0, 78, stone, [], 3.0)
	k.tower("darkgrid", R.p35c, 0, 120, stone, [], 3.0)
	k.tower("greystrip", R.p40b, 0, 135, stone, [14.0], 3.0)
	k.tower("brick", R.p32, 0, 108, stone, [20.0, 92.0], 6.0)
	k.tower("setback", R.p28b, 0, 95, stone, [16.0, 80.0], 5.0)
	# Stepped limestone giant with a mast: 161 m.
	var c := Kit.centre(R.empire)
	var e: PackedVector2Array = R.empire
	k.mass("setback", e, 0.0, 30.0)
	for q: Array in [[0.84, 30.0, 104.0], [0.70, 104.0, 118.0], [0.56, 118.0, 127.0]]:
		k.mass("setback", Kit.scaled(e, q[0], c), q[1], q[2], q[1])
		k.band(Kit.scaled(e, q[0], c), q[2] - 1.2, 1.4, 0.5, stone)
	k.mass("setback", Kit.scaled(e, 0.30, c), 127.0, 134.0, 118.0)
	k.lathe(Kit.pts([4.6, 134, 4.4, 143, 3.2, 146, 2.0, 148.5, 0.7, 149, 0.35, 161]), k.pick(12, 6, 4), c, Color(0.92, 0.94, 1.0, 0.72))
	k.beacon(Kit._v(c, 161.0))
	k.outline_neon(Kit.scaled(e, 0.56, c), 127.2, Kit.WHITE, 0.22, 4.0)
	# Chrome-crowned neighbour: stacked sunburst arches to 147 m.
	var p38: PackedVector2Array = R.p38
	var cc := Kit.centre(R.chry)
	k.mass("greystrip", p38, 0.0, 74.0)
	k.mass("greystrip", Kit.scaled(p38, 0.72, cc), 74.0, 106.0, 74.0)
	k.rough = 0.25
	k.metal = 0.85
	var chrome := Color(0.80, 0.82, 0.86, 0.22)
	for i in 5:
		var w := 6.6 - i * 1.15
		var y := 106.0 + i * 4.0
		k.wall("solid", Kit.ellipse(w * 1.3, w * 1.3, 4, cc, PI / 4), y, Kit.ellipse(w * 1.12, w * 1.12, 4, cc, PI / 4), y + 4.4, chrome)
		if k.lod < 2:
			for n: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
				var o := Kit._v(cc, y + 0.4) + n * (w * 0.90)
				var r := Vector3.UP.cross(n)
				for j in 3:
					var x := (j - 1) * w * 0.42
					k.neon_path([o + r * (x - w * 0.16), o + r * x + Vector3.UP * (3.4 - absf(j - 1) * 0.9), o + r * (x + w * 0.16)], n, Kit.WHITE, 0.14, 4.0)
	k.lathe(Kit.pts([2.2, 125.5, 0.9, 131, 0.15, 147]), k.pick(8, 5, 3), cc, Color(0.8, 0.82, 0.86, 0.3))
	k.rough = 0.75
	k.metal = 0.0
	k.beacon(Kit._v(cc, 147.0))
	statue(k, Vector2(134, 74))
	bridge(k)
	coaster(k)
	k.crown(R.p40a, Vector2(1, 0), 126.0, "EMPIRE ROW", 5.0, Kit.WHITE, false)

## Torch bearer on a star fort, 46 m, of our own drawing.
static func statue(k: Kit, c: Vector2) -> void:
	var g := Color(0.42, 0.66, 0.56, 0.48)
	var st := Color(0.74, 0.68, 0.58, 0.4)
	k.prism("solid", Kit.ellipse(13, 13, 8, c), -1.5, 4.0, st, st)
	k.wall("solid", Kit.rect(6, 6, c), 4.0, Kit.rect(4.2, 4.2, c), 20.0, st)
	k.cap(Kit.rect(4.2, 4.2, c), 20.0, st)
	var o := Kit._v(c, 20.0)
	var robe := []
	var m := k.pick(30, 10, 6)
	for v: Array in [[3.5, 20.0], [3.1, 23.0], [2.7, 26.5], [2.35, 29.5], [1.9, 32.0], [2.25, 34.6], [1.9, 36.4], [0.75, 37.3]]:
		var row := PackedVector3Array()
		for i in m:
			var a := TAU * i / m
			var fold := 1.0 + (0.10 * sin(a * 7.0 + v[1] * 0.32) + 0.05 * sin(a * 11.0 - v[1] * 0.2)) * clampf((36.0 - v[1]) / 10.0, 0.0, 1.0)
			row.append(Vector3(c.x + cos(a) * v[0] * fold, v[1], c.y + sin(a) * v[0] * fold))
		robe.append(row)
	k.skin(robe, g)
	k.band(Kit.rect(5.4, 5.4, c), 8.6, 0.8, 0.5, st)
	k.band(Kit.rect(4.3, 4.3, c), 18.8, 1.3, 0.9, st)
	for n: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		for s: float in [-1.3, 1.3]:
			k.arch(Kit._v(c, 10.6) + n * 5.35 + Vector3.UP.cross(n) * s, Vector3.UP.cross(n), n, 1.5, 4.6, Kit.WARM, 0.9, 0.4, st)
	k.blob(o + Vector3(0.2, 18.6, 0), Basis.from_scale(Vector3(1.05, 1.35, 1.0)), g, 10)
	if k.lod < 2:
		for i in 7:
			var a := PI * (i / 6.0 - 0.5) * 1.1
			k.bar(o + Vector3(0.3, 19.3, 0), o + Vector3(1.0, 19.6 + cos(a) * 2.2, sin(a) * 2.4), 0.16, g)
		k.box(o + Vector3(1.2, 12.0, 1.8), Vector3(0.35, 1.7, 1.0), g, Basis(Vector3.RIGHT, 0.3))
	k.tube(o + Vector3(0, 15.4, -1.8), o + Vector3(0.6, 22.0, -3.2), 0.65, 0.4, k.pick(8, 5, 4), g)
	k.lathe(Kit.pts([0.3, 41.6, 0.9, 43.0, 0.2, 46.0]), 6, c + Vector2(0.6, -3.2), Color(1.0, 0.72, 0.25, 1.0))
	k.glow(o + Vector3(0.6, 24.4, -3.2), 1.4, Kit.GOLD, 0.0, 0.9)

## One-fifth suspension bridge along the pavement, 91 m.
static func bridge(k: Kit) -> void:
	var x := 158.0
	var st := Color(0.62, 0.50, 0.38, 0.42)
	k.box(Vector3(x, 4.2, -62), Vector3(3.4, 0.35, 46), Color(0.42, 0.40, 0.38, 0.1))
	for z: float in [-86.0, -38.0]:
		for s: float in [-1.0, 0.0, 1.0]:
			k.box(Vector3(x + s * 3.4, 8.0, z), Vector3(0.7, 9.5, 1.5), st)
		k.box(Vector3(x, 16.4, z), Vector3(4.6, 1.6, 1.7), st)
		k.box(Vector3(x, 18.4, z), Vector3(5.0, 0.4, 2.0), st)
	if k.lod == 2:
		return
	for s: float in [-3.3, 3.3]:
		var last := Vector3.ZERO
		for i in 25:
			var z := -108.0 + i * 92.0 / 24.0
			var y: float
			if z < -86.0: y = lerpf(5.0, 17.6, (z + 108.0) / 22.0)
			elif z > -38.0: y = lerpf(17.6, 5.0, (z + 38.0) / 22.0)
			else: y = 6.6 + 11.0 * pow((z + 62.0) / 24.0, 2.0)
			var p := Vector3(x + s, y, z)
			if i > 0:
				k.bar(last, p, 0.22, Color(0.5, 0.48, 0.45, 0.2))
			if k.lod == 0:
				k.bar(p, Vector3(p.x, 4.5, p.z), 0.07, Color(0.5, 0.48, 0.45, 0.1))
			k.glow(p + Vector3.UP * 0.3, 0.22, Kit.WARM, 0.0, 0.8)
			last = p

## Steel coaster threading the towers, top 62 m.
static func coaster(k: Kit) -> void:
	var ctrl := [[-30, 22, 40], [10, 24, 66], [70, 34, 66], [116, 61, 44], [128, 62, 20], [130, 26, -14], [128, 17, -40], [118, 44, -78], [100, 40, -112], [76, 26, -118], [70, 34, -92], [92, 48, -70], [108, 30, -44], [96, 20, -14], [70, 38, 4], [44, 44, 26], [30, 30, 48], [-4, 20, 58], [-36, 18, 60], [-44, 20, 48]]
	var red := Color(0.80, 0.08, 0.06, 0.36)
	var pts := PackedVector3Array()
	var n := ctrl.size()
	var sub := k.pick(7, 3, 1)
	for i in n:
		var p: Array = []
		for j in 4:
			var q: Array = ctrl[(i + j + n - 1) % n]
			p.append(Vector3(q[0], q[1], q[2]))
		for s in sub:
			pts.append((p[1] as Vector3).cubic_interpolate(p[2], p[0], p[3], float(s) / sub))
	var m := pts.size()
	for i in m:
		var a := pts[i]
		var b := pts[(i + 1) % m]
		var side := (b - a).cross(Vector3.UP).normalized() * 0.75
		if k.lod == 0:
			k.bar(a + side, b + side, 0.28, red)
			k.bar(a - side, b - side, 0.28, red)
			k.bar(a - Vector3.UP * 0.9, b - Vector3.UP * 0.9, 0.5, red)
			k.bar(a + side, a - Vector3.UP * 0.9, 0.16, red)
			k.bar(a - side, a - Vector3.UP * 0.9, 0.16, red)
		else:
			k.bar(a, b, 1.2, red)
		k.run(a + side * 1.5 - Vector3.UP * 0.2, b + side * 1.5 - Vector3.UP * 0.2, side.normalized(), Kit.RED, "wave", 0.7, 1, 5.0, i * 7.0)
		if i % k.pick(6, 6, 99) == 0:
			k.bar(a - Vector3.UP, Vector3(a.x, 12.0, a.z), 0.6, red)

static func green_cross(k: Kit, R: Dictionary) -> void:
	k.podium(R.podium, 14.0, Color(0.36, 0.48, 0.42), "shop", Kit.GREEN, "ripple")
	var trim := Color(0.10, 0.62, 0.46, 0.42)
	k.ribbon(R.podium, Vector2(-0.7, 0.7), 8.0, 13.0, 5)
	k.ribbon(R.podium, Vector2(-0.8, -0.5).normalized(), 8.0, 13.0, 0)
	k.height = 89.0
	k.tower("emerald", R.cross, 0, 89, trim, [16.0], 5.0)
	k.mass("emerald", R.wing, 0, 54, 0)
	for q: Array in [["s18", 56], ["s20", 60], ["s22", 66], ["s24", 71], ["s26", 76], ["s28", 81], ["s30", 86]]:
		k.mass("emerald", R[q[0]], 0, q[1], 0)
	k.outline_neon(R.cross, 89.3, Kit.GREEN, 0.40, 6.0)
	k.outline_neon(R.wing, 54.3, Kit.GREEN, 0.35, 5.0)
	k.crown(R.cross, Vector2(0, 1), 78.0, "THE VERDANT", 7.0, Kit.GREEN, false)
	for d: Vector2 in [Vector2(-1, 0), Vector2(0, -1), Vector2(1, 0)]:
		k.crown(R.cross, d, 78.0, "V", 6.0, Kit.GREEN, false)
	# Corner hall: LED drum with a crown of golden rays.
	var c := Vector2(-257, 83)
	k.podium(R.corner, 16.0, Color(0.34, 0.44, 0.40), "shop", Kit.GOLD, "chase")
	k.lathe(Kit.pts([34, 16, 34, 19, 27, 24, 27, 33, 20, 38, 19, 40]), k.pick(32, 16, 8), c, Color(0.12, 0.40, 0.32, 0.4))
	var arc := PackedVector2Array()
	for i in k.pick(29, 15, 8):
		var a := PI * (0.35 + 1.25 * i / float(k.pick(28, 14, 7)))
		arc.append(c + Vector2(cos(a), sin(a)) * 27.4)
	k.screen_path(arc, 24.5, 33.0, 2, 0.8, true)
	k.lathe(Kit.pts([34.4, 18, 34.4, 18.8]), k.pick(32, 16, 8), c, Color(1.0, 0.8, 0.4, 0.85))
	var gold := Color(1.0, 0.72, 0.22, 0.48)
	k.rough = 0.3
	k.metal = 0.6
	k.lathe(Kit.pts([5, 40, 6.5, 44, 4, 49, 0.3, 51]), k.pick(14, 8, 5), c, gold)
	for i in k.pick(18, 12, 8):
		var a := TAU * i / k.pick(18, 12, 8)
		var d := Vector3(cos(a), 0, sin(a))
		var o := Kit._v(c, 42.0)
		k.bar(o + d * 4, o + d * (13.0 if i % 2 == 0 else 9.0) + Vector3.UP * (9.0 if i % 2 == 0 else 5.0), 0.9, gold)
		k.glow(o + d * (13.0 if i % 2 == 0 else 9.0) + Vector3.UP * (9.0 if i % 2 == 0 else 5.0), 0.5, Kit.GOLD)
	k.rough = 0.75
	k.metal = 0.0
	var n := Vector3(-0.7, 0, 0.72).normalized()
	k.spill(Kit._v(c, 26) + n * 30, n, 40, 12, Kit.GREEN, 6.0, 75.0)

static func gold_y(k: Kit, R: Dictionary) -> void:
	k.podium(R.podium, 14.0, Color(0.72, 0.64, 0.50), "shop", Kit.GOLD, "wave")
	k.mass("goldy", R.tower, 0, 134, 14)
	k.ribbon(R.podium, Vector2(1, 0), 8.5, 12.5, 1)
	var trim := Color(0.94, 0.88, 0.76, 0.42)
	k.band(R.tower, 40, 2.4, 0.8, trim)
	k.band(R.tower, 126, 2.0, 1.2, trim)
	k.mass("goldy", Kit.grow(R.tower, -2.2), 134, 141, 130)
	k.band(R.tower, 133.4, 1.4, 1.5, trim)
	k.prism("solid", Kit.ellipse(10, 10, k.pick(18, 10, 6)), 141, 146, trim, trim)
	k.outline_neon(R.tower, 134.6, Kit.GOLD, 0.35, 5.0)
	k.beacon(Vector3(0, 147, 0))
	for d: Vector2 in [Vector2(0.9, -0.5), Vector2(-0.9, -0.4), Vector2(0, 1)]:
		k.crown(R.tower, d, 113.0, "Mirador", 24.0, Kit.GOLD)
	# Lagoon gate: palms are left to the world; a lamp-lit arch and a slender pylon mark the drive.
	k.xf = Transform3D(Basis.IDENTITY, Vector3(150, 0, -70))
	pylon_blade(k, "MIRADOR", "GARDEN BY THE SEA", Kit.GOLD, 34.0, 5)
	k.xf = Transform3D.IDENTITY

static func gold_annex(k: Kit, R: Dictionary) -> void:
	k.tower("goldy", R.tower, -1.5, 148, Color(0.94, 0.88, 0.76, 0.4), [22.0, 128.0], 7.0)
	k.outline_neon(R.tower, 141.5, Kit.GOLD, 0.35, 5.0)
	k.crown(R.tower, Vector2(0, 1), 126, "Hotel Alba", 16.0, Kit.WHITE)
	k.crown(R.tower, Vector2(0, -1), 126, "Hotel Alba", 16.0, Kit.WHITE)

## Modern two-sided sign blade: name on top, tall LED screen below, lamps round the frame. Faces north and south.
static func pylon_blade(k: Kit, name: String, line: String, col: Color, h: float, channel: int) -> void:
	var w := h * 0.30
	k.legs(-w * 0.32, 0, h * 0.2, 1.3, Color(0.3, 0.28, 0.27, 0.2))
	k.legs(w * 0.32, 0, h * 0.2, 1.3, Color(0.3, 0.28, 0.27, 0.2))
	k.box(Vector3(0, h * 0.58, 0), Vector3(w * 0.5, h * 0.42, 0.9), Color(0.09, 0.085, 0.10, 0.0))
	k.both(func(r: Vector3, n: Vector3) -> void:
		var o := n * 1.25
		k.screen(o + Vector3.UP * h * 0.50, r, n, w * 0.90, h * 0.48, channel, 0.8, 0.0)
		k.letters(name, o + Vector3.UP * h * 0.86, r, n, minf(h * 0.085, w * 0.88 / Kit.text_width(name, 1.0)), col, "bulb", 8.0)
		k.letters(line, o + Vector3.UP * h * 0.79, r, n, minf(h * 0.03, w * 0.85 / Kit.text_width(line, 1.0)), Kit.WHITE, "neon", 5.0)
		k.frame(o + Vector3.UP * h * 0.58, r, n, w * 0.98, h * 0.83, col, "chase", 0.5, 1, 7.0)
		k.spill(o + Vector3.UP * h * 0.55, n, w, h * 0.8, col.lerp(Kit.WHITE, 0.3), 6.0, h * 1.6))
