extends RefCounted
## Thread-safe procedural mesh builder for Hong Kong landmarks and overhanging neon street signs.
## Model frame: metres, y = 0 at street/ground level, -Z is the heading direction, +X is right.
const Glyphs := preload("res://src/landmarks/nyc/lm_font.gd")
const Styles := preload("res://src/landmarks/hong_kong/hk_styles.gd")

class Surf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var c := PackedColorArray()
	var i := PackedInt32Array()

var lod := 0
var xf := Transform3D.IDENTITY
var tint := Color(0.76, 0.80, 0.86)
var flood := Vector2.ZERO
var seed := 0.5
var ao := Vector2.ONE
var drop := 0.0
var opts := {}
var body := Surf.new()
var glow := Surf.new()
var points := Surf.new()
var lattice := Surf.new()
var pools := Surf.new()
var _ix := {}

func style(s: String) -> float:
	if not _ix.has(s):
		_ix[s] = Styles.index(s)
		assert(_ix[s] >= 0, "HkMesh: unknown style " + s)
	return _ix[s]

func arrays() -> Dictionary:
	var out := {}
	for k: String in ["body", "glow", "points", "lattice", "pools"]:
		var f: Surf = get(k)
		if f.i.is_empty():
			continue
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = f.v
		a[Mesh.ARRAY_NORMAL] = f.n
		a[Mesh.ARRAY_TEX_UV] = f.uv
		a[Mesh.ARRAY_TEX_UV2] = f.uv2
		a[Mesh.ARRAY_COLOR] = f.c
		a[Mesh.ARRAY_INDEX] = f.i
		out[k] = a
	return out

func quad(f: Surf, a: Vector3, b: Vector3, c: Vector3, d: Vector3, nn: Array, t: Array, t2: Array, col: Color, cols := []) -> void:
	var k := f.v.size()
	f.v.append_array([xf * a, xf * b, xf * c, xf * d])
	for j in 4:
		f.n.append((xf.basis * (nn[j] if nn.size() == 4 else nn[0])).normalized())
		f.uv.append(t[j] if t.size() == 4 else t[0])
		f.uv2.append(t2[j] if t2.size() == 4 else t2[0])
		f.c.append(cols[j] if cols.size() == 4 else col)
	var g := (b - a).cross(c - a)
	if g.length_squared() < 1e-9:
		g = (c - a).cross(d - a)
	var nm: Vector3 = nn[0] if nn.size() == 1 else nn[0] + nn[1] + nn[2] + nn[3]
	if g.dot(nm) > 0.0:
		f.i.append_array([k, k + 2, k + 1, k, k + 3, k + 2])
	else:
		f.i.append_array([k, k + 1, k + 2, k, k + 2, k + 3])

func tri(f: Surf, a: Vector3, b: Vector3, c: Vector3, n: Vector3, t: Array, t2: Array, col: Color) -> void:
	var k := f.v.size()
	f.v.append_array([xf * a, xf * b, xf * c])
	var wn := (xf.basis * n).normalized()
	for j in 3:
		f.n.append(wn)
		f.uv.append(t[j])
		f.uv2.append(t2[j])
		f.c.append(col)
	var g := (b - a).cross(c - a)
	if g.dot(n) > 0.0:
		f.i.append_array([k, k + 2, k + 1])
	else:
		f.i.append_array([k, k + 1, k + 2])

func _col() -> Color: return Color(tint.r, tint.g, tint.b, seed)

func _shade(k: float) -> Color:
	return Color(tint.r * lerpf(0.45, 1.0, k), tint.g * lerpf(0.43, 1.0, k), tint.b * lerpf(0.54, 1.0, k), seed)

func bq(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, s: String) -> void:
	var u := b - a
	u.y = 0.0
	u = u.normalized() if u.length_squared() > 1e-6 else (Vector3.RIGHT if absf(n.x) < 0.7 else Vector3.BACK)
	var st := style(s)
	var t := []
	var t2 := []
	var up := absf(n.y) > 0.7
	var cs := []
	for p: Vector3 in [a, b, c, d]:
		if ao != Vector2.ONE:
			cs.append(_shade(ao.x if p.y <= (minf(a.y, c.y) + maxf(a.y, c.y)) * 0.5 else ao.y))
		t.append(Vector2(p.x, p.z) if up else Vector2(p.dot(u), p.y))
		t2.append(Vector2(st, flood.x if p.y <= minf(a.y, c.y) + 0.01 else flood.y))
	quad(body, a, b, c, d, [n], t, t2, _col(), cs)

