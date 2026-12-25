extends RefCounted
## Building massing and dressing shared by the highway and the city.
## volumes() is pure and cheap, so far proxies and full buildings always agree.

const Kit := preload("res://src/worlds/shared_gen/mesh_kit.gd")

## Look of a district. weights: chance of slab, podium, stepped, cantilever, round, twin.
const DISTRICTS := {
	"core": {"h": Vector2(90, 300), "lot": 46.0, "style": Vector2(0.75, 1.0), "tint": [Color(0.5, 0.62, 0.8), Color(0.35, 0.45, 0.6), Color(0.65, 0.7, 0.8)],
		"neon": [Color(0.05, 0.75, 1), Color(0.55, 0.75, 1), Color(0.35, 0.25, 1)], "strip": "strip_cyan", "forms": [1, 5, 3, 1, 2, 2], "signs": 0.35, "blades": 0.12, "ads": 0.3, "cables": 0.0, "steam": 0.5},
	"market": {"h": Vector2(11, 34), "lot": 17.0, "style": Vector2(0.0, 0.4), "tint": [Color(0.75, 0.5, 0.42), Color(0.6, 0.55, 0.5), Color(0.5, 0.42, 0.5)],
		"neon": [Color(1, 0.08, 0.35), Color(1, 0.35, 0.05), Color(1, 0.75, 0.15), Color(0.1, 1, 0.6)], "strip": "strip_pink", "forms": [6, 2, 1, 2, 0, 0], "signs": 1.0, "blades": 0.75, "ads": 0.12, "cables": 1.0, "steam": 1.0},
	"old": {"h": Vector2(20, 62), "lot": 25.0, "style": Vector2(0.0, 0.2), "tint": [Color(0.7, 0.48, 0.34), Color(0.62, 0.5, 0.4), Color(0.45, 0.36, 0.32)],
		"neon": [Color(1, 0.45, 0.08), Color(0.15, 1, 0.45), Color(1, 0.7, 0.3)], "strip": "strip_amber", "forms": [5, 2, 4, 0, 0, 0], "signs": 0.6, "blades": 0.35, "ads": 0.08, "cables": 0.6, "steam": 1.0},
	"stacks": {"h": Vector2(45, 130), "lot": 52.0, "style": Vector2(0.1, 0.5), "tint": [Color(0.42, 0.45, 0.44), Color(0.5, 0.46, 0.38), Color(0.34, 0.4, 0.42)],
		"neon": [Color(1, 0.6, 0.05), Color(0.05, 0.9, 0.75), Color(1, 0.15, 0.1)], "strip": "strip_mint", "forms": [3, 1, 2, 4, 0, 3], "signs": 0.4, "blades": 0.25, "ads": 0.15, "cables": 0.35, "steam": 1.0},
	"glow": {"h": Vector2(30, 150), "lot": 30.0, "style": Vector2(0.4, 0.9), "tint": [Color(0.55, 0.42, 0.65), Color(0.42, 0.45, 0.65), Color(0.6, 0.5, 0.6)],
		"neon": [Color(1, 0.05, 0.6), Color(0.6, 0.1, 1), Color(0.05, 0.8, 1), Color(1, 0.3, 0.75)], "strip": "strip_violet", "forms": [2, 4, 2, 3, 3, 1], "signs": 0.9, "blades": 0.6, "ads": 0.7, "cables": 0.15, "steam": 0.7},
}

static func center(p: PackedVector2Array) -> Vector2:
	var c := Vector2.ZERO
	for q in p:
		c += q
	return c / p.size()

static func scaled(p: PackedVector2Array, k: float) -> PackedVector2Array:
	var c := center(p)
	var o := PackedVector2Array()
	for q in p:
		o.append(c + (q - c) * k)
	return o

## Extent across the shortest corner diagonal, a stand-in for size.
static func girth(p: PackedVector2Array) -> float:
	var c := center(p)
	var m := INF
	for i in p.size():
		m = minf(m, Geometry2D.get_closest_point_to_segment(c, p[i], p[(i + 1) % p.size()]).distance_to(c))
	return m * 2.0

