extends RefCounted
## Small repeated things, one mesh each, drawn with MultiMesh. Fronts face -Z, origin on the ground.

const Geo := preload("res://src/worlds/miami/geo.gd")
const Look := preload("res://src/worlds/miami/look.gd")
const Letters := preload("res://src/worlds/miami/letters.gd")
const BODY := Color(1, 1, 1, 1)
const BLACK := Color(0.012, 0.012, 0.014, 0)
const CHROME := Color(0.62, 0.62, 0.64, 0)

static func _kit() -> Geo:
	var k := Geo.new()
	k.frame(Vector3.ZERO, Vector3.FORWARD)      # x points to -X here: viewer in front of the prop.
	return k

# ------------------------------------------------------------------ palms
## kind 0: leaning coconut palm, 1: tall coconut, 2: royal palm with a grey column trunk. lod 0 or 1.
static func palm(kind: int, lod: int) -> ArrayMesh:
	var k := Geo.new()
	var f := k.s("frond")
	var rng := RandomNumberGenerator.new()
	rng.seed = 77 + kind
	var tall: float = [7.6, 10.2, 11.5][kind]
	var lean: float = [2.3, 1.0, 0.15][kind]
	var segs := 7 if lod == 0 else 3
	var sides := 7 if lod == 0 else 4
	var pts := PackedVector3Array()
	var rad := PackedFloat32Array()
	for i in segs + 1:
		var t := float(i) / segs
		pts.append(Vector3(lean * t * t, tall * t, lean * 0.25 * sin(t * 3.0)))
		var r := lerpf(0.17, 0.10, t) + 0.10 * exp(-t * 14.0)
		if kind == 2: r = 0.24 + 0.07 * sin(t * 2.6) if t < 0.86 else 0.13
		rad.append(r)
	for i in segs:
		for j in sides:
			var a := TAU * j / sides
			var b := TAU * (j + 1) / sides
			var na := Vector3(cos(a), 0, sin(a))
			var nb := Vector3(cos(b), 0, sin(b))
			var base := f.v.size()
			var t0 := float(i) / segs
			var t1 := float(i + 1) / segs
			var green := kind == 2 and t1 > 0.95
			for q in [[i, na, t0], [i, nb, t0], [i + 1, nb, t1], [i + 1, na, t1]]:
				f.vert(pts[q[0]] + q[1] * rad[q[0]], q[1], Vector2(q[2] * tall / 1.6, -1.0), Vector2.ZERO, Color(q[2] * q[2], 0.2 if green else 0.6 + 0.3 * float(kind == 2), 0))
			f.tri(base, base + 1, base + 2)
			f.tri(base, base + 2, base + 3)
	var top := pts[segs]
	var count: int = [17, 19, 15][kind]
	if lod > 0: count = count / 2 + 2
	var fs := 5 if lod == 0 else 3
	for i in count:
		var az := TAU * (i * 0.381966) + rng.randf() * 0.25
		var rise := lerpf(1.15, -0.55, pow(float(i) / count, 0.9))
		var length := rng.randf_range(2.9, 3.7) * (1.0 if lod == 0 else 1.05)
		var out := Vector3(cos(az), 0, sin(az))
		var side := Vector3(-out.z, 0, out.x)
		var p := top
		var ang := rise
		var half := (0.62 if lod == 0 else 0.85)
		var prev := []
		for s in fs + 1:
			var t := float(s) / fs
			var d := out * cos(ang) + Vector3.UP * sin(ang)
			var up := (Vector3.UP * cos(ang) - out * sin(ang))
			var wd := half * (sin(PI * pow(clampf(t * 0.93 + 0.05, 0, 1), 0.7)) * 0.9 + 0.08)
			var sag := -up * wd * 0.55
			var cur := []
			for q in [[-1.0, sag], [0.0, Vector3.ZERO], [1.0, sag]]:
				cur.append(f.vert(p + side * wd * q[0] + q[1], (up + side * q[0] * 0.5).normalized(), Vector2(q[0], t), Vector2.ZERO, Color(1.0 + t * 0.6, rng.randf() * 0.35 + 0.65 * float(i) / count, float(i) / count)))
			if s > 0:
				for e in 2:
					f.idx.append_array([prev[e], prev[e + 1], cur[e + 1], prev[e], cur[e + 1], cur[e]])
			prev = cur
			p += d * length / fs
			ang -= 1.75 / fs * (0.6 + t)
	if kind < 2 and lod == 0:
		for i in 6:
			var a := i * 1.05
			var c := top + Vector3(cos(a) * 0.24, -0.22 - 0.08 * (i % 2), sin(a) * 0.24)
			for q in [Vector3.UP, Vector3.DOWN]:
				for j in 4:
					var b0 := TAU * j / 4
					var b1 := TAU * (j + 1) / 4
					var base := f.v.size()
					for vv in [q * 0.15, Vector3(cos(b0), 0, sin(b0)) * 0.12, Vector3(cos(b1), 0, sin(b1)) * 0.12]:
						f.vert(c + vv, vv.normalized(), Vector2(0.05, -1), Vector2.ZERO, Color(1, 0.15, 0))
					f.tri(base, base + 1, base + 2)
	return k.commit(Look.all)

