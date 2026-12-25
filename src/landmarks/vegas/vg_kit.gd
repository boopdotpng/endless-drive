extends RefCounted
## Mesh builder for the Vegas landmarks. One instance per build(), so it is safe on worker threads.
## Frame: metres, x east, z south, y up from the pavement, before the heading turn. Rings are PackedVector2Array of (x, z), any winding.
## Surfaces: wall, solid, bulbs, screen, orb, glow, beam, spill, fountain, water. Vertex layouts are documented in the shaders.
const Mats := preload("res://src/landmarks/vegas/vg_materials.gd")
const Font1 := preload("res://src/landmarks/nyc/lm_font.gd")

class Surf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var t := PackedFloat32Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var c := PackedColorArray()
	var i := PackedInt32Array()

const WARM := Color(1.0, 0.76, 0.46)
const GOLD := Color(1.0, 0.66, 0.20)
const RED := Color(1.0, 0.10, 0.06)
const PINK := Color(1.0, 0.18, 0.55)
const WHITE := Color(1.0, 0.94, 0.84)
const BLUE := Color(0.12, 0.45, 1.0)
const CYAN := Color(0.10, 0.90, 1.0)
const GREEN := Color(0.10, 1.0, 0.40)
const VIOLET := Color(0.58, 0.22, 1.0)

var lod := 0
var height := 100.0
var surfs := {}
var style := "plain"
var tint := Color.WHITE
var up_base := 0.0        ## Level of the terrace whose lamps wash the next walls.
var rough := 0.75
var metal := 0.0
var xf := Transform3D.IDENTITY
var solids := PackedVector3Array()   ## Collision triangles of everything that starts at the ground.
var lamps: Array[Dictionary] = []    ## Suggested real lights, one per frontage.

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
		if k == "bulbs":
			a[Mesh.ARRAY_TANGENT] = s.t
		a[Mesh.ARRAY_TEX_UV] = s.uv
		a[Mesh.ARRAY_TEX_UV2] = s.uv2
		a[Mesh.ARRAY_COLOR] = s.c
		a[Mesh.ARRAY_INDEX] = s.i
		out[k] = a
	return out

# ------------------------------------------------------------- quads
func _wall_col() -> Color: return Color(tint.r, tint.g, tint.b, Mats.style_index(style) / 255.0)
func _extra(k: String, y: float) -> Vector2: return Vector2(clampf(y - up_base, 0.0, 999.0), y / height) if k == "wall" else Vector2(rough, metal)

func quad(k: String, p: Array[Vector3], n: Array[Vector3], uv: Array[Vector2], c: Color) -> void:
	var s := surf(k)
	var b := s.v.size()
	for j in 4:
		s.v.append(xf * p[j])
		s.n.append((xf.basis * n[j]).normalized())
		s.uv.append(uv[j])
		s.uv2.append(_extra(k, p[j].y))
		s.c.append(c)
	var fn := (p[1] - p[0]).cross(p[2] - p[0]) + (p[2] - p[0]).cross(p[3] - p[0])
	_quad_ix(s, b, fn.dot(n[0] + n[1] + n[2] + n[3]) > 0.0)

func _quad_ix(s: Surf, b: int, flip: bool) -> void:
	if flip:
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
	quad(k, [a, b, c, d], [n, n, n, n], [Vector2(0, a.y), Vector2(w, b.y), Vector2(w, c.y), Vector2(0, d.y)], _wall_col() if k == "wall" else col)

# ------------------------------------------------------------- rings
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

static func centre(r: PackedVector2Array) -> Vector2:
	var a := r[0]
	var b := r[0]
	for p in r:
		a = a.min(p)
		b = b.max(p)
	return (a + b) * 0.5

static func ellipse(rx: float, rz: float, n: int, c := Vector2.ZERO, a0 := 0.0) -> PackedVector2Array:
	var r := PackedVector2Array()
	for i in n:
		var a := a0 + TAU * i / n
		r.append(c + Vector2(cos(a) * rx, sin(a) * rz))
	return r

static func rect(hx: float, hz: float, c := Vector2.ZERO, rot := 0.0) -> PackedVector2Array:
	return PackedVector2Array([c + Vector2(-hx, -hz).rotated(rot), c + Vector2(hx, -hz).rotated(rot), c + Vector2(hx, hz).rotated(rot), c + Vector2(-hx, hz).rotated(rot)])

static func scaled(r: PackedVector2Array, k: float, c: Vector2) -> PackedVector2Array:
	var o := PackedVector2Array()
	for p in r:
		o.append(c + (p - c) * k)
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
		o.append(r[i] + m * d / maxf(m.dot(n1), 0.5))
	return o

## Drops small wiggles, for the far levels.
static func thin(r: PackedVector2Array, tol: float) -> PackedVector2Array:
	var o := PackedVector2Array()
	var n := r.size()
	for i in n:
		var a := o[o.size() - 1] if o.size() else r[n - 1]
		var b := r[(i + 1) % n]
		if absf((r[i] - a).cross((b - a).normalized())) > tol or r[i].distance_to(a) > 60.0:
			o.append(r[i])
	return o if o.size() > 2 else r

## Evenly spaced points along a ring: [[position, outward normal], ...].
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

static func _v(p: Vector2, y: float) -> Vector3: return Vector3(p.x, y, p.y)

