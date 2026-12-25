extends RefCounted
## Lamps, grilles, panel lines and add-ons per body. Positions are metres from the ground.
const Kit := preload("res://src/car/visual/mesh_kit.gd")
const F := Kit.FRONT
const R := Kit.REAR
const SD := Kit.SIDE
const T := Kit.TOP

const TAIL := Color(1, 1, 0, 0)       ## r tail, g brake, b head, a reverse
const BRAKE := Color(0.12, 1, 0, 0)
const HEAD := Color(0, 0, 1, 0)
const DRL := Color(0, 0, 0.35, 0)
const REV := Color(0, 0, 0, 1)
const AMBER := 2.0                    ## Accent value the lamp shader reads as an amber lens.

const GLOSS := Color(0.006, 0.006, 0.008)
const MATTE := Color(0.010, 0.010, 0.011)
const CHROME := Color(0.75, 0.76, 0.78)
const CARBON := Color(0.016, 0.016, 0.018)

var b
var k: Kit
var hw: float
var za: float
var nose: float
var tail: float

static func add(builder) -> void:
	var d := new()
	d.b = builder
	d.k = builder.k
	d.hw = builder.hw
	d.za = builder.za
	d.nose = builder.nose
	d.tail = builder.tail
	d.call("_" + (builder.spec.shape if d.has_method("_" + builder.spec.shape) else "wedge"))

static func v(a: Array) -> PackedVector2Array:
	var o := PackedVector2Array()
	for i in range(0, a.size(), 2):
		o.append(Vector2(a[i], a[i + 1]))
	return o

static func rect(x0: float, y0: float, x1: float, y1: float) -> Array:
	return [x0, y0, x1, y0, x1, y1, x0, y1]

func gloss(view: int, a: Array, r := 0.02, off := 0.004, mir := true) -> void:
	k.style(GLOSS, 0.08)
	k.patch(Kit.TRIM, view, Kit.round_poly(v(a), r), off, 0.25, mir)

func matte(view: int, a: Array, r := 0.02, off := 0.004, mir := true) -> void:
	k.style(MATTE, 0.85)
	k.patch(Kit.TRIM, view, Kit.round_poly(v(a), r), off, 0.5, mir)

func solid(view: int, a: Array, c: Color, rough := 0.3, metal := 0.0, r := 0.02, off := 0.004, mir := true) -> void:
	k.style(c, rough, metal)
	k.patch(Kit.TRIM, view, Kit.round_poly(v(a), r), off, 0.0, mir)

func painted(view: int, a: Array, r := 0.02, off := 0.006, mir := true) -> void:
	k.style(Color.WHITE, 0.3)
	k.patch(Kit.PAINT, view, Kit.round_poly(v(a), r), off, 0.0, mir)

func lamp(view: int, a: Array, ch: Color, r := 0.01, off := 0.007, mir := true, accent := 0.0) -> void:
	k.style(ch, accent)
	k.patch(Kit.LIGHT, view, Kit.round_poly(v(a), r, 0.05), off, 0.0, mir)

func disc(surf: int, view: int, c: Vector2, r: float, ch: Color, off := 0.007, rough := 0.1, metal := 0.0, aspect := 1.0, dish := 0.0, mir := true) -> void:
	k.style(ch, rough if surf != Kit.LIGHT else 0.0, metal)
	k.patch(surf, view, Kit.circle(c, Vector2(r * aspect, r), 18), off, dish, mir)

func line(view: int, a: Array, w := 0.006, mir := true) -> void:
	k.style(Color(0.003, 0.003, 0.003), 0.9)
	k.stroke(Kit.TRIM, view, v(a), w, 0.0015, mir)

func trim_line(view: int, a: Array, w: float, c := GLOSS, rough := 0.3, metal := 0.0, off := 0.004, mir := true) -> void:
	k.style(c, rough, metal)
	k.stroke(Kit.TRIM, view, v(a), w, off, mir)

func light_line(view: int, a: Array, w: float, ch: Color, off := 0.008, mir := true) -> void:
	k.style(ch, 0.0)
	k.stroke(Kit.LIGHT, view, v(a), w, off, mir)

## Round tail lamp: dark bezel, glowing ring, brake core.
func quad(c: Vector2, r: float, view := R) -> void:
	disc(Kit.TRIM, view, c, r, Color(0.02, 0.0, 0.0), 0.006)
	k.style(TAIL, 0.0)
	var pts := PackedVector3Array()
	var nn := PackedVector3Array()
	var tt := PackedInt32Array()
	for i in 25:
		var a := Vector2(cos(i * TAU / 24.0), sin(i * TAU / 24.0))
		for f: float in [0.93, 0.62]:
			k.project(view, c.x + a.x * r * f, c.y + a.y * r * f)
			pts.append(k.hit_p + k.hit_n * 0.012)
			nn.append(k.hit_n)
		if i < 24:
			var q := i * 2
			tt.append_array([q, q + 1, q + 3, q, q + 3, q + 2])
	k.soup(Kit.LIGHT, pts, nn, tt)
	disc(Kit.LIGHT, view, c, r * 0.5, BRAKE, 0.011)

func round_head(c: Vector2, r: float, ch := HEAD, view := F) -> void:
	disc(Kit.TRIM, view, c, r * 1.12, GLOSS, 0.006, 0.1)
	disc(Kit.TRIM, view, c, r, Color(0.5, 0.52, 0.55), 0.009, 0.08, 1.0)
	disc(Kit.LIGHT, view, c, r * 0.72, ch, 0.012)

func doors(z0: float, z1: float, top0: float, top1: float, rake := 0.05, low := 0.24) -> void:
	line(SD, [z0 + 0.02, top0, z0, 0.62, z0 + 0.01, low + 0.05, z0 + 0.06, low, z1 - 0.12, low, z1 - 0.03, low + 0.10, z1 + rake * 0.4, 0.6, z1 + rake, top1])

func handle(z: float, y: float) -> void:
	k.style(Color.WHITE, 0.3)
	k.project(SD, z, y)
	k.blob(Kit.PAINT, k.hit_p + Vector3(0.004, 0, 0), Vector3(0.014, 0.014, 0.075), 0.5)
	solid(SD, [z - 0.09, y - 0.022, z + 0.09, y - 0.022, z + 0.09, y + 0.022, z - 0.09, y + 0.022], MATTE, 0.6, 0.0, 0.02, 0.0015)

func mirror(z: float, y: float, x := 0.0, painted_shell := true, size := Vector3(0.095, 0.062, 0.055)) -> void:
	var bx := (x if x > 0.0 else hw * 0.99) + size.x * 0.55
	var c := Vector3(bx, y, z)
	k.style(Color.WHITE if painted_shell else GLOSS, 0.2)
	k.blob(Kit.PAINT if painted_shell else Kit.TRIM, c, size, 0.62, true, Basis(Vector3.UP, 0.15), 14, 9)
	k.style(Color(0.35, 0.38, 0.42), 0.03, 1.0)
	k.blob(Kit.TRIM, c + Vector3(-0.004, 0, size.z * 0.55), Vector3(size.x * 0.86, size.y * 0.8, size.z * 0.5), 0.6, true, Basis(Vector3.UP, 0.15), 12, 7)
	k.style(GLOSS, 0.4)
	k.tube(Kit.TRIM, c + Vector3(-size.x * 0.5, -size.y * 0.4, 0), c + Vector3(-size.x * 0.55 - 0.12, -size.y * 0.4 - 0.05, 0.0), 0.018, true, 8)

func plate(y: float, w := 0.21) -> void:
	matte(R, rect(-w - 0.04, y - 0.075, w + 0.04, y + 0.075), 0.02, 0.002, false)
	solid(R, rect(-w, y - 0.052, w, y + 0.052), Color(0.02, 0.022, 0.03), 0.35, 0.0, 0.01, 0.008, false)
	# House mark: three plain bars, no lettering.
	for x: float in [-0.09, 0.0, 0.09]:
		k.style(Color(0, 0, 0, 0), 0.35)
		k.patch(Kit.LIGHT, R, v(rect(x - 0.03, y - 0.006, x + 0.03, y + 0.006)), 0.011, 0.0, false)

