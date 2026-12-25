extends RefCounted
## Composes Art Deco hotels on real frontages. Grade 2 is the Ocean Drive row (hand-set entries in SHEET first,
## then drawn variations), 1 the shopping avenues, 0 side streets. Worker-thread safe.

const Geo := preload("res://src/worlds/miami/geo.gd")
const Look := preload("res://src/worlds/miami/look.gd")
const Letters := preload("res://src/worlds/miami/letters.gd")
enum { STEP, ARC, FINS, LANTERN, MAST }        ## Centre motifs.
enum { BLADE, ROOF, CANOPY }                   ## Where the name goes.

const WALLS := ["f5c3c8", "a8dbd3", "f7e6ae", "cbbce4", "f8cda6", "bfe2c3", "afd0ec", "f6f0e2", "f4a593", "e9d3b8", "9fcfd8"]
const TRIMS := ["fbf6ea", "ee8fa4", "58b5b3", "f2c25c", "9b84c9", "ef8b64", "6fb48a", "6d9fcf"]
const NEONS := ["neon_pink", "neon_aqua", "neon_lemon", "neon_violet", "neon_coral", "neon_mint"]
const GENERIC := ["HOTEL", "APTS", "CAFE", "BAR", "VACANCY", "DINER", "RECORDS", "BAKERY", "DISCO", "ROOMS", "DELI", "SWIM", "LOUNGE", "BOLERO", "FLORIST", "BARBER", "BILLIARDS", "OPEN"]
## The hand-set row, 5th Street to 15th: name, motif, sign place, wall, trim, accent, neon a, neon b, corner radius, porch.
const SHEET := [
	["CORALINE", ARC, BLADE, "f5b9c0", "fbf6ea", "58b5b3", "neon_pink", "neon_aqua", 2.4, "canopy"],
	["HALCYON", FINS, ROOF, "f6f0e2", "58b5b3", "ee8fa4", "neon_aqua", "neon_aqua", 0.0, "umbrella"],
	["THE PALOMAR", STEP, BLADE, "f7e6ae", "fbf6ea", "ef8b64", "neon_lemon", "neon_coral", 0.9, "awning"],
	["MOONRAY", LANTERN, CANOPY, "a8dbd3", "fbf6ea", "9b84c9", "neon_violet", "neon_aqua", 3.0, "canopy"],
	["EL COMETA", MAST, BLADE, "cbbce4", "fbf6ea", "f2c25c", "neon_violet", "neon_pink", 1.4, "umbrella"],
	["SEAGLASS", ARC, ROOF, "bfe2c3", "f6f0e2", "58b5b3", "neon_mint", "neon_aqua", 2.8, "canopy"],
	["CAPRICE", STEP, BLADE, "f8cda6", "fbf6ea", "ee8fa4", "neon_coral", "neon_pink", 0.0, "awning"],
	["STARLIGHT", LANTERN, ROOF, "afd0ec", "fbf6ea", "f2c25c", "neon_aqua", "neon_lemon", 2.2, "umbrella"],
	["MARISOL", FINS, BLADE, "f4a593", "fbf6ea", "6d9fcf", "neon_pink", "neon_lemon", 1.0, "canopy"],
	["TROPICALE", MAST, CANOPY, "f6f0e2", "f2c25c", "ef8b64", "neon_lemon", "neon_mint", 2.6, "umbrella"],
	["NEPTUNE", STEP, ROOF, "9fcfd8", "fbf6ea", "6d9fcf", "neon_aqua", "neon_violet", 1.8, "canopy"],
	["BELMAR", ARC, BLADE, "f5c3c8", "f7e6ae", "9b84c9", "neon_violet", "neon_pink", 3.2, "awning"],
	["LA PERLA", LANTERN, BLADE, "fbf3dc", "ee8fa4", "58b5b3", "neon_pink", "neon_aqua", 1.2, "umbrella"],
	["SANDPIPER", FINS, ROOF, "f7e6ae", "6fb48a", "ef8b64", "neon_mint", "neon_lemon", 2.0, "canopy"],
]
const NAMES := ["AZURELLE", "SOLANA", "ORCHIDEA", "MIRADA", "THE GULL", "CASBAH", "TIDEWATER", "BONITA", "THE REEF", "PALMERA", "VISCOUNT", "LA RIVA", "CORSAIR", "NOCTURNE",
	"ALHAMBRA", "SERENA", "THE MAMBO", "PELICANO", "SUNRAY", "ALOUETTE", "CABANA", "RIVOLI", "THE DUNES", "ESTRELLA", "MONTEREY", "LIDO", "PARADISO", "AVION", "SIESTA", "THE CORONET", "FLAMENCO", "TANGIER"]