# ------------------------------------------------------------- volumes
## Wall between two rings with equal point counts. Corners sharper than smooth_deg stay hard; window bays snap to faces.
func wall(k: String, r0: PackedVector2Array, y0: float, r1: PackedVector2Array, y1: float, col := Color(0.6, 0.6, 0.6, 0.0), smooth_deg := 32.0) -> void:
	var n := r0.size()
	if k == "wall":
		col = _wall_col()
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
	var bay := Mats.bay(style) if k == "wall" else 1.0
	var i := start
	var done := 0
	while done < n:
		var cnt := 1
		var l := len[i]
		while done + cnt < n and not hard[(i + cnt) % n]:
			l += len[(i + cnt) % n]
			cnt += 1
		var sc := roundf(l / bay) * bay / l if l > bay else 1.0
		var u := 0.0
		for q in cnt:
			var a := (i + q) % n
			var b := (a + 1) % n
			var na := en[a] if hard[a] else (en[a] + en[(a + n - 1) % n]).normalized()
			var nb := en[a] if hard[b] else (en[a] + en[b]).normalized()
			var h := maxf(y1 - y0, 0.01)
			var n3a := Vector3(na.x, -(r1[a] - r0[a]).dot(na) / h, na.y).normalized()
			var n3b := Vector3(nb.x, -(r1[b] - r0[b]).dot(nb) / h, nb.y).normalized()
			var u1 := u + len[a] * sc
			if len[a] > 0.01:
				quad(k, [_v(r0[a], y0), _v(r0[b], y0), _v(r1[b], y1), _v(r1[a], y1)], [n3a, n3b, n3b, n3a], [Vector2(u, y0), Vector2(u1, y0), Vector2(u1, y1), Vector2(u, y1)], col)
				if y0 < 2.0 and y1 > 1.5:
					var m := [xf * _v(r0[a], y0), xf * _v(r0[b], y0), xf * _v(r1[b], y1), xf * _v(r1[a], y1)]
					solids.append_array([m[0], m[1], m[2], m[0], m[2], m[3]])
			u = u1
		done += cnt
		i = (i + cnt) % n

func cap(r: PackedVector2Array, y: float, col := Color(0.42, 0.40, 0.38, 0.0), up := true, k := "solid") -> void:
	var s := surf(k)
	var idx := Geometry2D.triangulate_polygon(r)
	var b := s.v.size()
	for p in r:
		s.v.append(xf * _v(p, y))
		s.n.append(xf.basis * (Vector3.UP if up else Vector3.DOWN))
		s.uv.append(p)
		s.uv2.append(Vector2(0.9, 0.0))
		s.c.append(col)
	for t in range(0, idx.size(), 3):
		var ccw := (r[idx[t + 1]] - r[idx[t]]).cross(r[idx[t + 2]] - r[idx[t]]) < 0.0
		for j: int in ([0, 2, 1] if ccw == up else [0, 1, 2]):
			s.i.append(b + idx[t + j])

func prism(k: String, r: PackedVector2Array, y0: float, y1: float, col := Color(0.6, 0.6, 0.6, 0.0), roof := Color(0.42, 0.40, 0.38, 0.0), smooth_deg := 32.0) -> void:
	if lod == 2 and r.size() > 8:
		r = thin(r, 2.0)
	wall(k, r, y0, r, y1, col, smooth_deg)
	cap(r, y1, roof)

## Building mass in a wall style.
func mass(st: String, r: PackedVector2Array, y0: float, y1: float, base := -1.0) -> void:
	style = st
	up_base = base if base >= 0.0 else maxf(y0, 0.0)
	prism("wall", r, y0, y1)

func band(r: PackedVector2Array, y: float, h: float, out: float, col: Color) -> void:
	if lod == 2:
		return
	var g := grow(r, out)
	wall("solid", g, y, g, y + h, col)
	for i in r.size():
		var j := (i + 1) % r.size()
		if r[i].distance_squared_to(r[j]) > 0.01:
			for q: Array in [[y + h, Vector3.UP], [y, Vector3.DOWN]]:
				if lod == 0 or q[1] == Vector3.DOWN:
					flat("solid", _v(r[i], q[0]), _v(r[j], q[0]), _v(g[j], q[0]), _v(g[i], q[0]), q[1], col)

func box(c: Vector3, half: Vector3, col: Color, b := Basis.IDENTITY, k := "solid") -> void:
	for ax in 3:
		for sg: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[ax] = sg
			var p := Vector3.ZERO
			var q := Vector3.ZERO
			p[(ax + 1) % 3] = half[(ax + 1) % 3]
			q[(ax + 2) % 3] = half[(ax + 2) % 3]
			var o := n * half[ax]
			if ax != 1 and c.y - half.y < 0.6 and c.y + half.y > 1.2:
				var m := [xf * (c + b * (o - p - q)), xf * (c + b * (o + p - q)), xf * (c + b * (o + p + q)), xf * (c + b * (o - p + q))]
				solids.append_array([m[0], m[1], m[2], m[0], m[2], m[3]])
			flat(k, c + b * (o - p - q), c + b * (o + p - q), c + b * (o + p + q), c + b * (o - p + q), b * n, col)

func tube(a: Vector3, b: Vector3, r0: float, r1: float, sides: int, col: Color) -> void:
	var d := (b - a).normalized()
	var x := d.cross(Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT).normalized()
	var z := d.cross(x)
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var n0 := x * cos(a0) + z * sin(a0)
		var n1 := x * cos(a1) + z * sin(a1)
		quad("solid", [a + n0 * r0, a + n1 * r0, b + n1 * r1, b + n0 * r1], [n0, n1, n1, n0], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], col)

## Square bar: four quads.
func bar(a: Vector3, b: Vector3, w: float, col: Color) -> void:
	var d := (b - a).normalized()
	var x := d.cross(Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT).normalized() * w * 0.5
	var y := x.cross(d).normalized() * w * 0.5
	for q: Array in [[x, y], [y, -x], [-x, -y], [-y, x]]:
		flat("solid", a + q[0] - q[1], b + q[0] - q[1], b + q[0] + q[1], a + q[0] + q[1], q[0], col)