func exhaust(x: float, y: float, r := 0.045, aspect := 1.0, back := 0.03, pair := true) -> void:
	k.project(R, x, y)
	var c := Vector3(x, y, k.hit_p.z)
	k.style(Color(0.42, 0.43, 0.46), 0.22, 1.0)
	k.sweep(Kit.TRIM, PackedVector3Array([c + Vector3(0, 0, -0.16), c + Vector3(0, 0, back)]), Kit.circle(Vector2.ZERO, Vector2(r * aspect, r), 18), Vector3.RIGHT, pair and x > 0.01)
	k.style(Color(0.002, 0.002, 0.002), 1.0)
	k.sweep(Kit.TRIM, PackedVector3Array([c + Vector3(0, 0, -0.1), c + Vector3(0, 0, back + 0.002)]), Kit.circle(Vector2.ZERO, Vector2(r * aspect, r) * 0.84, 18), Vector3.RIGHT, pair and x > 0.01)

func diffuser(y0: float, y1: float, x: float, fins := 3) -> void:
	matte(R, [-x, y0, x, y0, x * 0.88, y1, -x * 0.88, y1], 0.03, 0.004, false)
	k.style(CARBON, 0.4)
	for i in fins:
		var fx := x * 0.75 * (float(i) + (0.5 if fins % 2 == 0 else 0.0)) / (fins * 0.5) * 0.9
		if fx > x * 0.85:
			break
		k.project(R, fx, (y0 + y1) * 0.5)
		var z := k.hit_p.z
		k.hexa(Kit.TRIM, [Vector3(fx - 0.006, y0 - 0.02, z - 0.25), Vector3(fx + 0.006, y0 - 0.02, z - 0.25), Vector3(fx + 0.006, y0 - 0.012, z + 0.022), Vector3(fx - 0.006, y0 - 0.012, z + 0.022),
			Vector3(fx - 0.006, y1 - 0.02, z - 0.3), Vector3(fx + 0.006, y1 - 0.02, z - 0.3), Vector3(fx + 0.006, y1 - 0.05, z + 0.018), Vector3(fx - 0.006, y1 - 0.05, z + 0.018)], fx > 0.001)

func skirts(h := 0.06, out := 0.012, surf := Kit.TRIM) -> void:
	k.style(CARBON if surf == Kit.TRIM else Color.WHITE, 0.35)
	var path := PackedVector3Array()
	for i in 9:
		var z := lerpf(-za + b.arch_r + 0.02, za - b.arch_r - 0.02, i / 8.0)
		var c: PackedVector2Array = b._section(z)
		path.append(Vector3(b.bspline(c, 1.0).x + out - 0.02, c[0].y + 0.005, z))
	k.sweep(surf, path, v([-0.05, -0.025, 0.028, -0.025, 0.034, -0.012, 0.012, h - 0.02, -0.05, h - 0.01]), Vector3.RIGHT, true)

func lip(y: float, out := 0.03, surf := Kit.TRIM, th := 0.018) -> void:
	k.style(CARBON if surf == Kit.TRIM else Color.WHITE, 0.35)
	var top := PackedVector3Array()
	var c: PackedVector2Array = b._section(nose + 0.06)
	var w: float = b.bspline(c, 1.0).x
	var n := 15
	for j in 4:
		for i in n:
			var x := float(i) / (n - 1) * w
			k.project(F, minf(x, w - 0.03), y + 0.05)
			var z := k.hit_p.z
			var o := out if j in [1, 2] else -0.12
			top.append(Vector3(x + (0.01 if i == n - 1 else 0.0), y + (th * 0.5 if j < 2 else -th * 0.5), z - o))
	k.grid(top, n, 4, Vector3(0, y, nose + 0.3), k.fill_cells(n, 4, surf))

## One-piece hoop spoiler from deck to deck.
func hoop(z: float, y: float, w: float, chord := 0.12, th := 0.02, lean := 0.05, surf := Kit.PAINT, post := 0.86) -> void:
	k.style(Color.WHITE if surf == Kit.PAINT else GLOSS, 0.3)
	var path := PackedVector3Array()
	var fx := w * post
	var d0: float = b.top_y(minf(fx, hw * 0.8), minf(z - lean, tail - 0.13)) - 0.02
	var ctl := PackedVector2Array([Vector2(fx, d0), Vector2(lerpf(fx, w, 0.6), lerpf(d0, y, 0.5)), Vector2(w, y - 0.03), Vector2(w - 0.03, y), Vector2(w * 0.7, y + 0.008), Vector2(w * 0.35, y + 0.012), Vector2(0, y + 0.012)])
	var half: Array[Vector3] = []
	for i in 25:
		var q: Vector2 = b.bspline(ctl, i / 4.0)
		half.append(Vector3(q.x, q.y, z + lean * clampf((q.y - d0) / maxf(y - d0, 0.01), 0.0, 1.0)))
	for i in 25:
		path.append(half[i])
	for i in range(23, -1, -1):
		path.append(half[i] * Vector3(-1, 1, 1))
	var c := chord * 0.5
	k.sweep(surf, path, v([-c, 0.0, -c * 0.7, th * 0.55, 0.0, th * 0.7, c * 0.8, th * 0.35, c, 0.0, c * 0.8, -th * 0.2, 0.0, -th * 0.4, -c * 0.7, -th * 0.4]), Vector3(0, 0, 1))

## Blade on two uprights with end plates.
func wing(z: float, y: float, w: float, chord := 0.2, posts := 0.45, surf := Kit.PAINT, plates := true, th := 0.026) -> void:
	k.style(Color.WHITE if surf == Kit.PAINT else GLOSS, 0.3)
	var path := PackedVector3Array()
	for i in 13:
		var x := lerpf(-w, w, i / 12.0)
		path.append(Vector3(x, y + 0.015 * (1.0 - pow(x / w, 2.0)), z))
	var c := chord * 0.5
	k.sweep(surf, path, v([-c, 0.0, -c * 0.7, th * 0.6, 0.0, th * 0.9, c * 0.8, th * 1.0, c, th * 1.1, c * 0.8, th * 0.4, 0.0, -th * 0.3, -c * 0.7, -th * 0.4]), Vector3(0, 0, 1))
	var d: float = b.top_y(posts, minf(z, tail - 0.13)) - 0.02
	k.hexa(surf, [Vector3(posts - 0.012, d, z - c), Vector3(posts + 0.012, d, z - c), Vector3(posts + 0.012, d, z + c * 0.9), Vector3(posts - 0.012, d, z + c * 0.9),
		Vector3(posts - 0.01, y, z - c * 0.6), Vector3(posts + 0.01, y, z - c * 0.6), Vector3(posts + 0.01, y, z + c * 0.7), Vector3(posts - 0.01, y, z + c * 0.7)])
	if plates:
		k.box(surf, Vector3(w, y - 0.01, z), Vector3(0.007, 0.045, c * 1.08), true)

func wipers(z: float) -> void:
	k.style(MATTE, 0.6)
	for x: float in [-0.42, 0.12]:
		var a := Vector3(x, b.top_y(x, z) + 0.02, z)
		var e := Vector3(x + 0.42, b.top_y(minf(absf(x + 0.42), 0.6), z) + 0.045, z + 0.04)
		k.tube(Kit.TRIM, a, e, 0.006, false, 5)

func roll_hoops(z: float, y: float) -> void:
	k.style(GLOSS, 0.25)
	var path := PackedVector3Array()
	for i in 11:
		var a := PI * i / 10.0
		path.append(Vector3(0.35 + cos(a) * 0.16, y - 0.18 + pow(sin(a), 0.6) * 0.18, z))
	k.sweep(Kit.TRIM, path, Kit.circle(Vector2.ZERO, Vector2(0.022, 0.022), 8), Vector3(0, 0, 1), true)

