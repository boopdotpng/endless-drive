extends RefCounted
## What each style is made of. Local axes: x east, z south, y up from the item's ground, before heading.
## Heights and positions of the named cities are approximate public dimensions, skylines of about 1986-90.

const Kit := preload("res://src/skyline/skyline_kit.gd")
const STONE := Color(0.46, 0.42, 0.36)
const BRICK := Color(0.36, 0.22, 0.16)
const PALE := Color(0.62, 0.60, 0.55)
const CONCRETE := Color(0.40, 0.40, 0.39)
const DARK := Color(0.07, 0.075, 0.085)
const STEEL := Color(0.34, 0.37, 0.41)
const BLUE := Color(0.14, 0.22, 0.30)
const PINKISH := Color(0.62, 0.44, 0.38)

const CITIES := ["downtown", "manhattan", "miami", "charlotte", "los_angeles", "town"]
const CARPETS := ["carpet", "suburb"]
## Radius that must be in view for the item to be drawn, metres.
const REACH := {"downtown": 9000.0, "manhattan": 15000.0, "miami": 9000.0, "charlotte": 8000.0, "los_angeles": 14000.0, "town": 3500.0,
	"beach": 5000.0, "refinery": 1500.0, "airport": 6500.0, "mast": 500.0, "water_tower": 300.0, "ferris_wheel": 400.0, "stadium": 900.0, "billboard": 200.0}

var k: Kit
var p: Dictionary

func build(kit: Kit, style: String, params: Dictionary) -> void:
	k = kit
	p = params
	match style:
		"manhattan": _manhattan()
		"miami": _miami()
		"charlotte": _charlotte()
		"los_angeles": _los_angeles()
		"town": _town()
		"carpet", "suburb": _carpet(p.get("size", Vector2(16000, 12000)), p.get("count", 60000), p.get("floor", true))
		"beach": _beach()
		"refinery": _refinery()
		"airport": _airport()
		"mast": _mast()
		"water_tower": _water_tower()
		"ferris_wheel": _ferris_wheel()
		"stadium": _stadium(0, 0)
		"billboard": _billboard()
		"lamp_chain": _lamp_chain()
		"overpass": _overpass()
		_: _downtown()

# --- Parts ----------------------------------------------------------------------
func _tint(c: Color) -> Color:
	var f := k.r.randf_range(0.8, 1.2)
	return Color(c.r * f, c.g * f, c.b * f, k.r.randf())

## One tower. o: use, tint, rot, lit, shape ("slab" "step" "round" "slant" "pyramid" "taper"), crown Color (light on top), spire metres.
func tower(x: float, z: float, wd: float, dp: float, h: float, o := {}) -> void:
	var rot: float = o.get("rot", 0.0)
	var use: int = o.get("use", Kit.OFFICE)
	var lit: float = o.get("lit", pow(k.r.randf(), 0.8) * 1.05 + 0.08)
	var tint := _tint(o.get("tint", CONCRETE))
	var shape: String = o.get("shape", "slab")
	var crown: Color = o.get("crown", Color(0, 0, 0, 0))
	var flood := Color(crown.r, crown.g, crown.b, 2.0) if crown.a > 0.0 else Color(0, 0, 0, 3)
	var top := h
	match shape:
		"step":
			var y := 0.0
			for q: Array in [[1.0, 0.52], [0.78, 0.76], [0.56, 0.93], [0.36, 1.0]]:
				var y1: float = h * q[1]
				var up: bool = crown.a > 0.0 and q[1] > 0.8
				k.prism(Kit.rect(x, z, wd * q[0], dp * q[0], rot), y, y1, use, lit, tint, flood if up else Color(0, 0, 0, 0))
				y = y1
		"round":
			k.prism(Kit.ngon(x, z, wd, dp, 14, rot), 0, h, use, lit, tint)
		"slant":
			var s := minf(wd * 0.9, h * 0.2)
			k.prism(Kit.rect(x, z, wd, dp, rot), 0, h - s, use, lit, tint)
			k.prism(Kit.rect(x, z, wd, dp, rot), h - s, h - s + 1.0, use, 0.0, tint, flood, 1.0, s - 1.0)
		"pyramid":
			var b := h * 0.82
			k.prism(Kit.rect(x, z, wd, dp, rot), 0, b, use, lit, tint)
			k.prism(Kit.rect(x, z, wd * 0.94, dp * 0.94, rot), b, h, use, 0.0, tint, flood, 0.03)
		"taper":
			k.prism(Kit.rect(x, z, wd, dp, rot), 0, h * 0.9, use, lit, tint, Color(0, 0, 0, 0), 0.86)
			k.prism(Kit.rect(x, z, wd * 0.7, dp * 0.7, rot), h * 0.9, h, use, 0.0, tint, flood)
		_:
			k.prism(Kit.rect(x, z, wd, dp, rot), 0, h, use, lit, tint)
			if h > 45.0:
				k.box(x, z, wd * 0.55, dp * 0.5, h, h + 5.0, tint * 0.7, Color(0, 0, 0, 3), rot)
				top = h + 5.0
			if crown.a > 0.0: # A lit band round the top floors.
				k.prism(Kit.rect(x, z, wd + 0.8, dp + 0.8, rot), h - h * 0.02 - 2.0, h, use, 0.0, tint, Color(crown.r, crown.g, crown.b, 1.0))
	var spire: float = o.get("spire", 0.0)
	if spire > 0.0:
		k.prism(Kit.ngon(x, z, maxf(wd * 0.06, 3.0), maxf(dp * 0.06, 3.0), 4), top, top + spire, use, 0.0, STEEL, flood, 0.15)
		k.beacon(x, top + spire + 1.0, z, 6.0)
		k.beacon(x, top + spire * 0.5, z, 3.0)
	elif h > 140.0 or (h > 75.0 and k.r.randf() < 0.3):
		var c := Vector2(wd, dp) * 0.42
		for q: Vector2 in ([Vector2(1, 1), Vector2(-1, -1)] if h > 210.0 else [Vector2(1, -1)]):
			var e := (q * c).rotated(rot)
			k.beacon(x + e.x, top + 2.0, z + e.y, 2.6)
	if h > 40.0:
		var warm := use == Kit.HOMES or use == Kit.MASONRY
		k.streak(k.w(x, h * 0.45, z), Kit.TUNGSTEN if warm else Kit.FLUORO, wd * 0.5, 0.05 + 0.16 * lit * minf(h / 160.0, 1.3), 1 if use == Kit.HOMES else 0)
		if crown.a > 0.0:
			k.streak(k.w(x, h * 0.95, z), Color(crown.r, crown.g, crown.b), wd * 0.4, 0.30 * clampf(h / 170.0, 0.3, 1.0))

## Low buildings around the towers, thinning outwards. blob: [x, z, rx, rz, height].
func fabric(n: int, blob: Array, rot := 0.0, use_mix := 0.5) -> void:
	for i in n:
		var a := k.r.randf() * TAU
		var d := sqrt(k.r.randf()) * k.r.randf_range(0.6, 1.0)
		var h := maxf(7.0, blob[4] * (1.15 - d) * k.r.randf_range(0.4, 1.3))
		var office := k.r.randf() < use_mix
		var q := Vector2(cos(a) * d * blob[2], sin(a) * d * blob[3]).rotated(rot)
		var tints := [STONE, BRICK, PALE, CONCRETE, STEEL, DARK]
		k.prism(Kit.rect(blob[0] + q.x, blob[1] + q.y, k.r.randf_range(18, 48), k.r.randf_range(16, 40), rot), 0, h,
			Kit.OFFICE if office else (Kit.HOMES if k.r.randf() < 0.6 else Kit.MASONRY), k.r.randf_range(0.25, 0.9), _tint(tints[k.r.randi() % 6]))