var k: Geo
var rng := RandomNumberGenerator.new()
var w := 0.0
var fh := 3.25
var gh := 3.9
var top := 0.0
var wall_c := Color.WHITE
var trim_c := Color.WHITE
var acc_c := Color.WHITE
var na := "neon_pink"
var nb := "neon_aqua"

func pick(a: Array) -> Variant:
	return a[rng.randi() % a.size()]

func lamp() -> Color:
	var r := rng.randf()
	if r < 0.72: return Color(1.0, lerpf(0.52, 0.68, rng.randf()), lerpf(0.20, 0.36, rng.randf()))
	if r < 0.88: return Color(0.80, 1.0, 0.72)
	return Color(0.42, 0.62, 1.0)

## h: one entry of places.json "hotels". index: position along Ocean Drive, or -1.
func build(kit: Geo, h: Dictionary, ground: float, index: int) -> void:
	k = kit
	rng.seed = int(h.s) * 7919 + 13
	k.frame(Vector3(h.o[0], ground, h.o[1]), Vector3(h.n[0], 0, h.n[1]))
	w = h.w
	var grade: int = h.k
	var floors: int = h.f
	var e: Array
	if index >= 0 and w > 11.0 and index % 3 != 2 and index / 3 * 2 + index % 3 < SHEET.size():
		e = SHEET[index / 3 * 2 + index % 3]
	else:
		var a: String = pick(NEONS)
		e = [NAMES[(index if index >= 0 else rng.randi()) % NAMES.size()], rng.randi() % 5, rng.randi() % 3, pick(WALLS), pick(TRIMS), pick(TRIMS), a, pick(NEONS), pick([0.0, 0.0, 1.2, 2.0, 2.8]), pick(["canopy", "awning", "umbrella"])]
	wall_c = Look.lin(e[3])
	trim_c = Look.lin(e[4])
	acc_c = Look.lin(e[5])
	na = e[6]
	nb = e[7]
	fh = 3.15 + rng.randf() * 0.25
	gh = 3.9 if grade > 0 else 3.4
	var rc: float = minf(e[8], w * 0.2)
	var base := 0.45 if grade == 2 else 0.12
	top = gh + fh * (floors - 1) + 0.9
	var lit := grade == 2 or rng.randf() < (0.55 if grade == 1 else 0.16)
	_body(h.p, rc, floors, grade)
	var hw := w * 0.5
	# The street face, with rounded shoulders on some.
	var face := PackedVector2Array([Vector2(-hw, -1.7)])
	if rc > 0.1:
		face.append_array(Geo.arc(-hw + rc, 0.25 - rc, rc, PI, PI * 0.5, 7))
		face.append_array(Geo.arc(hw - rc, 0.25 - rc, rc, PI * 0.5, 0.0, 7))
	else:
		face.append_array([Vector2(-hw, 0.25), Vector2(hw, 0.25)])
	face.append(Vector2(hw, -1.7))
	k.wall(face, 0.0, top, wall_c, true)
	var cap := face.duplicate()
	k.plate(cap, top, trim_c)
	k.ledge(face, top - 0.18, top + 0.02, 0.10, trim_c)
	# Speed lines.
	var bands := 3 if grade > 0 else 1
	for i in bands:
		k.ledge(face, top - 0.52 - i * 0.2, top - 0.44 - i * 0.2, 0.06, acc_c)
	k.ledge(face, gh - 0.28, gh - 0.1, 0.08, acc_c)
	var cw := clampf(w * 0.24, 2.6, 6.4)
	var wings := _split(face, cw * 0.5)
	_windows(wings, floors, grade, rc)
	if lit:
		for p in wings:
			k.neon_line(p, top + 0.10, 0.14, na, 1.0, 1.0, -1.0)
		if grade == 2:
			for f in range(1, floors):
				for p in wings:
					k.neon_line(p, gh + f * fh - 0.42, 0.60, nb if f % 2 == 1 else na, 0.0)
					_under(p, gh + f * fh - 0.46, nb if f % 2 == 1 else na)
	_centre(e[1], cw, floors, grade, lit)
	_ground_floor(cw, base, grade, e[9], h.gap)
	_sign(e[0], e[2], cw, grade, lit, h.gap)