func soft_top(z0: float, z1: float, w: float) -> void:
	k.style(Color(0.012, 0.012, 0.014), 0.95)
	var y: float = b.top_y(0.2, z1 + 0.06)
	k.blob(Kit.TRIM, Vector3(0, y - 0.01, (z0 + z1) * 0.5), Vector3(w, 0.055, (z1 - z0) * 0.5), 0.5, false, Basis.IDENTITY, 22, 9)

## Lid and lamp box that rotate up around the hinge (see body.gdshaderinc).
func popups(x0: float, x1: float, z0: float, z1: float) -> void:
	k.flag = 1.0
	k.style(Color.WHITE, 0.3)
	k.patch(Kit.PAINT, T, Kit.round_poly(v(rect(x0, z0, x1, z1)), 0.025), 0.005)
	var y0 := 9.0
	for x: float in [x0, x1]:
		k.project(T, x, z0 + 0.01)
		y0 = minf(y0, k.hit_p.y)
	k.project(T, (x0 + x1) * 0.5, z1)
	var y1: float = k.hit_p.y - 0.01
	# The lamp face leans back while closed so that it looks straight ahead when raised.
	const A := 0.5
	var h := 0.115
	var low := Vector2(y0 - h * cos(A), z0 + 0.012 + h * sin(A))
	k.style(MATTE, 0.5)
	k.hexa(Kit.TRIM, [Vector3(x0 + 0.008, low.x, low.y), Vector3(x1 - 0.008, low.x, low.y), Vector3(x1 - 0.008, y1 - 0.09, z1), Vector3(x0 + 0.008, y1 - 0.09, z1),
		Vector3(x0 + 0.008, y0 - 0.004, z0 + 0.012), Vector3(x1 - 0.008, y0 - 0.004, z0 + 0.012), Vector3(x1 - 0.008, y1, z1), Vector3(x0 + 0.008, y1, z1)])
	var tilt := Basis(Vector3.RIGHT, -A)
	var c := Vector3((x0 + x1) * 0.5, (y0 - 0.004 + low.x) * 0.5, z0 + 0.012 + h * sin(A) * 0.5)
	k.style(Color(0.5, 0.5, 0.52), 0.1, 1.0)
	k.box(Kit.TRIM, c + tilt * Vector3(0, 0, -0.002), Vector3((x1 - x0) * 0.5 - 0.022, h * 0.5 - 0.012, 0.003), true, tilt)
	k.style(HEAD, 0.0)
	k.box(Kit.LIGHT, c + tilt * Vector3(0, 0, -0.005), Vector3((x1 - x0) * 0.5 - 0.034, h * 0.5 - 0.022, 0.003), true, tilt)
	k.flag = 0.0
	line(T, [x0, z1, x0, z0, x1, z0, x1, z1, x0, z1])
	b.hinge = Vector2(y1 + 0.006, z1)
	b.headlights = Vector3((x0 + x1) * 0.5, y0 + 0.08, z0)

func side_rep(z: float, y: float) -> void:
	k.style(Color(0, 0, 0.06, 0), AMBER)
	k.patch(Kit.LIGHT, SD, Kit.circle(Vector2(z, y), Vector2(0.03, 0.012), 10), 0.004)

# --- Cars ---------------------------------------------------------------------------

func _wedge() -> void:
	# Full-width lamp band under the hood edge.
	gloss(F, rect(-0.74, 0.405, 0.74, 0.475), 0.012, 0.003, false)
	light_line(F, [0.2, 0.466, 0.5, 0.467, 0.73, 0.468], 0.009, HEAD)
	light_line(F, [-0.2, 0.466, 0.2, 0.466], 0.004, DRL, 0.008, false)
	for i in 4:
		var x := 0.36 + i * 0.098
		lamp(F, rect(x, 0.418, x + 0.074, 0.452), HEAD, 0.006)
	matte(F, [-0.46, 0.175, 0.46, 0.175, 0.52, 0.30, -0.52, 0.30], 0.02, 0.003, false)
	matte(F, [0.60, 0.19, 0.76, 0.19, 0.76, 0.31, 0.63, 0.31], 0.02)
	for y: float in [0.215, 0.255]:
		trim_line(F, [-0.48, y, 0.48, y], 0.007, Color(0.03, 0.03, 0.035), 0.4, 0.0, 0.007, false)
	lip(0.12, 0.035)
	# Full-width tail.
	gloss(R, rect(-0.79, 0.655, 0.79, 0.80), 0.02, 0.003, false)
	light_line(R, [-0.77, 0.778, -0.4, 0.778, 0.4, 0.778, 0.77, 0.778], 0.016, TAIL, 0.008, false)
	for i in 7:
		var x := 0.30 + i * 0.066
		lamp(R, [x, 0.683, x + 0.05, 0.683, x + 0.056, 0.752, x + 0.006, 0.752], Color(0.45, 1, 0, 0), 0.004)
	lamp(R, rect(0.12, 0.70, 0.24, 0.735), REV, 0.004)
	for y: float in [0.69, 0.705, 0.72, 0.735]:
		trim_line(R, [-0.1, y, 0.1, y], 0.004, Color(0.04, 0.04, 0.045), 0.3, 0.0, 0.006, false)
	plate(0.53)
	diffuser(0.29, 0.42, 0.66, 5)
	exhaust(0.50, 0.36, 0.042, 1.5)
	exhaust(0.36, 0.36, 0.042, 1.5)
	hoop(1.99, 1.09, 0.80, 0.16, 0.024, 0.08)
	skirts(0.075, 0.022)
	doors(-0.60, 0.62, 0.80, 0.86, 0.10)
	handle(0.50, 0.735)
	mirror(-0.42, 0.90, 0.84)
	line(T, [0.56, -1.98, 0.66, -1.4, 0.70, -0.74])
	line(T, [-0.56, -1.98, 0.56, -1.98], 0.006, false)
	line(T, [-0.66, 1.82, 0.66, 1.82], 0.006, false)
	line(SD, [-1.78, 0.44, -1.72, 0.60])
	line(SD, [1.74, 0.45, 1.72, 0.80])
	# Hood vents and side strakes.
	matte(T, [0.26, -1.42, 0.46, -1.36, 0.47, -1.24, 0.27, -1.28], 0.02)
	for i in 4:
		trim_line(SD, [0.40 + i * 0.012, 0.36 + i * 0.055, 0.86 - i * 0.02, 0.36 + i * 0.055], 0.016, GLOSS, 0.4)
	side_rep(-0.80, 0.60)
	wipers(-0.80)
	b.headlights = Vector3(0.54, 0.44, nose + 0.05)

