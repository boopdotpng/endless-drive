extends RefCounted
## Accumulates four merged surfaces and knows how to ray-project flat shapes onto the body.
enum { PAINT, TRIM, GLASS, LIGHT, SKIP = -1 }
enum { FRONT, REAR, SIDE, TOP }

var col := Color(0.012, 0.012, 0.014)
var rough := 0.5
var metal := 0.0
var cabin := 0.0           ## 1 = interior surface, lit by the cabin glow.
var flag := 0.0            ## 1 = moves with the pop-up headlights.

var verts: Array[PackedVector3Array] = []
var norms: Array[PackedVector3Array] = []
var cols: Array[PackedColorArray] = []
var uvs: Array[PackedVector2Array] = []
var uv2s: Array[PackedVector2Array] = []
var idx: Array[PackedInt32Array] = []

## Triangles of the painted shell, right half only, for projection.
var _tv := PackedVector3Array()
var _tn := PackedVector3Array()
var _bins: Array[Dictionary] = [{}, {}, {}, {}]
const BIN := 0.06

func _init() -> void:
	for i in 4:
		verts.append(PackedVector3Array())
		norms.append(PackedVector3Array())
		cols.append(PackedColorArray())
		uvs.append(PackedVector2Array())
		uv2s.append(PackedVector2Array())
		idx.append(PackedInt32Array())

func style(c: Color, r := 0.5, m := 0.0) -> void:
	col = c
	rough = r
	metal = m

func vert(s: int, p: Vector3, n: Vector3) -> int:
	verts[s].append(p)
	norms[s].append(n)
	cols[s].append(col)
	uvs[s].append(Vector2(flag, cabin))
	uv2s[s].append(Vector2(rough, metal))
	return verts[s].size() - 1

func tri(s: int, a: int, b: int, c: int) -> void:
	idx[s].append(a)
	idx[s].append(b)
	idx[s].append(c)

func commit(xf: Transform3D, mats: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for s in 4:
		if idx[s].is_empty():
			continue
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = xf * verts[s]
		a[Mesh.ARRAY_NORMAL] = norms[s]
		a[Mesh.ARRAY_COLOR] = cols[s]
		a[Mesh.ARRAY_TEX_UV] = uvs[s]
		a[Mesh.ARRAY_TEX_UV2] = uv2s[s]
		a[Mesh.ARRAY_INDEX] = idx[s]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mats[s])
	return mesh

func tri_count() -> int:
	var n := 0
	for s in 4:
		n += idx[s].size() / 3
	return n

## Smooth grid of nu * nv points (row major, v outer). Orientation comes from a point inside.
## cell(i, j) -> surface id. center_seam: normals on column i == nu-1 get x = 0.
func grid(p: PackedVector3Array, nu: int, nv: int, inside: Vector3, cells: PackedInt32Array, mirror := true, record := false, seam := false) -> PackedVector3Array:
	var n := PackedVector3Array()
	n.resize(nu * nv)
	var vote := 0.0
	for j in nv - 1:
		for i in nu - 1:
			var k := j * nu + i
			var c := (p[k + nu + 1] - p[k]).cross(p[k + nu] - p[k + 1])
			n[k] += c
			n[k + 1] += c
			n[k + nu] += c
			n[k + nu + 1] += c
			vote += c.dot(p[k] - inside)
	var sgn := 1.0 if vote > 0.0 else -1.0
	for k in nu * nv:
		var m := n[k] * sgn
		if seam and k % nu == nu - 1:
			m.x = 0.0
		n[k] = m.normalized()
	for side in (2 if mirror else 1):
		var fx := Vector3(-1, 1, 1) if side == 1 else Vector3.ONE
		for s in 4:
			var used := false
			var remap := PackedInt32Array()
			for j in nv - 1:
				for i in nu - 1:
					if cells[j * (nu - 1) + i] != s:
						continue
					if not used:
						used = true
						remap.resize(nu * nv)
						remap.fill(-1)
					var q := j * nu + i
					var c4: Array[int] = [q, q + 1, q + nu + 1, q + nu]
					for h in 4:
						if remap[c4[h]] < 0:
							remap[c4[h]] = vert(s, p[c4[h]] * fx, n[c4[h]] * fx)
					# Cross (c-a)x(d-b) pointed along sgn; Godot fronts are clockwise.
					var ccw := (sgn > 0.0) != (side == 1)
					var a := remap[c4[0]]
					var b := remap[c4[1]]
					var c := remap[c4[2]]
					var d := remap[c4[3]]
					if ccw:
						tri(s, a, c, b)
						tri(s, a, d, c)
					else:
						tri(s, a, b, c)
						tri(s, a, c, d)
	if record:
		for j in nv - 1:
			for i in nu - 1:
				if cells[j * (nu - 1) + i] != PAINT:
					continue
				var q := j * nu + i
				_rec(p, n, q, q + 1, q + nu + 1)
				_rec(p, n, q, q + nu + 1, q + nu)
	return n

