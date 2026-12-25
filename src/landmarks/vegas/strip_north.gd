extends RefCounted
## From the Roman palace to the needle at the north end.
const Kit := preload("res://src/landmarks/vegas/vg_kit.gd")
const South := preload("res://src/landmarks/vegas/strip_south.gd")
const MARBLE := Color(0.92, 0.90, 0.86, 0.46)

## Temple front: steps, giant columns, pediment. o = middle of the front at street level, n = facing.
static func temple(k: Kit, o: Vector3, n: Vector3, w: float, h: float, cols: int, base := 0.0) -> void:
	var keep := k.xf
	k.xf = keep * Transform3D(Basis(Vector3.UP.cross(n), Vector3.UP, n), o)
	k.box(Vector3(0, base + 0.5, -3), Vector3(w * 0.5 + 1.4, 0.7, 5.0), MARBLE)
	for i in cols:
		k.column(Vector2(lerpf(-w * 0.5 + 1.0, w * 0.5 - 1.0, float(i) / (cols - 1)), 0), base + 1.0, base + h * 0.72, w / cols * 0.20 + 0.25, MARBLE)
	k.box(Vector3(0, base + h * 0.76, -3), Vector3(w * 0.5 + 0.6, h * 0.045, 4.4), MARBLE)
	k.pediment(Vector2(-w * 0.5 - 1.0, -7.0), Vector2(w * 0.5 + 1.0, -7.0), base + h * 0.80, h * 0.20, 8.4, Vector2(0, 1), MARBLE)
	k.light_quad(Vector3(-w * 0.5, base + 1.2, -6.4), Vector3(w * 0.5, base + 1.2, -6.4), Vector3(w * 0.5, base + h * 0.70, -6.4), Vector3(-w * 0.5, base + h * 0.70, -6.4), Vector3.BACK, Kit.WARM, 0.8)
	k.xf = keep

static func roman_palace(k: Kit, R: Dictionary) -> void:
	k.podium(R.podium, 15.0, Color(0.78, 0.75, 0.70), "roman", Kit.WHITE, "ripple")
	for q: Array in [["palace", 120.0], ["aug", 111.0], ["oct", 107.0], ["forum", 71.0], ["c1", 62.0], ["c2", 58.0]]:
		var r: PackedVector2Array = R[q[0]]
		var h: float = q[1]
		k.height = h
		k.mass("roman", r, -1.5, h - 14.0, 0)
		k.band(r, 18.0, 2.0, 0.9, MARBLE)
		k.band(r, h - 28.0, 1.6, 0.8, MARBLE)
		k.band(r, h - 14.6, 2.0, 1.6, MARBLE)
		# Colonnaded top storeys under a flat cornice.
		k.style = "roman"
		k.up_base = h - 16.0
		var g := Kit.grow(r, -2.0)
		k.prism("wall", g, h - 13.0, h - 3.0)
		if k.lod == 0:
			for f: Array in Kit.along(r, 7.5):
				k.lathe(Kit.pts([0.75, h - 12.6, 0.62, h - 3.4]), 7, f[0] - f[1] * 0.6, MARBLE)
		k.band(r, h - 3.4, 2.4, 1.3, MARBLE)
		k.cap(r, h - 1.0, Color(0.6, 0.6, 0.6, 0.0))
		k.outline_neon(r, h - 0.6, Color(0.70, 0.88, 1.0), 0.26, 3.5, "steady", 1.4)
		for d: Vector2 in [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1)]:
			var f := Kit.front(r, d)
			if not f.is_empty() and f.w > 14.0 and k.lod < 2:
				var c: Vector2 = f.c
				var n2 := Vector2(f.n.x, f.n.z)
				var hw: float = minf(f.w * 0.5, 15.0)
				var rr := Vector2(f.r.x, f.r.z)
				k.pediment(c - rr * hw - n2 * 2.0, c + rr * hw - n2 * 2.0, h - 1.0, 7.0, 3.6, n2, MARBLE)
		k.beacon(Kit._v(Kit.centre(r), h + 7.0))
	k.crown(R.aug, Vector2(0, 1), 90.0, "VIA AUREA", 6.5, Kit.GOLD, false)
	k.crown(R.palace, Vector2(0, -1), 99.0, "VIA AUREA", 6.5, Kit.GOLD, false)
	k.crown(R.aug, Vector2(1, 0), 90.0, "VIA AUREA", 5.0, Kit.GOLD, false)
	# Drum theatre: two tiers of lit arches and an attic.
	var c := Vector2(182, -127)
	var n := k.pick(40, 20, 10)
	var wallc := Color(0.86, 0.80, 0.70, 0.46)
	k.lathe(Kit.pts([37, -1.5, 37, 12.6, 38, 12.8, 38, 13.8, 36, 14.0, 36, 25.6, 37, 25.8, 37, 26.8, 35, 27, 35, 36]), n, c, wallc)
	k.cap(Kit.ellipse(35, 35, n, c), 35.0)
	if k.lod < 2:
		var m := k.pick(34, 17, 0)
		for i in m:
			var a := TAU * i / m
			var d := Vector3(cos(a), 0, sin(a))
			for t: Array in [[37.0, 0.6, 10.4], [36.0, 14.4, 9.8]]:
				k.arch(Kit._v(c, t[1]) + d * (t[0] + 0.1), Vector3.UP.cross(d), d, 4.2, t[2], Kit.WARM, 2.4, 0.5, MARBLE)
	k.ribbon(R.podium, Vector2(1, 0), 9.0, 13.0, 6)
	# Forecourt on the Strip axis: long basin, jets, cypress-straight colonnades, temple gate, bowed arcade.
	k.water(Kit.pts([275, 59, 337, 59, 337, 81, 275, 81]), 0.5)
	k.wall("solid", Kit.pts([274, 58, 338, 58, 338, 82, 274, 82]), -1.5, Kit.pts([274, 58, 338, 58, 338, 82, 274, 82]), 0.9, MARBLE)
	k.wall("solid", Kit.pts([275, 59, 337, 59, 337, 81, 275, 81]), 0.0, Kit.pts([275, 59, 337, 59, 337, 81, 275, 81]), 0.9, MARBLE)
	for i in k.pick(18, 9, 4):
		var x := lerpf(279.0, 333.0, i / float(k.pick(17, 8, 3)))
		k.jet(Vector3(x, 0.5, 64), Vector3(0, 0, -1), i / 18.0, 1)
		k.jet(Vector3(x, 0.5, 76), Vector3(0, 0, 1), i / 18.0, 1)
	for z: float in [48.0, 92.0]:
		for i in k.pick(13, 13, 5):
			var x := lerpf(262.0, 338.0, i / float(k.pick(12, 12, 4)))
			k.column(Vector2(x, z), -0.5, 8.4, 0.62, MARBLE)
			if k.lod == 0:
				k.glow(Vector3(x, 0.8, z + (1.4 if z < 70 else -1.4)), 0.35, Kit.WARM, 0.0, 0.5)
		k.box(Vector3(300, 9.0, z), Vector3(39.4, 0.7, 1.2), MARBLE)
		k.outline(Kit.rect(39.4, 1.2, Vector2(300, z)), 9.0, Kit.WARM, "wave", 0.5, 1, 5.0)
	temple(k, Vector3(250, 0, 70), Vector3.RIGHT, 40, 21, 8)
	k.letters("VIA AUREA", Vector3(252.4, 15.3, 70), Vector3.FORWARD, Vector3.RIGHT, 1.7, Kit.GOLD, "bulb", 7.0)
	# Bronze charioteer's wheel on a column at the kerb, our own emblem.
	k.column(Vector2(343, 30), -1.5, 24.0, 1.5, MARBLE)
	for r: float in [4.2, 3.4]:
		var ring := PackedVector3Array()
		for i in 25:
			ring.append(Vector3(343, 29.4 + sin(TAU * i / 24.0) * r, 30 + cos(TAU * i / 24.0) * r))
		for sx: float in [-0.35, 0.35]:
			var q := PackedVector3Array()
			for p in ring:
				q.append(p + Vector3(sx, 0, 0))
			k.neon_path(q, Vector3(signf(sx), 0, 0), Kit.GOLD, 0.16, 7.0, "burst")
	k.burst(Vector3(343.5, 29.4, 30), Vector3.FORWARD, Vector3.RIGHT, 0.8, 3.2, 12, Kit.GOLD, Kit.WHITE, 0.28, 7.0)
	k.burst(Vector3(342.5, 29.4, 30), Vector3.BACK, Vector3.LEFT, 0.8, 3.2, 12, Kit.GOLD, Kit.WHITE, 0.28, 7.0)
	k.spill(Vector3(300, 9, 70), Vector3.RIGHT, 40, 14, Kit.WARM, 5.0, 60.0)
	k.xf = Transform3D(Basis.IDENTITY, Vector3(338, 0, -86))
	South.pylon_blade(k, "VIA AUREA", "THE GOLDEN ROAD", Kit.GOLD, 36.0, 1)
	k.xf = Transform3D.IDENTITY

