extends RefCounted
## Triangle builder for one landmark (grown from the Tokyo one). Runs on any thread: it owns all its state.
## Model frame: metres, y = 0 at street level, x and z as in the world before the heading turn (-Z is the heading).
## Plans are PackedVector2Array of (x, z) in either winding.
const Glyphs := preload("res://src/landmarks/nyc/lm_font.gd")
const Styles := preload("res://src/landmarks/sf/sf_styles.gd")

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
var ao := Vector2.ONE            ## Shade at the bottom and top of the next faces: 1 open, 0 deep in a corner.
var drop := 0.0                  ## Extra metres to carry foundations down on a slope.
var opts := {}
var body := Surf.new()
var glow := Surf.new()
var points := Surf.new()
var lattice := Surf.new()       ## Flat panels: bracing, balusters, pickets (exact pixel coverage).
var wires := Surf.new()         ## Ribbons that face the camera and never get thinner than a pixel.
var pools := Surf.new()         ## Soft light lying on ground and walls (additive).
var road := Surf.new()          ## Only with opts.road: a plain deck in CityMaterials.road() inputs.
var _ix := {}

func style(s: String) -> float:
	if not _ix.has(s):
		_ix[s] = Styles.index(s)
		assert(_ix[s] >= 0, "unknown style " + s)
	return _ix[s]

func arrays() -> Dictionary:
	var out := {}
	for k: String in ["body", "glow", "points", "lattice", "wires", "pools", "road"]:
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

func _col() -> Color: return Color(tint.r, tint.g, tint.b, seed)

## Shade is never grey: it leans to blue-violet.
func _shade(k: float) -> Color:
	return Color(tint.r * lerpf(0.42, 1.0, k), tint.g * lerpf(0.40, 1.0, k), tint.b * lerpf(0.52, 1.0, k), seed)

## Flat body quad with metre UVs taken from the height, for props and trim.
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
		[Vector2(st, flood.x), Vector2(st, flood.x), Vector2(st, flood.y), Vector2(st, flood.y)], _col(),
		[] if ao == Vector2.ONE else [_shade(ao.x), _shade(ao.x), _shade(ao.y), _shade(ao.y)])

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

## A thin rope. Two triangles, faces the camera, fades instead of shimmering when thinner than a pixel.
## lamp > 0 strings lights along it; mode 1 lets them ripple slowly with the music; along = metres along the bridge for that wave.
func wire(a: Vector3, b: Vector3, r: float, col: Color, lit := 0.1, lamp := 0.0, mode := 0.0, along := 0.0) -> void:
	var k := wires.v.size()
	var d := (xf.basis * (b - a)).normalized()
	var l := a.distance_to(b)
	for j in 4:
		wires.v.append(xf * (a if j < 2 else b))
		wires.n.append(d)
		wires.uv.append(Vector2(-1.0 if j % 2 == 0 else 1.0, 0.0 if j < 2 else l))
		wires.uv2.append(Vector2(r + floorf(minf(lamp, 60.0) * 4.0) * 8.0, mode * 8192.0 + fposmod(along, 8000.0)))
		wires.c.append(Color(col.r, col.g, col.b, lit))
	wires.i.append_array([k, k + 1, k + 2, k + 1, k + 3, k + 2])

func wire_path(p: PackedVector3Array, r: float, col: Color, lit := 0.1, lamp := 0.0, mode := 0.0, along := 0.0) -> void:
	for i in p.size() - 1:
		wire(p[i], p[i + 1], r, col, lit, lamp, mode, along)

## Flat see-through panel. kind 0 X bracing (share = bar width), 1 pickets, 2 turned balusters, 3 single diagonal, 4 leaded glazing.
func panel(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, nu: float, nv: float, kind: int, share: float, lit := 0.1) -> void:
	quad(lattice, a, b, c, d, [n], [Vector2(0, 0), Vector2(nu, 0), Vector2(nu, nv), Vector2(0, nv)], [Vector2(kind + clampf(share, 0.0, 0.99), lit)], _col())

const RED := Color(1.0, 0.05, 0.02)
func beacon(p: Vector3, r := 0.7) -> void:
	pt(p, r, RED, 14.0, 2.0, fposmod(seed * 7.3 + p.y * 0.013 + p.x * 0.07, 0.98))
func beacon_steady(p: Vector3, r := 0.35) -> void:
	pt(p, r, RED, 8.0)