func fill_cells(nu: int, nv: int, s: int) -> PackedInt32Array:
	var c := PackedInt32Array()
	c.resize((nu - 1) * (nv - 1))
	c.fill(s)
	return c

func _uvw(view: int, p: Vector3) -> Vector3:
	match view:
		FRONT: return Vector3(p.x, p.y, -p.z)
		REAR: return Vector3(p.x, p.y, p.z)
		SIDE: return Vector3(p.z, p.y, p.x)
	return Vector3(p.x, p.z, p.y)

func _rec(p: PackedVector3Array, n: PackedVector3Array, a: int, b: int, c: int) -> void:
	var t := _tv.size()
	_tv.append(p[a]); _tv.append(p[b]); _tv.append(p[c])
	_tn.append(n[a]); _tn.append(n[b]); _tn.append(n[c])
	var m := (n[a] + n[b] + n[c]) / 3.0
	for view in 4:
		if _uvw(view, m).z < 0.03:
			continue
		var q0 := _uvw(view, p[a])
		var q1 := _uvw(view, p[b])
		var q2 := _uvw(view, p[c])
		var x0 := floori(minf(q0.x, minf(q1.x, q2.x)) / BIN)
		var x1 := floori(maxf(q0.x, maxf(q1.x, q2.x)) / BIN)
		var y0 := floori(minf(q0.y, minf(q1.y, q2.y)) / BIN)
		var y1 := floori(maxf(q0.y, maxf(q1.y, q2.y)) / BIN)
		for y in range(y0, y1 + 1):
			for x in range(x0, x1 + 1):
				var key := (x + 500) * 1000 + y + 500
				if not _bins[view].has(key):
					_bins[view][key] = PackedInt32Array()
				_bins[view][key].append(t)

var hit_p: Vector3
var hit_n: Vector3
## Projects (a, b) of a view onto the shell. Off-silhouette points snap to the nearest shell point.
func project(view: int, a: float, b: float) -> bool:
	if view != SIDE and a < 0.0:
		var ok := _project(view, -a, b)
		hit_p.x = -hit_p.x
		hit_n.x = -hit_n.x
		return ok
	return _project(view, a, b)

