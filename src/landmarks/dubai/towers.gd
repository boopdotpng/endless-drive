extends RefCounted
## Sheikh Zayed Road, DIFC, Downtown and Business Bay towers.
const Kit := preload("res://src/landmarks/dubai/dubai_kit.gd")
const IDS := ["emirates_office", "emirates_hotel", "marquis", "address", "index", "rose", "gevora", "blue_tower", "dusit", "the_tower", "trade_centre", "one_zaabeel", "address_sky_view"]
const ALU := Color(0.78, 0.79, 0.80, 0.0)
const ALU_LIT := Color(0.84, 0.86, 0.88, 0.22)
const CONC := Color(0.76, 0.73, 0.68, 0.06)
const WHITE := Color(0.90, 0.90, 0.88, 0.10)
const GOLD := Color(0.86, 0.66, 0.34, 0.16)
const ROOF := Color(0.45, 0.45, 0.45, 0.0)

static func has_id(id: String) -> bool: return id in IDS

static func build(id: String, b: Kit) -> void:
	match id:
		"emirates_office": emirates(b, Vector2(-90.5, 16.4), Vector2(-61.5, -29.0), Vector2(-36.6, 18.7), 57.0, 246.0, 305.0, "silver")
		"emirates_hotel": emirates(b, Vector2(90.7, -17.7), Vector2(64.0, 29.1), Vector2(36.7, -17.3), 48.0, 206.0, 258.0, "silver")
		"marquis": marquis(b)
		"address": address(b)
		"index": index(b)
		"rose": rose(b)
		"gevora": gevora(b)
		"blue_tower": blue_tower(b)
		"dusit": dusit(b)
		"the_tower": the_tower(b)
		"trade_centre": trade_centre(b)
		"one_zaabeel": one_zaabeel(b)
		"address_sky_view": address_sky_view(b)

static func v3(p: Vector2, y: float) -> Vector3: return Vector3(p.x, y, p.y)

## Triangular tower: a and c hold the low edge, t is the tall corner under the mast.
static func emirates(b: Kit, a: Vector2, c: Vector2, t: Vector2, leg: float, low: float, high: float, st: String) -> void:
	b.style = st
	b.rough = 0.35
	b.metal = 0.7
	var tri := PackedVector2Array([a, c, t])
	var mid := (a + c + t) / 3.0
	# Base: a wing along the low edge, the tall corner, and a glass drum between them.
	if b.lod < 2:
		var k := 0.19
		var strip := PackedVector2Array([a, c, c.lerp(t, k), a.lerp(t, k)])
		var tip := PackedVector2Array([t, t.lerp(a, 0.22), t.lerp(c, 0.22)])
		b.street(strip, 8.0, ALU)
		b.wall("glass", strip, 0.0, strip, leg)
		b.wall("glass", tip, 0.0, tip, leg)
		var drum := Kit.ellipse(13.4, 13.4, b.pick(32, 14, 8), mid)
		b.style = "clear"
		b.wall("glass", drum, 0.0, drum, leg)
		if b.lod == 0:
			for y in range(9, int(leg), 9):
				b.band(drum, y, 0.7, 0.5, ALU)
		b.style = st
		b.cap(tri, leg, ALU_LIT, false)
		b.wall("glass", tri, leg, tri, low)
	else:
		b.wall("glass", tri, 0.0, tri, low)
	# Raking roof.
	var gc := b._glass_col()
	for e: Array in [[a, t, low, high], [c, t, low, high]]:
		var o: Vector2 = (e[0] + e[1]) * 0.5 - mid
		b.flat("glass", v3(e[0], low), v3(e[1], low), v3(e[1], e[3]), v3(e[0], e[2] + 0.02), v3(o, 0), gc)
	b.flat("solid", v3(a, low), v3(c, low), v3(t, high), v3(t, high), Vector3.UP, ALU)
	if b.lod < 2:
		# Thick roof edge, lit, and a vertical slot down the low face.
		var w := 0.9
		b.tube(v3(a, low), v3(t, high), w, w, 6, ALU_LIT)
		b.tube(v3(c, low), v3(t, high), w, w, 6, ALU_LIT)
		b.tube(v3(a, low), v3(c, low), w, w, 6, ALU_LIT)
		var out := ((a + c) * 0.5 - mid).normalized()
		var s0 := a.lerp(c, 0.22) + out * 0.7
		var s1 := a.lerp(c, 0.78) + out * 0.7
		b.style = "slate"
		b.flat("glass", v3(s0, leg), v3(s1, leg), v3(s1, low - 12.0), v3(s0, low - 12.0), v3(out, 0), b._glass_col())
		b.style = st
		for p: Vector2 in [a, c, t]:
			var n := (p - mid).normalized()
			var top := high if p == t else low
			b.fin(p - n * 0.3, p - n * 0.3, n, Vector2(-n.y, n.x) * 0.7, 0.0, top, 0.9, 0.9, ALU)
	if b.lod == 0:
		var y := leg
		while y < low:
			b.band(tri, y, 0.5, 0.35, ALU)
			y += 23.4
	# Mast: two legs joining above the corner.
	var m := t.lerp(mid, 0.10)
	var side := (a - c).normalized() * 1.7
	var apex := v3(m, high + (b.height - high) * 0.55)
	b.tube(v3(m + side, high - 14.0), apex, 0.9, 0.6, b.pick(8, 5, 3), ALU_LIT)
	b.tube(v3(m - side, high - 14.0), apex, 0.9, 0.6, b.pick(8, 5, 3), ALU_LIT)
	b.tube(apex, v3(m, b.height), 0.7, 0.12, b.pick(8, 5, 3), ALU_LIT)
	b.beacon(v3(m, b.height))
	b.beacon(v3(a, low + 1.0), 1.0)
	b.beacon(v3(c, low + 1.0), 1.0)