## Surface of revolution: profile (radius, y) from the bottom up.
func lathe(profile: PackedVector2Array, n: int, c: Vector2, col: Color, k := "solid") -> void:
	for j in profile.size() - 1:
		var p := profile[j]
		var q := profile[j + 1]
		var d := q - p
		var sl := Vector2(d.y, -d.x).normalized()
		for i in n:
			var a0 := TAU * (i + 0.5) / n
			var a1 := TAU * (i + 1.5) / n
			var c0 := Vector2(cos(a0), sin(a0))
			var c1 := Vector2(cos(a1), sin(a1))
			var n0 := Vector3(c0.x * sl.x, sl.y, c0.y * sl.x)
			var n1 := Vector3(c1.x * sl.x, sl.y, c1.y * sl.x)
			var rm := maxf(p.x, q.x)
			quad(k, [_v(c + c0 * p.x, p.y), _v(c + c1 * p.x, p.y), _v(c + c1 * q.x, q.y), _v(c + c0 * q.x, q.y)], [n0, n1, n1, n0],
				[Vector2(a0 * rm, p.y), Vector2(a1 * rm, p.y), Vector2(a1 * rm, q.y), Vector2(a0 * rm, q.y)], _wall_col() if k == "wall" else col)

## Smooth skin through closed rings of Vector3 with equal counts.
func skin(rings: Array, col: Color, k := "solid") -> void:
	var m: int = rings[0].size()
	var nr := rings.size()
	var norms := []
	for j in nr:
		var c := Vector3.ZERO
		for p: Vector3 in rings[j]:
			c += p / m
		var row := PackedVector3Array()
		for i in m:
			var u: Vector3 = rings[j][(i + 1) % m] - rings[j][(i + m - 1) % m]
			var w: Vector3 = rings[mini(j + 1, nr - 1)][i] - rings[maxi(j - 1, 0)][i]
			var n := u.cross(w).normalized()
			row.append(-n if n.dot(rings[j][i] - c) < 0.0 else n)
		norms.append(row)
	for j in nr - 1:
		for i in m:
			var e := (i + 1) % m
			quad(k, [rings[j][i], rings[j][e], rings[j + 1][e], rings[j + 1][i]], [norms[j][i], norms[j][e], norms[j + 1][e], norms[j + 1][i]],
				[Vector2(i, rings[j][i].y), Vector2(i + 1, rings[j][e].y), Vector2(i + 1, rings[j + 1][e].y), Vector2(i, rings[j + 1][i].y)], _wall_col() if k == "wall" else col)

## Ellipsoid blob for sculpture. b carries rotation and scale.
func blob(c: Vector3, b: Basis, col: Color, n := 12) -> void:
	if lod > 0:
		n = 6
	var rings := []
	for j in range(0, n / 2 + 1):
		var a := PI * j / (n / 2) - PI / 2
		var row := PackedVector3Array()
		for i in n:
			row.append(c + b * Vector3(cos(TAU * i / n) * maxf(cos(a), 0.02), sin(a), sin(TAU * i / n) * maxf(cos(a), 0.02)))
		rings.append(row)
	skin(rings, col)

func column(c: Vector2, y0: float, y1: float, r: float, col: Color) -> void:
	var n := pick(10, 5, 3)
	if lod > 0:
		lathe(pts([r, y0, r * 0.9, y1]), n, c, col)
		return
	lathe(pts([r * 1.3, y0, r * 1.3, y0 + r, r, y0 + r * 1.4, r * 0.84, y1 - r * 2.0, r * 1.35, y1 - r * 0.8, r * 1.35, y1]), n, c, col)

## Gable or pediment: triangle prism over a front from a to b (plan), facing n, rising h.
func pediment(a: Vector2, b: Vector2, y: float, h: float, depth: float, n: Vector2, col: Color) -> void:
	var m := (a + b) * 0.5
	var f := n * depth
	flat("solid", _v(a + f, y), _v(b + f, y), _v(m + f, y + h), _v(m + f, y + h), Vector3(n.x, 0, n.y), col)
	flat("solid", _v(a, y), _v(b, y), _v(m, y + h), _v(m, y + h), Vector3(-n.x, 0, -n.y), col)
	flat("solid", _v(a, y), _v(a + f, y), _v(m + f, y + h), _v(m, y + h), _v(a - b, 0).normalized() + Vector3.UP, col)
	flat("solid", _v(b, y), _v(b + f, y), _v(m + f, y + h), _v(m, y + h), _v(b - a, 0).normalized() + Vector3.UP, col)
	flat("solid", _v(a, y), _v(b, y), _v(b + f, y), _v(a + f, y), Vector3.DOWN, col)

## Arched panel standing on a wall: lit opening with a surround. o = middle of the sill, r = right, n = out.
func arch(o: Vector3, r: Vector3, n: Vector3, w: float, h: float, col: Color, e: float, frame := 0.0, frame_col := Color(0.85, 0.8, 0.7, 0.3)) -> void:
	var k := pick(8, 4, 2)
	var rad := w * 0.5
	var ring := PackedVector3Array()
	var dirs := PackedVector3Array()
	for i in k + 1:
		var a := PI * i / k
		var d := r * cos(a) + Vector3.UP * sin(a)
		dirs.append(d)
		ring.append(o + Vector3.UP * (h - rad) + d * rad)
	var out := n * 0.08
	light_quad(o + r * rad + out, ring[0] + out, ring[k] + out, o - r * rad + out, n, col, e)
	var m := o + Vector3.UP * (h - rad)
	for i in range(0, k, 2):
		light_quad(m + out, ring[i] + out, ring[i + 1] + out, ring[mini(i + 2, k)] + out, n, col, e)
	if frame > 0.0 and lod == 0:
		var f := n * 0.4
		for i in k:
			flat("solid", ring[i] + f, ring[i + 1] + f, ring[i + 1] + dirs[i + 1] * frame + f, ring[i] + dirs[i] * frame + f, n, frame_col)
			flat("solid", ring[i], ring[i + 1], ring[i + 1] + f, ring[i] + f, -dirs[i], frame_col)

