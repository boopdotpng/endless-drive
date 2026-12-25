class_name VegasPieces
## Hand-made stops that belong to this map only. Same frame and result as RoadsideKit.build(): origin on the ground in the
## middle of the road-facing edge, +Z looks at the road. Thread-safe. Every name is invented.
const M := preload("res://src/roadside/roadside_mesh.gd")
const KINDS := ["stateline", "chapel", "pawn", "front", "roadsign", "billboard"]
const GOLD := Color("ffc24a")
const PINK := Color("ff3a8c")
const RED := Color("ff2a2a")
const CYAN := Color("25d8ff")
const WHITE := Color("fff0d8")
const GREEN := Color("38ff9a")
const VIOLET := Color("9a4aff")
const CHAPELS := [["Two Hearts", "WEDDING CHAPEL"], ["Moonlight Vows", "OPEN ALL NIGHT"], ["Little Dove", "CHAPEL"], ["I Do! I Do!", "WEDDINGS"], ["Forever Now", "DRIVE THRU"], ["Cupid's Exit", "NO WAITING"]]
const PAWNS := [["PAWN", "GOLD * GUITARS * TV"], ["LOANS", "OPEN 24 HOURS"], ["PAWN", "WE BUY RINGS"], ["BAIL BONDS", "ANY HOUR"], ["TATTOO", "WALK INS"], ["SOUVENIRS", "DICE * CARDS * LUCK"]]
const FRONTS := [["Gilded Ace", "SLOTS", "CASINO"], ["BONANZA BELL", "KENO", "LOOSE SLOTS"], ["The Marigold", "POKER", "COCKTAILS"], ["RED DICE", "CRAPS", "STEAK & EGGS"], ["Nickel Queen", "SLOTS", "NICKELS"], ["SUNSET CLUB", "BINGO", "PRIME RIB"], ["Horseman's", "FARO", "WHISKEY"]]

static func build(kind: String, param: String, seed_v: int, lod: int, w := 0.0, h := 0.0) -> Dictionary:
	var m := RoadsideMesh.new(lod)
	var r := RandomNumberGenerator.new()
	r.seed = hash([seed_v, kind])
	match kind:
		"stateline": _stateline(m)
		"chapel": _chapel(m, r)
		"pawn": _pawn(m, r)
		"front": _front(m, r, w, h)
		"roadsign": _roadsign(m, param)
		"billboard": _billboard(m, r, param)
	return {"surfaces": m.arrays(), "size": Vector2(w, 0), "solids": m.solids, "name": kind}

static func _ground(m: RoadsideMesh, w: float, d: float) -> void:
	m.box(Vector3(-w / 2, -2.5, -d), Vector3(w / 2, 0.0, 0.0), M.ASPHALT, Color("5a5753"), 0.0, "y")

static func _shop(m: RoadsideMesh, x0: float, y0: float, x1: float, y1: float, z: float, col: Color, style := 0.5) -> void:
	m.quad(Vector3(x0, y0, z), Vector3(x1, y0, z), Vector3(x1, y1, z), Vector3(x0, y1, z), M.SHOP, Color(col, style), x1 - x0, Vector2(0, y0), false)

static func _window(m: RoadsideMesh, x0: float, y0: float, x1: float, y1: float, z: float, col: Color, seed_v: float, on: bool) -> void:
	m.quad(Vector3(x0, y0, z), Vector3(x1, y0, z), Vector3(x1, y1, z), Vector3(x0, y1, z), M.WINDOW, Color(col, 1.0 if on else 0.0), seed_v, Vector2.ZERO, false)

static func _heart(at: Vector3, s: float) -> PackedVector3Array:
	var p := PackedVector3Array()
	for i in 25:
		var t := TAU * i / 24.0
		p.append(at + Vector3(16.0 * pow(sin(t), 3.0), 13.0 * cos(t) - 5.0 * cos(2 * t) - 2.0 * cos(3 * t) - cos(4 * t), 0) * s / 32.0)
	return p

static func _rect(at: Vector3, w: float, h: float) -> PackedVector3Array:
	return PackedVector3Array([at + Vector3(-w / 2, -h / 2, 0), at + Vector3(w / 2, -h / 2, 0), at + Vector3(w / 2, h / 2, 0), at + Vector3(-w / 2, h / 2, 0), at + Vector3(-w / 2, -h / 2, 0)])