static func axis_scale(r: PackedVector2Array, c: Vector2, ang: float, sl: float, sw: float) -> PackedVector2Array:
	var o := PackedVector2Array()
	for p in r:
		var q := (p - c).rotated(-ang)
		o.append(Vector2(q.x * sl, q.y * sw).rotated(ang) + c)
	return o

static func centroid(r: PackedVector2Array) -> Vector2:
	var s := Vector2.ZERO
	for p in r:
		s += p
	return s / r.size()

## Pair modelled on the date palm: a lens plan with notched ends, ribs that split into leaves, a pointed crown.
static func marquis(b: Kit) -> void:
	var one := Kit.pts([-32.2, 57.6, -27.0, 57.9, -21.0, 62.0, -24.7, 55.5, -22.2, 48.5, -20.6, 40.6, -19.9, 30.9, -21.3, 22.1, -23.5, 15.9, -27.7, 9.2, -32.7, 12.2, -36.7, 14.2, -39.7, 20.9, -42.0, 28.7, -43.5, 38.2, -42.9, 47.1, -41.2, 53.4, -37.6, 60.5])
	var two := Kit.pts([57.0, -42.4, 55.7, -47.5, 57.7, -54.5, 49.7, -56.0, 42.3, -56.2, 34.2, -55.2, 24.8, -52.8, 16.8, -48.8, 11.6, -44.7, 3.1, -34.6, 3.6, -32.4, 1.5, -26.3, 9.2, -24.1, 16.6, -23.3, 24.8, -23.6, 34.3, -25.2, 42.6, -28.6, 49.4, -31.6, 55.1, -34.6, 61.5, -38.3])
	var pod := Kit.pts([6.5, -38.6, 3.1, -34.6, -35.1, 11.8, -36.7, 14.2, -39.7, 20.9, -42.0, 28.7, -43.5, 38.2, -42.9, 47.1, -41.2, 53.4, -37.6, 60.5, -21.0, 62.0, -8.3, 53.2, 42.6, -8.6, 61.5, -38.3, 57.7, -54.5, 42.3, -56.2, 24.8, -52.8, 11.6, -44.7])
	b.style = "marriott"
	b.rough = 0.5
	if b.lod < 2:
		b.prism("glass", pod, 0.0, 34.0, WHITE, ROOF)
		b.band(pod, 34.0, 2.0, 0.5, WHITE)
		b.street(pod, 8.0)
	for q: Array in [[one, 92.0], [two, 165.0]]:
		var r: PackedVector2Array = q[0]
		var ang := deg_to_rad(q[1])
		var c := centroid(r)
		var body := r if b.lod < 2 else Kit.xf(Kit.round_rect(22.0 if q[1] < 100.0 else 25.0, 11.5, 11.0, 1), 1.0, ang, c)
		b.up_base = 36.0
		b.wall("glass", body, 0.0, body, 282.0)
		b.cap(body, 282.0, ROOF)
		var prev := body
		# Leaves: every tier pulls in towards the point.
		for s: Array in [[282.0, 304.0, 0.80, 0.86], [304.0, 320.0, 0.58, 0.70], [320.0, 332.0, 0.34, 0.50]]:
			var g := axis_scale(body, c, ang, s[2], s[3])
			var g2 := axis_scale(body, c, ang, s[2] * 0.90, s[3] * 0.90)
			b.up_base = s[0]
			b.wall("glass", g, s[0] - 2.0, g2, s[1])
			b.cap(g2, s[1], ALU_LIT)
			prev = g2
		if b.lod < 2:
			b.band(body, 280.5, 3.0, 0.5, ALU_LIT)
			# Split ribs, pointed at each change of tier.
			for f: Array in Kit.along(body, b.pick(7, 14, 20)):
				var p: Vector2 = f[0]
				var n: Vector2 = f[1]
				var t := Vector2(-n.y, n.x) * 0.45
				b.fin(p, p, n, t, 30.0, 288.0 + 14.0 * absf((p - c).normalized().dot(Vector2.from_angle(ang + PI * 0.5))), 1.1, 0.5, WHITE)
				if b.lod == 0:
					for y in range(36, 260, 56):
						# A leaf: two raking blades meeting at the next rib.
						var side := Vector2(-n.y, n.x) * 3.4
						for sg: float in [-1.0, 1.0]:
							b.tube(v3(p + n * 0.6, y), v3(p + side * sg + n * 0.6, y + 26.0), 0.35, 0.25, 4, WHITE)
		b.spire(v3(c, 330.0), 355.0, 1.3, ALU_LIT)

