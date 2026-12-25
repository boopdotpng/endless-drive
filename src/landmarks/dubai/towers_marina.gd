extends RefCounted
## Dubai Marina and Jumeirah Lakes towers.
const Kit := preload("res://src/landmarks/dubai/dubai_kit.gd")
const IDS := ["cayan", "princess", "marina_23", "elite", "marina_101", "torch", "almas"]
const WHITE := Color(0.88, 0.88, 0.86, 0.08)
const LIT := Color(0.90, 0.90, 0.88, 0.26)
const ALU := Color(0.72, 0.74, 0.76, 0.0)
const ROOF := Color(0.5, 0.49, 0.47, 0.0)

static func has_id(id: String) -> bool: return id in IDS

static func build(id: String, b: Kit) -> void:
	match id:
		"cayan": cayan(b)
		"princess": princess(b)
		"marina_23": marina_23(b)
		"elite": elite(b)
		"marina_101": marina_101(b)
		"torch": torch(b)
		"almas": almas(b)

static func v3(p: Vector2, y: float) -> Vector3: return Vector3(p.x, y, p.y)

## Six-sided plate, two sides slightly bent, turning 1.2 degrees clockwise per floor, 90 in all.
static func cayan(b: Kit) -> void:
	b.style = "cayan"
	b.rough = 0.5
	b.metal = 0.3
	var plate := Kit.pts([-20.6, -17.0, 0.0, -20.0, 20.6, -17.0, 20.6, 17.0, 0.0, 20.0, -20.6, 17.0])
	var c := Color(0.74, 0.72, 0.68, 0.05)
	var top := 292.0
	var n := b.pick(73, 24, 9)
	b.up_base = 0.0
	for i in n:
		var y0 := 8.0 + (top - 8.0) * i / n
		var y1 := 8.0 + (top - 8.0) * (i + 1) / n
		var a0 := deg_to_rad(90.0 * i / n)
		var a1 := deg_to_rad(90.0 * (i + 1) / n)
		if b.lod == 0:
			# Each storey is a straight plate; the slab edge shows the turn.
			var r := Kit.xf(plate, 1.0, a0)
			b.wall("glass", r, y0, r, y1, Color(), 15.0)
			b.band(r, y1 - 0.55, 0.55, 0.45, c)
		else:
			b.wall("glass", Kit.xf(plate, 1.0, a0), y0, Kit.xf(plate, 1.0, a1), y1, Color(), 15.0)
	var last := Kit.xf(plate, 1.0, PI * 0.5)
	b.cap(last, top, ROOF)
	b.band(last, top, 5.0, 0.3, Color(0.86, 0.82, 0.74, 0.24))
	var core := Kit.ellipse(9.0, 9.0, b.pick(24, 12, 6))
	b.prism("solid", core, top, 304.0, c, ROOF)
	b.beacon(Vector3(0, 306.4, 0))
	if b.lod < 2:
		# Lobby on a ring of columns.
		b.style = "clear"
		var l := Kit.xf(plate, 0.9)
		b.wall("glass", l, 0.0, l, 8.0)
		b.cap(plate, 8.0, c, false)
		for f: Array in Kit.along(plate, 8.0):
			b.tube(v3(f[0], 0), v3(f[0], 8), 0.7, 0.7, 8, c)

static func bays(b: Kit, half: float, w: float, out: float, y0: float, y1: float, seg: int) -> void:
	for i in 4:
		var a := i * PI * 0.5
		var r := PackedVector2Array([Vector2(half - 2.0, -w)])
		for j in seg + 1:
			var t := -PI * 0.5 + PI * j / seg
			r.append(Vector2(half + cos(t) * out, sin(t) * w))
		r.append(Vector2(half - 2.0, w))
		r = Kit.xf(r, 1.0, a)
		b.wall("glass", r, y0, r, y1, Color(), 50.0)
		b.cap(r, y1, WHITE)

static func dome(b: Kit, y: float, r: float, h: float, c: Color, sides: int, steps: int, power := 1.0, to := 1.0) -> void:
	for i in steps:
		var a0 := PI * 0.5 * to * i / steps
		var a1 := PI * 0.5 * to * (i + 1) / steps
		b.tube(Vector3(0, y + h * sin(a0), 0), Vector3(0, y + h * sin(a1), 0), r * pow(cos(a0), power), r * pow(maxf(cos(a1), 0.0), power), sides, c)