func btri(a: Vector3, b: Vector3, c: Vector3, n: Vector3, s: String) -> void:
	var u := b - a
	u.y = 0.0
	u = u.normalized() if u.length_squared() > 1e-6 else Vector3.RIGHT
	var st := style(s)
	var up := absf(n.y) > 0.65
	var t := []
	var t2 := []
	var y_lo := minf(a.y, minf(b.y, c.y))
	for p: Vector3 in [a, b, c]:
		t.append(Vector2(p.x, p.z) if up else Vector2(p.dot(u), p.y))
		t2.append(Vector2(st, flood.x if p.y <= y_lo + 0.05 else flood.y))
	tri(body, a, b, c, n, t, t2, _col())

func wall(a: Vector2, b: Vector2, y0: float, y1: float, n: Vector2, s: String) -> void:
	var l := a.distance_to(b)
	if l < 0.02 or y1 <= y0:
		return
	var bay := Styles.bay(s)
	var bays := maxf(roundf(l / bay), 1.0)
	var u := bays * bay
	var st := style(s)
	quad(body, Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y), [Vector3(n.x, 0, n.y)],
		[Vector2(0, y0), Vector2(u, y0), Vector2(u, y1), Vector2(0, y1)],
		[Vector2(st, flood.x), Vector2(st, flood.x), Vector2(st, flood.y), Vector2(st, flood.y)], _col(),
		[] if ao == Vector2.ONE else [_shade(ao.x), _shade(ao.x), _shade(ao.y), _shade(ao.y)])

static func ccw_signed(p: PackedVector2Array) -> float:
	var s := 0.0
	for i in p.size():
		s += p[i].cross(p[(i + 1) % p.size()])
	return s

static func out_normal(p: PackedVector2Array, i: int) -> Vector2:
	var d := p[(i + 1) % p.size()] - p[i]
	var n := Vector2(d.y, -d.x).normalized()
	return n if ccw_signed(p) > 0.0 else -n

func cap(p: PackedVector2Array, y: float, s := "roof", up := true) -> void:
	var t := Geometry2D.triangulate_polygon(p)
	var st := style(s)
	var k := body.v.size()
	var n := Vector3.UP if up else Vector3.DOWN
	for q in p:
		body.v.append(xf * Vector3(q.x, y, q.y))
		body.n.append(xf.basis * n)
		body.uv.append(q)
		body.uv2.append(Vector2(st, flood.y))
		body.c.append(_col())
	for j in range(0, t.size(), 3):
		var a := p[t[j]]
		var cr := (p[t[j + 1]] - a).cross(p[t[j + 2]] - a)
		if (cr > 0.0) == up:
			body.i.append_array([k + t[j], k + t[j + 1], k + t[j + 2]])
		else:
			body.i.append_array([k + t[j], k + t[j + 2], k + t[j + 1]])

func prism(p: PackedVector2Array, y0: float, y1: float, s: Variant, roof := "roof", under := false) -> void:
	for i in p.size():
		wall(p[i], p[(i + 1) % p.size()], y0, y1, out_normal(p, i), s if s is String else s[i % s.size()])
	if roof != "":
		var keep := tint
		if roof == "roof":
			tint = Color(0.20, 0.21, 0.23)
		cap(p, y1, roof)
		tint = keep
	if under:
		cap(p, y0, "stone", false)

static func rect(w: float, d: float, cx := 0.0, cz := 0.0) -> PackedVector2Array:
	return PackedVector2Array([Vector2(cx - w / 2, cz - d / 2), Vector2(cx + w / 2, cz - d / 2), Vector2(cx + w / 2, cz + d / 2), Vector2(cx - w / 2, cz + d / 2)])

static func chamfer_rect(w: float, d: float, ch: float, cx := 0.0, cz := 0.0) -> PackedVector2Array:
	var hx := w * 0.5
	var hz := d * 0.5
	var c := minf(ch, minf(hx, hz) * 0.8)
	return PackedVector2Array([
		Vector2(cx - hx + c, cz - hz), Vector2(cx + hx - c, cz - hz),
		Vector2(cx + hx, cz - hz + c), Vector2(cx + hx, cz + hz - c),
		Vector2(cx + hx - c, cz + hz), Vector2(cx - hx + c, cz + hz),
		Vector2(cx - hx, cz + hz - c), Vector2(cx - hx, cz - hz + c),
	])