static func address(b: Kit) -> void:
	var r := Kit.pts([15.2, -39.2, 13.1, -40.4, 10.3, -40.0, 4.2, -35.8, -3.0, -28.5, -9.6, -21.2, -14.3, -15.2, -17.6, -6.6, -21.3, 10.4, -24.1, 19.4, -23.1, 26.5, -19.2, 32.6, -13.5, 37.1, -5.2, 39.9, 1.1, 39.5, 7.6, 35.0, 14.5, 24.4, 20.1, 12.8, 22.7, 2.2, 23.2, -7.3, 22.4, -14.4, 20.2, -24.1, 18.1, -32.5])
	var pod := Kit.pts([-103.5, -63.0, -96.4, -86.9, -77.1, -101.4, -60.7, -100.0, -40.8, -88.2, -8.7, -75.7, 12.1, -60.0, 29.8, -36.0, 38.6, -19.4, 40.2, -3.4, 35.8, 17.8, 26.0, 33.5, 8.7, 46.0, -5.3, 46.1, -16.4, 41.9, -63.6, -7.6, -86.1, -31.0, -100.4, -53.2])
	if b.lod == 2:
		var q := PackedVector2Array()
		for i in range(0, r.size(), 3):
			q.append(r[i])
		r = q
	var c := centroid(r)
	var ang := deg_to_rad(104.0)
	b.style = "beige"
	b.rough = 0.6
	if b.lod < 2:
		b.prism("glass", pod, 0.0, 18.0, CONC, Color(0.62, 0.56, 0.47, 0.03))
		b.band(pod, 17.5, 1.6, 0.8, CONC)
		b.street(pod, 7.0, CONC)
	# Shoulders step in along the long axis until only the curved spine is left.
	var t := [[0.0, 152.0, 1.0, 1.0], [152.0, 188.0, 0.90, 0.97], [188.0, 216.0, 0.78, 0.92], [216.0, 240.0, 0.64, 0.86], [240.0, 260.0, 0.48, 0.78], [260.0, 276.0, 0.32, 0.68]]
	for s: Array in t:
		var g := axis_scale(r, c, ang, s[2], s[3])
		b.up_base = 18.0 if s[1] < 250.0 else 240.0
		b.wall("glass", g, maxf(s[0] - 1.0, 0.0), g, s[1])
		b.cap(g, s[1], ROOF)
		if b.lod < 2:
			b.band(g, s[1] - 1.0, 2.2, 0.7, Color(0.90, 0.76, 0.56, 0.40))
			b.fins(g, s[0], s[1] + 5.0, b.pick(5, 12, 20), 1.0, 0.6, CONC)
		if b.lod == 0:
			var y: float = s[0] + 28.0
			while y < s[1] - 6.0:
				b.band(g, y, 0.7, 1.2, CONC)
				y += 28.0
	# Crown: two curved blades that lean together under the mast.
	var d := Vector2.from_angle(ang)
	for sg: float in [-1.0, 1.0]:
		var prev := v3(c + d * 33.0 * sg, 218.0)
		var n := b.pick(8, 4, 2)
		for i in range(1, n + 1):
			var k := float(i) / n
			var p := v3(c + d * 33.0 * sg * cos(k * PI * 0.5), 218.0 + 76.0 * pow(sin(k * PI * 0.5), 1.25))
			b.tube(prev, p, 1.5, 1.3, b.pick(10, 5, 3), Color(0.98, 0.84, 0.62, 0.66))
			prev = p
	b.spire(v3(c, 274.0), 302.0, 1.2, ALU_LIT)

## Slab along east-west between four tapering concrete fins, with raking legs at both ends and a gap at the sky lobby.
static func index(b: Kit) -> void:
	b.style = "index"
	b.rough = 0.85
	var c := Vector2(3.1, 3.3)
	var ends := Kit.rect(50.0, 11.4, c)
	var core := Kit.rect(38.3, 12.4, c)
	if b.lod == 2:
		b.wall("glass", ends, 10.0, ends, 300.0)
	else:
		b.wall("glass", ends, 14.0, ends, 124.0)
		b.style = "clear"
		b.wall("glass", Kit.grow(ends, -3.0), 124.0, Kit.grow(ends, -3.0), 134.0)
		b.style = "index"
		b.cap(ends, 124.0, CONC)
		b.cap(ends, 134.0, CONC, false)
		b.wall("glass", ends, 134.0, ends, 300.0)
		b.style = "clear"
		b.wall("glass", Kit.grow(ends, -4.0), 0.0, Kit.grow(ends, -4.0), 14.0)
		b.cap(ends, 14.0, CONC, false)
	b.style = "index"
	b.cap(ends, 300.0, ROOF)
	b.wall("glass", core, 300.0, core, 318.0)
	b.cap(core, 318.0, ROOF)
	for x: float in [-36.9, -9.2, 17.1, 43.2]:
		var r0 := Kit.rect(1.7, 21.0, Vector2(x, 0.0))
		var r1 := Kit.rect(1.7, 14.8, Vector2(x, 3.3))
		b.wall("solid", r0, 0.0, r1, 326.0, CONC)
		b.cap(r1, 326.0, CONC)
		b.glow(Vector3(x, 326, 3.3), 0.8, Color(1.0, 0.9, 0.7))
	for z: float in [-6.5, 13.5]:
		b.wall("solid", Kit.rect(6.6, 1.5, Vector2(-53.4, z)), 0.0, Kit.rect(0.6, 1.5, Vector2(-47.4, z)), 299.0, CONC)
		b.wall("solid", Kit.rect(6.6, 1.5, Vector2(59.6, z)), 0.0, Kit.rect(0.6, 1.5, Vector2(53.7, z)), 299.0, CONC)
	if b.lod == 0:
		# Sun shades on the south side, bay by bay.
		b.rough = 0.4
		b.metal = 0.5
		for y in range(16, 298, 4):
			if y > 120 and y < 136:
				continue
			for q: Array in [[-46.0, -38.8], [-35.0, -11.0], [-7.4, 15.3], [18.9, 41.4], [45.0, 52.5]]:
				b.box(Vector3((q[0] + q[1]) * 0.5, y, 15.3), Vector3((q[1] - q[0]) * 0.5, 0.10, 0.65), ALU)
		b.metal = 0.0
	for x: float in [-36.9, 43.2]:
		b.beacon(Vector3(x, 327, 3.3), 1.3)