static func y_tower(k: Kit, r: PackedVector2Array, st: String, h: float, trim: Color, lamp: Color, name: String, size: float, dirs: Array) -> void:
	k.height = h
	k.mass(st, r, -1.5, h - 7.0, 0.0)
	k.band(r, 17.0, 2.0, 0.8, trim)
	k.band(r, h - 20.0, 1.8, 0.8, trim)
	k.band(r, h - 7.8, 2.0, 1.4, trim)
	k.prism("solid", Kit.grow(r, -1.6), h - 7.0, h, Color(trim.r, trim.g, trim.b, 0.3))
	k.outline_neon(r, h - 5.6, lamp, 0.32, 5.0)
	k.beacon(Kit._v(Kit.centre(r), h + 1.0))
	for d: Vector2 in dirs:
		k.crown(r, d, h - 17.5, name, size, lamp)

static func gold_white_y(k: Kit, R: Dictionary) -> void:
	k.podium(R.podium, 13.0, Color(0.76, 0.72, 0.64), "shop", Kit.GOLD, "wave")
	y_tower(k, R.tower, "goldwhite", 102.0, Color(0.96, 0.94, 0.88, 0.42), Kit.GOLD, "Halcyon", 15.0, [Vector2(1, 0), Vector2(0.7, 0.7), Vector2(0.7, -0.7), Vector2(0, -1)])
	k.ribbon(R.podium, Vector2(1, 0), 8.0, 12.0, 0)
	k.canopy(Vector3(172, 0, -12), Vector3.RIGHT, 34, 14, 6.0, Color(0.5, 0.42, 0.26, 0.2), Kit.GOLD, "HALCYON", Kit.CYAN)
	# Glass garden dome.
	var c := Kit.centre(R.dome)
	k.style = "bluearc"
	k.lathe(Kit.pts([24, 11, 22.6, 18, 18.5, 24, 11, 28.5, 0.3, 30.5]), k.pick(24, 12, 6), c, Color.WHITE, "wall")
	for i in k.pick(12, 6, 0):
		var a := TAU * i / 12.0
		var d := Vector3(cos(a), 0, sin(a))
		k.run(Kit._v(c, 11.5) + d * 24.3, Kit._v(c, 24.4) + d * 18.9, (d + Vector3.UP * 0.4).normalized(), Kit.CYAN, "wave", 0.7, 1, 5.0)
	k.xf = Transform3D(Basis.IDENTITY, Vector3(206, 0, 44))
	South.pylon_blade(k, "HALCYON", "TROPIC NIGHTS", Kit.CYAN, 32.0, 0)
	k.xf = Transform3D.IDENTITY

