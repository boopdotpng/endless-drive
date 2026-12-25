class_name RoadsideMesh extends RefCounted
## Collects one merged building: a "solid" surface (roadside.gdshader) and a "neon" surface (roadside_neon.gdshader).
## No nodes and no shared state, so each worker can own one. Neon, lamps and lit glass are also recorded as light
## sources and baked into the vertices of everything around them, which is what makes a stop glow at night for free.

## Solid kinds, UV2.x. UV is metres, COLOR rgb an sRGB tint, UV2.y a parameter.
enum {PAINT, STUCCO, SIDING, STONE, BLOCK, CHROME, WINDOW, SHOP, SHINGLE, SEAM, ASPHALT, LAMP, WATER, GRAVEL, CAR, GLASS, SCREEN, LOG, SHEET, LEAF, DOOR}
enum {WORD, TUBE, BULB}

var lod := 0
var seg := 2.0             ## Longest edge before a face is split, for the baked light.
var xf := Transform3D.IDENTITY
var solids: Array[AABB] = []   ## Boxes worth colliding with, root space.

var v := PackedVector3Array()
var n := PackedVector3Array()
var c := PackedColorArray()
var u := PackedVector2Array()
var u2 := PackedVector2Array()
var ix := PackedInt32Array()

var nv := PackedVector3Array()
var nn := PackedVector3Array()
var nc := PackedColorArray()
var nu := PackedVector2Array()
var nu2 := PackedVector2Array()
var nk := PackedFloat32Array()   ## kind, health, phase, reserved
var ni := PackedInt32Array()

var _lp := PackedVector3Array()
var _lc := PackedVector3Array()
var _lr := PackedFloat32Array()

func _init(level := 0) -> void:
	lod = level
	seg = [1.9, 4.0, 30.0][level]

static func lin(col: Color) -> Vector3:
	var l := col.srgb_to_linear()
	return Vector3(l.r, l.g, l.b)

## Baked light: colour times energy at the source, reach in metres.
func light(p: Vector3, col: Color, energy: float, reach: float) -> void:
	_lp.append(xf * p)
	_lc.append(lin(col) * energy)
	_lr.append(reach)

# ---------------------------------------------------------------- solids

func vert(p: Vector3, normal: Vector3, col: Color, uv: Vector2, kind: int, param: float) -> int:
	v.append(xf * p)
	n.append(xf.basis * normal)
	c.append(col)
	u.append(uv)
	u2.append(Vector2(kind, param))
	return v.size() - 1

## Corners counter-clockwise seen from outside: bottom left, bottom right, top right, top left.
func quad(a: Vector3, b: Vector3, cc: Vector3, d: Vector3, kind: int, col: Color, param := 0.0, uv0 := Vector2.ZERO, split := true) -> void:
	var normal := (cc - a).cross(d - b).normalized()
	var w := maxf(a.distance_to(b), d.distance_to(cc))
	var h := maxf(a.distance_to(d), b.distance_to(cc))
	var nx := clampi(ceili(w / seg), 1, 24) if split else 1
	var ny := clampi(ceili(h / seg), 1, 24) if split else 1
	var base := v.size()
	for j in ny + 1:
		var t := float(j) / ny
		var l := a.lerp(d, t)
		var r := b.lerp(cc, t)
		for i in nx + 1:
			var s := float(i) / nx
			vert(l.lerp(r, s), normal, col, uv0 + Vector2(w * s, h * t), kind, param)
	for j in ny:
		for i in nx:
			var k := base + j * (nx + 1) + i
			ix.append_array([k, k + nx + 2, k + 1, k, k + nx + 1, k + nx + 2])