static func rounded(p: PackedVector2Array, k: float) -> PackedVector2Array:
	var o := PackedVector2Array()
	var n := p.size()
	for i in n:
		var a := p[(i + n - 1) % n]
		var b := p[i]
		var c := p[(i + 1) % n]
		if absf((b - a).normalized().dot((c - b).normalized())) > 0.9:
			o.append(b)
			continue
		var r := minf(k, minf(a.distance_to(b), b.distance_to(c)) * 0.45)
		var s := b + (a - b).normalized() * r
		var e := b + (c - b).normalized() * r
		for q in 4:
			var t := q / 3.0
			o.append(s.lerp(b, t).lerp(b.lerp(e, t), t))
	return o

## [[footprint, y0, y1], ...] above the lot ground. First entry touches the street.
static func volumes(lot: PackedVector2Array, height: float, d: Dictionary, r: RandomNumberGenerator) -> Array:
	var total := 0
	for w in d.forms:
		total += w
	var pick := r.randi() % total
	var form := 0
	while pick >= d.forms[form]:
		pick -= d.forms[form]
		form += 1
	var g := girth(lot)
	var base := lot
	if r.randf() < 0.3:
		base = rounded(lot, minf(3.5, g * 0.2))
	var h := height
	if g < 9.0:
		h = minf(h, 28.0)
		form = 0
	match form:
		1: # Podium and tower
			var p := minf(r.randf_range(9, 22), h * 0.4)
			return [[base, 0.0, p], [scaled(lot, r.randf_range(0.62, 0.8)), p, h]]
		2: # Stepped crown
			var a := h * r.randf_range(0.4, 0.55)
			var b := h * r.randf_range(0.72, 0.85)
			return [[base, 0.0, a], [scaled(lot, 0.8), a, b], [scaled(lot, 0.55), b, h]]
		3: # Overhanging slab on a waist
			var a := minf(r.randf_range(8, 14), h * 0.3)
			var b := lerpf(a, h, 0.6)
			return [[scaled(lot, 0.84), 0.0, a], [base, a, b], [scaled(lot, 0.88), b, h]]
		4: # Round tower
			var p := minf(12.0, h * 0.3)
			return [[lot, 0.0, p], [rounded(scaled(lot, 0.78), g * 0.4), p, h]]
		5: # Twin shafts joined high up
			if h < 40.0 or g < 24.0 or lot.size() != 4:
				return [[base, 0.0, h]]
			var c := center(lot)
			var f := lot[0].lerp(lot[lot.size() - 1], 0.5) - c
			var q := scaled(lot, 0.42)
			var t1 := PackedVector2Array()
			var t2 := PackedVector2Array()
			var m := PackedVector2Array()
			for v in q:
				t1.append(v + f * 0.5)
				t2.append(v - f * 0.5)
				m.append(v * 0.96 + c * 0.04)
			return [[base, 0.0, 10.0], [t1, 10.0, h], [t2, 10.0, h * 0.86], [m, h * 0.6, h * 0.67]]
	return [[base, 0.0, h]]

## Wall i0..i1 of a lot as actually built at street level: [a, b, wall height].
static func street_wall(lot: PackedVector2Array, vols: Array, i0: int, i1: int) -> Array:
	var p: PackedVector2Array = vols[0][0]
	if p.size() == lot.size():
		return [p[i0], p[i1], vols[0][2]]
	var d := (lot[i1] - lot[i0]).normalized() * 3.6 # Rounded corners: keep clear of the curve.
	return [lot[i0] + d, lot[i1] - d, vols[0][2]]

static func is_ccw(p: PackedVector2Array) -> bool:
	var a := 0.0
	for i in p.size():
		a += p[i].cross(p[(i + 1) % p.size()])
	return a > 0.0

