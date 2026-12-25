extends RefCounted
## Collects the solids, lights, glows and mirror streaks of one DistantCity. Runs on a worker thread.
## Coordinates are metres from the node; at() places the current item. Vertex layouts are in the shaders.

const SODIUM := Color(1.0, 0.43, 0.09)
const MERCURY := Color(0.50, 1.0, 0.76)
const TUNGSTEN := Color(1.0, 0.60, 0.26)
const FLUORO := Color(0.78, 1.0, 0.86)
const HALIDE := Color(0.90, 0.97, 1.0)
const RED := Color(1.0, 0.04, 0.02)
const GREEN := Color(0.10, 1.0, 0.42)
const PINK := Color(1.0, 0.12, 0.48)
const CYAN := Color(0.10, 0.75, 1.0)
const GOLD := Color(1.0, 0.72, 0.30)
enum { MASONRY, OFFICE, GLASS, HOMES }
enum { LAMP, BEACON, WINDOW, TRAFFIC, WHEEL, STROBE, AIRCRAFT, STADIUM, SIGN, STEADY }

var r := RandomNumberGenerator.new()
var mirror := false            ## Add streaks for tall and shoreline lights.
var gain := 1.0                 ## Glow strength of the current item.
var tall := 1.0                 ## Stretch of all heights.
var _o := Vector3.ZERO
var _x := Vector3.RIGHT
var _z := Vector3.BACK

class Bag:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var u := PackedVector2Array()
	var u2 := PackedVector2Array()
	var a := PackedFloat32Array()
	var b := PackedFloat32Array()
	var i := PackedInt32Array()

var solid := Bag.new()
var lights := Bag.new()
var glows := Bag.new()
var streaks := Bag.new()

## Origin and compass heading (radians, clockwise from north) for what follows.
func at(origin: Vector3, heading: float) -> void:
	_o = origin
	_x = Vector3(cos(heading), 0, sin(heading))
	_z = Vector3(-sin(heading), 0, cos(heading))

func w(x: float, y: float, z: float) -> Vector3:
	return _o + _x * x + _z * z + Vector3(0, y * tall, 0)

# --- Solids ---------------------------------------------------------------------
func _face(p: Array[Vector3], uv: Array[Vector2], tint: Color, use: Vector2, emit: Color) -> void:
	var b := solid.v.size()
	var n := (p[1] - p[0]).cross(p[2] - p[0])
	if n.length_squared() < 1e-6 and p.size() > 3:
		n = (p[2] - p[0]).cross(p[3] - p[0])
	n = n.normalized()
	for k in p.size():
		solid.v.append(p[k])
		solid.n.append(n)
		solid.c.append(tint)
		solid.u.append(uv[k])
		solid.u2.append(use)
		solid.a.append_array([emit.r, emit.g, emit.b, emit.a])
	for k in range(1, p.size() - 1):
		solid.i.append_array([b, b + k + 1, b + k]) # Clockwise is the front.

## Upright solid over a footprint (local x, z). top scales the upper outline about its middle; slant lifts +x at the top.
## emit.a is the mode from structure.gdshader. wall_top shades the roof.
func prism(foot: PackedVector2Array, y0: float, y1: float, use: int, lit: float, tint: Color, emit := Color(0, 0, 0, 0), top := 1.0, slant := 0.0) -> void:
	var area := 0.0
	var mid := Vector2.ZERO
	var n := foot.size()
	for i in n:
		area += foot[i].cross(foot[(i + 1) % n])
		mid += foot[i] / n
	var run := r.randf_range(0.0, 400.0)
	var up: Array[Vector2] = []
	var ys: Array[float] = []
	var lo := INF
	var hi := -INF
	for q in foot:
		lo = minf(lo, q.x)
		hi = maxf(hi, q.x)
	for q in foot:
		up.append(mid + (q - mid) * top)
		ys.append(y1 + slant * (q.x - lo) / maxf(hi - lo, 0.1))
	var plain := emit.a > 0.5
	for i in n:
		var j := (i + 1) % n
		var a := i
		var b := j
		if area > 0.0:   # Anticlockwise from above in x, z means the outside is on the other hand.
			a = j
			b = i
		var len := foot[a].distance_to(foot[b])
		var pts: Array[Vector3] = [w(foot[a].x, y0, foot[a].y), w(foot[b].x, y0, foot[b].y), w(up[b].x, ys[b], up[b].y), w(up[a].x, ys[a], up[a].y)]
		var uv: Array[Vector2] = [Vector2(run, y0), Vector2(run + len, y0), Vector2(run + len, ys[b]), Vector2(run, ys[a])]
		if plain:
			uv = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		_face(pts, uv, tint, Vector2(use, lit), emit)
		run += len
	if top > 0.02:
		var cap: Array[Vector3] = []
		var cu: Array[Vector2] = []
		for i in n:
			var k := i if area < 0.0 else n - 1 - i
			cap.append(w(up[k].x, ys[k], up[k].y))
			cu.append(Vector2(0.5, 1))
		_face(cap, cu, Color(tint.r * 0.6, tint.g * 0.6, tint.b * 0.6, tint.a), Vector2(use, 0), Color(0, 0, 0, 3) if emit.a != 1.0 else emit)