## A little white chapel with a steeple, a neon heart and an arch to be photographed under.
static func _chapel(m: RoadsideMesh, r: RandomNumberGenerator) -> void:
	_ground(m, 30, 30)
	var name: Array = CHAPELS[r.randi() % CHAPELS.size()]
	var wall := Color("f4efe6") if r.randf() < 0.6 else Color("f3d3da")
	var x0 := -9.0
	m.box(Vector3(x0 - 4.6, 0, -25), Vector3(x0 + 4.6, 4.2, -10), M.SIDING, wall, 0.0, "yY", true)
	# Steep roof with its gable to the street.
	var ridge := Vector3(x0, 8.6, 0)
	for s: float in [-1.0, 1.0]:
		var a := Vector3(x0 + s * 5.2, 3.9, -9.4)
		var b := Vector3(x0 + s * 5.2, 3.9, -25.6)
		if s > 0:
			m.quad(a, b, Vector3(x0, 8.6, -25.6), Vector3(x0, 8.6, -9.4), M.SHINGLE, Color("4a4d52"))
		else:
			m.quad(b, a, Vector3(x0, 8.6, -9.4), Vector3(x0, 8.6, -25.6), M.SHINGLE, Color("4a4d52"))
	m.quad(Vector3(x0 - 4.6, 4.2, -10), Vector3(x0 + 4.6, 4.2, -10), Vector3(x0 + 0.01, 8.4, -10), Vector3(x0 - 0.01, 8.4, -10), M.SIDING, wall)
	m.box(Vector3(x0 - 1.1, 0, -10.0), Vector3(x0 + 1.1, 11.5, -7.8), M.SIDING, wall, 0.0, "y", true)
	for q: Array in [[Vector3(x0 - 1.4, 11.5, -7.5), Vector3(x0 + 1.4, 11.5, -7.5)], [Vector3(x0 + 1.4, 11.5, -7.5), Vector3(x0 + 1.4, 11.5, -10.3)], [Vector3(x0 + 1.4, 11.5, -10.3), Vector3(x0 - 1.4, 11.5, -10.3)], [Vector3(x0 - 1.4, 11.5, -10.3), Vector3(x0 - 1.4, 11.5, -7.5)]]:
		m.quad(q[0], q[1], Vector3(x0, 17.0, -8.9), Vector3(x0, 17.0, -8.9), M.SHINGLE, Color("4a4d52"))
	m.box(Vector3(x0 - 0.8, 0.0, -7.8), Vector3(x0 + 0.8, 2.5, -7.74), M.DOOR, Color("8a2436"), 0.0, "zyY")
	for z: float in [-13.0, -16.5, -20.0, -23.0]:
		m.quad(Vector3(x0 + 4.64, 1.2, z + 0.5), Vector3(x0 + 4.64, 1.2, z - 0.5), Vector3(x0 + 4.64, 3.4, z - 0.5), Vector3(x0 + 4.64, 3.4, z + 0.5), M.WINDOW, Color("ffb070"), 0.4, Vector2.ZERO, false)
	# Trim in tubes: gable, steeple, heart.
	m.tube(PackedVector3Array([Vector3(x0 - 5.2, 3.95, -9.3), Vector3(x0, 8.65, -9.3), Vector3(x0 + 5.2, 3.95, -9.3)]), 0.045, PINK)
	m.tube(PackedVector3Array([Vector3(x0 - 1.4, 11.55, -7.4), Vector3(x0, 17.05, -8.8), Vector3(x0 + 1.4, 11.55, -7.4), Vector3(x0 - 1.4, 11.55, -7.4)]), 0.045, WHITE)
	m.tube(_heart(Vector3(x0, 5.6, -7.6), 1.9), 0.05, RED)
	m.tube(_heart(Vector3(x0, 5.6, -7.6), 1.2), 0.04, PINK)
	# The arch on the lawn.
	m.box(Vector3(3.0, 0.0, -20), Vector3(13.0, 0.06, -6), M.LEAF, Color("4f7a3c"), 0.0, "y")
	var arch := PackedVector3Array()
	for i in 13:
		var a := PI * i / 12.0
		arch.append(Vector3(8.0 - cos(a) * 1.9, 0.4 + sin(a) * 2.9, -12))
	m.loft(arch, _same(13, 0.13), 6, M.PAINT, Color("fafafa"))
	m.bulbs(M.along(arch, 0.32), 0.05, WHITE, 0.6)
	for x: float in [4.4, 11.6]:
		m.ellipsoid(Vector3(x, 1.2, -13), Vector3(0.8, 1.4, 0.8), M.LEAF, Color("3f6a34"))
	# Sign by the kerb.
	m.post(Vector3(2.0, 0, -2.2), 7.4, 0.16, M.PAINT, Color("f0f0f0"))
	m.post(Vector3(9.0, 0, -2.2), 7.4, 0.16, M.PAINT, Color("f0f0f0"))
	m.box(Vector3(1.2, 3.6, -2.5), Vector3(9.8, 7.4, -1.9), M.PAINT, Color("5a1030") if r.randf() < 0.5 else Color("162048"))
	m.word(name[0], "script", 1.35, PINK, Vector3(5.5, 6.05, -1.8))
	m.word(name[1], "deco", 0.62, WHITE, Vector3(5.5, 4.5, -1.8))
	m.tube(_rect(Vector3(5.5, 5.5, -1.82), 8.2, 3.4), 0.04, GOLD)
	m.tube(_heart(Vector3(5.5, 9.1, -2.1), 2.6), 0.06, RED)
	m.tube(_heart(Vector3(5.5, 9.1, -2.1), 1.8), 0.05, PINK)