static func princess(b: Kit) -> void:
	b.style = "residblue"
	b.rough = 0.6
	var s := b.pick(3, 2, 1)
	var r := Kit.round_rect(18.6, 18.6, 2.5, s)
	b.up_base = 0.0
	b.wall("glass", r, 0.0, r, 340.0)
	b.cap(r, 340.0, ROOF)
	bays(b, 18.4, 8.5, 2.0, 0.0, 334.0, b.pick(8, 4, 2))
	b.up_base = 340.0
	var n := b.pick(36, 16, 8)
	var drum := Kit.ellipse(17.6, 17.6, n)
	b.wall("glass", drum, 340.0, drum, 362.0)
	b.cap(drum, 362.0, WHITE)
	var d2 := Kit.ellipse(15.8, 15.8, n)
	b.wall("solid", d2, 362.0, d2, 370.0, LIT)
	# Ribbed dome, lantern and needle.
	b.metal = 0.5
	dome(b, 370.0, 15.8, 17.0, Color(0.55, 0.66, 0.76, 0.18), n, b.pick(9, 5, 3), 1.0, 0.92)
	b.metal = 0.1
	b.tube(Vector3(0, 385, 0), Vector3(0, 392, 0), 2.6, 2.0, b.pick(12, 7, 4), LIT)
	b.spire(Vector3(0, 392, 0), 413.4, 1.2, LIT)
	if b.lod < 2:
		b.band(r, 338.0, 3.4, 0.7, LIT)
		b.band(drum, 360.0, 2.4, 0.8, LIT)
		for i in 12:
			var a := TAU * i / 12.0
			var prev := Vector3(cos(a) * 16.2, 370, sin(a) * 16.2)
			for j in range(1, 6):
				var t := PI * 0.46 * j / 5.0
				var p := Vector3(cos(a) * 16.2 * cos(t), 370.0 + 17.4 * sin(t), sin(a) * 16.2 * cos(t))
				b.tube(prev, p, 0.35, 0.35, 4, LIT)
				prev = p
		for q: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]:
			var t := Kit.ellipse(3.0, 3.0, b.pick(12, 6, 4), q * 15.6)
			b.wall("solid", t, 338.0, t, 352.0, WHITE)
			b.wall("solid", t, 352.0, Kit.xf(t, 0.05, 0.0, q * 15.6 * 0.95), 360.0, LIT)
	if b.lod == 0:
		b.fins(r, 0.0, 340.0, 5.2, 0.5, 0.7, WHITE)
		b.street(Kit.round_rect(20.6, 20.6, 2.5, 2), 7.0, WHITE)
		for y in range(24, 338, 48):
			b.band(r, y, 1.0, 0.7, WHITE)

static func marina_23(b: Kit) -> void:
	b.style = "residblue"
	b.rough = 0.55
	var oct := Kit.round_rect(19.0, 19.0, 9.5, 1)
	if b.lod < 2:
		b.prism("glass", Kit.pts([-29, -28, 20, -28, 29, -18, 29, 28, -29, 28]), 0.0, 20.0, WHITE, ROOF)
		b.street(Kit.pts([-29, -28, 20, -28, 29, -18, 29, 28, -29, 28]))
	b.up_base = 0.0
	b.wall("glass", oct, 0.0, oct, 318.0, Color(), 20.0)
	b.cap(oct, 318.0, ROOF)
	bays(b, 19.0, 6.0, 1.8, 20.0, 306.0, b.pick(7, 4, 2))
	var o2 := Kit.xf(oct, 0.84)
	b.up_base = 318.0
	b.wall("glass", o2, 318.0, o2, 338.0, Color(), 20.0)
	b.cap(o2, 338.0, WHITE)
	# Crown: eight ribs bend inwards over a glazed cone.
	var steps := b.pick(8, 4, 2)
	var prev := Kit.xf(oct, 0.78)
	var py := 338.0
	for i in range(1, steps + 1):
		var k := float(i) / steps
		var r := Kit.xf(oct, 0.78 * (1.0 - pow(k, 1.7)) + 0.05)
		var y := 338.0 + 34.0 * k
		b.wall("glass", prev, py, r, y, Color(), 20.0)
		if b.lod < 2:
			for j in 8:
				b.tube(v3(prev[j] * 1.04, py), v3(r[j] * 1.04, y), 0.5, 0.45, 5, LIT)
		prev = r
		py = y
	b.spire(Vector3(0, 370, 0), 392.4, 1.1, LIT)
	if b.lod < 2:
		b.band(oct, 316.0, 3.4, 0.7, LIT)
		b.band(o2, 336.0, 3.0, 0.7, LIT)
	if b.lod == 0:
		b.fins(oct, 20.0, 318.0, 4.6, 0.6, 0.6, WHITE)
		for y in range(60, 316, 44):
			b.band(oct, y, 1.0, 0.8, WHITE)