## Dark land under a carpet, in n x n cells that follow height(Vector2). lit(Vector2) 0..1 adds a trace of street glow.
func ground(size: Vector2, n: int, height: Callable, tint: Color, lit: Callable, bend: Callable) -> void:
	var b := solid.v.size()
	for j in n + 1:
		for i in n + 1:
			var q := Vector2((float(i) / n - 0.5) * size.x, (float(j) / n - 0.5) * size.y)
			var g: float = lit.call(q)
			solid.v.append(w(q.x, height.call(q) - 0.5, q.y))
			solid.n.append(Vector3.UP)
			solid.c.append(tint)
			solid.u.append(q - bend.call(q))
			solid.u2.append(Vector2.ZERO)
			solid.a.append_array([0.045 * g, 0.020 * g, 0.006 * g, 4.0])
			if i < n and j < n:
				var a := b + j * (n + 1) + i
				solid.i.append_array([a, a + 1, a + n + 2, a, a + n + 2, a + n + 1])

static func rect(x: float, z: float, wd: float, dp: float, rot := 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
		out.append(Vector2(x, z) + Vector2(q.x * wd, q.y * dp).rotated(rot))
	return out

static func ngon(x: float, z: float, wd: float, dp: float, n: int, rot := 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n:
		var a := TAU * (i + 0.5) / n
		out.append(Vector2(x, z) + Vector2(cos(a) * wd * 0.5, sin(a) * dp * 0.5).rotated(rot))
	return out

func box(x: float, z: float, wd: float, dp: float, y0: float, y1: float, tint: Color, emit := Color(0, 0, 0, 3), rot := 0.0, top := 1.0) -> void:
	prism(rect(x, z, wd, dp, rot), y0, y1, MASONRY, 0.0, tint, emit, top)

# --- Lights ---------------------------------------------------------------------
func light(p: Vector3, c: Color, power: float, kind := LAMP, rate := 0.0, path := Vector3.ZERO, phase := -1.0) -> void:
	lights.v.append(p)
	lights.c.append(c)
	lights.a.append_array([path.x, path.y, path.z, 0.0])
	lights.b.append_array([r.randf() if phase < 0.0 else phase, rate, power, float(kind)])

## Slow red obstruction light, out of step with the others.
func beacon(x: float, y: float, z: float, power := 3.5) -> void:
	light(w(x, y, z), RED, power, BEACON, r.randf_range(0.28, 0.55))

func glow(x: float, z: float, radius: float, height: float, strength: float, tint: Color) -> void:
	var b := glows.v.size()
	var sd := r.randf()
	for q: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 1)]:
		glows.v.append(w(x, 0, z))
		glows.u.append(q)
		glows.c.append(tint)
		glows.a.append_array([radius, height, strength * gain, sd])
	glows.i.append_array([b, b + 1, b + 2, b, b + 2, b + 3])

## kind: 0 dims with the offices, 1 with the homes, 2 stays.
func streak(p: Vector3, c: Color, width: float, strength: float, kind := 2) -> void:
	if not mirror:
		return
	var b := streaks.v.size()
	var sd := r.randf()
	for q: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 1)]:
		streaks.v.append(p)
		streaks.u.append(q)
		streaks.c.append(c)
		streaks.a.append_array([width, strength, sd, float(kind)])
	streaks.i.append_array([b, b + 1, b + 2, b, b + 2, b + 3])

# --- Meshes ---------------------------------------------------------------------
func _mesh(bag: Bag, prim: Mesh.PrimitiveType, with_b := false) -> ArrayMesh:
	if bag.v.is_empty():
		return null
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = bag.v
	arr[Mesh.ARRAY_COLOR] = bag.c
	arr[Mesh.ARRAY_CUSTOM0] = bag.a
	var fmt := Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	if not bag.n.is_empty():
		arr[Mesh.ARRAY_NORMAL] = bag.n
	if not bag.u.is_empty():
		arr[Mesh.ARRAY_TEX_UV] = bag.u
	if not bag.u2.is_empty():
		arr[Mesh.ARRAY_TEX_UV2] = bag.u2
	if with_b:
		arr[Mesh.ARRAY_CUSTOM1] = bag.b
		fmt |= Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT
	if not bag.i.is_empty():
		arr[Mesh.ARRAY_INDEX] = bag.i
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(prim, arr, [], {}, fmt)
	return m

## [solid, lights, glows, streaks]; an entry is null when empty.
func commit() -> Array:
	return [_mesh(solid, Mesh.PRIMITIVE_TRIANGLES), _mesh(lights, Mesh.PRIMITIVE_POINTS, true),
		_mesh(glows, Mesh.PRIMITIVE_TRIANGLES), _mesh(streaks, Mesh.PRIMITIVE_TRIANGLES)]