## Neon hidden on the lip of an eyebrow washes the wall under it.
func _under(p: PackedVector2Array, y: float, mat: String) -> void:
	var q := Geo.offset(p, 0.03)
	for i in q.size() - 1:
		k.halo(k.at(q[i].x, y, q[i].y), k.at(q[i + 1].x, y, q[i + 1].y), Vector3.UP * 1.7, Look.NEON[mat], 0.75, -1.0)

## Cuts the street face at the centre bay: [left wing, right wing], both left to right.
func _split(face: PackedVector2Array, half: float) -> Array[PackedVector2Array]:
	var l := PackedVector2Array()
	var r := PackedVector2Array()
	for q in face:
		if q.y < -1.6: continue
		if q.x < 0.0: l.append(q)
		else: r.append(q)
	l.append(Vector2(-half, 0.25))
	r.insert(0, Vector2(half, 0.25))
	return [l, r]

## The real footprint behind the face: plain walls, side windows, flat roof with a parapet and plant.
func _body(p: Array, rc: float, floors: int, grade: int) -> void:
	var poly := PackedVector2Array()
	for q in p:
		var v := Vector2(q[0], minf(q[1], -maxf(1.5, rc)))
		if poly.is_empty() or poly[poly.size() - 1].distance_to(v) > 0.05: poly.append(v)
	if poly.size() < 3: return
	if poly[0].distance_to(poly[poly.size() - 1]) < 0.05: poly.remove_at(poly.size() - 1)
	var hb := top - 0.35
	var cw := Geometry2D.is_polygon_clockwise(poly)
	var side := wall_c.lerp(Color(0.8, 0.76, 0.68), 0.35)
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var d := b - a
		var l := d.length()
		if l < 0.1: continue
		d /= l
		var n := Vector2(-d.y, d.x) if cw else Vector2(d.y, -d.x)
		k.wall(PackedVector2Array([a, b]) if n.dot(Vector2(-d.y, d.x)) > 0.0 else PackedVector2Array([b, a]), 0.0, hb, side, true)
		if l < 3.4 or n.y > 0.7: continue
		var bays := int(l / 3.3)
		for f in floors:
			for j in bays:
				if rng.randf() < 0.12: continue
				var q := a + d * l * (j + 0.5) / bays
				k.pane(q.x, q.y, n.x, n.y, 1.3, (gh if f > 0 else 0.0) + maxi(f - 1, 0) * fh + 1.0, 1.35, lamp(), rng.randf())
	k.plate(poly, hb - 0.3, Color(0.42, 0.42, 0.40))
	if grade > 0:
		var b := rng.randf_range(-0.25, 0.25) * w
		k.block(b - 1.3, b + 1.3, hb - 0.3, hb + 1.7, -6.5, -4.0, side)

func _windows(wings: Array[PackedVector2Array], floors: int, grade: int, _rc: float) -> void:
	var tall := 1.45 + 0.2 * (rng.randi() % 2)
	var pw: float = pick([1.5, 1.8, 2.2])
	for p in wings:
		var total := 0.0
		for i in p.size() - 1: total += p[i].distance_to(p[i + 1])
		var n := maxi(1, int(total / (pw + 0.95)))
		for f in range(1, floors):
			var y := gh + (f - 1) * fh + 0.95
			for j in n:
				var want := total * (j + 0.5) / n
				for i in p.size() - 1:
					var l := p[i].distance_to(p[i + 1])
					if want > l:
						want -= l
						continue
					var d := (p[i + 1] - p[i]) / l
					var q := p[i] + d * want
					var pane_w := minf(pw, maxf(l * 1.0, 0.85)) if l < pw else pw
					k.pane(q.x, q.y, -d.y, d.x, pane_w, y, tall, lamp(), rng.randf())
					break
			# Eyebrow.
			if grade > 0 or f % 2 == 1:
				k.ledge(p, y + tall + 0.12, y + tall + 0.28, 0.55 if grade == 2 else 0.42, trim_c)

