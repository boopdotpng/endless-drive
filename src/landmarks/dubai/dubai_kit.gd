extends RefCounted
## Mesh builder for the Dubai towers. One instance per build() call, so it is safe on worker threads.
## Rings are PackedVector2Array of (x east, z south) in metres; any winding. Surfaces: "glass", "solid", "script", "glow".
const Mats := preload("res://src/landmarks/dubai/dubai_materials.gd")

class Surf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var c := PackedColorArray()
	var i := PackedInt32Array()

var lod := 0
var height := 100.0                  ## Whole building; drives crown animation.
var surfs := {}
var style := "blue"
var tint := Color.WHITE
var up_base := -1000.0               ## Terrace level that uplights stand on (glass). -1000 = none.
var rough := 0.6                     ## For solid surfaces.
var metal := 0.0
var u_snap := true

func _init(l: int, h: float) -> void:
	lod = l
	height = h

func pick(near: int, mid: int, far: int) -> int: return [near, mid, far][lod]

func surf(k: String) -> Surf:
	if not surfs.has(k):
		surfs[k] = Surf.new()
	return surfs[k]

func arrays() -> Dictionary:
	var out := {}
	for k: String in surfs:
		var s: Surf = surfs[k]
		if s.i.is_empty():
			continue
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = s.v
		a[Mesh.ARRAY_NORMAL] = s.n
		a[Mesh.ARRAY_TEX_UV] = s.uv
		a[Mesh.ARRAY_TEX_UV2] = s.uv2
		a[Mesh.ARRAY_COLOR] = s.c
		a[Mesh.ARRAY_INDEX] = s.i
		out[k] = a
	return out

## Vertex extras: glass gets the style index in alpha and (height above terrace, fraction of total height).
func _glass_col() -> Color: return Color(tint.r, tint.g, tint.b, Mats.index(style) / 255.0)
func _g2(y: float) -> Vector2: return Vector2(clampf(y - up_base, 0.0, 999.0), y / height)

## Corner order runs around the quad; the winding follows the normals.
func quad(k: String, p: Array[Vector3], n: Array[Vector3], uv: Array[Vector2], c: Color) -> void:
	var s := surf(k)
	var b := s.v.size()
	var glassy := k == "glass"
	for j in 4:
		s.v.append(p[j])
		s.n.append(n[j])
		s.uv.append(uv[j])
		s.uv2.append(_g2(p[j].y) if glassy else Vector2(rough, metal))
		s.c.append(c)
	var fn := (p[1] - p[0]).cross(p[2] - p[0]) + (p[2] - p[0]).cross(p[3] - p[0])
	if fn.dot(n[0] + n[1] + n[2] + n[3]) > 0.0:
		s.i.append_array([b, b + 2, b + 1, b, b + 3, b + 2])
	else:
		s.i.append_array([b, b + 1, b + 2, b, b + 2, b + 3])

func flat(k: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3, col: Color) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-6:
		n = (c - a).cross(d - a)
	n = n.normalized()
	if n.dot(out) < 0.0:
		n = -n
	var w := (b - a).length()
	quad(k, [a, b, c, d], [n, n, n, n], [Vector2(0, a.y), Vector2(w, b.y), Vector2(w, c.y), Vector2(0, d.y)], col)

# --- rings ---
static func pts(a: Array) -> PackedVector2Array:
	var r := PackedVector2Array()
	for i in range(0, a.size(), 2):
		r.append(Vector2(a[i], a[i + 1]))
	return r

static func area(r: PackedVector2Array) -> float:
	var s := 0.0
	for i in r.size():
		s += r[i].cross(r[(i + 1) % r.size()])
	return s * 0.5

static func ellipse(rx: float, rz: float, n: int, c := Vector2.ZERO, a0 := 0.0) -> PackedVector2Array:
	var r := PackedVector2Array()
	for i in n:
		var a := a0 + TAU * i / n
		r.append(c + Vector2(cos(a) * rx, sin(a) * rz))
	return r

