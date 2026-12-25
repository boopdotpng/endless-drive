extends RefCounted
## Financial district and the waterfront hall. Front is -Z.
const M := preload("res://src/landmarks/sf/sf_mesh.gd")
const WHITE := Color(0.90, 0.885, 0.84)
const WARM := Color(1.0, 0.74, 0.42)
const FACES: Array[Vector3] = [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)]

static func pyramid(m: M) -> void:
	var half := func(y: float) -> float: return 27.2 * (1.0 - y / 262.0)
	m.tint = Color(0.5, 0.48, 0.44)
	m.flood = Vector2(0.5, 0.4)
	m.prism(M.rect(40, 40), -2.0 - m.drop, 12.0, "lobby")
	m.tint = WHITE
	if m.lod < 2:
		for d in FACES:
			var r := Vector3(-d.z, 0, d.x)
			var a: float = half.call(0.0) - 0.8
			var b: float = half.call(12.0) - 0.8
			for i in 6:
				var x := lerpf(-1.0, 1.0, (i + 0.5) / 6.0)
				for sg: float in [-1.0, 1.0]:
					m.bar(d * a + r * x * a - Vector3.UP * 2.0, d * b + r * (x + sg / 6.0) * b + Vector3.UP * 12.0, 1.4, "stone")
	var w: float = half.call(12.0) * 2
	m.cap(M.rect(w, w), 12.0, "stone", false)
	var cuts := [12.0, 15.0, 70.0, 130.0, 204.0]
	for i in 4:
		var a: float = half.call(cuts[i]) * 2
		var b: float = half.call(cuts[i + 1]) * 2
		m.flood = Vector2(0.46 - 0.08 * i, 0.38 - 0.08 * i)
		m.taper(a, a, cuts[i], b, b, cuts[i + 1], "stone" if i == 0 else "pyramid")
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var a: float = half.call(15.0)
			var b: float = half.call(204.0)
			m.frustum(M.rect(2.4, 2.4, sx * (a - 1.15), sz * (a - 1.15)), 15.0, M.rect(1.5, 1.5, sx * (b - 0.7), sz * (b - 0.7)), 204.0, "stone")
	for sg: float in [-1.0, 1.0]:     # Lift shaft and smoke tower climb straight out of the slope.
		m.prism(M.rect(6.2, 9.0, 0, sg * 9.2), 122.0, 211.0, "stone", "")
		m.gable(0, sg * 9.2, 6.2, 9.0, 211.0, 4.0, true, WHITE, "stone", "stone")
	m.tint = Color(0.82, 0.83, 0.83)
	m.flood = Vector2(0.55, 0.30)
	var a2: float = half.call(204.0) * 2
	var b2: float = half.call(246.0) * 2
	m.taper(a2, a2, 204.0, b2, b2, 246.0, "louver" if m.lod < 2 else "metal")
	m.taper(b2, b2, 246.0, 0.4, 0.4, 260.0, "metal")
	m.pt(Vector3(0, 251, 0), 1.6, Color(1.0, 0.93, 0.80), 9.0)
	m.beacon(Vector3(0, 260.6, 0), 0.8)

## Carnelian granite; the whole wall is folded into bays and the top breaks into terraces.
static func bofa(m: M) -> void:
	m.tint = Color(0.40, 0.255, 0.215)
	m.flood = Vector2(0.35, 0.1)
	m.prism(M.rect(78, 46), -2.0 - m.drop, 0.6, "block", "block")
	m.prism(M.rect(66, 36), 0.6, 9.0, "lobby")
	for t: Array in [[70.0, 39.0, 0.0, 0.0, 9.0, 178.0], [70.0, 33.0, 0.0, 3.0, 178.0, 197.0], [58.0, 33.0, -6.0, 3.0, 197.0, 212.0], [46.0, 26.0, -6.0, 3.0, 212.0, 228.0], [34.0, 17.0, -4.0, 2.0, 228.0, 237.0]]:
		m.flood = Vector2(0.10, 0.06)
		m.prism(_folded(t[0], t[1], t[2], t[3]), t[4], t[5], "bofa" if t[4] < 220.0 else "louver")
	for x: float in [-18.0, 10.0]:
		m.beacon(Vector3(x, 238, 2), 0.8)