func _centre(motif: int, cw: float, floors: int, grade: int, lit: bool) -> void:
	var h := cw * 0.5
	var z := 0.7
	var up := top + (1.0 if grade < 2 else 1.7) + rng.randf() * 0.6
	var mid := gh + 0.1
	var tw := cw * 0.42
	match motif:
		STEP:
			for i in 3:
				var f := 1.0 - i * 0.27
				k.block(-h * f, h * f, mid if i > 0 else gh - 0.1, up + i * 0.55, 0.0, z + 0.16 * i, trim_c if i % 2 == 0 else acc_c)
				if lit:
					var ztop := z + 0.16 * i
					k.neon_up(-h * f + 0.1, ztop, mid + 0.5, up + i * 0.55 - 0.05, na if i == 0 else nb)
					k.neon_up(h * f - 0.1, ztop, mid + 0.5, up + i * 0.55 - 0.05, na if i == 0 else nb)
					k.tube(PackedVector3Array([k.at(-h * f + 0.1, up + i * 0.55 - 0.05, ztop + 0.07), k.at(h * f - 0.1, up + i * 0.55 - 0.05, ztop + 0.07)]), na if i == 0 else nb)
			z += 0.32
		ARC:
			k.block(-h, h, gh - 0.1, up - 0.4, 0.0, z, trim_c)
			var a := Geo.arc(0, 0, h, PI, 0.0, 14)
			var f := k.s("stucco")
			for i in a.size() - 1:
				var q := a[i]
				var r := a[i + 1]
				f.flat(k.at(0, up - 0.4, z), k.at(q.x, up - 0.4 + q.y, z), k.at(r.x, up - 0.4 + r.y, z), k.at(0, up - 0.4, z), k.fn, Geo.MATTE, trim_c)
				f.flat(k.at(q.x, up - 0.4 + q.y, 0), k.at(r.x, up - 0.4 + r.y, 0), k.at(r.x, up - 0.4 + r.y, z), k.at(q.x, up - 0.4 + q.y, z), (k.fu * (q.x + r.x) + Vector3.UP * (q.y + r.y)).normalized(), Geo.MATTE, acc_c)
			if lit:
				for g in [0.94, 0.68, 0.42]:
					var pts := PackedVector3Array([k.at(-h * g, mid + 0.6, z + 0.07)])
					for q in a: pts.append(k.at(q.x * g, up - 0.4 + q.y * g, z + 0.07))
					pts.append(k.at(h * g, mid + 0.6, z + 0.07))
					k.tube(pts, na if g != 0.68 else nb)
					k.halo(pts[0], k.at(-h * g, up - 0.4, z + 0.02), k.fu * 0.6, Look.NEON[na if g != 0.68 else nb])
					k.halo(k.at(h * g, mid + 0.6, z + 0.02), k.at(h * g, up - 0.4, z + 0.02), k.fu * 0.6, Look.NEON[na if g != 0.68 else nb])
		FINS:
			k.block(-h, h, gh - 0.1, up - 0.7, 0.0, z - 0.25, wall_c.lerp(trim_c, 0.6))
			for x: float in [-0.62, 0.0, 0.62]:
				var hi := up + (1.5 if x == 0.0 else 0.5)
				k.block(x * h - 0.14, x * h + 0.14, gh - 0.4, hi, 0.0, z + 0.45, trim_c)
				if lit:
					k.tube(PackedVector3Array([k.at(x * h, gh, z + 0.52), k.at(x * h, hi + 0.08, z + 0.52), k.at(x * h, hi + 0.08, 0.0)]), na if x == 0.0 else nb, 0.045)
					k.halo(k.at(x * h, gh, z - 0.23), k.at(x * h, up - 0.7, z - 0.23), k.fu * 0.95, Look.NEON[na if x == 0.0 else nb])
			z -= 0.25
		LANTERN:
			k.block(-h, h, gh - 0.1, top + 0.5, 0.0, z, trim_c)
			k.column(0, 0.0, top + 0.5, up + 1.6, h * 0.72, h * 0.72, wall_c, "stucco", 16)
			k.column(0, 0.0, up + 1.6, up + 2.4, h * 0.5, h * 0.5, Color(1, 1, 1), "stucco", 16)
			k.column(0, 0.0, up + 2.4, up + 4.4, 0.12, 0.02, trim_c, "stucco", 6)
			if lit:
				for i in 4: k.ring(0, 0, top + 0.8 + i * (up + 1.0 - top) / 4.0, h * 0.76, na if i % 2 == 0 else nb, 16, 0.045)
				k.ring(0, 0, up + 1.75, h * 0.55, na, 16, 0.05)
				k.ring(0, 0, up + 2.2, h * 0.55, na, 16, 0.05)
				k.neon_up(-h + 0.12, z, mid + 0.5, top + 0.4, nb)
				k.neon_up(h - 0.12, z, mid + 0.5, top + 0.4, nb)
		_:
			k.block(-h, h, gh - 0.1, up, 0.0, z, trim_c)
			for i in 5: k.block(-h - 0.04, h + 0.04, up - 0.45 - i * 0.22, up - 0.37 - i * 0.22, z, z + 0.08, acc_c)
			k.column(0, z * 0.5, up, up + 5.0, 0.07, 0.04, Color(0.8, 0.8, 0.8), "stucco", 6)
			k.column(0, z * 0.5, up + 5.0, up + 5.25, 0.14, 0.14, Color(0.9, 0.7, 0.3), "stucco", 8, Geo.CHROME)
			if lit:
				k.tube(PackedVector3Array([k.at(-h + 0.1, gh + 0.4, z + 0.07), k.at(-h + 0.1, up - 0.12, z + 0.07), k.at(h - 0.1, up - 0.12, z + 0.07), k.at(h - 0.1, gh + 0.4, z + 0.07)]), na)
				k.halo(k.at(-h + 0.1, gh + 0.4, z + 0.02), k.at(-h + 0.1, up - 0.2, z + 0.02), k.fu * 0.7, Look.NEON[na])
				k.halo(k.at(h - 0.1, gh + 0.4, z + 0.02), k.at(h - 0.1, up - 0.2, z + 0.02), k.fu * 0.7, Look.NEON[na])
				k.ring(0, z * 0.5, up + 5.1, 0.24, nb, 10, 0.03)
	# Portholes or a stair window up the middle.
	if motif == MAST or motif == LANTERN:
		for f in range(1, floors):
			k.pane(0, z + 0.02, 0, 1, tw, gh + (f - 1) * fh + 1.0, 1.4, lamp(), rng.randf())
	elif motif == STEP or motif == ARC:
		for f in range(1, floors):
			var y := gh + (f - 0.45) * fh
			var pts := PackedVector3Array()
			var r := 0.5
			var n0 := k.s("glass")
			for i in 13: pts.append(k.at(cos(TAU * i / 12) * r, y + sin(TAU * i / 12) * r, z + 0.05))
			var l := Color(Look.WARM, 0.031)
			for i in range(0, 12, 2):
				n0.quad(k.at(0, y, z + 0.03), pts[i], pts[i + 1], pts[i + 2], k.fn, Vector2(0.5, 0.5), Vector2(0.4, 0.5), Vector2(0.5, 0.6), Vector2(0.6, 0.5), Vector2(2, 2), l)
			k.tube(pts, "stucco", 0.07)

