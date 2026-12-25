extends RefCounted
## Tokyo Tower: 332.9 m of riveted lattice on an 88 m square base. Faces lie along x and z; feet are at the corners.
## Heights are above the ground: the "150 m" main deck and "250 m" top deck are quoted from sea level, so they sit at 120 and 224 here.
const M := preload("res://src/landmarks/tokyo/tk_mesh.gd")
const RED := Color(0.92, 0.28, 0.10)
const WHITE := Color(0.95, 0.92, 0.87)
const H := 332.9
## Outer half width of the four legs by height.
const PROFILE: Array[Vector2] = [Vector2(-2, 45), Vector2(0, 44), Vector2(20, 35.6), Vector2(40, 28.2), Vector2(60, 22.4), Vector2(80, 17.9), Vector2(100, 14.5), Vector2(120, 12.0), Vector2(150, 9.2), Vector2(180, 7.0), Vector2(217, 4.7), Vector2(241, 4.1), Vector2(251, 3.9)]

static func hw(y: float) -> float:
	for i in PROFILE.size() - 1:
		if y <= PROFILE[i + 1].x:
			var p0 := PROFILE[maxi(i - 1, 0)]
			var a := PROFILE[i]
			var b := PROFILE[i + 1]
			var p3 := PROFILE[mini(i + 2, PROFILE.size() - 1)]
			return cubic_interpolate_in_time(a.y, b.y, p0.y, p3.y, (y - a.x) / (b.x - a.x), b.x - a.x, p0.x - a.x if i > 0 else -(b.x - a.x), p3.x - a.x if i + 2 < PROFILE.size() else 2.0 * (b.x - a.x))
	return PROFILE[-1].y

## Depth of the lattice box that makes one leg.
static func leg(y: float) -> float: return lerpf(3.1, 9.0, pow(clampf(1.0 - y / 120.0, 0.0, 1.0), 1.4))

static func white(y: float) -> bool:
	return (y > 163 and y < 193.5) or (y > 226 and y < 243) or (y > 291 and y < 321)

## Floodlights stand at the feet and on both decks and shine upwards, so the steel fades gently between them.
static func glow(y: float) -> float:
	var a := 1.65 + 1.35 * exp(-maxf(y, 0.0) / 48.0)
	if y > 126:
		a = 1.55 + 1.35 * exp(-(y - 126.0) / 54.0)
	if y > 228:
		a = 1.35 + 0.95 * exp(-(y - 228.0) / 48.0)
	if y > 250:
		a = 1.15 + 0.70 * exp(-(y - 250.0) / 44.0)
	return a

static func paint(m: M, y: float) -> String:
	var w := white(y)
	m.tint = WHITE if w else RED
	var g := glow(y)
	m.flood = Vector2(g, g)
	return "tower_white" if w else "tower_red"

## Square bar lit from inside and below: faces turned to the axis or the ground are bright, the outside stays in half shade.
static func strut(m: M, a: Vector3, b: Vector3, w: float, inner := 1.0) -> void:
	var d := b - a
	if d.length_squared() < 1e-6:
		return
	var s := paint(m, (a.y + b.y) * 0.5)
	var g := m.flood.x * inner
	var up := Vector3.UP if absf(d.normalized().y) < 0.95 else Vector3.FORWARD
	var x := d.cross(up).normalized()
	var y := x.cross(d).normalized()
	var mid := (a + b) * 0.5
	var lamp := Vector3(-mid.x, 0, -mid.z).normalized() * 0.75 + Vector3.DOWN * 0.65
	var h := w * 0.5
	for q: Array in [[x, y], [y, -x], [-x, -y], [-y, x]]:
		var n: Vector3 = q[0]
		var t: Vector3 = q[1] * h
		var f := g * (0.30 + 1.15 * maxf(n.dot(lamp), 0.0))
		m.flood = Vector2(f, f)
		m.bq(a + n * h - t, b + n * h - t, b + n * h + t, a + n * h + t, n, s)

static func corner(q: int, x: float, z: float, y: float) -> Vector3:
	return Vector3(x if q == 0 or q == 1 else -x, y, z if q == 0 or q == 3 else -z)