static func _folded(w: float, d: float, cx: float, cz: float) -> PackedVector2Array:
	var o := PackedVector2Array()
	var c := M.rect(w, d, cx, cz)
	for e in 4:
		var a := c[e]
		var b := c[(e + 1) % 4]
		var l := a.distance_to(b)
		var n := maxi(roundi(l / 6.2), 1)
		var t := (b - a) / l
		for i in n:
			o.append(a + t * l * i / n)
			o.append(a + t * l * (i + 0.5) / n + Vector2(t.y, -t.x) * 1.9)
	return o

## Rounded square that leans in like an obelisk, with a crown that is a slow picture made of light.
static func salesforce(m: M) -> void:
	var n: int = [48, 32, 20][m.lod]
	var ring := func(y: float, k: float) -> PackedVector3Array:
		var t: float = maxf(y - 60.0, 0.0) / 266.0
		var r := lerpf(27.0, 16.6, t * t) * k
		var o := PackedVector3Array()
		for i in n:
			var a := TAU * (i + 0.5) / n
			var q := pow(pow(absf(cos(a)), 3.6) + pow(absf(sin(a)), 3.6), -1.0 / 3.6)
			o.append(Vector3(cos(a) * q * r, y, sin(a) * q * r))
		return o
	m.tint = Color(0.62, 0.68, 0.72)
	m.flood = Vector2(0.3, 0.2)
	m.loft([ring.call(-2.0 - m.drop, 1.0), ring.call(14.0, 1.0)], "lobby", true)
	m.flood = Vector2(0.05, 0.05)
	var rows := []
	for y: float in [14.0, 60.0, 110.0, 160.0, 205.0, 245.0, 282.0]:
		rows.append(ring.call(y, 1.0))
	m.loft(rows, "salesforce", true)
	m.tint = Color(0.16, 0.17, 0.19)
	m.loft([ring.call(282.0, 0.93), ring.call(324.0, 0.93)], "louver")
	var cols := [Color(1.0, 0.56, 0.36), Color(0.95, 0.52, 0.66), Color(0.55, 0.62, 1.0), Color(0.45, 0.82, 0.95)]
	var bands := 6 if m.lod < 2 else 3
	for b in bands:
		var p: PackedVector3Array = ring.call(lerpf(282.0, 324.0, float(b) / bands), 0.985)
		var q: PackedVector3Array = ring.call(lerpf(282.0, 324.0, (b + 0.86) / bands), 0.985)
		var c: Color = cols[b * 4 / bands]
		for i in n:
			var j := (i + 1) % n
			m.gq(p[i], p[j], q[j], q[i], Vector3(p[i].x, 0, p[i].z).normalized(), c, 1.5, 6.0, float(i) / n)
	m.tint = Color(0.80, 0.83, 0.85)
	var lo: PackedVector3Array = ring.call(282.0, 1.0)
	var top: PackedVector3Array = ring.call(326.0, 1.0)
	for i in n:
		var j := (i + 1) % n
		m.panel(lo[i], lo[j], top[j], top[i], Vector3(lo[i].x, 0, lo[i].z).normalized(), 2, 11, 1, 0.30, 0.1)
	for a: float in [0.7, 3.8]:
		m.beacon(Vector3(cos(a) * 15.0, 327.0, sin(a) * 15.0), 0.9)

static func embarcadero_1(m: M) -> void: slab(m, 75, 33, 173, 1)
static func embarcadero_2(m: M) -> void: slab(m, 66, 33, 126, 2)
static func embarcadero_3(m: M) -> void: slab(m, 70, 33, 126, 3)
static func embarcadero_4(m: M) -> void: slab(m, 64, 37, 174, 4)