# ------------------------------------------------------------- light
func _bulb(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, ta: Array, uv: Array, ph: Array, col: Color, e: float, preset: String, tube_mode: bool, hw: float) -> void:
	var s := surf("bulbs")
	var k := s.v.size()
	var code := Mats.preset_index(preset) + (16.0 if tube_mode else 0.0) + 32.0 * roundf(clampf(hw, 0.0, 300.0) * 100.0)
	var pp: Array[Vector3] = [a, b, c, d]
	var nn := (xf.basis * n).normalized()
	for j in 4:
		s.v.append(xf * pp[j])
		s.n.append(nn)
		var t: Vector3 = (xf.basis * (ta[j] as Vector3)).normalized() if ta.size() == 4 else (xf.basis * (b - a)).normalized()
		s.t.append_array([t.x, t.y, t.z, 1.0])
		s.uv.append(uv[j])
		s.uv2.append(Vector2(ph[j], code))
		s.c.append(Color(col.r, col.g, col.b, clampf(e / 12.0, 0.0, 1.0)))
	_quad_ix(s, k, (b - a).cross(c - a).dot(n) > 0.0)

## Run of lamps from a to b, rows deep. Returns the phase at the end, so runs can follow each other round a sign.
func run(a: Vector3, b: Vector3, n: Vector3, col: Color, preset := "chase", pitch := 0.5, rows := 1, e := 6.0, p0 := 0.0) -> float:
	var l := a.distance_to(b)
	var p1 := p0 + l / pitch
	if l < 0.05 or (lod == 2 and l < 12.0):
		return p1
	var w := pitch * rows
	var t := (b - a).cross(n).normalized()
	var h := t * w * 0.5
	_bulb(a - h, b - h, b + h, a + h, n, [-t, -t, t, t], [Vector2(p0, 0), Vector2(p1, 0), Vector2(p1, rows), Vector2(p0, rows)], [p0, p1, p1, p0], col, e, preset, false, w * 0.5)
	return p1

## Neon tube from a to b.
func neon(a: Vector3, b: Vector3, n: Vector3, col: Color, r := 0.06, e := 5.0, preset := "steady", p0 := 0.0) -> void:
	var t := (b - a).cross(n).normalized()
	if t.length_squared() < 0.5:
		return
	var h := t * r
	var x := (b - a).normalized() * r * 0.5
	var p1 := p0 + a.distance_to(b) * 2.0
	_bulb(a - h - x, b - h + x, b + h + x, a + h - x, n, [-t, -t, t, t], [Vector2(p0, 0), Vector2(p1, 0), Vector2(p1, 1), Vector2(p0, 1)], [p0, p1, p1, p0], col, e, preset, true, r)

## Neon along a polyline.
func neon_path(p: PackedVector3Array, n: Vector3, col: Color, r := 0.06, e := 5.0, preset := "steady") -> void:
	var d := 0.0
	for i in p.size() - 1:
		neon(p[i], p[i + 1], n, col, r, e, preset, d)
		d += p[i].distance_to(p[i + 1]) * 2.0

## Plain lit face (windows, lanterns, arches): a soft panel, no lamps.
func light_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color, e: float, preset := "steady") -> void:
	_bulb(a, b, c, d, n, [], [Vector2(0, 0.12), Vector2(1, 0.12), Vector2(1, 0.12), Vector2(0, 0.12)], [0, 1, 1, 0], col, e, preset, true, 0.0)

## Field of lamps filling a rectangle. mode: "u" waves run along, "v" up, "d" diagonal, "x" from the middle outwards.
func field(c: Vector3, r: Vector3, n: Vector3, w: float, h: float, col: Color, preset := "wave", pitch := 0.5, e := 5.0, mode := "u", p0 := 0.0) -> void:
	var up := n.cross(r).normalized()
	if up.y < 0.0:
		up = -up
	var nu := maxf(roundf(w / pitch), 1.0)
	var nv := maxf(roundf(h / pitch), 1.0)
	var parts := 2 if mode == "x" else 1
	for q in parts:
		var x0 := -w * 0.5 if parts == 1 else -w * 0.5 + q * w * 0.5
		var x1 := w * 0.5 if parts == 1 else x0 + w * 0.5
		var uvs := [Vector2((x0 / w + 0.5) * nu, 0), Vector2((x1 / w + 0.5) * nu, 0), Vector2((x1 / w + 0.5) * nu, nv), Vector2((x0 / w + 0.5) * nu, nv)]
		var ph := []
		for g: Vector2 in uvs:
			match mode:
				"v": ph.append(p0 + g.y)
				"d": ph.append(p0 + g.x + g.y)
				"x": ph.append(p0 + absf(g.x - nu * 0.5) + g.y * 0.35)
				_: ph.append(p0 + g.x)
		_bulb(c + r * x0 - up * h * 0.5, c + r * x1 - up * h * 0.5, c + r * x1 + up * h * 0.5, c + r * x0 + up * h * 0.5, n, [], uvs, ph, col, e, preset, false, 0.0)