static func rose(b: Kit) -> void:
	b.style = "teal"
	b.rough = 0.4
	b.metal = 0.5
	var n := b.pick(4, 2, 1)
	var hz := 12.0
	var ring := Kit.round_rect(13.0, hz, 2.6, n)
	b.up_base = 0.0
	b.wall("glass", ring, 0.0, ring, 236.0)
	# Upper third: the road face curves back to a slim blade.
	var steps := b.pick(16, 7, 3)
	var prev := ring
	var py := 236.0
	for i in range(1, steps + 1):
		var k := float(i) / steps
		var s := sqrt(maxf(1.0 - pow(k * 0.95, 2.4), 0.0))
		var r := PackedVector2Array()
		for p in ring:
			r.append(Vector2(p.x * lerpf(1.0, 0.55, k * k), -hz + (p.y + hz) * lerpf(0.16, 1.0, s)))
		var y := 236.0 + 72.0 * k
		b.up_base = 236.0
		b.wall("glass", prev, py, r, y)
		prev = r
		py = y
	b.cap(prev, py, ALU)
	if b.lod < 2:
		for x: float in [-13.4, 13.4]:
			b.fin(Vector2(x, 0), Vector2(x * 0.98, 0), Vector2(signf(x), 0), Vector2(0, 1.4), 0.0, 262.0, 0.8, 0.8, ALU_LIT)
		for y: float in [30.0, 118.0, 206.0]:
			b.band(ring, y, 3.0, 0.4, ALU)
	if b.lod == 0:
		b.fins(ring, 0.0, 236.0, 4.4, 0.5, 0.25, ALU)
		b.street(ring)
	var p := Vector3(0, py, -10.0)
	b.tube(p, p + Vector3.UP * 9, 2.0, 1.2, b.pick(10, 6, 3), ALU_LIT)
	var globe := p + Vector3.UP * 11.5
	var g := b.pick(8, 4, 2)
	for i in g:
		var a0 := -PI * 0.5 + PI * i / g
		var a1 := -PI * 0.5 + PI * (i + 1) / g
		b.tube(globe + Vector3.UP * sin(a0) * 2.8, globe + Vector3.UP * sin(a1) * 2.8, cos(a0) * 2.8, cos(a1) * 2.8, b.pick(12, 7, 4), Color(0.8, 0.95, 0.9, 0.35))
	b.tube(globe, Vector3(0, 333, -10.0), 0.5, 0.1, b.pick(6, 5, 3), ALU_LIT)
	b.beacon(Vector3(0, 333, -10.0))

static func gevora(b: Kit) -> void:
	b.style = "gold"
	b.rough = 0.35
	b.metal = 0.75
	var s := b.pick(3, 2, 1)
	var r := Kit.round_rect(15.8, 15.8, 1.6, s)
	b.up_base = 0.0
	b.wall("glass", r, 0.0, r, 284.0)
	b.cap(r, 284.0, GOLD)
	var r2 := Kit.round_rect(13.4, 13.4, 1.4, s)
	b.up_base = 284.0
	b.wall("glass", r2, 284.0, r2, 308.0)
	b.cap(r2, 308.0, GOLD)
	var r3 := Kit.round_rect(11.2, 11.2, 0.8, s)
	b.wall("solid", r3, 308.0, r3, 314.0, GOLD)
	# Gold pyramid with ribs.
	b.wall("solid", r3, 314.0, Kit.xf(r3, 0.04), 350.0, Color(0.88, 0.68, 0.32, 0.30))
	b.spire(Vector3(0, 349, 0), 356.0, 0.5, GOLD)
	if b.lod < 2:
		for q: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]:
			b.tube(v3(q * 11.0, 314.0), v3(q * 0.4, 351.0), 0.55, 0.3, 5, Color(0.95, 0.76, 0.40, 0.42))
			# Corner turrets with their own caps.
			var t := Kit.rect(2.2, 2.2, q * 13.6)
			b.wall("solid", t, 284.0, t, 296.0, GOLD)
			b.wall("solid", t, 296.0, Kit.xf(t, 0.05, 0, q * 13.6 * 0.95), 304.0, GOLD)
		for y: float in [26.0, 98.0, 170.0, 242.0, 282.0, 306.0]:
			b.band(r if y < 300.0 else r2, y, 2.4, 0.5, GOLD)
		# A broad central rib on every face.
		for i in 4:
			var n := Vector2.from_angle(i * PI * 0.5)
			var tt := Vector2(-n.y, n.x)
			for o: float in [-4.6, 4.6]:
				b.fin(n * 15.8 + tt * o, n * 15.8 + tt * o, n, tt * 0.5, 0.0, 292.0, 1.2, 1.2, GOLD)
	if b.lod == 0:
		b.fins(r, 6.0, 284.0, 2.6, 0.4, 0.22, GOLD)
		b.street(r, 8.0, GOLD)