## Point on face f at -1..1 across, half width w.
static func face(f: int, t: float, w: float, y: float, off := 0.0) -> Vector3:
	match f:
		0: return Vector3(t * w, y, w + off)
		1: return Vector3(w + off, y, -t * w)
		2: return Vector3(-t * w, y, -w - off)
	return Vector3(-w - off, y, t * w)

static func build(m: M) -> void:
	if m.lod == 2:
		far(m)
	else:
		legs(m)
		upper(m)
	decks(m)
	antenna(m)
	base(m)
	lights(m)

static func far(m: M) -> void:
	var ys := [0.0, 14.0, 30.0, 48.0, 66.0, 84.0, 102.0, 120.0, 142.0, 163.0, 193.5, 226.0, 250.0]
	for i in ys.size() - 1:
		var a: float = ys[i]
		var b: float = ys[i + 1]
		for q in 4:
			strut(m, corner(q, hw(a) - 0.5, hw(a) - 0.5, a), corner(q, hw(b) - 0.5, hw(b) - 0.5, b), 2.8 if b <= 120 else 1.6)
		panel(m, a, b, 0.44)

## Painted lattice panels: one quad per face, UV in brace cells.
static func panel(m: M, a: float, b: float, share: float) -> void:
	paint(m, (a + b) * 0.5)
	var wa := hw(a)
	var wb := hw(b)
	var bays := maxf(roundf((wa + wb) / 12.0), 1.0)
	var rows := maxf(roundf((b - a) / ((wa + wb) / bays)), 1.0)
	if a < 30:                                       # Open arch: only the legs are filled.
		for f in 4:
			for sg: float in [-1.0, 1.0]:
				var ta := sg * (1.0 - 2.0 * leg(a) / wa)
				var tb := sg * (1.0 - 2.0 * leg(b) / wb)
				m.quad(m.lattice, face(f, sg, wa, a), face(f, ta, wa, a), face(f, tb, wb, b), face(f, sg, wb, b), [face(f, 0, 1, 0)],
					[Vector2(0, 0), Vector2(1, 0), Vector2(1, 2), Vector2(0, 2)], [Vector2(0.7, glow(a))], Color(m.tint, m.seed))
		return
	for f in 4:
		m.quad(m.lattice, face(f, -1, wa, a), face(f, 1, wa, a), face(f, 1, wb, b), face(f, -1, wb, b), [face(f, 0, 1, 0)],
			[Vector2(0, 0), Vector2(bays, 0), Vector2(bays, rows), Vector2(0, rows)], [Vector2(share, glow((a + b) / 2))], Color(m.tint, m.seed))