static func _same(n: int, r: float) -> PackedVector2Array:
	var o := PackedVector2Array()
	for i in n:
		o.append(Vector2(r, r))
	return o

static func _pawn(m: RoadsideMesh, r: RandomNumberGenerator) -> void:
	_ground(m, 24, 20)
	var name: Array = PAWNS[r.randi() % PAWNS.size()]
	var wall: Color = [Color("c9a46a"), Color("8c4a38"), Color("b8b0a0"), Color("6f7f86")][r.randi() % 4]
	m.box(Vector3(-10, 0, -19), Vector3(10, 4.6, -7), M.BLOCK, wall, 0.0, "y", true)
	m.box(Vector3(-10.1, 4.6, -19.1), Vector3(10.1, 5.4, -6.9), M.PAINT, wall.darkened(0.35), 0.0, "y")
	for i in 4:
		var x := -7.6 + i * 4.4
		_shop(m, x - 1.7, 0.6, x + 1.7, 3.0, -6.94, Color("ffd9a0") if i % 2 else Color("e8ffe8"), 0.5 if i % 2 else 0.1)
	m.box(Vector3(-10.4, 3.2, -7), Vector3(10.4, 3.45, -5.2), M.SEAM, Color("8c2a22"))
	m.box(Vector3(-7.4, 5.4, -7.4), Vector3(7.4, 8.4, -6.9), M.PAINT, Color("161616"))
	m.word(name[0], "sans", 1.7, GOLD if r.randf() < 0.5 else RED, Vector3(0, 7.4, -6.8))
	m.word(name[1], "deco", 0.55, CYAN, Vector3(0, 6.0, -6.8))
	m.tube(_rect(Vector3(0, 6.9, -6.82), 14.2, 2.7), 0.04, [GREEN, PINK, CYAN][r.randi() % 3])
	if name[0] in ["PAWN", "LOANS"]: # Three golden balls.
		for q: Vector3 in [Vector3(-9.2, 5.6, -5.6), Vector3(-8.6, 6.5, -5.6), Vector3(-9.8, 6.5, -5.6)]:
			m.ellipsoid(q, Vector3(0.36, 0.36, 0.36), M.LAMP, GOLD, 1.2)
			m.light(q, GOLD, 0.8, 1.6)
	m.word("OPEN", "script", 0.8, RED, Vector3(5.0, 2.3, -6.86))