## Flat towards the desert, round towards the road, with a raked glass sail on the roof.
static func blue_tower(b: Kit) -> void:
	b.style = "deepblue"
	b.rough = 0.35
	b.metal = 0.6
	var n := b.pick(18, 9, 4)
	var r := PackedVector2Array([Vector2(-35.3, 13.9), Vector2(-35.3, -13.9)])
	for i in n + 1:
		var a := -PI * 0.5 + PI * i / n
		r.append(Vector2(21.4 + cos(a) * 13.9, sin(a) * 13.9))
	b.up_base = 0.0
	b.wall("glass", r, 0.0, r, 268.0)
	b.cap(r, 268.0, ROOF)
	# Roof sail: full height at the flat end, falling in a curve to the round nose.
	var m := b.pick(14, 7, 3)
	b.up_base = 268.0
	for sg: float in [-1.0, 1.0]:
		for i in m:
			var x0 := -35.3 + 56.0 * i / m
			var x1 := -35.3 + 56.0 * (i + 1) / m
			var h0 := 268.0 + 36.0 * sqrt(maxf(1.0 - pow(float(i) / m, 2.0), 0.0))
			var h1 := 268.0 + 36.0 * sqrt(maxf(1.0 - pow(float(i + 1) / m, 2.0), 0.0))
			b.flat("glass", Vector3(x0, 268, 13.9 * sg), Vector3(x1, 268, 13.9 * sg), Vector3(x1, h1, 13.9 * sg), Vector3(x0, h0, 13.9 * sg), Vector3(0, 0, sg), b._glass_col())
			if sg > 0.0:
				b.flat("solid", Vector3(x0, h0, -13.9), Vector3(x0, h0, 13.9), Vector3(x1, h1, 13.9), Vector3(x1, h1, -13.9), Vector3.UP, ALU)
			if b.lod < 2:
				b.tube(Vector3(x0, h0, 14.1 * sg), Vector3(x1, h1, 14.1 * sg), 0.6, 0.6, 5, Color(0.5, 0.72, 1.0, 0.75))
	b.flat("glass", Vector3(-35.3, 268, -13.9), Vector3(-35.3, 268, 13.9), Vector3(-35.3, 304, 13.9), Vector3(-35.3, 304, -13.9), Vector3.LEFT, b._glass_col())
	if b.lod < 2:
		for y: float in [18.0, 96.0, 180.0, 264.0]:
			b.band(r, y, 2.2, 0.5, ALU_LIT)
		for z: float in [-13.9, 13.9]:
			b.fin(Vector2(-35.0, z), Vector2(-35.0, z), Vector2(-1, 0), Vector2(0, 0.8), 0.0, 306.0, 1.0, 1.0, ALU_LIT)
	if b.lod == 0:
		b.fins(r, 0.0, 268.0, 5.0, 0.4, 0.2, ALU)
		b.street(r)
	b.spire(Vector3(-32, 302, 0), 317.0, 0.8, ALU_LIT)

## Two hands pressed together: slabs that lean in over an open gate, meet, and part again at the fingertips.
static func dusit(b: Kit) -> void:
	b.style = "deepblue"
	b.rough = 0.5
	b.metal = 0.3
	b.up_base = 0.0
	var half := [[24.0, 0.0], [24.0, 64.0], [23.0, 96.0], [20.6, 118.0], [16.5, 134.0], [11.0, 145.0], [5.0, 152.0], [2.6, 153.0]]
	if b.lod == 2:
		half = [[24.0, 0.0], [23.4, 90.0], [16.5, 134.0], [2.6, 153.0]]
	for sg: float in [-1.0, 1.0]:
		var e := PackedVector2Array()
		for p: Array in half:
			e.append(Vector2(p[0] * sg, p[1]))
		# Inner edge: cleft at the top, joint, then the tapering gate.
		e.append_array([Vector2(1.6 * sg, 141.0), Vector2(0.5 * sg, 128.0), Vector2(0.5 * sg, 47.0), Vector2(3.2 * sg, 34.0), Vector2(9.5 * sg, 0.0)])
		b.slab("glass", e, -17.0, 17.0, "glass", WHITE)
	b.box(Vector3(0, 88, 0), Vector3(0.8, 40, 15.6), Color(0.30, 0.34, 0.38, 0.0))
	if b.lod < 2:
		for sg: float in [-1.0, 1.0]:
			for z: float in [-17.2, 17.2]:
				# White edges follow the outline and the gate.
				for i in half.size() - 1:
					b.tube(Vector3(half[i][0] * sg, half[i][1], z), Vector3(half[i + 1][0] * sg, half[i + 1][1], z), 0.55, 0.55, 5, ALU_LIT)
				b.tube(Vector3(9.5 * sg, 0, z), Vector3(3.2 * sg, 34, z), 0.6, 0.6, 5, ALU_LIT)
				b.tube(Vector3(3.2 * sg, 34, z), Vector3(0.5 * sg, 47, z), 0.6, 0.6, 5, ALU_LIT)
				b.tube(Vector3(2.6 * sg, 153, z), Vector3(0.6 * sg, 128, z), 0.45, 0.45, 5, ALU_LIT)
				# Finger joints.
				for x: float in [6.5, 12.5, 18.5]:
					b.box(Vector3(x * sg, 88.0 - x * 0.9, z), Vector3(0.18, 46.0 - x * 0.6, 0.25), ALU)
		b.style = "clear"
		b.prism("glass", Kit.rect(9.0, 13.0), 0.0, 9.0, WHITE, ROOF)
	b.beacon(Vector3(3, 154, 0))
	b.beacon(Vector3(-3, 154, 0))

