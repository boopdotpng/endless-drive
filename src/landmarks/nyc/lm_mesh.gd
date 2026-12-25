extends RefCounted
## Triangle builder for one landmark. Runs on any thread: it owns all its state.
## Model frame: metres, y = 0 at street level, x and z as in the world before the heading turn (-Z = "uptown" on the grid).
## Plans are PackedVector2Array of (x, z) in either winding.
const Styles := preload("res://src/landmarks/nyc/lm_styles.gd")
const Glyph := preload("res://src/landmarks/nyc/lm_font.gd")

class Surf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var c := PackedColorArray()
	var i := PackedInt32Array()

var lod := 0
var xf := Transform3D.IDENTITY
var tint := Color(0.7, 0.68, 0.62)
var flood := Vector2.ZERO        ## Floodlight at the bottom and top of the next wall.
var seed := 0.5
var body := Surf.new()
var glow := Surf.new()
var points := Surf.new()
var zipper := Surf.new()
var _ix := {}

func style(s: String) -> float:
	if not _ix.has(s):
		_ix[s] = Styles.index(s)
		assert(_ix[s] >= 0, "unknown style " + s)
	return _ix[s]

func arrays() -> Dictionary:
	var out := {}
	for k: String in ["body", "glow", "points", "zipper"]:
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

# ------------------------------------------------------------- primitives
## Corners a b c d around the edge; nn points outwards (one normal, or four).
func quad(f: Surf, a: Vector3, b: Vector3, c: Vector3, d: Vector3, nn: Array, t: Array, t2: Array, col: Color) -> void:
	var k := f.v.size()
	f.v.append_array([xf * a, xf * b, xf * c, xf * d])
	for j in 4:
		f.n.append((xf.basis * (nn[j] if nn.size() == 4 else nn[0])).normalized())
		f.uv.append(t[j] if t.size() == 4 else t[0])
		f.uv2.append(t2[j] if t2.size() == 4 else t2[0])
		f.c.append(col)
	var g := (b - a).cross(c - a)
	if g.length_squared() < 1e-9:
		g = (c - a).cross(d - a)
	var nm: Vector3 = nn[0] if nn.size() == 1 else nn[0] + nn[1] + nn[2] + nn[3]
	if g.dot(nm) > 0.0:
		f.i.append_array([k, k + 2, k + 1, k, k + 3, k + 2])
	else:
		f.i.append_array([k, k + 1, k + 2, k, k + 2, k + 3])

func _col() -> Color: return Color(tint.r, tint.g, tint.b, seed)

## Flat body quad with metre UVs taken from the height, for props and trim.
func bq(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, s: String) -> void:
	if n.length_squared() < 0.01 or maxf((b - a).cross(c - a).length_squared(), (c - a).cross(d - a).length_squared()) < 1e-8:
		return
	var u := b - a
	u.y = 0.0
	u = u.normalized() if u.length_squared() > 1e-6 else (Vector3.RIGHT if absf(n.x) < 0.7 else Vector3.BACK)
	var st := style(s)
	var t := []
	var t2 := []
	var up := absf(n.y) > 0.7
	for p: Vector3 in [a, b, c, d]:
		t.append(Vector2(p.x, p.z) if up else Vector2(p.dot(u), p.y))
		t2.append(Vector2(st, flood.x if p.y <= minf(a.y, c.y) + 0.01 else flood.y))
	quad(body, a, b, c, d, [n], t, t2, _col())

## Vertical wall from plan point a to b, outward normal n (xz). Bays are fitted to a whole number. y counts from the ground.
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
		[Vector2(st, flood.x), Vector2(st, flood.x), Vector2(st, flood.y), Vector2(st, flood.y)], _col())

static func ccw(p: PackedVector2Array) -> bool: return not Geometry2D.is_polygon_clockwise(p)

static func out_normal(p: PackedVector2Array, i: int) -> Vector2:
	var d := p[(i + 1) % p.size()] - p[i]
	var n := Vector2(d.y, -d.x).normalized()
	return n if ccw_signed(p) > 0.0 else -n

static func ccw_signed(p: PackedVector2Array) -> float:
	var s := 0.0
	for i in p.size():
		s += p[i].cross(p[(i + 1) % p.size()])
	return s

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