func _ground_floor(cw: float, base: float, grade: int, porch: String, gap: float) -> void:
	var hw := w * 0.5
	var warm := Color(1.0, 0.66, 0.34)
	if grade == 0:
		for x: float in [-hw * 0.55, hw * 0.55]:
			k.pane(x, 0.27, 0, 1, minf(2.0, hw * 0.6), 0.95, 1.5, lamp(), rng.randf())
		k.pane(0, 0.75, 0, 1, 1.5, 0.1, 2.5, warm, 0.5)
		k.block(-1.1, 1.1, 2.75, 2.9, 0.2, 1.5, trim_c)
		return
	# Glazed lobby and shops between piers.
	var y0 := base
	var gl := gh - 0.95 - base
	var n := maxi(1, int((hw - cw * 0.5) / 3.4))
	for sd: float in [-1.0, 1.0]:
		var span := (hw - cw * 0.5 - 0.5) / n
		for i in n:
			var x := sd * (cw * 0.5 + 0.2 + span * (i + 0.5))
			k.pane(x, 0.27, 0, 1, span - 0.45, y0 + 0.25, gl - 0.15, warm if grade == 2 or rng.randf() < 0.6 else lamp(), rng.randf())
	# Entrance: a lit recess with a pair of doors.
	k.pane(0, 0.76 if grade == 2 else 0.74, 0, 1, minf(cw - 0.6, 3.2), y0, gl - 0.05, warm.lerp(Color.WHITE, 0.15), 0.37)
	k.block(-cw * 0.5, -cw * 0.5 + 0.3, 0.0, gh - 0.1, 0.0, 0.72, trim_c)
	k.block(cw * 0.5 - 0.3, cw * 0.5, 0.0, gh - 0.1, 0.0, 0.72, trim_c)
	if grade == 1:
		# Striped shop awnings.
		var depth := minf(1.5, gap - 0.4)
		if depth > 0.7 and rng.randf() < 0.75:
			var stripes := int(w / 0.8)
			for i in stripes:
				var a := lerpf(-hw + 0.2, hw - 0.2, float(i) / stripes)
				var b := lerpf(-hw + 0.2, hw - 0.2, float(i + 1) / stripes)
				var c := acc_c if i % 2 == 0 else Color(0.85, 0.82, 0.74)
				var nn := (Vector3.UP * depth + k.fn * 0.7).normalized()
				k.s("stucco").flat(k.at(a, 3.4, 0.3), k.at(b, 3.4, 0.3), k.at(b, 2.7, 0.3 + depth), k.at(a, 2.7, 0.3 + depth), nn, Geo.MATTE, c)
				k.s("stucco").flat(k.at(a, 3.38, 0.3), k.at(b, 3.38, 0.3), k.at(b, 2.68, 0.3 + depth), k.at(a, 2.68, 0.3 + depth), -nn, Geo.MATTE, c * 0.6)
				k.block(a, b, 2.45, 2.7, 0.28 + depth, 0.31 + depth, c)
		k.pool(k.at(0, 0.18, 1.5), k.fu * hw, k.fn * 2.4, warm, 0.10)
		return
	# Terrazzo porch with cafe tables.
	var pd := clampf(gap - 2.3, 1.6, 4.4)
	var tz: Color = Look.lin(pick(["d9c7b0", "c9d6cc", "dcb9ae", "cfc9d8"]))
	k.s("terrazzo").box(k.at(0, base * 0.5, 0.25 + pd * 0.5), k.fu * hw, Vector3.UP * base * 0.5, k.fn * pd * 0.5, Vector2.ZERO, tz)
	k.face_box(k.at(0, base * 0.5, 0.25 + pd * 0.5), k.fu * hw, Vector3.UP * base * 0.5, k.fn * pd * 0.5)
	for i in 2: k.s("terrazzo").box(k.at(0, base * (0.5 - i * 0.3) * 0.5, 0.25 + pd + 0.2 + i * 0.3), k.fu * (1.4 + i * 0.2), Vector3.UP * base * (0.6 - i * 0.3) * 0.5, k.fn * 0.2, Vector2.ZERO, tz)
	var edge := 0.25 + pd
	for sd: float in [-1.0, 1.0]:
		k.block(minf(sd * 1.8, sd * hw), maxf(sd * 1.8, sd * hw), base, base + 0.62, edge - 0.2, edge, wall_c, "stucco", true)
		k.block(minf(sd * 1.7, sd * hw), maxf(sd * 1.7, sd * hw), base + 0.62, base + 0.70, edge - 0.25, edge + 0.05, trim_c)
		k.block(sd * 1.8 - 0.22, sd * 1.8 + 0.22, base, base + 1.0, edge - 0.32, edge + 0.12, trim_c)
		k.column(sd * 1.8, edge - 0.1, base + 1.0, base + 1.34, 0.17, 0.17, Color(1.0, 0.72, 0.42), "glow", 8, Vector2(3.0, 0))
	if porch == "canopy":
		var c := PackedVector2Array([Vector2(-hw + 0.3, 0.2)])
		c.append_array(Geo.arc(-hw + 1.5, edge - 1.0, 1.2, PI, PI * 0.5, 5))
		c.append_array(Geo.arc(hw - 1.5, edge - 1.0, 1.2, PI * 0.5, 0.0, 5))
		c.append(Vector2(hw - 0.3, 0.2))
		k.wall(c, 3.25, 3.52, trim_c)
		k.plate(c, 3.52, trim_c)
		k.plate(c, 3.25, trim_c.lerp(Color(1.0, 0.75, 0.5), 0.3), "stucco", false, Geo.MATTE, true)
		k.neon_line(c, 3.40, 0.07, nb, 0.5)
		k.neon_line(c, 3.22, -0.1, na, 0.0)
		var m := maxi(2, int(w / 5.0))
		for i in m:
			var x := lerpf(-hw + 0.9, hw - 0.9, float(i) / (m - 1))
			if absf(x) > 1.4: k.column(x, edge - 0.45, base, 3.25, 0.13, 0.13, trim_c, "stucco", 8)
	elif porch == "awning":
		var seg := int(w / 0.7)
		for i in seg:
			var a := lerpf(-hw + 0.1, hw - 0.1, float(i) / seg)
			var b := lerpf(-hw + 0.1, hw - 0.1, float(i + 1) / seg)
			var c := acc_c if i % 2 == 0 else Color(0.88, 0.85, 0.78)
			var nn := (Vector3.UP * (edge - 0.3) + k.fn * 0.8).normalized()
			k.s("stucco").flat(k.at(a, 3.7, 0.28), k.at(b, 3.7, 0.28), k.at(b, 2.9, edge), k.at(a, 2.9, edge), nn, Geo.MATTE, c)
			k.s("stucco").flat(k.at(a, 3.68, 0.28), k.at(b, 3.68, 0.28), k.at(b, 2.88, edge), k.at(a, 2.88, edge), -nn, Geo.MATTE, c * 0.7)
			k.block(a, b, 2.62, 2.9, edge - 0.02, edge + 0.01, c)
		k.neon_line(PackedVector2Array([Vector2(-hw + 0.1, edge), Vector2(hw - 0.1, edge)]), 2.58, 0.02, nb, 0.0)
	# Tables, chairs, candles; umbrellas in the open.
	var tables := int((hw - 2.2) / 2.1)
	for sd: float in [-1.0, 1.0]:
		for i in tables:
			_table(sd * (2.9 + i * 2.1), 0.25 + pd * 0.55 + rng.randf_range(-0.25, 0.25), base, porch == "umbrella" and i % 2 == 0)
	k.pool(k.at(0, base + 0.02, 0.25 + pd * 0.5), k.fu * hw, k.fn * pd * 0.62, warm, 0.34)
	k.pool(k.at(0, 0.17, edge + 1.2), k.fu * hw * 1.05, k.fn * 2.6, Look.NEON[na], 0.24)