## Capital letters (single stroke, from the New York kit). kind "tube" glowing, "solid" painted or metal.
func text(t: String, c: Vector3, right: Vector3, size: float, stroke: float, n: Vector3, col: Color, e: float, vertical := false, mode := 0.0, kind := "tube") -> void:
	if lod > 1:
		return
	var o := c - right * text_width(t, size) * 0.5 - Vector3.UP * size * 0.5
	if vertical:
		o = c + Vector3.UP * size * (0.62 * t.length() - 1.1)
	var keep := tint
	if kind == "solid":
		tint = col
	for i in t.length():
		var ch := t[i]
		var off := o - right * Glyphs.width(ch) * size * 0.5 if vertical else o
		for s: PackedVector2Array in Glyphs.GLYPHS.get(ch, []):
			for j in s.size() - 1:
				if s[j].distance_squared_to(s[j + 1]) < 1e-5 or (lod == 1 and s.size() > 7 and j % 2 == 1 and j < s.size() - 2):
					continue
				var j2 := j + 2 if lod == 1 and s.size() > 7 and j + 2 < s.size() else j + 1
				var a := off + right * s[j].x * size + Vector3.UP * s[j].y * size
				var b := off + right * s[j2].x * size + Vector3.UP * s[j2].y * size
				if kind == "solid":
					var w := (b - a).cross(n).normalized() * stroke / 2
					var u := (b - a).normalized() * stroke * 0.4
					bq(a - w - u, b - w + u, b + w + u, a + w - u, n, "paint")
				else:
					gline(a, b, stroke, n, col, e, mode, i * 0.137)
		if vertical:
			o.y -= size * 1.24
		else:
			o += right * (Glyphs.width(ch) + 0.26) * size
	tint = keep

static func text_width(t: String, size: float) -> float:
	var w := -0.26
	for ch in t:
		w += Glyphs.width(ch) + 0.26
	return maxf(w, 0.1) * size

static func _simplify(p: PackedVector2Array, eps: float) -> PackedVector2Array:
	if p.size() < 3:
		return p
	var far := 0
	var best := 0.0
	var a := p[0]
	var b := p[p.size() - 1]
	for i in range(1, p.size() - 1):
		var d := p[i].distance_to(Geometry2D.get_closest_point_to_segment(p[i], a, b))
		if d > best:
			best = d
			far = i
	if best < eps:
		return PackedVector2Array([a, b])
	var l := _simplify(p.slice(0, far + 1), eps)
	l.remove_at(l.size() - 1)
	l.append_array(_simplify(p.slice(far), eps))
	return l

## Backlit plastic sign: a box with a glowing face and letters in ink on it (or bright tubes on a dark box when ink is brighter).
## c = centre of the face, n its normal. both = lit on the back too (blade signs).
func sign_box(t: String, c: Vector3, right: Vector3, w: float, h: float, n: Vector3, paper: Color, pe: float, ink: Color, ie: float, vertical := false, both := false, depth := 0.35, size := 0.0, mode := 0.0) -> void:
	var up := Vector3.UP * h / 2
	var r := right * w / 2
	if lod < 2:
		var keep := tint
		tint = Color(0.16, 0.16, 0.17)
		obox(c - n * (depth / 2 + 0.02), r * 1.02, up * 1.02 if h > 2 else up * 1.05, n * depth / 2, "metal", true)
		tint = keep
	for sg: float in [1.0, -1.0] if both else [1.0]:
		var o := c if sg > 0.0 else c - n * (depth + 0.04)
		gq(o - r - up, o + r - up, o + r + up, o - r + up, n * sg, paper, pe * 0.62, mode)
		if lod < 2 and t != "":
			var em := size
			if em <= 0.0:
				em = minf(w * 0.78, h * 0.94 / (t.length() * 1.24)) if vertical else minf(h * 0.72, w * 0.88 / maxf(text_width(t, 1.0), 0.1))
			text(t, o + n * sg * 0.05, right * sg, em, em * 0.085, n * sg, ink, ie, vertical, mode)

## Pool of light on a surface: centre, half extents along u and v, normal = u x v side, lifted a little.
func pool(c: Vector3, u: Vector3, v: Vector3, col: Color, e: float) -> void:
	if lod > 1:
		return
	var n := u.cross(v).normalized()
	if n.y < -0.5:
		n = -n
	quad(pools, c - u - v, c + u - v, c + u + v, c - u + v, [n], [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)], [Vector2(e, 0)], Color(col.r, col.g, col.b, 1))