static func legs(m: M) -> void:
	var near := m.lod == 0
	# The legs: four-post lattice boxes that lean in and merge under the main deck.
	var ys := PackedFloat32Array([-1.0])
	while ys[-1] < 119.0:
		ys.append(minf(ys[-1] + (lerpf(6.4, 3.9, clampf(ys[-1] / 120.0, 0, 1)) if near else 13.5), 120.0))
	for i in ys.size() - 1:
		var a := ys[i]
		var b := ys[i + 1]
		var oa := hw(a)
		var ob := hw(b)
		var ia := oa - leg(a)
		var ib := ob - leg(b)
		for q in 4:
			var pa := [corner(q, oa, oa, a), corner(q, oa, ia, a), corner(q, ia, ia, a), corner(q, ia, oa, a)]
			var pb := [corner(q, ob, ob, b), corner(q, ob, ib, b), corner(q, ib, ib, b), corner(q, ib, ob, b)]
			var thick := lerpf(1.5, 0.95, clampf(a / 120.0, 0, 1))
			for k in 4:
				strut(m, pa[k], pb[k], thick * (1.0 if k == 0 else 0.62) * (1.0 if near else 1.25))
			for k in 4:
				var k2 := (k + 1) % 4
				var inside := 1.0 if k == 0 or k == 3 else 0.75
				if near:
					strut(m, pa[k], pb[k2], 0.34, inside)
					strut(m, pa[k2], pb[k], 0.34, inside)
					strut(m, pb[k], pb[k2], 0.42, inside)
				elif k == 0 or k == 3:
					strut(m, pa[k], pb[k2], 0.8, inside)
					strut(m, pa[k2], pb[k], 0.8, inside)
	# Face trusses between the legs from the great arch up to the deck.
	var lv := [40.0, 53.0, 65.0, 76.0, 86.0, 95.0, 103.5, 111.5, 119.0]
	for i in lv.size():
		var y: float = lv[i]
		var w := hw(y)
		for f in 4:
			strut(m, face(f, -1, w, y), face(f, 1, w, y), 0.95)
			if near:
				var lo := y - 1.8
				strut(m, face(f, -1, hw(lo), lo), face(f, 1, hw(lo), lo), 0.5)
				var n := maxi(roundi(w * 2.0 / 2.6), 4)
				for k in n:
					strut(m, face(f, -1.0 + 2.0 * k / n, w, y), face(f, -1.0 + 2.0 * (k + 0.5) / n, hw(lo), lo), 0.2)
					strut(m, face(f, -1.0 + 2.0 * (k + 0.5) / n, hw(lo), lo), face(f, -1.0 + 2.0 * (k + 1) / n, w, y), 0.2)
			if i == lv.size() - 1:
				continue
			var y2: float = lv[i + 1]
			var w2 := hw(y2)
			var e := (w - leg(y)) / w
			var e2 := (w2 - leg(y2)) / w2
			# Two crossed bays per face with a post between them.
			for sg: float in [-1.0, 1.0]:
				strut(m, face(f, 0, w, y), face(f, sg * e2, w2, y2), 0.6)
				strut(m, face(f, sg * e, w, y), face(f, 0, w2, y2), 0.6)
				if near:
					var ym := (y + y2) / 2
					var wm := hw(ym)
					var em := (e + e2) / 2
					strut(m, face(f, sg * em, wm, ym), face(f, 0, wm, ym), 0.3)
					strut(m, face(f, sg * em * 0.5, wm, ym), face(f, sg * e * 0.5, w, y), 0.24)
					strut(m, face(f, sg * em * 0.5, wm, ym), face(f, sg * e2 * 0.5, w2, y2), 0.24)
			strut(m, face(f, 0, w, y), face(f, 0, w2, y2), 0.45)
		# Horizontal frame across the inside.
		if near:
			strut(m, corner(0, w, w, y), corner(2, w, w, y), 0.45, 0.8)
			strut(m, corner(1, w, w, y), corner(3, w, w, y), 0.45, 0.8)
	# The arch: a braced rib springing from the inside of each leg to just under the first belt.
	var n := 14 if near else 7
	for f in 4:
		var last_o := Vector3.ZERO
		var last_i := Vector3.ZERO
		for k in n + 1:
			var t := -1.0 + 2.0 * k / n
			var yo := 14.0 + 23.5 * sqrt(maxf(1.0 - t * t, 0.0))
			var yi := yo - 2.6
			var so := (hw(yo) - leg(yo) * 0.9) * t
			var si := (hw(yi) - leg(yi) * 0.9) * t
			var po := face(f, so / hw(yo), hw(yo), yo)
			var pi := face(f, si / hw(yi), hw(yi), yi)
			if k > 0:
				strut(m, last_o, po, 0.7)
				strut(m, last_i, pi, 0.7)
				if near:
					strut(m, last_o, pi, 0.28)
					strut(m, last_i, po, 0.28)
					strut(m, po, pi, 0.28)
					if k < n and absf(t) < 0.9:
						strut(m, po, face(f, t * 0.86, hw(38.5), 38.5), 0.3)
			last_o = po
			last_i = pi
	# Lift shaft up the middle: two cages either side of a stair.
	shaft(m, Vector2(0, 0), 5.5, 4.2, 20.0, 118.0, 4.6 if near else 14.0)

static func shaft(m: M, c: Vector2, hx: float, hz: float, y0: float, y1: float, step: float) -> void:
	var y := y0
	while y < y1 - 0.5:
		var b := minf(y + step, y1)
		var p := [Vector3(c.x - hx, y, c.y - hz), Vector3(c.x + hx, y, c.y - hz), Vector3(c.x + hx, y, c.y + hz), Vector3(c.x - hx, y, c.y + hz)]
		var up := Vector3.UP * (b - y)
		for k in 4:
			var k2 := (k + 1) % 4
			strut(m, p[k], p[k] + up, 0.4, 0.7)
			strut(m, p[k] + up, p[k2] + up, 0.3, 0.7)
			if m.lod == 0:
				strut(m, p[k], p[k2] + up, 0.2, 0.7)
				strut(m, p[k2], p[k] + up, 0.2, 0.7)
		y = b

