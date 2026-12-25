class_name PlantBuild
## Shapes of the plant kit. mesh(recipe, variant, detail) builds surface arrays; safe on any thread.
## detail 0: full, for close by. 1: the same crown from fewer, larger cards; also what casts the shadow.
## Vertex inputs are described in shaders/plant_mesh.gdshaderinc. Cells of the leaf atlas (4 x 6):
enum { OVAL, SMALL, LOBED, FEATHER, HANG, GINKGO, BLOSSOM, PADS, SPRAY, NEEDLE, ROSETTE, FAN, FROND, FROND_B, TWIG, SCRUB, GRASS, GRASS_TALL, FLOWERS, FERN, LITTER, NARROW, SWORDS, LOW }
const BARK := 0.0
const PLAIN := 0.25
const TUFT := 0.5
const FRUIT := 0.75
const DYED := 0.875
const CARD := 1.0

var v := PackedVector3Array()
var n := PackedVector3Array()
var c := PackedColorArray()
var u := PackedVector2Array()
var u2 := PackedVector2Array()
var ix := PackedInt32Array()
var rng := RandomNumberGenerator.new()
var detail := 0
var top := 0.0                       ## Highest point and widest reach, filled while building.
var reach := 0.0

static func mesh(recipe: Dictionary, variant: int, level: int) -> PlantBuild:
	var b := PlantBuild.new()
	b.detail = level
	b.rng.seed = hash(recipe.name) + variant * 7919
	b.call("_" + String(recipe.shape), recipe, variant)
	return b

func arrays() -> Array:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_TEX_UV] = u
	a[Mesh.ARRAY_TEX_UV2] = u2
	a[Mesh.ARRAY_INDEX] = ix
	return a

func r(a: float, b: float) -> float:
	return rng.randf_range(a, b)

static func dir(a: float, y := 0.0) -> Vector3:
	return Vector3(cos(a), y, sin(a))

# ---------------------------------------------------------------- pieces

func _vert(p: Vector3, nn: Vector3, col: Color, uv: Vector2, o := Vector2.ZERO) -> void:
	v.append(p)
	n.append(nn)
	c.append(col)
	u.append(uv)
	u2.append(o)
	top = maxf(top, p.y + absf(o.y))
	reach = maxf(reach, Vector2(p.x, p.z).length() + absf(o.x))

func _quad_ix(s: int) -> void:
	ix.append_array(PackedInt32Array([s, s + 1, s + 2, s, s + 2, s + 3]))

static func _cell(k: int, x: float, y: float) -> Vector2:
	return Vector2((k % 4 + 0.012 + 0.976 * x) / 4.0, (k / 4 + 0.012 + 0.976 * y) / 6.0)