# ------------------------------------------------------------------ parked cars & mopeds
static func _wheel(k: Geo, x: float, z: float, r: float, white: bool) -> void:
	var f := k.s("paint")
	var sd := signf(x)
	for i in 12:
		var a := TAU * i / 12
		var b := TAU * (i + 1) / 12
		var ca := Vector3(0, cos(a), sin(a))
		var cb := Vector3(0, cos(b), sin(b))
		var c := Vector3(x, r, z)
		f.flat(c + ca * r, c + cb * r, c + cb * r - Vector3(sd * 0.2, 0, 0), c + ca * r - Vector3(sd * 0.2, 0, 0), (ca + cb).normalized(), Vector2(0.9, 0), BLACK)
		var o := Vector3(sd * 0.004, 0, 0)
		f.flat(c + ca * r, c + cb * r, c + cb * r * 0.80, c + ca * r * 0.80, Vector3(sd, 0, 0), Vector2(0.9, 0), BLACK)
		f.flat(c + o + ca * r * 0.80, c + o + cb * r * 0.80, c + o + cb * r * 0.64, c + o + ca * r * 0.64, Vector3(sd, 0, 0), Vector2(0.8, 0), Color(0.72, 0.70, 0.64, 0) if white else BLACK)
		f.flat(c + ca * r * 0.64, c + cb * r * 0.64, c + o * 6.0, c + ca * r * 0.64, (Vector3(sd, 0, 0) + ca * 0.25).normalized(), Vector2(0.25, 0.9), CHROME if i % 2 == 0 else Color(0.3, 0.3, 0.32, 0))

static func _b(k: Geo, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, col: Color, t := Vector2(0.5, 0)) -> void:
	k.s("paint").box(Vector3(x0 + x1, y0 + y1, z0 + z1) * 0.5, Vector3((x1 - x0) * 0.5, 0, 0), Vector3(0, (y1 - y0) * 0.5, 0), Vector3(0, 0, (z1 - z0) * 0.5), t, col, true)

const CARS := 6
const CAR_MODELS := ["buzz", "sedan", "coupe", "wagon", "hatch", "kei_van"]
## Unified parked cars from ParkedCars: 0 VW Buzz, 1 saloon, 2 wedge coupe, 3 wagon, 4 hot-hatch, 5 kei van.
static func car(kind: int) -> ArrayMesh:
	return ParkedCars.build(CAR_MODELS[posmod(kind, CAR_MODELS.size())], Look.all["paint"], "miami", true, Look.all["shadow"])

static func moped() -> ArrayMesh:
	var k := Geo.new()
	for z: float in [-0.55, 0.55]:
		_wheel(k, 0.05, z, 0.22, true)
		_wheel(k, -0.05, z, 0.22, true)
	_b(k, -0.13, 0.13, 0.22, 0.30, -0.3, 0.35, BODY)
	_b(k, -0.17, 0.17, 0.28, 0.66, 0.18, 0.74, BODY)
	_b(k, -0.15, 0.15, 0.66, 0.76, 0.02, 0.72, Color(0.05, 0.03, 0.025, 0))
	_b(k, -0.20, 0.20, 0.25, 0.80, -0.42, -0.36, BODY)
	_b(k, -0.09, 0.09, 0.80, 1.00, -0.50, -0.36, BODY)
	_b(k, -0.07, 0.07, 0.85, 0.97, -0.53, -0.49, Color(0.8, 0.8, 0.75, 0), Vector2(0.1, 0.3))
	k.s("paint").strut(Vector3(-0.32, 0.98, -0.34), Vector3(0.32, 0.98, -0.34), 0.03, Vector2(0.2, 0.9), CHROME)
	k.s("paint").strut(Vector3(0, 0.25, -0.55), Vector3(0, 0.95, -0.40), 0.05, Vector2(0.2, 0.9), CHROME)
	return k.commit(Look.all)