## Vertical prism. ground is the y where the street is; walls start below it to hide slopes.
static func prism(k: Kit, p: PackedVector2Array, ground: float, y0: float, y1: float, height: float, style: float, col: Color, soffit := false) -> void:
	var f := k.s("facade")
	var n := p.size()
	var sgn := 1.0 if is_ccw(p) else -1.0
	var u := 0.0
	var lo := y0 - (3.0 if y0 <= 0.01 else 0.0)
	var t2 := Vector2(height, style)
	for i in n:
		var a := p[i]
		var b := p[(i + 1) % n]
		var l := a.distance_to(b)
		if l < 0.05:
			continue
		var nn := Vector3(b.y - a.y, 0, a.x - b.x) / l * sgn
		f.quad(Vector3(a.x, ground + lo, a.y), Vector3(b.x, ground + lo, b.y), Vector3(b.x, ground + y1, b.y), Vector3(a.x, ground + y1, a.y), nn,
			Vector2(u, lo), Vector2(u + l, lo), Vector2(u + l, y1), Vector2(u, y1), t2, col)
		u += l
	_cap(f, p, ground + y1, Vector3.UP, col)
	if soffit:
		_cap(f, p, ground + y0, Vector3.DOWN, col)

static func _cap(f: Kit.Surf, p: PackedVector2Array, y: float, nn: Vector3, col: Color) -> void:
	var i0 := f.v.size()
	for q in p:
		f.vert(Vector3(q.x, y, q.y), nn, q, Vector2(0, -1), col)
	for i in range(1, p.size() - 1):
		f.tri(i0, i0 + i, i0 + i + 1)

static func tint(d: Dictionary, r: RandomNumberGenerator) -> Color:
	var c: Color = d.tint[r.randi() % d.tint.size()]
	return Color(c * r.randf_range(0.75, 1.15), r.randf())

## Full building: masses, crown, roof clutter, edge neon. Returns the volumes.
static func build(k: Kit, lot: PackedVector2Array, ground: float, height: float, d: Dictionary, r: RandomNumberGenerator) -> Array:
	var vols := volumes(lot, height, d, r)
	var style := r.randf_range(d.style.x, d.style.y)
	var col := tint(d, r)
	var neon: Color = d.neon[r.randi() % d.neon.size()]
	var glow := k.s("glow")
	for vi in vols.size():
		var v: Array = vols[vi]
		prism(k, v[0], ground, v[1], v[2], height, style, col, v[1] > 0.0)
	var top: Array = vols[mini(vols.size() - 1, 2)]
	var kind := r.randf()
	# Light along the roof line or up the corners.
	if kind < 0.3:
		_ring(k, vols[0][0] if r.randf() < 0.4 else top[0], ground + (vols[0][2] if r.randf() < 0.4 else top[2]) - 0.5, 0.35, neon, 2.6)
	elif kind < 0.5 and height > 25.0:
		var p: PackedVector2Array = top[0]
		var c := center(p)
		for i in p.size():
			if p.size() > 6 and i % 3 != 0:
				continue
			var o := (p[i] - c).normalized()
			var s := Vector2(-o.y, o.x) * 0.22
			var q := p[i] + o * 0.12
			glow.flat(Vector3(q.x - s.x, ground + top[1], q.y - s.y), Vector3(q.x + s.x, ground + top[1], q.y + s.y), Vector3(q.x + s.x, ground + top[2], q.y + s.y), Vector3(q.x - s.x, ground + top[2], q.y - s.y), Vector3(o.x, 0, o.y), Vector2(2.2, 0), neon)
	elif kind < 0.62 and height > 40.0:
		var y := ground + float(top[1]) + 8.0
		while y < ground + top[2]:
			_ring(k, top[0], y, 0.22, neon, 1.6)
			y += r.randf_range(14, 26)
	# Roof clutter.
	var prop := k.s("prop")
	var tp: PackedVector2Array = top[0]
	var tc := center(tp)
	var ty: float = ground + top[2]
	var tg := girth(tp)
	for i in r.randi_range(1, 4):
		var q := tc + (tp[r.randi() % tp.size()] - tc) * r.randf_range(0.1, 0.6)
		var hs := Vector3(r.randf_range(0.8, 2.6), r.randf_range(0.6, 2.2), r.randf_range(0.8, 2.6))
		if hs.x + absf(q.x - tc.x) < tg * 0.6:
			prop.box(Vector3(q.x, ty + hs.y, q.y), Vector3(hs.x, 0, 0), Vector3(0, hs.y, 0), Vector3(0, 0, hs.z), Vector2(0.7, 0.2), Color(0.12, 0.13, 0.15))
	if height > 55.0 and r.randf() < 0.65:
		var h := height * r.randf_range(0.08, 0.2)
		prop.strut(Vector3(tc.x, ty, tc.y), Vector3(tc.x, ty + h, tc.y), 0.6, Vector2(0.5, 0.6), Color(0.2, 0.2, 0.22))
		glow.box(Vector3(tc.x, ty + h, tc.y), Vector3(0.45, 0, 0), Vector3(0, 0.45, 0), Vector3(0, 0, 0.45), Vector2(9, 2), Color(1, 0.05, 0.03, r.randf()))
	return vols