func _project(view: int, a: float, b: float) -> bool:
	var bx := floori(a / BIN)
	var by := floori(b / BIN)
	var best := -1e9
	var pt := Vector2(a, b)
	var list: PackedInt32Array = _bins[view].get((bx + 500) * 1000 + by + 500, PackedInt32Array())
	for t in list:
		var p0 := _uvw(view, _tv[t])
		var p1 := _uvw(view, _tv[t + 1])
		var p2 := _uvw(view, _tv[t + 2])
		var d := (p1.y - p2.y) * (p0.x - p2.x) + (p2.x - p1.x) * (p0.y - p2.y)
		if absf(d) < 1e-9:
			continue
		var w0 := ((p1.y - p2.y) * (a - p2.x) + (p2.x - p1.x) * (b - p2.y)) / d
		var w1 := ((p2.y - p0.y) * (a - p2.x) + (p0.x - p2.x) * (b - p2.y)) / d
		var w2 := 1.0 - w0 - w1
		if w0 < -0.002 or w1 < -0.002 or w2 < -0.002:
			continue
		var z := w0 * p0.z + w1 * p1.z + w2 * p2.z
		if z > best:
			best = z
			hit_p = _tv[t] * w0 + _tv[t + 1] * w1 + _tv[t + 2] * w2
			hit_n = (_tn[t] * w0 + _tn[t + 1] * w1 + _tn[t + 2] * w2).normalized()
	if best > -1e8:
		return true
	var near := 1e9
	for r in range(1, 5):
		for y in range(by - r, by + r + 1):
			for x in range(bx - r, bx + r + 1):
				for t in _bins[view].get((x + 500) * 1000 + y + 500, PackedInt32Array()):
					var q := _uvw(view, _tv[t])
					var dd := pt.distance_squared_to(Vector2(q.x, q.y))
					if dd < near:
						near = dd
						hit_p = _tv[t]
						hit_n = _tn[t]
		if near < 1e8:
			return false
	hit_p = Vector3(a, b, 0)
	hit_n = Vector3.UP
	return false

static func round_poly(pts: PackedVector2Array, r: float, step := 0.03) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := pts.size()
	for i in n:
		var c := pts[i]
		var d0 := pts[(i + n - 1) % n] - c
		var d1 := pts[(i + 1) % n] - c
		var a := c + d0.normalized() * minf(r, d0.length() * 0.45)
		var b := c + d1.normalized() * minf(r, d1.length() * 0.45)
		var last := pts[(i + 1) % n]
		var d2 := pts[(i + 2) % n] - last
		var e := last - d1.normalized() * minf(r, d1.length() * 0.45)
		if r > 0.001:
			for k in 5:
				var t := k / 4.0
				out.append(a.lerp(c, t).lerp(c.lerp(b, t), t))
		else:
			out.append(c)
		var m := int(b.distance_to(e) / step)
		for k in range(1, m + 1):
			out.append(b.lerp(e, float(k) / (m + 1)))
	return out

static func circle(c: Vector2, r: Vector2, n := 20) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n:
		out.append(c + Vector2(cos(i * TAU / n), sin(i * TAU / n)) * r)
	return out

## Fills an outline laid on the shell in vertical slices, fine enough to follow its curvature.
## Each slice must be a single span. dish > 0 tilts edge normals inward (reads as a recess).
func patch(s: int, view: int, outline: PackedVector2Array, off := 0.004, dish := 0.0, mirror := true) -> void:
	var n := outline.size()
	var raw: Array[float] = []
	for q in outline:
		raw.append(q.x)
	raw.sort()
	var xs: Array[float] = []
	for x in raw:
		if xs.is_empty():
			xs.append(x)
			continue
		var d := x - xs[xs.size() - 1]
		if d < 0.003 and x < raw[n - 1]:
			continue
		var m := ceili(d / 0.034)
		var x0 := xs[xs.size() - 1]
		for k in m:
			xs.append(lerpf(x0, x, float(k + 1) / m))
	var spans := PackedVector2Array()
	var tall := 0.0
	for x in xs:
		var c := clampf(x, raw[0] + 0.0004, raw[n - 1] - 0.0004)
		var lo := 1e9
		var hi := -1e9
		for i in n:
			var p := outline[i]
			var q := outline[(i + 1) % n]
			if (p.x <= c) == (q.x <= c):
				continue
			var y := lerpf(p.y, q.y, (c - p.x) / (q.x - p.x))
			lo = minf(lo, y)
			hi = maxf(hi, y)
		if lo > hi:
			lo = outline[0].y
			hi = lo
		spans.append(Vector2(lo, hi))
		tall = maxf(tall, hi - lo)
	var vs: Array[float] = [0.0]
	var rows := maxi(1, ceili(tall / 0.045))
	if dish > 0.0:
		vs.append(0.14 / rows)
	for r in range(1, rows):
		vs.append(float(r) / rows)
	if dish > 0.0:
		vs.append(1.0 - 0.14 / rows)
	vs.append(1.0)
	var nv := vs.size()
	var pts := PackedVector3Array()
	var nrm := PackedVector3Array()
	var tris := PackedInt32Array()
	for i in xs.size():
		for j in nv:
			var ok := project(view, xs[i], lerpf(spans[i].x, spans[i].y, vs[j]))
			pts.append(hit_p + hit_n * (off if ok else off * 0.3))
			var m := hit_n
			if dish > 0.0:
				var u := Vector2(dish if i == 0 else (-dish if i == xs.size() - 1 else 0.0), dish if j == 0 else (-dish if j == nv - 1 else 0.0))
				match view:
					SIDE: m += Vector3(0, u.y, u.x)
					TOP: m += Vector3(u.x, 0, u.y)
					_: m += Vector3(u.x, u.y, 0)
			nrm.append(m.normalized())
			if i > 0 and j > 0:
				var h := i * nv + j
				tris.append_array([h - nv - 1, h - 1, h, h - nv - 1, h, h - nv])
	soup(s, pts, nrm, tris, mirror)