func _table(x: float, z: float, y: float, umbrella: bool) -> void:
	k.column(x, z, y, y + 0.72, 0.035, 0.035, Color(0.1, 0.1, 0.1), "stucco", 4, Geo.CHROME, false)
	k.column(x, z, y + 0.72, y + 0.75, 0.38, 0.38, Color(0.75, 0.75, 0.72), "stucco", 9)
	k.column(x, z, y + 0.75, y + 0.86, 0.035, 0.03, Color(1.0, 0.55, 0.18), "glow", 5, Vector2(5.0, 1))
	for a: float in [0.4, 2.4, 4.4]:
		var c := Vector2(x + cos(a + x) * 0.68, z + sin(a + x) * 0.68)
		var col := acc_c if a > 1.0 else trim_c
		k.block(c.x - 0.2, c.x + 0.2, y + 0.42, y + 0.46, c.y - 0.2, c.y + 0.2, col)
		var o := Vector2(cos(a + x), sin(a + x)) * 0.2
		var t := Vector2(-o.y, o.x)
		k.s("stucco").flat(k.at(c.x + o.x - t.x, y + 0.45, c.y + o.y - t.y), k.at(c.x + o.x + t.x, y + 0.45, c.y + o.y + t.y), k.at(c.x + o.x + t.x, y + 0.86, c.y + o.y + t.y), k.at(c.x + o.x - t.x, y + 0.86, c.y + o.y - t.y), k.dir(-o.x, -o.y), Geo.MATTE, col)
		k.block(c.x - 0.17, c.x + 0.17, y, y + 0.42, c.y - 0.015, c.y + 0.015, Color(0.12, 0.12, 0.12))
	if umbrella:
		k.column(x, z, y + 0.75, y + 2.5, 0.025, 0.025, Color(0.8, 0.78, 0.7), "stucco", 4, Geo.MATTE, false)
		var f := k.s("stucco")
		for i in 8:
			var a := TAU * i / 8
			var b := TAU * (i + 1) / 8
			var c := acc_c if i % 2 == 0 else Color(0.9, 0.87, 0.8)
			var nn := (k.dir(cos((a + b) * 0.5), sin((a + b) * 0.5)) * 0.35 + Vector3.UP).normalized()
			var p := [k.at(x, y + 2.55, z), k.at(x + cos(a) * 1.25, y + 2.12, z + sin(a) * 1.25), k.at(x + cos(b) * 1.25, y + 2.12, z + sin(b) * 1.25)]
			f.flat(p[0], p[1], p[2], p[0], nn, Geo.MATTE, c)
			f.flat(p[0], p[1], p[2], p[0], -nn, Geo.MATTE, c * 0.6)