static func rect(hx: float, hz: float, c := Vector2.ZERO) -> PackedVector2Array:
	return PackedVector2Array([c + Vector2(-hx, -hz), c + Vector2(hx, -hz), c + Vector2(hx, hz), c + Vector2(-hx, hz)])

## Rectangle with round (seg > 1) or chamfered (seg = 1) corners.
static func round_rect(hx: float, hz: float, r: float, seg: int, c := Vector2.ZERO) -> PackedVector2Array:
	var o := PackedVector2Array()
	for q in 4:
		var cc := Vector2((hx - r) * [1, -1, -1, 1][q], (hz - r) * [1, 1, -1, -1][q])
		for i in seg + 1:
			var a := (q + float(i) / seg) * PI * 0.5
			o.append(c + cc + Vector2(cos(a), sin(a)) * r)
	return o

static func xf(r: PackedVector2Array, scale := 1.0, rot := 0.0, move := Vector2.ZERO) -> PackedVector2Array:
	var o := PackedVector2Array()
	for p in r:
		o.append((p * scale).rotated(rot) + move)
	return o

static func lerp_ring(a: PackedVector2Array, b: PackedVector2Array, t: float) -> PackedVector2Array:
	var o := PackedVector2Array()
	for i in a.size():
		o.append(a[i].lerp(b[i], t))
	return o

static func grow(r: PackedVector2Array, d: float) -> PackedVector2Array:
	var o := PackedVector2Array()
	var n := r.size()
	var sg := signf(area(r))
	for i in n:
		var e0 := (r[i] - r[(i + n - 1) % n]).normalized()
		var e1 := (r[(i + 1) % n] - r[i]).normalized()
		var n0 := Vector2(e0.y, -e0.x) * sg
		var n1 := Vector2(e1.y, -e1.x) * sg
		var m := (n0 + n1).normalized()
		o.append(r[i] + m * d / maxf(m.dot(n1), 0.4))
	return o

## Evenly spaced points along a closed ring: [[position, outward normal], ...].
static func along(r: PackedVector2Array, spacing: float) -> Array:
	var out := []
	var sg := signf(area(r))
	var n := r.size()
	var total := 0.0
	for i in n:
		total += r[i].distance_to(r[(i + 1) % n])
	var step := total / maxf(roundf(total / spacing), 1.0)
	var at := step * 0.5
	for i in n:
		var a := r[i]
		var b := r[(i + 1) % n]
		var l := a.distance_to(b)
		var e := (b - a) / maxf(l, 1e-5)
		while at < l:
			out.append([a + e * at, Vector2(e.y, -e.x) * sg])
			at += step
		at -= l
	return out

# --- surfaces ---
## Wall between two rings with equal point counts. Corners sharper than smooth_deg stay hard and bays snap to faces.
func wall(k: String, r0: PackedVector2Array, y0: float, r1: PackedVector2Array, y1: float, col := Color(0, 0, 0, 0), smooth_deg := 32.0) -> void:
	var n := r0.size()
	if k == "glass":
		col = _glass_col()
	var ref := r0 if absf(area(r0)) > 1.0 else r1
	var sg := signf(area(ref))
	var en: Array[Vector2] = []
	var len := PackedFloat32Array()
	for i in n:
		var e := ref[(i + 1) % n] - ref[i]
		len.append(e.length())
		e = e.normalized()
		en.append(Vector2(e.y, -e.x) * sg)
	var cs := cos(deg_to_rad(smooth_deg))
	var hard: Array[bool] = []
	var start := 0
	for i in n:
		hard.append(en[i].dot(en[(i + n - 1) % n]) < cs)
		if hard[i]:
			start = i
	var bay := Mats.bay(style) if k == "glass" else 1.0
	var u := 0.0
	var i := start
	var done := 0
	while done < n:
		# One face: edges up to the next hard corner.
		var cnt := 1
		var l := len[i]
		while done + cnt < n and not hard[(i + cnt) % n]:
			l += len[(i + cnt) % n]
			cnt += 1
		var sc := roundf(l / bay) * bay / l if u_snap and l > bay else 1.0
		u = 0.0
		for q in cnt:
			var a := (i + q) % n
			var b := (a + 1) % n
			var na := en[a]
			var nb := en[a]
			if not hard[a]:
				na = (en[a] + en[(a + n - 1) % n]).normalized()
			if not hard[b]:
				nb = (en[a] + en[b]).normalized()
			var h := maxf(y1 - y0, 0.01)
			var n3a := Vector3(na.x, -(r1[a] - r0[a]).dot(na) / h, na.y).normalized()
			var n3b := Vector3(nb.x, -(r1[b] - r0[b]).dot(nb) / h, nb.y).normalized()
			var u1 := u + len[a] * sc
			if len[a] > 0.01:
				quad(k, [_v(r0[a], y0), _v(r0[b], y0), _v(r1[b], y1), _v(r1[a], y1)], [n3a, n3b, n3b, n3a], [Vector2(u, y0), Vector2(u1, y0), Vector2(u1, y1), Vector2(u, y1)], col)
			u = u1
		done += cnt
		i = (i + cnt) % n