## Extruded plan with a roof. styles: one name, or one per edge.
func prism(p: PackedVector2Array, y0: float, y1: float, s: Variant, roof := "roof", under := false) -> void:
	for i in p.size():
		wall(p[i], p[(i + 1) % p.size()], y0, y1, out_normal(p, i), s if s is String else s[i % s.size()])
	if roof != "":
		var keep := tint
		if roof == "roof":
			tint = Color(0.2, 0.19, 0.18)
		cap(p, y1, roof)
		tint = keep
	if under:
		cap(p, y0, "stone", false)

static func rect(w: float, d: float, cx := 0.0, cz := 0.0) -> PackedVector2Array:
	return PackedVector2Array([Vector2(cx - w / 2, cz - d / 2), Vector2(cx + w / 2, cz - d / 2), Vector2(cx + w / 2, cz + d / 2), Vector2(cx - w / 2, cz + d / 2)])

static func cham(w: float, d: float, c: float, cx := 0.0, cz := 0.0) -> PackedVector2Array:
	var x := w / 2
	var z := d / 2
	var o := PackedVector2Array()
	for q: Array in [[-x + c, -z], [x - c, -z], [x, -z + c], [x, z - c], [x - c, z], [-x + c, z], [-x, z - c], [-x, -z + c]]:
		o.append(Vector2(q[0] + cx, q[1] + cz))
	return o

## Rectangle with square notches cut from its corners.
static func notch(w: float, d: float, a: float, b: float, cx := 0.0, cz := 0.0) -> PackedVector2Array:
	var x := w / 2
	var z := d / 2
	var o := PackedVector2Array()
	for q: Array in [[-x + a, -z], [x - a, -z], [x - a, -z + b], [x, -z + b], [x, z - b], [x - a, z - b], [x - a, z], [-x + a, z], [-x + a, z - b], [-x, z - b], [-x, -z + b], [-x + a, -z + b]]:
		o.append(Vector2(q[0] + cx, q[1] + cz))
	return o

static func ngon(n: int, r: float, cx := 0.0, cz := 0.0, turn := 0.0) -> PackedVector2Array:
	var o := PackedVector2Array()
	for i in n:
		var a := TAU * (i + turn) / n
		o.append(Vector2(cx + cos(a) * r, cz + sin(a) * r))
	return o

static func scaled(p: PackedVector2Array, sx: float, sz: float, c := Vector2.ZERO) -> PackedVector2Array:
	var o := PackedVector2Array()
	for q in p:
		o.append(Vector2(c.x + (q.x - c.x) * sx, c.y + (q.y - c.y) * sz))
	return o

## Skin between closed rings of equal size. smooth shades around and along.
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

static func ring(p: PackedVector2Array, y: float) -> PackedVector3Array:
	var o := PackedVector3Array()
	for q in p:
		o.append(Vector3(q.x, y, q.y))
	return o

func frustum(p0: PackedVector2Array, y0: float, p1: PackedVector2Array, y1: float, s: String, roof := "") -> void:
	loft([ring(p0, y0), ring(p1, y1)], s)
	if roof != "":
		cap(p1, y1, roof)

## Surface of revolution: profile of (radius, y).
func lathe(profile: PackedVector2Array, n: int, s: String, cx := 0.0, cz := 0.0, smooth := true) -> void:
	var r := []
	for q in profile:
		r.append(ring(ngon(n, maxf(q.x, 0.001), cx, cz, 0.5), q.y))
	loft(r, s, smooth)

## Axis-aligned box from a centre and full size.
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

## Square bar between two points. Far levels use one crossed pair of faces less.
func bar(a: Vector3, b: Vector3, w: float, s := "steelwork", w2 := -1.0) -> void:
	var d := b - a
	if d.length_squared() < 1e-6:
		return
	var up := Vector3.UP if absf(d.normalized().y) < 0.95 else Vector3.FORWARD
	var x := d.cross(up).normalized() * w * 0.5
	var y := x.cross(d).normalized() * (w2 if w2 > 0.0 else w) * 0.5
	for q: Array in [[x, y], [y, -x], [-x, -y], [-y, x]]:
		bq(a + q[0] - q[1], b + q[0] - q[1], b + q[0] + q[1], a + q[0] + q[1], q[0].normalized(), s)