static func upper(m: M) -> void:
	var near := m.lod == 0
	var y := 131.0
	while y < 240.0:
		var w := hw(y)
		var b := minf(y + w * (0.92 if near else 1.9), 241.0)
		if 241.0 - b < 2.0:
			b = 241.0
		var w2 := hw(b)
		for q in 4:
			strut(m, corner(q, w, w, y), corner(q, w2, w2, b), lerpf(1.15, 0.7, (y - 131) / 110.0) * (1.0 if near else 1.2))
		for f in 4:
			strut(m, face(f, -1, w2, b), face(f, 1, w2, b), 0.42 if near else 0.6)
			strut(m, face(f, -1, w, y), face(f, 1, w2, b), 0.36 if near else 0.65)
			strut(m, face(f, 1, w, y), face(f, -1, w2, b), 0.36 if near else 0.65)
			if near and w > 3.0:
				var ym := (y + b) / 2
				var wm := hw(ym)
				for sg: float in [-1.0, 1.0]:
					strut(m, face(f, sg, wm, ym), face(f, sg * 0.5, w, y), 0.2)
					strut(m, face(f, sg, wm, ym), face(f, sg * 0.5, w2, b), 0.2)
					strut(m, face(f, 0, wm, ym), face(f, sg * 0.5, w, y), 0.2)
				strut(m, face(f, 0, wm, ym), face(f, 0, w2, b), 0.2)
		if near:
			strut(m, corner(0, w2, w2, b), corner(2, w2, w2, b), 0.25, 0.8)
		y = b
	shaft(m, Vector2.ZERO, 2.2, 2.2, 131.0, 224.0, 3.4 if near else 12.0)
	# Broadcast dishes and drums hung on the upper steel.
	if near:
		for i in 14:
			var h := 134.0 + fposmod(i * 37.0, 84.0)
			var f := i % 4
			var w := hw(h)
			var c := face(f, fposmod(i * 0.618, 1.0) * 1.2 - 0.6, w, h, 1.3)
			var n := face(f, 0, 1, 0)
			m.tint = Color(0.82, 0.82, 0.80)
			m.flood = Vector2(0.5, 0.5)
			var keep := m.xf
			m.xf = keep * Transform3D(Basis(Quaternion(Vector3.UP, n)), c)
			m.lathe(PackedVector2Array([Vector2(0.15, -1.2), Vector2(0.5, -0.4), Vector2(1.2, 0.0), Vector2(1.2, 0.35), Vector2(0.0, 0.5)]), 10, "metal")
			m.xf = keep

static func octagon(half: float, cut: float) -> PackedVector2Array: return M.cham(half * 2, half * 2, cut)