## One casino front of Fremont Street, wall to wall: a lit canopy, a wall of tubes, a blade and a field of bulbs.
static func _front(m: RoadsideMesh, r: RandomNumberGenerator, w: float, h: float) -> void:
	var top := clampf(h, 7.0, 24.0)
	var hues := [[GOLD, RED, WHITE], [PINK, GOLD, CYAN], [CYAN, WHITE, PINK], [RED, GOLD, GREEN], [VIOLET, PINK, GOLD]]
	var c: Array = hues[r.randi() % hues.size()]
	var name: Array = FRONTS[r.randi() % FRONTS.size()]
	var x0 := -w / 2 + 0.2
	var x1 := w / 2 - 0.2
	var tall := top + r.randf_range(1.0, 3.5)
	# Open glass under a mirrored soffit; the crowd's side of the street is all light.
	_shop(m, x0, 0.0, x1, 3.9, 0.12, Color("ffd090"), 0.5)
	m.box(Vector3(x0, 3.9, -0.1), Vector3(x1, 5.3, 3.0), M.CHROME, Color("caa050"), 0.0, "z")
	m.box(Vector3(x0, 5.3, -0.1), Vector3(x1, tall, 0.45), M.PAINT, Color("241018") if r.randf() < 0.5 else Color("0e1428"), 0.0, "zy")
	for k in int((x1 - x0) / 2.2): # Lamps set in the soffit.
		m.light(Vector3(x0 + 1.1 + k * 2.2, 3.6, 1.6), WHITE, 1.1, 2.2)
	var gap := 0.34
	for z: float in [0.8, 1.7, 2.6]:
		m.bulbs(M.along(PackedVector3Array([Vector3(x0, 3.86, z), Vector3(x1, 3.86, z)]), gap), 0.055, WHITE, 1.0)
	for y: float in [4.05, 5.15]:
		m.bulbs(M.along(PackedVector3Array([Vector3(x0, y, 3.05), Vector3(x1, y, 3.05)]), gap), 0.06, GOLD, 1.0)
	m.word(name[2], "deco", 0.72, c[1], Vector3(-w * 0.22, 4.6, 3.08))
	m.word(name[1], "deco", 0.72, c[0], Vector3(w * 0.25, 4.6, 3.08))
	# Vertical fans of tube, like a curtain.
	var n := clampi(int(w / 1.6), 4, 22)
	for i in n:
		var x := lerpf(x0 + 0.5, x1 - 0.5, (i + 0.5) / n)
		var u := absf((i + 0.5) / n - 0.5) * 2.0
		var y1 := lerpf(tall - 0.4, 6.8, u * u)
		m.tube(PackedVector3Array([Vector3(x, 5.6, 0.52), Vector3(x, y1, 0.52)]), 0.05, c[i % 3], 1.0, 1.0, i % 3 == 0)
	m.tube(_rect(Vector3(0, (5.5 + tall) / 2, 0.5), x1 - x0 - 0.3, tall - 5.8), 0.06, c[1])
	var fit := clampf(w / 9.0, 0.9, 2.6)
	var ny := lerpf(5.6, tall, 0.62)
	m.box(Vector3(-w * 0.40, ny - fit * 0.85, 0.5), Vector3(w * 0.40, ny + fit * 0.85, 1.0), M.PAINT, Color("100c14"), 0.0, "z")
	m.word(name[0], "script" if name[0] != name[0].to_upper() else "slab", fit, c[0], Vector3(0, ny, 1.06))
	m.bulbs(M.along(_rect(Vector3(0, ny, 1.04), w * 0.78, fit * 1.55), 0.4), 0.06, WHITE, 1.0)
	# A blade over the pavement at one end.
	if w > 12.0:
		var s := 1.0 if r.randf() < 0.5 else -1.0
		var x := s * (w / 2 - 1.2)
		var b1 := minf(tall + 5.0, 26.0)
		m.box(Vector3(x - 0.28, 6.0, 0.5), Vector3(x + 0.28, b1, 3.2), M.PAINT, Color("3a0c18"))
		var letters: String = name[1]
		var em := minf((b1 - 7.0) / letters.length() * 0.9, 1.9)
		for f: float in [-1.0, 1.0]:
			m.xf = Transform3D(Basis(Vector3.UP, f * PI / 2.0), Vector3(x, (6.0 + b1) / 2, 1.85))
			m.word(letters, "deco", em, c[0], Vector3(0, 0, 0.34), 1.0, true)
			m.bulbs(M.along(_rect(Vector3(0, 0, 0.33), 2.4, b1 - 6.4), 0.36), 0.06, GOLD, 1.0)
		m.xf = Transform3D.IDENTITY

## Green guide sign on two posts.
static func _roadsign(m: RoadsideMesh, param: String) -> void:
	var lines := param.split("|")
	m.box(Vector3(-3.4, 2.4, -0.08), Vector3(3.4, 5.2, 0.0), M.PAINT, Color("0b5a38"))
	for x: float in [-2.3, 2.3]:
		m.box(Vector3(x - 0.09, -0.6, -0.28), Vector3(x + 0.09, 5.0, -0.1), M.PAINT, Color("8a8c8c"))
	# White lines and letters; the beads return the headlights, which the lamp stands for here.
	for q: Array in [[Vector3(-3.3, 2.5, 0.01), Vector3(3.3, 2.56, 0.02)], [Vector3(-3.3, 5.04, 0.01), Vector3(3.3, 5.1, 0.02)], [Vector3(-3.3, 2.5, 0.01), Vector3(-3.24, 5.1, 0.02)], [Vector3(3.24, 2.5, 0.01), Vector3(3.3, 5.1, 0.02)]]:
		m.box(q[0], q[1], M.PAINT, Color("e8e8e0"))
	for i in lines.size():
		var em := 0.92
		var est := lines[i].length() * 0.62 * em
		if est > 6.0:
			em *= 6.0 / est
		m.word(lines[i], "sans", em, Color(0.92, 0.95, 0.90, 1.0) * 0.55, Vector3(0, 4.4 - i * 1.15, 0.03), 1.0, false, 0.0)