## Round cable along a path, n sides.
func cable(path: PackedVector3Array, r: float, n: int, s := "steelwork") -> void:
	var rings := []
	for i in path.size():
		var d := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var x := d.cross(Vector3.UP).normalized() * r
		var y := x.cross(d).normalized() * r
		var q := PackedVector3Array()
		for k in n:
			q.append(path[i] + x * cos(TAU * k / n) + y * sin(TAU * k / n))
		rings.append(q)
	loft(rings, s, n > 4)

## Vertical ribs standing proud of a wall at every bay line.
func piers(a: Vector2, b: Vector2, y0: float, y1: float, n: Vector2, every: float, w: float, depth: float, s: String, ends := true) -> void:
	var l := a.distance_to(b)
	var k := maxi(roundi(l / every), 1)
	var d := (b - a) / l
	for i in range(0 if ends else 1, k + 1 if ends else k):
		var c := a + (b - a) * i / k
		var p := c - d * w / 2
		var q := c + d * w / 2
		wall(p + n * depth, q + n * depth, y0, y1, n, s)
		wall(p, p + n * depth, y0, y1, -d, s)
		wall(q, q + n * depth, y0, y1, d, s)
		bq(Vector3(p.x, y1, p.y), Vector3(q.x, y1, q.y), Vector3(q.x + n.x * depth, y1, q.y + n.y * depth), Vector3(p.x + n.x * depth, y1, p.y + n.y * depth), Vector3.UP, s)

func ribs(p: PackedVector2Array, y0: float, y1: float, every: float, w: float, depth: float, s := "stone") -> void:
	if lod > 0:
		return
	for i in p.size():
		if p[i].distance_to(p[(i + 1) % p.size()]) > every * 1.5:
			piers(p[i], p[(i + 1) % p.size()], y0, y1, out_normal(p, i), every, w, depth, s)

## Street level for drivers: pilasters, a belt course and lamp brackets.
func base(p: PackedVector2Array, y1: float, every: float, s := "stone", lamps := true) -> void:
	cornice(p, y1 - 0.5, 0.9, 0.55, s)
	if lod > 0:
		return
	ribs(p, -1.0, y1, every, 1.1, 0.38, s)
	cornice(p, -0.4, 1.1, 0.45, s)
	if not lamps:
		return
	for i in p.size():
		var a := p[i]
		var b := p[(i + 1) % p.size()]
		var k := maxi(roundi(a.distance_to(b) / every), 1)
		var n := out_normal(p, i)
		if a.distance_to(b) < every * 1.5:
			continue
		for j in range(1, k, 2):
			var c := a.lerp(b, float(j) / k) + n * 0.75
			box(Vector3(c.x, 3.6, c.y), Vector3(0.28, 0.75, 0.28), "metal", true)
			pt(Vector3(c.x + n.x * 0.12, 3.6, c.y + n.y * 0.12), 0.17, Color(1.0, 0.74, 0.42), 9.0)

## Brackets under a cornice.
func dentils(p: PackedVector2Array, y: float, step: float, out: float, h: float, s := "stone") -> void:
	if lod > 0:
		return
	for i in p.size():
		var a := p[i]
		var b := p[(i + 1) % p.size()]
		var l := a.distance_to(b)
		if l < step * 2.0:
			continue
		var n := out_normal(p, i)
		var d := (b - a) / l
		var k := roundi(l / step)
		for j in k:
			var c := a.lerp(b, (j + 0.5) / k) + n * out * 0.5
			obox(Vector3(c.x, y - h / 2, c.y), Vector3(d.x, 0, d.y) * step * 0.2, Vector3(0, h / 2, 0), Vector3(n.x, 0, n.y) * out * 0.5, s)