static func ngon(n: int, r: float, cx := 0.0, cz := 0.0, turn := 0.0) -> PackedVector2Array:
	var o := PackedVector2Array()
	for i in n:
		var a := TAU * (i + turn) / n
		o.append(Vector2(cx + cos(a) * r, cz + sin(a) * r))
	return o

static func chamfer_tri(r: float, ch_frac := 0.14, cx := 0.0, cz := 0.0, turn := -0.25) -> PackedVector2Array:
	var verts := ngon(3, r, cx, cz, turn)
	var out := PackedVector2Array()
	for i in 3:
		var prev := verts[posmod(i - 1, 3)]
		var cur := verts[i]
		var nxt := verts[(i + 1) % 3]
		out.append(cur.lerp(prev, ch_frac))
		out.append(cur.lerp(nxt, ch_frac))
	return out

static func ring(p: PackedVector2Array, y: float) -> PackedVector3Array:
	var o := PackedVector3Array()
	for q in p:
		o.append(Vector3(q.x, y, q.y))
	return o

func loft(rings: Array, s: String, smooth := false, closed := true) -> void:
	var st := style(s)
	var m: int = rings[0].size()
	var nr := rings.size()
	var mid := []
	for r: PackedVector3Array in rings:
		var c := Vector3.ZERO
		for q in r:
			c += q
		mid.append(c / m)
	var last := m if closed else m - 1
	var nrm := []
	if smooth:
		for j in nr:
			var row := PackedVector3Array()
			for i in m:
				var u: Vector3 = rings[j][(i + 1) % m] - rings[j][posmod(i - 1, m)] if closed else rings[j][mini(i + 1, m - 1)] - rings[j][maxi(i - 1, 0)]
				var w: Vector3 = rings[mini(j + 1, nr - 1)][i] - rings[maxi(j - 1, 0)][i]
				var n := u.cross(w)
				if n.length_squared() < 1e-10:
					n = Vector3.UP
				n = n.normalized()
				row.append(n if n.dot(rings[j][i] - mid[j]) >= -1e-4 or not closed else -n)
			nrm.append(row)
	var y0: float = mid[0].y
	var y1: float = mid[nr - 1].y
	for j in nr - 1:
		var x := 0.0
		for i in last:
			var i2 := (i + 1) % m
			var a: Vector3 = rings[j][i]
			var b: Vector3 = rings[j][i2]
			var c: Vector3 = rings[j + 1][i2]
			var d: Vector3 = rings[j + 1][i]
			var l := maxf(a.distance_to(b), c.distance_to(d))
			var ns: Array
			if smooth:
				ns = [nrm[j][i], nrm[j][i2], nrm[j + 1][i2], nrm[j + 1][i]]
			else:
				var n := (b - a).cross(d - a)
				if n.length_squared() < 1e-9:
					n = (c - b).cross(d - b)
				if n.length_squared() < 1e-9:
					continue
				n = n.normalized()
				if n.dot((a + b + c + d) * 0.25 - (mid[j] + mid[j + 1]) * 0.5) < 0.0:
					n = -n
				ns = [n]
			var f0 := lerpf(flood.x, flood.y, inverse_lerp(y0, y1, mid[j].y) if y1 != y0 else 0.0)
			var f1 := lerpf(flood.x, flood.y, inverse_lerp(y0, y1, mid[j + 1].y) if y1 != y0 else 0.0)
			quad(body, a, b, c, d, ns, [Vector2(x, a.y), Vector2(x + l, b.y), Vector2(x + l, c.y), Vector2(x, d.y)],
				[Vector2(st, f0), Vector2(st, f0), Vector2(st, f1), Vector2(st, f1)], _col())
			x += l

func frustum(p0: PackedVector2Array, y0: float, p1: PackedVector2Array, y1: float, s: String, roof := "") -> void:
	loft([ring(p0, y0), ring(p1, y1)], s)
	if roof != "":
		cap(p1, y1, roof)