## Street-level glitter: lamps, signs and porch lights scattered with a bias to streets.
func glitter(n: int, x: float, z: float, rx: float, rz: float, rot := 0.0, neon := 0.12) -> void:
	for i in n:
		var a := k.r.randf() * TAU
		var d := pow(k.r.randf(), 0.75)
		var q := Vector2(cos(a) * d * rx, sin(a) * d * rz)
		if i % 3: # Two in three stand on a street.
			if i % 2:
				q.x = snappedf(q.x, 130.0) + k.r.randf_range(-7, 7)
			else:
				q.y = snappedf(q.y, 130.0) + k.r.randf_range(-7, 7)
		q = q.rotated(rot)
		var t := k.r.randf()
		var y := k.r.randf_range(4, 11)
		var b := pow(k.r.randf(), 2.5) * 1.3 + 0.12 # A few bright ones, many faint.
		if t < neon:
			var c: Color = [Kit.PINK, Kit.CYAN, Kit.RED, Kit.GREEN, Kit.HALIDE, Kit.GOLD][k.r.randi() % 6]
			k.light(k.w(x + q.x, y + k.r.randf_range(0, 12), z + q.y), c, b * 1.1, Kit.SIGN)
		elif t < 0.62:
			k.light(k.w(x + q.x, y, z + q.y), Kit.SODIUM, b)
		elif t < 0.80:
			k.light(k.w(x + q.x, y, z + q.y), Kit.MERCURY, b * 0.7)
		else:
			k.light(k.w(x + q.x, y * 0.7, z + q.y), Kit.TUNGSTEN, k.r.randf_range(0.06, 0.25), Kit.WINDOW)

## Lamps along a waterfront, with their reflections. From (x0, z0) to (x1, z1).
func shore(x0: float, z0: float, x1: float, z1: float, step := 45.0) -> void:
	var a := Vector2(x0, z0)
	var b := Vector2(x1, z1)
	var n := int(a.distance_to(b) / step)
	for i in n:
		var q := a.lerp(b, (i + k.r.randf() * 0.7) / n)
		var c: Color = [Kit.SODIUM, Kit.SODIUM, Kit.MERCURY, Kit.TUNGSTEN, Kit.HALIDE][k.r.randi() % 5]
		var pw := k.r.randf_range(0.25, 1.0)
		var at := k.w(q.x, k.r.randf_range(4, 10), q.y)
		k.light(at, c, pw)
		if i % 2 == 0:
			k.streak(at, c, 2.0, 0.16 * pw)

## Moving cars and their lamps along a polyline (local x, z). cars per km per direction.
func freeway(line: PackedVector2Array, y := 6.0, cars := 14.0, lamp_step := 70.0, height := Callable()) -> void:
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		var len := a.distance_to(b)
		var side := (b - a).normalized().orthogonal()
		var ya: float = y + (height.call(a.x, a.y) if height.is_valid() else 0.0)
		var yb: float = y + (height.call(b.x, b.y) if height.is_valid() else 0.0)
		for dir: float in [1.0, -1.0]:
			var s := side * 9.0 * dir
			var p0 := k.w(a.x + s.x, ya, a.y + s.y)
			var p1 := k.w(b.x + s.x, yb, b.y + s.y)
			if dir < 0.0:
				var t := p0
				p0 = p1
				p1 = t
			for c in int(len / 1000.0 * cars + k.r.randf()):
				k.light(p0, Color.WHITE, k.r.randf_range(0.35, 0.8), Kit.TRAFFIC, k.r.randf_range(23, 31) / len, p1 - p0)
		if lamp_step > 0.0:
			for c in int(len / lamp_step):
				var q := a.lerp(b, c * lamp_step / len)
				k.light(k.w(q.x, lerpf(ya, yb, c * lamp_step / len) + 9.0, q.y), Kit.SODIUM, 0.75)

func _bowed(a: Vector2, b: Vector2, bow: float, n := 10) -> PackedVector2Array:
	var out := PackedVector2Array()
	var s := (b - a).orthogonal() * bow
	for i in n + 1:
		var t := float(i) / n
		out.append(a.lerp(b, t) + s * sin(t * PI) + s * 0.35 * sin(t * TAU))
	return out

# --- Cities ---------------------------------------------------------------------
func _downtown() -> void:
	var r := k.r
	var tall: float = p.get("height", 230.0)
	var size: float = p.get("scale", 1.0)
	var rot := r.randf_range(-0.6, 0.6)
	var peaks := [[0.0, 0.0, 1.0]]
	for i in r.randi_range(1, 2):
		var a := r.randf() * TAU
		peaks.append([cos(a) * r.randf_range(900, 1900) * size, sin(a) * r.randf_range(900, 1900) * size, r.randf_range(0.4, 0.7)])
	var tints := [STONE, CONCRETE, DARK, BLUE, STEEL, PALE, PINKISH, BRICK]
	var crowns := [Kit.HALIDE, Kit.GOLD, Kit.TUNGSTEN, Kit.GREEN, Kit.CYAN, Kit.PINK, Kit.RED]
	for pk: Array in peaks:
		for i in int(46 * pk[2] * size):
			var a := r.randf() * TAU
			var d: float = pow(r.randf(), 0.8) * 620.0 * size * (0.5 + 0.5 * pk[2])
			var h: float = tall * pk[2] * exp(-pow(d / (430.0 * size), 2.0)) * r.randf_range(0.45, 0.95) + r.randf_range(22, 55)
			if i == 0:
				h = tall * pk[2]
				d *= 0.2
			var o := {rot = rot, tint = tints[r.randi() % 8], use = [Kit.OFFICE, Kit.OFFICE, Kit.GLASS, Kit.MASONRY, Kit.HOMES][r.randi() % 5],
				shape = ["slab", "slab", "slab", "step", "taper", "slant", "pyramid", "round"][r.randi() % 8]}
			if (h > tall * 0.5 and r.randf() < 0.45) or i == 0:
				var c: Color = crowns[r.randi() % 7]
				o.crown = Color(c.r, c.g, c.b) * r.randf_range(0.7, 1.4)
				o.crown.a = 1.0
			if h > tall * 0.7 and r.randf() < 0.4:
				o.spire = r.randf_range(20, 60)
			tower(pk[0] + cos(a) * d, pk[1] + sin(a) * d, r.randf_range(26, 52), r.randf_range(24, 44), h, o)
	fabric(int(240 * size), [0, 0, 2300 * size, 1900 * size, 30.0], rot)
	glitter(int(2600 * size), 0, 0, 4200 * size, 3600 * size, rot)
	freeway(_bowed(Vector2(-6000, 1500).rotated(rot), Vector2(6000, 900).rotated(rot), 0.10))
	freeway(_bowed(Vector2(1300, -6000).rotated(rot), Vector2(900, 6000).rotated(rot), -0.08))
	_waterfront(1500 * size)
	k.glow(0, 0, 6500 * size, 2300, 0.30, Color(1.0, 0.47, 0.17))
	k.glow(0, 0, 2200 * size, 900, 0.22, Color(1.0, 0.62, 0.32))

func _waterfront(half: float) -> void:
	if k.mirror:
		for s: float in [-1.0, 1.0]:
			shore(-half * 1.6, half * s, half * 1.6, half * s, 70.0)
			shore(half * s, -half * 1.6, half * s, half * 1.6, 70.0)