## Axis-aligned box. skip: any of "xXyYzZ" for faces to leave out (lower case is the negative side).
func box(lo: Vector3, hi: Vector3, kind: int, col: Color, param := 0.0, skip := "", solid := false) -> void:
	var a := lo
	var b := hi
	if not "Z" in skip: quad(Vector3(a.x, a.y, b.z), Vector3(b.x, a.y, b.z), Vector3(b.x, b.y, b.z), Vector3(a.x, b.y, b.z), kind, col, param, Vector2(a.x, a.y))
	if not "z" in skip: quad(Vector3(b.x, a.y, a.z), Vector3(a.x, a.y, a.z), Vector3(a.x, b.y, a.z), Vector3(b.x, b.y, a.z), kind, col, param, Vector2(a.x, a.y))
	if not "X" in skip: quad(Vector3(b.x, a.y, b.z), Vector3(b.x, a.y, a.z), Vector3(b.x, b.y, a.z), Vector3(b.x, b.y, b.z), kind, col, param, Vector2(a.z, a.y))
	if not "x" in skip: quad(Vector3(a.x, a.y, a.z), Vector3(a.x, a.y, b.z), Vector3(a.x, b.y, b.z), Vector3(a.x, b.y, a.z), kind, col, param, Vector2(a.z, a.y))
	if not "Y" in skip: quad(Vector3(a.x, b.y, b.z), Vector3(b.x, b.y, b.z), Vector3(b.x, b.y, a.z), Vector3(a.x, b.y, a.z), kind, col, param, Vector2(a.x, a.z))
	if not "y" in skip: quad(Vector3(a.x, a.y, a.z), Vector3(b.x, a.y, a.z), Vector3(b.x, a.y, b.z), Vector3(a.x, a.y, b.z), kind, col, param, Vector2(a.x, a.z))
	if solid:
		solids.append(xf * AABB(lo, hi - lo))

## Straight or tapered tube through points with elliptical sections (half width, half height); smooth, open ended.
func loft(pts: PackedVector3Array, radii: PackedVector2Array, sides: int, kind: int, col: Color, param := 0.0, cols := PackedColorArray()) -> void:
	var base := v.size()
	var m := pts.size()
	var side := Vector3.RIGHT
	for i in m:
		var d := (pts[mini(i + 1, m - 1)] - pts[maxi(i - 1, 0)]).normalized()
		if i == 0:
			side = d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.BACK).normalized()
		else:
			side = (side - d * side.dot(d)).normalized()
		var up := side.cross(d)
		for j in sides + 1:
			var a := TAU * j / sides
			var o := side * cos(a) * radii[i].x + up * sin(a) * radii[i].y
			var nrm := (side * cos(a) / maxf(radii[i].x, 0.01) + up * sin(a) / maxf(radii[i].y, 0.01)).normalized()
			vert(pts[i] + o, nrm, cols[i] if cols.size() else col, Vector2(float(j) / sides * TAU * radii[i].x, i), kind, param)
	for i in m - 1:
		for j in sides:
			var k := base + i * (sides + 1) + j
			ix.append_array([k, k + sides + 1, k + 1, k + 1, k + sides + 1, k + sides + 2])

func post(p: Vector3, h: float, r: float, kind: int, col: Color, sides := 8) -> void:
	loft([p, p + Vector3.UP * h], [Vector2(r, r), Vector2(r, r)], sides if lod == 0 else 4, kind, col)

func disc(p: Vector3, normal: Vector3, r: float, sides: int, kind: int, col: Color, param := 0.0) -> void:
	var side := normal.cross(Vector3.UP if absf(normal.y) < 0.9 else Vector3.BACK).normalized()
	var up := side.cross(normal)
	var base := vert(p, normal, col, Vector2.ZERO, kind, param)
	for j in sides + 1:
		var a := TAU * j / sides
		vert(p + (side * cos(a) + up * sin(a)) * r, normal, col, Vector2(cos(a), sin(a)) * r, kind, param)
	for j in sides:
		ix.append_array([base, base + 1 + j, base + 2 + j])

func ellipsoid(p: Vector3, r: Vector3, kind: int, col: Color, param := 0.0, segs := 14) -> void:
	if lod > 0:
		segs = 8
	var rings := segs / 2
	var base := v.size()
	for i in rings + 1:
		var a := PI * i / rings
		for j in segs + 1:
			var b := TAU * j / segs
			var d := Vector3(sin(a) * cos(b), cos(a), sin(a) * sin(b))
			vert(p + d * r, (d / r).normalized(), col, Vector2(b * r.x, a * r.y), kind, param)
	for i in rings:
		for j in segs:
			var k := base + i * (segs + 1) + j
			ix.append_array([k, k + 1, k + segs + 1, k + 1, k + segs + 2, k + segs + 1])