func box(c: Vector3, size: Vector3, s: String, under := false) -> void:
	obox(c, Vector3(size.x / 2, 0, 0), Vector3(0, size.y / 2, 0), Vector3(0, 0, size.z / 2), s, under)

func obox(o: Vector3, x: Vector3, y: Vector3, z: Vector3, s: String, under := true) -> void:
	bq(o + x - y - z, o + x - y + z, o + x + y + z, o + x + y - z, x.normalized(), s)
	bq(o - x - y - z, o - x - y + z, o - x + y + z, o - x + y - z, -x.normalized(), s)
	bq(o + z - y - x, o + z - y + x, o + z + y + x, o + z + y - x, z.normalized(), s)
	bq(o - z - y - x, o - z - y + x, o - z + y + x, o - z + y - x, -z.normalized(), s)
	bq(o + y - x - z, o + y + x - z, o + y + x + z, o + y - x + z, y.normalized(), s)
	if under:
		bq(o - y - x - z, o - y + x - z, o - y + x + z, o - y - x + z, -y.normalized(), s)

func bar(a: Vector3, b: Vector3, w: float, s := "steel", w2 := -1.0) -> void:
	var d := b - a
	if d.length_squared() < 1e-6:
		return
	var up := Vector3.UP if absf(d.normalized().y) < 0.95 else Vector3.FORWARD
	var x := d.cross(up).normalized() * w * 0.5
	var y := x.cross(d).normalized() * (w2 if w2 > 0.0 else w) * 0.5
	for q: Array in [[x, y], [y, -x], [-x, -y], [-y, x]]:
		bq(a + q[0] - q[1], b + q[0] - q[1], b + q[0] + q[1], a + q[0] + q[1], q[0].normalized(), s)

func pyramid(cx: float, cz: float, w: float, d: float, y0: float, y1: float, s: String) -> void:
	var apex := Vector3(cx, y1, cz)
	var c := [
		Vector3(cx - w / 2, y0, cz - d / 2), Vector3(cx + w / 2, y0, cz - d / 2),
		Vector3(cx + w / 2, y0, cz + d / 2), Vector3(cx - w / 2, y0, cz + d / 2)
	]
	for k in 4:
		var a: Vector3 = c[k]
		var b: Vector3 = c[(k + 1) % 4]
		var n := (b - a).cross(apex - a).normalized()
		if n.y < 0.0:
			n = -n
		btri(a, b, apex, n, s)

# ------------------------------------------------------------- glow, points, lattice, pools, text & Cantonese Hanzi
func gq(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color, e: float, mode := 0.0, phase := 0.0) -> void:
	quad(glow, a, b, c, d, [n], [Vector2(e, mode)], [Vector2(phase, 0)], Color(col.r, col.g, col.b, seed))

func gline(a: Vector3, b: Vector3, w: float, n: Vector3, col: Color, e: float, mode := 0.0, phase := 0.0) -> void:
	var d := b - a
	if d.length_squared() < 1e-6:
		return
	var s := d.cross(n)
	if s.length_squared() < 1e-6:
		s = d.cross(Vector3.UP if absf(d.normalized().y) < 0.9 else Vector3.RIGHT)
	s = s.normalized() * w * 0.5
	var t := d.normalized() * w * 0.25
	gq(a - s - t, b - s + t, b + s + t, a + s - t, n, col, e, mode, phase)

func gbar(a: Vector3, b: Vector3, w: float, col: Color, e: float, mode := 0.0, phase := 0.0) -> void:
	## 3D glowing neon/LED tube (visible from every angle around the tower!).
	var d := b - a
	if d.length_squared() < 1e-6:
		return
	var up := Vector3.UP if absf(d.normalized().y) < 0.94 else Vector3.FORWARD
	var x := d.cross(up).normalized() * w * 0.5
	var y := x.cross(d).normalized() * w * 0.5
	for q: Array in [[x, y], [y, -x], [-x, -y], [-y, x]]:
		gq(a + q[0] - q[1], b + q[0] - q[1], b + q[0] + q[1], a + q[0] + q[1], q[0].normalized(), col, e, mode, phase)

func gdisc(center: Vector3, n: Vector3, r: float, segs: int, col: Color, e: float, mode := 0.0, phase := 0.0) -> void:
	var up := Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT
	var u := up.cross(n).normalized()
	var v := n.cross(u).normalized()
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		var p0 := center + (u * cos(a0) + v * sin(a0)) * r
		var p1 := center + (u * cos(a1) + v * sin(a1)) * r
		gq(center, p0, p1, center, n, col, e, mode, phase)

