extends RefCounted
## The eight hand-made places on the highway. Dimensions here are chosen, not rolled: each place has one design.
## b is an endless_highway Builder; pt(a, u, h) is metres along the chunk, across the road, above it.

const Kit := preload("res://src/worlds/shared_gen/mesh_kit.gd")
const Towers := preload("res://src/worlds/shared_gen/towers.gd")
const SODIUM := Color(1.0, 0.47, 0.13)
const MERCURY := Color(0.55, 1.0, 0.82)
const TUNGSTEN := Color(1.0, 0.68, 0.36)
const RED := Color(1.0, 0.05, 0.03)
const CONCRETE := Color(0.18, 0.18, 0.19)
const STEEL := Color(0.1, 0.105, 0.12)
const RUST := Color(0.36, 0.1, 0.05)
const ROUGH := Vector2(0.8, 0.0)
const METAL := Vector2(0.45, 0.6)

static func build(b: Object, piece: String) -> void:
	match piece:
		"interchange": _interchange(b)
		"arch": _arch(b)
		"rockmouth": _rockmouth(b)
		"toll": _toll(b)
		"refinery": _refinery(b)
		"drivein": _drivein(b)
		"crest": _crest(b)
	# "cable" is the pylon in endless_highway.gd.

static func beacon(b: Object, o: Vector3) -> void:
	b.k.s("glow").box(o, Vector3(0.45, 0, 0), Vector3(0, 0.45, 0), Vector3(0, 0, 0.45), Vector2(9, 2), Color(RED, b.r.randf()))

static func cylinder(f: Object, o: Vector3, r0: float, r1: float, h: float, t: Vector2, col: Color, n := 14) -> void:
	for q in n:
		var a := Vector3(cos(TAU * q / n), 0, sin(TAU * q / n))
		var c := Vector3(cos(TAU * (q + 1) / n), 0, sin(TAU * (q + 1) / n))
		var up := Vector3(0, h, 0)
		f.flat(o + a * r0, o + c * r0, o + c * r1 + up, o + a * r1 + up, (a + c).normalized(), t, col)
		f.flat(o + a * r1 + up, o + c * r1 + up, o + up, o + up, Vector3.UP, t, col)

# --- 1. Stacked interchange --------------------------------------------------------
## Two viaducts and two sweeping flyovers cross overhead on four levels, with traffic running along them.
static func _interchange(b: Object) -> void:
	var o: Vector3 = b.pt(128, 0)
	var t: Vector3 = b.tan_at(128)
	var x: Vector3 = b.right_at(128)
	var spots := func(list: Array) -> PackedVector3Array: # Control points: (across, along, height above the road)
		var c := PackedVector3Array()
		for q: Vector3 in list:
			c.append(o + x * q.x + t * q.y + Vector3(0, q.z, 0))
		return c
	_viaduct(b, spots.call([Vector3(-900, -40, 9.0), Vector3(-300, -14, 9.4), Vector3(300, 14, 9.4), Vector3(900, 60, 9.0)]), 9.0, 4)
	_viaduct(b, spots.call([Vector3(-900, 130, 14.0), Vector3(-260, 70, 17.0), Vector3(240, 40, 17.0), Vector3(900, 0, 14.0)]), 7.5, 3)
	# Flyovers: leave alongside, climb, and swing over everything.
	_viaduct(b, spots.call([Vector3(46, -520, -2.0), Vector3(44, -40, 26.0), Vector3(-60, 60, 27.0), Vector3(-760, 96, 15.0)]), 4.6, 2)
	_viaduct(b, spots.call([Vector3(-46, 540, -2.0), Vector3(-46, 60, 33.0), Vector3(70, -70, 34.0), Vector3(760, -120, 15.0)]), 4.6, 2)
	for q: Array in [[Vector3(62, 74, 0), 30.0], [Vector3(-64, -66, 0), 30.0]]: # High masts
		var m: Vector3 = o + x * q[0].x + t * q[0].y
		m.y = 0.0
		var top := Vector3(0, o.y + 40.0, 0)
		b.k.s("prop").strut(m, m + top, 0.8, METAL, STEEL)
		cylinder(b.k.s("prop"), m + top, 2.4, 2.4, 0.4, METAL, STEEL, 10)
		for w in 8:
			var a := TAU * w / 8.0
			b.k.spark(m + top + Vector3(cos(a) * 2.5, -0.3, sin(a) * 2.5), 0.45, SODIUM, 13.0)
		b.k.pool(Vector3(m.x, 0.06, m.z), Vector3(48, 0, 0), Vector3(0, 0, 48), SODIUM, 0.4)