static func coral_y(k: Kit, R: Dictionary) -> void:
	k.podium(R.podium, 13.0, Color(0.70, 0.52, 0.42), "shop", Color(1.0, 0.55, 0.3), "wave")
	y_tower(k, R.tower, "coral", 112.0, Color(0.94, 0.76, 0.62, 0.42), Color(1.0, 0.46, 0.25), "Coralline", 14.0, [Vector2(1, 0), Vector2(0.7, 0.7), Vector2(0.7, -0.7), Vector2(0, 1)])
	k.ribbon(R.podium, Vector2(0.8, 0.6), 7.0, 12.0, 3, 0.8)
	k.xf = Transform3D(Basis(Vector3.UP, -0.45), Vector3(140, 0, 52))
	South.pylon_blade(k, "CORALLINE", "ON THE LAGOON", Color(1.0, 0.45, 0.25), 32.0, 7)
	k.xf = Transform3D.IDENTITY

static func campanile(k: Kit, R: Dictionary) -> void:
	# Brick bell tower, 96 m, belfry, pyramid roof.
	var b := Color(0.70, 0.36, 0.24, 0.46)
	var st := Color(0.92, 0.87, 0.78, 0.46)
	var r: PackedVector2Array = R.tower
	k.prism("solid", Kit.grow(r, 1.0), -1.5, 6.0, st, st)
	k.wall("solid", r, 6.0, r, 62.0, b)
	if k.lod < 2:
		for f: Array in Kit.along(r, 4.2): # Flat pilasters.
			var n := Vector3(f[1].x, 0, f[1].y)
			k.box(Kit._v(f[0], 34.0), Vector3(0.7, 27.0, 0.35), Color(b.r * 1.08, b.g * 1.1, b.b * 1.1, 0.5), Basis(Vector3.UP.cross(n), Vector3.UP, n))
	k.band(r, 61.0, 2.2, 1.0, st)
	k.prism("solid", Kit.grow(r, -1.0), 63.0, 71.0, Color(0.95, 0.84, 0.62, 0.5), st)
	for f: Array in Kit.along(r, 3.2):
		if k.lod < 2:
			k.column(f[0] - f[1] * 0.4, 63.0, 71.0, 0.42, st)
	k.band(r, 71.0, 2.2, 1.0, st)
	k.prism("solid", r, 71.0, 79.0, b, st)
	k.band(r, 78.4, 1.2, 0.8, st)
	var top := Kit.grow(r, -0.3)
	k.wall("solid", top, 79.6, Kit.scaled(top, 0.03, Vector2.ZERO), 93.4, Color(0.20, 0.44, 0.36, 0.42))
	k.lathe(Kit.pts([0.5, 93.2, 0.7, 94.2, 0.1, 96.4]), 6, Vector2.ZERO, Color(1.0, 0.76, 0.25, 0.9))
	k.beacon(Vector3(0, 96.4, 0))
	# Gothic palace: open arcade, tracery loggia, pink diamond wall.
	var p: PackedVector2Array = R.palace
	k.tint = Color(1.0, 0.92, 0.90)
	k.mass("venice", p, 9.0, 22.0, 9.0)
	k.tint = Color.WHITE
	k.wall("solid", Kit.grow(p, -3.0), -1.5, Kit.grow(p, -3.0), 9.0, Color(0.80, 0.70, 0.56, 0.5))
	k.cap(p, 9.0, st, false)
	k.band(p, 21.6, 1.4, 0.8, st)
	k.outline(p, 21.4, Kit.WARM, "wave", 0.5, 1, 4.0, 0.95, 4.0)
	if k.lod < 2:
		for f: Array in Kit.along(p, k.pick(4, 8, 0)):
			var n := Vector3(f[1].x, 0, f[1].y)
			k.column(f[0] - f[1] * 0.5, 0.0, 5.4, 0.42, st)
			k.arch(Kit._v(f[0], 5.4) + n * 0.05, Vector3.UP.cross(n), n, 2.7, 3.2, Color(0.95, 0.50, 0.20), 0.7, 0.4, st)
			if k.lod == 0:
				k.box(Kit._v(f[0], 23.6), Vector3(0.5, 1.0, 0.18), st, Basis(Vector3.UP.cross(n), Vector3.UP, n))
	# Covered stone bridge over the lagoon, and the water itself.
	var w := Kit.pts([28, -132, 95, -132, 95, -38, 60, -38, 28, -60])
	k.water(w, -0.4)
	k.wall("solid", w, -2.0, w, 0.5, st)
	for i in k.pick(12, 6, 2):
		var m := float(k.pick(12, 6, 2))
		var a0 := i / m
		var a1 := (i + 1) / m
		var y0 := sin(PI * a0) * 5.0
		var y1 := sin(PI * a1) * 5.0
		var z0 := -108.0
		var x0 := lerpf(24.0, 99.0, a0)
		var x1 := lerpf(24.0, 99.0, a1)
		for z: float in [z0 - 5.0, z0 + 5.0]:
			k.flat("solid", Vector3(x0, y0 - 0.6, z), Vector3(x1, y1 - 0.6, z), Vector3(x1, y1 + 2.0, z), Vector3(x0, y0 + 2.0, z), Vector3(0, 0, z - z0), st)
			k.run(Vector3(x0, y0 + 2.1, z), Vector3(x1, y1 + 2.1, z), Vector3(0, 0, signf(z - z0)), Kit.WARM, "steady", 0.5, 1, 4.0)
		k.flat("solid", Vector3(x0, y0 + 0.4, z0 - 5), Vector3(x1, y1 + 0.4, z0 - 5), Vector3(x1, y1 + 0.4, z0 + 5), Vector3(x0, y0 + 0.4, z0 + 5), Vector3.UP, st)
		k.flat("solid", Vector3(x0, y0 - 0.6, z0 - 5), Vector3(x1, y1 - 0.6, z0 - 5), Vector3(x1, y1 - 0.6, z0 + 5), Vector3(x0, y0 - 0.6, z0 + 5), Vector3.DOWN, st)
	if k.lod == 0:
		for i in 9:
			var a := (i + 0.5) / 9.0
			for z: float in [-111.0, -105.0]:
				k.arch(Vector3(lerpf(40.0, 83.0, a), sin(PI * lerpf(0.2, 0.8, a)) * 5.0 + 0.4, z), Vector3.RIGHT if z > -108 else Vector3.LEFT, Vector3(0, 0, 1 if z > -108 else -1), 3.0, 4.4, Color(0.95, 0.5, 0.2), 0.8, 0.4, st)
		k.box(Vector3(61.5, 10.4, -108), Vector3(23, 0.4, 3.6), Color(0.72, 0.42, 0.28, 0.35))
		for i in 8: # Striped mooring poles.
			var q := Vector2(33.0 + (i % 4) * 2.0, -60.0 - i * 7.0)
			k.tube(Kit._v(q, -1.0), Kit._v(q, 4.4), 0.14, 0.14, 6, Color(0.12, 0.26, 0.62, 0.35) if i % 2 == 0 else Color(0.85, 0.80, 0.72, 0.35))
			k.glow(Kit._v(q, 4.7), 0.25, Kit.GOLD)
	k.spill(Vector3(-70, 10, 100), Vector3.LEFT, 90, 18, Kit.WARM, 5.0, 55.0)
	k.xf = Transform3D(Basis(Vector3.UP, -0.3), Vector3(-34, 0, -22))
	South.pylon_blade(k, "PALAZZO LUNA", "CANALS & CANDLELIGHT", Kit.GOLD, 32.0, 3)
	k.xf = Transform3D.IDENTITY