static func booth() -> ArrayMesh:
	var k := _kit()
	var c := Look.lin("8fb7bd")
	for x: float in [-0.42, 0.42]:
		for z: float in [-0.42, 0.42]: k.block(x - 0.035, x + 0.035, 0, 2.3, z - 0.035, z + 0.035, Color(0.5, 0.5, 0.5), "prop", false, Geo.CHROME)
	k.block(-0.48, 0.48, 2.12, 2.42, -0.48, 0.48, c, "prop")
	k.block(-0.485, 0.485, 2.17, 2.37, -0.485, 0.485, Color(0.55, 0.85, 0.95), "glow", false, Vector2(2.2, 0))
	Letters.write(k, "PHONE", k.at(-0.34, 2.2, 0.50), k.fu, Vector3.UP, 0.14, "prop", 0.012)
	k.block(-0.2, 0.2, 1.0, 1.75, -0.44, -0.24, Color(0.03, 0.03, 0.035), "prop")
	k.block(-0.12, 0.12, 1.55, 1.68, -0.24, -0.2, Color(0.5, 0.5, 0.5), "prop", false, Geo.CHROME)
	for q: Array in [[-0.42, 0], [0.42, 0]]:
		k.block(q[0] - 0.006, q[0] + 0.006, 0.35, 2.1, -0.4, 0.4, Color(0.02, 0.03, 0.03), "prop", false, Vector2(0.05, 0))
	k.pool(Vector3(0, 0.05, 0), Vector3(1.7, 0, 0), Vector3(0, 0, 1.7), Color(0.5, 0.85, 1.0), 0.35)
	return k.commit(Look.all)

## Low coral-rock wall between the promenade and the park; 4.05 m long along z.
static func coral() -> ArrayMesh:
	var k := Geo.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var z := -2.02
	while z < 2.0:
		var l := minf(rng.randf_range(0.45, 0.8), 2.025 - z)
		var h := 0.5 + rng.randf() * 0.05
		var g := rng.randf_range(0.38, 0.55)
		k.s("stucco").box(Vector3(0, h * 0.5, z + l * 0.5), Vector3(0.2 + rng.randf() * 0.03, 0, 0), Vector3(0, h * 0.5, 0), Vector3(0, 0, l * 0.5 - 0.012), Vector2(0.95, 0), Color(g, g * 0.88, g * 0.72))
		z += l
	k.s("stucco").box(Vector3(0, 0.58, 0), Vector3(0.27, 0, 0), Vector3(0, 0.045, 0), Vector3(0, 0, 2.025), Vector2(0.9, 0), Color(0.56, 0.50, 0.42))
	return k.commit(Look.all)