func _tt() -> void:
	# Large rounded lamps on the corners, trapezoid grille split by the bumper.
	gloss(F, [0.40, 0.515, 0.74, 0.545, 0.72, 0.665, 0.46, 0.655], 0.045)
	disc(Kit.TRIM, F, Vector2(0.52, 0.59), 0.055, CHROME, 0.006, 0.08, 1.0)
	disc(Kit.LIGHT, F, Vector2(0.52, 0.59), 0.042, HEAD, 0.009)
	disc(Kit.TRIM, F, Vector2(0.635, 0.603), 0.045, CHROME, 0.006, 0.08, 1.0)
	disc(Kit.LIGHT, F, Vector2(0.635, 0.603), 0.032, HEAD, 0.009)
	matte(F, [-0.29, 0.475, 0.29, 0.475, 0.33, 0.585, -0.33, 0.585], 0.03, 0.003, false)
	for y: float in [0.50, 0.53, 0.56]:
		trim_line(F, [-0.30, y, 0.30, y], 0.006, CHROME, 0.3, 1.0, 0.007, false)
	matte(F, [-0.36, 0.215, 0.36, 0.215, 0.31, 0.375, -0.31, 0.375], 0.03, 0.003, false)
	matte(F, [0.45, 0.225, 0.70, 0.235, 0.68, 0.345, 0.42, 0.345], 0.03)
	disc(Kit.LIGHT, F, Vector2(0.60, 0.285), 0.03, DRL, 0.008)
	line(F, [-0.80, 0.445, 0.80, 0.445], 0.006, false)
	# Rounded trapezoid tail lamps.
	gloss(R, [0.44, 0.555, 0.80, 0.565, 0.77, 0.715, 0.48, 0.725], 0.04)
	lamp(R, [0.465, 0.60, 0.77, 0.605, 0.76, 0.70, 0.49, 0.71], TAIL, 0.03)
	disc(Kit.LIGHT, R, Vector2(0.68, 0.655), 0.034, BRAKE, 0.011)
	disc(Kit.LIGHT, R, Vector2(0.555, 0.655), 0.034, BRAKE, 0.011)
	lamp(R, [0.47, 0.572, 0.60, 0.574, 0.60, 0.59, 0.472, 0.59], REV, 0.004)
	plate(0.62)
	line(R, [-0.80, 0.50, 0.80, 0.50], 0.006, false)
	matte(R, [-0.42, 0.275, 0.42, 0.275, 0.36, 0.34, -0.36, 0.34], 0.03, 0.003, false)
	exhaust(0.52, 0.30, 0.042)
	exhaust(0.41, 0.30, 0.042)
	hoop(1.80, 0.915, 0.52, 0.09, 0.014, 0.03, Kit.PAINT, 0.94)
	# Round fuel door.
	disc(Kit.TRIM, SD, Vector2(1.10, 0.80), 0.078, Color(0.42, 0.43, 0.45), 0.003, 0.35, 0.4, 1.0, 0.0, false)
	for i in 6:
		disc(Kit.TRIM, SD, Vector2(1.10, 0.80) + Vector2.from_angle(i * TAU / 6.0) * 0.062, 0.007, Color(0.1, 0.1, 0.1), 0.005, 0.3, 1.0, 1.0, 0.0, false)
	doors(-0.52, 0.52, 0.83, 0.86, 0.06)
	handle(0.40, 0.755)
	mirror(-0.36, 0.95, 0.80)
	line(T, [-0.60, -1.70, -0.3, -1.80, 0.3, -1.80, 0.60, -1.70], 0.006, false)
	line(T, [0.60, -1.70, 0.68, -1.2, 0.70, -0.55])
	line(T, [0.56, 1.60, 0.50, 1.88])
	line(T, [-0.50, 1.88, 0.50, 1.88], 0.006, false)
	skirts(0.05, 0.004, Kit.PAINT)
	wipers(-0.60)
	b.headlights = Vector3(0.58, 0.6, nose + 0.12)

func _r8() -> void:
	# Tall single-frame grille and angular lamps with an L-shaped running light.
	matte(F, [-0.30, 0.20, 0.30, 0.20, 0.37, 0.42, 0.31, 0.545, -0.31, 0.545, -0.37, 0.42], 0.025, 0.003, false)
	for i in 5:
		trim_line(F, [-0.32, 0.255 + i * 0.055, 0.32, 0.255 + i * 0.055], 0.006, Color(0.10, 0.10, 0.11), 0.2, 0.8, 0.007, false)
	matte(F, [0.42, 0.17, 0.80, 0.19, 0.80, 0.39, 0.47, 0.37], 0.03)
	for y: float in [0.245, 0.305]:
		trim_line(F, [0.45, y, 0.79, y], 0.014, GLOSS, 0.2, 0.0, 0.008)
	gloss(F, [0.40, 0.475, 0.80, 0.505, 0.845, 0.66, 0.66, 0.615, 0.44, 0.555], 0.015)
	for i in 3:
		lamp(F, rect(0.50 + i * 0.088, 0.525 + i * 0.014, 0.562 + i * 0.088, 0.565 + i * 0.018), HEAD, 0.008)
	light_line(F, [0.415, 0.488, 0.60, 0.496, 0.792, 0.515, 0.83, 0.63], 0.011, HEAD)
	lip(0.115, 0.03)
	# Contrasting side blade behind the door.
	k.style(Color(0.05, 0.05, 0.056), 0.22, 0.6)
	k.patch(Kit.TRIM, SD, Kit.round_poly(v([0.42, 0.25, 0.74, 0.25, 0.80, 0.55, 0.78, 0.91, 0.56, 0.90, 0.50, 0.60]), 0.03), 0.010, 0.25)
	matte(SD, [0.745, 0.32, 0.84, 0.34, 0.87, 0.60, 0.845, 0.84, 0.785, 0.84, 0.805, 0.56], 0.02)
	# Rear: slim lamps in a full-width black band, oval pipes.
	matte(R, rect(-0.84, 0.60, 0.84, 0.775), 0.03, 0.003, false)
	for i in 4:
		trim_line(R, [-0.42, 0.63 + i * 0.035, 0.42, 0.63 + i * 0.035], 0.010, Color(0.03, 0.03, 0.033), 0.3, 0.0, 0.007, false)
	gloss(R, [0.45, 0.645, 0.83, 0.625, 0.83, 0.765, 0.45, 0.735], 0.012, 0.006)
	light_line(R, [0.47, 0.722, 0.66, 0.735, 0.815, 0.748, 0.815, 0.65], 0.013, TAIL, 0.011)
	for i in 6:
		lamp(R, rect(0.485 + i * 0.052, 0.665, 0.522 + i * 0.052, 0.708), Color(0.35, 1, 0, 0), 0.004, 0.011)
	lamp(R, rect(0.49, 0.650, 0.62, 0.658), REV, 0.001, 0.011)
	plate(0.50)
	matte(R, [0.46, 0.33, 0.82, 0.35, 0.82, 0.54, 0.50, 0.52], 0.03)
	diffuser(0.26, 0.35, 0.70, 5)
	exhaust(0.56, 0.42, 0.052, 1.55)
	# Engine vents either side of the rear glass.
	for i in 5:
		trim_line(T, [0.60, 1.05 + i * 0.10, 0.76, 1.02 + i * 0.10], 0.028, GLOSS, 0.5)
	doors(-0.68, 0.42, 0.80, 0.83, 0.10)
	handle(0.28, 0.715)
	mirror(-0.52, 0.93, 0.86, false)
	line(T, [0.42, -2.0, 0.60, -1.5, 0.70, -0.95])
	line(T, [-0.42, -2.0, 0.42, -2.0], 0.006, false)
	line(SD, [-1.80, 0.55, -1.76, 0.66])
	line(SD, [1.76, 0.4, 1.74, 0.62])
	skirts(0.06, 0.02)
	wipers(-0.96)
	b.headlights = Vector3(0.62, 0.55, nose + 0.12)