## Thin ribbed slabs side by side, each a few floors lower than the next; every edge strung with bulbs.
static func slab(m: M, w: float, d: float, h: float, k: int) -> void:
	m.tint = Color(0.70, 0.66, 0.59)
	m.flood = Vector2(0.30, 0.10)
	m.prism(M.rect(w + 5, d + 8), -2.0 - m.drop, 4.6, "shop", "block")
	m.prism(M.rect(w + 2, d + 5), 4.6, 13.0, "embarcadero", "block")
	var th := d / 5.0
	var r := 0.09 if m.lod < 2 else 0.2
	for i in 5:
		var c := absf(i - 2.0)
		var ww := w - 7.5 * c
		var hh := h - c * 9.5 * (1.0 if i > 2 else 0.8)
		var z := (i - 2.0) * th
		var x := (1.8 if (i + k) % 2 == 0 else -1.8)
		var p := M.rect(ww, th + 0.02, x, z)
		m.flood = Vector2(0.12, 0.05)
		m.prism(p, 13.0, hh, "embarcadero")
		if m.lod == 0:
			if i == 0 or i == 4:
				m.piers(p[0] if i == 0 else p[2], p[1] if i == 0 else p[3], 13.0, hh + 0.6, Vector2(0, -1 if i == 0 else 1), 2.9, 0.62, 0.7, "stone")
			m.box(Vector3(x, hh + 1.4, z), Vector3(ww * 0.5, 2.8, th * 0.5), "louver")
		for sx: float in [-1.0, 1.0]:
			var e := Vector3(x + sx * (ww / 2 + 0.3), 0, z + (-1.0 if i <= 2 else 1.0) * (th / 2 + 0.3))
			m.wire(e + Vector3.UP * 13.0, e + Vector3.UP * (hh + 0.4), r, m.tint, 0.1, 5.5)
		for q: float in [-0.5, 0.5]:
			m.wire(Vector3(x - ww / 2, hh + 0.5, z + th * q), Vector3(x + ww / 2, hh + 0.5, z + th * q), r, m.tint, 0.1, 5.5)
	m.beacon(Vector3(0, h + 4.0, 0), 0.7)

