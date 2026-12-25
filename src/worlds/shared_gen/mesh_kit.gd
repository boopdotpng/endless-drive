extends RefCounted
## Accumulates triangles per material, off the main thread, and commits one ArrayMesh.
## Winding is fixed up from the normal you pass, so callers never think about it.

const Mats := preload("res://src/worlds/shared_gen/gen_materials.gd")

class Surf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var c := PackedColorArray()
	var idx := PackedInt32Array()

	func vert(p: Vector3, nn: Vector3, t: Vector2, t2: Vector2, col: Color) -> int:
		v.append(p)
		n.append(nn)
		uv.append(t)
		uv2.append(t2)
		c.append(col)
		return v.size() - 1

	func tri(a: int, b: int, d: int) -> void:
		if (v[b] - v[a]).cross(v[d] - v[a]).dot(n[a]) > 0.0:
			idx.append_array([a, d, b])
		else:
			idx.append_array([a, b, d])

	## a-b-c-d around the edge.
	func quad(a: Vector3, b: Vector3, cc: Vector3, d: Vector3, nn: Vector3, ta: Vector2, tb: Vector2, tc: Vector2, td: Vector2, t2: Vector2, col: Color) -> void:
		var i := v.size()
		v.append_array([a, b, cc, d])
		n.append_array([nn, nn, nn, nn])
		uv.append_array([ta, tb, tc, td])
		uv2.append_array([t2, t2, t2, t2])
		c.append_array([col, col, col, col])
		if (b - a).cross(cc - a).dot(nn) > 0.0:
			idx.append_array([i, i + 2, i + 1, i, i + 3, i + 2])
		else:
			idx.append_array([i, i + 1, i + 2, i, i + 2, i + 3])

	## Same uv on every corner: props and glow strips.
	func flat(a: Vector3, b: Vector3, cc: Vector3, d: Vector3, nn: Vector3, t: Vector2, col: Color) -> void:
		quad(a, b, cc, d, nn, t, t, t, t, Vector2.ZERO, col)

	## Box from a centre and three half-axis vectors. Bottom face skipped unless asked.
	func box(o: Vector3, x: Vector3, y: Vector3, z: Vector3, t: Vector2, col: Color, bottom := false) -> void:
		var nx := x.normalized()
		var ny := y.normalized()
		var nz := z.normalized()
		flat(o + x - y - z, o + x + y - z, o + x + y + z, o + x - y + z, nx, t, col)
		flat(o - x - y - z, o - x + y - z, o - x + y + z, o - x - y + z, -nx, t, col)
		flat(o + z - y - x, o + z + y - x, o + z + y + x, o + z - y + x, nz, t, col)
		flat(o - z - y - x, o - z + y - x, o - z + y + x, o - z - y + x, -nz, t, col)
		flat(o + y - x - z, o + y + x - z, o + y + x + z, o + y - x + z, ny, t, col)
		if bottom:
			flat(o - y - x - z, o - y + x - z, o - y + x + z, o - y - x + z, -ny, t, col)

	## Thin four sided strut between two points.
	func strut(a: Vector3, b: Vector3, w: float, t: Vector2, col: Color) -> void:
		var d := (b - a).normalized()
		var s := d.cross(Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT).normalized() * w * 0.5
		var u := s.cross(d).normalized() * w * 0.5
		flat(a - s, b - s, b - u, a - u, (-s - u).normalized(), t, col)
		flat(a - u, b - u, b + s, a + s, (s - u).normalized(), t, col)
		flat(a + s, b + s, b + u, a + u, (s + u).normalized(), t, col)
		flat(a + u, b + u, b - s, a - s, (u - s).normalized(), t, col)

var surfs := {}
var faces := PackedVector3Array() ## Collision triangles.

func s(name: String) -> Surf:
	if not surfs.has(name):
		surfs[name] = Surf.new()
	return surfs[name]

func face_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	faces.append_array([a, b, c, a, c, d])

func face_box(o: Vector3, x: Vector3, y: Vector3, z: Vector3) -> void:
	face_quad(o + x - y - z, o + x + y - z, o + x + y + z, o + x - y + z)
	face_quad(o - x - y - z, o - x + y - z, o - x + y + z, o - x - y + z)
	face_quad(o + z - y - x, o + z + y - x, o + z + y + x, o + z - y + x)
	face_quad(o - z - y - x, o - z + y - x, o - z + y + x, o - z - y + x)

func commit(mats: Dictionary, only: Array = [], skip: Array = []) -> ArrayMesh:
	var m := ArrayMesh.new()
	for name in surfs:
		if (not only.is_empty() and not only.has(name)) or skip.has(name):
			continue
		var f: Surf = surfs[name]
		if f.idx.is_empty():
			continue
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = f.v
		a[Mesh.ARRAY_NORMAL] = f.n
		a[Mesh.ARRAY_TEX_UV] = f.uv
		a[Mesh.ARRAY_TEX_UV2] = f.uv2
		a[Mesh.ARRAY_COLOR] = f.c
		a[Mesh.ARRAY_INDEX] = f.idx
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		m.surface_set_material(m.get_surface_count() - 1, mats[name])
	return m if m.get_surface_count() > 0 else null