## Granite and green glass: a square shaft whose faces end in steep gables under a small pyramid.
static func the_tower(b: Kit) -> void:
	b.style = "granite"
	b.rough = 0.6
	b.metal = 0.1
	var g := Color(0.56, 0.57, 0.56, 0.10)
	var r := Kit.round_rect(14.4, 14.0, 2.4, 1)
	b.up_base = 0.0
	b.wall("glass", r, 0.0, r, 178.0)
	b.cap(r, 178.0, ROOF)
	var steps := [[178.0, 196.0, 0.84], [196.0, 210.0, 0.64], [210.0, 219.0, 0.44]]
	for s: Array in steps:
		var q := Kit.xf(r, s[2])
		b.up_base = s[0]
		b.wall("glass", q, s[0], q, s[1])
		b.cap(q, s[1], g)
		if b.lod < 2:
			b.band(q, s[1] - 1.0, 1.8, 0.3, ALU_LIT)
	b.wall("solid", Kit.xf(r, 0.44), 219.0, Kit.xf(r, 0.03), 231.0, Color(0.72, 0.78, 0.76, 0.35))
	b.spire(Vector3(0, 230, 0), 243.0, 0.6, ALU_LIT)
	for i in 4:
		var n := Vector2.from_angle(i * PI * 0.5)
		var t := Vector2(-n.y, n.x)
		# Projecting bay with a gable, repeated smaller on each step.
		for s: Array in [[0.0, 178.0, 198.0, 8.6, 1.0], [178.0, 196.0, 210.0, 6.4, 0.84], [196.0, 210.0, 221.0, 4.2, 0.64]]:
			var d: float = 14.2 * s[4]
			var bay := PackedVector2Array([n * (d - 3.0) + t * s[3], n * (d + 1.6) + t * s[3], n * (d + 1.6) - t * s[3], n * (d - 3.0) - t * s[3]])
			b.up_base = s[0]
			b.wall("glass", bay, s[0], bay, s[1])
			var o := n * (d + 1.6)
			b.flat("glass", v3(o + t * s[3], s[1]), v3(o - t * s[3], s[1]), v3(o, s[2]), v3(o, s[2]), v3(n, 0), b._glass_col())
			for sg: float in [-1.0, 1.0]:
				b.flat("solid", v3(o + t * s[3] * sg, s[1]), v3(o, s[2]), v3(n * (d - 6.0), s[2]), v3(n * (d - 6.0) + t * s[3] * sg, s[1]), v3(t * sg, 0.6), g)
				if b.lod < 2:
					b.tube(v3(o + t * s[3] * sg, s[1]), v3(o, s[2]), 0.4, 0.4, 5, ALU_LIT)
	if b.lod == 0:
		b.fins(r, 0.0, 178.0, 2.9, 0.4, 0.5, g)
		b.street(Kit.rect(16.2, 16.0), 7.0, g)
		for y in range(20, 178, 20):
			b.band(r, y, 0.8, 0.5, g)

## 1979: 39 floors behind a deep precast lattice, with a blank crown and a radio mast.
static func trade_centre(b: Kit) -> void:
	b.style = "lattice"
	b.rough = 0.85
	var w := Color(0.84, 0.80, 0.71, 0.10)
	var core := Kit.rect(17.5, 17.5)
	var outer := Kit.rect(19.5, 19.5)
	b.up_base = 0.0
	if b.lod == 2:
		b.wall("glass", outer, 0.0, outer, 137.0)
	else:
		b.wall("glass", core, 0.0, core, 137.0)
		var sp := b.pick(17, 9, 4)
		for i in 4:
			var n := Vector2.from_angle(i * PI * 0.5)
			var t := Vector2(-n.y, n.x)
			for j in sp:
				var x := -18.6 + 37.2 * j / (sp - 1)
				var p := n * 17.5 + t * x
				b.fin(p, p, n, t * 0.28, 12.0, 137.0, 2.0, 2.0, w)
				# Arched foot: ribs gather into pairs over the entrance level.
				if j % 2 == 0:
					b.fin(p, p, n, t * 0.6, 0.0, 12.0, 2.0, 2.0, w)
		var fl := 0
		while fl < 34:
			var y := 12.0 + fl * 3.7
			b.band(Kit.rect(17.5, 17.5), y, 0.7 if fl % 2 == 0 else 0.45, 1.5, w)
			fl += b.pick(1, 3, 10)
	b.wall("solid", outer, 137.0, outer, 149.0, w)
	b.cap(outer, 149.0, w)
	if b.lod < 2:
		b.cap(outer, 137.0, w, false)
		b.band(outer, 146.0, 1.2, 0.4, Color(0.9, 0.86, 0.78, 0.3))
	b.prism("solid", Kit.rect(8, 8), 149.0, 155.0, w, ROOF)
	b.tube(Vector3(0, 155, 0), Vector3(0, 184, 0), 0.9, 0.2, b.pick(8, 5, 3), Color(0.85, 0.3, 0.22, 0.1))
	b.beacon(Vector3(0, 184, 0))