## Four leaning walls between two centred rectangles. UVs are true metres from the middle of each face, so windows stay square.
func taper(w0: float, d0: float, y0: float, w1: float, d1: float, y1: float, s: String, cx := 0.0, cz := 0.0) -> void:
	var st := style(s)
	var sh := Styles.bay(s) * 0.5
	var c := Vector3(cx, 0, cz)
	var u := Vector3.UP
	for k in 4:
		var f: Vector3 = [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)][k]
		var r := Vector3(-f.z, 0, f.x)
		var a0 := (w0 if k % 2 == 0 else d0) * 0.5
		var a1 := (w1 if k % 2 == 0 else d1) * 0.5
		var o0 := (d0 if k % 2 == 0 else w0) * 0.5
		var o1 := (d1 if k % 2 == 0 else w1) * 0.5
		var n := (f + u * (o0 - o1) / maxf(y1 - y0, 0.01)).normalized()
		quad(body, c + f * o0 - r * a0 + u * y0, c + f * o0 + r * a0 + u * y0, c + f * o1 + r * a1 + u * y1, c + f * o1 - r * a1 + u * y1, [n],
			[Vector2(sh - a0, y0), Vector2(sh + a0, y0), Vector2(sh + a1, y1), Vector2(sh - a1, y1)],
			[Vector2(st, flood.x), Vector2(st, flood.x), Vector2(st, flood.y), Vector2(st, flood.y)], _col())

func slope(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, s: String) -> void:
	var st := style(s)
	var l := a.distance_to(b)
	var t := a.distance_to(d)
	quad(body, a, b, c, d, [n], [Vector2(0, 0), Vector2(l, 0), Vector2(l, t), Vector2(0, t)], [Vector2(st, flood.y)], _col())

## Pitched roof over a centred rectangle, with its two gable walls in the current tint. along_z: ridge runs front to back.
func gable(cx: float, cz: float, w: float, d: float, y: float, h: float, along_z: bool, col: Color, s := "tiles", ends := "plaster") -> void:
	var o := Vector3(cx, y, cz)
	var a := Vector3(w / 2, 0, 0) if along_z else Vector3(0, 0, d / 2)
	var l := Vector3(0, 0, d / 2) if along_z else Vector3(w / 2, 0, 0)
	var u := Vector3.UP * h
	for sg: float in [-1.0, 1.0]:
		if ends != "":
			bq(o + l * sg - a, o + l * sg + a, o + l * sg + u, o + l * sg + u, l.normalized() * sg, ends)
	var keep := tint
	tint = col
	for sg: float in [-1.0, 1.0]:
		slope(o + a * sg - l, o + a * sg + l, o + u + l, o + u - l, (a.normalized() * sg * h + Vector3.UP * a.length()).normalized(), s)
	tint = keep

func hip(cx: float, cz: float, w: float, d: float, y: float, h: float, col: Color, s := "tiles") -> void:
	var o := Vector3(cx, y, cz)
	var rx := maxf((w - d) / 2, 0.0)
	var rz := maxf((d - w) / 2, 0.0)
	var u := Vector3.UP * h
	var keep := tint
	tint = col
	for sg: float in [-1.0, 1.0]:
		slope(o + Vector3(-w / 2, 0, sg * d / 2), o + Vector3(w / 2, 0, sg * d / 2), o + u + Vector3(rx, 0, sg * rz), o + u + Vector3(-rx, 0, sg * rz), Vector3(0, d / 2 - rz, sg * h).normalized(), s)
		slope(o + Vector3(sg * w / 2, 0, -d / 2), o + Vector3(sg * w / 2, 0, d / 2), o + u + Vector3(sg * rx, 0, rz), o + u + Vector3(sg * rx, 0, -rz), Vector3(sg * h, w / 2 - rx, 0).normalized(), s)
	tint = keep

func dome(cx: float, cz: float, y: float, r: float, h: float, n: int, s: String, steps := 6) -> void:
	var p := PackedVector2Array()
	for i in steps + 1:
		p.append(Vector2(cos(PI * 0.5 * i / steps) * r, y + sin(PI * 0.5 * i / steps) * h))
	lathe(p, n, s, cx, cz)

func tris() -> int: return (body.i.size() + glow.i.size() + points.i.size() + lattice.i.size() + wires.i.size()) / 3