static func canal_y(k: Kit, R: Dictionary) -> void:
	y_tower(k, R.tower, "venice", 145.0, Color(0.92, 0.87, 0.76, 0.42), Kit.WARM, "Palazzo Luna", 9.0, [Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1), Vector2(1, 0)])
	k.height = 99.0
	k.tower("venice", R.u, -1.5, 99.0, Color(0.92, 0.87, 0.76, 0.4), [16.0, 86.0], 5.0)
	k.outline_neon(R.u, 94.8, Kit.WARM, 0.3, 4.0)

static func north_y(k: Kit, R: Dictionary) -> void:
	k.podium(R.podium, 18.0, Color(0.78, 0.70, 0.58), "venice", Kit.WARM, "wave")
	y_tower(k, R.tower, "tuscan", 196.0, Color(0.92, 0.85, 0.72, 0.42), Kit.GOLD, "Luna Nuova", 11.0, [Vector2(-1, 0), Vector2(1, 0), Vector2(0, 1), Vector2(0, -1)])
	k.band(R.tower, 100.0, 1.8, 0.8, Color(0.92, 0.85, 0.72, 0.42))

## Observation wheel, 167.6 m, axis east-west, so its face looks down the promenade at the Strip.
static func wheel(k: Kit, _R: Dictionary) -> void:
	var hub := Vector3(0, 88.0, 0)
	var white := Color(0.90, 0.90, 0.94, 0.38)
	var n := k.pick(56, 28, 28)
	var rad := 73.6
	for i in n:
		var a := TAU * i / n
		var b := TAU * (i + 1) / n
		var da := Vector3(0, sin(a), cos(a))
		var db := Vector3(0, sin(b), cos(b))
		for x: float in [-1.7, 1.7]:
			k.bar(hub + da * rad + Vector3(x, 0, 0), hub + db * rad + Vector3(x, 0, 0), 1.0 if k.lod < 2 else 1.6, white)
			var nx := Vector3(signf(x), 0, 0)
			var o := Vector3(x * 1.4, 0, 0)
			# Dual luminous rim waves slowly gliding around the 168 m ring in magenta-gold & twilight violet-cyan.
			k.neon(hub + da * (rad + 0.7) + o, hub + db * (rad + 0.7) + o, nx, Color(1.0, 0.28, 0.62), 0.62, 6.5, "swapblue", i * rad * TAU / n * 0.22)
			k.neon(hub + da * (rad - 2.4) + o, hub + db * (rad - 2.4) + o, nx, Kit.GOLD, 0.42, 5.5, "glide", 40.0 + i * rad * TAU / n * 0.25)
		if k.lod == 0:
			k.bar(hub + da * rad + Vector3(-1.7, 0, 0), hub + db * rad + Vector3(1.7, 0, 0), 0.35, white)
			k.bar(hub + da * rad + Vector3(-1.7, 0, 0), hub + da * rad + Vector3(1.7, 0, 0), 0.35, white)
		if k.lod < 2 or i % 4 == 0:
			for x: float in [-5.0, 5.0]:
				k.bar(hub + Vector3(x, 0, 0), hub + da * (rad - 0.5) + Vector3(signf(x) * 1.2, 0, 0), 0.14 if k.lod < 2 else 0.4, Color(0.76, 0.78, 0.84, 0.40))
	for i in 28: # Warmly lit observation cabins ride outside the rim.
		var a := TAU * i / 28.0
		var c := hub + Vector3(0, sin(a), cos(a)) * (rad + 3.4)
		if k.lod == 2:
			k.glow(c, 1.8, Kit.GOLD, 0.0, 0.55)
			continue
		k.blob(c, Basis.from_scale(Vector3(3.3, 2.5, 2.5)), Color(0.88, 0.78, 0.68, 0.68), 8)
		k.glow(c, 1.9, Kit.WARM if i % 2 == 0 else Color(0.88, 0.55, 1.0), 0.0, 0.48)
	k.tube(hub - Vector3(9.5, 0, 0), hub + Vector3(9.5, 0, 0), 2.6, 2.6, k.pick(16, 8, 5), white)
	for x: float in [-1.0, 1.0]:
		for z: float in [-32.0, 32.0]:
			k.tube(Vector3(x * 13.0, -1.5, z), hub + Vector3(x * 9.0, 0, 0), 1.5, 1.2, k.pick(10, 6, 4), white)
	k.tube(Vector3(44, -1.5, 0), hub + Vector3(9.0, 0, 0), 1.3, 1.1, k.pick(8, 6, 4), white)
	k.mass("slab", Kit.rect(11, 26), -1.5, 9.0, 0)
	k.burst(hub + Vector3(-9.8, 0, 0), Vector3.BACK, Vector3.LEFT, 3.0, 22.0, 28, Color(0.95, 0.2, 0.65), Color(0.4, 0.3, 1.0), 0.9, 5.0, "ripple")
	k.beacon(hub + Vector3(0, 80, 0))