## One Za'abeel: twin asymmetric glass-and-fin towers joined 100 m up by "The Link", a 230 m cantilevered sky-bridge
## spanning above Trade Center Bridge with a 67 m dramatic cantilever to the north-west.
static func one_zaabeel(b: Kit) -> void:
	b.style = "zaabeel"
	b.rough = 0.28
	b.metal = 0.78
	var champ := Color(0.92, 0.86, 0.74, 0.26)
	var champ_lit := Color(1.0, 0.88, 0.64, 0.78)
	var fin_col := Color(0.90, 0.89, 0.86, 0.18)
	var pool_col := Color(0.28, 0.82, 0.86, 0.66)
	# Exact OSM tower footprints slightly grown (+1.4 m) to envelope any baked mass cleanly while keeping the road span open.
	var t_west := Kit.grow(Kit.pts([-41.8, 21.3, -19.9, -7.7, -64.4, -40.8, -86.3, -11.8]), 1.4)
	var t_east := Kit.grow(Kit.pts([74.5, 30.9, 29.1, -0.9, 45.0, -23.4, 90.4, 8.5]), 1.4)
	var cw := centroid(t_west)
	var ce := centroid(t_east)
	for q: Array in [[t_west, 306.0, cw], [t_east, 236.0, ce]]:
		var r: PackedVector2Array = q[0]
		var h: float = q[1]
		var c: Vector2 = q[2]
		b.style = "zaabeel"
		b.up_base = 0.0
		b.wall("glass", r, 0.0, r, h - 8.0)
		b.style = "louvre"
		b.up_base = h - 10.0
		b.wall("glass", Kit.grow(r, -0.8), h - 8.0, Kit.grow(r, -0.8), h)
		b.cap(Kit.grow(r, -0.8), h, ROOF)
		# Crisp sculpted champagne-gold parapet crown frame.
		b.band(r, h - 8.2, 1.4, 0.7, champ)
		b.band(r, h - 1.2, 1.8, 0.55, champ_lit)
		if b.lod < 2:
			# Mechanical break bands & vertical sculptural architectural fins catching desert sunset light.
			for y: float in [96.0, 124.0, 186.0]:
				if y < h - 18.0:
					b.band(r, y, 2.2, 0.5, champ)
			# Bold chamfered corner fins.
			for p in r:
				var n := (p - c).normalized()
				var t := Vector2(-n.y, n.x) * 0.65
				b.fin(p, p, n, t, 0.0, h + 1.5, 1.15, 1.15, fin_col)
			if b.lod == 0:
				b.fins(r, 8.0, h - 8.0, 3.4, 0.65, 0.22, fin_col)
				b.street(r, 9.0, fin_col)
		b.beacon(v3(c, h + 3.0), 1.6)
	# "The Link": iconic cantilevered sky-bridge spanning y = 100..122 m along the exact SE->NW axis.
	var link_dir := Vector2(-117.3, -87.0).normalized()
	var link_side := Vector2(-link_dir.y, link_dir.x)
	var p_se := Vector2(67.4, 41.0)
	var p_nw := Vector2(-96.0, -79.2)
	var link_len := p_se.distance_to(p_nw)
	var hw := 12.2
	var link_ring := PackedVector2Array([
		p_se - link_side * hw, p_se + link_side * hw,
		p_nw + link_side * hw, p_nw - link_side * hw
	])
	var y0 := 100.0
	var y1 := 121.0
	# Soffit deck with dramatic warm-champagne underside lighting for drivers passing underneath.
	b.rough = 0.24
	b.metal = 0.82
	b.prism("solid", link_ring, y0 - 1.6, y0 + 0.6, champ, champ)
	b.cap(link_ring, y0 - 1.6, champ, false)
	b.band(link_ring, y0 - 1.5, 0.75, 0.45, champ_lit)
	# Panoramic glazed body of The Link.
	b.style = "clear"
	b.up_base = y0
	b.wall("glass", Kit.grow(link_ring, -0.5), y0 + 0.6, Kit.grow(link_ring, -0.5), y1)
	# Crown slab + glowing rooftop infinity pool deck over the cantilevered sky-bridge.
	b.prism("solid", link_ring, y1, y1 + 1.8, champ, ROOF)
	b.band(link_ring, y1 + 0.6, 0.85, 0.5, champ_lit)
	var pool := PackedVector2Array([
		p_se.lerp(p_nw, 0.18) - link_side * 5.6, p_se.lerp(p_nw, 0.18) + link_side * 5.6,
		p_se.lerp(p_nw, 0.92) + link_side * 5.6, p_se.lerp(p_nw, 0.92) - link_side * 5.6
	])
	b.cap(pool, y1 + 1.95, pool_col)
	# Exposed champagne-gold diagrid structural truss along both sides of The Link + illuminated underside ribs.
	if b.lod < 2:
		var bays := b.pick(14, 8, 4)
		var r_diag := 0.58 if b.lod == 0 else 0.75
		for sg: float in [-1.0, 1.0]:
			var off := link_side * (hw + 0.35) * sg
			# Top and bottom longitudinal chords.
			b.tube(v3(p_se + off, y0), v3(p_nw + off, y0), 0.75, 0.75, 5, champ)
			b.tube(v3(p_se + off, y1 + 0.8), v3(p_nw + off, y1 + 0.8), 0.75, 0.75, 5, champ)
			for i in bays:
				var a := p_se.lerp(p_nw, float(i) / bays) + off
				var c := p_se.lerp(p_nw, float(i + 1) / bays) + off
				var mid := a.lerp(c, 0.5)
				b.tube(v3(a, y0), v3(mid, y1 + 0.8), r_diag, r_diag, 4, champ)
				b.tube(v3(mid, y1 + 0.8), v3(c, y0), r_diag, r_diag, 4, champ)
		# Luminous soffit ribs under the cantilevered belly.
		for i in range(1, bays):
			var q := p_se.lerp(p_nw, float(i) / bays)
			b.tube(v3(q - link_side * (hw - 0.8), y0 - 1.7), v3(q + link_side * (hw - 0.8), y0 - 1.7), 0.32, 0.32, 4, champ_lit)
		# Glowing panoramic cantilever prow frame at the NW end.
		var prow := p_nw + link_dir * 0.4
		b.tube(v3(prow - link_side * hw, y0), v3(prow - link_side * hw, y1 + 1.2), 0.7, 0.7, 5, champ_lit)
		b.tube(v3(prow + link_side * hw, y0), v3(prow + link_side * hw, y1 + 1.2), 0.7, 0.7, 5, champ_lit)
		b.tube(v3(prow - link_side * hw, y1 + 1.2), v3(prow + link_side * hw, y1 + 1.2), 0.7, 0.7, 5, champ_lit)
		b.tube(v3(prow - link_side * hw, y0), v3(prow + link_side * hw, y0), 0.7, 0.7, 5, champ_lit)
	b.glow(v3(p_nw, y1 + 2.5), 2.0, Color(1.0, 0.88, 0.62))
	b.beacon(v3(p_nw, y1 + 3.2), 1.3)