func _p1() -> void:
	# Swooping lamps, deep corner ducts, low shark nose.
	gloss(F, [0.40, 0.42, 0.56, 0.50, 0.70, 0.60, 0.80, 0.735, 0.70, 0.70, 0.55, 0.585], 0.03)
	light_line(F, [0.42, 0.435, 0.55, 0.505, 0.68, 0.60, 0.785, 0.725], 0.012, HEAD)
	for i in 3:
		disc(Kit.LIGHT, F, Vector2(0.575 + i * 0.05, 0.558 + i * 0.045), 0.017, HEAD, 0.008)
	matte(F, [0.36, 0.15, 0.80, 0.17, 0.84, 0.33, 0.70, 0.45, 0.50, 0.36], 0.03)
	trim_line(F, [0.42, 0.21, 0.80, 0.27], 0.02, GLOSS, 0.2, 0.0, 0.010)
	matte(F, [-0.28, 0.13, 0.28, 0.13, 0.20, 0.21, -0.20, 0.21], 0.02, 0.003, false)
	lip(0.085, 0.045)
	# Hood duct.
	matte(T, [0.06, -1.62, 0.40, -1.55, 0.44, -1.36, 0.10, -1.46], 0.04)
	# Big scooped side intake in black.
	matte(SD, [-0.10, 0.285, 0.84, 0.25, 0.92, 0.48, 0.90, 0.74, 0.70, 0.71, 0.52, 0.60, 0.26, 0.44], 0.05, 0.005)
	painted(SD, [0.20, 0.335, 0.56, 0.36, 0.76, 0.50, 0.80, 0.62, 0.62, 0.53, 0.42, 0.42], 0.03, 0.016)
	matte(SD, [-0.90, 0.30, -0.80, 0.30, -0.70, 0.52, -0.86, 0.60], 0.03)
	# Rear is mostly open black mesh, traced by a thin light.
	matte(R, [-0.62, 0.42, 0.62, 0.42, 0.80, 0.52, 0.83, 0.70, 0.74, 0.80, 0.30, 0.86, -0.30, 0.86, -0.74, 0.80, -0.83, 0.70, -0.80, 0.52], 0.04, 0.003, false)
	light_line(R, [0.30, 0.845, 0.55, 0.832, 0.745, 0.795, 0.825, 0.715, 0.815, 0.60, 0.74, 0.52], 0.022, TAIL, 0.016)
	for i in 5:
		trim_line(R, [-0.70, 0.60 + i * 0.045, 0.70, 0.60 + i * 0.045], 0.007, Color(0.03, 0.03, 0.033), 0.3, 0.0, 0.007, false)
	lamp(R, rect(0.05, 0.835, 0.16, 0.842), BRAKE, 0.002)
	exhaust(0.0, 0.62, 0.062, 1.9, 0.02)
	lamp(R, rect(0.24, 0.50, 0.36, 0.515), REV, 0.003)
	plate(0.475)
	diffuser(0.29, 0.42, 0.74, 5)
	wing(2.02, 1.0, 0.70, 0.26, 0.40, Kit.PAINT, false, 0.022)
	doors(-0.72, 0.46, 0.74, 0.76, 0.12, 0.27)
	# Roof snorkel.
	k.style(GLOSS, 0.1)
	k.blob(Kit.TRIM, Vector3(0, 1.165, 0.42), Vector3(0.14, 0.05, 0.42), 0.8, false)
	k.style(Color(0.002, 0.002, 0.002), 1.0)
	k.blob(Kit.TRIM, Vector3(0, 1.175, 0.08), Vector3(0.09, 0.026, 0.07), 0.7, false)
	for i in 5:
		trim_line(T, [0.48, 0.98 + i * 0.11, 0.64, 0.94 + i * 0.11], 0.035, GLOSS, 0.5)
	mirror(-0.62, 0.90, 0.84, false, Vector3(0.09, 0.045, 0.05))
	line(T, [0.0, -2.05, 0.35, -1.98, 0.52, -1.3, 0.62, -0.95])
	line(SD, [1.70, 0.5, 1.72, 0.80])
	skirts(0.05, 0.05)
	wipers(-1.05)
	b.headlights = Vector3(0.62, 0.58, nose + 0.2)

func _miata() -> void:
	# The smile, pop-ups and small oval markers.
	k.style(MATTE, 0.85)
	k.patch(Kit.TRIM, F, Kit.circle(Vector2(0, 0.325), Vector2(0.41, 0.066), 36), 0.003, 0.5, false)
	trim_line(F, [-0.38, 0.325, 0.38, 0.325], 0.007, Color(0.03, 0.03, 0.03), 0.5, 0.0, 0.006, false)
	gloss(F, [0.46, 0.425, 0.68, 0.43, 0.67, 0.475, 0.48, 0.475], 0.022)
	lamp(F, [0.47, 0.433, 0.665, 0.438, 0.655, 0.467, 0.487, 0.467], DRL, 0.014, 0.007, true, AMBER)
	popups(0.40, 0.635, -1.72, -1.46)
	# Tail: rounded lozenge lamps, chrome handle, single pipe.
	gloss(R, [0.42, 0.535, 0.72, 0.535, 0.715, 0.655, 0.44, 0.665], 0.055)
	lamp(R, [0.43, 0.60, 0.71, 0.60, 0.70, 0.650, 0.45, 0.657], TAIL, 0.03)
	lamp(R, [0.43, 0.545, 0.56, 0.545, 0.56, 0.592, 0.43, 0.592], REV, 0.02)
	lamp(R, [0.57, 0.545, 0.705, 0.545, 0.71, 0.592, 0.57, 0.592], BRAKE, 0.02)
	plate(0.57, 0.18)
	matte(R, rect(-0.30, 0.295, 0.30, 0.33), 0.015, 0.003, false)
	exhaust(0.44, 0.275, 0.034, 1.0, 0.03, false)
	line(R, [-0.74, 0.50, 0.74, 0.50], 0.005, false)
	line(T, [0.32, -1.80, 0.36, -1.4, 0.56, -0.9, 0.62, -0.48])
	line(T, [-0.32, -1.80, 0.32, -1.80], 0.006, false)
	line(T, [-0.55, 1.18, 0.55, 1.18], 0.006, false)
	line(T, [0.55, 1.18, 0.50, 1.82])
	line(T, [-0.50, 1.82, 0.50, 1.82], 0.006, false)
	doors(-0.42, 0.52, 0.77, 0.80, 0.03, 0.27)
	k.style(CHROME, 0.12, 1.0)
	k.project(SD, 0.42, 0.68)
	k.blob(Kit.TRIM, k.hit_p, Vector3(0.012, 0.012, 0.05), 0.6)
	mirror(-0.26, 0.88, 0.70, true, Vector3(0.08, 0.055, 0.05))
	soft_top(0.60, 0.88, 0.56)
	side_rep(-0.70, 0.50)
	skirts(0.04, 0.0, Kit.PAINT)
	wipers(-0.40)

func _s2000() -> void:
	# Slim raked lamps, one wide mouth, long clean hood.
	gloss(F, [0.40, 0.485, 0.755, 0.535, 0.80, 0.66, 0.60, 0.60, 0.44, 0.535], 0.018)
	disc(Kit.LIGHT, F, Vector2(0.52, 0.535), 0.028, HEAD, 0.008)
	disc(Kit.LIGHT, F, Vector2(0.605, 0.558), 0.032, HEAD, 0.008)
	disc(Kit.LIGHT, F, Vector2(0.70, 0.585), 0.030, DRL, 0.008)
	matte(F, [-0.50, 0.215, 0.50, 0.215, 0.42, 0.36, -0.42, 0.36], 0.035, 0.003, false)
	trim_line(F, [-0.45, 0.285, 0.45, 0.285], 0.008, Color(0.03, 0.03, 0.03), 0.4, 0.0, 0.007, false)
	matte(F, [0.60, 0.23, 0.74, 0.24, 0.72, 0.31, 0.61, 0.30], 0.02)
	lip(0.145, 0.015, Kit.PAINT)
	# Tail: slanted cluster with three round elements.
	gloss(R, [0.38, 0.635, 0.755, 0.64, 0.745, 0.79, 0.43, 0.78], 0.03)
	quad(Vector2(0.685, 0.716), 0.055)
	quad(Vector2(0.573, 0.716), 0.055)
	disc(Kit.LIGHT, R, Vector2(0.461, 0.716), 0.036, REV, 0.010)
	light_line(R, [0.42, 0.655, 0.76, 0.66], 0.007, TAIL)
	plate(0.56)
	line(R, [-0.80, 0.605, 0.80, 0.605], 0.005, false)
	matte(R, [-0.5, 0.295, 0.5, 0.295, 0.42, 0.36, -0.42, 0.36], 0.03, 0.003, false)
	exhaust(0.60, 0.305, 0.05)
	line(T, [0.42, -1.72, 0.56, -1.3, 0.64, -0.42])
	line(T, [-0.42, -1.72, 0.42, -1.72], 0.006, false)
	line(T, [-0.58, 1.25, 0.58, 1.25], 0.006, false)
	line(T, [0.58, 1.25, 0.56, 1.98])
	hoop(1.94, 0.935, 0.62, 0.09, 0.016, 0.03, Kit.PAINT, 0.92)
	doors(-0.36, 0.64, 0.81, 0.85, 0.04, 0.25)
	handle(0.52, 0.735)
	mirror(-0.16, 0.93, 0.76)
	roll_hoops(0.70, 1.08)
	soft_top(0.76, 1.00, 0.56)
	line(SD, [-0.78, 0.44, -0.36, 0.46, 0.64, 0.50, 0.84, 0.52])
	side_rep(-0.72, 0.58)
	skirts(0.05, 0.006, Kit.PAINT)
	wipers(-0.30)
	b.headlights = Vector3(0.6, 0.56, nose + 0.12)