## Thin line on the shell.
func stroke(s: int, view: int, line: PackedVector2Array, width := 0.006, off := 0.0015, mirror := true) -> void:
	var fine := PackedVector2Array()
	for i in line.size() - 1:
		var m := maxi(1, int(line[i].distance_to(line[i + 1]) / 0.04))
		for k in m:
			fine.append(line[i].lerp(line[i + 1], float(k) / m))
	fine.append(line[line.size() - 1])
	var pts := PackedVector3Array()
	var nrm := PackedVector3Array()
	var tris := PackedInt32Array()
	for i in fine.size():
		var d := (fine[mini(i + 1, fine.size() - 1)] - fine[maxi(i - 1, 0)]).normalized().orthogonal() * width * 0.5
		for k: float in [-1.0, 1.0]:
			project(view, fine[i].x + d.x * k, fine[i].y + d.y * k)
			pts.append(hit_p + hit_n * off)
			nrm.append(hit_n)
		if i > 0:
			var q := i * 2
			tris.append_array([q - 2, q - 1, q + 1, q - 2, q + 1, q])
	soup(s, pts, nrm, tris, mirror)

## Triangles with given normals; winding is fixed per triangle.
func soup(s: int, pts: PackedVector3Array, nrm: PackedVector3Array, tris: PackedInt32Array, mirror := true) -> void:
	for side in (2 if mirror else 1):
		var fx := Vector3(-1, 1, 1) if side == 1 else Vector3.ONE
		var base := verts[s].size()
		for i in pts.size():
			vert(s, pts[i] * fx, nrm[i] * fx)
		for t in range(0, tris.size(), 3):
			var a := tris[t]
			var b := tris[t + 1]
			var c := tris[t + 2]
			var g := (pts[c] - pts[a]).cross(pts[b] - pts[a])
			if (g.dot(nrm[a] + nrm[b] + nrm[c]) < 0.0) != (side == 1):
				tri(s, base + a, base + c, base + b)
			else:
				tri(s, base + a, base + b, base + c)

## Rounded box: superellipsoid. e near 0.25 is boxy, 1 is an ellipsoid.
func blob(s: int, c: Vector3, r: Vector3, e := 0.4, mirror := true, basis := Basis.IDENTITY, nu := 14, nv := 9) -> void:
	var p := PackedVector3Array()
	for j in nv:
		var v := lerpf(-PI / 2, PI / 2, float(j) / (nv - 1))
		var cv := pow(maxf(cos(v), 0.0), e)
		var sv := signf(sin(v)) * pow(absf(sin(v)), e)
		for i in nu:
			var u := TAU * i / (nu - 1)
			var cu := signf(cos(u)) * pow(absf(cos(u)), e)
			var su := signf(sin(u)) * pow(absf(sin(u)), e)
			p.append(c + basis * (Vector3(cu * cv, sv, su * cv) * r))
	grid(p, nu, nv, c, fill_cells(nu, nv, s), mirror)