func pt(p: Vector3, r: float, col: Color, e: float, mode := 0.0, phase := 0.0) -> void:
	var k := points.v.size()
	for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		points.v.append(xf * p)
		points.n.append(Vector3.UP)
		points.uv.append(q)
		points.uv2.append(Vector2(r, mode + fposmod(phase, 0.99)))
		points.c.append(Color(col.r, col.g, col.b, clampf(e / 40.0, 0.0, 1.0)))
	points.i.append_array([k, k + 1, k + 2, k, k + 2, k + 3])

func beacon(p: Vector3, r := 0.85) -> void:
	pt(p, r, Color(1.0, 0.05, 0.02), 18.0, 2.0, fposmod(seed * 7.3 + p.y * 0.013 + p.x * 0.07, 0.98))

func panel(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, nu: float, nv: float, kind: int, share: float, lit := 0.2) -> void:
	quad(lattice, a, b, c, d, [n], [Vector2(0, 0), Vector2(nu, 0), Vector2(nu, nv), Vector2(0, nv)], [Vector2(kind + clampf(share, 0.0, 0.99), lit)], _col())

func pool(c: Vector3, u: Vector3, v: Vector3, col: Color, e: float) -> void:
	if lod > 1:
		return
	var n := u.cross(v).normalized()
	if n.y < -0.5:
		n = -n
	quad(pools, c - u - v, c + u - v, c + u + v, c - u + v, [n], [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)], [Vector2(e, 0)], Color(col.r, col.g, col.b, 1))

static func text_width(t: String, size: float) -> float:
	var w := -0.26
	for ch in t:
		w += Glyphs.width(ch) + 0.26
	return maxf(w, 0.1) * size

func text(t: String, c: Vector3, right: Vector3, size: float, stroke: float, n: Vector3, col: Color, e: float, mode := 0.0) -> void:
	if lod > 1:
		return
	var o := c - right * text_width(t, size) * 0.5 - Vector3.UP * size * 0.5
	for i in t.length():
		var ch := t[i]
		for s: PackedVector2Array in Glyphs.GLYPHS.get(ch, []):
			for j in s.size() - 1:
				if s[j].distance_squared_to(s[j + 1]) < 1e-5:
					continue
				var a := o + right * s[j].x * size + Vector3.UP * s[j].y * size
				var b := o + right * s[j + 1].x * size + Vector3.UP * s[j + 1].y * size
				gline(a, b, stroke, n, col, e, mode, i * 0.13)
		o += right * (Glyphs.width(ch) + 0.26) * size