static func _viaduct(b: Object, c: PackedVector3Array, hw: float, lanes: int) -> void:
	var road: Object = b.k.s("road")
	var p: Object = b.k.s("prop")
	var n := 56
	var base: int = road.v.size()
	var prev := Vector3.ZERO
	var prev_x := Vector3.ZERO
	var s := 0.0
	var next_pier := 18.0
	var next_lamp := 10.0
	for q in n + 1:
		var f := float(q) / n
		var at := c[0].bezier_interpolate(c[1], c[2], c[3], f)
		var d := c[0].bezier_derivative(c[1], c[2], c[3], f).normalized()
		var x := d.cross(Vector3.UP).normalized()
		var seg := at.distance_to(prev) if q > 0 else 0.0
		s += seg
		for u: float in [-hw, hw]:
			road.vert(at + x * u, Vector3.UP, Vector2(u, s), Vector2(hw, lanes), Color(0, 0, 0, 1))
		if q > 0:
			var v := base + q * 2
			road.tri(v - 2, v - 1, v)
			road.tri(v - 1, v + 1, v)
			for sg: float in [-1.0, 1.0]:
				var a0 := prev + prev_x * hw * sg
				var a1 := at + x * hw * sg
				p.flat(a0 + Vector3(0, 0.95, 0), a1 + Vector3(0, 0.95, 0), a1 - Vector3(0, 1.0, 0), a0 - Vector3(0, 1.0, 0), x * sg, ROUGH, CONCRETE)
				p.flat(a0 + Vector3(0, 0.95, 0), a1 + Vector3(0, 0.95, 0), a1, a0, -x * sg, ROUGH, CONCRETE)
				var i0 := prev + prev_x * hw * 0.45 * sg - Vector3(0, 2.3, 0)
				var i1 := at + x * hw * 0.45 * sg - Vector3(0, 2.3, 0)
				p.flat(a0 - Vector3(0, 1.0, 0), a1 - Vector3(0, 1.0, 0), i1, i0, (x * sg * 0.4 - Vector3.UP).normalized(), ROUGH, CONCRETE * 0.75)
			p.flat(prev - prev_x * hw * 0.45 - Vector3(0, 2.3, 0), prev + prev_x * hw * 0.45 - Vector3(0, 2.3, 0), at + x * hw * 0.45 - Vector3(0, 2.3, 0), at - x * hw * 0.45 - Vector3(0, 2.3, 0), Vector3.DOWN, ROUGH, CONCRETE * 0.6)
			# Traffic: one pair of lamps per direction and segment, each running into the next one's place.
			var dir := (at - prev).normalized()
			for w: float in [-0.7, 0.7]:
				b.k.spark(prev + prev_x * (hw * 0.45 + w) + Vector3(0, 0.75, 0), 0.16, RED, 7.0, dir, seg)
				b.k.spark(at - x * (hw * 0.45 + w) + Vector3(0, 0.75, 0), 0.2, Color(1, 0.86, 0.62), 12.0, -dir, seg)
		if s > next_pier:
			next_pier += 34.0
			if at.y > 5.0 and _off_road(b, at, hw * 0.5):
				p.box(Vector3(at.x, (at.y - 4.4) * 0.5, at.z), x * 1.3, Vector3(0, (at.y - 4.4) * 0.5 + 0.2, 0), d * 1.0, ROUGH, CONCRETE * 0.85)
				p.box(at - Vector3(0, 3.3, 0), x * hw * 0.62, Vector3(0, 1.0, 0), d * 1.1, ROUGH, CONCRETE * 0.85, true)
		if s > next_lamp:
			next_lamp += 46.0
			var foot := at + x * (hw - 0.2) + Vector3(0, 0.9, 0)
			p.strut(foot, foot + Vector3(0, 8, 0), 0.18, METAL, STEEL)
			p.strut(foot + Vector3(0, 8, 0), foot + Vector3(0, 8.4, 0) - x * 2.4, 0.13, METAL, STEEL)
			b.k.spark(foot + Vector3(0, 8.3, 0) - x * 2.4, 0.4, SODIUM, 12.0)
			b.d.pool(at + Vector3(0, 0.04, 0), x * hw, d * 13.0, SODIUM, 0.16)
		prev = at
		prev_x = x

## True when a pier here would stand clear of the highway.
static func _off_road(b: Object, at: Vector3, pad: float) -> bool:
	for i in range(0, b.s.p.size(), 3):
		var q: Vector3 = b.s.p[i]
		if Vector2(q.x - at.x, q.z - at.z).length() < b.s.w[i] + 3.0 + pad:
			return false
	return true