## Lamps along every edge of a ring (rooflines, canopies). Edges shorter than min_len are skipped.
func outline(r: PackedVector2Array, y: float, col: Color, preset := "chase", pitch := 0.6, rows := 1, e := 6.0, out := 0.25, min_len := 1.0) -> void:
	if lod == 2: # From afar a lamp run is a string of sparks.
		for f: Array in along(r, 34.0):
			glow(_v(f[0] + f[1] * 1.5, y), 1.3, col, 0.0, 0.9)
	var g := grow(r, out)
	var sg := signf(area(r))
	var p := 0.0
	for i in g.size():
		var a := g[i]
		var b := g[(i + 1) % g.size()]
		if a.distance_to(b) < min_len:
			p += a.distance_to(b) / pitch
			continue
		var d := (b - a).normalized()
		p = run(_v(a, y), _v(b, y), Vector3(d.y * sg, 0, -d.x * sg), col, preset, pitch, rows, e, p)

## Same as neon tube, for tower rooflines.
func outline_neon(r: PackedVector2Array, y: float, col: Color, rad := 0.25, e := 5.0, preset := "steady", out := 0.3, min_len := 1.0) -> void:
	if lod == 2 and rad > 0.2:
		for f: Array in along(r, 26.0):
			glow(_v(f[0] + f[1] * 1.5, y), 1.0, col, 0.0, 0.7)
	var g := grow(r, out)
	var sg := signf(area(r))
	var p := 0.0
	for i in g.size():
		var a := g[i]
		var b := g[(i + 1) % g.size()]
		var d := (b - a).normalized()
		if a.distance_to(b) >= min_len:
			neon(_v(a, y), _v(b, y), Vector3(d.y * sg, 0, -d.x * sg), col, rad, e, preset, p)
		p += a.distance_to(b) * 2.0

## Rectangular frame of lamps round a board centred at c.
func frame(c: Vector3, r: Vector3, n: Vector3, w: float, h: float, col: Color, preset := "chase", pitch := 0.4, rows := 1, e := 6.0) -> void:
	var up := Vector3.UP
	var a := c - r * w * 0.5 - up * h * 0.5
	var b := c + r * w * 0.5 - up * h * 0.5
	var d := c + r * w * 0.5 + up * h * 0.5
	var f := c - r * w * 0.5 + up * h * 0.5
	var p := run(a, b, n, col, preset, pitch, rows, e, 0.0)
	p = run(b, d, n, col, preset, pitch, rows, e, p)
	p = run(d, f, n, col, preset, pitch, rows, e, p)
	run(f, a, n, col, preset, pitch, rows, e, p)

## Exploding star: rays of lamps with the wave running outwards.
func burst(c: Vector3, r: Vector3, n: Vector3, r0: float, r1: float, rays: int, col: Color, col2: Color, pitch := 0.45, e := 7.0, preset := "burst") -> void:
	if lod == 2:
		rays = mini(rays, 10)
		glow(c + n, r1 * 0.30, col, 0.0, 0.5)
	var up := Vector3.UP
	for i in rays:
		var a := TAU * i / rays
		var d := r * cos(a) + up * sin(a)
		var l := r1 if i % 2 == 0 else lerpf(r0, r1, 0.66)
		run(c + d * r0, c + d * l, n, col if i % 2 == 0 else col2, preset, pitch, 1, e, r0 / pitch)
		if lod == 0:
			glow(c + d * l + n * 0.2, clampf(r1 * 0.04, 0.06, 0.35), col, 0.0, 0.7)

## Letters. kind "bulb": rows of lamps in the strokes; "neon": tube; "both": lamps with a tube outline beside them.
## c = middle of the baseline, r = reading direction, size = cap height.
func letters(t: String, c: Vector3, r: Vector3, n: Vector3, size: float, col: Color, kind := "bulb", e := 6.0, preset := "steady", stroke := 0.0, col2 := Color.BLACK) -> float:
	var w := text_width(t, size)
	if lod == 2:
		_bulb(c - r * w * 0.5 + Vector3.UP * size * 0.15, c + r * w * 0.5 + Vector3.UP * size * 0.15, c + r * w * 0.5 + Vector3.UP * size * 0.85, c - r * w * 0.5 + Vector3.UP * size * 0.85, n,
			[Vector3.DOWN, Vector3.DOWN, Vector3.UP, Vector3.UP], [Vector2(0, 0.25), Vector2(1, 0.25), Vector2(1, 0.25), Vector2(0, 0.25)], [0, 1, 1, 0], col, e * 0.45, preset, true, size * 0.35)
		return w
	if stroke <= 0.0:
		stroke = size * 0.13
	var o := c - r * w * 0.5
	var x := 0.0
	var pitch := stroke / 2.0 if size > 2.0 and lod == 0 else stroke
	var rows := 2 if size > 2.0 and lod == 0 else 1
	for ch in t:
		for s: PackedVector2Array in Font1.GLYPHS.get(ch, []):
			for i in s.size() - 1:
				if s[i].distance_squared_to(s[i + 1]) < 1e-5:
					continue
				var a := o + r * (x + s[i].x * size) + Vector3.UP * s[i].y * size
				var b := o + r * (x + s[i + 1].x * size) + Vector3.UP * s[i + 1].y * size
				if kind == "neon":
					neon(a, b, n, col, stroke * 0.5, e, preset, x * 2.0)
				else:
					var g := (b - a).normalized() * stroke * 0.35
					run(a - g, b + g, n, col, preset, pitch, rows, e, x / pitch)
					if kind == "both" and lod == 0:
						var q := (b - a).cross(n).normalized() * stroke * 0.72
						neon(a + q + n * 0.05, b + q + n * 0.05, n, col2, stroke * 0.12, 5.0)
						neon(a - q + n * 0.05, b - q + n * 0.05, n, col2, stroke * 0.12, 5.0)
		x += size * (Font1.width(ch) + 0.24)
	return w

static func text_width(t: String, size: float) -> float:
	var x := 0.0
	for ch in t:
		x += size * (Font1.width(ch) + 0.24)
	return x - size * 0.24