static func _v(p: Vector2, y: float) -> Vector3: return Vector3(p.x, y, p.y)

func cap(r: PackedVector2Array, y: float, col: Color, up := true) -> void:
	var s := surf("solid")
	var idx := Geometry2D.triangulate_polygon(r)
	var b := s.v.size()
	for p in r:
		s.v.append(_v(p, y))
		s.n.append(Vector3.UP if up else Vector3.DOWN)
		s.uv.append(p)
		s.uv2.append(Vector2(rough, metal))
		s.c.append(col)
	for t in range(0, idx.size(), 3):
		var ccw := (r[idx[t + 1]] - r[idx[t]]).cross(r[idx[t + 2]] - r[idx[t]]) < 0.0
		var o := [0, 2, 1] if ccw == up else [0, 1, 2]
		for j: int in o:
			s.i.append(b + idx[t + j])

## Straight extrusion with a roof.
func prism(k: String, r: PackedVector2Array, y0: float, y1: float, col := Color(0.5, 0.5, 0.5, 0.0), roof := Color(0.45, 0.45, 0.45, 0.0), smooth_deg := 32.0) -> void:
	wall(k, r, y0, r, y1, col, smooth_deg)
	cap(r, y1, roof)

## Projecting horizontal band.
func band(r: PackedVector2Array, y: float, h: float, out: float, col: Color) -> void:
	var g := grow(r, out)
	wall("solid", g, y, g, y + h, col)
	if out > 0.0 and lod < 2:
		_ledge(r, g, y + h, Vector3.UP, col)
		_ledge(r, g, y, Vector3.DOWN, col)

func _ledge(a: PackedVector2Array, b: PackedVector2Array, y: float, n: Vector3, col: Color) -> void:
	for i in a.size():
		var j := (i + 1) % a.size()
		if a[i].distance_squared_to(a[j]) > 0.0001:
			quad("solid", [_v(a[i], y), _v(a[j], y), _v(b[j], y), _v(b[i], y)], [n, n, n, n], [a[i], a[j], b[j], b[i]], col)

## Vertical fins standing off a wall; r1 lets them lean with a taper.
func fins(r: PackedVector2Array, y0: float, y1: float, spacing: float, depth: float, width: float, col: Color, top_scale := 1.0) -> void:
	for f: Array in along(r, spacing):
		var p: Vector2 = f[0]
		var n: Vector2 = f[1]
		var t := Vector2(-n.y, n.x) * width * 0.5
		fin(p, p * top_scale, n, t, y0, y1, depth, depth, col)