static func bronze(k: Kit, r: PackedVector2Array, h: float, name: String, dirs: Array) -> void:
	k.height = h
	var n := r.size()
	k.mass("bronze", r, -1.5, h - 13.0, 0)
	# The crown carries on up only behind the concave face, cut by a slow curve.
	var c := Kit.centre(r)
	k.mass("bronze", Kit.scaled(r, 0.93, c), h - 13.0, h - 5.0, h - 40.0)
	k.mass("bronze", Kit.scaled(r, 0.80, c), h - 5.0, h, h - 40.0)
	k.band(r, h - 13.8, 1.4, 0.8, Color(0.90, 0.74, 0.52, 0.45))
	k.outline_neon(r, h - 12.2, Color(1.0, 0.72, 0.40), 0.30, 4.5)
	k.beacon(Kit._v(r[n / 2], h + 1.0))
	for d: Vector2 in dirs:
		k.crown(r, d, h - 26.0, name, 17.0, Kit.WHITE)

static func bronze_south(k: Kit, R: Dictionary) -> void:
	k.podium(R.podium, 15.0, Color(0.62, 0.46, 0.32), "shop", Kit.WARM, "ripple")
	k.ribbon(R.podium, Vector2(-0.85, -0.5), 9.0, 13.5, 2, 0.75, 7.0)
	bronze(k, R.tower, 187.0, "Sirocco", [Vector2(-1, 0), Vector2(1, 0)])
static func bronze_north(k: Kit, R: Dictionary) -> void:
	k.podium(R.podium, 15.0, Color(0.62, 0.46, 0.32), "shop", Kit.WARM, "ripple")
	bronze(k, R.tower, 192.0, "Levante", [Vector2(-0.6, 0.8), Vector2(0.6, -0.8)])

static func gold_mirror(k: Kit, R: Dictionary) -> void:
	k.podium(R.base, 14.0, Color(0.72, 0.58, 0.34), "shop", Kit.GOLD, "wave")
	k.tower("goldmirror", R.tower, 0, 195.0, Color(0.92, 0.72, 0.34, 0.42), [], 8.0)
	k.outline_neon(R.tower, 187.0, Kit.GOLD, 0.3, 4.0)
	k.crown(R.tower, Vector2(0, 1), 178.0, "AURUM", 8.0, Kit.GOLD, false)
	k.crown(R.tower, Vector2(0, -1), 178.0, "AURUM", 8.0, Kit.GOLD, false)

static func crimson(k: Kit, R: Dictionary) -> void:
	k.podium(R.podium, 20.0, Color(0.40, 0.16, 0.14), "shop", Kit.RED, "ripple")
	var r: PackedVector2Array = R.tower
	k.height = 205.0
	k.ribbon(R.podium, Vector2(0.88, 0.47), 8.0, 17.0, 6, 0.85)
	k.mass("crimson", r, 0, 198.0, 0)
	k.mass("crimson", Kit.grow(r, -2.5), 198.0, 205.0, 180.0)
	for y: float in [70.0, 138.0]:
		k.band(r, y, 4.0, 1.0, Color(0.80, 0.10, 0.06, 0.62))
	k.outline_neon(r, 198.4, Kit.RED, 0.45, 7.0)
	k.outline_neon(r, 205.2, Kit.RED, 0.35, 6.0, "steady", -2.2)
	# Red edges down both ends.
	for i: int in [0, 1, 8, 9]:
		var p := r[mini(i, r.size() - 1)]
		var o := (p - Kit.centre(r)).normalized()
		k.neon(Kit._v(p + o * 0.5, 20), Kit._v(p + o * 0.5, 197), Vector3(o.x, 0, o.y), Kit.RED, 0.4, 7.0, "glide")
	# One tall picture on the concave side towards the Strip, one on the north face.
	var path := PackedVector2Array()
	for i: int in [14, 13, 12, 11, 10]:
		if i < r.size():
			path.append(r[i])
	var s := Kit.front(r, Vector2(0.6, 0.8))
	if not s.is_empty():
		k.screen(Kit._v(s.c, 118.0) + s.n * 0.8, s.r, s.n, s.w * 0.94, 118.0, 14, 0.75, 0.0)
	s = Kit.front(r, Vector2(0.6, -0.8))
	if not s.is_empty():
		k.screen(Kit._v(s.c, 118.0) + s.n * 0.8, s.r, s.n, s.w * 0.94, 118.0, 6, 0.75, 0.0)
	k.crown(r, Vector2(0, 1), 178.0, "CRIMSON QUAY", 9.0, Kit.WHITE, false)
	k.beacon(Vector3(0, 207, -50))
	k.spill(Vector3(190, 12, 250), Vector3(0.88, 0, 0.47).normalized(), 90, 20, Kit.RED, 6.0, 70.0)