## Same masses, no dressing, pulled in slightly so it hides inside the real one.
static func proxy(k: Kit, lot: PackedVector2Array, ground: float, height: float, d: Dictionary, r: RandomNumberGenerator) -> void:
	var vols := volumes(lot, height, d, r)
	var style := r.randf_range(d.style.x, d.style.y)
	var col := tint(d, r)
	for v in vols:
		if v[2] - v[1] > 8.0:
			var p: PackedVector2Array = v[0]
			if p.size() > 8:
				var q := PackedVector2Array()
				for i in range(0, p.size(), 2):
					q.append(p[i])
				p = q
			prism(k, scaled(p, 1.0 - 1.4 / maxf(girth(p), 4.0)), ground, v[1], v[2] - 0.7, height, style, col)

static func _ring(k: Kit, p: PackedVector2Array, y: float, h: float, col: Color, e: float) -> void:
	var g := k.s("glow")
	var c := center(p)
	var n := p.size()
	for i in n:
		var a := p[i]
		var b := p[(i + 1) % n]
		var nn := Vector2(b.y - a.y, a.x - b.x).normalized()
		if nn.dot((a + b) * 0.5 - c) < 0.0:
			nn = -nn
		a += nn * 0.1
		b += nn * 0.1
		g.flat(Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), Vector3(b.x, y + h, b.y), Vector3(a.x, y + h, a.y), Vector3(nn.x, 0, nn.y), Vector2(e, 0), col)

static func neon(d: Dictionary, r: RandomNumberGenerator) -> Color:
	var c: Color = d.neon[r.randi() % d.neon.size()]
	return Color(c, r.randf())