## Open strip: a profile in the local YZ plane (Vector2(z, y), outside on the left while walking) pulled along X.
func extrude(profile: PackedVector2Array, x0: float, x1: float, kind: int, col: Color, param := 0.0) -> void:
	var run := 0.0
	for i in profile.size() - 1:
		var a := profile[i]
		var b := profile[i + 1]
		quad(Vector3(x0, a.y, a.x), Vector3(x1, a.y, a.x), Vector3(x1, b.y, b.x), Vector3(x0, b.y, b.x), kind, col, param, Vector2(x0, run))
		run += a.distance_to(b)

## Flat plate from an outline in the local XY plane, front at z, with an edge of the given thickness.
func plate(poly: PackedVector2Array, z: float, thick: float, col: Color, kind := PAINT, param := 0.0) -> void:
	var tris := Geometry2D.triangulate_polygon(poly)
	for side in 2:
		var base := v.size()
		for p in poly:
			vert(Vector3(p.x, p.y, z - thick * side), Vector3(0, 0, 1 - 2 * side), col, p, kind, param)
		for t in range(0, tris.size(), 3):
			var a := tris[t]
			var b := tris[t + 1]
			var d := tris[t + 2]
			var ccw := (poly[b] - poly[a]).cross(poly[d] - poly[a]) > 0.0
			if ccw != (side == 1):
				ix.append_array([base + a, base + d, base + b])
			else:
				ix.append_array([base + a, base + b, base + d])
	if lod > 1:
		return
	var turn := 1.0 if not Geometry2D.is_polygon_clockwise(poly) else -1.0
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		if turn < 0.0:
			var t := a
			a = b
			b = t
		quad(Vector3(a.x, a.y, z - thick), Vector3(b.x, b.y, z - thick), Vector3(b.x, b.y, z), Vector3(a.x, a.y, z), kind, col * 0.8, param, Vector2.ZERO, false)

# ---------------------------------------------------------------- neon

func _nvert(p: Vector3, normal: Vector3, col: Color, uv: Vector2, uv2: Vector2, kind: int, health: float, phase: float) -> int:
	nv.append(xf * p)
	nn.append(xf.basis * normal)
	nc.append(col)
	nu.append(uv)
	nu2.append(uv2)
	nk.append_array([kind, health, phase, 0.0])
	return nv.size() - 1

## Lettering in the local XY plane, facing +Z, centred on p. col.a: 1 burns by day too, 0 only at night.
func word(text: String, style: String, em: float, col: Color, p: Vector3, health := 1.0, stacked := false, glow := 1.0) -> Vector2:
	var w := NeonText.word(text, style)
	var phase := fposmod(hash(text) * 0.001 + p.x * 0.37 + xf.origin.x * 0.11, 1.0)
	var uv2 := Vector2(w.layer, em)
	if stacked:
		var k: int = w.letters.size()
		for i in k:
			var l: Vector2 = w.letters[i]
			var half := (l.y - l.x) * 0.5 + 0.10 * NeonText.WORD_EM / NeonText.LAYER.x
			var mid := (l.x + l.y) * 0.5
			var hw := half * NeonText.LAYER.x / NeonText.WORD_EM * em
			_word_quad(p + Vector3(0, ((k - 1) * 0.5 - i) * em * 1.0, 0), Vector2(hw, 0.52 * em), Rect2(mid - half, 0.16, half * 2.0, 0.65), uv2, col, health, phase + i * 0.13)
		if lod < 2:
			light(p + Vector3(0, 0, 0.9), col, 0.30 * glow * health * em, 1.6 + em * k * 0.4)
		return Vector2(em * 0.9, em * k)
	var size: Vector2 = w.size * em
	_word_quad(p, size * 0.5, Rect2(0, 0, w.u1, 1), uv2, col, health, phase)
	var spots := clampi(int(size.x / 1.6), 1, 5)
	for i in spots:
		light(p + Vector3(size.x * ((i + 0.5) / spots - 0.5), 0, 0.7), col, 0.5 * glow * health * em / spots * 1.6, 1.1 + em)
	return Vector2(size.x - 0.5 * em, em)

func _word_quad(p: Vector3, half: Vector2, uv: Rect2, uv2: Vector2, col: Color, health: float, phase: float) -> void:
	var k := 0
	for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		k = _nvert(p + Vector3(q.x * half.x, q.y * half.y, 0), Vector3(0, 0, 1), col, uv.position + uv.size * Vector2(q.x * 0.5 + 0.5, 0.5 - q.y * 0.5), uv2, WORD, health, phase)
	ni.append_array([k - 3, k - 1, k - 2, k - 3, k, k - 1])