static func blue_arc(k: Kit, R: Dictionary) -> void:
	k.podium(R.podium, 22.0, Color(0.52, 0.56, 0.62), "slab", Kit.BLUE, "ripple")
	k.height = 224.0
	k.ribbon(R.podium, Vector2(-0.88, -0.47), 10.0, 19.0, 3, 0.85)
	k.ribbon(R.podium, Vector2(0, 1), 10.0, 19.0, 3, 0.85)
	k.mass("bluearc", R.tower, 0, 214.0, 0)
	k.mass("bluearc", Kit.grow(R.tower, -2.0), 214.0, 224.0, 190.0)
	k.outline_neon(R.tower, 214.4, Kit.BLUE, 0.4, 6.0)
	k.crown(R.tower, Vector2(0, 1), 196.0, "Belle Azur", 14.0, Kit.WHITE)
	k.crown(R.tower, Vector2(-0.8, 0.3), 196.0, "Belle Azur", 14.0, Kit.WHITE)
	k.crown(R.tower, Vector2(0.6, 0.7), 196.0, "Belle Azur", 14.0, Kit.WHITE)
	k.beacon(Vector3(0, 226, 20))
	# Vertical screen at the Strip corner.
	k.box(Vector3(-196, 26, 176), Vector3(7, 27.5, 7), Color(0.16, 0.17, 0.2, 0.05))
	for n: Vector3 in [Vector3.LEFT, Vector3.BACK, Vector3.RIGHT, Vector3.FORWARD]:
		k.screen(Vector3(-196, 28, 176) + n * 7.1, Vector3.UP.cross(n), n, 13.4, 48, 4, 0.8, 0.0)
	k.spill(Vector3(-203, 22, 176), Vector3(-0.8, 0, 0.6), 16, 40, Color(0.5, 0.7, 1.0), 6.0, 60.0)

## The LED ball: 157 m wide, 112 m tall; the whole skin is one slow picture.
static func led_sphere(k: Kit, R: Dictionary) -> void:
	k.podium(R.base, 7.0, Color(0.20, 0.20, 0.23), "slab", Kit.CYAN, "ripple")
	var rad := 78.6
	var cy := 112.0 - rad
	var nu := k.pick(72, 40, 24)
	var nv := k.pick(32, 18, 10)
	var s := k.surf("orb")
	var lo := asin((5.0 - cy) / rad)
	for j in nv + 1:
		var la := lerpf(lo, PI / 2, float(j) / nv)
		for i in nu + 1:
			var lo2 := TAU * i / nu
			var d := Vector3(cos(la) * cos(lo2), sin(la), cos(la) * sin(lo2))
			s.v.append(Vector3(0, cy, 0) + d * rad)
			s.n.append(d)
			s.uv.append(Vector2(float(i) / nu, float(j) / nv))
			s.uv2.append(Vector2.ZERO)
			s.c.append(Color.WHITE)
	for j in nv:
		for i in nu:
			var a := j * (nu + 1) + i
			var b := a + nu + 1
			s.i.append_array([a, b, b + 1, a, b + 1, a + 1])
	k.beacon(Vector3(0, 113.0, 0))
	for i in 4:
		var n := Vector3(cos(PI / 2 * i), 0, sin(PI / 2 * i))
		k.spill(Vector3(0, 40, 0) + n * 80, n, 110, 70, Color(0.8, 0.7, 0.9), 5.0, 85.0)

static func big_top(k: Kit, R: Dictionary) -> void:
	var pink := Color(0.90, 0.50, 0.58, 0.42)
	k.podium(R.base, 11.0, Color(0.74, 0.58, 0.56), "shop", Kit.PINK, "chase")
	for q: Array in [["t1", 88.0], ["t2", 85.0], ["t3", 48.0]]:
		k.height = q[1]
		k.tower("plain", R[q[0]], 0, q[1], Color(0.92, 0.86, 0.78, 0.36), [], 4.0)
		k.outline_neon(R[q[0]], q[1] - 3.6, Kit.PINK, 0.3, 5.0)
	k.ribbon(R.base, Vector2(0.88, 0.47), 6.0, 10.2, 2, 0.85, 6.0)
	k.canopy(Vector3(48, 0, 26), Vector3(0.88, 0, 0.47).normalized(), 30, 13, 5.6, Color(0.7, 0.2, 0.3, 0.3), Kit.GOLD, "RINGMASTER", Kit.PINK)
	# Striped tent: sagging canvas gores to a peak, lamps down every seam.
	var c := Vector2.ZERO
	var r: PackedVector2Array = R.top
	var n := k.pick(32, 16, 8)
	var prof := [[1.0, 14.0], [0.97, 19.0], [0.70, 26.0], [0.42, 34.0], [0.18, 42.0], [0.05, 47.0]]
	var rx := 36.0
	var rz := 41.0
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var d0 := Vector2(cos(a0) * rx, sin(a0) * rz).rotated(0.45)
		var d1 := Vector2(cos(a1) * rx, sin(a1) * rz).rotated(0.45)
		var col := pink if i % 2 == 0 else Color(0.95, 0.90, 0.84, 0.44)
		for j in prof.size() - 1:
			var p: Array = prof[j]
			var q: Array = prof[j + 1]
			k.flat("solid", Kit._v(d0 * p[0], p[1]), Kit._v(d1 * p[0], p[1]), Kit._v(d1 * q[0], q[1]), Kit._v(d0 * q[0], q[1]), Kit._v(d0 + d1, 20), col)
			if j > 0 and k.lod < 2:
				var o := Vector3(d0.x, 30, d0.y).normalized()
				k.run(Kit._v(d0 * p[0], p[1]) + o * 0.3, Kit._v(d0 * q[0], q[1]) + o * 0.3, o, Kit.GOLD if i % 2 == 0 else Kit.PINK, "wave", 0.8, 1, 7.0, -float(p[1]) * 1.4)
	k.wall("solid", r, 10.0, r, 14.5, Color(0.80, 0.25, 0.34, 0.4))
	k.outline(r, 14.0, Kit.GOLD, "chase", 0.6, 2, 7.0, 0.4, 0.5)
	k.tube(Vector3(0, 46, 0), Vector3(0, 58, 0), 0.25, 0.1, 5, Color(0.8, 0.7, 0.5, 0.3))
	k.flat("solid", Vector3(0, 54, 0), Vector3(6, 55, 0.6), Vector3(6, 57, 0.6), Vector3(0, 57.6, 0), Vector3.BACK, Color(0.85, 0.1, 0.12, 0.45))
	# Rose glass dome over the fairground.
	var d: PackedVector2Array = R.dome
	var dc := Kit.centre(d)
	k.height = 44.0
	k.style = "pink"
	k.up_base = 0.0
	k.wall("wall", d, -1.5, d, 12.0)
	for q: Array in [[1.0, 0.86, 12.0, 26.0], [0.86, 0.56, 26.0, 37.0], [0.56, 0.10, 37.0, 44.0]]:
		k.wall("wall", Kit.scaled(d, q[0], dc), q[2], Kit.scaled(d, q[1], dc), q[3])
	k.outline_neon(Kit.scaled(d, 0.86, dc), 26.2, Kit.PINK, 0.3, 5.0)
	k.outline_neon(d, 12.2, Kit.PINK, 0.3, 5.0)
	# Tall harlequin pylon by the road.
	k.xf = Transform3D(Basis(Vector3.UP, 0.48), Vector3(78, 0, 40))
	South.pylon_blade(k, "RINGMASTER", "MIDWAY ALWAYS OPEN", Kit.PINK, 38.0, 2)
	k.xf = Transform3D.IDENTITY