## Clean geometric vector strokes for real Cantonese Hong Kong neon sign characters (x,y in 0..1)!
const HANZI := {
	"大": [[Vector2(0.12, 0.66), Vector2(0.88, 0.66)], [Vector2(0.50, 0.94), Vector2(0.46, 0.50), Vector2(0.14, 0.08)], [Vector2(0.50, 0.52), Vector2(0.86, 0.08)]],
	"王": [[Vector2(0.18, 0.88), Vector2(0.82, 0.88)], [Vector2(0.24, 0.50), Vector2(0.76, 0.50)], [Vector2(0.12, 0.12), Vector2(0.88, 0.12)], [Vector2(0.50, 0.88), Vector2(0.50, 0.12)]],
	"玉": [[Vector2(0.18, 0.88), Vector2(0.82, 0.88)], [Vector2(0.24, 0.50), Vector2(0.76, 0.50)], [Vector2(0.12, 0.12), Vector2(0.88, 0.12)], [Vector2(0.50, 0.88), Vector2(0.50, 0.12)], [Vector2(0.68, 0.36), Vector2(0.78, 0.24)]],
	"金": [[Vector2(0.50, 0.94), Vector2(0.12, 0.56)], [Vector2(0.50, 0.94), Vector2(0.88, 0.56)], [Vector2(0.26, 0.58), Vector2(0.74, 0.58)], [Vector2(0.20, 0.36), Vector2(0.80, 0.36)], [Vector2(0.12, 0.12), Vector2(0.88, 0.12)], [Vector2(0.50, 0.58), Vector2(0.50, 0.12)], [Vector2(0.28, 0.28), Vector2(0.36, 0.18)], [Vector2(0.72, 0.28), Vector2(0.64, 0.18)]],
	"日": [[Vector2(0.22, 0.90), Vector2(0.78, 0.90), Vector2(0.78, 0.10), Vector2(0.22, 0.10), Vector2(0.22, 0.90)], [Vector2(0.22, 0.50), Vector2(0.78, 0.50)]],
	"星": [[Vector2(0.24, 0.92), Vector2(0.76, 0.92), Vector2(0.76, 0.58), Vector2(0.24, 0.58), Vector2(0.24, 0.92)], [Vector2(0.24, 0.75), Vector2(0.76, 0.75)], [Vector2(0.26, 0.44), Vector2(0.80, 0.44)], [Vector2(0.24, 0.28), Vector2(0.78, 0.28)], [Vector2(0.12, 0.10), Vector2(0.88, 0.10)], [Vector2(0.50, 0.54), Vector2(0.50, 0.10)]],
	"茶": [[Vector2(0.14, 0.84), Vector2(0.86, 0.84)], [Vector2(0.34, 0.94), Vector2(0.34, 0.74)], [Vector2(0.66, 0.94), Vector2(0.66, 0.74)], [Vector2(0.50, 0.70), Vector2(0.14, 0.44)], [Vector2(0.50, 0.70), Vector2(0.86, 0.44)], [Vector2(0.22, 0.36), Vector2(0.78, 0.36)], [Vector2(0.50, 0.54), Vector2(0.50, 0.10)], [Vector2(0.34, 0.26), Vector2(0.18, 0.12)], [Vector2(0.66, 0.26), Vector2(0.82, 0.12)]],
	"酒": [[Vector2(0.14, 0.84), Vector2(0.24, 0.76)], [Vector2(0.10, 0.54), Vector2(0.22, 0.48)], [Vector2(0.12, 0.14), Vector2(0.24, 0.36)], [Vector2(0.32, 0.86), Vector2(0.88, 0.86)], [Vector2(0.36, 0.68), Vector2(0.84, 0.68), Vector2(0.84, 0.12), Vector2(0.36, 0.12), Vector2(0.36, 0.68)], [Vector2(0.52, 0.86), Vector2(0.52, 0.42)], [Vector2(0.68, 0.86), Vector2(0.68, 0.42)], [Vector2(0.36, 0.28), Vector2(0.84, 0.28)]],
	"樓": [[Vector2(0.10, 0.70), Vector2(0.34, 0.70)], [Vector2(0.22, 0.92), Vector2(0.22, 0.10)], [Vector2(0.22, 0.68), Vector2(0.10, 0.34)], [Vector2(0.22, 0.62), Vector2(0.32, 0.44)], [Vector2(0.42, 0.84), Vector2(0.86, 0.84), Vector2(0.86, 0.54), Vector2(0.42, 0.54), Vector2(0.42, 0.84)], [Vector2(0.42, 0.69), Vector2(0.86, 0.69)], [Vector2(0.64, 0.94), Vector2(0.64, 0.44)], [Vector2(0.38, 0.36), Vector2(0.88, 0.36)], [Vector2(0.58, 0.44), Vector2(0.46, 0.22), Vector2(0.80, 0.10)], [Vector2(0.76, 0.38), Vector2(0.44, 0.10)]],
	"龍": [[Vector2(0.26, 0.94), Vector2(0.26, 0.80)], [Vector2(0.12, 0.80), Vector2(0.42, 0.80)], [Vector2(0.16, 0.60), Vector2(0.40, 0.60), Vector2(0.40, 0.12), Vector2(0.16, 0.12), Vector2(0.16, 0.60)], [Vector2(0.16, 0.36), Vector2(0.40, 0.36)], [Vector2(0.54, 0.90), Vector2(0.54, 0.16), Vector2(0.86, 0.16), Vector2(0.86, 0.28)], [Vector2(0.54, 0.74), Vector2(0.84, 0.74)], [Vector2(0.54, 0.54), Vector2(0.82, 0.54)], [Vector2(0.54, 0.36), Vector2(0.82, 0.36)]],
	"港": [[Vector2(0.12, 0.84), Vector2(0.22, 0.76)], [Vector2(0.10, 0.54), Vector2(0.20, 0.48)], [Vector2(0.12, 0.16), Vector2(0.24, 0.38)], [Vector2(0.34, 0.78), Vector2(0.86, 0.78)], [Vector2(0.48, 0.92), Vector2(0.48, 0.56)], [Vector2(0.72, 0.92), Vector2(0.72, 0.56)], [Vector2(0.30, 0.56), Vector2(0.90, 0.56)], [Vector2(0.46, 0.56), Vector2(0.28, 0.36)], [Vector2(0.74, 0.56), Vector2(0.90, 0.36)], [Vector2(0.44, 0.38), Vector2(0.76, 0.38), Vector2(0.76, 0.24), Vector2(0.44, 0.24), Vector2(0.44, 0.12), Vector2(0.84, 0.12)]],
	"押": [[Vector2(0.10, 0.72), Vector2(0.34, 0.72)], [Vector2(0.22, 0.92), Vector2(0.22, 0.12)], [Vector2(0.10, 0.42), Vector2(0.34, 0.52)], [Vector2(0.42, 0.84), Vector2(0.86, 0.84), Vector2(0.86, 0.36), Vector2(0.42, 0.36), Vector2(0.42, 0.84)], [Vector2(0.42, 0.60), Vector2(0.86, 0.60)], [Vector2(0.64, 0.84), Vector2(0.64, 0.08)]],
	"夜": [[Vector2(0.50, 0.94), Vector2(0.50, 0.80)], [Vector2(0.12, 0.80), Vector2(0.88, 0.80)], [Vector2(0.34, 0.72), Vector2(0.12, 0.40)], [Vector2(0.26, 0.54), Vector2(0.26, 0.10)], [Vector2(0.58, 0.72), Vector2(0.42, 0.42)], [Vector2(0.56, 0.62), Vector2(0.82, 0.62), Vector2(0.42, 0.10)], [Vector2(0.48, 0.46), Vector2(0.88, 0.10)]],
	"海": [[Vector2(0.12, 0.84), Vector2(0.22, 0.76)], [Vector2(0.10, 0.54), Vector2(0.20, 0.48)], [Vector2(0.12, 0.14), Vector2(0.22, 0.36)], [Vector2(0.44, 0.92), Vector2(0.32, 0.68)], [Vector2(0.40, 0.80), Vector2(0.88, 0.80)], [Vector2(0.38, 0.64), Vector2(0.82, 0.64), Vector2(0.78, 0.14), Vector2(0.36, 0.14), Vector2(0.38, 0.64)], [Vector2(0.30, 0.40), Vector2(0.90, 0.40)], [Vector2(0.58, 0.64), Vector2(0.56, 0.14)]],
	"宮": [[Vector2(0.50, 0.96), Vector2(0.50, 0.84)], [Vector2(0.14, 0.70), Vector2(0.14, 0.84), Vector2(0.86, 0.84), Vector2(0.86, 0.70)], [Vector2(0.28, 0.72), Vector2(0.72, 0.72), Vector2(0.72, 0.48), Vector2(0.28, 0.48), Vector2(0.28, 0.72)], [Vector2(0.22, 0.38), Vector2(0.78, 0.38), Vector2(0.78, 0.10), Vector2(0.22, 0.10), Vector2(0.22, 0.38)]],
}

func hanzi_column(chars: String, center_top: Vector3, right: Vector3, char_sz: float, step_y: float, stroke: float, n: Vector3, col: Color, e: float, mode := 4.8) -> void:
	## Draws a crisp vertical column of Traditional Chinese characters on a neon sign face!
	if lod > 1:
		return
	for idx in chars.length():
		var ch := chars[idx]
		var strokes: Array = HANZI.get(ch, HANZI["大"])
		var org := center_top - Vector3.UP * (idx * step_y + char_sz * 0.5) - right * (char_sz * 0.5) - Vector3.UP * (char_sz * 0.5)
		for s: Array in strokes:
			for j in s.size() - 1:
				var p0: Vector2 = s[j]
				var p1: Vector2 = s[j + 1]
				var a := org + right * (p0.x * char_sz) + Vector3.UP * (p0.y * char_sz)
				var b := org + right * (p1.x * char_sz) + Vector3.UP * (p1.y * char_sz)
				gline(a, b, stroke, n, col, e, mode, idx * 0.11)