## Two steel legs, a painted board and three lamps on arms below it.
static func _billboard(m: RoadsideMesh, r: RandomNumberGenerator, param: String) -> void:
	var lines := param.split("|")
	var bg: Color = [Color("7a1420"), Color("14306a"), Color("101010"), Color("6a2a08"), Color("0c4a44"), Color("4a1450")][r.randi() % 6]
	var ink: Color = [GOLD, WHITE, PINK, CYAN][r.randi() % 4]
	m.xf = Transform3D(Basis(Vector3.UP, -0.12), Vector3.ZERO)
	for x: float in [-4.6, 0.0, 4.6]:
		m.box(Vector3(x - 0.16, -0.8, -0.7), Vector3(x + 0.16, 9.6, -0.38), M.PAINT, Color("6a6058"))
	m.box(Vector3(-7.3, 4.4, -0.35), Vector3(7.3, 9.0, 0.0), M.PAINT, bg)
	m.box(Vector3(-7.5, 4.2, -0.4), Vector3(7.5, 4.42, 0.12), M.PAINT, Color("d8d2c4"))
	m.box(Vector3(-7.5, 8.98, -0.4), Vector3(7.5, 9.2, 0.12), M.PAINT, Color("d8d2c4"))
	m.box(Vector3(-7.3, 3.6, 0.1), Vector3(7.3, 3.68, 1.1), M.PAINT, Color("4a4640"))
	for x: float in [-4.9, 0.0, 4.9]:
		m.box(Vector3(x - 0.3, 3.7, 1.5), Vector3(x + 0.3, 3.95, 1.8), M.LAMP, Color("ffe2b0"), 5.0)
		m.box(Vector3(x - 0.04, 3.62, 0.2), Vector3(x + 0.04, 3.7, 1.6), M.PAINT, Color("4a4640"))
		m.light(Vector3(x, 4.4, 1.7), Color("ffdca0"), 3.2, 2.6)
	var em := minf(2.1, 13.0 / (lines[0].length() * 0.66))
	m.word(lines[0], "slab", em, ink, Vector3(0, 7.5, 0.06), 1.0, false, 0.3)
	if lines.size() > 1:
		m.word(lines[1], "casual", minf(1.15, 13.0 / (lines[1].length() * 0.52)), Color("fff4dc"), Vector3(0, 5.5, 0.06), 1.0, false, 0.3)
	m.xf = Transform3D.IDENTITY