static func elite(b: Kit) -> void:
	b.style = "resid"
	b.rough = 0.65
	var r := Kit.round_rect(20.6, 20.2, 3.6, 1)
	b.up_base = 0.0
	b.wall("glass", r, 0.0, r, 306.0)
	b.cap(r, 306.0, ROOF)
	bays(b, 20.2, 9.0, 1.6, 0.0, 314.0, b.pick(6, 3, 2))
	var r2 := Kit.xf(r, 0.82)
	b.up_base = 306.0
	b.wall("glass", r2, 306.0, r2, 330.0)
	b.cap(r2, 330.0, WHITE)
	# Onion-shaped frame crown over a drum.
	var n := b.pick(24, 12, 8)
	b.wall("solid", Kit.ellipse(12.0, 12.0, n), 330.0, Kit.ellipse(12.0, 12.0, n), 338.0, LIT)
	var prof := [[12.4, 338.0], [12.8, 342.0], [11.6, 347.0], [8.6, 352.0], [5.0, 357.0], [2.4, 362.0], [1.2, 366.0]]
	for i in prof.size() - 1:
		b.tube(Vector3(0, prof[i][1], 0), Vector3(0, prof[i + 1][1], 0), prof[i][0], prof[i + 1][0], n, Color(0.80, 0.78, 0.72, 0.28))
		if b.lod < 2:
			for j in 8:
				var d := Vector3(cos(TAU * j / 8.0), 0, sin(TAU * j / 8.0))
				b.tube(d * (prof[i][0] + 0.4) + Vector3.UP * prof[i][1], d * (prof[i + 1][0] + 0.4) + Vector3.UP * prof[i + 1][1], 0.45, 0.45, 5, LIT)
	b.spire(Vector3(0, 365, 0), 380.5, 0.9, LIT)
	if b.lod < 2:
		b.band(r, 304.0, 3.6, 0.8, LIT)
		b.band(r2, 328.0, 3.2, 0.8, LIT)
		for q: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]:
			var t := Kit.rect(2.6, 2.6, q * 16.6)
			b.wall("solid", t, 306.0, t, 320.0, WHITE)
			b.wall("solid", t, 320.0, Kit.xf(t, 0.05, 0.0, q * 16.6 * 0.95), 328.0, LIT)
	if b.lod == 0:
		b.fins(r, 0.0, 306.0, 6.4, 0.7, 1.0, WHITE)
		b.street(Kit.round_rect(21.9, 21.9, 3.6, 1), 7.0, WHITE)
		for y in range(3, 304, 14):
			b.band(r, y, 0.35, 1.1, WHITE)

static func marina_101(b: Kit) -> void:
	b.style = "blue"
	b.rough = 0.45
	b.metal = 0.3
	if b.lod < 2:
		b.prism("glass", Kit.rect(31, 28, Vector2(0, 2)), 0.0, 16.0, WHITE, ROOF)
		b.street(Kit.rect(31, 28, Vector2(0, 2)))
	var r := Kit.round_rect(20.4, 18.8, 4.2, 1)
	b.up_base = 0.0
	b.wall("glass", r, 0.0, r, 348.0)
	b.cap(r, 348.0, ROOF)
	b.style = "deepblue"
	bays(b, 19.0, 6.5, 2.4, 16.0, 356.0, b.pick(6, 3, 2))
	b.style = "blue"
	var r2 := Kit.xf(r, 0.80)
	b.up_base = 348.0
	b.wall("glass", r2, 348.0, r2, 370.0)
	# Steep hipped crown.
	b.wall("glass", r2, 370.0, Kit.xf(r, 0.10), 402.0)
	b.cap(Kit.xf(r, 0.10), 402.0, LIT)
	b.spire(Vector3(0, 400, 0), 425.0, 1.2, LIT)
	if b.lod < 2:
		b.band(r, 346.0, 3.0, 0.6, LIT)
		b.band(r2, 368.0, 2.6, 0.6, LIT)
		for i in range(0, r.size(), 2):
			b.tube(v3(r[i] * 0.81, 370), v3(r[i] * 0.10, 402), 0.5, 0.4, 5, LIT)
	if b.lod == 0:
		b.fins(r, 16.0, 350.0, 4.0, 0.55, 0.4, WHITE)
		for y in range(56, 346, 58):
			b.band(r, y, 3.2, 0.5, ALU)