## Glass tube along points. Costs 6 triangles a segment.
func tube(pts: PackedVector3Array, r: float, col: Color, energy := 1.0, health := 1.0, lights := true) -> void:
	var sides := 5 if lod == 0 else 3
	var base := nv.size()
	var m := pts.size()
	var side := Vector3.RIGHT
	var length := 0.0
	for i in m:
		var d := (pts[mini(i + 1, m - 1)] - pts[maxi(i - 1, 0)]).normalized()
		if i == 0:
			side = d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.BACK).normalized()
		else:
			side = (side - d * side.dot(d)).normalized()
			length += pts[i].distance_to(pts[i - 1])
		var up := side.cross(d)
		for j in sides:
			var a := TAU * j / sides
			var nrm := side * cos(a) + up * sin(a)
			_nvert(pts[i] + nrm * r, nrm, col, Vector2(length, energy), Vector2(0, r), TUBE, health, 0.3)
	for i in m - 1:
		for j in sides:
			var k := base + i * sides + j
			var l := base + i * sides + (j + 1) % sides
			ni.append_array([k, k + sides, l, l, k + sides, l + sides])
	if lights and health > 0.1:
		var spots := clampi(int(length / 3.5), 1, 14)
		var acc := 0.0
		var next := length * 0.5 / spots
		for i in range(1, m):
			var s := pts[i].distance_to(pts[i - 1])
			while acc + s >= next and next < length:
				light(pts[i - 1].lerp(pts[i], (next - acc) / s), col, 0.55 * energy, minf(length / spots * 0.7, 2.6) + 0.5)
				next += length / spots
			acc += s

## A row of bulbs that light in slow turns; step is their place in the chase.
func bulbs(pts: PackedVector3Array, r: float, col: Color, chase := 1.0) -> void:
	if lod > 1:
		return
	for i in pts.size():
		var base := nv.size()
		for d: Vector3 in [Vector3.RIGHT, Vector3.UP, Vector3.LEFT, Vector3.DOWN, Vector3.BACK]:
			_nvert(pts[i] + d * r, d, col, Vector2(chase, 1.0), Vector2(0, r), BULB, 1.0, fposmod(i / 4.0, 1.0))
		ni.append_array([base, base + 4, base + 1, base + 1, base + 4, base + 2, base + 2, base + 4, base + 3, base + 3, base + 4, base])

static func along(pts: PackedVector3Array, gap: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var left := 0.0
	for i in range(1, pts.size()):
		var s := pts[i].distance_to(pts[i - 1])
		while left <= s:
			out.append(pts[i - 1].lerp(pts[i], left / maxf(s, 0.001)))
			left += gap
		left -= s
	return out

# ---------------------------------------------------------------- result

## Bakes the light and returns surface arrays: [solid, neon] (neon may be empty).
func arrays() -> Array:
	var b := PackedFloat32Array()
	b.resize(v.size() * 3)
	var count := _lp.size()
	for i in v.size():
		var p := v[i]
		var nrm := n[i]
		var sum := Vector3.ZERO
		for k in count:
			var d := _lp[k] - p
			var l := d.length()
			var r := _lr[k]
			if l > r * 5.0:
				continue
			var f := maxf(nrm.dot(d) / maxf(l, 0.05) * 0.8 + 0.2, 0.0)
			var q := l / r
			var e := 1.0 - q * 0.2
			sum += _lc[k] * (f * e * e / (0.35 + q * q))
		b[i * 3] = sum.x
		b[i * 3 + 1] = sum.y
		b[i * 3 + 2] = sum.z
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_TEX_UV] = u
	a[Mesh.ARRAY_TEX_UV2] = u2
	a[Mesh.ARRAY_CUSTOM0] = b
	a[Mesh.ARRAY_INDEX] = ix
	var g := []
	if nv.size():
		g.resize(Mesh.ARRAY_MAX)
		g[Mesh.ARRAY_VERTEX] = nv
		g[Mesh.ARRAY_NORMAL] = nn
		g[Mesh.ARRAY_COLOR] = nc
		g[Mesh.ARRAY_TEX_UV] = nu
		g[Mesh.ARRAY_TEX_UV2] = nu2
		g[Mesh.ARRAY_CUSTOM0] = nk
		g[Mesh.ARRAY_INDEX] = ni
	return [a, g]