## Address Sky View: twin curved luxury towers near Burj Khalifa joined at 200 m by a cantilevered
## three-storey Sky Bridge & glowing infinity pool overhang.
static func address_sky_view(b: Kit) -> void:
	b.rough = 0.30
	b.metal = 0.68
	var ang := deg_to_rad(-34.5)
	var axis := Vector2.from_angle(ang)
	var perp := Vector2(-axis.y, axis.x)
	var trim := Color(0.92, 0.90, 0.86, 0.26)
	var lit := Color(1.0, 0.88, 0.66, 0.78)
	var pool := Color(0.24, 0.86, 0.90, 0.70)
	var n := b.pick(36, 18, 10)
	# Twin elliptical/lens towers (SW 265 m, NE 237 m) enveloping the exact OSM footprints.
	var t1_c := Vector2(-34.3, 24.3)
	var t2_c := Vector2(40.1, -30.7)
	var t1 := Kit.xf(Kit.ellipse(34.2, 16.6, n), 1.0, ang, t1_c)
	var t2 := Kit.xf(Kit.ellipse(33.2, 15.0, n), 1.0, ang, t2_c)
	for q: Array in [[t1, t1_c, 265.0, 224.0], [t2, t2_c, 237.0, 220.0]]:
		var r: PackedVector2Array = q[0]
		var c: Vector2 = q[1]
		var h: float = q[2]
		var shoulder: float = q[3]
		b.style = "skyview"
		b.up_base = 0.0
		b.wall("glass", r, 0.0, r, shoulder, Color(), 45.0)
		b.cap(r, shoulder, ROOF)
		# Sculpted stepped upper tiers curving cleanly above the sky bridge.
		var prev_y := shoulder
		for step_k: Array in [[0.84, 0.92, 0.42], [0.64, 0.82, 0.74], [0.42, 0.68, 1.0]]:
			var y_next: float = lerpf(shoulder, h, step_k[2])
			var g := axis_scale(r, c, ang, step_k[0], step_k[1])
			b.up_base = prev_y
			b.wall("glass", g, prev_y - 0.5, g, y_next, Color(), 45.0)
			b.cap(g, y_next, ROOF)
			if b.lod < 2:
				b.band(g, y_next - 0.8, 1.3, 0.45, lit if step_k[2] > 0.9 else trim)
			prev_y = y_next
		if b.lod < 2:
			b.band(r, shoulder - 1.2, 2.0, 0.65, lit)
			for y in range(28, int(shoulder) - 10, 32):
				b.band(r, float(y), 1.1, 0.55, trim)
			if b.lod == 0:
				b.fins(r, 10.0, shoulder, 4.6, 0.55, 0.24, trim)
				b.street(r, 8.0, trim)
		b.beacon(v3(c, h + 2.5), 1.5)
	# Sweeping 3-storey cantilevered Sky Bridge (y = 195..220 m) spanning both towers + dramatic NE prow overhang.
	var br_c := Vector2(18.0, -14.2)
	var bridge := Kit.xf(Kit.ellipse(76.0, 14.8, b.pick(40, 20, 10)), 1.0, ang, br_c)
	var by0 := 196.0
	var by1 := 219.0
	b.prism("solid", bridge, by0 - 1.5, by0 + 1.2, trim, trim, 45.0)
	b.cap(bridge, by0 - 1.5, trim, false)
	b.band(bridge, by0 - 1.3, 0.9, 0.6, lit)
	b.style = "clear"
	b.up_base = by0
	b.wall("glass", Kit.grow(bridge, -1.0), by0 + 1.2, Kit.grow(bridge, -1.0), by1, Color(), 45.0)
	b.prism("solid", bridge, by1, by1 + 1.8, trim, ROOF, 45.0)
	b.band(bridge, by1 + 0.6, 0.95, 0.65, lit)
	if b.lod < 2:
		b.band(bridge, (by0 + by1) * 0.5, 1.0, 0.45, trim)
	# Glowing aquamarine infinity pool deck along the dramatic cantilevered NE prow & middle bridge deck.
	var pool_ring := Kit.xf(Kit.ellipse(42.0, 7.6, b.pick(28, 14, 8)), 1.0, ang, br_c + axis * 24.0)
	b.cap(pool_ring, by1 + 1.95, pool)
	var prow_pt := br_c + axis * 74.0
	b.glow(v3(prow_pt, by1 + 2.4), 2.2, Color(0.55, 0.95, 1.0))
	b.glow(v3(br_c, by0 - 2.0), 2.6, Color(1.0, 0.88, 0.64))
	# Sculpted low podium linking the tower bases off the main roadway.
	if b.lod < 2:
		var pod := Kit.xf(Kit.round_rect(54.0, 17.5, 8.0, b.pick(4, 2, 1)), 1.0, ang, Vector2(2.0, -2.5))
		b.style = "skyview"
		b.up_base = 0.0
		b.prism("glass", pod, 0.0, 18.0, trim, ROOF)
		b.band(pod, 17.2, 1.4, 0.6, lit)