## Flowing neon handwriting, traced by NeonText. size = em in metres.
func script(t: String, c: Vector3, r: Vector3, n: Vector3, size: float, col: Color, rad := 0.0, e := 6.0, font := "script", preset := "steady") -> float:
	var tr := NeonText.trace(t, font)
	var w: float = tr.width * size
	if rad <= 0.0:
		rad = size * 0.030
	if lod == 2:
		light_strip(c + Vector3.UP * size * 0.3, r, n, w * 0.92, size * 0.42, col, e * 0.4)
		return w
	var o := c - r * w * 0.5
	for s: PackedVector2Array in tr.strokes:
		var q := rdp(s, 0.010 if lod == 0 else 0.03)
		for i in q.size() - 1:
			neon(o + r * q[i].x * size + Vector3.UP * q[i].y * size, o + r * q[i + 1].x * size + Vector3.UP * q[i + 1].y * size, n, col, rad, e, preset, q[i].x * size)
	return w

func light_strip(c: Vector3, r: Vector3, n: Vector3, w: float, h: float, col: Color, e: float) -> void:
	_bulb(c - r * w * 0.5 - Vector3.UP * h * 0.5, c + r * w * 0.5 - Vector3.UP * h * 0.5, c + r * w * 0.5 + Vector3.UP * h * 0.5, c - r * w * 0.5 + Vector3.UP * h * 0.5, n,
		[Vector3.DOWN, Vector3.DOWN, Vector3.UP, Vector3.UP], [Vector2(0, 0.25), Vector2(1, 0.25), Vector2(1, 0.25), Vector2(0, 0.25)], [0, 1, 1, 0], col, e, "steady", true, h * 0.5)

static func rdp(p: PackedVector2Array, tol: float) -> PackedVector2Array:
	if p.size() < 3:
		return p
	var a := p[0]
	var b := p[p.size() - 1]
	var best := 0.0
	var at := 0
	for i in range(1, p.size() - 1):
		var d := p[i].distance_to(Geometry2D.get_closest_point_to_segment(p[i], a, b))
		if d > best:
			best = d
			at = i
	if best < tol:
		return PackedVector2Array([a, b])
	var l := rdp(p.slice(0, at + 1), tol)
	l.append_array(rdp(p.slice(at), tol).slice(1))
	return l

## LED screen centred at c. channel 0..7 cycles through the pictures from there; 8 + n holds picture n.
func screen(c: Vector3, r: Vector3, n: Vector3, w: float, h: float, channel := 0, bright := 0.8, box_depth := 0.6, mirror := false) -> void:
	var s := surf("screen")
	var k := s.v.size()
	var up := Vector3.UP
	for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		s.v.append(xf * (c + r * q.x * w * 0.5 + up * q.y * h * 0.5))
		s.n.append(xf.basis * n)
		s.uv.append(Vector2(q.x * w * 0.5 * (-1.0 if mirror else 1.0), q.y * h * 0.5))
		s.uv2.append(Vector2(w, h) * 0.5)
		s.c.append(Color(channel / 16.0, bright, 0.12, 1.0))
	_quad_ix(s, k, r.cross(up).dot(n) > 0.0)
	if box_depth > 0.0 and lod < 2:
		box(c - n * (box_depth * 0.5 + 0.05), Vector3(w * 0.5 + 0.3, h * 0.5 + 0.3, box_depth * 0.5), Color(0.10, 0.10, 0.11, 0.0), Basis(r, up, r.cross(up)))

## Curved screen along an open path of plan points; the picture runs over the whole length.
func screen_path(p: PackedVector2Array, y0: float, y1: float, channel := 0, bright := 0.8, flip := false) -> void:
	var s := surf("screen")
	var l := 0.0
	for i in p.size() - 1:
		l += p[i].distance_to(p[i + 1])
	var x := -l * 0.5
	for i in p.size() - 1:
		var d := p[i + 1] - p[i]
		var n := Vector3(d.y, 0, -d.x).normalized() * (1.0 if flip else -1.0)
		var x1 := x + d.length()
		var k := s.v.size()
		for q: Array in [[p[i], y0, x], [p[i + 1], y0, x1], [p[i + 1], y1, x1], [p[i], y1, x]]:
			s.v.append(xf * _v(q[0], q[1]))
			s.n.append(xf.basis * n)
			s.uv.append(Vector2(q[2] * (-1.0 if flip else 1.0), q[1] - (y0 + y1) * 0.5))
			s.uv2.append(Vector2(l, y1 - y0) * 0.5)
			s.c.append(Color(channel / 16.0, bright, 0.0, 1.0))
		_quad_ix(s, k, _v(d, 0).cross(Vector3.UP).dot(n) > 0.0)
		x = x1

func glow(p: Vector3, radius: float, col: Color, blink := 0.0, e := 1.0) -> void:
	var s := surf("glow")
	var b := s.v.size()
	for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		s.v.append(xf * p)
		s.n.append(Vector3.UP)
		s.uv.append(c)
		s.uv2.append(Vector2(radius, blink))
		s.c.append(Color(col.r, col.g, col.b, e))
	s.i.append_array([b, b + 1, b + 2, b, b + 2, b + 3])

func beacon(p: Vector3, size := 1.4) -> void:
	glow(p, size, Color(1.0, 0.07, 0.03), 0.1 + 0.85 * fposmod(p.x * 0.37 + p.y * 0.071 + p.z * 0.13, 1.0))

## Vertical searchlight.
func beam(p: Vector3, half_w: float, h: float, col: Color, e: float) -> void:
	var s := surf("beam")
	for q in 8:
		var k := s.v.size()
		for c: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 1)]:
			var v := (q + c.y) / 8.0
			s.v.append(xf * (p + Vector3.UP * h * v))
			s.n.append(Vector3.UP)
			s.uv.append(Vector2(c.x, v))
			s.uv2.append(Vector2(half_w * (1.0 + v * 0.8), e))
			s.c.append(col)
		s.i.append_array([k, k + 1, k + 2, k, k + 2, k + 3])

