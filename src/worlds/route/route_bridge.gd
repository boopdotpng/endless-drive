class_name RouteBridge
## Bridges under the road ribbon: open-spandrel concrete arches, steel girders and plain piers.
## Every piece is placed from the station it hangs under, so chunks can build their own share.

const CONC := Color(0.62, 0.54, 0.43, 0.85)
const RUST := Color(0.21, 0.11, 0.07, 0.7)
const BENT := 4                ## Stations between bents (12 m).

static func build(d: RouteData, k: RouteRoad.Chunk, br: Dictionary, a: int, b: int, m: RouteMesh, glow: RouteMesh) -> void:
	var i0 := maxi(int(br.a), a)
	var i1 := mini(int(br.b), b)
	var style: String = br.style
	var near := glow != null
	var hw := d.half + 0.55
	var deep := 3.2 if style == "girder" else 1.1
	var frame := func(i: int) -> Array:
		var r := d.right(i)
		return [d.rel(i, k.ox, k.oz), r, RouteRoad.up_of(d.tangent(i), r), d.tangent(i)]
	# Deck slab, edge beams and parapets.
	for i in range(i0, i1):
		var p: Array = frame.call(i)
		var q: Array = frame.call(i + 1)
		var ring := func(e: Array, x0: float, x1: float, y0: float, y1: float) -> Array:
			var o: Vector3 = e[0]
			return [o + e[1] * x0 + e[2] * y0, o + e[1] * x1 + e[2] * y0, o + e[1] * x1 + e[2] * y1, o + e[1] * x0 + e[2] * y1]
		m.hull(ring.call(p, -hw, hw, -0.55, -0.03), ring.call(q, -hw, hw, -0.55, -0.03), CONC, i == i0 or i == i1 - 1)
		for side: float in [-1.0, 1.0]:
			var c0 := side * hw - 0.02
			var g := side * (hw - 1.5)
			m.hull(ring.call(p, g - 0.35, g + 0.35, -deep, -0.5), ring.call(q, g - 0.35, g + 0.35, -deep, -0.5), RUST if style == "girder" else CONC, false)
			m.hull(ring.call(p, c0 - 0.22, c0 + 0.22, -0.6, 0.28), ring.call(q, c0 - 0.22, c0 + 0.22, -0.6, 0.28), CONC, false)
			m.hull(ring.call(p, c0 - 0.17, c0 + 0.17, 0.82, 1.02), ring.call(q, c0 - 0.17, c0 + 0.17, 0.82, 1.02), CONC, false)
			var e0: Vector3 = p[0] + p[1] * c0
			var e1: Vector3 = q[0] + q[1] * c0
			if near:
				RouteRoad.wall(k, p[0] + p[1] * (c0 - side * 0.22), q[0] + q[1] * (c0 - side * 0.22), -0.3, 1.0)
				# Balusters: slim posts with open windows between them.
				for n in 5:
					var t := n / 5.0
					var w := 0.16 if n > 0 else 0.3
					m.post(e0.lerp(e1, t) + p[2] * 0.27, 0.57, p[1] * 0.11, p[3] * w * 0.5, CONC)
				# A thin light line under the lip of the deck.
				var out: float = side * (hw + 0.2)
				glow.beam(p[0] + p[1] * out - p[2] * 0.5, q[0] + q[1] * out - q[2] * 0.5, p[1] * 0.04, p[2] * 0.05, Color(RouteRoad.TEAL, 0.8), false)
			if (i - int(br.a)) % BENT == 0:
				m.post(e0 - p[2] * 0.5, 1.7, p[1] * 0.3, p[3] * 0.35, CONC)
	var ground: Array = br.ground
	var first := int(br.a)
	var last := int(br.b)
	# Abutments.
	for e: int in [first, last]:
		if e >= i0 and e <= i1 and (e < i1 or e == last):
			var f: Array = frame.call(e)
			var dirv: Vector3 = f[3] * (-1.0 if e == first else 1.0)
			var c: Vector3 = f[0] + dirv * 1.2 - f[2] * 0.12
			m.post(c - Vector3.UP * 8.0, 7.9, _flat(f[1]) * (hw + 0.1), _flat(f[3]) * 2.2, CONC)
	if style == "girder":
		return
	var arch_a := last + 1
	var arch_b := first - 1
	var mid := 0
	var half := 0
	if style == "arch":
		mid = first + int(br.arch_mid)
		half = int(br.arch_span / d.step * 0.5)
		arch_a = mid - half
		arch_b = mid + half
	if style == "arch":
		m.wash = Vector2(0.3, 0.6)         # floodlit at night
	for i in range(i0, i1):
		var f: Array = frame.call(i)
		var deck: Vector3 = f[0] - f[2] * (deep - 0.05)
		var r := _flat(f[1])
		var t := _flat(f[3])
		var gy: float = ground[i - first]
		if i >= arch_a and i < arch_b:
			# Two parabolic ribs, thick at the springing and slim at the crown.
			var f2: Array = frame.call(i + 1)
			var u0 := float(i - mid) / half
			var u1 := float(i + 1 - mid) / half
			var rise: float = br.rise
			var y0: float = deck.y - 0.9 - rise * u0 * u0
			var y1: float = f2[0].y - deep - 0.85 - rise * u1 * u1
			for side: float in [-1.0, 1.0]:
				var ra := []
				var rb := []
				for q in 2:
					var o: Vector3 = f[0] if q == 0 else f2[0]
					var rr := _flat(f[1] if q == 0 else f2[1])
					var yy := y0 if q == 0 else y1
					var uu := absf(u0 if q == 0 else u1)
					var th := 0.8 + 0.75 * uu
					var cc := Vector3(o.x, yy, o.z) + rr * side * (2.7 + uu * 0.5)
					var ring := [cc - rr * 0.7 - Vector3.UP * th, cc + rr * 0.7 - Vector3.UP * th, cc + rr * 0.7 + Vector3.UP * th, cc - rr * 0.7 + Vector3.UP * th]
					if q == 0: ra = ring
					else: rb = ring
				m.wash = Vector2(0.85, 1.0)
				m.hull(ra, rb, CONC, false)
				m.wash = Vector2(0.3, 0.6)
				if near:
					glow.beam((ra[3] if side < 0 else ra[2]) + Vector3.UP * 0.05, (rb[3] if side < 0 else rb[2]) + Vector3.UP * 0.05, r * 0.09, Vector3.UP * 0.07, Color(RouteRoad.PINK, 0.9), false)
			if (i - mid) % BENT == 0 and deck.y - y0 > 2.6:
				_bent(m, deck, r, t, y0 + 0.5, 0.42, 2.7 + absf(u0) * 0.5)
		if br.get("buttress", false) and (i == arch_a or i == arch_b):
			# Tall tapered towers that take the thrust of the arch.
			_tower(m, f, r, t, gy - 20.0, hw)
		elif i == arch_a or i == arch_b:
			_tower(m, f, r, t, gy - 14.0, hw - 0.9)
		elif (i < arch_a or i > arch_b) and (i - first) % (BENT if style == "arch" else BENT * 2) == 0 and i > first + 2 and i < last - 2:
			if absi(i - arch_a) > 2 and absi(i - arch_b) > 2 and deck.y - gy > 1.0:
				_bent(m, deck, r, t, gy - 6.0, 0.42 + (deck.y - gy) * 0.007, 2.9)
	m.wash = Vector2.ZERO