static func ferry(m: M) -> void:
	var l := 201.0
	var d := 50.0
	var zf := -d / 2
	m.tint = Color(0.80, 0.765, 0.69)
	m.flood = Vector2(0.30, 0.16)
	m.prism(M.rect(l, d), -3.0, 13.4, "plaster", "roof")
	m.cornice(M.rect(l, d), 7.0, 0.5, 0.35)
	m.cornice(M.rect(l, d), 12.6, 1.1, 0.9)
	m.prism(M.rect(l - 14, 15, 0, 3), 13.4, 16.4, "glasshouse", "")
	for sg: float in [-1.0, 1.0]:
		var z := 3.0 + sg * 7.55
		m.gq(Vector3(-l / 2 + 8, 13.9, z), Vector3(l / 2 - 8, 13.9, z), Vector3(l / 2 - 8, 16.2, z), Vector3(-l / 2 + 8, 16.2, z), Vector3(0, 0, sg), WARM, 0.9)
	m.gable(0, 3, l - 13, 16.4, 16.4, 3.4, false, Color(0.40, 0.42, 0.42), "slate")
	if m.lod < 2:
		for sg: float in [-1.0, 1.0]:
			for i in 33:
				var x := (i - 16) * 5.9
				if sg < 0.0 and absf(x) < 14.0:
					continue
				m.arch_window(Vector3(x, 0.3, sg * d / 2), Vector3(sg, 0, 0), 4.1, 6.1, WARM, 1.1 if (i * 7) % 5 != 0 else 0.35, 0.3)
				var o := Vector3(x, 8.5, sg * (d / 2 + 0.05))
				m.gq(o - Vector3(1.6, 0, 0), o + Vector3(1.6, 0, 0), o + Vector3(1.6, 2.9, 0), o + Vector3(-1.6, 2.9, 0), Vector3(0, 0, sg), WARM, 0.5 if i % 3 != 0 else 0.12)
				if m.lod == 0:
					m.box(Vector3(x + 2.95, 6.3, sg * (d / 2 + 0.2)), Vector3(0.8, 12.6, 0.5), "stone")
	m.flood = Vector2(0.55, 0.32)
	m.prism(M.rect(26, 10, 0, zf + 3.4), -2.0, 17.6, "plaster", "stone")
	m.cornice(M.rect(26, 10, 0, zf + 3.4), 16.4, 1.4, 1.0)
	for x: float in [-7.6, 0.0, 7.6]:
		m.arch_window(Vector3(x, 0.3, zf - 1.6), Vector3(-1, 0, 0), 5.2, 9.6, WARM, 1.6, 0.4)
	# Tower, tier by tier as mapped.
	var tz := -18.6
	m.flood = Vector2(0.75, 0.55)
	for t: Array in [[11.4, 14.0, 43.5], [10.0, 43.5, 50.5], [7.8, 50.5, 54.2], [6.2, 54.2, 60.5], [4.6, 60.5, 64.5], [3.6, 64.5, 68.2]]:
		var w: float = t[0]
		m.prism(M.rect(w, w, 0, tz), t[1], t[2], "stone", "stone")
		m.cornice(M.rect(w, w, 0, tz), t[2] - 0.8, 0.8, 0.6)
		if m.lod < 2 and (t[1] == 43.5 or t[1] == 54.2):
			for f in FACES:
				for q: float in [-0.27, 0.0, 0.27]:
					m.arch_window(Vector3(0, t[1] + 0.5, tz) + f * w / 2 + f.cross(Vector3.UP) * q * w, f.cross(Vector3.UP) * -1.0, w * 0.17, (t[2] - t[1]) * 0.75, WARM, 1.0, 0.1)
	m.ribs(M.rect(11.4, 11.4, 0, tz), 18.0, 34.0, 2.8, 0.9, 0.5)
	for f in FACES:
		clock(m, Vector3(0, 38.6, tz) + f * 5.8, f, 3.3)
	m.dome(0, tz, 68.2, 1.8, 1.8, 8, "stone", 3)
	m.bar(Vector3(0, 70, tz), Vector3(0, 83.1, tz), 0.22, "metal")
	for t: Array in [["PORT OF", 17.0], ["SAN FRANCISCO", -23.0]]:   # Either side of the tower.
		m.text(t[0], Vector3(t[1], 20.6, zf + 2.0), Vector3(-1, 0, 0), 2.6, 0.2, Vector3(0, 0, -1), Color(1.0, 0.30, 0.12), 4.0)
	m.pool(Vector3(0, 0.05, zf - 8.0), Vector3(95, 0, 0), Vector3(0, 0, 9.0), WARM, 0.35)

## Lit dial, c on the wall, f outward. It shows ten past ten.
static func clock(m: M, c: Vector3, f: Vector3, r: float) -> void:
	var u := Vector3(f.z, 0, -f.x)
	var o := c + f * 0.08
	var n := 20 if m.lod == 0 else 8
	for i in range(0, n, 2):
		var p := []
		for k in 3:
			p.append(o + (u * cos(TAU * (i + k) / n) + Vector3.UP * sin(TAU * (i + k) / n)) * r)
		m.gq(o, p[0], p[1], p[2], f, Color(1.0, 0.90, 0.70), 1.05, 5.0)
	if m.lod < 2:
		var ink := Color(0.10, 0.09, 0.08)
		for i in 12:
			var d := u * cos(TAU * i / 12.0) + Vector3.UP * sin(TAU * i / 12.0)
			m.gline(o + f * 0.05 + d * r * 0.78, o + f * 0.05 + d * r * 0.92, r * 0.07, f, ink, 0.3, 5.0)
		for h: Array in [[0.55, 0.78, 0.07], [2.6, 0.52, 0.11]]:
			var d := u * cos(h[0]) + Vector3.UP * sin(h[0])
			m.gline(o + f * 0.08, o + f * 0.08 + d * r * h[1], r * h[2], f, ink, 0.3, 5.0)