const TOWERS := 4
## Lifeguard stands facing the sea (-Z): a striped cabin, a round one, a two-deck lookout and a little rocket.
static func tower(kind: int) -> ArrayMesh:
	var k := _kit()
	var pal: Array = [["f5b9c0", "a8dbd3", "f7e6ae"], ["f8cda6", "6d9fcf", "fbf6ea"], ["bfe2c3", "ee8fa4", "f2c25c"], ["cbbce4", "ef8b64", "afd0ec"]][kind]
	var a := Look.lin(pal[0])
	var b := Look.lin(pal[1])
	var c := Look.lin(pal[2])
	var y := 1.5
	for x: float in [-1.5, 1.5]:
		for z: float in [-1.5, 1.5]:
			k.block(x - 0.08, x + 0.08, -0.5, y, z - 0.08, z + 0.08, c, "stucco", true)
			k.s("stucco").strut(k.at(x, 0.1, z), k.at(-x, y, z), 0.07, Geo.MATTE, c)
	k.block(-2.0, 2.0, y, y + 0.14, -2.0, 2.4, b)
	for x: float in [-1.95, 1.95]:
		for i in 5: k.block(x - 0.03, x + 0.03, y + 0.14, y + 1.0, -1.9 + i * 1.05, -1.84 + i * 1.05, c)
		k.block(x - 0.05, x + 0.05, y + 0.98, y + 1.06, -1.95, 2.4, c)
	k.block(-1.95, 1.95, y + 0.98, y + 1.06, 2.33, 2.43, c)
	# Ramp down to the sand on the landward side.
	k.s("stucco").box(k.at(0, 0.72, -3.7), k.fu * 0.6, Vector3(0, 0.05, 0), (k.fn * 1.75 + Vector3.UP * 0.8), Geo.MATTE, b)
	var f := y + 0.14
	match kind:
		0:
			for i in 10:
				var x := -1.3 + i * 0.26
				k.block(x, x + 0.26, f, f + 2.1, -1.3, 1.1, a if i % 2 == 0 else Color(0.85, 0.83, 0.78))
			var r := [Vector2(-1.7, 2.1), Vector2(0, 2.95), Vector2(1.7, 2.1)]
			for i in 2: k.s("stucco").flat(k.at(r[i].x, f + r[i].y, -1.6), k.at(r[i + 1].x, f + r[i + 1].y, -1.6), k.at(r[i + 1].x, f + r[i + 1].y, 1.7), k.at(r[i].x, f + r[i].y, 1.7), (Vector3.UP * 2.0 + k.fu * (-1.0 if i == 0 else 1.0)).normalized(), Geo.MATTE, b)
			for z: float in [1.1, -1.3]: k.s("stucco").flat(k.at(-1.4, f + 2.1, z), k.at(1.4, f + 2.1, z), k.at(0, f + 2.9, z), k.at(0, f + 2.9, z), k.fn * signf(z), Geo.MATTE, a)
		1:
			k.column(0, 0, f, f + 2.0, 1.4, 1.4, a, "stucco", 18)
			for i in 3: k.column(0, 0, f + 0.5 + i * 0.5, f + 0.6 + i * 0.5, 1.43, 1.43, b, "stucco", 18)
			k.column(0, 0, f + 2.0, f + 2.12, 2.0, 2.0, c, "stucco", 18)
			k.column(0, 0, f + 2.12, f + 2.7, 1.2, 0.5, b, "stucco", 18)
		2:
			k.block(-1.3, 1.3, f, f + 1.9, -1.3, 0.9, a)
			k.block(-1.8, 1.8, f + 1.9, f + 2.04, -1.8, 1.8, b)
			k.block(-0.9, 0.9, f + 2.04, f + 3.5, -0.9, 0.5, c)
			k.block(-1.3, 1.3, f + 3.5, f + 3.62, -1.3, 1.1, b)
			for i in 4: k.block(-1.32, 1.32, f + 0.35 + i * 0.4, f + 0.45 + i * 0.4, 0.9, 0.93, b)
		_:
			k.column(0, 0, f, f + 1.9, 1.25, 1.35, a, "stucco", 14)
			k.column(0, 0, f + 1.9, f + 3.6, 1.6, 0.08, b, "stucco", 14)
			k.column(0, 0, f + 3.6, f + 4.5, 0.05, 0.04, c, "stucco", 5)
			for i in 3:
				var an := TAU * i / 3 + 0.5
				k.s("stucco").box(k.at(cos(an) * 1.6, f + 0.7, sin(an) * 1.6), k.dir(cos(an), sin(an)) * 0.4, Vector3.UP * 0.7, k.dir(-sin(an), cos(an)) * 0.05, Geo.MATTE, c)
	k.block(-0.7, 0.7, f + 0.9, f + 1.55, 1.0 if kind != 1 else 1.36, (1.13 if kind == 0 else 0.95) if kind != 1 else 1.44, Color(0.02, 0.03, 0.035), "prop", false, Vector2(0.08, 0))
	# One caged bulb by the door and the flag.
	k.column(0.95, 1.5, f + 1.6, f + 1.75, 0.07, 0.07, Color(1.0, 0.62, 0.28), "glow", 6, Vector2(7, 0))
	k.pool(k.at(0.4, y + 0.17, 1.6), k.fu * 2.0, k.fn * 1.6, Color(1.0, 0.62, 0.28), 0.5)
	k.column(-1.85, 2.3, f, f + 3.6, 0.03, 0.02, Color(0.8, 0.8, 0.8), "stucco", 5)
	k.s("stucco").flat(k.at(-1.85, f + 3.0, 2.3), k.at(-1.0, f + 3.08, 2.2), k.at(-1.0, f + 3.52, 2.2), k.at(-1.85, f + 3.5, 2.3), k.fn, Geo.MATTE, Look.lin("f2c25c"))
	return k.commit(Look.all)