static func torch(b: Kit) -> void:
	b.style = "resid"
	b.rough = 0.55
	if b.lod < 2:
		b.prism("glass", Kit.rect(33, 25), 0.0, 15.0, WHITE, ROOF)
		b.street(Kit.rect(33, 25))
	var r := Kit.round_rect(18.4, 18.0, 5.0, b.pick(4, 2, 1))
	b.up_base = 0.0
	b.wall("glass", r, 0.0, r, 318.0)
	b.cap(r, 318.0, ROOF)
	b.style = "blue"
	bays(b, 17.6, 7.6, 3.0, 15.0, 326.0, b.pick(8, 4, 2))
	b.up_base = 318.0
	var d := Kit.ellipse(13.0, 13.0, b.pick(28, 14, 8))
	b.wall("glass", d, 318.0, d, 338.0)
	b.cap(d, 338.0, ROOF)
	if b.lod < 2:
		# Open ring on slanted posts: the flame bowl.
		b.band(r, 316.0, 3.0, 0.7, LIT)
		var o := Kit.ellipse(15.0, 15.0, 28)
		b.band(o, 342.0, 3.2, 0.5, LIT)
		for i in 14:
			var a := Vector2.from_angle(TAU * i / 14.0)
			b.tube(v3(a * 12.6, 328), v3(a * 15.4, 345), 0.5, 0.5, 5, LIT)
	b.spire(Vector3(0, 338, 0), 352.0, 0.9, LIT)
	if b.lod == 0:
		b.fins(r, 15.0, 318.0, 5.0, 0.8, 0.6, WHITE)
		for y in range(18, 316, 11):
			b.band(r, y, 0.4, 1.2, WHITE)

## Two shifted half-ellipses, one taller, on a podium cut like a stone (plan from OSM).
static func almas(b: Kit) -> void:
	b.rough = 0.45
	b.metal = 0.3
	var pod := Kit.pts([-12.8, -62.3, 48.1, -96.7, 29.0, -32.0, 65.4, -20.8, 28.2, -5.3, 25.6, 2.9, 44.0, 30.8, 10.9, 18.7, 0.5, 25.5, -6.2, 60.0, -20.1, 27.5, -26.8, 18.7, -53.7, 39.4, -41.4, 7.6, -45.2, 1.0, -90.0, -7.2, -52.2, -21.4, -49.9, -29.6, -72.7, -60.9, -43.1, -52.0, -22.4, -91.2])
	b.style = "clear"
	b.rough = 0.7
	if b.lod < 2:
		var inner := Kit.xf(pod, 0.62, 0.0, Vector2(-8.9, -10.8) * 0.38)
		b.wall("glass", pod, 0.0, pod, 5.0)
		b.wall("solid", pod, 5.0, inner, 20.0, Color(0.72, 0.70, 0.66, 0.10), 5.0)
		b.cap(inner, 20.0, WHITE)
	var a := Kit.pts([-13.6, -37.8, -24.9, -22.8, -18.7, -16.5, 3.0, -0.8, 9.1, -3.0, 14.0, -6.6, 15.8, -12.4, 15.2, -18.4, 10.4, -25.4, 2.3, -31.7, -4.7, -35.3])
	var c := Kit.pts([-18.7, -16.5, -22.8, -16.5, -27.7, -14.8, -31.1, -10.7, -32.0, -3.4, -29.7, 2.5, -22.8, 9.9, -10.7, 19.4, 3.0, -0.8])
	b.rough = 0.45
	for q: Array in [[a, 326.0], [c, 290.0]]:
		var r: PackedVector2Array = q[0]
		var h: float = q[1]
		b.style = "blue"
		b.up_base = 20.0
		b.wall("glass", r, 0.0, r, h, Color(), 40.0)
		b.cap(r, h, ROOF)
		if b.lod < 2:
			b.band(r, h - 1.0, 5.0, 0.5, LIT)
			for y: float in [92.0, 176.0, 250.0]:
				b.band(r, y, 4.5, 0.35, ALU)
		if b.lod == 0:
			b.fins(r, 20.0, h + 3.0, 4.2, 0.45, 0.3, ALU)
	b.prism("solid", Kit.ellipse(5.5, 5.5, b.pick(18, 10, 5), Vector2(-4, -20)), 326.0, 338.0, LIT, WHITE)
	b.spire(Vector3(-4, 338, -20), 360.0, 1.4, LIT)
