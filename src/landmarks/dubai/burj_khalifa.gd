extends RefCounted
## Burj Khalifa: hexagonal core, three wings 120 degrees apart, 27 setbacks climbing in a spiral, telescoping steel spire.
## Module spacing, wing bearings and setback heights come from the OSM building parts.
const Kit := preload("res://src/landmarks/dubai/dubai_kit.gd")
const C := Vector2(0.7, -2.4)
const DIRS := [96.0, 216.0, 336.0]                      ## South, north-west, east-north-east (clockwise from east).
const TIP := [62.0, 52.5, 43.5, 34.5, 25.5, 14.5]       ## Nose distance from the core for each module.
const HALF := [9.0, 10.7, 11.9, 13.2, 14.0, 10.2]
const TOPS := [[35, 130, 235, 360, 520, 625], [70, 160, 270, 405, 580, 645], [35, 105, 200, 315, 460, 605]]
const MECH := [[70, 78], [155, 163], [288, 297], [398, 407], [500, 509], [572, 579]]
const STEEL := Color(0.80, 0.83, 0.86, 0.0)
const DARK := Color(0.40, 0.43, 0.46, 0.0)

## The far skins fold the fins into a wider bright mullion.
static func skin(b: Kit) -> String: return "khalifa" if b.lod == 0 else "khalifa_far"

## Wing end in plan: flat flanks, round shoulders and a projecting nose.
static func nose(b: Kit, inner: float, tip: float, w: float, ang: float) -> PackedVector2Array:
	var half := PackedVector2Array()
	var sh := b.pick(4, 2, 1)
	var ns := b.pick(7, 3, 1)
	half.append(Vector2(inner, w))
	var r := w * 0.36
	for i in sh + 1:
		var a := PI * 0.5 * (1.0 - float(i) / sh)
		half.append(Vector2(tip - 5.2 - r + cos(a) * r, w - r + sin(a) * r))
	var nw := w * 0.56
	for i in ns + 1:
		var a := PI * 0.5 * (1.0 - float(i) / ns)
		half.append(Vector2(tip - 4.0 + cos(a) * 4.0, sin(a) * nw))
	var o := PackedVector2Array()
	for p in half:
		o.append(p)
	for i in range(half.size() - 2, -1, -1):
		o.append(Vector2(half[i].x, -half[i].y))
	return Kit.xf(o, 1.0, deg_to_rad(ang), C)

static func tier(b: Kit, r: PackedVector2Array, y0: float, y1: float, terrace: float) -> void:
	b.style = skin(b)
	b.up_base = terrace
	# Glass between plant floors, louvres on them. Hidden lower walls stop at the neighbour's roof.
	var y := y0
	for m: Array in MECH:
		if m[1] <= y or m[0] >= y1 - 4.0:
			continue
		if b.lod < 2:
			b.wall("glass", r, y, r, m[0])
			b.style = "louvre"
			var g := Kit.grow(r, 0.25)
			b.wall("glass", g, m[0], g, m[1])
			b.style = skin(b)
			y = m[1]
	b.wall("glass", r, y, r, y1)
	b.cap(r, y1 - 0.2, Color(0.52, 0.53, 0.54, 0.02))
	if b.lod < 2:
		# Glazed parapet that carries the fins past the roof, lit from the terrace below.
		b.band(r, y1 - 0.6, 3.6, 0.35, Color(0.80, 0.83, 0.87, 0.22))
	if b.lod == 0:
		b.fins(r, y0, y1 + 4.5, 1.9, 0.55, 0.16, STEEL)
		for m: Array in MECH:
			if m[0] > y0 and m[1] < y1:
				b.band(r, m[0] - 0.5, 0.6, 0.8, STEEL)
				b.band(r, m[1], 0.6, 0.8, STEEL)
		# Shallow sun-shade lines every ten floors.
		var s := y0 + 36.0
		while s < y1 - 10.0:
			b.band(r, s, 0.3, 0.6, STEEL)
			s += 36.0