## Light thrown on road, pavement and cars by a sign centred at c, w by h, facing n. Only in the near level.
func spill(c: Vector3, n: Vector3, w: float, h: float, col: Color, e := 5.0, reach := 0.0) -> void:
	var flat_n := Vector3(n.x, 0, n.z).normalized()
	lamps.append({"pos": xf * (c + flat_n * 4.0), "color": col, "energy": e, "range": maxf(reach, 30.0)})
	if lod > 0:
		return
	if reach <= 0.0:
		reach = clampf(c.y + maxf(w, h) * 0.8 + 12.0, 22.0, 90.0)
	var s := surf("spill")
	var k := s.v.size()
	var r := Vector3.UP.cross(flat_n).normalized()
	for j in 8:
		var off := r * (1.0 if j & 1 else -1.0) * (w * 0.5 + reach) + Vector3.UP * (1.0 if j & 2 else -1.0) * (h * 0.5 + reach) + flat_n * (reach if j & 4 else -1.0)
		s.v.append(xf * (c + off))
		s.n.append(xf.basis * flat_n)
		s.uv.append(Vector2(w, h) * 0.5)
		s.uv2.append(Vector2(reach, j))
		s.c.append(Color(col.r, col.g, col.b, clampf(e / 8.0, 0.0, 1.0)))
	for f: Array in [[0, 2, 3, 1], [4, 5, 7, 6], [0, 1, 5, 4], [2, 6, 7, 3], [0, 4, 6, 2], [1, 3, 7, 5]]:
		s.i.append_array([k + f[0], k + f[2], k + f[1], k + f[0], k + f[3], k + f[2]])

func jet(p: Vector3, lean: Vector3, s01: float, kind: int) -> void:
	var s := surf("fountain")
	var n := pick(3, 2, 1)
	for q in n:
		var k := s.v.size()
		for c: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 1)]:
			s.v.append(xf * p)
			s.n.append(xf.basis * lean)
			s.uv.append(Vector2(c.x, (q + c.y) / n))
			s.uv2.append(Vector2(s01, kind))
			s.c.append(Color.WHITE)
		s.i.append_array([k, k + 1, k + 2, k, k + 2, k + 3])

func water(r: PackedVector2Array, y: float) -> void: cap(r, y, Color(1, 1, 1, 1), true, "water")

# ------------------------------------------------------------- shared building parts
## Casino podium: street wall, cornice, lamps on the edge. Real outlines are noisy, so short edges carry no lamps.
func podium(r: PackedVector2Array, h: float, col: Color, st := "shop", lamp := WARM, preset := "wave") -> void:
	tint = Color(col.r * 1.35, col.g * 1.35, col.b * 1.35)
	mass(st, r, -1.5, h)
	tint = Color.WHITE
	if lod < 2:
		band(r, h - 1.0, 1.4, 0.5, Color(col.r, col.g, col.b, 0.25))
	outline(r, h - 0.3, lamp, preset, 0.8, 1, 5.0, 0.75, 6.0)

## Freestanding pylon: two legs, boards from the top down. boards: [kind, w, h, args...].
func legs(x: float, z: float, h: float, w: float, col: Color) -> void:
	prism("solid", rect(w * 0.5, w * 0.5, Vector2(x, z)), -1.5, h, col, col)

## Two-sided helper: calls f(right, normal) for the +z and -z faces of a sign.
func both(f: Callable) -> void:
	f.call(Vector3.RIGHT, Vector3.BACK)
	f.call(Vector3.LEFT, Vector3.FORWARD)

## Longest wall of a ring that faces dir: {c, r, n, w}. For crown signs.
static func front(r: PackedVector2Array, dir: Vector2) -> Dictionary:
	var sg := signf(area(r))
	var best := {}
	var top := 0.0
	for i in r.size():
		var a := r[i]
		var b := r[(i + 1) % r.size()]
		var d := (b - a).normalized()
		var n := Vector2(d.y, -d.x) * sg
		var q := a.distance_to(b) * maxf(n.dot(dir), 0.0)
		if n.dot(dir) > 0.5 and q > top:
			top = q
			best = {"c": (a + b) * 0.5, "n": Vector3(n.x, 0, n.y), "r": Vector3.UP.cross(Vector3(n.x, 0, n.y)), "w": a.distance_to(b)}
	return best

## Handwriting or capitals across the top of a tower face.
func crown(ring: PackedVector2Array, dir: Vector2, y: float, t: String, size: float, col: Color, cursive := true, e := 7.0) -> void:
	var f := front(ring, dir)
	if f.is_empty():
		return
	var c := _v(f.c, y) + (f.n as Vector3) * 0.9
	if lod == 2:
		for q: float in [-0.25, 0.0, 0.25]:
			glow(c + (f.r as Vector3) * q * f.w * 0.7 + (f.n as Vector3) * 2.0, size * 0.20, col, 0.0, 0.8)
	if cursive:
		size = minf(size, f.w * 0.92 / maxf(NeonText.trace(t, "script").width, 0.1))
		script(t, c, f.r, f.n, size, col, size * 0.032, e)
	else:
		size = minf(size, f.w * 0.92 / text_width(t, 1.0))
		letters(t, c, f.r, f.n, size, col, "neon", e, "steady", size * 0.12)