static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z).normalized()

## A pair of columns with a cap beam and cross struts.
static func _bent(m: RouteMesh, top: Vector3, r: Vector3, t: Vector3, bottom: float, w: float, x: float) -> void:
	var h := top.y - bottom
	m.post(Vector3(top.x, top.y - 0.75, top.z), 0.8, r * (x + 1.0), t * (w + 0.1), CONC)
	for side: float in [-1.0, 1.0]:
		var c := Vector3(top.x, bottom, top.z) + r * side * x
		m.post(c, h, r * w, t * w, CONC)
	var y := top.y - 11.0
	while y > bottom + 6.0:
		m.post(Vector3(top.x, y, top.z), 0.9, r * x, t * w * 0.8, CONC)
		y -= 11.0

static func _tower(m: RouteMesh, f: Array, r: Vector3, t: Vector3, bottom: float, hw: float) -> void:
	var o: Vector3 = f[0]
	var h: float = o.y - 0.6 - bottom
	for side: float in [-1.0, 1.0]:
		var ring := func(y: float, wx: float, wt: float, out: float) -> Array:
			var c := Vector3(o.x, y, o.z) + r * side * out
			return [c - r * wx + t * wt, c + r * wx + t * wt, c + r * wx - t * wt, c - r * wx - t * wt]
		var lo: Array = ring.call(bottom, 1.7, 2.2 + h * 0.035, hw - 1.4 + h * 0.012)
		var hi: Array = ring.call(o.y - 0.6, 1.3, 1.9, hw - 0.9)
		m.hull(lo, hi, CONC, true)
	# Web walls between the legs, leaving tall openings.
	var y := o.y - 2.6
	while y > bottom + 3.0:
		m.post(Vector3(o.x, y, o.z), 2.0, r * (hw - 1.6), t * 1.1, CONC)
		y -= 13.0
	# Rounded bay on the deck beside each tower.
	for side: float in [-1.0, 1.0]:
		m.post(o + f[1] * side * (hw + 0.35) - Vector3.UP * 1.6, 2.75, r * 0.55, t * 1.9, CONC)