# --- 2. Steel arch --------------------------------------------------------------------
## A 480 m tied arch in oxide red, bulbs on every hanger.
static func _arch(b: Object) -> void:
	var p: Object = b.k.s("prop")
	var half := 240.0
	var rise := 84.0
	var n := 30
	var rib := func(q: int, sg: float) -> Vector3:
		var f := float(q) / n * 2.0 - 1.0
		var a := 128.0 + f * half
		var w: float = b.s.w[clampi(int(a / 4.0) + b.E, 0, b.s.w.size() - 1)] + 2.0
		return b.pt(a, sg * (w - 5.0 * (1.0 - f * f)), rise * (1.0 - f * f) - 10.0 * pow(absf(f), 6.0))
	for sg: float in [-1.0, 1.0]:
		for q in n:
			var a: Vector3 = rib.call(q, sg)
			var c: Vector3 = rib.call(q + 1, sg)
			p.strut(a, c, 2.6, METAL, RUST)
			p.strut(a + Vector3(0, 5.5, 0), c + Vector3(0, 5.5, 0), 1.8, METAL, RUST)
			p.strut(a, c + Vector3(0, 5.5, 0), 0.7, METAL, RUST)
			p.strut(a, a + Vector3(0, 5.5, 0), 0.7, METAL, RUST)
			b.k.spark(a + Vector3(0, 7.0, 0), 0.22, TUNGSTEN, 9.0)
			if q > 1 and q < n - 1 and a.y > b.pt(128, 0).y + 4.0:
				var at := 128.0 + (float(q) / n * 2.0 - 1.0) * half
				var foot: Vector3 = b.pt(at, sg * (b.s.w[int(at / 4.0) + b.E] + 0.4), 0.9)
				p.strut(a, foot, 0.22, METAL, STEEL)
				for w in range(1, 6):
					b.d.spark(foot.lerp(a, w / 6.0), 0.12, TUNGSTEN, 6.0)
		# Springings on the piers.
		for end: float in [-1.0, 1.0]:
			var a := 128.0 + end * (half + 3.0)
			var foot: Vector3 = b.pt(a, sg * (b.s.w[clampi(int(a / 4.0) + b.E, 0, b.s.w.size() - 1)] + 2.0), 0.0)
			var h := foot.y + 8.0
			p.box(Vector3(foot.x, foot.y - 6.0 - h * 0.5, foot.z), b.right_at(a) * 4.5, Vector3(0, h * 0.5, 0), b.tan_at(a) * 6.0, ROUGH, CONCRETE * 0.9)
			b.k.spark(Vector3(foot.x, 1.0, foot.z) + b.right_at(a) * sg * 6.0, 0.5, RED if end < 0.0 else Color(0.2, 1, 0.4), 8.0)
	for q in range(4, n - 3, 2): # Sway bracing between the ribs, clear of trucks.
		var l: Vector3 = rib.call(q, -1.0)
		var r: Vector3 = rib.call(q, 1.0)
		if l.y - b.pt(128, 0).y < 13.0:
			continue
		p.strut(l, r, 1.3, METAL, RUST)
		var r2: Vector3 = rib.call(q + 2, 1.0)
		var l2: Vector3 = rib.call(q + 2, -1.0)
		if l2.y - b.pt(128, 0).y > 13.0:
			p.strut(l, r2, 0.6, METAL, RUST)
			p.strut(r, l2, 0.6, METAL, RUST)
	for sg: float in [-1.0, 1.0]:
		beacon(b, rib.call(n / 2, sg) + Vector3(0, 7.5, 0))

# --- 3. Rock tunnel mouth ---------------------------------------------------------------
static func _rockmouth(b: Object) -> void:
	var j: int = b.path.section_index(b.c)
	var entry: bool = b.c == b.path.boundary(j)
	var n := 0 if entry else 64
	var i: int = n + b.E
	var out: Vector3 = b.s.t[i] * (-1.0 if entry else 1.0) # Away from the hill.
	var x := Vector3(b.s.r[i].x, 0, b.s.r[i].z)
	var o: Vector3 = b.s.p[i]
	var w: float = b.s.w[i]
	var p: Object = b.k.s("prop")
	var f: Object = b.k.s("terrain")
	# The blasted face: slabs from the ground to the hill line, wrapping the headwall.
	var us := [0.0, w + 9.0, w + 17.0, w + 30.0, w + 50.0, w + 80.0, w + 130.0, w + 210.0, w + 330.0, w + 480.0]
	for sg: float in [-1.0, 1.0]:
		for q in us.size() - 1:
			var a: float = us[q] * sg
			var c: float = us[q + 1] * sg
			var over := q == 0 # The part above the headwall.
			var column := func(u: float) -> Array:
				var top: float = b.ground(n, u / absf(b.s.t[i].z))
				# Square to the road near the bore, swinging onto the hill's own east-west line further out.
				var base := (o + x * u).lerp(o + Vector3(u / absf(b.s.t[i].z), 0, 0), smoothstep(w + 20.0, w + 110.0, absf(u)))
				var lo := o.y + 11.0 if over else 0.0
				var pts := []
				for r in 5: # Leans back and breaks into ledges.
					var y := lerpf(lo, maxf(top, lo), r / 4.0)
					var jut := (7.0 * (1.0 - r / 4.0) + 2.2 * sin(u * 0.7 + r * 2.1)) if absf(u) > w + 12.0 else 1.6
					pts.append(Vector3(base.x, y, base.z) + out * jut * (1.0 if r < 4 else 0.0))
				return pts
			var ca: Array = column.call(a)
			var cb: Array = column.call(c)
			for r in 4:
				for t: Array in [[ca[r], cb[r], cb[r + 1]], [ca[r], cb[r + 1], ca[r + 1]]]:
					var nn: Vector3 = (t[1] - t[0]).cross(t[2] - t[0]).normalized()
					if nn.dot(out) < 0.0:
						nn = -nn
					var v: int = f.v.size()
					for q3: Vector3 in t:
						f.vert(q3, nn, Vector2(q3.x, q3.y), Vector2.ZERO, Color(0.8, 0.78, 0.76, 1))
					f.tri(v, v + 1, v + 2)
	# Board-formed headwall with two bores' worth of ribs, 1960s highway department style.
	var top := 12.5
	p.box(o + Vector3(0, 9.6, 0) + out * 0.6, x * (w + 7.0), Vector3(0, 2.5, 0), out * 2.4, ROUGH, CONCRETE * 1.15, true)
	for sg: float in [-1.0, 1.0]:
		var c := o + x * sg * (w + 4.2) + out * 0.6
		p.box(Vector3(c.x, (o.y + top) * 0.5 - 1.0, c.z), x * 3.4, Vector3(0, (o.y + top) * 0.5 + 1.0, 0), out * 2.4, ROUGH, CONCRETE * 1.15)
		# Wing wall stepping down along the cutting.
		for q in 5:
			var ww := c + x * sg * (4.6 + q * 0.7) + out * (4.0 + q * 5.0)
			var hh := o.y + 10.0 - q * 1.9
			p.box(Vector3(ww.x, hh * 0.5, ww.z), x * 0.7, Vector3(0, hh * 0.5, 0), out * 2.6, ROUGH, CONCRETE)
		for q in 4: # Fluorescent throat, then sodium on the wall.
			b.k.spark(o + x * sg * (4.0 + q * 5.2) + Vector3(0, 7.3, 0) + out * 3.1, 0.35, SODIUM, 12.0)
	b.k.pool(o + out * 16.0 + Vector3(0, 0.04, 0), x * w, out * 18.0, SODIUM, 0.28)
	b.k.s("strip_white").box(o + Vector3(0, 7.02, 0) + out * 3.05, x * w, Vector3(0, 0.05, 0), out * 0.05, Vector2.ZERO, Color.WHITE)
	b.k.panel("sign", o + Vector3(0, 9.9, 0) + out * 3.05 + x * 9.0, out, 9.0, 4.4, Kit.gantry(13), Color(1, 1, 1, 0.4), 0.8)