## Flat shaded convex hexahedron from 8 corners (bottom 0-3, top 4-7, same order).
func hexa(s: int, q: Array[Vector3], mirror := true) -> void:
	var c := Vector3.ZERO
	for v in q:
		c += v / 8.0
	for f: Array in [[0, 1, 2, 3], [4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]]:
		var a := q[f[0]]
		var n := (q[f[2]] - a).cross(q[f[3]] - q[f[1]]).normalized()
		if n.dot((a + q[f[2]]) * 0.5 - c) < 0.0:
			n = -n
		soup(s, PackedVector3Array([a, q[f[1]], q[f[2]], q[f[3]]]), PackedVector3Array([n, n, n, n]), PackedInt32Array([0, 1, 2, 0, 2, 3]), mirror)

func box(s: int, c: Vector3, h: Vector3, mirror := false, basis := Basis.IDENTITY) -> void:
	var q: Array[Vector3] = []
	for y: float in [-1.0, 1.0]:
		for v: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			q.append(c + basis * (Vector3(v.x, y, v.y) * h))
	hexa(s, q, mirror)

## Sweeps a closed 2D section (a along side, b along up) down a path.
func sweep(s: int, path: PackedVector3Array, sect: PackedVector2Array, side: Vector3, mirror := false, scales := PackedFloat32Array()) -> void:
	var nu := sect.size() + 1
	var p := PackedVector3Array()
	for i in path.size():
		var d := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var up := d.cross(side).normalized()
		var k := scales[i] if scales.size() > i else 1.0
		for u in nu:
			var q := sect[u % sect.size()] * k
			p.append(path[i] + side * q.x + up * q.y)
	# Orient per ring centre, not the path centroid: build normals from the first ring.
	var ref := path[0] - (path[1] - path[0]) * 0.001
	var a := p[0]
	var b := p[1]
	var c := p[nu]
	var g := (b - a).cross(c - a)
	var out := ((a + b) * 0.5 - ref)
	_grid_oriented(p, nu, path.size(), s, mirror, g.dot(out) > 0.0)
	for e: int in [0, path.size() - 1]:
		var pts := PackedVector3Array()
		var nn := PackedVector3Array()
		var dir := (path[0] - path[1]).normalized() if e == 0 else (path[e] - path[e - 1]).normalized()
		for u in nu - 1:
			pts.append(p[e * nu + u])
			nn.append(dir)
		pts.append(path[e])
		nn.append(dir)
		var t := PackedInt32Array()
		for u in nu - 1:
			t.append_array([u, (u + 1) % (nu - 1), nu - 1])
		soup(s, pts, nn, t, mirror)

func _grid_oriented(p: PackedVector3Array, nu: int, nv: int, s: int, mirror: bool, pos: bool) -> void:
	var n := PackedVector3Array()
	n.resize(p.size())
	for j in nv - 1:
		for i in nu - 1:
			var k := j * nu + i
			var c := (p[k + nu + 1] - p[k]).cross(p[k + nu] - p[k + 1]) * (1.0 if pos else -1.0)
			for h: int in [k, k + 1, k + nu, k + nu + 1]:
				n[h] += c
	for j in nv:
		var e := n[j * nu] + n[j * nu + nu - 1]
		n[j * nu] = e
		n[j * nu + nu - 1] = e
	for k in n.size():
		n[k] = n[k].normalized()
	var t := PackedInt32Array()
	for j in nv - 1:
		for i in nu - 1:
			var k := j * nu + i
			t.append_array([k, k + 1, k + nu + 1, k, k + nu + 1, k + nu])
	soup(s, p, n, t, mirror)

## Tube between points.
func tube(s: int, a: Vector3, b: Vector3, r: float, mirror := true, n := 10) -> void:
	var side := Vector3.RIGHT if absf((b - a).normalized().x) < 0.8 else Vector3.UP
	sweep(s, PackedVector3Array([a, b]), circle(Vector2.ZERO, Vector2(r, r), n), side, mirror)
