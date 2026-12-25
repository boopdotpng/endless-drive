extends "res://src/worlds/shared_gen/mesh_kit.gd"
## Mesh accumulator for Miami: the shared kit plus a local frame, neon tubes with wall halos, bands and outlines.
## Local space of a frame: x to the right when facing the front, y up, z out of the wall.

const Look := preload("res://src/worlds/miami/look.gd")
const UPV := Vector3.UP
const MATTE := Vector2(0.75, 0.0)
const GLOSS := Vector2(0.3, 0.0)
const CHROME := Vector2(0.22, 0.9)

var fo := Vector3.ZERO
var fu := Vector3.RIGHT
var fn := Vector3.BACK

func frame(o: Vector3, n: Vector3) -> void:
	fo = o
	fn = n
	fu = UPV.cross(n)

func at(x: float, y: float, z: float) -> Vector3:
	return fo + fu * x + UPV * y + fn * z

func dir(x: float, z: float) -> Vector3:
	return (fu * x + fn * z).normalized()

## Axis-aligned local box from corner to corner. solid also adds collision.
func block(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, col: Color, mat := "stucco", solid := false, t := MATTE) -> void:
	var o := at((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	var hx := fu * (x1 - x0) * 0.5
	var hy := UPV * (y1 - y0) * 0.5
	var hz := fn * (z1 - z0) * 0.5
	s(mat).box(o, hx, hy, hz, t, col, y0 > 0.3)
	if solid:
		face_box(o, hx, hy, hz)

## Left hand normal of a left-to-right path, pointing outwards.
static func normals(path: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in path.size():
		var a := path[maxi(i - 1, 0)]
		var b := path[mini(i + 1, path.size() - 1)]
		var d := (b - a).normalized()
		out.append(Vector2(-d.y, d.x))
	return out

static func offset(path: PackedVector2Array, by: float) -> PackedVector2Array:
	var n := normals(path)
	var out := PackedVector2Array()
	for i in path.size():
		out.append(path[i] + n[i] * by)
	return out

func wall(path: PackedVector2Array, y0: float, y1: float, col: Color, solid := false, mat := "stucco") -> void:
	var f := s(mat)
	for i in path.size() - 1:
		var a := path[i]
		var b := path[i + 1]
		var d := (b - a).normalized()
		var p0 := at(a.x, y0, a.y)
		var p1 := at(b.x, y0, b.y)
		var h := UPV * (y1 - y0)
		f.flat(p0, p1, p1 + h, p0 + h, dir(-d.y, d.x), MATTE, col)
		if solid:
			face_quad(p0, p1, p1 + UPV * minf(y1 - y0, 6.0), p0 + UPV * minf(y1 - y0, 6.0))

## Projecting slab that follows a path: eyebrows, speed lines, cornices.
func ledge(path: PackedVector2Array, y0: float, y1: float, out: float, col: Color, mat := "stucco") -> void:
	var o := offset(path, out)
	var f := s(mat)
	for i in path.size() - 1:
		var a := path[i]
		var b := path[i + 1]
		var c := o[i]
		var d := o[i + 1]
		var t := (b - a).normalized()
		f.flat(at(c.x, y0, c.y), at(d.x, y0, d.y), at(d.x, y1, d.y), at(c.x, y1, c.y), dir(-t.y, t.x), MATTE, col)
		f.flat(at(a.x, y1, a.y), at(b.x, y1, b.y), at(d.x, y1, d.y), at(c.x, y1, c.y), UPV, MATTE, col)
		f.flat(at(a.x, y0, a.y), at(b.x, y0, b.y), at(d.x, y0, d.y), at(c.x, y0, c.y), -UPV, MATTE, col)
	for e in [0, path.size() - 1]:
		var a := path[e]
		var c := o[e]
		var k := path[1] - path[0] if e == 0 else path[e] - path[e - 1]
		var sgn := -1.0 if e == 0 else 1.0
		f.flat(at(a.x, y0, a.y), at(c.x, y0, c.y), at(c.x, y1, c.y), at(a.x, y1, a.y), dir(k.x * sgn, k.y * sgn), MATTE, col)

## Glass tube through scene points. Three sided, so a long run stays cheap.
func tube(pts: PackedVector3Array, mat: String, r := 0.035) -> void:
	var f := s(mat)
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var d := b - a
		if d.length_squared() < 1e-5:
			continue
		d = d.normalized()
		var x := d.cross(UPV if absf(d.y) < 0.9 else fn).normalized()
		var y := x.cross(d)
		var c := [x * r, (-x * 0.5 + y * 0.866) * r, (-x * 0.5 - y * 0.866) * r]
		for k in 3:
			var p: Vector3 = c[k]
			var q: Vector3 = c[(k + 1) % 3]
			f.flat(a + p, b + p, b + q, a + q, (p + q).normalized(), Vector2.ZERO, Color.WHITE)

## Soft light a tube throws on the wall behind it. up is the direction across the tube, w the reach.
func halo(a: Vector3, b: Vector3, up: Vector3, col: Color, e := 1.0, side := 0.0) -> void:
	var lo := up * (0.0 if side > 0.0 else -1.0)
	var hi := up * (0.0 if side < 0.0 else 1.0)
	var ta := Vector2(0.0 if side > 0.0 else -1.0, 0)
	var tb := Vector2(0.0 if side < 0.0 else 1.0, 0)
	var nn := (b - a).cross(up).normalized()
	s("halo").quad(a + lo, b + lo, b + hi, a + hi, nn, ta, Vector2(ta.x, 1), Vector2(tb.x, 1), tb, Vector2(e, 0), col)

## Neon along a wall path at height y, standing off by z, with its glow on the wall.
func neon_line(path: PackedVector2Array, y: float, off: float, mat: String, wash := 1.1, e := 1.0, side := 0.0) -> void:
	var o := offset(path, off)
	var w := offset(path, 0.03)
	var pts := PackedVector3Array()
	for p in o:
		pts.append(at(p.x, y, p.y))
	tube(pts, mat)
	if wash > 0.0:
		for i in path.size() - 1:
			halo(at(w[i].x, y, w[i].y), at(w[i + 1].x, y, w[i + 1].y), UPV * wash, Look.NEON[mat], e, side)

func neon_up(x: float, z: float, y0: float, y1: float, mat: String, wash := 0.8) -> void:
	tube(PackedVector3Array([at(x, y0, z + 0.07), at(x, y1, z + 0.07)]), mat)
	if wash > 0.0:
		halo(at(x, y0, z + 0.02), at(x, y1, z + 0.02), fu * wash, Look.NEON[mat])

## Window: a pane set in a shallow frame. n in local x, z.
func pane(x: float, z: float, nx: float, nz: float, w: float, y0: float, h: float, lamp: Color, seed: float) -> void:
	var n := dir(nx, nz)
	var r := UPV.cross(n) * w * 0.5
	var o := at(x, y0, z) + n * 0.03
	s("glass").quad(o - r, o + r, o + r + UPV * h, o - r + UPV * h, n, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector2(w, h), Color(lamp, seed))

## Flat polygon in x, z of the frame at height y.
func plate(poly: PackedVector2Array, y: float, col: Color, mat := "stucco", solid := false, t := MATTE, down := false) -> void:
	var idx := Geometry2D.triangulate_polygon(poly)
	var f := s(mat)
	var base := f.v.size()
	for p in poly:
		f.vert(at(p.x, y, p.y), -UPV if down else UPV, t, Vector2.ZERO, col)
	for i in range(0, idx.size(), 3):
		f.tri(base + idx[i], base + idx[i + 1], base + idx[i + 2])
		if solid:
			var a := poly[idx[i]]
			var b := poly[idx[i + 1]]
			var c := poly[idx[i + 2]]
			faces.append_array([at(a.x, y, a.y), at(b.x, y, b.y), at(c.x, y, c.y)])

## Upright cylinder or cone.
func column(x: float, z: float, y0: float, y1: float, r0: float, r1: float, col: Color, mat := "stucco", n := 10, t := MATTE, cap := true) -> void:
	var f := s(mat)
	for i in n:
		var a := TAU * i / n
		var b := TAU * (i + 1) / n
		var ca := Vector2(cos(a), sin(a))
		var cb := Vector2(cos(b), sin(b))
		var m := (ca + cb).normalized()
		f.flat(at(x + ca.x * r0, y0, z + ca.y * r0), at(x + cb.x * r0, y0, z + cb.y * r0), at(x + cb.x * r1, y1, z + cb.y * r1), at(x + ca.x * r1, y1, z + ca.y * r1), dir(m.x, m.y), t, col)
		if cap and r1 > 0.02:
			f.flat(at(x, y1, z), at(x + ca.x * r1, y1, z + ca.y * r1), at(x + cb.x * r1, y1, z + cb.y * r1), at(x, y1, z), UPV, t, col)

func ring(x: float, z: float, y: float, r: float, mat: String, n := 16, tr := 0.035) -> void:
	var p := PackedVector3Array()
	for i in n + 1:
		p.append(at(x + cos(TAU * i / n) * r, y, z + sin(TAU * i / n) * r))
	tube(p, mat, tr)

static func arc(cx: float, cz: float, r: float, a0: float, a1: float, n: int) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in n + 1:
		var a := lerpf(a0, a1, float(i) / n)
		p.append(Vector2(cx + cos(a) * r, cz + sin(a) * r))
	return p