## Roof clutter: stair head, vents and a timber water tank on legs.
func roof_stuff(c: Vector2, y: float, s := 1.0) -> void:
	if lod > 1:
		return
	var keep := tint
	var fl := flood
	flood = Vector2.ZERO
	tint = Color(0.42, 0.36, 0.30)
	box(Vector3(c.x - 5 * s, y + 1.6, c.y), Vector3(5 * s, 3.2, 4 * s), "stone")
	tint = Color(0.30, 0.21, 0.14)
	var q := Vector2(c.x + 4 * s, c.y + 1.0)
	lathe(PackedVector2Array([Vector2(1.9, y + 3.4), Vector2(1.8, y + 7.2), Vector2(2.0, y + 7.2), Vector2(0.1, y + 8.8)]), 10 if lod == 0 else 6, "copper", q.x, q.y, false)
	if lod == 0:
		tint = Color(0.12, 0.12, 0.12)
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				bar(Vector3(q.x + sx * 1.3, y, q.y + sz * 1.3), Vector3(q.x + sx * 1.3, y + 3.5, q.y + sz * 1.3), 0.18)
	tint = keep
	flood = fl

static func grow(p: PackedVector2Array, d: float) -> PackedVector2Array:
	var o := PackedVector2Array()
	var m := p.size()
	for i in m:
		var n0 := out_normal(p, posmod(i - 1, m))
		var n1 := out_normal(p, i)
		o.append(p[i] + (n0 + n1) * d / maxf(1.0 + n0.dot(n1), 0.35))
	return o

## Projecting ledge around a plan.
func cornice(p: PackedVector2Array, y: float, h: float, out: float, s := "stone") -> void:
	if lod > 1:
		return
	var g := grow(p, out)
	for i in p.size():
		wall(g[i], g[(i + 1) % g.size()], y, y + h, out_normal(g, i), s)
	for q: Array in [[y, Vector3.DOWN], [y + h, Vector3.UP]]:
		if lod > 0 and q[1] == Vector3.UP:
			continue
		for i in p.size():
			var j := (i + 1) % p.size()
			bq(Vector3(p[i].x, q[0], p[i].y), Vector3(p[j].x, q[0], p[j].y), Vector3(g[j].x, q[0], g[j].y), Vector3(g[i].x, q[0], g[i].y), q[1], s)

func column(c: Vector2, y0: float, y1: float, r: float, n := 10, s := "stone") -> void:
	if lod > 0:
		n = 4
	var h := y1 - y0
	lathe(PackedVector2Array([Vector2(r * 1.25, y0), Vector2(r * 1.25, y0 + h * 0.04), Vector2(r, y0 + h * 0.05), Vector2(r * 0.86, y1 - h * 0.09), Vector2(r * 1.35, y1)]) if lod == 0
		else PackedVector2Array([Vector2(r, y0), Vector2(r * 0.9, y1)]), n, s, c.x, c.y, lod == 0)

## Arched opening on a wall plane: a lit or dark panel with a stone surround. o = centre of the sill.
func arch_window(o: Vector3, right: Vector3, w: float, h: float, col: Color, energy: float, frame := 0.0) -> void:
	var n := right.cross(Vector3.UP).normalized()
	var k := 8 if lod == 0 else 4
	var pts := PackedVector3Array()
	var r := w / 2
	for i in k + 1:
		var a := PI * i / k
		pts.append(o + right * cos(a) * r + Vector3.UP * (h - r + sin(a) * r))
	var out := n * 0.06
	gq(o - right * r + out, o + right * r + out, pts[0] + out, pts[k] + out, n, col, energy)
	for i in range(0, k, 2):
		gq(o + Vector3.UP * (h - r) + out, pts[i] + out, pts[i + 1] + out, pts[mini(i + 2, k)] + out, n, col, energy)
	if w > 3.0 and lod == 0:                     # glazing bars
		var ink := Color(0.05, 0.035, 0.02)
		var f2 := n * 0.12
		var bars := maxi(roundi(w / 1.5), 2)
		for i in range(1, bars):
			var x := -r + w * i / bars
			gline(o + right * x + f2, o + right * x + Vector3.UP * (h - r + sqrt(maxf(r * r - x * x, 0.0)) * 0.97) + f2, 0.14, n, ink, 1.0)
		for i in range(1, int((h - r) / 2.2) + 1):
			gline(o - right * r + Vector3.UP * i * 2.2 + f2, o + right * r + Vector3.UP * i * 2.2 + f2, 0.12, n, ink, 1.0)
	if frame > 0.0 and lod == 0:
		for i in k:
			var a2 := PI * i / k
			var b2 := PI * (i + 1) / k
			var pa := pts[i]
			var pb := pts[i + 1]
			var qa := pa + (right * cos(a2) + Vector3.UP * sin(a2)) * frame
			var qb := pb + (right * cos(b2) + Vector3.UP * sin(b2)) * frame
			var f := n * 0.35
			bq(pa + f, pb + f, qb + f, qa + f, n, "stone")
			bq(pa, pb, pb + f, pa + f, -(right * cos(a2) + Vector3.UP * sin(a2)), "stone")