func _manhattan() -> void:
	# Local origin is 34th Street and Fifth Avenue. The island leans 29 degrees east of north.
	var g := deg_to_rad(29.0)
	var white := Color(1.0, 0.93, 0.78) * 1.5
	white.a = 1.0
	# Midtown.
	_setback(0, 0, 118, 57, 320, 0.0, g, STONE, white)                                     # The big 1931 one: floodlit top, mast.
	k.prism(Kit.ngon(0, 0, 11, 11, 8), 320, 381, Kit.MASONRY, 0, STEEL, Color(1.2, 1.1, 0.9, 2), 0.7)
	k.prism(Kit.ngon(0, 0, 5, 5, 4), 381, 443, Kit.MASONRY, 0, STEEL, Color(0, 0, 0, 3), 0.2)
	k.beacon(0, 444, 0, 8)
	k.beacon(0, 412, 0, 4)
	_setback(860, -356, 55, 55, 240, 0.0, g, PALE, Color(0, 0, 0, 0))                      # Steel spire with lit triangles.
	for i in 5:
		var s := 26.0 - i * 5.0
		k.prism(Kit.ngon(860, -356, s, s, 8, g), 240 + i * 9, 249 + i * 9, Kit.MASONRY, 0, STEEL, Color(1.0 + 0.17 * i, 0.9 + 0.16 * i, 0.7 + 0.12 * i, 1), 0.72)
	k.prism(Kit.ngon(860, -356, 6, 6, 4), 285, 319, Kit.MASONRY, 0, STEEL, Color(0.8, 0.75, 0.65, 2), 0.05)
	tower(1298, -1123, 48, 48, 279, {rot = g, tint = PALE, use = Kit.OFFICE, shape = "slant", crown = Color(0.9, 1.0, 0.95) * 0.9})
	tower(767, -545, 92, 32, 246, {rot = g, tint = CONCRETE, use = Kit.OFFICE, lit = 1.0, crown = Color(0.7, 0.85, 1.0)})
	tower(590, -1146, 100, 31, 259, {rot = g, tint = STONE, use = Kit.OFFICE, crown = Color(1.0, 0.9, 0.7)})
	tower(880, -1650, 62, 42, 215, {rot = g, tint = PALE, use = Kit.OFFICE, lit = 1.0})
	tower(1040, -1180, 58, 30, 197, {rot = g, tint = PINKISH, shape = "pyramid", crown = Color(1.0, 0.7, 0.4)})
	tower(1010, -1420, 40, 40, 202, {rot = g, tint = BLUE, use = Kit.GLASS})
	tower(330, -1500, 60, 40, 229, {rot = g, tint = DARK, use = Kit.OFFICE, lit = 1.0})
	tower(180, -1050, 70, 40, 225, {rot = g, tint = STEEL, use = Kit.OFFICE})
	tower(1550, -480, 88, 22, 154, {rot = g, tint = BLUE, use = Kit.GLASS, lit = 1.1})
	tower(-560, 160, 70, 50, 180, {rot = g, tint = DARK})
	# Downtown.
	for q: Array in [[-2336.0, 3890.0, 417.0], [-2280.0, 4010.0, 415.0]]:
		tower(q[0], q[1], 63, 63, q[2], {rot = g, tint = STEEL, use = Kit.OFFICE, lit = 0.95})
	k.prism(Kit.ngon(-2336, 3890, 4, 4, 4), 417, 527, Kit.MASONRY, 0, STEEL, Color(0, 0, 0, 3), 0.3)
	k.beacon(-2336, 528, 3890, 9)
	tower(-1888, 4003, 45, 45, 241, {rot = g, tint = PALE, use = Kit.MASONRY, shape = "pyramid", crown = Color(1.0, 0.86, 0.6) * 1.1})
	tower(-2015, 4600, 46, 42, 283, {rot = g, tint = STONE, use = Kit.MASONRY, shape = "pyramid", crown = Color(0.35, 0.95, 0.62)})
	tower(-1830, 4660, 40, 36, 290, {rot = g, tint = STONE, use = Kit.MASONRY, shape = "step", crown = Color(1.0, 0.85, 0.6)})
	tower(-1950, 4480, 86, 35, 248, {rot = g, tint = STEEL, lit = 1.0})
	tower(-2080, 4330, 58, 44, 226, {rot = g, tint = DARK})
	tower(-2260, 4880, 70, 40, 195, {rot = g, tint = CONCRETE})
	tower(-1650, 4500, 70, 45, 210, {rot = g, tint = CONCRETE})
	tower(-2560, 4050, 55, 50, 225, {rot = g, tint = PINKISH, use = Kit.GLASS, shape = "pyramid", crown = Color(1, 0.8, 0.5)})
	tower(-2600, 4250, 55, 50, 197, {rot = g, tint = PINKISH, use = Kit.GLASS, shape = "taper"})
	# Everything else, by district: centre, along, across, mean height.
	for q: Array in [[600.0, -900.0, 780.0, 1500.0, 105.0, 400], [-1950.0, 4350.0, 480.0, 620.0, 100.0, 160], [-100.0, 250.0, 700.0, 700.0, 60.0, 80]]:
		for i in int(q[5]):
			var c := Vector2(k.r.randfn(0, 0.45) * q[2], k.r.randfn(0, 0.45) * q[3]).rotated(g)
			var h: float = q[4] * k.r.randf_range(0.45, 1.75)
			tower(q[0] + c.x, q[1] + c.y, k.r.randf_range(24, 60), k.r.randf_range(20, 45), h, {rot = g,
				use = [Kit.MASONRY, Kit.OFFICE, Kit.OFFICE, Kit.GLASS, Kit.HOMES][k.r.randi() % 5], tint = [STONE, BRICK, PALE, DARK, STEEL, CONCRETE][k.r.randi() % 6],
				shape = ["slab", "slab", "step", "step", "taper", "slab"][k.r.randi() % 6]})
	for i in 520: # The island from the Battery to Harlem.
		var t := k.r.randf()
		var c := Vector2(k.r.randf_range(-1, 1) * 1450.0, lerpf(5200, -8200, t)).rotated(g)
		c.x += lerpf(400, 200, t)
		var h := k.r.randf_range(18, 62) * (1.5 if t > 0.55 and t < 0.75 else 1.0)
		k.prism(Kit.rect(c.x, c.y, k.r.randf_range(30, 110), k.r.randf_range(20, 45), g), 0, h, Kit.HOMES if k.r.randf() < 0.7 else Kit.MASONRY, k.r.randf_range(0.5, 1.1), _tint([BRICK, STONE, BRICK, PALE][k.r.randi() % 4]))
	for y: float in [-6000.0, -2500.0, 1000.0, 4000.0]:
		var c := Vector2(100, y).rotated(g)
		glitter(1700, c.x, c.y, 1500, 2300, g, 0.16)
	for s: float in [-1.0, 1.0]: # Both river drives.
		var a := Vector2(1550 * s, 5400).rotated(g)
		var b := Vector2(1600 * s, -8200).rotated(g)
		shore(a.x, a.y, b.x, b.y, 48.0)
		freeway(PackedVector2Array([a, a.lerp(b, 0.33), a.lerp(b, 0.66), b]), 5.0, 16.0, 0.0)
	_suspension(Vector2(-900, 4700), Vector2(300, 5600), 84.0)
	_suspension(Vector2(-300, 4000), Vector2(900, 4700), 98.0)
	k.glow(200, -700, 9000, 2900, 0.34, Color(1.0, 0.50, 0.20))
	k.glow(600, -900, 2600, 1200, 0.30, Color(1.0, 0.70, 0.42))
	k.glow(-1950, 4350, 2200, 1000, 0.24, Color(1.0, 0.68, 0.40))