func fin(p: Vector2, q: Vector2, n: Vector2, t: Vector2, y0: float, y1: float, d0: float, d1: float, col: Color) -> void:
	var a := _v(p - t, y0)
	var b := _v(p - t + n * d0, y0)
	var c := _v(p + t + n * d0, y0)
	var d := _v(p + t, y0)
	var a1 := _v(q - t, y1)
	var b1 := _v(q - t + n * d1, y1)
	var c1 := _v(q + t + n * d1, y1)
	var e1 := _v(q + t, y1)
	var n3 := Vector3(n.x, 0, n.y)
	var t3 := Vector3(t.x, 0, t.y)
	flat("solid", a, b, b1, a1, -t3, col)
	flat("solid", b, c, c1, b1, n3, col)
	flat("solid", c, d, e1, c1, t3, col)

func box(c: Vector3, half: Vector3, col: Color, basis := Basis.IDENTITY) -> void:
	for ax in 3:
		for sg: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[ax] = sg
			var a := Vector3.ZERO
			var b := Vector3.ZERO
			a[(ax + 1) % 3] = half[(ax + 1) % 3]
			b[(ax + 2) % 3] = half[(ax + 2) % 3]
			var o := n * half[ax]
			flat("solid", c + basis * (o - a - b), c + basis * (o + a - b), c + basis * (o + a + b), c + basis * (o - a + b), basis * n, col)

## Round bar from a to b.
func tube(a: Vector3, b: Vector3, r0: float, r1: float, sides: int, col: Color, k := "solid") -> void:
	var d := (b - a).normalized()
	var x := d.cross(Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT).normalized()
	var z := d.cross(x)
	var l := a.distance_to(b)
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var n0 := x * cos(a0) + z * sin(a0)
		var n1 := x * cos(a1) + z * sin(a1)
		quad(k, [a + n0 * r0, a + n1 * r0, b + n1 * r1, b + n0 * r1], [n0, n1, n1, n0], [Vector2(a0 * r0, 0), Vector2(a1 * r0, 0), Vector2(a1 * r0, l), Vector2(a0 * r0, l)], col)

func path(p: PackedVector3Array, r: float, sides: int, col: Color) -> void:
	for i in p.size() - 1:
		tube(p[i], p[i + 1], r, r, sides, col)

## Smooth surface through rows of points; out is a point the normals face away from, or towards if inward.
func grid(k: String, rows: Array[PackedVector3Array], uvs: Array[PackedVector2Array], centre: Vector3, col: Color, inward := false, fade_y := 0.0) -> void:
	var h := rows.size()
	var w := rows[0].size()
	var norms: Array[PackedVector3Array] = []
	for y in h:
		var line := PackedVector3Array()
		for x in w:
			var dx := rows[y][mini(x + 1, w - 1)] - rows[y][maxi(x - 1, 0)]
			var dy := rows[mini(y + 1, h - 1)][x] - rows[maxi(y - 1, 0)][x]
			var n := dx.cross(dy).normalized()
			line.append(n)
		norms.append(line)
	var mid := rows[h / 2][w / 2]
	var sg := signf(norms[h / 2][w / 2].dot(mid - centre))
	if inward:
		sg = -sg
	for y in h - 1:
		for x in w - 1:
			if fade_y > 0.0:
				col.a = 0.10 + 0.36 * exp(-rows[y][x].y / fade_y)
			quad(k, [rows[y][x], rows[y][x + 1], rows[y + 1][x + 1], rows[y + 1][x]], [norms[y][x] * sg, norms[y][x + 1] * sg, norms[y + 1][x + 1] * sg, norms[y + 1][x] * sg], [uvs[y][x], uvs[y][x + 1], uvs[y + 1][x + 1], uvs[y + 1][x]], _glass_col() if k == "glass" else col)