## A leaf clump that always faces the viewer. nn is the crown's normal there.
func card(p: Vector3, size: float, k: int, nn: Vector3, ao: float, sway := 0.6, part := CARD, id := -1.0, tall := 1.0) -> void:
	var s := v.size()
	var a := r(-0.55, 0.55)
	var m := -1.0 if rng.randf() < 0.5 else 1.0
	var col := Color(clampf(ao, 0, 1), rng.randf_range(0.01, 1.0) if id < 0.0 else id, sway, part)
	for q: Vector2 in [Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		_vert(p, nn, col, _cell(k, q.x * m * 0.5 + 0.5, 0.5 - q.y * 0.5), (q * Vector2(1, tall)).rotated(a) * size)
	_quad_ix(s)

## A painted quad that keeps its place: corners top left, top right, bottom right, bottom left of the cell.
func flat(p: Array, k: int, nn: Vector3, ao0: float, ao1: float, sway0: float, sway1: float, part := CARD, id := -1.0) -> void:
	var s := v.size()
	var g := rng.randf_range(0.01, 1.0) if id < 0.0 else id
	for i in 4:
		var low := i > 1
		_vert(p[i], nn, Color(clampf(ao1 if low else ao0, 0, 1), g, sway1 if low else sway0, part), _cell(k, 1.0 if i == 1 or i == 2 else 0.0, 1.0 if low else 0.0))
	_quad_ix(s)

## A bent tube through pts with one radius each. shade0 and shade1 darken its ends.
func tube(pts: PackedVector3Array, rad: PackedFloat32Array, sides: int, shade0 := 1.0, shade1 := 1.0, part := BARK, sway := 0.0) -> void:
	var s := v.size()
	var along := 0.0
	for i in pts.size():
		var d := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var ref := Vector3.RIGHT if absf(d.x) < 0.9 else Vector3.BACK
		var x := (ref - d * ref.dot(d)).normalized()
		var y := d.cross(x)
		if i > 0:
			along += pts[i].distance_to(pts[i - 1])
		var t := float(i) / (pts.size() - 1)
		for j in sides + 1:
			var a := TAU * j / sides
			var o := x * cos(a) + y * sin(a)
			_vert(pts[i] + o * rad[i], o, Color(lerpf(shade0, shade1, t), 0.5, sway * t, part), Vector2(a * rad[0], along))
	for i in pts.size() - 1:
		for j in sides:
			var q := s + i * (sides + 1) + j
			ix.append_array(PackedInt32Array([q, q + sides + 1, q + sides + 2, q, q + sides + 2, q + 1]))

## Trunk with a flared, buried foot.
func trunk(pts: PackedVector3Array, r0: float, r1: float, sides: int, flare := 1.7, shade1 := 0.62) -> void:
	var up := pts[0].distance_to(pts[1])
	var p := PackedVector3Array([pts[0] - Vector3(0, 0.6, 0), pts[0] + Vector3(0, 0.12, 0), pts[0].lerp(pts[1], minf(0.4, 0.9 / maxf(up, 0.1)))])
	var q := PackedFloat32Array([r0 * flare * 1.25, r0 * flare, r0 * 1.08])
	for i in range(1, pts.size()):
		p.append(pts[i])
		q.append(lerpf(r0, r1, float(i) / (pts.size() - 1)))
	if detail > 0:
		p.remove_at(1)
		q.remove_at(1)
	tube(p, q, sides, 0.85, shade1)

## Weeds and fallen leaves that tie the trunk to the ground. Close up only.
func foot(rad: float, tufts := 5, kind := LOW, tall := 0.34) -> void:
	if detail > 0:
		return
	for i in tufts:
		var a := TAU * i / tufts + r(-0.4, 0.4)
		var o := dir(a) * (rad * r(1.15, 1.9) + 0.06)
		var h := tall * r(0.7, 1.25)
		var x := dir(a + PI * 0.5 + r(-0.5, 0.5)) * h * 1.15
		var up := Vector3.UP * h * 1.7 + dir(a) * h * 0.35
		flat([o - x + up, o + x + up, o + x - Vector3(0, 0.08, 0), o - x - Vector3(0, 0.08, 0)], kind, Vector3(o.x * 0.3, 1, o.z * 0.3).normalized(), 0.95, 0.45, 0.35, 0.0, TUFT)
	var l := rad * 2.2 + 0.7
	var y := Vector3(0, 0.045, 0)
	var x0 := dir(r(0, TAU)) * l
	var z0 := Vector3(-x0.z, 0, x0.x)
	flat([y - x0 - z0, y + x0 - z0, y + x0 + z0, y - x0 + z0], LITTER, Vector3.UP, 0.55, 0.55, 0, 0, TUFT)

# ---------------------------------------------------------------- broadleaf trees

## Crown outline: how far it reaches at height t (0 bottom, 1 top).
static func _outline(kind: String, t: float) -> float:
	match kind:
		"vase": return lerpf(0.30, 1.0, pow(t, 0.7)) * sqrt(maxf(0.0, 1.0 - pow(maxf(0.0, t - 0.55) / 0.52, 2.0)))
		"oval": return sqrt(maxf(0.0, 1.0 - pow(absf(t * 2.0 - 0.80) / 1.22, 2.3)))
		"cone": return 1.0 - t * 0.82
		"flat": return sqrt(maxf(0.0, 1.0 - pow(t, 2.4)))
		"dome": return sqrt(maxf(0.0, 1.0 - t * t * 0.97))
		"loose": return 0.62 + 0.38 * sin(t * 9.0)
	return sqrt(maxf(0.0, 1.0 - pow(absf(t * 2.0 - 1.0), 2.0)))

func _broad(p: Dictionary, variant: int) -> void:
	var h: float = p.h * r(0.93, 1.07)
	var w: float = p.w * r(0.93, 1.08)
	var bole: float = h * p.bole * r(0.9, 1.12)
	var lean := dir(r(0, TAU)) * h * float(p.get("lean", 0.03))
	var puffs: int = p.puffs + variant % 2
	var pr: float = p.puff
	var ph := h - bole
	# Leaf balls, laid out by the golden angle so every side gets its share, and none hides inside another.
	var balls := []
	var turn := r(0, TAU)
	for i in puffs:
		var t := clampf((i + 0.5) / puffs + r(-0.05, 0.05), 0.0, 1.0)
		var size := pr * r(0.82, 1.18) * lerpf(1.08, 0.86, t)
		var q := maxf(0.0, _outline(p.outline, t) * w - size * 0.72) * r(0.72, 1.0)
		balls.append([Vector3(0, bole + size * 0.35 + t * maxf(0.1, ph - size * 1.2), 0) + dir(turn + i * 2.39996) * q + lean * (0.5 + t), size])
	if p.get("core", true):
		balls.append([Vector3(0, bole + ph * 0.55, 0) + lean, pr * 1.15])
	var mid := Vector3(0, bole + ph * 0.42, 0) + lean
	# Wood
	var stems: int = p.get("stems", 1)
	var tr: float = p.r
	var wood_shade: float = p.get("wood_shade", 0.6)
	for s in stems:
		var out := dir(TAU * s / stems + turn) * (tr * 0.9 if stems > 1 else 0.0)
		var pts := PackedVector3Array([out])
		var k := 3 if detail == 0 else 2
		for i in range(1, k + 1):
			var t := float(i) / k
			pts.append(out * (1.0 + t * h * 0.06 / maxf(tr, 0.05)) + lean * t * t * 0.9 + Vector3(r(-1, 1), 0, r(-1, 1)) * tr * float(p.get("bend", 0.5)) + Vector3(0, (bole + ph * 0.42) * t, 0))
		trunk(pts, tr / sqrt(float(stems)), tr * 0.42 / sqrt(float(stems)), 8 if detail == 0 else 5, 1.75 if stems == 1 else 1.3, wood_shade)
	for i in (balls.size() if detail == 0 else mini(4, balls.size())):
		var b: Vector3 = balls[i][0]
		var y0 := clampf(b.y - Vector2(b.x, b.z).length() * float(p.get("rise", 0.75)), bole * 0.86, bole + ph * 0.42)
		var t := y0 / (bole + ph * 0.42)
		var from := lean * t * t * 0.9 + Vector3(0, y0, 0)
		if stems > 1:
			from += Vector3(b.x, 0, b.z) * 0.25 * t
		var l := from.distance_to(b)
		var knee := from.lerp(b, 0.5) - Vector3(0, l * 0.10, 0) + Vector3(r(-1, 1), r(-0.5, 0.5), r(-1, 1)) * l * float(p.get("crook", 0.06))
		var lr := tr * clampf(l / w, 0.25, 0.9) * 0.48
		if detail == 0:
			tube(PackedVector3Array([from, knee, b]), PackedFloat32Array([lr, lr * 0.62, lr * 0.2]), 4, wood_shade, wood_shade * 0.9)
		else:
			tube(PackedVector3Array([from, b]), PackedFloat32Array([lr, lr * 0.3]), 3, wood_shade, wood_shade * 0.9)
	# Leaves
	var cells: Array = p.cells
	var per: int = p.cards if detail == 0 else maxi(2, ceili(float(p.cards) * 0.24))
	var cs: float = p.card * (1.0 if detail == 0 else 1.62)
	var squash: float = p.get("squash", 0.82)
	for e: Array in balls:
		var b: Vector3 = e[0]
		var size: float = e[1]
		var spin := r(0, TAU)
		for i in per:
			var y := clampf(1.16 - 2.0 * (i + 0.5) / per, -0.9, 1.0)
			var d := dir(spin + i * 2.39996) * sqrt(1.0 - y * y) + Vector3(0, y, 0)
			var q := b + d * Vector3(1, squash, 1) * size * r(0.42, 0.82)
			var crown := (q - mid) / Vector3(w, ph * 0.5, w)
			var nn := (crown.normalized() * 0.62 + d * 0.5 + Vector3(0, 0.22, 0)).normalized()
			var ao := 0.30 + 0.30 * clampf(crown.length(), 0.0, 1.15) + 0.22 * clampf(crown.y * 0.5 + 0.5, 0.0, 1.0) + 0.22 * y
			card(q, cs * r(0.82, 1.2), cells[rng.randi() % cells.size()], nn, ao * r(0.92, 1.08), 0.75, CARD, -1.0, float(p.get("tall", 1.0)))
		if detail == 0 and p.get("falls", 0.0) > 0.0:
			card(b + Vector3(0, size * 0.25, 0), size * 0.95, TWIG, (b - mid).normalized(), 0.7, 0.5, CARD, 0.0)
	foot(tr * 1.6)

# ---------------------------------------------------------------- conifers

## Whorls of drooping sprays round a straight stem.
func _conifer(p: Dictionary, _variant: int) -> void:
	var h: float = p.h * r(0.94, 1.06)
	var w: float = p.w * r(0.9, 1.1)
	var tr: float = p.r
	var from: float = h * p.bole * r(0.8, 1.25)
	var tilt := dir(r(0, TAU)) * h * 0.008
	trunk(PackedVector3Array([Vector3.ZERO, tilt * 0.5 + Vector3(0, h * 0.5, 0), tilt + Vector3(0, h * 0.97, 0)]), tr, tr * 0.08, 8 if detail == 0 else 4, p.get("flare", 1.7), 0.5)
	var y := from
	var step: float = p.step * (1.0 if detail == 0 else 1.75)
	var cell: int = p.cells[0]
	while y < h - 0.35:
		var t := (y - from) / (h - from)
		var ragged := r(0.72, 1.12) if p.get("ragged", 0.0) > 0.0 else 1.0
		var l := w * (pow(1.0 - t, p.get("taper", 0.8)) * (0.72 + 0.28 * smoothstep(0.0, 0.18, t)) + 0.06) * ragged
		var k: int = p.whorl if detail == 0 else maxi(4, int(p.whorl) - 2)
		var turn := r(0, TAU)
		for i in k:
			var o := dir(turn + TAU * i / k + r(-0.3, 0.3))
			var side := Vector3(-o.z, 0, o.x)
			var len := l * r(0.78, 1.15)
			var d := (o - Vector3(0, lerpf(p.droop, -0.7, t * t * t) + r(-0.1, 0.1), 0)).normalized()
			var roll := side.rotated(d, (0.75 if i % 2 else -0.75) + r(-0.3, 0.3)) * len * float(p.get("broad", 0.46)) * (1.0 if detail == 0 else 1.45)
			var root := tilt * (y / h) + Vector3(0, y, 0) + o * tr * 0.3
			var tip := root + d * len
			root -= d * len * 0.12
			var ao := lerpf(0.42, 0.95, t) * r(0.88, 1.08)
			var nn := (o * 0.8 + Vector3(0, 0.55, 0)).normalized()
			# The branch runs along the cell's x: root is its left edge.
			var s := v.size()
			var id := rng.randf_range(0.01, 1.0)
			for q: Array in [[root + roll, 0.0, 0.0, 0.62], [tip + roll, 1.0, 0.0, 1.12], [tip - roll, 1.0, 1.0, 1.12], [root - roll, 0.0, 1.0, 0.62]]:
				_vert(q[0], nn, Color(clampf(ao * q[3], 0, 1), id, 0.75 * q[1], CARD), _cell(cell, q[1], q[2]))
			_quad_ix(s)
			if p.get("fill", 0.0) > 0.0 and i % 2 == 0:
				card(root + d * len * 0.62, len * p.fill * (1.0 if detail == 0 else 1.6), p.cells[-1], nn, ao * 0.9, 0.5)
		y += step * lerpf(1.0, 0.55, t)
	card(tilt + Vector3(0, h - 0.3, 0), w * 0.16 + 0.25, p.cells[-1], Vector3.UP, 1.0, 0.6)
	foot(tr * 1.7, 6, FERN if p.get("ferns", false) else LOW, 0.5 if p.get("ferns", false) else 0.34)

# ---------------------------------------------------------------- palms

func _palm(p: Dictionary, _variant: int) -> void:
	var h: float = p.h * r(0.86, 1.14)
	var lean: Vector3 = dir(r(0, TAU)) * h * p.get("lean", 0.02) * r(0.6, 1.4)
	var tr: float = p.r
	var k := 7 if detail == 0 else 3
	var pts := PackedVector3Array()
	var rad := PackedFloat32Array()
	for i in k + 1:
		var t := float(i) / k
		pts.append(lean * t * t + Vector3(0, h * t - (0.5 if i == 0 else 0.0), 0) + Vector3(-lean.z, 0, lean.x) * 0.10 * sin(t * 3.0))
		if p.get("column", false):          # royal: a swelling grey column under a green shaft
			rad.append(tr * (0.92 + 0.25 * sin(t * 2.5)) if t < 0.9 else tr * 0.55)
		else:
			rad.append(tr * lerpf(1.0, p.get("thin", 0.7), t) + tr * float(p.get("bulge", 0.7)) * exp(-t * h * 1.3))
	tube(pts, rad, 8 if detail == 0 else 5, 0.95, 0.8)
	var head := pts[k]
	if p.get("column", false):
		tube(PackedVector3Array([head - Vector3(0, 0.1, 0), head + Vector3(0, 1.3, 0)]), PackedFloat32Array([tr * 0.62, tr * 0.32]), 6 if detail == 0 else 4, 0.7, 0.8, PLAIN)
		head += Vector3(0, 1.2, 0)
	var count: int = p.fronds if detail == 0 else int(p.fronds * 0.6)
	var len: float = p.len
	for i in count:
		var t := (i + 0.5) / count                    # 0 the young ones in the middle, 1 the old hanging ones
		var o := dir(i * 2.39996 + r(-0.15, 0.15))
		var side := Vector3(-o.z, 0, o.x)
		var pitch := lerpf(p.get("high", 1.25), p.get("low", -0.65), pow(t, 0.85)) + r(-0.1, 0.1)
		var ao := lerpf(1.0, 0.50, t) * r(0.92, 1.05)
		var l := len * r(0.88, 1.08) * lerpf(0.78, 1.0, minf(t * 3.0, 1.0))
		if p.get("fan", false):
			var d := (o * cos(pitch) + Vector3.UP * sin(pitch)).normalized()
			var x := side.rotated(d, r(-0.6, 0.6)) * l * 0.56 * (1.0 if detail == 0 else 1.25)
			var c0 := head + d * l * 0.05
			var c1 := head + d * l * 1.18 - Vector3(0, 0.10 * l, 0)
			flat([c1 - x, c1 + x, c0 + x, c0 - x], FAN, (d * 0.7 + Vector3(0, 0.7, 0)).normalized(), ao, ao * 0.6, 0.8, 0.1)
			continue
		var segs := 5 if detail == 0 else 3
		var at := head
		var wd := l * float(p.get("broad", 0.20)) * (1.0 if detail == 0 else 1.15)
		var id := rng.randf_range(0.01, 1.0)
		var ring := v.size()
		for s in segs + 1:
			var f := float(s) / segs
			var d := (o * cos(pitch) + Vector3.UP * sin(pitch)).normalized()
			var up := (Vector3.UP * cos(pitch) - o * sin(pitch)).normalized()
			var nn := (up * 0.7 + Vector3(0, 0.5, 0) + o * 0.25).normalized()
			for e: float in [-1.0, 0.0, 1.0]:
				_vert(at + side * e * wd - up * absf(e) * wd * float(p.get("fold", 0.42)) * (1.0 + f), (nn + side * e * 0.35).normalized(), Color(clampf(ao * (0.72 + 0.35 * f), 0, 1), id, f, CARD), Vector2((0.012 + 1.976 * f) / 4.0, (3.5 + 0.488 * e) / 6.0))
			at += d * l / segs
			pitch -= float(p.get("droop", 1.25)) / segs * (0.55 + 0.9 * f)
		for s in segs:
			for e in 2:
				var q := ring + s * 3 + e
				ix.append_array(PackedInt32Array([q, q + 1, q + 4, q, q + 4, q + 3]))
	var skirt: int = int(p.get("skirt", 0)) / (1 if detail == 0 else 2)
	for i in skirt:                                  # dead leaves folded down the trunk
		var o := dir(i * 2.39996)
		var side := Vector3(-o.z, 0, o.x) * len * 0.52
		var y := -float(p.skirt_len) * (float(i % 3) / 3.0)
		var a0 := head + o * tr * 0.6 + Vector3(0, y + 0.1, 0)
		var a1 := head + o * (tr + 0.42 + 0.2 * float(i % 3 == 0)) + Vector3(0, y - len * 1.05, 0)
		flat([a1 - side, a1 + side, a0 + side, a0 - side], FAN, (o + Vector3(0, 0.25, 0)).normalized(), 0.62, 0.35, 0.15, 0.0, DYED)
	if p.has("fruit") and detail == 0:
		for i in 7:
			var o := dir(i * 0.9 + 0.3)
			if p.fruit == "nuts":
				var q := head + o * 0.23 + Vector3(0, -0.24 - 0.12 * (i % 2), 0)
				tube(PackedVector3Array([q + Vector3(0, 0.15, 0), q, q - Vector3(0, 0.15, 0)]), PackedFloat32Array([0.02, 0.115, 0.03]), 5, 0.8, 0.5, FRUIT)
			else:
				card(head + o * 0.55 + Vector3(0, -0.55, 0), 0.42, BLOSSOM, o, 0.7, 0.1, DYED, -1.0, 1.35)
	foot(tr * 1.5, 5, LOW, 0.3)

# ---------------------------------------------------------------- low plants

## A bush: leaf balls on the ground.
func _bush(p: Dictionary, _variant: int) -> void:
	var h: float = p.h * r(0.9, 1.1)
	var w: float = p.w
	var cells: Array = p.cells
	var count: int = p.puffs if detail == 0 else maxi(3, int(p.puffs * 0.34))
	var cs: float = p.card * (1.0 if detail == 0 else 1.5)
	var mid := Vector3(0, h * 0.25, 0)
	var turn := r(0, TAU)
	for i in count:
		var t := (i + 0.5) / count
		var q := sqrt(t)
		var y := h * (0.92 - 0.62 * t * t) - cs * 0.42 + r(-0.06, 0.06) * h
		var o := dir(turn + i * 2.39996) * w * q * 0.80 * r(0.85, 1.1) + Vector3(0, maxf(y, cs * 0.45), 0)
		var nn := ((o - mid) / Vector3(w, h * 0.7, w) + Vector3(0, 0.25, 0)).normalized()
		var k: int = BLOSSOM if rng.randf() < float(p.get("bloom", 0.0)) else cells[rng.randi() % cells.size()]
		card(o, cs * r(0.85, 1.18), k, nn, 0.42 + 0.42 * o.y / h + 0.18 * q, 0.35, CARD, -1.0, float(p.get("tall", 0.9)))
	if p.get("stalks", 0) > 0 and detail == 0:
		for i in p.stalks:
			var a: float = turn + TAU * i / p.stalks
			tube(PackedVector3Array([dir(a) * 0.06 - Vector3(0, 0.3, 0), dir(a) * w * 0.55 + Vector3(0, h * 0.6, 0)]), PackedFloat32Array([0.02 + h * 0.012, 0.015]), 4, 0.5, 0.6)
	var roots: int = int(p.get("roots", 0)) / (1 if detail == 0 else 2)
	for i in roots:                                  # mangrove: arched roots standing in the water
		var o := dir(turn + i * 0.71 + r(0, 0.3))
		var d := r(0.45, 0.85) * w
		var y := r(0.9, 1.6)
		tube(PackedVector3Array([o * 0.1 + Vector3(0, y, 0), o * d * 0.7 + Vector3(0, y * 0.75, 0), o * d - Vector3(0, 0.9, 0)]), PackedFloat32Array([0.05, 0.045, 0.035]), 4 if detail == 0 else 3, 0.6, 0.45)
	if p.get("tufts", 0) > 0:
		foot(w * 0.35, p.tufts)

## Upright painted cards crossed at the root: creosote, ferns, tall grass.
func _crossed(p: Dictionary, _variant: int) -> void:
	var k: int = p.leaves if detail == 0 else 2
	var turn := r(0, TAU)
	for i in k:
		var a := turn + PI * i / k + r(-0.15, 0.15)
		var h: float = p.h * r(0.8, 1.15)
		var x: Vector3 = dir(a) * p.w * r(0.85, 1.12)
		var o := dir(a + PI * 0.5)
		var off := o * r(-0.18, 0.18) * float(p.w)
		var up := Vector3(0, h, 0) + o * h * r(-0.32, 0.32)
		flat([off - x + up, off + x + up, off + x - Vector3(0, 0.05, 0), off - x - Vector3(0, 0.05, 0)], p.cells[i % p.cells.size()], Vector3(off.x, 1.2, off.z).normalized(), 1.0, 0.5, 0.5, 0.0)

## One metre of clipped hedge along x. Scale y for the height.
func _hedge(p: Dictionary, _variant: int) -> void:
	var hw: float = p.w
	var h: float = p.h
	for z: float in [-1.0, 1.0]:
		var s := v.size()
		for q: Array in [[-0.5, h * 0.9, 0.55], [0.5, h * 0.9, 0.55], [0.5, -0.2, 0.2], [-0.5, -0.2, 0.2]]:
			_vert(Vector3(q[0], q[1], z * hw * 0.72), Vector3(0, 0, z), Color(q[2], 0.4, 0, PLAIN), Vector2.ZERO)
		_quad_ix(s)
	var s0 := v.size()
	for q: Vector2 in [Vector2(-0.5, -1), Vector2(0.5, -1), Vector2(0.5, 1), Vector2(-0.5, 1)]:
		_vert(Vector3(q.x, h * 0.9, q.y * hw * 0.72), Vector3.UP, Color(0.7, 0.4, 0, PLAIN), Vector2.ZERO)
	_quad_ix(s0)
	var cols := 4 if detail == 0 else 2
	var rows := 3 if detail == 0 else 1
	var size := 0.21 if detail == 0 else 0.40
	for x in cols:
		var px := (x + 0.5) / cols - 0.5
		for z: float in [-1.0, 1.0]:
			for y in rows:
				var t := (y + 0.5) / rows
				card(Vector3(px + r(-0.05, 0.05), h * (0.08 + 0.82 * t), z * hw * 0.80), size * r(0.9, 1.15), _pick(p), Vector3(0, 0.18, z).normalized(), 0.42 + 0.42 * t, 0.12)
		card(Vector3(px, h * 0.93, r(-0.3, 0.3) * hw), size * r(0.9, 1.1), _pick(p), Vector3.UP, 1.0, 0.15, CARD, -1.0, 0.7)

func _pick(p: Dictionary) -> int:
	return BLOSSOM if rng.randf() < float(p.get("bloom", 0.0)) else int(p.cells[0])

## A pointed column of foliage from the ground up: Italian cypress.
func _column(p: Dictionary, _variant: int) -> void:
	var h: float = p.h * r(0.93, 1.07)
	var w: float = p.w
	trunk(PackedVector3Array([Vector3.ZERO, Vector3(0, h * 0.5, 0)]), 0.10, 0.05, 5 if detail == 0 else 3, 1.4, 0.4)
	var k := 44 if detail == 0 else 11
	for i in k:
		var t := (i + 0.5) / k
		var e := w * sin(PI * pow(1.0 - t, 0.62) * 0.86 + 0.12)
		var o := dir(i * 2.39996)
		var s: float = (0.36 + e * 0.5) * (1.0 if detail == 0 else 1.6)
		card(o * e * 0.62 + Vector3(0, 0.35 + t * (h - 0.75), 0), s * r(0.9, 1.1), p.cells[0], (o + Vector3(0, 0.3, 0)).normalized(), 0.5 + 0.42 * t, 0.25, CARD, -1.0, 1.5)
	foot(0.25, 4)

# ---------------------------------------------------------------- desert

## Forked arms with bursts of blades: Joshua tree, yucca.
func _joshua(p: Dictionary, variant: int) -> void:
	var h: float = p.h
	var tr: float = p.r
	var heads := []
	var fork := Vector3(r(-0.2, 0.2), h * 0.42, r(-0.2, 0.2))
	trunk(PackedVector3Array([Vector3.ZERO, fork]), tr, tr * 0.72, 7 if detail == 0 else 4, 1.35, 0.8)
	var arms := 3 + variant % 2
	for i in arms:
		var o := dir(TAU * i / arms + r(-0.4, 0.4))
		var mid := fork + o * h * r(0.12, 0.2) + Vector3(0, h * r(0.12, 0.2), 0)
		var end := mid + o * h * r(0.02, 0.10) + Vector3(0, h * r(0.18, 0.34), 0)
		tube(PackedVector3Array([fork, mid, end]), PackedFloat32Array([tr * 0.66, tr * 0.56, tr * 0.5]), 6 if detail == 0 else 3, 0.8, 0.75)
		heads.append(end)
		var twig := mid + o.rotated(Vector3.UP, 0.9 if i % 2 else -0.9) * h * r(0.10, 0.16) + Vector3(0, h * r(0.08, 0.2), 0)
		tube(PackedVector3Array([mid, twig]), PackedFloat32Array([tr * 0.5, tr * 0.44]), 5 if detail == 0 else 3, 0.8, 0.75)
		heads.append(twig)
	for q: Vector3 in heads:
		for i in (5 if detail == 0 else 1):
			var o := dir(i * 2.4) * 0.12 + Vector3(0, 0.12 - 0.10 * i, 0)
			card(q + o, h * 0.105 * r(0.9, 1.15) * (1.0 if detail == 0 else 1.2), SWORDS, (o + Vector3(0, 0.3, 0)).normalized(), 1.0 - 0.13 * i, 0.03, CARD if i < 4 else DYED)
	foot(tr, 4, GRASS_TALL, 0.25)

func _cactus(p: Dictionary, variant: int) -> void:
	var h: float = p.h * r(0.85, 1.15)
	var tr: float = p.r
	var sides := 10 if detail == 0 else 5
	tube(PackedVector3Array([Vector3(0, -0.4, 0), Vector3(0, h * 0.5, 0), Vector3(0, h * 0.94, 0), Vector3(0, h, 0)]), PackedFloat32Array([tr * 0.85, tr, tr * 0.8, tr * 0.2]), sides, 0.8, 1.0)
	for i in 1 + variant:
		var o := dir(i * 2.6 + r(-0.3, 0.3))
		var y := h * r(0.32, 0.5)
		var d := tr * r(2.4, 3.1)
		var e := h * r(0.72, 0.92)
		tube(PackedVector3Array([Vector3(0, y, 0), o * d * 0.75 + Vector3(0, y + 0.05, 0), o * d + Vector3(0, y + tr * 1.6, 0), o * d + Vector3(0, e - 0.15, 0), o * d + Vector3(0, e, 0)]), PackedFloat32Array([tr * 0.5, tr * 0.58, tr * 0.66, tr * 0.58, tr * 0.12]), sides - 2, 0.75, 1.0)
	foot(tr, 3, GRASS_TALL, 0.25)

## Thick pointed leaves in a rosette.
func _agave(p: Dictionary, _variant: int) -> void:
	var k := 22 if detail == 0 else 9
	var w: float = p.w
	for i in k:
		var t := float(i) / k
		var o := dir(i * 2.39996)
		var side := Vector3(-o.z, 0, o.x) * w * 0.115 * (1.0 if detail == 0 else 1.5)
		var pitch := lerpf(0.18, 1.25, t)
		var d := o * cos(pitch) + Vector3.UP * sin(pitch)
		var l := w * r(0.9, 1.08) * lerpf(1.0, 0.8, t)
		var root := o * 0.05 + Vector3(0, 0.03, 0)
		var belly := root + d * l * 0.45 + Vector3(0, 0.02, 0)
		var tip := root + d * l + Vector3(0, l * 0.10, 0)
		var nn := (Vector3.UP * cos(pitch) - o * sin(pitch) * 0.6 + Vector3(0, 0.4, 0)).normalized()
		var id := rng.randf()
		var s := v.size()
		for q: Array in [[root - side * 0.6, 0.35], [root + side * 0.6, 0.35], [belly - side, 0.72], [belly + side, 0.72], [tip, 1.0]]:
			_vert(q[0], nn, Color(q[1] * lerpf(0.8, 1.0, t), id, 0.0, PLAIN), Vector2.ZERO)
		ix.append_array(PackedInt32Array([s, s + 1, s + 3, s, s + 3, s + 2, s + 2, s + 3, s + 4]))