# --- 4. Toll plaza ----------------------------------------------------------------------
## Open-road tolling before its time: nobody stops, the lights just wash over you.
static func _toll(b: Object) -> void:
	var o: Vector3 = b.pt(128, 0)
	var t: Vector3 = b.tan_at(128)
	var x: Vector3 = b.right_at(128)
	var w: float = b.s.w[32 + b.E]
	var p: Object = b.k.s("prop")
	var y := 6.6
	# Folded-plate roof in seven bays, white underneath.
	for q in 14:
		var u0 := lerpf(-w - 2.0, w + 2.0, q / 14.0)
		var u1 := lerpf(-w - 2.0, w + 2.0, (q + 1) / 14.0)
		var h0 := y + (0.0 if q % 2 == 0 else 1.5)
		var h1 := y + (1.5 if q % 2 == 0 else 0.0)
		for lift: float in [0.0, 0.3]:
			var nn := Vector3.UP if lift > 0.0 else Vector3.DOWN
			var f: Object = p if lift > 0.0 else b.k.s("glow") # Underside washed by the battens.
			f.flat(o + x * u0 - t * 9 + Vector3(0, h0 + lift, 0), o + x * u1 - t * 9 + Vector3(0, h1 + lift, 0), o + x * u1 + t * 9 + Vector3(0, h1 + lift, 0), o + x * u0 + t * 9 + Vector3(0, h0 + lift, 0), nn, ROUGH if lift > 0.0 else Vector2(0.3 if q % 2 == 0 else 0.42, 0), Color(0.55, 0.54, 0.5) if lift > 0.0 else Color(0.8, 1.0, 0.88))
		for sg: float in [-1.0, 1.0]: # Neon along the zigzag edge.
			b.k.s("strip_pink" if sg < 0.0 else "strip_cyan").strut(o + x * u0 + t * 9.05 * sg + Vector3(0, h0 + 0.15, 0), o + x * u1 + t * 9.05 * sg + Vector3(0, h1 + 0.15, 0), 0.14, Vector2.ZERO, Color.WHITE)
	var inner: float = b.path.INNER
	var lw: float = b.path.LANE_W
	for sg: float in [-1.0, 1.0]:
		var isles := [0.0, inner + lw * 2.0, w - 1.0]
		for q in isles.size():
			var c := o + x * sg * float(isles[q])
			var post := c + (Vector3.ZERO if q > 0 else t * 2.0)
			p.box(post + Vector3(0, y * 0.5, 0), x * 0.16, Vector3(0, y * 0.5, 0), t * 0.3, METAL, Color(0.5, 0.5, 0.47))
			if q == 0:
				continue
			# Slim booth on an island, lamp-lit, with a striped nose either end.
			p.box(c + Vector3(0, 0.55, 0), x * 0.33, Vector3(0, 0.55, 0), t * 1.4, ROUGH, Color(0.3, 0.09, 0.05))
			b.k.s("glow").box(c + Vector3(0, 1.6, 0), x * 0.3, Vector3(0, 0.5, 0), t * 1.35, Vector2(1.0, 0), TUNGSTEN)
			p.box(c + Vector3(0, 2.25, 0), x * 0.42, Vector3(0, 0.13, 0), t * 1.6, ROUGH, Color(0.5, 0.48, 0.42), true)
			for v: float in [-1.35, -0.45, 0.45, 1.35]:
				p.box(c + t * v + Vector3(0, 1.6, 0), x * 0.34, Vector3(0, 0.55, 0), t * 0.05, METAL, STEEL)
			b.k.face_box(c + Vector3(0, 1.4, 0), x * 0.36, Vector3(0, 1.5, 0), t * 1.6)
			for e: float in [-1.0, 1.0]:
				for v in 4:
					var nose := c + t * e * (2.2 + v * 0.75)
					p.box(nose + Vector3(0, 0.42, 0), x * 0.3, Vector3(0, 0.42 - v * 0.06, 0), t * 0.37, ROUGH, Color(0.62, 0.42, 0.02) if v % 2 == 0 else Color(0.02, 0.02, 0.02))
				b.k.face_box(c + t * e * 3.2 + Vector3(0, 0.5, 0), x * 0.3, Vector3(0, 0.6, 0), t * 1.4)
				b.k.spark(c + t * e * 4.9 + Vector3(0, 1.1, 0), 0.14, Color(1, 0.6, 0.05), 10.0)
		for q in 4: # Green over every open lane, on the side you arrive from.
			var c := o + x * sg * (inner + lw * (q + 0.5)) - t * sg * 9.1 + Vector3(0, y - 0.45, 0)
			p.box(c, x * 0.55, Vector3(0, 0.42, 0), t * 0.12, ROUGH, Color(0.02, 0.02, 0.02), true)
			b.k.s("glow").box(c - t * sg * 0.13, x * 0.2, Vector3(0, 0.2, 0), t * 0.02, Vector2(7, 0), Color(0.1, 1, 0.35))
			for v: float in [-5.0, 0.0, 5.0]: # Fluorescent battens
				b.k.s("strip_white").box(o + x * sg * (inner + lw * (q + 0.5)) + t * v + Vector3(0, y - 0.1, 0), x * 0.9, Vector3(0, 0.04, 0), t * 0.07, Vector2.ZERO, Color.WHITE, true)
			b.out.lamps.append(o + x * sg * (inner + lw * (q + 0.5)) + Vector3(0, y - 1.2, 0) + t * (6.0 if q % 2 == 0 else -6.0))
			b.out.lamp_colors.append(Color(0.85, 1.0, 0.92, 1.0))
		b.k.panel("sign", o + x * sg * 12.0 - t * sg * 9.3 + Vector3(0, y + 3.0, 0), -t * sg, 13.0, 3.25, Kit.shop(30), Color(1.0, 0.25, 0.12, 0.3), 2.8)
		b.k.pool(o + x * sg * 12.0 + Vector3(0, 0.03, 0), x * 13.0, t * 24.0, Color(0.85, 1.0, 0.9), 0.45)
	# Office block at the side, venetian blinds half lit.
	var c := o + x * (w + 15.0)
	var poly := PackedVector2Array()
	for v: Vector2 in [Vector2(-7, -13), Vector2(7, -13), Vector2(7, 13), Vector2(-7, 13)]:
		var q := c + x * v.x + t * v.y
		poly.append(Vector2(q.x, q.z))
	Towers.prism(b.k, poly, 0.0, 0.0, o.y + 7.5, 9.0, 0.35, Color(0.7, 0.66, 0.6, 0.21))
	b.k.panel("sign", c - x * 7.15 + Vector3(0, 6.0, 0), -x, 8.0, 2.0, Kit.shop(31), Color(1, 0.7, 0.3, 0.6), 1.8)