## Front elevation (x, y) pushed from z0 to z1. back scales nothing; the outline must be simple.
func slab(k: String, el: PackedVector2Array, z0: float, z1: float, side: String, side_col: Color) -> void:
	var idx := Geometry2D.triangulate_polygon(el)
	var s := surf(k)
	for f in 2:
		var z := z0 if f == 0 else z1
		var n := Vector3(0, 0, signf(z - (z0 + z1) * 0.5))
		var b := s.v.size()
		for p in el:
			s.v.append(Vector3(p.x, p.y, z))
			s.n.append(n)
			s.uv.append(p)
			s.uv2.append(_g2(p.y) if k == "glass" else Vector2(rough, metal))
			s.c.append(_glass_col() if k == "glass" else side_col)
		for t in range(0, idx.size(), 3):
			var a := el[idx[t]]
			var pos := (el[idx[t + 1]] - a).cross(el[idx[t + 2]] - a) > 0.0
			var o := [0, 2, 1] if pos == (n.z > 0.0) else [0, 1, 2]
			for j: int in o:
				s.i.append(b + idx[t + j])
	var sg := signf(area(el))
	for i in el.size():
		var a := el[i]
		var b := el[(i + 1) % el.size()]
		if a.distance_squared_to(b) < 0.001 or maxf(a.y, b.y) < 0.05:
			continue
		var e := (b - a).normalized()
		var n := Vector3(e.y * sg, -e.x * sg, 0)
		var kk := side if absf(n.x) > 0.35 else "solid"
		var uvs: Array[Vector2] = [Vector2(z0, a.y), Vector2(z1, a.y), Vector2(z1, b.y), Vector2(z0, b.y)]
		quad(kk, [Vector3(a.x, a.y, z0), Vector3(a.x, a.y, z1), Vector3(b.x, b.y, z1), Vector3(b.x, b.y, z0)], [n, n, n, n], uvs, _glass_col() if kk == "glass" else side_col)

## Light point that keeps a minimum size on screen. blink 0 = steady, else red beacon phase 0..1.
func glow(p: Vector3, radius: float, col: Color, blink := 0.0) -> void:
	var s := surf("glow")
	var b := s.v.size()
	for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		s.v.append(p)
		s.n.append(Vector3.UP)
		s.uv.append(c)
		s.uv2.append(Vector2(radius, blink))
		s.c.append(col)
	s.i.append_array([b, b + 1, b + 2, b, b + 2, b + 3])

func beacon(p: Vector3, size := 1.6) -> void:
	glow(p, size, Color(1.0, 0.07, 0.03), 0.1 + 0.85 * fposmod(p.x * 0.37 + p.y * 0.071, 1.0))

## Street level, near model only: lit lobby glazing, columns, a canopy with downlights and bollards.
func street(r: PackedVector2Array, h := 7.0, col := Color(0.70, 0.69, 0.66, 0.06)) -> void:
	if lod > 0:
		return
	var st := style
	var ub := up_base
	style = "clear"
	up_base = -1000.0
	var g := grow(r, 0.25)
	wall("glass", g, 0.0, g, h - 1.0)
	style = st
	up_base = ub
	band(r, h - 1.0, 0.9, 2.6, col)
	band(r, h - 0.62, 0.14, 2.75, Color(1.0, 0.88, 0.70, 0.62))
	band(r, 0.0, 0.18, 4.2, Color(0.66, 0.63, 0.58, 0.03))
	for f: Array in along(r, 8.0):
		var q: Vector2 = f[0] + f[1] * 2.0
		tube(_v(q, 0.0), _v(q, h - 1.0), 0.45, 0.45, 10, col)
		var t := Vector2(-f[1].y, f[1].x) * 4.0
		var k := q + t
		glow(_v(k, h - 1.15), 0.10, Color(1.0, 0.85, 0.62))
		tube(_v(k + f[1] * 1.9, 0.0), _v(k + f[1] * 1.9, 0.9), 0.14, 0.14, 6, Color(0.6, 0.6, 0.6, 0.0))

func spire(p: Vector3, top: float, r: float, col: Color) -> void:
	tube(p, Vector3(p.x, lerpf(p.y, top, 0.55), p.z), r, r * 0.6, pick(10, 6, 3), col)
	tube(Vector3(p.x, lerpf(p.y, top, 0.55), p.z), Vector3(p.x, top, p.z), r * 0.6, r * 0.12, pick(8, 5, 3), col)
	beacon(Vector3(p.x, top, p.z))