static func build(b: Kit) -> void:
	b.rough = 0.35
	b.metal = 0.7
	for w in 3:
		var tops: Array = TOPS[w]
		for k in 6:
			var inner: float = 0.0 if k == 5 else TIP[k + 1] - 13.0
			var r := nose(b, inner, TIP[k], HALF[k], DIRS[w])
			var under: float = 0.0 if k == 0 else tops[k - 1]
			# Shoulders are visible beside the lower tier, so walls start a little below its roof.
			tier(b, r, maxf(under - 1.0, 0.0) if k > 0 else 0.0, tops[k], under)
			if k > 0 and HALF[k] > HALF[k - 1]:
				# The wider upper module shows as a return on both flanks all the way down.
				b.up_base = -1000.0
				b.wall("glass", r, 0.0, r, under)
	# Shallow bays between the wings close the hexagon.
	for q: Array in [[276.0, 545.0], [36.0, 560.0], [156.0, 580.0]]:
		var r := nose(b, 0.0, 18.6, 13.0, q[0])
		tier(b, r, 0.0, q[1], 0.0)
		b.up_base = -1000.0
	# Above the last lobes the core steps in, one side at a time.
	b.style = skin(b)
	for q: Array in [[276.0, 660.0, 12.4, 8.2, 545.0], [36.0, 680.0, 11.8, 8.0, 560.0], [156.0, 700.0, 11.2, 7.8, 580.0]]:
		var r := nose(b, 0.0, q[2], q[3], q[0])
		b.up_base = q[4]
		b.wall("glass", r, q[4], r, q[1])
		b.cap(r, q[1], STEEL)
		if b.lod == 0:
			b.fins(r, q[4], q[1] + 2.0, 1.6, 0.4, 0.14, STEEL)
		if b.lod < 2:
			b.band(r, q[1] - 0.5, 2.2, 0.3, Color(0.82, 0.85, 0.9, 0.25))
	var n := b.pick(20, 10, 6)
	var lit := Color(0.86, 0.90, 0.96, 0.26)
	b.rough = 0.25
	b.metal = 0.85
	var r710 := Kit.ellipse(7.4, 7.4, n, C)
	b.wall("solid", r710, 640.0, Kit.xf(r710, 0.93, 0.0, C * 0.07), 710.0, Color(0.80, 0.84, 0.9, 0.16))
	b.cap(Kit.xf(r710, 0.93, 0.0, C * 0.07), 710.0, STEEL)
	if b.lod == 0:
		b.fins(r710, 640.0, 709.0, 1.5, 0.35, 0.2, STEEL, 0.94)
		for y in range(650, 712, 10):
			b.band(r710, y, 0.5, 0.35, lit)
	for q: Array in [[Vector2(0.2, -2.0), 720.0, 2.9], [Vector2(1.8, 1.6), 740.0, 2.7], [Vector2(-2.2, 1.1), 760.0, 2.6]]:
		var p: Vector2 = C + q[0]
		var e := Kit.ellipse(q[2], q[2], b.pick(14, 8, 4), p)
		b.wall("solid", e, 700.0, e, q[1], lit)
		b.cap(e, q[1], STEEL)
		if b.lod == 0:
			for y in range(712, int(q[1]), 8):
				b.band(e, y, 0.4, 0.2, STEEL)
	var c3 := Vector3(C.x, 0, C.y)
	b.tube(c3 + Vector3.UP * 705, c3 + Vector3.UP * 772, 2.1, 1.7, b.pick(14, 8, 4), lit)
	b.tube(c3 + Vector3.UP * 772, c3 + Vector3.UP * 800, 1.2, 0.9, b.pick(12, 6, 3), lit)
	b.tube(c3 + Vector3.UP * 800, c3 + Vector3.UP * 828, 0.75, 0.25, b.pick(10, 6, 3), lit)
	b.beacon(c3 + Vector3.UP * 828, 2.4)
	b.glow(c3 + Vector3.UP * 770, 2.2, Color(0.85, 0.92, 1.0))
	b.glow(c3 + Vector3.UP * 712, 3.0, Color(0.85, 0.92, 1.0))
	for w in 3:
		for k in [1, 3, 5]:
			var d: Vector2 = Vector2.from_angle(deg_to_rad(DIRS[w])) * (TIP[k] - 1.0) + C
			b.beacon(Vector3(d.x, TOPS[w][k] + 4.0, d.y), 1.2)
	if b.lod == 2:
		return
	# Podium: three round pavilions in the crooks, and entrance canopies.
	b.rough = 0.5
	b.metal = 0.1
	b.up_base = -1000.0
	b.style = "clear"
	for a: float in [276.0, 36.0, 156.0]:
		var p := Vector2.from_angle(deg_to_rad(a)) * 27.0 + C
		var e := Kit.ellipse(11.0, 14.5, n + 4, Vector2.ZERO)
		e = Kit.xf(e, 1.0, deg_to_rad(a), p)
		b.wall("glass", e, 0.0, e, 13.5)
		b.prism("solid", Kit.grow(e, 1.6), 13.5, 15.0, STEEL, Color(0.7, 0.7, 0.7, 0.0))
		b.band(e, 6.5, 0.6, 0.6, STEEL)
		b.street(e, 6.0, STEEL)
	for w in 3:
		var r := nose(b, 20.0, 74.0, 12.5, DIRS[w])
		b.wall("glass", r, 0.0, r, 9.0)
		b.prism("solid", Kit.grow(r, 1.2), 9.0, 10.2, Color(0.82, 0.80, 0.76, 0.05), Color(0.62, 0.58, 0.52, 0.0))