const YACHTS := 3
## Moored boats, bow to -Z, waterline at y 0: sloop, sport cruiser, open speedboat.
static func yacht(kind: int) -> ArrayMesh:
	var k := Geo.new()
	var hull := Color(0.72, 0.72, 0.70)
	var l: float = [10.0, 13.0, 7.0][kind]
	var w: float = [1.5, 2.0, 1.15][kind]
	var h: float = [1.0, 1.5, 0.75][kind]
	var rows := [[-0.5, 0.02, 1.25], [-0.36, 0.5, 1.12], [-0.1, 0.95, 1.0], [0.3, 1.0, 0.92], [0.5, 0.88, 0.92]]
	var f := k.s("prop")
	for i in rows.size() - 1:
		var a: Array = rows[i]
		var b: Array = rows[i + 1]
		for sd: float in [-1.0, 1.0]:
			f.flat(Vector3(sd * w * a[1] * 0.7, -0.3, a[0] * l * 0.94), Vector3(sd * w * b[1] * 0.7, -0.3, b[0] * l * 0.94), Vector3(sd * w * b[1], h * b[2], b[0] * l), Vector3(sd * w * a[1], h * a[2], a[0] * l), Vector3(sd, 0.1, -0.2 if i < 2 else 0.0).normalized(), Vector2(0.15, 0), hull)
			f.flat(Vector3(sd * w * a[1] * 0.96, h * a[2] * 0.86, a[0] * l - 0.0), Vector3(sd * w * b[1] * 0.99, h * b[2] * 0.86, b[0] * l), Vector3(sd * w * b[1] * 1.01, h * b[2] * 0.94, b[0] * l), Vector3(sd * w * a[1] * 1.0, h * a[2] * 0.94, a[0] * l), Vector3(sd, 0.1, 0).normalized(), Vector2(0.2, 0), [Look.lin("2b4f8a"), Look.lin("8a2b45"), Look.lin("d07030")][kind])
		f.flat(Vector3(-w * a[1], h * a[2], a[0] * l), Vector3(-w * b[1], h * b[2], b[0] * l), Vector3(w * b[1], h * b[2], b[0] * l), Vector3(w * a[1], h * a[2], a[0] * l), Vector3.UP, Vector2(0.5, 0), Color(0.55, 0.45, 0.32))
	f.flat(Vector3(-w * 0.88, h * 0.92, l * 0.5), Vector3(w * 0.88, h * 0.92, l * 0.5), Vector3(w * 0.6, -0.3, l * 0.47), Vector3(-w * 0.6, -0.3, l * 0.47), Vector3.BACK, Vector2(0.15, 0), hull)
	var glass := Color(0.012, 0.014, 0.018)
	if kind == 0:
		f.box(Vector3(0, h + 0.2, 0.2), Vector3(0.8, 0, 0), Vector3(0, 0.25, 0), Vector3(0, 0, 1.8), Vector2(0.3, 0), hull)
		k.s("glow").box(Vector3(0, h + 0.24, 0.2), Vector3(0.81, 0, 0), Vector3(0, 0.07, 0), Vector3(0, 0, 1.2), Vector2(0.9, 0), Color(1.0, 0.6, 0.25))
		f.strut(Vector3(0, h, -0.8), Vector3(0, 13.0, -0.7), 0.14, Vector2(0.3, 0.6), Color(0.75, 0.75, 0.75))
		f.strut(Vector3(0, h + 1.3, -0.8), Vector3(0, h + 1.4, 3.2), 0.12, Vector2(0.3, 0.6), Color(0.75, 0.75, 0.75))
		f.strut(Vector3(0, h + 1.55, -0.6), Vector3(0, h + 1.6, 3.1), 0.26, Vector2(0.9, 0), Look.lin("2b4f8a"))
		for e: Vector3 in [Vector3(0, h * 1.2, -4.9), Vector3(0, h, 4.8), Vector3(-1.4, h, -0.7), Vector3(1.4, h, -0.7)]: f.strut(e, Vector3(0, 12.8, -0.7), 0.025, Vector2(0.4, 0.5), Color(0.5, 0.5, 0.5))
	elif kind == 1:
		f.box(Vector3(0, h + 0.55, 0.6), Vector3(1.45, 0, 0), Vector3(0, 0.6, 0), Vector3(0, 0, 3.0), Vector2(0.2, 0), hull)
		f.box(Vector3(0, h + 0.75, 0.6), Vector3(1.46, 0, 0), Vector3(0, 0.2, 0), Vector3(0, 0, 2.7), Vector2(0.05, 0), glass)
		k.s("glow").box(Vector3(0, h + 0.75, 1.6), Vector3(1.47, 0, 0), Vector3(0, 0.16, 0), Vector3(0, 0, 1.2), Vector2(0.9, 0), Color(1.0, 0.62, 0.3))
		f.box(Vector3(0, h + 1.5, 1.2), Vector3(1.1, 0, 0), Vector3(0, 0.35, 0), Vector3(0, 0, 1.5), Vector2(0.2, 0), hull)
		f.box(Vector3(0, h + 2.7, 1.9), Vector3(1.2, 0, 0), Vector3(0, 0.05, 0), Vector3(0, 0, 0.9), Vector2(0.2, 0), hull)
		for sd: float in [-1.0, 1.0]: f.strut(Vector3(sd, h + 1.6, 2.5), Vector3(sd, h + 2.7, 2.2), 0.08, Vector2(0.2, 0.8), hull)
	else:
		f.box(Vector3(0, h + 0.05, 1.0), Vector3(0.8, 0, 0), Vector3(0, 0.12, 0), Vector3(0, 0, 1.5), Vector2(0.6, 0), Color(0.1, 0.03, 0.03))
		f.flat(Vector3(-0.85, h, -0.8), Vector3(0.85, h, -0.8), Vector3(0.75, h + 0.45, -0.3), Vector3(-0.75, h + 0.45, -0.3), Vector3(0, 0.7, -0.7), Vector2(0.05, 0), glass)
	return k.commit(Look.all)