## Observation needle, 350 m.
static func north_needle(k: Kit, R: Dictionary) -> void:
	k.podium(R.podium, 13.0, Color(0.58, 0.54, 0.52), "shop", Kit.CYAN, "wave")
	k.height = 85.0
	k.tower("plain", R.hotel, -1.5, 72.0, Color(0.88, 0.84, 0.78, 0.36), [], 4.0)
	k.outline_neon(R.hotel, 68.4, Kit.CYAN, 0.3, 4.0)
	k.height = 350.0
	var con := Color(0.86, 0.84, 0.82, 0.40)
	var o := Vector2.ZERO
	var n := k.pick(20, 10, 6)
	k.lathe(Kit.pts([8.6, -1.5, 7.6, 40, 6.8, 80, 6.0, 140, 5.6, 200, 5.8, 238]), n, o, con)
	# Three curved legs that lean in and join the shaft at 80 m.
	for q in 3:
		var a := TAU * q / 3.0 + 0.5
		var d := Vector2(cos(a), sin(a))
		var t := Vector2(-d.y, d.x)
		var steps := k.pick(10, 5, 2)
		var last := []
		for i in steps + 1:
			var s := float(i) / steps
			var y := -1.5 + 82.0 * s
			var out := 5.2 + 20.0 * pow(1.0 - s, 2.1)
			var w := lerpf(3.8, 2.6, s)
			var th := lerpf(4.2, 1.6, s)
			var row := [Kit._v(d * out + t * w, y), Kit._v(d * (out + th) + t * w * 0.7, y), Kit._v(d * (out + th) - t * w * 0.7, y), Kit._v(d * out - t * w, y)]
			if i > 0:
				for j in 4:
					var e := (j + 1) % 4
					var mid: Vector3 = (row[0] + row[2]) * 0.5
					k.flat("solid", last[j], last[e], row[e], row[j], (row[j] + row[e]) * 0.5 - mid, con)
			last = row
	# The pod: flared underside, glass decks, roof with rides.
	k.lathe(Kit.pts([5.8, 238, 8, 244, 15, 250, 23, 254, 27.5, 256]), n + 12, o, Color(0.84, 0.82, 0.80, 0.5))
	k.style = "bluearc"
	k.up_base = 200.0
	k.lathe(Kit.pts([27.5, 256, 28.5, 260, 28.0, 265, 25.5, 268.5]), n + 12, o, Color.WHITE, "wall")
	k.lathe(Kit.pts([29.4, 259.0, 29.4, 260.2]), n + 12, o, Color(0.9, 0.9, 0.95, 0.75))
	k.lathe(Kit.pts([26.4, 268.4, 26.4, 269.4]), n + 12, o, Color(0.9, 0.9, 0.95, 0.75))
	k.cap(Kit.ellipse(25.5, 25.5, n + 12), 268.5)
	k.lathe(Kit.pts([14, 268.5, 13, 274, 9.5, 279, 5, 283, 3.2, 290, 2.6, 300]), n, o, Color(0.84, 0.82, 0.80, 0.48))
	k.lathe(Kit.pts([2.2, 300, 1.6, 322, 0.5, 330, 0.16, 350]), k.pick(10, 6, 4), o, Color(0.86, 0.84, 0.82, 0.5))
	for q: Array in [[29.7, 257.6, Kit.CYAN], [28.4, 266.6, Color(0.9, 0.2, 0.7)], [24.0, 253.6, Kit.CYAN]]:
		k.outline_neon(Kit.ellipse(q[0], q[0], k.pick(36, 20, 12)), q[1], q[2], 0.35, 6.0, "swapblue", 0.1, 0.1)
	# Ride arms on the roof edge.
	if k.lod < 2:
		k.bar(Vector3(18, 269, 10), Vector3(36, 273, 20), 0.9, Color(0.75, 0.12, 0.1, 0.4))
		k.bar(Vector3(-12, 269, 20), Vector3(-19, 276, 33), 0.9, Color(0.75, 0.12, 0.1, 0.4))
		for x: float in [-2.6, 2.6]:
			k.run(Vector3(x, 284, 2.8), Vector3(x * 0.5, 328, 1.6), Vector3.BACK, Kit.CYAN, "wave", 0.9, 1, 7.0)
			k.run(Vector3(x, 284, -2.8), Vector3(x * 0.5, 328, -1.6), Vector3.FORWARD, Kit.CYAN, "wave", 0.9, 1, 7.0)
	for i in 6:
		var d := Vector2.from_angle(TAU * i / 6.0 + 0.2)
		k.neon(Kit._v(d * 7.0, 84), Kit._v(d * 6.2, 236), Kit._v(d, 0), Color(0.45, 0.55, 1.0), 0.28, 5.0, "glide", i * 40.0)
	for y: float in [140.0, 256.0, 300.0, 350.0]:
		k.beacon(Vector3(0 if y > 290 else 7, y, 0), 1.8)