# --- 5. Refinery ---------------------------------------------------------------------------
## Laid out like a real unit: crude column and flare at the back, pipe rack along the road, tanks in front.
static func _refinery(b: Object) -> void:
	var sg: float = -b._water_side()
	var o: Vector3 = b.pt(128, sg * b.s.w[32 + b.E])
	o.y = 0.0
	var t: Vector3 = b.tan_at(128)
	var x: Vector3 = b.right_at(128) * sg
	var p: Object = b.k.s("prop")
	var at := func(a: float, u: float, h := 0.0) -> Vector3: return o + t * a + x * u + Vector3(0, h, 0)
	var pale := Color(0.42, 0.42, 0.4)
	# [along, out, radius, height, platforms]
	for q: Array in [[-46, 84, 3.4, 62, 7], [-30, 92, 2.4, 47, 5], [-18, 80, 1.7, 55, 6], [2, 90, 2.9, 38, 4], [14, 82, 1.4, 44, 5], [58, 88, 2.2, 50, 5], [70, 80, 1.6, 34, 3]]:
		var c: Vector3 = at.call(q[0], q[1])
		cylinder(p, c, q[2], q[2], q[3], Vector2(0.4, 0.7), pale)
		cylinder(p, c + Vector3(0, q[3], 0), q[2], q[2] * 0.3, 2.0, Vector2(0.4, 0.7), pale)
		for v in int(q[4]):
			var y: float = float(q[3]) * (v + 1.0) / q[4]
			cylinder(p, c + Vector3(0, y, 0), q[2] + 1.3, q[2] + 1.3, 0.25, METAL, STEEL, 10)
			for w in 5:
				var a := TAU * w / 5.0 + v
				b.k.spark(c + Vector3(cos(a) * (q[2] + 1.3), y + 1.4, sin(a) * (q[2] + 1.3)), 0.24, MERCURY if (v + w) % 4 == 0 else SODIUM, 9.0)
		p.strut(c + t * (q[2] + 0.6), c + t * (q[2] + 0.6) + Vector3(0, q[3], 0), 0.6, METAL, STEEL)
		if q[3] > 45:
			beacon(b, c + Vector3(0, q[3] + 3.0, 0))
	# Pipe rack: twelve bents, two decks, pipes along the road.
	for q in 13:
		var a := -96.0 + q * 16.0
		for u: float in [44.0, 54.0]:
			p.strut(at.call(a, u), at.call(a, u, 11.0), 0.5, METAL, STEEL)
			b.k.spark(at.call(a, u - 0.4, 10.2), 0.22, SODIUM if q % 3 else MERCURY, 9.0)
		for y: float in [6.5, 10.5]:
			p.strut(at.call(a, 43.0, y), at.call(a, 55.0, y), 0.45, METAL, STEEL)
	for y: float in [7.0, 11.0]:
		for u: float in [44.6, 46.1, 47.9, 49.2, 51.4, 53.2]:
			p.strut(at.call(-96, u, y), at.call(96, u, y), 0.9 if u in [47.9, 51.4] else 0.55, Vector2(0.35, 0.7), pale)
	# Storage: floating-roof tanks and two pressure spheres.
	for q: Array in [[-78, 24, 13.0, 12.0], [-46, 23, 11.0, 11.0], [66, 25, 14.0, 13.0]]:
		var c: Vector3 = at.call(q[0], q[1])
		cylinder(p, c, q[2], q[2], q[3], Vector2(0.6, 0.2), Color(0.55, 0.54, 0.5), 28)
		for w in 9:
			var a := TAU * w / 9.0
			b.k.spark(c + Vector3(cos(a) * q[2], q[3] + 0.9, sin(a) * q[2]), 0.2, SODIUM, 8.0)
	for a: float in [-14.0, 12.0]:
		var c: Vector3 = at.call(a, 24.0, 10.5)
		for lat in 7:
			var p0 := PI * lat / 7.0 - PI * 0.5
			var p1 := PI * (lat + 1) / 7.0 - PI * 0.5
			for q in 16:
				var a0 := TAU * q / 16.0
				var a1 := TAU * (q + 1) / 16.0
				var v := [Vector3(cos(a0) * cos(p0), sin(p0), sin(a0) * cos(p0)), Vector3(cos(a1) * cos(p0), sin(p0), sin(a1) * cos(p0)), Vector3(cos(a1) * cos(p1), sin(p1), sin(a1) * cos(p1)), Vector3(cos(a0) * cos(p1), sin(p1), sin(a0) * cos(p1))]
				p.flat(c + v[0] * 8.0, c + v[1] * 8.0, c + v[2] * 8.0, c + v[3] * 8.0, (v[0] + v[2]).normalized(), Vector2(0.4, 0.3), Color(0.6, 0.59, 0.55))
		for q in 8:
			var a0 := TAU * q / 8.0
			p.strut(c + Vector3(cos(a0) * 7.6, 0, sin(a0) * 7.6), c + Vector3(cos(a0) * 7.6, -10.5, sin(a0) * 7.6), 0.6, METAL, STEEL)
		b.k.spark(c + Vector3(0, 9.3, 0), 0.35, SODIUM, 12.0)
	# Flare: lattice stack, live flame, orange light over everything.
	var fl: Vector3 = at.call(38.0, 128.0)
	for v: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		p.strut(fl + t * v.x * 5.0 + x * v.y * 5.0, fl + Vector3(0, 84, 0) + (t * v.x + x * v.y) * 0.7, 0.45, METAL, STEEL)
	p.strut(fl, fl + Vector3(0, 88, 0), 1.1, METAL, STEEL)
	for q in 5:
		var h := 88.0 + q * 2.6
		var rr: float = [0.9, 1.7, 1.5, 0.9, 0.3][q]
		var lean := x * q * q * 0.28
		b.k.s("glow").box(fl + Vector3(0, h, 0) + lean, t * rr, Vector3(0, 1.4, 0), x * rr, Vector2([14, 13, 10, 7, 4][q], 1), Color(1, 0.55 - q * 0.08, 0.12 - q * 0.02, 0.1 * q), true)
	b.k.spark(fl + Vector3(0, 91, 0), 5.0, Color(1, 0.45, 0.1), 5.0)
	b.k.pool(Vector3(fl.x, 0.07, fl.z), Vector3(110, 0, 0), Vector3(0, 0, 110), Color(1, 0.42, 0.1), 0.5)
	b.k.pool(at.call(0.0, 45.0, 0.06), t * 110.0, x * 45.0, SODIUM, 0.4)
	for q: Array in [[-46, 84, 64], [58, 88, 52], [2, 90, 40], [-90, 70, 10], [30, 70, 12]]:
		b.k.steam(at.call(q[0], q[1], q[2]), 9.0, 30.0, Color(1, 0.55, 0.25, b.r.randf()))
	# Cooling towers at the far end, breathing.
	for a: float in [92.0, 112.0]:
		var c: Vector3 = at.call(a, 96.0)
		cylinder(p, c, 9.0, 6.4, 16.0, ROUGH, CONCRETE, 20)
		cylinder(p, c + Vector3(0, 16, 0), 6.4, 7.2, 6.0, ROUGH, CONCRETE, 20)
		b.k.steam(c + Vector3(0, 21, 0), 16.0, 44.0, Color(1, 0.6, 0.32, b.r.randf()))