static func decks(m: M) -> void:
	# Main deck: two glazed floors, chamfered corners, a wide illuminated soffit and a parapet with the plant floor inside.
	m.tint = Color(0.93, 0.91, 0.87)
	m.flood = Vector2(0.55, 0.42)
	var o := octagon(14.8, 5.5)
	var s := octagon(12.4, 4.6)
	m.frustum(s, 117.0, o, 120.4, "tower_white")
	m.cap(s, 117.0, "tower_white", false)
	m.prism(o, 120.4, 122.0, "tower_white", "")
	m.prism(o, 125.4, 126.6, "tower_white", "")
	m.prism(o, 130.0, 131.6, "tower_white", "roof")
	m.flood = Vector2(0.85, 0.65)
	m.prism(octagon(11.0, 4.0), 131.6, 136.0, "tower_white", "roof")
	# Warm champagne cornice accent lines ringing the Main Deck soffit and roof parapet.
	for i in o.size():
		var a := o[i]
		var b := o[(i + 1) % o.size()]
		var n := M.out_normal(o, i)
		var off := Vector3(n.x, 0, n.y) * 0.14
		m.gline(Vector3(a.x, 120.6, a.y) + off, Vector3(b.x, 120.6, b.y) + off, 0.24, Vector3(n.x, 0, n.y), Color(1.0, 0.72, 0.34), 2.4)
		m.gline(Vector3(a.x, 131.2, a.y) + off, Vector3(b.x, 131.2, b.y) + off, 0.28, Vector3(n.x, 0, n.y), Color(1.0, 0.80, 0.46), 2.8)
	m.tint = Color(0.12, 0.13, 0.14)
	m.flood = Vector2.ZERO
	var g := octagon(14.5, 5.4)
	for y: float in [122.0, 126.6]:
		m.prism(g, y, y + 3.4, "metal", "")
		for i in g.size():
			var a := g[i]
			var b := g[(i + 1) % g.size()]
			var n := M.out_normal(g, i)
			var bays := maxi(roundi(a.distance_to(b) / 2.4), 1)
			for k in bays if m.lod == 0 else 1:
				var u0 := a.lerp(b, (k + 0.06) / bays) if m.lod == 0 else a
				var u1 := a.lerp(b, (k + 0.94) / bays) if m.lod == 0 else b
				u0 += n * 0.06
				u1 += n * 0.06
				var warm_pane := Color(1.0, 0.68, 0.30).lerp(Color(1.0, 0.86, 0.56), fposmod(k * 0.382 + y * 0.1, 1.0))
				m.gq(Vector3(u0.x, y + 0.15, u0.y), Vector3(u1.x, y + 0.15, u1.y), Vector3(u1.x, y + 3.1, u1.y), Vector3(u0.x, y + 3.1, u0.y), Vector3(n.x, 0, n.y),
					warm_pane, 1.35 + 0.75 * fposmod(k * 0.618, 1.0))
	# Top deck: jewel-like glowing round drum, and the service rings above it.
	m.tint = Color(0.95, 0.93, 0.88)
	m.flood = Vector2(0.95, 0.85)
	m.lathe(PackedVector2Array([Vector2(4.4, 221.6), Vector2(6.0, 223.4), Vector2(6.0, 224.4)]), 16, "tower_white")
	m.lathe(PackedVector2Array([Vector2(6.0, 226.9), Vector2(6.0, 228.0), Vector2(4.6, 229.0), Vector2(0.0, 229.2)]), 16, "tower_white", 0, 0, false)
	var r := M.ngon(16, 5.85, 0, 0, 0.5)
	for i in 16:
		var n := M.out_normal(r, i)
		var a := r[i]
		var b := r[(i + 1) % 16]
		m.gq(Vector3(a.x, 224.4, a.y), Vector3(b.x, 224.4, b.y), Vector3(b.x, 226.9, b.y), Vector3(a.x, 226.9, a.y), Vector3(n.x, 0, n.y), Color(1.0, 0.76, 0.40), 2.1)
	m.tint = RED
	m.flood = Vector2(1.35, 1.20)
	for y: float in [241.0, 244.2, 247.4, 250.4]:
		m.lathe(PackedVector2Array([Vector2(3.6, y), Vector2(6.0, y), Vector2(6.0, y + 1.1), Vector2(3.6, y + 1.1)]), 16 if m.lod < 2 else 8, "tower_red", 0, 0, false)
	if m.lod < 2:
		for i in 8:
			var a := TAU * i / 8
			strut(m, Vector3(cos(a) * 5.7, 241, sin(a) * 5.7), Vector3(cos(a) * 5.7, 251, sin(a) * 5.7), 0.3)

static func antenna(m: M) -> void:
	# Square panel antennas on a lattice mast, then the bare pole.
	for seg: Array in [[251.0, 291.0, 1.75], [291.0, 301.0, 1.6], [301.0, 311.0, 1.2], [311.0, 321.0, 0.7]]:
		var s := paint(m, (seg[0] + seg[1]) / 2)
		var w: float = seg[2]
		if m.lod == 0:
			var y: float = seg[0]
			while y < seg[1] - 0.1:
				for f in 4:
					var n := face(f, 0, 1, 0)
					var c := face(f, 0, w, y + 0.95)
					m.obox(c, Vector3(n.z, 0, n.x) * w * 0.86, Vector3.UP * 0.80, n * 0.16, s)
				y += 2.0
			for q in 4:
				m.bar(corner(q, w * 0.8, w * 0.8, seg[0]), corner(q, w * 0.8, w * 0.8, seg[1]), 0.3, s)
			m.box(Vector3(0, (seg[0] + seg[1]) / 2, 0), Vector3(w * 1.3, seg[1] - seg[0], w * 1.3), s)
		else:
			m.box(Vector3(0, (seg[0] + seg[1]) / 2, 0), Vector3(w * 2, seg[1] - seg[0], w * 2), s)
	var s2 := paint(m, 327)
	m.bar(Vector3(0, 321, 0), Vector3(0, H, 0), 0.55 if m.lod < 2 else 0.9, s2)
	if m.lod == 0:
		for y: float in [262.0, 276.0, 291.0, 301.0, 311.0, 321.0]:
			paint(m, y)
			m.box(Vector3(0, y, 0), Vector3(4.6, 0.25, 4.6) if y < 300 else Vector3(3.2, 0.25, 3.2), s2, true)