static func pink_plume(k: Kit, R: Dictionary) -> void:
	k.podium(R.podium, 14.0, Color(0.80, 0.52, 0.56), "shop", Kit.PINK, "wave")
	k.height = 83.0
	k.ribbon(R.podium, Vector2(-1, 0), 7.0, 12.4, 2, 0.8)
	k.tower("pink", R.a, -1.5, 83, Color(0.96, 0.78, 0.78, 0.42), [], 4.0)
	k.tower("pink", R.b, -1.5, 83, Color(0.96, 0.78, 0.78, 0.42), [], 4.0)
	k.outline_neon(R.a, 79.4, Kit.PINK, 0.35, 6.0)
	k.outline_neon(R.b, 79.4, Kit.PINK, 0.35, 6.0)
	k.crown(R.b, Vector2(-1, 0), 66.0, "Plumeria", 13.0, Kit.PINK)
	k.crown(R.a, Vector2(0, 1), 66.0, "Plumeria", 13.0, Kit.PINK)
	# Lamp-studded fronds opening over the corner entrance: each a curved quill with barbs, light running outwards.
	k.xf = Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(-131, 0, -28)) # local +z faces the Strip (west)
	k.prism("solid", Kit.ellipse(13, 6, k.pick(20, 10, 6)), -1.5, 5.6, Color(0.92, 0.55, 0.60, 0.4), Color(0.9, 0.5, 0.55, 0.3))
	k.outline(Kit.ellipse(13, 6, 20), 5.2, Kit.GOLD, "chase", 0.4, 2, 7.0, 0.3, 0.1)
	var fr := k.pick(11, 11, 5)
	for i in fr:
		var s := float(i) / (fr - 1) * 2.0 - 1.0
		var a := PI / 2 - s * 1.25
		var len := 25.0 - absf(s) * 7.0
		var z := 5.0 - absf(s) * 2.0 + (0.5 if i % 2 == 0 else 0.0)
		var pts := PackedVector3Array()
		var m := k.pick(7, 4, 2)
		for j in m + 1:
			var t := float(j) / m
			var b := a - s * t * t * 0.75
			pts.append(Vector3(cos(b) * len * t, 5.0 + sin(b) * len * t, z + t * 2.0))
		var col := Kit.PINK if i % 2 == 0 else Color(1.0, 0.36, 0.20)
		for j in m:
			var p0 := pts[j]
			var p1 := pts[j + 1]
			k.run(p0, p1, Vector3.BACK, col, "burst", 0.36, 2, 7.0, j * len / m / 0.36)
			k.bar(p0 - Vector3.BACK * 0.3, p1 - Vector3.BACK * 0.3, 0.5, Color(0.9, 0.4, 0.5, 0.2))
			if k.lod == 0 and j > 0:
				var d := (p1 - p0).normalized()
				var e := Vector3(-d.y, d.x, 0)
				for sg: float in [-1.0, 1.0]:
					for h in 2:
						var q := p0.lerp(p1, h * 0.5)
						k.run(q, q + (d * 0.75 + e * sg).normalized() * (1.0 + 1.6 * sin(PI * minf((j + h * 0.5) / m, 0.92))), Vector3.BACK, col, "burst", 0.30, 1, 6.0, (j + h * 0.5) * len / m / 0.36)
	k.script("Plumeria", Vector3(0, 6.6, 7.6), Vector3.RIGHT, Vector3.BACK, 5.6, Kit.WHITE, 0.14, 8.0)
	k.spill(Vector3(0, 14, 7), Vector3.BACK, 34, 22, Kit.PINK, 7.0, 60.0)
	k.xf = Transform3D.IDENTITY

## Black glass bowl by the freeway, 69 m, with one ribbon of light.
static func black_stadium(k: Kit, R: Dictionary) -> void:
	var b: PackedVector2Array = R.base if k.lod < 2 else Kit.thin(R.base, 3.0)
	var c := Kit.centre(b)
	k.height = 69.0
	k.style = "blackglass"
	var prof := [[0.90, -1.5], [0.97, 14.0], [1.0, 30.0], [0.985, 46.0], [0.93, 58.0], [0.82, 66.0]]
	for i in prof.size() - 1:
		k.wall("wall", Kit.scaled(b, prof[i][0], c), prof[i][1], Kit.scaled(b, prof[i + 1][0], c), prof[i + 1][1])
	k.cap(Kit.scaled(b, 0.82, c), 66.0, Color(0.72, 0.73, 0.76, 0.06))
	for q: Array in [[0.985, 22.0, 0.8], [1.0, 34.0, 0.5], [0.96, 52.0, 0.6]]:
		k.outline_neon(Kit.scaled(b, q[0], c), q[1], Kit.WHITE, q[2], 5.0, "glide", 0.8, 0.5)
	k.beacon(Kit._v(c, 70.0))