# --- Signs -----------------------------------------------------------------
const ATLAS := Vector2(2048, 4096)
static func shop(i: int) -> Rect2: return Rect2(Vector2(i % 4 * 512, i / 4 * 128) / ATLAS, Vector2(512, 128) / ATLAS)
static func blade(i: int) -> Rect2: return Rect2(Vector2(i * 128, 1024) / ATLAS, Vector2(128, 512) / ATLAS)
static func ad(i: int) -> Rect2: return Rect2(Vector2(i % 4 * 512, 1536 + i / 4 * 512) / ATLAS, Vector2(512, 512) / ATLAS)
static func gantry(i: int) -> Rect2: return Rect2(Vector2(i % 4 * 512, 2560 + i / 4 * 256) / ATLAS, Vector2(512, 256) / ATLAS)
static func icon(i: int) -> Rect2: return Rect2(Vector2(i % 8 * 256, 3584 + i / 8 * 256) / ATLAS, Vector2(256, 256) / ATLAS)

## Upright panel at centre o facing n. right = reader's right.
func panel(surf: String, o: Vector3, n: Vector3, w: float, h: float, r: Rect2, col: Color, energy := 2.5, dying := 0.0) -> void:
	var x := Vector3.UP.cross(n).normalized() * w * 0.5
	var y := Vector3.UP * h * 0.5
	var a := r.position
	var b := r.end
	s(surf).quad(o - x + y, o + x + y, o + x - y, o - x - y, n, a, Vector2(b.x, a.y), b, Vector2(a.x, b.y), Vector2(energy, dying), col)

## Disc-like pool of light on the ground (a quad; the shader rounds it).
func pool(o: Vector3, x: Vector3, z: Vector3, col: Color, energy: float) -> void:
	s("pool").quad(o - x - z, o + x - z, o + x + z, o - x + z, Vector3.UP, Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(energy, 0), col)

## Small lamp seen from far away. dir and travel make it drive along.
func spark(o: Vector3, radius: float, col: Color, energy := 5.0, dir := Vector3.UP, travel := 0.0) -> void:
	var f := s("spark")
	var c := Color(col, energy / 16.0)
	var t := Vector2(-1, -1)
	var i := f.v.size()
	f.v.append_array([o, o, o, o])
	f.n.append_array([dir, dir, dir, dir])
	f.uv.append_array([t, Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)])
	var u := Vector2(radius, travel)
	f.uv2.append_array([u, u, u, u])
	f.c.append_array([c, c, c, c])
	f.idx.append_array([i, i + 1, i + 2, i, i + 2, i + 3])

## Iron cover flush with the road, with a paler rim and dark vents: what steam comes out of.
func manhole(o: Vector3) -> void:
	var f := s("prop")
	for part: Array in [[0.44, 0.004, Color(0.20, 0.19, 0.18)], [0.37, 0.007, Color(0.075, 0.07, 0.072)]]:
		var at := f.v.size()
		f.vert(o + Vector3(0, part[1], 0), Vector3.UP, Vector2(0.45, 0), Vector2.ZERO, part[2])
		for i in 20:
			var a := TAU * i / 20.0
			f.vert(o + Vector3(cos(a) * part[0], part[1], sin(a) * part[0]), Vector3.UP, Vector2(0.45, 0), Vector2.ZERO, part[2])
			f.idx.append_array([at, at + 1 + i, at + 1 + (i + 1) % 20])
	for i in 6:
		var a := TAU * i / 6.0 + 0.3
		var c := o + Vector3(cos(a) * 0.2, 0.010, sin(a) * 0.2)
		var x := Vector3(cos(a), 0, sin(a)) * 0.075
		var z := Vector3(-sin(a), 0, cos(a)) * 0.02
		f.flat(c - x - z, c + x - z, c + x + z, c - x + z, Vector3.UP, Vector2(0.9, 0), Color(0.012, 0.011, 0.012))

func steam(o: Vector3, w: float, h: float, col: Color) -> void:
	if w >= 1.7:              # Street steam; smaller puffs come from food stalls.
		manhole(o)
	var f := s("steam")
	var i := f.v.size()
	for t in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
		f.vert(o, Vector3.UP, t, Vector2(w, h), col)
	f.idx.append_array([i, i + 1, i + 2, i, i + 2, i + 3])
	f.vert(o + Vector3(0, h, 0), Vector3.UP, Vector2.ZERO, Vector2.ZERO, col) # Unused vertex: keeps the bounds honest.