## The last casino before the pass: a long low hall under a mansard of bulbs, a slab of rooms, and a sign you see for miles.
static func _stateline(m: RoadsideMesh) -> void:
	m.seg = 4.0 if m.lod == 0 else 12.0
	_ground(m, 150, 90)
	var cream := Color("e8d3ac")
	var z0 := -46.0
	# Hall.
	m.box(Vector3(-62, 0, -78), Vector3(30, 7.0, z0), M.STUCCO, cream, 0.0, "y", true)
	m.box(Vector3(-63, 5.2, z0 - 0.2), Vector3(31, 9.6, z0 + 2.4), M.PAINT, Color("7a1c22"), 0.0, "")
	for i in 14:
		var x := -58.0 + i * 6.2
		_shop(m, x - 2.4, 0.3, x + 2.4, 3.8, z0 + 0.08, Color("ffcf90"), 0.5)
	# Rooms: nine floors with balconies' worth of windows.
	m.box(Vector3(34, 0, -74), Vector3(68, 30, -58), M.STUCCO, cream.lightened(0.15), 0.0, "y", true)
	for f in 9:
		for i in 8:
			var lit := ((f * 7 + i * 13) % 5) < 2
			_window(m, 35.4 + i * 4.1, 1.4 + f * 3.15, 38.2 + i * 4.1, 3.2 + f * 3.15, -57.94, Color("ffc88a"), fposmod(f * 0.37 + i * 0.61, 1.0), lit)
	for x: float in [34.0, 68.0]:
		m.tube(PackedVector3Array([Vector3(x, 0.5, -57.8), Vector3(x, 30.2, -57.8)]), 0.10, RED)
	m.tube(PackedVector3Array([Vector3(34, 30.2, -57.8), Vector3(68, 30.2, -57.8)]), 0.10, RED)
	m.word("Sundown", "script", 6.0, GOLD, Vector3(51, 26.4, -57.7), 1.0, false, 0.6)
	# Porte-cochere: a deep roof on four drums, its ceiling solid with bulbs.
	m.box(Vector3(-26, 5.6, z0), Vector3(-2, 7.6, -20), M.PAINT, Color("7a1c22"))
	for q: Vector2 in [Vector2(-24.5, -21.5), Vector2(-3.5, -21.5), Vector2(-24.5, -36), Vector2(-3.5, -36)]:
		m.post(Vector3(q.x, 0, q.y), 5.6, 0.7, M.STONE, Color("a07a58"), 10)
	var step := 1.0 if m.lod == 0 else 2.4
	var z := -44.0
	while z < -20.5:
		m.bulbs(M.along(PackedVector3Array([Vector3(-25.4, 5.52, z), Vector3(-2.6, 5.52, z)]), step), 0.07, GOLD, 1.0)
		z += step
	for i in 5:
		for j in 4:
			m.light(Vector3(-24 + i * 5.2, 5.0, -42 + j * 6.4), GOLD, 2.2, 3.4)
	for y: float in [5.7, 7.5]:
		m.bulbs(M.along(PackedVector3Array([Vector3(-26, y, z0), Vector3(-26.05, y, -19.95), Vector3(-2, y, -19.95), Vector3(-2, y, z0)]), 0.5), 0.09, WHITE, 1.0)
	for y: float in [5.4, 9.4]:
		m.bulbs(M.along(PackedVector3Array([Vector3(-63, y, z0 + 2.5), Vector3(31, y, z0 + 2.5)]), 0.6), 0.09, WHITE, 1.0)
	m.word("CASINO", "slab", 3.0, RED, Vector3(-46, 7.4, z0 + 2.5))
	m.word("SLOTS  KENO  21", "deco", 1.8, GOLD, Vector3(15, 7.4, z0 + 2.5))
	m.word("BUFFET 3.99", "casual", 1.7, CYAN, Vector3(-14, 6.6, -19.9))
	# The tower sign by the road.
	m.box(Vector3(52, 0, -9), Vector3(54, 34, -7), M.PAINT, Color("e0d8c8"), 0.0, "y", true)
	m.box(Vector3(58, 0, -9), Vector3(60, 34, -7), M.PAINT, Color("e0d8c8"), 0.0, "y", true)
	for f: float in [1.0, -1.0]:
		m.xf = Transform3D(Basis(Vector3.UP, f * PI / 2.0), Vector3(56, 0, -8))
		if f > 0.0:
			m.box(Vector3(-7, 24, -0.8), Vector3(7, 32, 0.8), M.PAINT, Color("5a0f1c"))
			m.box(Vector3(-6, 14, -0.7), Vector3(6, 22.6, 0.7), M.PAINT, Color("141a34"))
		m.word("Sundown", "script", 3.3, GOLD, Vector3(0, 28.6, 0.9))
		m.word("CASINO", "slab", 1.5, WHITE, Vector3(0, 25.5, 0.9))
		m.word("ROOMS 18.95", "deco", 1.25, CYAN, Vector3(0, 20.6, 0.8))
		m.word("PRIME RIB", "deco", 1.35, RED, Vector3(0, 18.2, 0.8))
		m.word("LAST ICE 40 MI", "deco", 1.0, WHITE, Vector3(0, 15.8, 0.8))
		m.bulbs(M.along(_rect(Vector3(0, 28, 0.85), 13.6, 7.6), 0.55), 0.10, WHITE, 1.0)
		m.tube(_rect(Vector3(0, 18.3, 0.78), 11.6, 8.2), 0.08, PINK)
		for i in 9: # Half a sun going down behind the name.
			var a := PI * (i + 0.5) / 9.0
			m.tube(PackedVector3Array([Vector3(cos(a) * 3.2, 32.4 + sin(a) * 2.2, 0.5), Vector3(cos(a) * 6.6, 32.4 + sin(a) * 5.4, 0.5)]), 0.09, [GOLD, RED, PINK][i % 3])
	m.xf = Transform3D.IDENTITY