func _setback(x: float, z: float, wd: float, dp: float, h: float, lit: float, rot: float, tint: Color, crown: Color) -> void:
	var y := 0.0
	var c := _tint(tint)
	for q: Array in [[1.0, 0.10], [0.72, 0.28], [0.56, 0.78], [0.46, 0.92], [0.34, 1.0]]:
		var emit := Color(crown.r, crown.g, crown.b, 2) if crown.a > 0.0 and q[1] > 0.8 else Color(0, 0, 0, 0)
		k.prism(Kit.rect(x, z, wd * q[0], dp * minf(q[0] * 1.25, 1.0), rot), y, h * q[1], Kit.MASONRY, maxf(lit, 0.85), c, emit)
		y = h * q[1]
	k.streak(k.w(x, h * 0.9, z), Color(1.0, 0.9, 0.7), wd * 0.4, 0.34)

func _suspension(a: Vector2, b: Vector2, h: float) -> void:
	var d := b - a
	var t0 := 0.22
	var t1 := 0.78
	k.prism(Kit.rect((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, d.length(), 24, d.angle()), 36, 41, 0, 0, STEEL * 0.6, Color(0, 0, 0, 3))
	for t: float in [t0, t1]:
		var c := a.lerp(b, t)
		k.box(c.x, c.y, 9, 26, 0, h, STONE, Color(0.25, 0.18, 0.1, 2), d.angle())
		k.beacon(c.x, h + 3, c.y, 3)
	for e: float in [0.0, 1.0]: # Stone approaches stepping down to the street.
		for i in 3:
			var c := a.lerp(b, e) + d.normalized() * (45.0 + i * 88.0) * (1.0 if e > 0.5 else -1.0)
			k.box(c.x, c.y, 90, 22, 0, 41.0 - i * 13.0, STONE, Color(0.05, 0.035, 0.018, 2), d.angle())
	for i in 61: # Necklace of mercury lamps on the cables.
		var t := i / 60.0
		var u := (t - t0) / (t1 - t0)
		var y := 44.0 + (h - 44.0) * pow(2.0 * u - 1.0, 2.0) if u >= 0.0 and u <= 1.0 else 44.0 + (h - 44.0) * (1.0 - (t0 - t if t < t0 else t - t1) / t0)
		var c := a.lerp(b, t)
		k.light(k.w(c.x, y, c.y), Kit.MERCURY, 0.55)
	freeway(PackedVector2Array([a, b]), 42.0, 30.0, 0.0)

func _miami() -> void:
	# Local origin is the tallest tower at the bay front. The bay is to the east.
	var white := Color(1.0, 0.95, 0.82, 1)
	tower(0, 0, 58, 48, 205, {tint = PALE, use = Kit.OFFICE, lit = 1.0})                   # Stepped at the top corner, 233 m.
	for i in 5:
		k.prism(Kit.rect(-4 - i * 4.5, 0, 50 - i * 9, 48), 205 + i * 5.6, 210.6 + i * 5.6, Kit.OFFICE, 0.9, PALE)
	k.beacon(-20, 236, 0, 7)
	# Quarter-round tower with setbacks, washed in colour every night.
	var wash: Color = [Color(0.10, 0.75, 1.0), Color(1.0, 0.22, 0.60), Color(0.15, 1.0, 0.75), Color(0.85, 0.95, 1.0)][k.r.randi() % 4]
	for q: Array in [[46.0, 0.0, 118.0], [40.0, 118.0, 150.0], [32.0, 150.0, 176.0], [22.0, 176.0, 191.0]]:
		var foot := PackedVector2Array([Vector2(-385, 20)])
		for i in 9:
			foot.append(Vector2(-385, 20) + Vector2.from_angle(-PI * 0.5 * i / 8.0) * q[0])
		k.prism(foot, q[1], q[2], Kit.GLASS, 0.4, PALE, Color(wash.r, wash.g, wash.b, 2) * 1.0)
		k.prism(foot, q[2] - 2.0, q[2] + 0.6, Kit.GLASS, 0, PALE, Color(wash.r * 2.2, wash.g * 2.2, wash.b * 2.2, 1))
	k.streak(k.w(-370, 150, 5), wash, 26, 0.75)
	k.beacon(-380, 195, 10, 5)
	tower(-770, -230, 40, 34, 86, {tint = PALE, use = Kit.MASONRY})                        # Courthouse: floodlit ziggurat.
	k.prism(Kit.rect(-770, -230, 26, 22), 86, 100, Kit.MASONRY, 0, PALE, Color(1.1, 1.0, 0.8, 2))
	k.prism(Kit.rect(-770, -230, 24, 20), 100, 112, Kit.MASONRY, 0, PALE, Color(1.2, 1.05, 0.8, 2), 0.1)
	tower(-200, -880, 30, 30, 62, {tint = Color(0.62, 0.50, 0.32), use = Kit.MASONRY})      # Old newspaper tower with a cupola.
	k.prism(Kit.ngon(-200, -880, 13, 13, 8), 62, 78, Kit.MASONRY, 0, PALE, Color(1.1, 0.85, 0.5, 2), 0.5)
	k.beacon(-200, 88, -880, 3)
	tower(-40, -180, 50, 36, 150, {tint = CONCRETE, crown = Color(0.75, 0.9, 1.0)})
	tower(-840, -310, 42, 42, 155, {tint = PALE, lit = 0.9, crown = white * 0.8})
	tower(-120, 140, 48, 30, 110, {tint = PALE, use = Kit.HOMES})
	tower(-260, -120, 44, 32, 122, {tint = DARK, use = Kit.GLASS})
	tower(-560, -60, 40, 36, 104, {tint = STONE})
	tower(-330, 170, 60, 26, 100, {tint = PALE, use = Kit.HOMES, crown = Color(1.0, 0.3, 0.55)})
	tower(-100, -420, 70, 24, 96, {tint = PALE, use = Kit.HOMES})
	tower(-90, -2035, 84, 40, 88, {tint = PALE, use = Kit.HOMES, crown = Color(1.0, 0.75, 0.4)})
	tower(-60, -1850, 40, 30, 74, {tint = PALE, use = Kit.HOMES})
	# The condominium row south of the river, slabs side-on to the bay.
	for i in 13:
		var z := 520.0 + i * 185.0 + k.r.randf_range(-30, 30)
		tower(-260.0 + 90.0 * sin(i * 0.5) + k.r.randf_range(-25, 25), z, k.r.randf_range(58, 100), 20, k.r.randf_range(58, 112),
			{tint = [PALE, PALE, PINKISH, CONCRETE][i % 4], use = Kit.HOMES if i % 3 else Kit.OFFICE, rot = 0.15, lit = 0.9,
			crown = [Color(0.1, 0.7, 1.0, 1), Color(0, 0, 0, 0), Color(1.0, 0.2, 0.5, 1), Color(0, 0, 0, 0)][i % 4]})
	for i in 16:
		tower(k.r.randf_range(-1050, -80), k.r.randf_range(-600, 380), k.r.randf_range(28, 48), k.r.randf_range(24, 40), k.r.randf_range(38, 92), {tint = [PALE, STONE, CONCRETE, STEEL][k.r.randi() % 4]})
	fabric(230, [-900, -300, 1700, 3000, 22.0], 0.0, 0.35)
	glitter(3000, -2400, -200, 3600, 5000, 0.0, 0.16)
	shore(40, -2600, 60, 400, 36.0)
	shore(-150, 480, -330, 3100, 40.0)
	freeway(PackedVector2Array([Vector2(-900, -5000), Vector2(-1000, -1500), Vector2(-950, 700), Vector2(-1800, 3200)]), 14.0)
	freeway(PackedVector2Array([Vector2(-6000, -1500), Vector2(-1000, -1450), Vector2(-100, -1400)]), 14.0)
	# Port cranes and a cruise ship lit end to end.
	for i in 3:
		k.beacon(900 + i * 140, 62, 330, 2.5)
		k.light(k.w(900 + i * 140, 40, 330), Kit.SODIUM, 1.4)
	k.prism(Kit.rect(750, -180, 210, 27), 0, 24, Kit.HOMES, 1.6, Color(0.8, 0.8, 0.8))
	k.box(760, -180, 24, 14, 24, 38, Color(0.6, 0.2, 0.15), Color(0.9, 0.35, 0.2, 2))
	for i in 22:
		k.light(k.w(650 + i * 9.5, 26 + 8.0 * sin(i / 21.0 * PI), -180), Kit.GOLD, 0.4)
	k.streak(k.w(750, 14, -180), Kit.GOLD, 80, 0.4, 1)
	k.glow(-1500, -300, 7000, 2200, 0.26, Color(1.0, 0.48, 0.20))
	k.glow(-300, 0, 1800, 800, 0.22, Color(1.0, 0.60, 0.40))

func _charlotte() -> void:
	# Local origin is the crossing of the two main streets; the grid lies 45 degrees off north.
	var g := deg_to_rad(43.0)
	var o := func(a: float, b: float) -> Vector2: return Vector2(a, b).rotated(g)
	var q: Vector2 = o.call(55, -55)
	# The crowned tower (the touch of modernity): tapering stone, then a ring of lit rods.
	k.prism(Kit.rect(q.x, q.y, 58, 58, g), 0, 130, Kit.OFFICE, 0.9, PINKISH)
	k.prism(Kit.rect(q.x, q.y, 53, 53, g), 130, 190, Kit.OFFICE, 0.9, PINKISH)
	k.prism(Kit.rect(q.x, q.y, 46, 46, g), 190, 228, Kit.OFFICE, 0.9, PINKISH)
	for t: Array in [[40.0, 228.0, 243.0], [31.0, 243.0, 255.0], [21.0, 255.0, 265.0]]:
		k.prism(Kit.ngon(q.x, q.y, t[0], t[0], 8, g), t[1], t[2], Kit.MASONRY, 0, STEEL, Color(1.7, 1.75, 1.6, 2), 0.86)
	k.beacon(q.x, 268, q.y, 5)
	k.streak(k.w(q.x, 245, q.y), Kit.HALIDE, 20, 0.6)
	q = o.call(-70, -60)
	tower(q.x, q.y, 56, 40, 153, {rot = g, tint = DARK, use = Kit.OFFICE, lit = 1.0, crown = Color(0.55, 0.8, 1.0)})
	q = o.call(-120, 90)
	tower(q.x, q.y, 50, 38, 132, {rot = g, tint = PALE, lit = 0.9})
	q = o.call(60, 230)
	tower(q.x, q.y, 52, 48, 160, {rot = g, tint = PINKISH, shape = "taper", crown = Color(1.0, 0.85, 0.6)})
	q = o.call(80, 80)
	tower(q.x, q.y, 44, 40, 92, {rot = g, tint = BLUE, use = Kit.GLASS})
	q = o.call(-60, -230)
	tower(q.x, q.y, 46, 36, 98, {rot = g, tint = STONE, shape = "slant", crown = Color(0.3, 1.0, 0.7) * 0.8})
	q = o.call(170, -20)
	tower(q.x, q.y, 40, 34, 84, {rot = g, tint = CONCRETE})
	for i in 16:
		q = o.call(k.r.randfn(0, 230), k.r.randfn(0, 330))
		tower(q.x, q.y, k.r.randf_range(28, 50), k.r.randf_range(24, 42), k.r.randf_range(24, 74), {rot = g, tint = [STONE, BRICK, PALE, CONCRETE][i % 4]})
	fabric(120, [0, 0, 1500, 1500, 16.0], g, 0.4)
	glitter(1900, 0, 0, 4200, 4200, g, 0.08)
	freeway(_ring(1250, 1050, 14, g), 8.0, 14.0)
	freeway(PackedVector2Array([o.call(-7000, -1500), o.call(-1250, -300), o.call(-1100, 900), o.call(-3500, 7000)]), 8.0)
	_stadium(2600, 900)
	_waterfront(1400)
	k.glow(0, 0, 5200, 1900, 0.26, Color(1.0, 0.48, 0.18))
	k.glow(0, 0, 1500, 800, 0.20, Color(1.0, 0.66, 0.38))

func _ring(rx: float, rz: float, n: int, rot: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n + 1:
		out.append(Vector2(cos(TAU * i / n) * rx, sin(TAU * i / n) * rz).rotated(rot))
	return out

func _los_angeles() -> void:
	var g := deg_to_rad(38.0)
	var o := func(a: float, b: float) -> Vector2: return Vector2(a, b).rotated(g)
	var q: Vector2 = o.call(0, 0)
	# Round-shouldered giant with a glass crown.
	k.prism(Kit.ngon(q.x, q.y, 60, 60, 12, g), 0, 235, Kit.OFFICE, 0.95, PALE)
	k.prism(Kit.ngon(q.x, q.y, 52, 52, 12, g), 235, 292, Kit.OFFICE, 0.95, PALE)
	k.prism(Kit.ngon(q.x, q.y, 44, 44, 12, g), 292, 310, Kit.GLASS, 0, STEEL, Color(1.3, 1.45, 1.5, 2))
	k.beacon(q.x, 313, q.y, 6)
	for t: Array in [[-330, 160, 52, 40, 262, DARK, 1], [-60, -330, 50, 40, 229, PINKISH, 2], [70, -270, 48, 38, 171, PINKISH, 2], [-210, -190, 62, 36, 225, STEEL, 1],
			[-330, -60, 60, 40, 213, DARK, 1], [-420, -10, 60, 40, 213, DARK, 1], [-170, 60, 54, 40, 190, STONE, 1], [-240, 330, 48, 48, 221, STEEL, 2], [-80, 200, 46, 40, 163, PALE, 1],
			[-420, 380, 50, 40, 160, CONCRETE, 1], [120, 40, 44, 40, 140, CONCRETE, 1], [-520, 200, 46, 40, 130, STEEL, 2]]:
		q = o.call(t[0], t[1])
		tower(q.x, q.y, t[2], t[3], t[4], {rot = g, tint = t[5], use = t[6], lit = k.r.randf_range(0.7, 1.05), crown = [Color(0, 0, 0, 0), Color(0.6, 0.8, 1.0, 1), Color(1.0, 0.25, 0.15, 1)][k.r.randi() % 3]})
	for c: Vector2 in [Vector2(0, 0), Vector2(26, 26), Vector2(-26, 26), Vector2(26, -26), Vector2(-26, -26)]: # Five glass drums.
		q = o.call(-470 + c.x, -170 + c.y)
		k.prism(Kit.ngon(q.x, q.y, 30, 30, 12), 0, 112 if c == Vector2.ZERO else 100, Kit.GLASS, 0.8, BLUE)
	q = o.call(620, -560)
	tower(q.x, q.y, 34, 34, 110, {rot = g, tint = PALE, use = Kit.MASONRY, lit = 0.4})       # City hall, white pyramid.
	k.prism(Kit.rect(q.x, q.y, 28, 28, g), 110, 138, Kit.MASONRY, 0, PALE, Color(1.4, 1.35, 1.2, 2), 0.12)
	for i in 34:
		q = o.call(k.r.randfn(40, 420), k.r.randfn(80, 520))
		tower(q.x, q.y, k.r.randf_range(28, 60), k.r.randf_range(24, 44), k.r.randf_range(28, 88), {rot = g, tint = [STONE, BRICK, PALE, CONCRETE][i % 4], use = [Kit.MASONRY, Kit.OFFICE][i % 2]})
	for i in 40: # The long boulevard west, ending in the twin triangular towers.
		tower(-1200 - i * 290 + k.r.randf_range(-100, 100), -900 - i * 18 + k.r.randf_range(-120, 120), 40, 34, k.r.randf_range(26, 82), {tint = [PALE, CONCRETE, DARK][i % 3]})
	for i in 2:
		k.prism(PackedVector2Array([Vector2(-12800, -1500 + i * 130), Vector2(-12730, -1470 + i * 130), Vector2(-12790, -1420 + i * 130)]), 0, 174, Kit.OFFICE, 1.0, STEEL)
		k.beacon(-12780, 177, -1460 + i * 130, 5)
	fabric(260, [-300, 200, 2600, 2200, 20.0], g, 0.4)
	_carpet(Vector2(24000, 16000), 16000, false)
	k.glow(-2000, 0, 13000, 2600, 0.30, Color(1.0, 0.46, 0.17))
	k.glow(0, 0, 2200, 900, 0.20, Color(1.0, 0.62, 0.34))

func _town() -> void:
	var g := k.r.randf_range(-0.7, 0.7)
	for i in 5:
		var q := Vector2(k.r.randf_range(-150, 150), k.r.randf_range(-90, 90)).rotated(g)
		tower(q.x, q.y, 24, 20, k.r.randf_range(14, 34), {rot = g, tint = BRICK, use = Kit.MASONRY})
	fabric(45, [0, 0, 650, 480, 9.0], g, 0.15)
	k.box(180, 60, 8, 8, 0, 20, PALE, Color(0.5, 0.42, 0.3, 2)) # Steeple.
	k.box(180, 60, 7, 7, 20, 42, PALE, Color(0.9, 0.8, 0.6, 2), 0.0, 0.03)
	glitter(420, 0, 0, 1300, 1000, g, 0.10)
	freeway(PackedVector2Array([Vector2(-2200, 0).rotated(g), Vector2(0, 0), Vector2(2200, 60).rotated(g)]), 1.0, 5.0, 55.0)
	_water_tower(Vector2(-420, -260))
	if k.r.randf() < 0.6:
		_stadium(700, -520, 0.6)
	_waterfront(700)
	k.glow(0, 0, 1700, 700, 0.17, Color(1.0, 0.50, 0.20))

func _beach() -> void:
	# A barrier-island hotel strip, long axis north to south. params.length metres.
	var len: float = p.get("length", 6000.0)
	var n := int(len / 75.0)
	for i in n:
		var z := (i - n * 0.5) * 75.0
		var h := k.r.randf_range(14, 40) if absf(z) < len * 0.18 else k.r.randf_range(24, 68)
		var c: Color = [Kit.PINK, Kit.CYAN, Kit.GOLD, Kit.GREEN, Kit.HALIDE][k.r.randi() % 5]
		tower(k.r.randf_range(-60, 60), z, 56, k.r.randf_range(22, 50), h, {tint = [PALE, PINKISH, PALE][i % 3], use = Kit.HOMES, lit = 0.9,
			crown = Color(c.r, c.g, c.b, 1) if k.r.randf() < 0.45 else Color(0, 0, 0, 0)})
	fabric(90, [-500, 0, 450, len * 0.5, 12.0], 0.0, 0.1)
	glitter(int(len * 0.28), -400, 0, 700, len * 0.55, 0.0, 0.24)
	shore(-950, -len * 0.5, -950, len * 0.5, 55.0)
	k.glow(-200, 0, len * 0.6, 1200, 0.18, Color(1.0, 0.48, 0.30))

# --- Carpets of light -------------------------------------------------------------
## Street grid seen from height: half-mile arterials, side streets, houses, shopping strips, freeways, ball parks.
func _carpet(size: Vector2, count: int, ground: bool) -> void:
	var r := k.r
	var hf: Callable = p.get("height", Callable())
	var hx := size.x * 0.5
	var hz := size.y * 0.5
	var y := func(q: Vector2) -> float: return hf.call(q.x, q.y) if hf.is_valid() else 0.0
	var noise := FastNoiseLite.new()
	noise.seed = r.randi()
	noise.frequency = 0.00035
	# Some neighbourhoods are parks, hills or fields: dark.
	var dens := func(q: Vector2) -> float: return clampf(0.62 + noise.get_noise_2d(q.x, q.y) * 1.5, 0.0, 1.0) * smoothstep(1.0, 0.8, maxf(absf(q.x) / hx, absf(q.y) / hz))
	# Old roads bend the grid a little; no real one is ruled.
	var bend := func(q: Vector2) -> Vector2:
		return Vector2(sin(q.y * 0.00071 + 1.0) + 0.6 * sin(q.y * 0.0017 + q.x * 0.0004), sin(q.x * 0.00063) + 0.6 * sin(q.x * 0.0019 - q.y * 0.0003 + 2.0)) * 85.0
	if ground:
		k.ground(size * 1.5, 48, y, Color(0.045, 0.05, 0.04), dens, bend)
	const BLOCK := 805.0
	var nx := int(hx / BLOCK)
	var nz := int(hz / BLOCK)
	for pass_z in 2:
		var lines := nx if pass_z == 1 else nz
		var half := hz if pass_z == 1 else hx
		for i in range(-lines, lines + 1):
			var busy := r.randf_range(0.5, 1.0)
			var t := -half
			var mercury := r.randf() < 0.22
			while t < half:
				t += 58.0
				var q := (Vector2(i * BLOCK, t) if pass_z == 1 else Vector2(t, i * BLOCK)) + Vector2(r.randf_range(-6, 6), r.randf_range(-6, 6))
				if r.randf() > 0.25 + dens.call(q):
					continue
				q += bend.call(q)
				var c := Kit.MERCURY if mercury else Kit.SODIUM
				k.light(k.w(q.x, 9.0 + y.call(q), q.y), c, 1.15 * busy * r.randf_range(0.7, 1.2))
				if r.randf() < 0.06 * busy: # Signs and shopfronts.
					var s: Color = [Kit.RED, Kit.HALIDE, Kit.GOLD, Kit.GREEN, Kit.PINK, Kit.CYAN, Kit.HALIDE][r.randi() % 7]
					k.light(k.w(q.x + r.randf_range(-22, 22), 6.0 + y.call(q), q.y + r.randf_range(-22, 22)), s, r.randf_range(0.6, 2.0), Kit.SIGN)
			if r.randf() < 0.8: # Headlights and tail lights on the avenue.
				var a := Vector2(i * BLOCK, -half * 0.95) if pass_z == 1 else Vector2(-half * 0.95, i * BLOCK)
				var b := Vector2(i * BLOCK, half * 0.95) if pass_z == 1 else Vector2(half * 0.95, i * BLOCK)
				var road := _split(a, b, 900.0)
				for m in road.size():
					road[m] += bend.call(road[m])
				freeway(road, 1.0, 3.5 * busy, 0.0, hf)
	# Shopping centres: tight lots of white and green.
	for i in int(size.x * size.y / 1.2e7):
		var c := Vector2(roundf(r.randf_range(-hx, hx) / BLOCK) * BLOCK + 110.0, roundf(r.randf_range(-hz, hz) / BLOCK) * BLOCK + 110.0)
		var col: Color = [Kit.HALIDE, Kit.MERCURY, Kit.FLUORO][r.randi() % 3]
		for j in 42:
			var q := c + Vector2((j % 7) * 26.0, (j / 7) * 30.0)
			k.light(k.w(q.x, 9.0 + y.call(q), q.y), col, r.randf_range(0.5, 1.1), Kit.SIGN)
	for i in maxi(int(size.x * size.y / 5e7), 1):
		var c := Vector2(r.randf_range(-hx, hx) * 0.8, r.randf_range(-hz, hz) * 0.8)
		_stadium(c.x, c.y, 0.7, y.call(c))
	freeway(_bowed(Vector2(-hx, -hz * 0.35), Vector2(hx, hz * 0.05), 0.06, 14), 7.0, 26.0, 62.0, hf)
	freeway(_bowed(Vector2(hx * 0.25, -hz), Vector2(-hx * 0.1, hz), 0.05, 12), 7.0, 26.0, 62.0, hf)
	# Side streets and homes take what is left, on finer lines.
	var tries := 0
	while k.lights.v.size() < count and tries < count * 4:
		tries += 1
		var q := Vector2(r.randf_range(-hx, hx), r.randf_range(-hz, hz))
		if r.randf() > dens.call(q):
			continue
		var h12 := r.randf()
		if h12 < 0.42:
			if fposmod(floorf(q.x / BLOCK) + floorf(q.y / BLOCK), 2.0) < 1.0:
				q.x = snappedf(q.x, BLOCK / 8.0) + r.randf_range(-4, 4)
				q.y = snappedf(q.y, 61.0)
			else:
				q.y = snappedf(q.y, BLOCK / 8.0) + r.randf_range(-4, 4)
				q.x = snappedf(q.x, 61.0)
			var old := noise.get_noise_2d(q.x * 1.7 + 900.0, q.y * 1.7) > 0.05
			q += bend.call(q)
			k.light(k.w(q.x, 7.0 + y.call(q), q.y), Kit.MERCURY if old else Kit.SODIUM, r.randf_range(0.25, 0.6))
		else:
			q += bend.call(q)
			k.light(k.w(q.x, 3.0 + y.call(q), q.y), Kit.TUNGSTEN if r.randf() < 0.8 else Kit.FLUORO, r.randf_range(0.08, 0.34), Kit.WINDOW)
	if ground:
		k.glow(0, 0, maxf(size.x, size.y) * 0.5, 1500, 0.16, Color(1.0, 0.46, 0.16))

func _split(a: Vector2, b: Vector2, step: float) -> PackedVector2Array:
	var n := maxi(int(a.distance_to(b) / step), 1)
	var out := PackedVector2Array()
	for i in n + 1:
		out.append(a.lerp(b, float(i) / n))
	return out

# --- Furniture ------------------------------------------------------------------
func _stadium(x: float, z: float, scale := 1.0, y := 0.0) -> void:
	for i in 6:
		var a := TAU * i / 6.0
		var q := Vector2(x + cos(a) * 95 * scale, z + sin(a) * 70 * scale)
		k.box(q.x, q.y, 1.2, 1.2, y, y + 32 * scale, STEEL)
		for j in 5:
			k.light(k.w(q.x + (j - 2) * 2.4, y + 32 * scale + (j % 2) * 2.0, q.y), Kit.HALIDE, 1.2 * scale, Kit.STADIUM)
		k.streak(k.w(q.x, y + 32, q.y), Kit.HALIDE, 6, 0.25)
	k.prism(Kit.ngon(x, z, 170 * scale, 125 * scale, 12), y, y + 12 * scale, 0, 0, CONCRETE, Color(0.35, 0.38, 0.36, 2))

func _refinery() -> void:
	var r := k.r
	for i in 15:
		var x := r.randf_range(-420, 420)
		var z := r.randf_range(-160, 160)
		var h := r.randf_range(22, 72)
		k.prism(Kit.ngon(x, z, 5, 5, 7), 0, h, 0, 0, STEEL, Color(0.20, 0.11, 0.035, 2))
		for j in int(h / 5.5): # Landing lights up the ladders.
			k.light(k.w(x + 3.5 * sin(j * 1.3), 4 + j * 5.5, z + 3.5 * cos(j * 1.3)), Kit.SODIUM if r.randf() < 0.7 else Kit.HALIDE, r.randf_range(0.2, 0.6))
		if h > 55:
			k.beacon(x, h + 2, z, 3)
	for i in 14:
		k.prism(Kit.ngon(r.randf_range(-700, 700), r.randf_range(180, 420), 44, 44, 14), 0, 14, 0, 0, CONCRETE * 0.6, Color(0.05, 0.032, 0.014, 2))
	for i in 340: # Pipe racks.
		var x := snappedf(r.randf_range(-430, 430), 18.0)
		k.light(k.w(x, r.randf_range(3, 24), snappedf(r.randf_range(-190, 190), 55.0)), [Kit.SODIUM, Kit.SODIUM, Kit.HALIDE, Kit.MERCURY][r.randi() % 4], r.randf_range(0.15, 0.6))
	for i in 2: # Flares.
		var x := -520.0 + i * 1100.0
		k.box(x, -40, 2, 2, 0, 76, STEEL)
		k.light(k.w(x, 81, -40), Color(1.0, 0.36, 0.07), 9.0, Kit.STEADY)
		k.light(k.w(x, 86, -40), Color(1.0, 0.24, 0.04), 4.0, Kit.STEADY)
		k.streak(k.w(x, 82, -40), Kit.SODIUM, 5, 0.5)
	_waterfront(420)
	k.glow(0, 0, 1500, 600, 0.20, Color(1.0, 0.45, 0.14))

func _airport() -> void:
	# The runway lies along local z; aircraft come in from the south (+z) heading north.
	for i in 48:
		for s: float in [-1.0, 1.0]:
			k.light(k.w(30 * s, 1, 1500 - i * 60), Kit.HALIDE if i < 38 else Kit.GOLD, 0.30)
			k.light(k.w(110 + 14 * s, 1, 1500 - i * 60), Color(0.08, 0.2, 1.0), 0.16)
	for i in 9:
		k.light(k.w((i - 4) * 7.0, 1, 1510), Kit.GREEN, 0.5)
	for i in 28: # Approach bars and the rolling flash, slowed right down.
		for j in (5 if i != 9 else 15):
			k.light(k.w((j - (2 if i != 9 else 7)) * 3.2, 3 + i * 0.4, 1560 + i * 30), Kit.HALIDE, 0.16)
		if i > 9:
			k.light(k.w(0, 4 + i * 0.4, 1560 + i * 30), Kit.HALIDE, 1.2, Kit.STROBE, 0.5, Vector3.ZERO, fposmod(i * 0.03, 1.0))
	var glide := k.w(0, 2, 1350) - k.w(0, 330, 7600)
	for i in 2: # Two on the glide path: landing lights, wing tips, slow belly beacon.
		var ph := 0.5 * i + 0.2
		var rate := 1.0 / 92.0
		var o := k.w(0, 330, 7600)
		k.light(o, Color(1.0, 0.95, 0.85), 2.6, Kit.AIRCRAFT, rate, glide, ph)
		k.light(o + k.w(3, 0, 0) - k.w(0, 0, 0), Color(1.0, 0.95, 0.85), 1.6, Kit.AIRCRAFT, rate, glide, ph)
		k.light(o + k.w(-15, 1, 6) - k.w(0, 0, 0), Kit.RED, 0.7, Kit.AIRCRAFT, rate, glide, ph)
		k.light(o + k.w(15, 1, 6) - k.w(0, 0, 0), Kit.GREEN, 0.7, Kit.AIRCRAFT, rate, glide, ph)
	k.prism(Kit.ngon(420, 0, 12, 12, 8), 0, 46, 0, 0, CONCRETE, Color(0, 0, 0, 3))
	k.prism(Kit.ngon(420, 0, 17, 17, 8), 46, 53, 0, 0, DARK, Color(0.25, 0.5, 0.4, 1))
	k.light(k.w(420, 58, 0), Kit.GREEN, 2.5, Kit.STROBE, 0.2)
	k.light(k.w(420, 58, 0), Kit.HALIDE, 2.5, Kit.STROBE, 0.2)
	for i in 4:
		k.prism(Kit.rect(520 + i * 20, -300 + i * 190, 60, 160), 0, 15, Kit.OFFICE, 1.4, PALE)
	for i in 60:
		k.light(k.w(r_x(430, 760), 14, k.r.randf_range(-500, 500)), Kit.SODIUM if i % 3 else Kit.HALIDE, 0.6)
	k.glow(500, 0, 1800, 600, 0.14, Color(1.0, 0.52, 0.22))

func r_x(a: float, b: float) -> float:
	return k.r.randf_range(a, b)

func _mast() -> void:
	# A small farm of radio masts. params.count, params.height.
	for i in int(p.get("count", 3)):
		var x := i * 120.0 - 120.0
		var z := 60.0 * sin(i * 2.2)
		var h: float = p.get("height", 210.0) * k.r.randf_range(0.8, 1.05)
		k.box(x, z, 2.2, 2.2, 0, h, Color(0.42, 0.14, 0.10))
		k.beacon(x, h + 2, z, 6)
		for j in 3:
			k.light(k.w(x, h * (0.25 + j * 0.25), z), Kit.RED, 0.8, Kit.STEADY)

func _water_tower(at := Vector2.ZERO) -> void:
	var glow := Color(0.75, 0.80, 0.72, 2)
	k.prism(Kit.ngon(at.x, at.y, 5, 5, 8), 0, 31, 0, 0, PALE, Color(0.25, 0.26, 0.23, 2))
	for q: Array in [[6.0, 31.0, 34.5, 2.6], [15.6, 34.5, 39.0, 1.12], [17.5, 39.0, 41.0, 0.94], [16.4, 41.0, 45.0, 0.62], [10.2, 45.0, 46.5, 0.1]]:
		k.prism(Kit.ngon(at.x, at.y, q[0], q[0], 14), q[1], q[2], 0, 0, PALE, glow, q[3])
	k.beacon(at.x, 48.5, at.y, 2.5)
	k.streak(k.w(at.x, 38, at.y), Kit.HALIDE, 7, 0.2)

func _ferris_wheel() -> void:
	var rad: float = p.get("radius", 24.0)
	var c := k.w(0, rad + 5, 0)
	var u := k.w(1, 0, 0) - k.w(0, 0, 0)
	var cols: Array = [[Kit.PINK, Kit.GOLD], [Kit.CYAN, Kit.PINK], [Kit.GOLD, Kit.RED]][k.r.randi() % 3]
	for i in 48:
		k.light(c, cols[(i / 4) % 2], 0.65, Kit.WHEEL, 0.012, u * rad, i / 48.0)
	for s in 8:
		for j in range(1, 7):
			k.light(c, Kit.HALIDE if j % 2 else cols[0], 0.32, Kit.WHEEL, 0.012, u * rad * j / 7.0, s / 8.0)
	k.box(-5, 0, 1.2, 1.2, 0, rad + 5, STEEL)
	k.box(5, 0, 1.2, 1.2, 0, rad + 5, STEEL)
	for i in 70: # The rest of the fair.
		k.light(k.w(k.r.randf_range(-130, 130), k.r.randf_range(2, 9), k.r.randf_range(-40, 40)), [Kit.PINK, Kit.CYAN, Kit.GOLD, Kit.RED, Kit.GREEN, Kit.GOLD][i % 6], k.r.randf_range(0.2, 0.6), Kit.SIGN)
	k.streak(c, cols[0], rad, 0.5)
	k.glow(0, 0, 420, 160, 0.15, Color(1.0, 0.45, 0.35))

func _billboard() -> void:
	# Lit from below. The face looks along local +z. params.color.
	var c: Color = p.get("color", [Color(0.9, 0.75, 0.45), Color(0.35, 0.65, 0.95), Color(0.95, 0.35, 0.30), Color(0.55, 0.85, 0.60)][k.r.randi() % 4])
	k.box(0, 0, 14.6, 0.5, 6.5, 11.2, Color(c.r, c.g, c.b, 0.5), Color(c.r, c.g, c.b, 2))
	k.box(0, 0.05, 9.0, 0.7, 8.2, 9.4, PALE, Color(1.0, 0.95, 0.85, 2)) # A line of lettering, too far to read.
	k.box(0, -0.6, 0.7, 0.7, 0, 6.5, STEEL)
	for i in 4:
		k.light(k.w((i - 1.5) * 3.6, 6.2, 1.4), Kit.HALIDE, 0.22)

func _lamp_chain() -> void:
	# params.path: PackedVector2Array in map metres relative to the item; step, color, y, twin.
	var line: PackedVector2Array = p.get("path", PackedVector2Array([Vector2(0, 0), Vector2(0, -3000)]))
	var step: float = p.get("step", 60.0)
	var y: float = p.get("lamp_y", 11.0)
	var c: Color = p.get("color", Kit.SODIUM)
	var carry := 0.0
	for i in line.size() - 1:
		var len := line[i].distance_to(line[i + 1])
		var side: Vector2 = (line[i + 1] - line[i]).normalized().orthogonal() * p.get("half", 1.8)
		while carry < len:
			var q := line[i].lerp(line[i + 1], carry / len)
			for s: float in ([-1.0, 1.0] if p.get("twin", true) else [0.0]):
				k.light(k.w(q.x + side.x * s, y, q.y + side.y * s), c, 0.7)
			carry += step
		carry -= len
	if p.get("cars", 0.0) > 0.0:
		freeway(line, p.get("deck_y", 1.0), p.cars, 0.0)

func _overpass() -> void:
	# A lit flyover along local x with its own traffic. params.length, params.deck_y.
	var len: float = p.get("length", 900.0)
	var y: float = p.get("deck_y", 13.0)
	k.box(0, 0, len, 22, y - 2.2, y, CONCRETE, Color(0.05, 0.028, 0.01, 3))
	for s: float in [-1.0, 1.0]:
		k.box(0, 11 * s, len, 0.4, y, y + 1.0, CONCRETE, Color(0.10, 0.055, 0.018, 2))
	for i in int(len / 42.0):
		k.box(-len * 0.5 + 21 + i * 42.0, 0, 2.2, 9, 0, y - 2, CONCRETE)
	for i in int(len / 60.0):
		k.light(k.w(-len * 0.5 + 30 + i * 60.0, y + 10, 0), Kit.SODIUM, 0.75)
	freeway(PackedVector2Array([Vector2(-len * 0.5, 0), Vector2(len * 0.5, 0)]), y + 0.8, 22.0, 0.0)