func _supra() -> void:
	# Big soft triangular lamps, three-hole face, giant hoop wing, round tails.
	gloss(F, [0.40, 0.475, 0.72, 0.50, 0.80, 0.59, 0.77, 0.69, 0.60, 0.645, 0.45, 0.565], 0.05)
	disc(Kit.TRIM, F, Vector2(0.52, 0.545), 0.043, CHROME, 0.006, 0.08, 1.0)
	disc(Kit.LIGHT, F, Vector2(0.52, 0.545), 0.032, HEAD, 0.009)
	disc(Kit.TRIM, F, Vector2(0.635, 0.578), 0.056, CHROME, 0.006, 0.08, 1.0)
	disc(Kit.LIGHT, F, Vector2(0.635, 0.578), 0.044, HEAD, 0.009)
	disc(Kit.LIGHT, F, Vector2(0.735, 0.605), 0.026, DRL, 0.009)
	matte(F, [-0.36, 0.185, 0.36, 0.185, 0.33, 0.355, -0.33, 0.355], 0.05, 0.003, false)
	matte(F, [0.46, 0.20, 0.76, 0.225, 0.74, 0.36, 0.45, 0.35], 0.05)
	matte(F, rect(-0.22, 0.425, 0.22, 0.465), 0.02, 0.003, false)
	lip(0.135, 0.03)
	gloss(R, [0.27, 0.615, 0.80, 0.605, 0.79, 0.78, 0.29, 0.765], 0.06)
	quad(Vector2(0.725, 0.69), 0.062)
	quad(Vector2(0.595, 0.69), 0.062)
	quad(Vector2(0.475, 0.69), 0.050)
	disc(Kit.TRIM, R, Vector2(0.37, 0.69), 0.042, Color(0.3, 0.3, 0.32), 0.006, 0.15, 0.5)
	disc(Kit.LIGHT, R, Vector2(0.37, 0.69), 0.033, REV, 0.010)
	plate(0.50)
	line(R, [-0.82, 0.575, 0.82, 0.575], 0.005, false)
	matte(R, [-0.55, 0.305, 0.55, 0.305, 0.48, 0.37, -0.48, 0.37], 0.03, 0.003, false)
	exhaust(0.50, 0.32, 0.066, 1.0, 0.03, false)
	hoop(1.94, 1.225, 0.80, 0.21, 0.032, 0.17, Kit.PAINT, 0.88)
	lamp(R, rect(0.02, 0.832, 0.14, 0.840), BRAKE, 0.002)
	matte(SD, [-0.83, 0.40, -0.76, 0.40, -0.70, 0.60, -0.80, 0.62], 0.03)
	matte(SD, [0.78, 0.42, 0.86, 0.44, 0.88, 0.62, 0.84, 0.64], 0.025)
	line(SD, [-0.72, 0.50, 0.0, 0.42, 0.78, 0.50])
	doors(-0.52, 0.66, 0.81, 0.87, 0.10)
	handle(0.50, 0.745)
	mirror(-0.30, 0.93, 0.80)
	line(T, [0.42, -1.90, 0.62, -1.4, 0.68, -0.60])
	line(T, [-0.42, -1.90, 0.42, -1.90], 0.006, false)
	line(T, [0.60, 1.78, 0.58, 2.12])
	line(T, [-0.58, 2.12, 0.58, 2.12], 0.006, false)
	side_rep(-0.84, 0.66)
	skirts(0.055, 0.012, Kit.PAINT)
	wipers(-0.56)
	b.headlights = Vector3(0.6, 0.58, nose + 0.15)

func _rx7() -> void:
	# Low smooth nose with one oval mouth, pop-ups, full-width dark tail with ovals.
	k.style(MATTE, 0.85)
	k.patch(Kit.TRIM, F, Kit.circle(Vector2(0, 0.245), Vector2(0.37, 0.068), 30), 0.003, 0.5, false)
	matte(F, [0.47, 0.19, 0.74, 0.215, 0.73, 0.30, 0.50, 0.305], 0.035)
	gloss(F, [0.44, 0.355, 0.75, 0.38, 0.74, 0.425, 0.48, 0.415], 0.02)
	lamp(F, [0.47, 0.366, 0.72, 0.385, 0.71, 0.414, 0.50, 0.405], DRL, 0.012, 0.007, true, AMBER)
	popups(0.40, 0.655, -1.80, -1.50)
	lip(0.13, 0.025)
	gloss(R, [-0.76, 0.605, 0.76, 0.605, 0.77, 0.70, 0.66, 0.765, -0.66, 0.765, -0.77, 0.70], 0.05, 0.003, false)
	disc(Kit.LIGHT, R, Vector2(0.62, 0.685), 0.050, TAIL, 0.008, 0.1, 0.0, 1.75)
	disc(Kit.LIGHT, R, Vector2(0.62, 0.685), 0.026, BRAKE, 0.013, 0.1, 0.0, 1.9)
	disc(Kit.LIGHT, R, Vector2(0.44, 0.685), 0.042, TAIL, 0.008, 0.1, 0.0, 1.5)
	disc(Kit.LIGHT, R, Vector2(0.44, 0.685), 0.022, BRAKE, 0.013, 0.1, 0.0, 1.7)
	disc(Kit.LIGHT, R, Vector2(0.31, 0.685), 0.030, REV, 0.008)
	plate(0.51)
	line(R, [-0.78, 0.585, 0.78, 0.585], 0.005, false)
	matte(R, [-0.5, 0.305, 0.5, 0.305, 0.42, 0.37, -0.42, 0.37], 0.03, 0.003, false)
	exhaust(0.42, 0.31, 0.055, 1.0, 0.03, false)
	hoop(1.86, 1.005, 0.70, 0.13, 0.022, 0.07, Kit.PAINT, 0.94)
	matte(SD, [-0.76, 0.34, -0.69, 0.34, -0.66, 0.54, -0.74, 0.56], 0.03)
	doors(-0.48, 0.60, 0.75, 0.82, 0.10)
	line(SD, [-0.66, 0.46, 0.0, 0.40, 0.70, 0.46])
	mirror(-0.24, 0.89, 0.765)
	line(T, [0.34, -1.88, 0.38, -1.5, 0.56, -1.1, 0.62, -0.58])
	line(T, [-0.34, -1.88, 0.34, -1.88], 0.006, false)
	line(T, [-0.54, 1.93, 0.54, 1.93], 0.006, false)
	side_rep(-0.84, 0.60)
	skirts(0.055, 0.012, Kit.PAINT)
	wipers(-0.54)