## Roof plane that tilts: heights follow a gradient from the ring's middle.
func slant(st: String, r: PackedVector2Array, y0: float, h: float, grad: Vector2, roof_wall := true) -> void:
	style = st
	up_base = maxf(y0, 0.0)
	var c := centre(r)
	var sg := signf(area(r))
	var top := PackedVector3Array()
	for p in r:
		top.append(_v(p, maxf(h + (p - c).dot(grad), y0 + 1.0)))
	for i in r.size():
		var j := (i + 1) % r.size()
		var d := (r[j] - r[i]).normalized()
		var n := Vector3(d.y * sg, 0, -d.x * sg)
		var l := r[i].distance_to(r[j])
		if l > 0.05:
			quad("wall", [_v(r[i], y0), _v(r[j], y0), top[j], top[i]], [n, n, n, n], [Vector2(0, y0), Vector2(l, y0), Vector2(l, top[j].y), Vector2(0, top[i].y)], _wall_col())
			if y0 < 2.0:
				solids.append_array([xf * _v(r[i], y0), xf * _v(r[j], y0), xf * top[j], xf * _v(r[i], y0), xf * top[j], xf * top[i]])
	var idx := Geometry2D.triangulate_polygon(r)
	for t in range(0, idx.size(), 3):
		flat("wall" if roof_wall else "solid", top[idx[t]], top[idx[t + 1]], top[idx[t + 2]], top[idx[t + 2]], Vector3.UP, Color(0.7, 0.7, 0.72, 0.05))

## Tower with cornice bands, a crown setback and roof lamps. The plain recipe that most hotels start from.
func tower(st: String, r: PackedVector2Array, y0: float, h: float, trim: Color, bands: Array = [], parapet := 4.0) -> void:
	mass(st, r, y0, h - parapet, maxf(y0, 0.0))
	for b: float in bands:
		band(r, b, 1.6, 0.6, trim)
	band(r, h - parapet - 0.6, 1.2, 0.9, trim)
	var g := grow(r, -1.2)
	prism("solid", g, h - parapet, h, Color(trim.r, trim.g, trim.b, trim.a * 0.6))
	var c := centre(r)
	if lod < 2:
		box(_v(c, h + 1.5), Vector3(5, 1.6, 5), Color(0.4, 0.39, 0.38, 0.0))
	beacon(_v(c, h + 3.6))

## LED band along every podium edge that faces dir. Pictures run on from edge to edge.
func ribbon(r: PackedVector2Array, dir: Vector2, y0: float, y1: float, channel: int, bright := 0.75, min_len := 9.0) -> void:
	var g := grow(r, 0.95)
	var sg := signf(area(r))
	var lit := []
	for i in r.size():
		var a := g[i]
		var b := g[(i + 1) % g.size()]
		var d := (b - a).normalized()
		var n := Vector2(d.y, -d.x) * sg
		var l := a.distance_to(b)
		if n.dot(dir) < 0.45 or l < min_len:
			continue
		var n3 := Vector3(n.x, 0, n.y)
		screen(_v((a + b) * 0.5, (y0 + y1) * 0.5), Vector3.UP.cross(n3), n3, l, y1 - y0, channel, bright, 0.0)
		lit.append([l, _v((a + b) * 0.5, (y0 + y1) * 0.5), n3])
	lit.sort_custom(func(p: Array, q: Array) -> bool: return p[0] > q[0])
	for q: Array in lit.slice(0, 2): # The two longest runs light the street.
		spill(q[1], q[2], q[0], y1 - y0, Color(0.95, 0.72, 0.62), 5.0, 42.0)

## Drive-in canopy: columns, a ceiling full of lamps, lamp edge. o = middle of the wall side at street level, n = out.
func canopy(o: Vector3, n: Vector3, w: float, depth: float, h: float, col: Color, lamp: Color, name := "", lamp2 := GOLD) -> void:
	var keep := xf
	xf = keep * Transform3D(Basis(Vector3.UP.cross(n), Vector3.UP, n), o)
	box(Vector3(0, h + 0.9, depth * 0.5), Vector3(w * 0.5, 0.9, depth * 0.5), col)
	var nu := roundf(w / 0.5)
	var nv := roundf(depth / 0.5)
	_bulb(Vector3(-w * 0.5, h - 0.04, 0), Vector3(w * 0.5, h - 0.04, 0), Vector3(w * 0.5, h - 0.04, depth), Vector3(-w * 0.5, h - 0.04, depth), Vector3.DOWN, [],
		[Vector2(0, 0), Vector2(nu, 0), Vector2(nu, nv), Vector2(0, nv)], [0, nu, nu + nv, nv], lamp, 5.0, "ripple", false, 0.0)
	for q: Array in [[Vector3(-w * 0.5, h + 0.9, depth + 0.1), Vector3(w * 0.5, h + 0.9, depth + 0.1), Vector3.BACK], [Vector3(-w * 0.5 - 0.1, h + 0.9, 0), Vector3(-w * 0.5 - 0.1, h + 0.9, depth), Vector3.LEFT], [Vector3(w * 0.5 + 0.1, h + 0.9, depth), Vector3(w * 0.5 + 0.1, h + 0.9, 0), Vector3.RIGHT]]:
		run(q[0], q[1], q[2], lamp2, "chase", 0.45, 3, 7.0)
	if lod < 2:
		for x: float in [-0.44, 0.44]:
			column(Vector2(x * w, depth - 1.2), -0.5, h, 0.5, Color(0.8, 0.74, 0.64, 0.4))
	if name != "":
		var s := minf(2.6, w * 0.8 / text_width(name, 1.0))
		letters(name, Vector3(0, h + 2.3, depth * 0.96), Vector3.RIGHT, Vector3.BACK, s, lamp2, "both", 8.0, "steady", s * 0.16, lamp)
	spill(Vector3(0, h, depth), Vector3.BACK, w, 4.0, lamp, 6.0, 34.0)
	xf = keep