# --- 6. Drive-in --------------------------------------------------------------------------
## The Starlite: the screen stands with its picture towards the southbound... and you, coming up on the right.
static func _drivein(b: Object) -> void:
	var w: float = b.s.w[32 + b.E]
	var o: Vector3 = b.pt(168, w + 92.0)
	o.y = 0.0
	var t: Vector3 = b.tan_at(168)
	var x: Vector3 = b.right_at(168)
	var p: Object = b.k.s("prop")
	var face := (-t * 0.93 - x * 0.37).normalized()
	var side := Vector3.UP.cross(face).normalized()
	# Screen tower: 34 x 15 m on a raked timber frame.
	var c := o + Vector3(0, 13.5, 0)
	p.box(c - face * 0.5, side * 18.0, Vector3(0, 8.4, 0), face * 0.4, ROUGH, Color(0.5, 0.49, 0.45), true)
	b.k.panel("screen", c, face, 34.0, 15.0, Rect2(0, 0, 1, 1), Color(1, 1, 1, 0.77))
	for q in 7:
		var u := -16.0 + q * 5.33
		p.strut(o + side * u - face, o + side * u - face + Vector3(0, 21, 0), 0.5, ROUGH, Color(0.2, 0.15, 0.1))
		p.strut(o + side * u - face * 10.0, o + side * u - face + Vector3(0, 19, 0), 0.45, ROUGH, Color(0.2, 0.15, 0.1))
	b.k.pool(o + face * 26.0 + Vector3(0, 0.08, 0), side * 34.0, face * 30.0, Color(0.6, 0.7, 1.0), 0.3)
	# Six curved ramps of cars, about 1986, facing the picture.
	var paints := [Color(0.3, 0.05, 0.04), Color(0.05, 0.1, 0.2), Color(0.45, 0.42, 0.34), Color(0.1, 0.16, 0.1), Color(0.5, 0.5, 0.5), Color(0.24, 0.16, 0.08), Color(0.02, 0.02, 0.025)]
	for row in 6:
		var rad := 38.0 + row * 13.0
		for q in 13:
			var a := (q - 6.0) * 3.4 / rad
			var dir := (face * cos(a) + side * sin(a)).normalized()
			var at := o + dir * rad
			if b.r.randf() < 0.3 or not _off_road(b, at, 6.0):
				continue
			var nose := -dir
			var wide := Vector3.UP.cross(nose)
			var paint: Color = paints[b.r.randi() % 7]
			b.d.s("prop").box(at + Vector3(0, 0.62, 0), wide * 0.84, Vector3(0, 0.3, 0), nose * 2.2, Vector2(0.3, 0.3), paint)
			b.d.s("prop").box(at + Vector3(0, 1.12, 0) - nose * 0.25, wide * 0.7, Vector3(0, 0.25, 0), nose * 1.05, Vector2(0.15, 0.2), Color(0.02, 0.025, 0.03))
			b.d.s("prop").box(at + Vector3(0, 1.38, 0) - nose * 0.3, wide * 0.68, Vector3(0, 0.03, 0), nose * 0.85, Vector2(0.3, 0.3), paint)
			b.d.s("prop").strut(at + wide * 1.7, at + wide * 1.7 + Vector3(0, 1.2, 0), 0.07, METAL, STEEL) # Speaker post
	# Projection booth and snack bar.
	var booth := o + face * 74.0
	var poly := PackedVector2Array()
	for v: Vector2 in [Vector2(-9, -4), Vector2(9, -4), Vector2(9, 4), Vector2(-9, 4)]:
		var q := booth + side * v.x + face * v.y
		poly.append(Vector2(q.x, q.z))
	if _off_road(b, booth, 9.0):
		Towers.prism(b.k, poly, 0.0, 0.0, 3.6, 4.0, 0.1, Color(0.8, 0.7, 0.6, 0.63))
		b.k.s("strip_pink").box(booth + Vector3(0, 3.7, 0), side * 9.1, Vector3(0, 0.06, 0), face * 4.1, Vector2.ZERO, Color.WHITE)
		b.k.spark(booth - face * 4.2 + Vector3(0, 3.0, 0), 0.3, Color(0.8, 0.88, 1.0), 14.0)
	# Roadside marquee: pylon, sign, reader board and an arrow of chasing bulbs.
	var m: Vector3 = b.pt(96, w + 9.0)
	var y0 := m.y
	m.y = 0.0
	var mt: Vector3 = b.tan_at(96)
	var mx: Vector3 = b.right_at(96)
	for u: float in [-4.6, 4.6]:
		p.box(m + mx * u + Vector3(0, (y0 + 13.0) * 0.5, 0), mx * 0.35, Vector3(0, (y0 + 13.0) * 0.5, 0), mt * 0.35, METAL, Color(0.45, 0.42, 0.36))
	p.box(m + Vector3(0, y0 + 9.0, 0), mx * 6.6, Vector3(0, 2.0, 0), mt * 0.4, ROUGH, Color(0.05, 0.06, 0.12), true)
	p.box(m + Vector3(0, y0 + 5.4, 0), mx * 5.4, Vector3(0, 1.2, 0), mt * 0.3, ROUGH, Color(0.4, 0.4, 0.38), true)
	for sg: float in [-1.0, 1.0]:
		b.k.panel("sign", m + Vector3(0, y0 + 9.0, 0) + mt * sg * 0.45, mt * sg, 13.0, 3.25, Kit.shop(29), Color(1.0, 0.2, 0.45, 0.3), 3.0)
		b.k.s("glow").box(m + Vector3(0, y0 + 5.4, 0) + mt * sg * 0.31, mx * 5.2, Vector3(0, 1.05, 0), mt * 0.01, Vector2(0.9, 0), Color(1, 0.93, 0.78))
		for q in 4:
			b.d.s("prop").box(m + Vector3(0, y0 + 5.95 - (q % 2) * 0.95, 0) + mt * sg * 0.33 + mx * (-2.4 + (q / 2) * 4.6), mx * (1.5 - 0.3 * (q % 3)), Vector3(0, 0.22, 0), mt * 0.01, ROUGH, Color(0.03, 0.03, 0.03))
	var arc := [Vector2(-6.6, 11.6), Vector2(-3.0, 14.2), Vector2(2.0, 15.0), Vector2(7.0, 13.2), Vector2(9.6, 9.0), Vector2(9.4, 4.6)]
	for q in arc.size() - 1:
		for v in 6:
			var g: Vector2 = arc[q].lerp(arc[q + 1], v / 6.0)
			b.k.s("glow").box(m + mx * g.x + Vector3(0, y0 + g.y, 0), mx * 0.13, Vector3(0, 0.13, 0), mt * 0.13, Vector2(7, 1), Color(1, 0.75, 0.3, v / 6.0))
	for v: Vector2 in [Vector2(-1.3, 1.4), Vector2(1.3, 1.4)]:
		b.k.s("strip_amber").strut(m + mx * 9.4 + Vector3(0, y0 + 4.2, 0), m + mx * (9.4 + v.x) + Vector3(0, y0 + 4.2 + v.y, 0), 0.24, Vector2.ZERO, Color.WHITE)