static func base(m: M) -> void:
	# Five-storey hall between the legs, concrete shoes under the feet.
	m.tint = Color(0.62, 0.57, 0.52)
	m.flood = Vector2(0.22, 0.05)
	var p := M.cham(56, 50, 9)
	m.prism(p, -1.5, 4.4, "shop", "")
	m.prism(p, 4.4, 20.0, "dept" if m.lod < 2 else "plaster", "roof")
	m.flood = Vector2(0.4, 0.4)
	m.cornice(p, 4.2, 0.7, 1.4, "plaster")
	m.cornice(p, 19.6, 1.0, 0.5, "plaster")
	if m.lod < 2:
		m.box(Vector3(0, 21.4, 0), Vector3(22, 3, 18), "louver")
		m.tint = Color(0.6, 0.58, 0.55)
		for q in 4:
			var c := corner(q, 40.5, 40.5, 0.0)
			m.box(c + Vector3(0, 0.4, 0), Vector3(12.5, 4.0, 12.5), "plaster")
	if m.lod == 0:
		var n := Vector3(0, 0, 1)
		for sg: float in [1.0, -1.0]:
			m.sign_box("東京夜景塔", Vector3(0, 7.2, 25.5 * sg), Vector3.RIGHT * sg, 17, 3.0, n * sg, Color(0.95, 0.93, 0.85), 0.9, Color(0.75, 0.06, 0.04), 0.35)

static func lights(m: M) -> void:
	# Floodlight clusters at the feet, on the belts, and crowning the decks; each is a crisp warm point.
	var amber := Color(1.0, 0.68, 0.28)
	var warm_gold := Color(1.0, 0.80, 0.44)
	if m.lod == 0:
		for y: float in [40.0, 65.0, 86.0, 103.5]:
			var w := hw(y)
			for f in 4:
				for t: float in [-0.62, 0.0, 0.62]:
					m.pt(face(f, t, w, y + 0.8, 0.4), 0.20, amber, 8.5)
		for q in 4:
			m.pt(corner(q, 30, 30, 1.4), 0.48, amber, 12.0)
			# Subtle vertical corner floodlight washers on the upper legs.
			for y: float in [148.0, 185.0, 212.0]:
				var w := hw(y)
				m.pt(corner(q, w + 0.3, w + 0.3, y), 0.24, warm_gold, 7.5)
	for q in 4:
		m.pt(corner(q, 14.0, 14.0, 132.6) * Vector3(0.82, 1, 0.82), 0.38 if m.lod < 2 else 1.1, warm_gold, 11.0)
		m.pt(corner(q, 5.4, 5.4, 229.4), 0.30 if m.lod < 2 else 0.9, warm_gold, 9.5)
		m.beacon_steady(corner(q, hw(177), hw(177), 177.0), 0.32)
	m.beacon(Vector3(0, H, 0), 0.95)
	m.beacon(Vector3(6.1, 251.8, 0), 0.6)
	m.beacon(Vector3(-6.1, 251.8, 0), 0.6)
	if m.lod >= 1:
		# Atmospheric lantern glow so Tokyo Tower gleams warmly across Tokyo Bay and expressway haze.
		for y: float in [18.0, 56.0, 96.0, 126.0, 165.0, 206.0, 226.0]:
			var is_deck := absf(y - 126.0) < 2.0 or absf(y - 226.0) < 2.0
			var col := warm_gold if is_deck else Color(1.0, 0.46, 0.14)
			var rad := (2.6 if y < 120 else 1.8) if m.lod == 2 else (1.5 if is_deck else 0.9)
			var eng := (1.15 if is_deck else 0.72) if m.lod == 2 else (0.55 if is_deck else 0.25)
			m.pt(Vector3(0, y, 0), rad, col, eng)