func _sign(title: String, place: int, cw: float, grade: int, lit: bool, gap: float) -> void:
	if grade == 0:
		if lit: Letters.write(k, pick(["APTS", "ROOMS", "VACANCY"]), k.at(-1.0, 2.98, 0.9), k.fu, Vector3.UP, 0.34, pick(NEONS), 0.022)
		return
	if grade == 1:
		title = pick(GENERIC)
		if not lit: return
		place = BLADE if rng.randf() < 0.6 and gap > 1.6 else ROOF
	var hot := na if grade == 2 else pick(NEONS) as String
	if place == BLADE and (title.length() <= 9 or grade == 1):
		# A fin standing out from the wall, read from both directions along the street.
		var reach := 1.25 if grade == 2 else 0.95
		var pitch := minf(1.12, (top + 1.6 - gh - 0.6) / title.length())
		var size := pitch * 0.76
		var hi := gh + 0.7 + pitch * title.length()
		var bx := 0.0 if grade == 2 else pick([-1.0, 1.0]) as float * w * 0.34
		var z0 := 0.95
		k.block(bx - 0.13, bx + 0.13, gh + 0.3, hi + 0.5, z0, z0 + reach, acc_c.lerp(Color(0.05, 0.05, 0.07), 0.55), "stucco", false, Geo.GLOSS)
		k.block(bx - 0.17, bx + 0.17, hi + 0.5, hi + 0.62, z0 - 0.1, z0 + reach + 0.1, trim_c)
		for sd: float in [-1.0, 1.0]:
			var face := k.at(bx + sd * 0.18, 0, z0 + reach * 0.5)
			Letters.stack(k, title.replace(" ", "*"), face + Vector3.UP * (hi + 0.25), k.fn * -sd, size, pitch, hot, 0.034)
			var a := bx + sd * 0.16
			k.tube(PackedVector3Array([k.at(a, gh + 0.42, z0 + 0.08), k.at(a, hi + 0.4, z0 + 0.08), k.at(a, hi + 0.4, z0 + reach - 0.08), k.at(a, gh + 0.42, z0 + reach - 0.08), k.at(a, gh + 0.42, z0 + 0.08)]), nb, 0.022)
			k.halo(k.at(a - sd * 0.02, gh + 0.3, z0 + reach * 0.5), k.at(a - sd * 0.02, hi + 0.5, z0 + reach * 0.5), k.fn * reach * 0.5, Look.NEON[hot], 0.9)
		return
	var size := 1.25 if place == ROOF else 0.62
	if grade == 1: size = 0.62
	size = minf(size, (w - 1.5) / Letters.width(title))
	var tw := Letters.width(title) * size
	if place == ROOF and grade == 2:
		var y := top + 0.45
		for i in 5: k.block(lerpf(-tw, tw, i / 4.0) * 0.5 - 0.04, lerpf(-tw, tw, i / 4.0) * 0.5 + 0.04, top, y + size * 0.9, 0.95, 1.0, Color(0.12, 0.12, 0.13), "prop", false, Geo.CHROME)
		k.block(-tw * 0.5, tw * 0.5, y - 0.12, y - 0.06, 0.95, 1.02, Color(0.12, 0.12, 0.13), "prop", false, Geo.CHROME)
		Letters.write(k, title, k.at(-tw * 0.5, y, 1.12), k.fu, Vector3.UP, size, hot, 0.05)
	else:
		var z := 0.32 if grade == 1 else 0.25 + clampf(gap - 2.3, 1.6, 4.4) - 0.1
		var y := gh - 0.72 if grade == 1 else 3.62
		if grade == 1: k.block(-tw * 0.5 - 0.2, tw * 0.5 + 0.2, y - 0.14, y + size + 0.14, 0.25, 0.80, acc_c.lerp(Color(0.04, 0.04, 0.06), 0.7), "stucco", false, Geo.GLOSS)
		Letters.write(k, title, k.at(-tw * 0.5, y, z + (0.55 if grade == 1 else 0.0)), k.fu, Vector3.UP, size, hot, 0.034)