## A pastel beach umbrella over two loungers and a towel. kind picks the colours.
static func cabana(kind: int) -> ArrayMesh:
	var k := _kit()
	var a := Look.lin(["ee8fa4", "58b5b3", "f2c25c"][kind])
	var w := Color(0.80, 0.77, 0.70)
	k.column(0, 0, 0, 2.2, 0.03, 0.03, Color(0.75, 0.72, 0.65), "stucco", 5, Geo.MATTE, false)
	var f := k.s("stucco")
	for i in 10:
		var t0 := TAU * i / 10
		var t1 := TAU * (i + 1) / 10
		var c := a if i % 2 == 0 else w
		var p0 := k.at(cos(t0) * 1.5, 1.85, sin(t0) * 1.5)
		var p1 := k.at(cos(t1) * 1.5, 1.85, sin(t1) * 1.5)
		var top := k.at(0, 2.35, 0)
		var n := (k.dir(cos((t0 + t1) * 0.5), sin((t0 + t1) * 0.5)) * 0.35 + Vector3.UP).normalized()
		f.flat(top, p0, p1, top, n, Geo.MATTE, c)
		f.flat(top, p0, p1, top, -n, Geo.MATTE, c * 0.6)
		f.flat(p0, p1, p1 - Vector3.UP * 0.16, p0 - Vector3.UP * 0.16, k.dir(cos(t0), sin(t0)), Geo.MATTE, c)
	for x: float in [-1.0, 1.0]:
		k.block(x - 0.33, x + 0.33, 0.26, 0.33, -0.3, 1.2, w)
		k.block(x - 0.30, x + 0.30, 0.33, 0.36, -0.2, 1.1, a)
		f.box(k.at(x, 0.52, -0.6), k.fu * 0.33, (Vector3.UP * 0.8 - k.fn * 0.6).normalized() * 0.38, (Vector3.UP * 0.6 + k.fn * 0.8).normalized() * 0.03, Geo.MATTE, a)
		for z: float in [-0.25, 1.1]: k.block(x - 0.3, x + 0.3, 0, 0.26, z - 0.02, z + 0.02, Color(0.6, 0.58, 0.52))
	return k.commit(Look.all)