## Street-level dressing for one wall from a to b (n points at the street): shop signs, awnings,
## hanging blades, and at most one big billboard. The facade shader draws the shop windows.
static func dress_wall(k: Kit, a: Vector2, b: Vector2, n: Vector2, ground: float, h: float, d: Dictionary, r: RandomNumberGenerator, density := 1.0) -> void:
	var len := a.distance_to(b)
	if len < 5.0:
		return
	var dir := (b - a) / len
	var n3 := Vector3(n.x, 0, n.y)
	var d3 := Vector3(dir.x, 0, dir.y)
	var prop := k.s("prop")
	var glow := k.s("glow")
	var x := r.randf_range(0.8, 2.0)
	while x < len - 4.0:
		var w := minf(r.randf_range(4.5, 9.0), len - x - 0.6)
		var m := a + dir * (x + w * 0.5)
		var o := Vector3(m.x, ground, m.y)
		x += w + r.randf_range(0.4, 2.5)
		if r.randf() > d.signs * density:
			continue
		var col := neon(d, r)
		var sh := w * 0.25
		k.panel("sign", o + n3 * 0.22 + Vector3(0, 3.5 + sh * 0.5, 0), n3, w * 0.92, sh * 0.92, Kit.shop(r.randi() % 28), col, 2.6, 1.0 if r.randf() < 0.07 else 0.0)
		if r.randf() < 0.45: # Awning
			var y := Vector3(0, 3.35, 0)
			var c := Color(col * 0.25 + Color(0.03, 0.03, 0.03), 1)
			prop.flat(o - d3 * w * 0.46 + y, o + d3 * w * 0.46 + y, o + d3 * w * 0.46 + n3 * 1.7 + y * 0.84, o - d3 * w * 0.46 + n3 * 1.7 + y * 0.84, Vector3.UP, Vector2(0.8, 0), c)
			prop.flat(o - d3 * w * 0.46 + y * 0.99, o + d3 * w * 0.46 + y * 0.99, o + d3 * w * 0.46 + n3 * 1.7 + y * 0.83, o - d3 * w * 0.46 + n3 * 1.7 + y * 0.83, Vector3.DOWN, Vector2(0.8, 0), c)
		elif r.randf() < 0.4: # Vending machine
			var c := neon(d, r)
			var q := o + d3 * w * 0.3 + n3 * 0.45 + Vector3(0, 0.95, 0)
			prop.box(q, d3 * 0.5, Vector3(0, 0.95, 0), n3 * 0.38, Vector2(0.4, 0.3), Color(c * 0.3, 1))
			glow.flat(q + n3 * 0.39 - d3 * 0.42 - Vector3(0, 0.2, 0), q + n3 * 0.39 + d3 * 0.42 - Vector3(0, 0.2, 0), q + n3 * 0.39 + d3 * 0.42 + Vector3(0, 0.8, 0), q + n3 * 0.39 - d3 * 0.42 + Vector3(0, 0.8, 0), n3, Vector2(1.6, 0), c.lerp(Color.WHITE, 0.5))
	# Blades: signs that stick out over the pavement, read from the driving seat.
	x = r.randf_range(1.0, 6.0)
	while x < len and h > 11.0:
		if r.randf() < d.blades * density:
			var bh := minf(r.randf_range(4.5, 9.5), h - 6.5)
			var bw := bh * 0.25
			var y := ground + r.randf_range(5.2, maxf(5.3, minf(h - bh, 20.0))) + bh * 0.5
			var m := a + dir * x
			var o := Vector3(m.x, y, m.y) + n3 * (0.35 + bw * 0.5)
			var rr := Kit.blade(r.randi() % 16)
			var col := neon(d, r)
			var dying := 1.0 if r.randf() < 0.08 else 0.0
			k.panel("sign", o + d3 * 0.13, d3, bw, bh, rr, col, 2.8, dying)
			k.panel("sign", o - d3 * 0.13, -d3, bw, bh, rr, col, 2.8, dying)
			prop.box(o, n3 * (bw * 0.5 + 0.06), Vector3(0, bh * 0.5 + 0.06, 0), d3 * 0.12, Vector2(0.5, 0.4), Color(0.03, 0.03, 0.035), true)
		x += r.randf_range(6, 12)
	# Pipes, ducts and air conditioners.
	for i in int(len * (0.12 if h > 60.0 else 0.22)):
		var m := a + dir * r.randf() * len
		var y := ground + r.randf_range(4.5, minf(h - 1.0, 26.0))
		prop.box(Vector3(m.x, y, m.y) + n3 * 0.3, d3 * 0.45, Vector3(0, 0.33, 0), n3 * 0.3, Vector2(0.6, 0.4), Color(0.2, 0.21, 0.22), true)
	if r.randf() < 0.4:
		var m := a + dir * (0.4 if r.randf() < 0.5 else len - 0.4)
		prop.strut(Vector3(m.x, ground, m.y) + n3 * 0.18, Vector3(m.x, ground + h * 0.95, m.y) + n3 * 0.18, 0.3, Vector2(0.5, 0.5), Color(0.14, 0.13, 0.12))
	if len > 13.0 and h > 24.0 and r.randf() < d.ads * density:
		var s := minf(minf(len * 0.8, h * 0.45), r.randf_range(9, 22))
		var m := (a + b) * 0.5
		var y := ground + r.randf_range(11.0 + s * 0.5, maxf(11.1 + s * 0.5, minf(h - s * 0.55, 42.0)))
		big_screen(k, Vector3(m.x, y, m.y) + n3 * 0.5, n3, s, s, r)

## Large framed screen: a static ad or the live music spectrum.
static func big_screen(k: Kit, o: Vector3, n: Vector3, w: float, h: float, r: RandomNumberGenerator) -> void:
	var x := Vector3.UP.cross(n).normalized()
	k.s("prop").box(o - n * 0.28, x * (w * 0.5 + 0.3), Vector3(0, h * 0.5 + 0.3, 0), n * 0.22, Vector2(0.5, 0.5), Color(0.04, 0.04, 0.05), true)
	if r.randf() < 0.4:
		k.panel("screen", o, n, w, h, Rect2(0, 0, 1, 1), Color(1, 1, 1, r.randf()))
	else:
		k.panel("sign", o, n, w, h, Kit.ad(r.randi() % 8), Color(1, 1, 1, r.randf()), 1.5)