# ------------------------------------------------------------- light
## Emissive quad. mode: 0 steady, 1 flicker, 2 beacon, 3 chase along UV2.x, 4 slow on/off.
func gq(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color, e: float, mode := 0.0, phase := 0.0) -> void:
	quad(glow, a, b, c, d, [n], [Vector2(e, mode)], [Vector2(phase, 0)], Color(col.r, col.g, col.b, seed))

func gline(a: Vector3, b: Vector3, w: float, n: Vector3, col: Color, e: float, mode := 0.0, phase := 0.0) -> void:
	var s := (b - a).cross(n).normalized() * w / 2
	var t := (b - a).normalized() * w * 0.3
	gq(a - s - t, b - s + t, b + s + t, a + s - t, n, col, e, mode, phase)

## Light sprite. It never shrinks below about a pixel and a half, so it survives to the horizon.
func pt(p: Vector3, r: float, col: Color, e: float, mode := 0.0, phase := 0.0) -> void:
	var k := points.v.size()
	for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		points.v.append(xf * p)
		points.n.append(Vector3.UP)
		points.uv.append(q)
		points.uv2.append(Vector2(r, mode + fposmod(phase, 0.99)))
		points.c.append(Color(col.r, col.g, col.b, clampf(e / 40.0, 0.0, 1.0)))
	points.i.append_array([k, k + 1, k + 2, k, k + 2, k + 3])

const RED := Color(1.0, 0.05, 0.02)
func beacon(p: Vector3, r := 0.7) -> void:
	pt(p, r, RED, 14.0, 2.0, fposmod(seed * 7.3 + p.y * 0.013 + p.x * 0.07, 0.98))
func beacon_steady(p: Vector3, r := 0.35) -> void:
	pt(p, r, RED, 8.0)

## Stroke lettering. o = left end of the baseline, n = facing. Returns the width.
## mode "tube": neon line; "solid": body-coloured strokes; "bulb": rows of lamps.
func text(t: String, o: Vector3, right: Vector3, size: float, stroke: float, n: Vector3, col: Color, e: float, kind := "tube", mode := 0.0) -> float:
	var x := 0.0
	for ch in t:
		var g: Array = Glyph.GLYPHS.get(ch, [])
		for s: PackedVector2Array in g:
			for i in s.size() - 1:
				var a := o + right * (x + s[i].x * size) + Vector3.UP * s[i].y * size
				var b := o + right * (x + s[i + 1].x * size) + Vector3.UP * s[i + 1].y * size
				match kind:
					"tube": gline(a, b, stroke, n, col, e, mode, x / size * 0.37)
					"solid":
						var w := (b - a).cross(n).normalized() * stroke / 2
						var u := (b - a).normalized() * stroke * 0.4
						bq(a - w - u, b - w + u, b + w + u, a + w - u, n, "stone")
					"bulb":
						var k := maxi(roundi(a.distance_to(b) / (stroke * 2.2)), 1)
						for j in k:
							pt(a.lerp(b, float(j) / k) + n * 0.1, stroke * 0.8, col, e, mode, x / size * 0.1 + j * 0.02)
		x += size * (Glyph.width(ch) + 0.22)
	return x - size * 0.22

static func text_width(t: String, size: float) -> float:
	var x := 0.0
	for ch in t:
		x += size * (Glyph.width(ch) + 0.22)
	return x - size * 0.22

func text_c(t: String, c: Vector3, right: Vector3, size: float, stroke: float, n: Vector3, col: Color, e: float, kind := "tube", mode := 0.0) -> void:
	text(t, c - right * text_width(t, size) / 2, right, size, stroke, n, col, e, kind, mode)

func tris() -> int: return (body.i.size() + glow.i.size() + points.i.size() + zipper.i.size()) / 3