func _r34() -> void:
	# Blocky face, big rectangular mouth, quad rounds, tall wing.
	gloss(F, [0.40, 0.555, 0.76, 0.565, 0.79, 0.695, 0.47, 0.665], 0.016)
	lamp(F, rect(0.60, 0.58, 0.72, 0.66), HEAD, 0.02)
	disc(Kit.LIGHT, F, Vector2(0.525, 0.61), 0.034, HEAD, 0.008)
	matte(F, [-0.36, 0.575, 0.36, 0.575, 0.40, 0.655, -0.40, 0.655], 0.015, 0.003, false)
	trim_line(F, [-0.38, 0.615, 0.38, 0.615], 0.016, GLOSS, 0.2, 0.0, 0.007, false)
	matte(F, [-0.44, 0.20, 0.44, 0.20, 0.50, 0.44, -0.50, 0.44], 0.02, 0.003, false)
	for i in 5:
		trim_line(F, [-0.44, 0.24 + i * 0.038, 0.44, 0.24 + i * 0.038], 0.006, Color(0.06, 0.06, 0.066), 0.4, 0.5, 0.007, false)
	matte(F, [0.58, 0.24, 0.78, 0.25, 0.79, 0.42, 0.60, 0.42], 0.02)
	disc(Kit.LIGHT, F, Vector2(0.68, 0.34), 0.035, DRL, 0.008)
	line(F, [-0.80, 0.505, 0.80, 0.505], 0.006, false)
	lip(0.12, 0.05)
	quad(Vector2(0.685, 0.765), 0.080)
	quad(Vector2(0.495, 0.765), 0.070)
	line(R, [0.36, 0.88, 0.38, 0.66, 0.80, 0.645], 0.005)
	line(R, [-0.82, 0.60, 0.82, 0.60], 0.006, false)
	plate(0.70)
	matte(R, rect(0.585, 0.445, 0.755, 0.50), 0.01, 0.002)
	lamp(R, rect(0.60, 0.46, 0.74, 0.485), REV, 0.004)
	diffuser(0.29, 0.40, 0.72, 5)
	exhaust(0.52, 0.34, 0.062, 1.0, 0.03, false)
	wing(2.16, 1.27, 0.76, 0.24, 0.52, Kit.PAINT, true)
	lamp(R, rect(0.02, 0.92, 0.16, 0.93), BRAKE, 0.002)
	# Hood bulge and vents.
	matte(T, [0.12, -1.72, 0.40, -1.68, 0.42, -1.60, 0.12, -1.63], 0.015)
	line(T, [0.44, -1.95, 0.40, -1.4, 0.48, -0.66], 0.005)
	line(T, [0.66, -1.98, 0.70, -1.4, 0.71, -0.58])
	line(T, [-0.66, -1.98, 0.66, -1.98], 0.006, false)
	line(T, [0.66, 1.66, 0.68, 2.30])
	matte(SD, [-0.88, 0.50, -0.80, 0.50, -0.80, 0.63, -0.85, 0.64], 0.015)
	doors(-0.58, 0.58, 0.88, 0.93, 0.05)
	line(SD, [-0.76, 0.47, 0.76, 0.49])
	handle(0.44, 0.835)
	mirror(-0.38, 1.0, 0.81)
	line(SD, [-1.80, 0.50, -1.80, 0.66])
	line(SD, [1.82, 0.52, 1.82, 0.90])
	side_rep(-0.84, 0.68)
	skirts(0.075, 0.02, Kit.PAINT)
	wipers(-0.55)
	b.headlights = Vector3(0.62, 0.62, nose + 0.08)

func _e30() -> void:
	# Four round lamps in a full-width black strip, upright boxes everywhere.
	gloss(F, rect(-0.745, 0.565, 0.745, 0.715), 0.012, 0.003, false)
	round_head(Vector2(0.645, 0.64), 0.066)
	round_head(Vector2(0.475, 0.64), 0.060)
	for i in 8:
		trim_line(F, [0.165, 0.58 + i * 0.017, 0.39, 0.58 + i * 0.017], 0.005, Color(0.035, 0.035, 0.038), 0.4, 0.0, 0.007)
	# A plain upright centre grille.
	trim_line(F, [-0.12, 0.575, -0.12, 0.705, 0.12, 0.705, 0.12, 0.575, -0.12, 0.575], 0.012, CHROME, 0.15, 1.0, 0.009, false)
	for i in 5:
		trim_line(F, [-0.08 + i * 0.04, 0.585, -0.08 + i * 0.04, 0.695], 0.008, Color(0.05, 0.05, 0.055), 0.3, 0.0, 0.008, false)
	matte(F, [-0.52, 0.215, 0.52, 0.215, 0.50, 0.33, -0.50, 0.33], 0.015, 0.003, false)
	matte(F, rect(0.59, 0.42, 0.75, 0.485), 0.008, 0.002)
	lamp(F, rect(0.60, 0.43, 0.74, 0.475), Color(0, 0, 0.12, 0), 0.006, 0.007, true, AMBER)
	trim_line(F, [-0.76, 0.525, 0.76, 0.525], 0.03, MATTE, 0.7, 0.0, 0.010, false)
	lip(0.165, 0.035)
	# Wide rectangular tails.
	gloss(R, rect(0.36, 0.615, 0.745, 0.785), 0.012)
	lamp(R, rect(0.60, 0.70, 0.735, 0.775), TAIL, 0.006)
	lamp(R, rect(0.48, 0.70, 0.592, 0.775), BRAKE, 0.006)
	lamp(R, rect(0.375, 0.70, 0.472, 0.775), TAIL, 0.006)
	lamp(R, rect(0.60, 0.625, 0.735, 0.692), Color(0, 0, 0.0, 0), 0.006, 0.007, true, AMBER)
	lamp(R, rect(0.375, 0.625, 0.592, 0.692), REV, 0.006)
	plate(0.70)
	trim_line(R, [-0.76, 0.555, 0.76, 0.555], 0.03, MATTE, 0.7, 0.0, 0.010, false)
	matte(R, rect(-0.45, 0.315, 0.45, 0.365), 0.015, 0.003, false)
	exhaust(0.40, 0.31, 0.032, 1.0, 0.03, false)
	exhaust(0.31, 0.31, 0.032, 1.0, 0.03, false)
	wing(2.10, 1.10, 0.66, 0.17, 0.56, Kit.PAINT, false, 0.03)
	trim_line(SD, [-0.78, 0.47, 0.78, 0.47], 0.028, MATTE, 0.7, 0.0, 0.008)
	line(SD, [-0.78, 0.725, 0.0, 0.735, 0.78, 0.745], 0.004)
	doors(-0.60, 0.55, 0.86, 0.90, 0.02, 0.27)
	handle(0.42, 0.80)
	mirror(-0.42, 0.975, 0.78, true, Vector3(0.085, 0.06, 0.05))
	line(T, [0.66, -2.02, 0.68, -1.4, 0.68, -0.58])
	line(T, [0.66, 1.52, 0.66, 2.2])
	line(T, [-0.66, 1.52, 0.66, 1.52], 0.006, false)
	side_rep(-0.78, 0.60)
	skirts(0.07, 0.012, Kit.PAINT)
	wipers(-0.57)
	b.headlights = Vector3(0.56, 0.64, nose + 0.05)

func _ae86() -> void:
	# Two-tone hatch with pop-ups, amber corners, wide tails under a black panel.
	gloss(F, rect(-0.73, 0.485, 0.73, 0.56), 0.012, 0.003, false)
	lamp(F, rect(0.50, 0.495, 0.72, 0.55), DRL, 0.006, 0.007, true, AMBER)
	for i in 3:
		trim_line(F, [-0.46, 0.505 + i * 0.017, 0.46, 0.505 + i * 0.017], 0.005, Color(0.04, 0.04, 0.042), 0.4, 0.0, 0.007, false)
	popups(0.415, 0.685, -1.90, -1.62)
	matte(F, rect(-0.48, 0.23, 0.48, 0.31), 0.015, 0.003, false)
	disc(Kit.TRIM, F, Vector2(0.60, 0.29), 0.052, GLOSS, 0.004)
	disc(Kit.LIGHT, F, Vector2(0.60, 0.29), 0.042, DRL, 0.008)
	trim_line(F, [-0.76, 0.43, 0.76, 0.43], 0.035, MATTE, 0.7, 0.0, 0.010, false)
	lip(0.175, 0.03)
	gloss(R, rect(-0.735, 0.585, 0.735, 0.745), 0.012, 0.003, false)
	lamp(R, rect(0.42, 0.665, 0.72, 0.735), TAIL, 0.006)
	lamp(R, rect(0.42, 0.595, 0.56, 0.655), BRAKE, 0.006)
	lamp(R, rect(0.57, 0.595, 0.72, 0.655), Color(0, 0, 0, 0), 0.006, 0.007, true, AMBER)
	lamp(R, rect(0.30, 0.595, 0.405, 0.655), REV, 0.006)
	plate(0.665, 0.19)
	trim_line(R, [-0.75, 0.52, 0.75, 0.52], 0.035, MATTE, 0.7, 0.0, 0.010, false)
	exhaust(0.42, 0.30, 0.042, 1.0, 0.03, false)
	hoop(1.98, 1.005, 0.70, 0.12, 0.022, 0.05, Kit.TRIM, 0.96)
	trim_line(SD, [-0.76, 0.485, 0.76, 0.485], 0.04, MATTE, 0.7, 0.0, 0.007)
	doors(-0.55, 0.60, 0.82, 0.86, 0.02, 0.28)
	handle(0.46, 0.75)
	mirror(-0.36, 0.93, 0.76, false, Vector3(0.08, 0.055, 0.045))
	line(T, [0.69, -1.98, 0.70, -1.4, 0.68, -0.52])
	side_rep(-0.80, 0.62)
	skirts(0.06, 0.010)
	wipers(-0.52)