# --- 7. The crest ------------------------------------------------------------------------------
## Rock cutting at the top, an old concrete arch over the road, then the whole plain in lights.
static func _crest(b: Object) -> void:
	var p: Object = b.k.s("prop")
	var a := 108.0
	var i: int = int(a / 4.0) + b.E
	var o: Vector3 = b.pt(a, 0)
	var t: Vector3 = b.tan_at(a)
	var x: Vector3 = b.right_at(a)
	var w: float = b.s.w[i] + 9.0
	var n := 18
	# Open-spandrel arch carrying a lane across the cutting.
	var y := func(f: float) -> float: return 3.0 + 10.5 * (1.0 - f * f)
	for q in n:
		var f0 := q / float(n) * 2.0 - 1.0
		var f1 := (q + 1) / float(n) * 2.0 - 1.0
		var c0 := o + x * w * f0 + Vector3(0, y.call(f0), 0)
		var c1 := o + x * w * f1 + Vector3(0, y.call(f1), 0)
		p.box((c0 + c1) * 0.5, (c1 - c0) * 0.52, Vector3(0, 0.55, 0), t * 2.6, ROUGH, CONCRETE * 1.2, true)
		if q % 2 == 0 and absf(f0) > 0.3:
			var top := o + x * w * f0 + Vector3(0, 15.0, 0)
			p.box((c0 + top) * 0.5, x * 0.35, (top - c0) * 0.5, t * 2.2, ROUGH, CONCRETE * 1.2)
	p.box(o + Vector3(0, 15.4, 0), x * (w + 8.0), Vector3(0, 0.5, 0), t * 3.4, ROUGH, CONCRETE * 1.2, true)
	for sg: float in [-1.0, 1.0]:
		for q in 27: # Balustrade
			p.box(o + t * 3.2 * sg + x * lerpf(-w - 7.0, w + 7.0, q / 26.0) + Vector3(0, 16.4, 0), x * 0.16, Vector3(0, 0.5, 0), t * 0.12, ROUGH, CONCRETE * 1.2)
		p.box(o + t * 3.2 * sg + Vector3(0, 17.0, 0), x * (w + 8.0), Vector3(0, 0.13, 0), t * 0.2, ROUGH, CONCRETE * 1.2, true)
		b.k.spark(o + x * sg * 14.0 + Vector3(0, 17.6, 0), 0.3, TUNGSTEN, 11.0)