func _box80() -> void:
	# Honest little sedan: square sealed beams, slim chrome bumpers, amber corners.
	gloss(F, rect(-0.70, 0.555, 0.70, 0.715), 0.010, 0.003, false)
	trim_line(F, [-0.70, 0.555, 0.70, 0.555, 0.70, 0.715, -0.70, 0.715, -0.70, 0.555], 0.012, CHROME, 0.15, 1.0, 0.007, false)
	for i in 7:
		trim_line(F, [-0.36, 0.578 + i * 0.019, 0.36, 0.578 + i * 0.019], 0.006, Color(0.09, 0.09, 0.095), 0.35, 0.6, 0.007, false)
	solid(F, rect(0.385, 0.572, 0.575, 0.70), CHROME, 0.12, 1.0, 0.02, 0.007)
	solid(F, rect(0.395, 0.582, 0.565, 0.69), Color(0.42, 0.42, 0.4), 0.15, 1.0, 0.02, 0.010)
	lamp(F, rect(0.405, 0.592, 0.555, 0.680), HEAD, 0.02, 0.014)
	lamp(F, rect(0.592, 0.572, 0.688, 0.70), Color(0, 0, 0.16, 0), 0.008, 0.009, true, AMBER)
	lamp(SD, rect(-1.80, 0.585, -1.66, 0.695), Color(0, 0, 0.12, 0), 0.008, 0.006, true, AMBER)
	_chrome_bumper(true, 0.455)
	matte(F, rect(-0.42, 0.29, 0.42, 0.36), 0.01, 0.003, false)
	lamp(F, rect(0.46, 0.30, 0.60, 0.35), Color(0, 0, 0.1, 0), 0.006, 0.006, true, AMBER)
	# Simple stacked tail lamps.
	solid(R, rect(0.42, 0.60, 0.715, 0.765), CHROME, 0.15, 1.0, 0.012, 0.004)
	lamp(R, rect(0.60, 0.61, 0.705, 0.755), Color(0, 0, 0.0, 0), 0.006, 0.008, true, AMBER)
	lamp(R, rect(0.43, 0.685, 0.592, 0.755), TAIL, 0.006, 0.008)
	lamp(R, rect(0.43, 0.61, 0.592, 0.677), REV, 0.006, 0.008)
	light_line(R, [0.435, 0.681, 0.59, 0.681], 0.006, BRAKE, 0.010)
	plate(0.665, 0.17)
	_chrome_bumper(false, 0.475)
	exhaust(0.40, 0.29, 0.022, 1.0, 0.0, false)
	# Chrome belt and gutter, rubbing strip, four doors.
	trim_line(SD, [-1.50, 0.76, -0.60, 0.80, 0.4, 0.825, 1.1, 0.835, 1.95, 0.835], 0.010, CHROME, 0.18, 1.0, 0.005)
	trim_line(SD, [-0.82, 0.50, 0.82, 0.505], 0.024, MATTE, 0.7, 0.0, 0.007)
	trim_line(SD, [-0.82, 0.516, 0.82, 0.521], 0.006, CHROME, 0.2, 1.0, 0.010)
	line(SD, [-0.56, 0.82, -0.58, 0.60, -0.57, 0.30, -0.52, 0.25, 0.22, 0.25, 0.27, 0.30, 0.27, 0.87])
	line(SD, [0.27, 0.25, 0.70, 0.25, 0.82, 0.40, 0.90, 0.66, 1.05, 0.72, 1.08, 0.87])
	for z: float in [0.13, 0.93]:
		k.style(CHROME, 0.14, 1.0)
		k.project(SD, z, 0.755)
		k.blob(Kit.TRIM, k.hit_p + Vector3(0.006, 0, 0), Vector3(0.012, 0.011, 0.065), 0.5)
	mirror(-0.40, 0.95, 0.72, false, Vector3(0.07, 0.05, 0.035))
	line(T, [0.62, -1.88, 0.64, -1.3, 0.64, -0.52])
	line(T, [0.60, 1.46, 0.60, 2.08])
	line(T, [-0.60, 1.46, 0.60, 1.46], 0.006, false)
	line(T, [0.18, -1.86, 0.15, -1.2, 0.16, -0.60], 0.004)
	wipers(-0.50)
	# Whip aerial on the front wing and mud flaps: small things that say 1982.
	k.style(CHROME, 0.2, 1.0)
	var y: float = b.top_y(0.66, -0.55)
	k.tube(Kit.TRIM, Vector3(0.66, y, -0.55), Vector3(0.70, y + 0.62, -0.30), 0.003, false, 5)
	k.style(MATTE, 0.9)
	for z: float in [-za + b.arch_r + 0.02, za + b.arch_r + 0.02]:
		k.box(Kit.TRIM, Vector3(0.665, 0.17, z), Vector3(0.085, 0.085, 0.006), true)
	b.headlights = Vector3(0.48, 0.636, nose + 0.05)

func _chrome_bumper(front: bool, y: float) -> void:
	var path := PackedVector3Array()
	var view := F if front else R
	var sgn := -1.0 if front else 1.0
	var n := 21
	var w := hw * 0.915
	for i in n:
		var x := lerpf(-w, w, float(i) / (n - 1))
		k.project(view, absf(x), y)
		path.append(Vector3(x, y, k.hit_p.z + sgn * 0.055))
	# Returns along the flanks.
	var z := path[0].z
	path.insert(0, Vector3(-hw * 0.985, y, z - sgn * 0.10))
	path.insert(0, Vector3(-hw * 0.985, y, z - sgn * 0.34))
	path.append(Vector3(hw * 0.985, y, z - sgn * 0.10))
	path.append(Vector3(hw * 0.985, y, z - sgn * 0.34))
	var up := PackedVector3Array()
	var sect := v([-0.045, -0.022, -0.02, 0.0, 0.02, 0.0, 0.045, -0.022, 0.03, -0.035, -0.03, -0.035])
	k.style(CHROME, 0.10, 1.0)
	k.sweep(Kit.TRIM, path, _flip(sect, front), Vector3.UP)
	k.style(MATTE, 0.7)
	for p in path:
		up.append(p)
	var rub := v([-0.012, -0.004, 0.012, -0.004, 0.012, 0.007, -0.012, 0.007])
	k.sweep(Kit.TRIM, up, _flip(rub, front), Vector3.UP)
	for x: float in [0.34]:
		k.project(view, x, y)
		k.box(Kit.TRIM, Vector3(x, y, k.hit_p.z + sgn * 0.055), Vector3(0.018, 0.055, 0.016), true)

## Swept sections use up = direction x side; mirror it so the bulge faces away from the car.
func _flip(s: PackedVector2Array, front: bool) -> PackedVector2Array:
	var o := PackedVector2Array()
	for q in s:
		o.append(Vector2(q.x, q.y if not front else -q.y))
	return o
