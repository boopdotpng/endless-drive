extends RefCounted
## Builds one car body from its proportion tables. Safe to run on a worker thread.
const Kit := preload("res://src/car/visual/mesh_kit.gd")
const Shapes := preload("res://src/car/visual/shapes.gd")
const Details := preload("res://src/car/visual/details.gd")
const RIDE := 0.168        ## Ground sits this far below the car origin at rest.

var k := Kit.new()
var t: Dictionary
var spec: CarSpec
var hw := 0.9
var za := 1.3              ## Axle distance from the middle.
var nose := -2.2
var tail := 2.2
var arch_r := 0.385
var _zs := PackedFloat32Array()
var _foot := PackedVector2Array()   ## Cockpit opening, x by z.
var eye := Vector3(-0.35, 1.0, 0.3) ## Driver's eye.
var wheel_kit: Kit         ## Separate steering wheel mesh, centred at local origin.
var wheel_pos := Vector3.ZERO
var wheel_basis := Basis.IDENTITY
var wiper_kit: Kit         ## Sleek wiper arm + blade mesh, pivot at origin, extending along +X.
var wipers: Array[Dictionary] = []  ## [{pos, basis, px}] for driver & passenger wipers (car space, -RIDE).
var wiper_len := 0.48
var ws_origin := Vector3(0.0, 0.65, -0.70)
var ws_up := Vector3(0.0, 0.55, 0.835)
var ws_size := Vector2(0.70, 0.80)
var hinge := Vector2.ZERO  ## Pop-up pivot (y, z); zero means fixed lamps.
var headlights := Vector3(0.65, 0.55, -2.1)
var is_convertible := false
var roof_kit: Kit          ## Folding soft-top canopy + rear window + headliner & bows (open cars only).
var roof_pivot := Vector3.ZERO
var side_glass_kit: Kit    ## Frameless power side windows that seal against the closed soft top.
var side_glass_pivot := Vector3.ZERO
var mirrors: Array[Dictionary] = [] ## Live reflective glass quads [{center, basis, half, uv_min, uv_max, round}] (car space, -RIDE).
var mirror_mesh: ArrayMesh          ## Combined interior rear-view + left/right wing mirror glass mesh.

const WING_MIRRORS := {
	"wedge": [-0.42, 0.90, 0.84, Vector3(0.095, 0.062, 0.055)],
	"tt": [-0.36, 0.95, 0.80, Vector3(0.095, 0.062, 0.055)],
	"r8": [-0.52, 0.93, 0.86, Vector3(0.095, 0.062, 0.055)],
	"p1": [-0.62, 0.90, 0.84, Vector3(0.09, 0.045, 0.05)],
	"miata": [-0.26, 0.88, 0.70, Vector3(0.08, 0.055, 0.05)],
	"s2000": [-0.16, 0.93, 0.76, Vector3(0.095, 0.062, 0.055)],
	"supra": [-0.30, 0.93, 0.80, Vector3(0.095, 0.062, 0.055)],
	"rx7": [-0.24, 0.89, 0.765, Vector3(0.095, 0.062, 0.055)],
	"r34": [-0.38, 1.0, 0.81, Vector3(0.095, 0.062, 0.055)],
	"e30": [-0.42, 0.975, 0.78, Vector3(0.085, 0.06, 0.05)],
	"ae86": [-0.36, 0.93, 0.76, Vector3(0.08, 0.055, 0.045)],
	"box80": [-0.40, 0.95, 0.72, Vector3(0.07, 0.05, 0.035)],
}

const NS := 40
const CREST := 7.0

static func curve(c: Array, n: float) -> float:
	var m := c.size() / 2
	if n <= c[0]:
		return c[1]
	if n >= c[(m - 1) * 2]:
		return c[(m - 1) * 2 + 1]
	var i := 0
	while c[(i + 1) * 2] < n:
		i += 1
	var x0: float = c[i * 2]
	var y0: float = c[i * 2 + 1]
	var x1: float = c[i * 2 + 2]
	var y1: float = c[i * 2 + 3]
	var h := x1 - x0
	var d := (y1 - y0) / h
	var a := d
	var b := d
	if i > 0:
		var dp: float = (y0 - c[i * 2 - 1]) / (x0 - c[i * 2 - 2])
		a = 0.0 if dp * d <= 0.0 else 2.0 * dp * d / (dp + d)
	if i < m - 2:
		var dn: float = (c[i * 2 + 5] - y1) / (c[i * 2 + 4] - x1)
		b = 0.0 if dn * d <= 0.0 else 2.0 * dn * d / (dn + d)
	var s := (n - x0) / h
	var s2 := s * s
	var s3 := s2 * s
	return y0 * (2 * s3 - 3 * s2 + 1) + h * a * (s3 - 2 * s2 + s) + y1 * (3 * s2 - 2 * s3) + h * b * (s3 - s2)

static func bspline(c: PackedVector2Array, s: float, mirror_end := false) -> Vector2:
	var n := c.size()
	var i := clampi(int(s), 0, n - 2)
	var f := s - i
	var p1 := c[i]
	var p2 := c[i + 1]
	var p0 := c[i - 1] if i > 0 else 2.0 * p1 - p2
	var p3 := c[i + 2] if i < n - 2 else (Vector2(-p1.x, p1.y) if mirror_end else 2.0 * p2 - p1)
	var g := 1.0 - f
	return (p0 * (g * g * g) + p1 * (3 * f * f * f - 6 * f * f + 4) + p2 * (-3 * f * f * f + 3 * f * f + 3 * f + 1) + p3 * (f * f * f)) / 6.0

func station(z: float) -> float:
	if z < -za:
		return (z - nose) / (-za - nose)
	if z < za:
		return 1.0 + (z + za) / (2.0 * za)
	return 2.0 + (z - za) / (tail - za)

## Section control points at z. shrink rounds the nose and tail edges.
func _section(z: float) -> PackedVector2Array:
	var n := station(z)
	var yc := curve(t.hood, n)
	var f := Vector2(curve(t.fx, n) * hw, curve(t.fend, n))
	var s := Vector2(curve(t.cx, n) * hw, curve(t.cy, n))
	var by := curve(t.by, n)
	var lx := curve(t.lx, n) * hw
	var l := Vector2(lx, lerpf(by, s.y, 0.42))
	var b := Vector2(lx - 0.012, by + 0.015)
	var q := lerpf(0.14, 0.5, t.soft)
	var h := Vector2(f.x * 0.55, yc + (f.y - yc) * 0.28)
	var c := PackedVector2Array([Vector2(b.x - 0.07, by), b, l, s.lerp(l, q), s, s.lerp(f, q), f.lerp(s, q), f, f.lerp(h, q * 0.8), h, Vector2(f.x * 0.27, yc + (f.y - yc) * 0.05), Vector2(0, yc)])
	var er: float = t.er
	var e := maxf(er - (z - nose), er - (tail - z)) / er
	if e > 0.0:
		var ins := er * (1.0 - sqrt(maxf(1.0 - minf(e, 1.0) * minf(e, 1.0), 0.0))) * 0.9
		var mid := (by + yc) * 0.5
		for i in c.size():
			c[i].y = move_toward(c[i].y, mid, ins * minf(absf(c[i].y - mid) / 0.12, 1.0))
			c[i].x = maxf(c[i].x - ins * minf(c[i].x / 0.2, 1.0), 0.0)
	return c

func _bow(p: Vector3) -> Vector3:
	var u := absf(p.x) / hw
	var k3 := u * u * sqrt(u)
	var ff := clampf((-za - arch_r - p.z) / maxf(-za - arch_r - nose, 0.01), 0.0, 1.0)
	var fr := clampf((p.z - za - arch_r) / maxf(tail - za - arch_r, 0.01), 0.0, 1.0)
	p.z += t.bowf * k3 * ff * ff * (3.0 - 2.0 * ff) * 0.98 - t.bowr * k3 * fr * fr * (3.0 - 2.0 * fr) * 0.98
	return p

func _find_y(c: PackedVector2Array, y: float) -> float:
	var a := 0.0
	var b := CREST
	for i in 12:
		var m := (a + b) * 0.5
		if bspline(c, m).y < y:
			a = m
		else:
			b = m
	return (a + b) * 0.5

func _find_x(c: PackedVector2Array, x: float) -> float:
	var a := CREST - 0.5
	var b := 11.0
	for i in 12:
		var m := (a + b) * 0.5
		if bspline(c, m, true).x > x:
			a = m
		else:
			b = m
	return (a + b) * 0.5

## Height of the uncut body top at a plan position.
func top_y(x: float, z: float) -> float:
	var c := _section(clampf(z, nose + 0.12, tail - 0.12))
	return bspline(c, _find_x(c, absf(x)), true).y

func _foot_x(z: float) -> float:
	if _foot.is_empty() or z <= _foot[0].y or z >= _foot[_foot.size() - 1].y:
		return 0.0
	for i in _foot.size() - 1:
		if _foot[i + 1].y > z:
			var a := _foot[i]
			var b := _foot[i + 1]
			return lerpf(a.x, b.x, (z - a.y) / maxf(b.y - a.y, 1e-5))
	return 0.0

func build(s: CarSpec) -> Kit:
	spec = s
	t = Shapes.table(s.shape)
	hw = s.width * 0.5
	za = s.wheelbase * 0.5
	nose = -za - t.fo
	tail = nose + s.length
	arch_r = s.radius + 0.042
	_make_foot()
	_shell()
	_cap(true)
	_cap(false)
	_greenhouse()
	_under()
	k.cabin = 1.0
	_cabin()
	k.cabin = 0.0
	Details.add(self)
	_add_turn_signals()
	_build_mirrors()
	return k

func _z_list() -> void:
	var a: Array[float] = [nose, tail]
	var er: float = t.er
	for i in range(1, 7):
		var th := i / 6.0 * PI / 2
		a.append(nose + er * (1.0 - cos(th)))
		a.append(tail - er * (1.0 - cos(th)))
	var z := nose + er
	while z < tail - er:
		a.append(z)
		var near := minf(absf(z - za), absf(z + za))
		z += 0.032 if near < arch_r + 0.17 else 0.07
	for c: float in [-za, za]:
		for i in 21:
			a.append(c - cos(PI * i / 20.0) * arch_r * 0.99999)
		a.append(c - arch_r * 1.0001)
		a.append(c + arch_r * 1.0001)
	for q: Vector2 in [_foot[0], _foot[_foot.size() - 1]]:
		for d: float in [0.001, 0.004, 0.01, 0.02, 0.035]:
			a.append(q.y + (d if q.y < 0.3 and q == _foot[0] else -d))
	a.sort()
	_zs.clear()
	for v in a:
		if _zs.is_empty() or v - _zs[_zs.size() - 1] > 0.00005:
			_zs.append(v)

func _shell() -> void:
	_z_list()
	var p := PackedVector3Array()
	var nu := NS + 1
	for z in _zs:
		var c := _section(z)
		var s0 := 0.0
		var s1 := 11.0
		var ax := -za if z < 0.0 else za
		var dz := absf(z - ax)
		if dz < arch_r:
			s0 = _find_y(c, spec.radius + sqrt(arch_r * arch_r - dz * dz))
		var fx := _foot_x(z)
		if fx > 0.001:
			s1 = _find_x(c, fx)
		for i in nu:
			var u := float(i) / NS
			var q := bspline(c, lerpf(s0, s1, u), true)
			var v := Vector3(q.x, q.y, z)
			# Wheel arch flare.
			var d := Vector2(dz, maxf(q.y - spec.radius, 0.0)).length() - arch_r
			var w: float = t.flare_w
			if d < w * 2.0 and q.x > hw * 0.6:
				var amt: float = lerpf(exp(-d * d / (w * w) * 1.6), 1.0 - smoothstep(w * 0.8, w * 1.05, d), t.box)
				v.x += t.flare * amt * smoothstep(hw * 0.6, hw * 0.85, q.x)
			p.append(_bow(v))
	k.style(Color.WHITE, 0.3, 0.0)
	var cells := k.fill_cells(nu, _zs.size(), Kit.PAINT)
	k.grid(p, nu, _zs.size(), Vector3(0, 0.5, 0), cells, true, true, false)
	# Arch lips and dark liners.
	for ax: float in [-za, za]:
		var ring := PackedVector3Array()
		var liner := PackedVector3Array()
		for j in _zs.size():
			if absf(_zs[j] - ax) < arch_r:
				var e := p[j * nu]
				ring.append_array([e, e - Vector3(0.045, 0, 0)])
				var o := e - Vector3(0, spec.radius, ax)
				liner.append_array([e - Vector3(0.03, 0, 0), Vector3(0.50, e.y, e.z)])
		k.style(Color.WHITE, 0.3)
		k.grid(ring, 2, ring.size() / 2, Vector3(0.9, 3.0, ax), k.fill_cells(2, ring.size() / 2, Kit.PAINT))
		k.style(Color(0.004, 0.004, 0.005), 0.9)
		k.grid(liner, 2, liner.size() / 2, Vector3(0.7, 3.0, ax), k.fill_cells(2, liner.size() / 2, Kit.TRIM))
		var wall: Array[Vector3] = []
		for x: float in [0.49, 0.5]:
			wall.append_array([Vector3(x, 0.12, ax - arch_r), Vector3(x, 0.12, ax + arch_r), Vector3(x, spec.radius + arch_r, ax + arch_r), Vector3(x, spec.radius + arch_r, ax - arch_r)])
		k.hexa(Kit.TRIM, wall)
		# Closes the arch bottom corners down to the sill.
		for e: float in [-1.0, 1.0]:
			var z := ax + e * arch_r
			var c := _section(z)
			var o := bspline(c, 1.0).x - 0.02
			k.hexa(Kit.TRIM, [Vector3(0.5, 0.13, z), Vector3(o, 0.15, z), Vector3(o, 0.15, z + e * 0.01), Vector3(0.5, 0.13, z + e * 0.01),
				Vector3(0.5, spec.radius + 0.1, z), Vector3(o, spec.radius + 0.1, z), Vector3(o, spec.radius + 0.1, z + e * 0.01), Vector3(0.5, spec.radius + 0.1, z + e * 0.01)])

func _cap(front: bool) -> void:
	var z := nose if front else tail
	var c := _section(z)
	var nu := 19
	var nv := 21
	var xf := bspline(c, CREST, true).x
	var yb := bspline(c, 0.0, true).y
	var yc := bspline(c, 11.0, true).y
	var yf := bspline(c, CREST, true).y
	var p := PackedVector3Array()
	for j in nv:
		var v := float(j) / (nv - 1)
		var a := bspline(c, CREST * v, true)
		for i in nu:
			var u := float(i) / (nu - 1)
			var ty := bspline(c, _find_x(c, u * xf), true).y if i > 0 else yc
			var y := (1.0 - u) * lerpf(yb, yc, v) + u * a.y + v * (ty - lerpf(yc, yf, u))
			var q := _bow(Vector3(u * a.x, y, z))
			var bulge: float = curve(t.facef if front else t.facer, v) * (1.0 - pow(u, 5.0)) * minf(1.0, 6.0 * minf(v, 1.0 - v))
			q.z += -bulge if front else bulge
			p.append(q)
	k.style(Color.WHITE, 0.3)
	k.grid(p, nu, nv, Vector3(0, 0.4, 0), k.fill_cells(nu, nv, Kit.PAINT), true, true)

func _plan(d: Array, bow: float, rbow: float, cr: float) -> PackedVector2Array:
	var zf: float = d[0]
	var zr: float = d[1]
	var w: float = d[2]
	var wr: float = d[3]
	return PackedVector2Array([Vector2(0, zf), Vector2(w * 0.55, zf + bow * 0.3), Vector2(w - cr * 0.6, zf + bow - cr * 0.3), Vector2(w, zf + bow + cr * 1.2),
		Vector2(lerpf(w, wr, 0.35), lerpf(zf + bow, zr - rbow, 0.5)), Vector2(wr, zr - rbow - cr * 1.2), Vector2(wr - cr * 0.6, zr - rbow + cr * 0.3), Vector2(wr * 0.55, zr - rbow * 0.3), Vector2(0, zr)])

static func _plan_at(c: PackedVector2Array, s: float) -> Vector2:
	var q := bspline(c, s)
	return Vector2(maxf(q.x, 0.0), q.y)

func _make_foot() -> void:
	var g: Dictionary = t.g
	var ins := 0.03 if not t.open else 0.0
	var b: Array = g.base
	var c := _plan([b[0] + ins, b[1] - ins, b[2] - ins, b[3] - ins], g.bow, g.rbow, g.cr)
	_foot.clear()
	for i in 161:
		var q := _plan_at(c, i / 20.0)
		if _foot.is_empty() or q.y > _foot[_foot.size() - 1].y:
			_foot.append(q)

func _greenhouse() -> void:
	var g: Dictionary = t.g
	var base := _plan(g.base, g.bow, g.rbow, g.cr)
	var roof := _plan(g.roof, g.bow * 0.75, g.rbow * 0.7, g.cr * 0.9)
	var open: bool = t.open
	var a0: float = g.side[0]
	var a1: float = g.side[1]
	var bp: float = g.b
	const FR := 0.035
	var ts: Array[float] = []
	for i in 33:
		ts.append(i * 0.25)
	for v: float in [2.0, 2.0 + FR, a0, a0 - FR, a1, a1 + FR, 6.15, 6.15 - FR] + ([bp - 0.05, bp + 0.05] if bp > 0.0 else []):
		if v <= 8.0:
			ts.append(v)
	ts.sort()
	var vs: Array[float] = [0.0, 0.1, 0.22, 0.27]
	for v: float in [0.45, 0.7, 0.95, 1.2, 1.45, 1.7, 1.95, 2.2, 2.42, 2.47, 2.65, 2.72, 2.78, 2.85, 3.05, 3.3, 3.6, 4.0, 4.5, 5.0, 5.5, 6.0]:
		vs.append(v)
	if open:
		while ts[ts.size() - 1] > 2.01:
			ts.pop_back()
		while vs[vs.size() - 1] > 2.74:
			vs.pop_back()
	var nu := ts.size()
	var nv := vs.size()
	var spine0: float = lerpf(g.roof[0], g.roof[1], 0.35)
	var spine1: float = lerpf(g.roof[0], g.roof[1], 0.75)
	var top := spec.height
	var p := PackedVector3Array()
	p.resize(nu * nv)
	for i in nu:
		var b := _plan_at(base, ts[i])
		var r := _plan_at(roof, ts[i])
		var by := top_y(b.x, b.y) - 0.015
		var hz := clampf((r.y - g.roof[0]) / (g.roof[1] - g.roof[0]), 0.0, 1.0)
		var ry := lerpf(g.yf, g.yr, hz) + 0.012 * 4.0 * hz * (1.0 - hz)
		var sp := Vector2(0, clampf(r.y, spine0, spine1))
		var dir := (b - r).normalized()
		var c3 := PackedVector2Array() # radial distance, height
		var run := b.distance_to(r)
		var ins := r.distance_to(sp)
		var bul: float = g.get("bulge", 0.022)
		var kr := 0.12
		# Ordinates: outward distance from the roof edge (positive) then inward (negative).
		c3.append(Vector2(run, by))
		c3.append(Vector2(run * 0.5 + bul, lerpf(by, ry, 0.5) + bul * 0.6))
		c3.append(Vector2(run * kr + bul * 0.4, lerpf(by, ry, 1.0 - kr) + bul * 0.3))
		c3.append(Vector2(0, ry))
		c3.append(Vector2(-minf(0.09, ins * 0.25), ry + (top - ry) * 0.45))
		c3.append(Vector2(-ins * 0.6, ry + (top - ry) * 0.92))
		c3.append(Vector2(-ins, top))
		for j in nv:
			var q := bspline(c3, vs[j])
			if vs[j] >= 5.99:
				q = c3[6]
			var xz := r + dir * q.x if q.x >= 0.0 else r.lerp(sp, -q.x / maxf(ins, 0.001))
			var bub: float = g.get("bubble", 0.0) * smoothstep(2.9, 4.0, vs[j]) * pow(sin(clampf(absf(xz.x) / 0.46, 0.0, 1.0) * PI), 2.0)
			p[j * nu + i] = Vector3(maxf(xz.x, 0.0), q.y + bub, xz.y)
	var cells := PackedInt32Array()
	var black := PackedInt32Array()
	for j in nv - 1:
		var v := (vs[j] + vs[j + 1]) * 0.5
		for i in nu - 1:
			var u := (ts[i] + ts[i + 1]) * 0.5
			var s := Kit.PAINT
			var ws := u < 2.0
			var sd := u > a0 and u < a1
			var rw := u > 6.15
			var mull := bp > 0.0 and absf(u - bp) < 0.05
			var v_hi := 2.72 if ws else 2.42
			var v_fr := 2.78 if ws else 2.47
			if v < v_fr:
				if (ws or sd or rw) and v > 0.27 and v < v_hi and not mull:
					s = Kit.GLASS
				elif open:
					s = Kit.TRIM if v <= 0.27 else Kit.GLASS
				elif u < 2.0 + FR or (u > a0 - FR and u < a1 + FR) or u > 6.15 - FR:
					s = Kit.TRIM
				if t.roof_black and u > 2.0 + FR and s == Kit.PAINT:
					s = Kit.TRIM
			elif t.roof_black:
				s = Kit.TRIM
			cells.append(s)
			black.append(Kit.SKIP if open or s == Kit.GLASS or v > 5.6 else Kit.TRIM)
	k.style(Color(0.006, 0.006, 0.008), 0.12)
	var mid := Vector3(0, 0.8, (g.roof[0] + g.roof[1]) * 0.5) if not open else Vector3(0, 0.6, 1.5)
	var split := cells.duplicate()
	var only := cells.duplicate()
	for i in cells.size():
		only[i] = cells[i] if cells[i] == Kit.PAINT else Kit.SKIP
		split[i] = cells[i] if cells[i] != Kit.PAINT else Kit.SKIP
	var n := k.grid(p, nu, nv, mid, split, true, false, not open)
	k.style(Color.WHITE, 0.3)
	k.grid(p, nu, nv, mid, only, true, false, not open)
	# Dark lining, seen through the glass. Thin inset keeps first-person sightlines clear.
	if not open:
		var q := PackedVector3Array()
		q.resize(p.size())
		for i in p.size():
			q[i] = p[i] - n[i] * 0.010
			q[i].x = maxf(q[i].x, 0.0)
		k.style(Color(0.01, 0.01, 0.012), 0.9)
		k.grid(q, nu, nv, Vector3(0, 9.0, 0), black, true)
	_setup_windshield(p, nu, ts, vs)
	if open:
		var ws_n := _build_open_ws_frame(p, nu, nv, ts, vs)
		_build_soft_top(p, nu, nv, ts, vs, ws_n)

func _build_open_ws_frame(ws_p: PackedVector3Array, ws_nu: int, ws_nv: int, ws_ts: Array[float], ws_vs: Array[float]) -> Vector3:
	# Continuous, uniform-width 3D convertible windscreen frame (A-pillars + rounded corners + header).
	var bot_c := _ws_sample(ws_p, ws_nu, ws_ts, 0, 0.0)
	var top_c := _ws_sample(ws_p, ws_nu, ws_ts, ws_nv - 1, 0.0)
	var bot_r := _ws_sample(ws_p, ws_nu, ws_ts, 0, 1.9)
	var ws_n := (bot_r - bot_c).cross(top_c - bot_c).normalized()
	if ws_n.z > 0.0:
		ws_n = -ws_n
	var j_corner := ws_nv - 1
	for j in ws_nv:
		if ws_vs[j] >= 2.38:
			j_corner = j
			break
	var u_max: float = ws_ts[ws_ts.size() - 1]
	var path := PackedVector3Array()
	# Left A-pillar (bottom -> upper corner start), planted slightly into the cowl.
	var lb0 := _ws_sample(ws_p, ws_nu, ws_ts, 0, -u_max)
	var lb1 := _ws_sample(ws_p, ws_nu, ws_ts, mini(2, ws_nv - 1), -u_max)
	path.append(lb0 - (lb1 - lb0).normalized() * 0.025)
	for j in range(0, j_corner + 1):
		path.append(_ws_sample(ws_p, ws_nu, ws_ts, j, -u_max))
	# Smooth rounded top-left corner from A-pillar into top header.
	var lc_a := _ws_sample(ws_p, ws_nu, ws_ts, j_corner, -u_max)
	var lc_m := _ws_sample(ws_p, ws_nu, ws_ts, ws_nv - 1, -u_max)
	var lc_b := _ws_sample(ws_p, ws_nu, ws_ts, ws_nv - 1, -(u_max - 0.25))
	for s_i in range(1, 5):
		var f := float(s_i) / 4.0
		path.append(lc_a.lerp(lc_m, f).lerp(lc_m.lerp(lc_b, f), f))
	# Curved top header rail (left -> center -> right).
	for i in range(ws_nu - 2, -1, -1):
		if ws_ts[i] < u_max - 0.26:
			path.append(_ws_sample(ws_p, ws_nu, ws_ts, ws_nv - 1, -ws_ts[i]))
	for i in range(1, ws_nu):
		if ws_ts[i] < u_max - 0.26:
			path.append(_ws_sample(ws_p, ws_nu, ws_ts, ws_nv - 1, ws_ts[i]))
	# Smooth rounded top-right corner from header into right A-pillar.
	var rc_a := _ws_sample(ws_p, ws_nu, ws_ts, ws_nv - 1, u_max - 0.25)
	var rc_m := _ws_sample(ws_p, ws_nu, ws_ts, ws_nv - 1, u_max)
	var rc_b := _ws_sample(ws_p, ws_nu, ws_ts, j_corner, u_max)
	for s_i in range(0, 5):
		var f := float(s_i) / 4.0
		path.append(rc_a.lerp(rc_m, f).lerp(rc_m.lerp(rc_b, f), f))
	# Right A-pillar (upper corner end -> bottom), planted slightly into the cowl.
	for j in range(j_corner - 1, -1, -1):
		path.append(_ws_sample(ws_p, ws_nu, ws_ts, j, u_max))
	var rb0 := _ws_sample(ws_p, ws_nu, ws_ts, 0, u_max)
	var rb1 := _ws_sample(ws_p, ws_nu, ws_ts, mini(2, ws_nv - 1), u_max)
	path.append(rb0 - (rb1 - rb0).normalized() * 0.025)
	# Section coords: x = outward along ws_n (+ front/exterior, - cabin/interior), y = outward away from glass.
	var outer_sect := PackedVector2Array([
		Vector2(0.002, -0.008), Vector2(0.015, -0.004), Vector2(0.021, 0.012), Vector2(0.018, 0.030),
		Vector2(0.006, 0.040), Vector2(-0.008, 0.038), Vector2(-0.008, -0.008),
	])
	var inner_path := PackedVector3Array()
	for pt in path:
		inner_path.append(pt - ws_n * 0.016)
	var inner_sect := PackedVector2Array([
		Vector2(0.010, -0.010), Vector2(0.010, 0.036), Vector2(-0.004, 0.032),
		Vector2(-0.010, 0.014), Vector2(-0.006, -0.004), Vector2(0.004, -0.010),
	])
	var gasket_sect := PackedVector2Array([
		Vector2(0.008, -0.014), Vector2(0.008, 0.003), Vector2(-0.008, 0.003), Vector2(-0.008, -0.014),
	])
	k.cabin = 0.0
	k.style(Color.WHITE, 0.28, 0.0)
	k.sweep(Kit.PAINT, path, outer_sect, ws_n, false)
	k.style(Color(0.007, 0.007, 0.009), 0.65, 0.0)
	k.sweep(Kit.TRIM, path, gasket_sect, ws_n, false)
	k.cabin = 1.0
	k.style(Color(0.014, 0.014, 0.017), 0.72, 0.0)
	k.sweep(Kit.TRIM, inner_path, inner_sect, ws_n, false)
	k.cabin = 0.0
	return ws_n

func _build_soft_top(ws_p: PackedVector3Array, ws_nu: int, ws_nv: int, ws_ts: Array[float], _ws_vs: Array[float], ws_n: Vector3) -> void:
	is_convertible = true
	roof_kit = Kit.new()
	side_glass_kit = Kit.new()
	var g: Dictionary = t.g
	var ws_base := _plan(g.base, g.bow, g.rbow, g.cr)
	var ws_roof := _plan(g.roof, g.bow * 0.75, g.rbow * 0.7, g.cr * 0.9)
	var zr_base: float = g.base[1] + 0.16
	var zr_roof: float = g.base[1] - 0.03
	var wr_base: float = g.base[3] * 1.02
	var wr_roof: float = g.roof[3] * 1.02
	var st_base := _plan([g.base[0], zr_base, g.base[2], wr_base], g.bow, g.rbow * 1.15, g.cr * 1.1)
	var st_roof := _plan([g.roof[0], zr_roof, g.roof[2], wr_roof], g.bow * 0.75, g.rbow * 0.85, g.cr * 1.0)
	var piv_z: float = g.base[1] + 0.04
	var piv_y: float = top_y(0.0, piv_z) - 0.02
	roof_pivot = Vector3(0.0, piv_y - RIDE, piv_z)
	var belt_z: float = lerpf(g.base[0], g.base[1], 0.55)
	var belt_y: float = top_y(g.base[2] * 0.96, belt_z) - 0.015
	side_glass_pivot = Vector3(0.0, belt_y - RIDE, 0.0)
	const U_A := 2.0
	const U_SAIL := 4.65
	const U_RW := 6.42
	const FR_RW := 0.065
	const FR_SAIL := 0.05
	var raw_ts: Array[float] = []
	for i in 33:
		raw_ts.append(i * 0.25)
	for v: float in [U_A, U_SAIL - FR_SAIL, U_SAIL, U_SAIL + FR_SAIL, U_RW - FR_RW, U_RW]:
		raw_ts.append(v)
	raw_ts.sort()
	var ts: Array[float] = []
	for v in raw_ts:
		if ts.is_empty() or v - ts[ts.size() - 1] > 0.002:
			ts.append(v)
	var vs: Array[float] = [0.0, 0.14, 0.35, 0.50, 0.58, 0.85, 1.15, 1.45, 1.75, 2.05, 2.18, 2.26, 2.50, 2.74, 2.85, 3.05, 3.30, 3.65, 4.05, 4.50, 5.00, 5.50, 6.0]
	var nu := ts.size()
	var nv := vs.size()
	var j_hdr := vs.find(2.85)
	var hdr_up := Vector3.RIGHT.cross(ws_n).normalized()
	var hdr_off := hdr_up * 0.028 - ws_n * 0.006
	var top_h: float = maxf(spec.height + 0.052, g.yf + 0.072)
	var spine0: float = lerpf(g.roof[0], zr_roof, 0.30)
	var spine1: float = lerpf(g.roof[0], zr_roof, 0.78)
	var p := PackedVector3Array()
	p.resize(nu * nv)
	for i in nu:
		var u := ts[i]
		var blend := smoothstep(U_A, U_A + 1.1, u)
		var b := _plan_at(ws_base, u).lerp(_plan_at(st_base, u), blend)
		var r := _plan_at(ws_roof, u).lerp(_plan_at(st_roof, u), blend)
		var by := top_y(b.x, b.y) - 0.016
		var hz := clampf((r.y - g.roof[0]) / maxf(zr_roof - g.roof[0], 0.01), 0.0, 1.0)
		var ry: float = lerpf(g.yf + 0.018, g.yr + 0.024, hz) + 0.016 * 4.0 * hz * (1.0 - hz)
		var sp := Vector2(0.0, clampf(r.y, spine0, spine1))
		var dir := (b - r).normalized()
		var run := b.distance_to(r)
		var ins := r.distance_to(sp)
		var bul := 0.018
		var kr := 0.14
		var c3 := PackedVector2Array([
			Vector2(run, by),
			Vector2(run * 0.5 + bul, lerpf(by, ry, 0.5) + bul * 0.5),
			Vector2(run * kr + bul * 0.35, lerpf(by, ry, 1.0 - kr) + bul * 0.25),
			Vector2(0.0, ry),
			Vector2(-minf(0.09, ins * 0.25), ry + (top_h - ry) * 0.48),
			Vector2(-ins * 0.60, ry + (top_h - ry) * 0.93),
			Vector2(-ins, top_h),
		])
		for j in nv:
			var vj := vs[j]
			var q := bspline(c3, vj)
			if vj >= 5.99:
				q = c3[6]
			var xz := r + dir * q.x if q.x >= 0.0 else r.lerp(sp, -q.x / maxf(ins, 0.001))
			var crown_k := smoothstep(2.85, 3.65, vj)
			var z_frac := clampf((xz.y - g.roof[0]) / maxf(zr_roof - g.roof[0], 0.01), 0.0, 1.0)
			var bow_lift := (0.012 * sin(z_frac * PI)
				+ 0.0055 * exp(-pow((z_frac - 0.45) / 0.055, 2.0))
				+ 0.0045 * exp(-pow((z_frac - 0.92) / 0.060, 2.0))) * crown_k
			p[j * nu + i] = Vector3(maxf(xz.x, 0.0), q.y + bow_lift, xz.y)
		# Pin the front soft-top lip flush onto the top-rear crest of the solid windscreen header frame.
		if u <= U_A + 0.85:
			var hdr := _ws_sample(ws_p, ws_nu, ws_ts, ws_nv - 1, minf(u, U_A))
			var delta := (hdr + hdr_off) - p[j_hdr * nu + i]
			var u_k := 1.0 - smoothstep(U_A, U_A + 0.85, u)
			for j in nv:
				var v_k := 1.0 - smoothstep(2.85, 4.05, vs[j])
				var pt := p[j * nu + i] + delta * (u_k * v_k)
				pt.x = maxf(pt.x, 0.0)
				p[j * nu + i] = pt
	var ncells := (nu - 1) * (nv - 1)
	var canvas_cells := PackedInt32Array()
	var rubber_cells := PackedInt32Array()
	var glass_cells := PackedInt32Array()
	var liner_cells := PackedInt32Array()
	var side_cells := PackedInt32Array()
	canvas_cells.resize(ncells); canvas_cells.fill(Kit.SKIP)
	rubber_cells.resize(ncells); rubber_cells.fill(Kit.SKIP)
	glass_cells.resize(ncells); glass_cells.fill(Kit.SKIP)
	liner_cells.resize(ncells); liner_cells.fill(Kit.SKIP)
	side_cells.resize(ncells); side_cells.fill(Kit.SKIP)
	for j in nv - 1:
		var v := (vs[j] + vs[j + 1]) * 0.5
		for i in nu - 1:
			var u := (ts[i] + ts[i + 1]) * 0.5
			var ci := j * (nu - 1) + i
			if u < U_A and v < 2.85:
				continue
			if u >= U_A and u < U_SAIL and v < 2.74:
				side_cells[ci] = Kit.GLASS
				continue
			if u >= U_A and u < U_SAIL and v < 2.85:
				rubber_cells[ci] = Kit.TRIM
				liner_cells[ci] = Kit.TRIM
				continue
			if u < U_A and v < 3.05:
				rubber_cells[ci] = Kit.TRIM
				liner_cells[ci] = Kit.TRIM
				continue
			if u >= U_SAIL and v < 0.14:
				rubber_cells[ci] = Kit.TRIM
				continue
			if u >= U_RW and v >= 0.58 and v < 2.18:
				glass_cells[ci] = Kit.GLASS
				continue
			if u >= U_RW - FR_RW and v >= 0.50 and v < 2.26:
				rubber_cells[ci] = Kit.TRIM
				liner_cells[ci] = Kit.TRIM
				continue
			if u >= U_SAIL and u < U_SAIL + FR_SAIL and v < 2.85:
				rubber_cells[ci] = Kit.TRIM
				liner_cells[ci] = Kit.TRIM
				continue
			canvas_cells[ci] = Kit.TRIM
			liner_cells[ci] = Kit.TRIM
	var mid := Vector3(0.0, 0.55, (g.roof[0] + zr_roof) * 0.5)
	roof_kit.cabin = 0.0
	roof_kit.style(Color(0.018, 0.019, 0.024), 0.90, 0.0)
	var n := roof_kit.grid(p, nu, nv, mid, canvas_cells, true, false, true)
	roof_kit.style(Color(0.007, 0.007, 0.009), 0.62, 0.0)
	roof_kit.grid(p, nu, nv, mid, rubber_cells, true, false, true)
	roof_kit.style(Color(0.006, 0.006, 0.008), 0.10, 0.0)
	roof_kit.grid(p, nu, nv, mid, glass_cells, true, false, true)
	# Subtle exterior stitched rain-gutter seam welts along both roof flanks.
	var j_seam := vs.find(3.05)
	var seam_pts := PackedVector3Array()
	for i in nu:
		if ts[i] >= U_A - 0.1 and ts[i] <= 5.85:
			seam_pts.append(p[j_seam * nu + i] + n[j_seam * nu + i] * 0.002)
	if seam_pts.size() >= 2:
		roof_kit.style(Color(0.008, 0.008, 0.010), 0.85, 0.0)
		roof_kit.sweep(Kit.TRIM, seam_pts, Kit.circle(Vector2.ZERO, Vector2(0.0045, 0.0045), 6), Vector3.UP, true)
	# Inner dark charcoal cloth headliner (lit softly by cabin glow at night).
	var q := PackedVector3Array()
	q.resize(p.size())
	for idx in p.size():
		q[idx] = p[idx] - n[idx] * 0.015
		q[idx].x = maxf(q[idx].x, 0.0)
	roof_kit.cabin = 1.0
	roof_kit.style(Color(0.022, 0.021, 0.025), 0.95, 0.0)
	roof_kit.grid(q, nu, nv, Vector3(0.0, 9.0, 0.0), liner_cells, true, false, true)
	# Interior folding roof-frame rib bows & side linkage bars for first-person cockpit richness.
	roof_kit.style(Color(0.034, 0.036, 0.042), 0.45, 0.35)
	var bow_sect := Kit.circle(Vector2.ZERO, Vector2(0.0085, 0.0085), 8)
	for frac: float in [0.45, 0.88]:
		var bz := lerpf(g.roof[0], zr_roof, frac)
		var bw := lerpf(g.roof[2], wr_roof, frac) - 0.055
		var bow_pts := PackedVector3Array()
		for k_i in 13:
			var a := lerpf(-1.0, 1.0, float(k_i) / 12.0)
			var bx := a * bw
			var arch := 1.0 - a * a
			var ry_b := lerpf(g.yf, g.yr + 0.018, frac) + 0.016 * 4.0 * frac * (1.0 - frac)
			var by_b := lerpf(ry_b, top_h, 0.25 + 0.72 * arch) + 0.012 * sin(frac * PI) - 0.024
			bow_pts.append(Vector3(bx, by_b, bz))
		roof_kit.sweep(Kit.TRIM, bow_pts, bow_sect, Vector3.BACK, false)
	var rail_pts := PackedVector3Array()
	for i in nu:
		if ts[i] >= U_A and ts[i] <= U_SAIL + 0.15:
			var pt := q[j_hdr * nu + i]
			rail_pts.append(Vector3(maxf(pt.x - 0.016, 0.0), pt.y - 0.006, pt.z))
	if rail_pts.size() >= 2:
		roof_kit.sweep(Kit.TRIM, rail_pts, Kit.circle(Vector2.ZERO, Vector2(0.007, 0.007), 6), Vector3.UP, true)
	# Front interior latch header bar + twin sleek gunmetal top latches tucked flush against the header.
	var hdr_pts := PackedVector3Array()
	for i in nu:
		if ts[i] <= U_A:
			var pt := q[j_hdr * nu + i]
			hdr_pts.append(Vector3(pt.x, pt.y + 0.002, pt.z + 0.015))
	if hdr_pts.size() >= 2:
		roof_kit.style(Color(0.016, 0.016, 0.020), 0.55, 0.1)
		roof_kit.sweep(Kit.TRIM, hdr_pts, Kit.circle(Vector2.ZERO, Vector2(0.008, 0.008), 6), Vector3.BACK, true)
	roof_kit.style(Color(0.055, 0.060, 0.070), 0.32, 0.72)
	var latch_hdr := _ws_sample(ws_p, ws_nu, ws_ts, ws_nv - 1, 0.95)
	var latch_pos := latch_hdr + hdr_up * 0.016 - ws_n * 0.024
	roof_kit.box(Kit.TRIM, Vector3(0.26, latch_pos.y, latch_pos.z), Vector3(0.024, 0.006, 0.014), true)
	roof_kit.cabin = 0.0
	# Frameless side door windows (tucked slightly inside the weatherstrip rail).
	var sg := PackedVector3Array()
	sg.resize(p.size())
	for idx in p.size():
		sg[idx] = p[idx] - n[idx] * 0.004
		sg[idx].x = maxf(sg[idx].x, 0.0)
	side_glass_kit.style(Color(0.006, 0.006, 0.008), 0.10, 0.0)
	side_glass_kit.grid(sg, nu, nv, mid, side_cells, true, false, false)

func _ws_sample(p: PackedVector3Array, nu: int, ts: Array[float], j: int, signed_u: float) -> Vector3:
	var au := clampf(absf(signed_u), 0.0, ts[ts.size() - 1])
	var i := 0
	while i + 1 < ts.size() and ts[i + 1] < au:
		i += 1
	var span := maxf(ts[mini(i + 1, ts.size() - 1)] - ts[i], 1e-5)
	var f := clampf((au - ts[i]) / span, 0.0, 1.0)
	var pt := p[j * nu + i].lerp(p[j * nu + mini(i + 1, nu - 1)], f)
	if signed_u < 0.0:
		pt.x = -pt.x
	return pt

func _setup_windshield(p: PackedVector3Array, nu: int, ts: Array[float], vs: Array[float]) -> void:
	var j_bot := 0
	var j_top := vs.size() - 1
	for j in vs.size():
		if absf(vs[j] - 0.27) < 0.02:
			j_bot = j
		if absf(vs[j] - 2.72) < 0.03:
			j_top = j
	var bot_c := _ws_sample(p, nu, ts, j_bot, 0.0)
	var top_c := _ws_sample(p, nu, ts, j_top, 0.0)
	var bot_r := _ws_sample(p, nu, ts, j_bot, 1.92)
	ws_origin = bot_c - Vector3(0.0, RIDE, 0.0)
	ws_up = (top_c - bot_c).normalized()
	ws_size = Vector2(maxf(bot_r.x, 0.45), maxf(bot_c.distance_to(top_c), 0.45))
	wiper_len = clampf(minf(ws_size.y * 0.65, ws_size.x * 0.78), 0.36, 0.54)
	wipers.clear()
	for cfg: Array in [[-0.95, 0.020], [0.14, -0.004]]:
		var u_piv: float = cfg[0]
		var stagger: float = cfg[1]
		var p0 := _ws_sample(p, nu, ts, j_bot, u_piv)
		var p_r := _ws_sample(p, nu, ts, j_bot, minf(u_piv + 0.82, 1.90))
		var p_u := _ws_sample(p, nu, ts, j_top, u_piv)
		var ex := (p_r - p0).normalized()
		var ey_raw := (p_u - p0).normalized()
		var ez := ex.cross(ey_raw).normalized() # Points inward toward cabin; -ez is outward.
		var ey := ez.cross(ex).normalized()
		var pos := p0 - Vector3(0.0, RIDE, 0.0) - ez * 0.020 + ey * stagger
		wipers.append({"pos": pos, "basis": Basis(ex, ey, ez), "px": p0.x})
	wiper_kit = _build_wiper(wiper_len)

func _build_wiper(length: float) -> Kit:
	var wk := Kit.new()
	# Sleek 1986 matte-black pivot cap, slender arm, and bowed rubber squeegee blade along +X.
	wk.style(Color(0.014, 0.014, 0.017), 0.48, 0.25)
	wk.blob(Kit.TRIM, Vector3(0.0, 0.0, -0.004), Vector3(0.015, 0.015, 0.010), 0.6, false, Basis.IDENTITY, 10, 6)
	var arm_pts := PackedVector3Array()
	var blade_pts := PackedVector3Array()
	for i in 7:
		var f := float(i) / 6.0
		var bow := -0.012 * sin(f * PI)
		arm_pts.append(Vector3(lerpf(0.0, length * 0.62, f), 0.003 * sin(f * PI), bow - 0.009))
	for i in 9:
		var f := float(i) / 8.0
		var bow := -0.014 * sin(f * PI)
		blade_pts.append(Vector3(lerpf(length * 0.16, length, f), 0.0, bow - 0.002))
	var arm_sect := PackedVector2Array([Vector2(-0.004, -0.003), Vector2(0.004, -0.003), Vector2(0.004, 0.003), Vector2(-0.004, 0.003)])
	wk.sweep(Kit.TRIM, arm_pts, arm_sect, Vector3.UP, false)
	wk.style(Color(0.008, 0.008, 0.010), 0.72, 0.0)
	var blade_sect := PackedVector2Array([Vector2(-0.0045, -0.006), Vector2(0.0045, -0.006), Vector2(0.0025, 0.006), Vector2(-0.0025, 0.006)])
	wk.sweep(Kit.TRIM, blade_pts, blade_sect, Vector3.UP, false)
	return wk

func _under() -> void:
	k.style(Color(0.008, 0.008, 0.009), 0.85)
	var p := PackedVector3Array()
	var zs := PackedFloat32Array([nose + 0.12, -za - 0.4, -za + 0.4, 0.0, za - 0.4, za + 0.4, tail - 0.1])
	for z in zs:
		var y := curve(t.by, station(z)) + 0.012
		p.append(Vector3(-0.55, y, z))
		p.append(Vector3(0.55, y, z))
	k.grid(p, 2, zs.size(), Vector3(0, 2, 0), k.fill_cells(2, zs.size(), Kit.TRIM), false)
	for r: Vector2 in [Vector2(nose + 0.2, -za - arch_r), Vector2(-za + arch_r, za - arch_r), Vector2(za + arch_r, tail - 0.18)]:
		var q := PackedVector3Array()
		for i in 5:
			var z := lerpf(r.x, r.y, i / 4.0)
			var y := curve(t.by, station(z)) + 0.012
			q.append(Vector3(0.5, y, z))
			q.append(_bow(Vector3(curve(t.lx, station(z)) * hw - 0.06, y, z)))
		k.grid(q, 2, 5, Vector3(0.6, 2, 0), k.fill_cells(2, 5, Kit.TRIM))

func _cabin() -> void:
	var g: Dictionary = t.g
	var open: bool = t.open
	var b: Array = g.base
	var c := _plan([b[0] + 0.03, b[1] - 0.03, b[2] - 0.03, b[3] - 0.03], g.bow, g.rbow, g.cr)
	if open:
		c = _plan(b, g.bow, g.rbow, g.cr)
	var p := PackedVector3Array()
	var nu := 33
	for i in nu:
		var q := _plan_at(c, i / 4.0)
		var y := top_y(q.x, q.y)
		var inw := Vector3(-0.045 if q.x > 0.1 else 0.0, 0, 0.05 if i < 9 else (-0.05 if i > 23 else 0.0))
		var e := Vector3(q.x, y - 0.004, q.y)
		p.append(e)
		p.append(e + Vector3(0, 0.014, 0) + inw * 0.4)
		p.append(e + inw + Vector3(0, -0.005, 0))
		p.append(e + inw * 1.6 + Vector3(0, -0.12, 0))
		p.append(Vector3(maxf(q.x - 0.1, 0.0), 0.24, q.y + inw.z * 1.5))
	k.style(Color(0.02, 0.02, 0.023), 0.75)
	k.grid(p, 5, nu, Vector3(3.0, -2.0, 0.2), k.fill_cells(5, nu, Kit.TRIM))
	k.box(Kit.TRIM, Vector3(0, 0.24, (b[0] + b[1]) * 0.5), Vector3(0.62, 0.02, (b[1] - b[0]) * 0.5 - 0.05))
	# Dash, console, seats, wheel. Driver sits left.
	var zd: float = b[0] + g.bow + (0.26 if not open else 0.16)
	var dash_y := top_y(0.0, b[0] + 0.05)
	var hip := zd + 0.60 if not open else minf(zd + 0.60, b[1] - 0.50)
	k.style(Color(0.014, 0.014, 0.017), 0.7)
	k.hexa(Kit.TRIM, [Vector3(-0.6, 0.5, b[0] + 0.12), Vector3(0.6, 0.5, b[0] + 0.12), Vector3(0.62, 0.55, zd + 0.12), Vector3(-0.62, 0.55, zd + 0.12),
		Vector3(-0.5, dash_y - 0.02, b[0] + 0.10), Vector3(0.5, dash_y - 0.02, b[0] + 0.10), Vector3(0.62, dash_y + 0.01, zd), Vector3(-0.62, dash_y + 0.01, zd)], false)
	k.box(Kit.TRIM, Vector3(0, 0.42, zd + 0.5), Vector3(0.1, 0.13, 0.55))
	k.blob(Kit.TRIM, Vector3(-0.35, dash_y + 0.032, zd - 0.030), Vector3(0.185, 0.060, 0.115), 0.55, false)
	# Recessed instrument faceplate and 1986 center console cassette/EQ stereo deck.
	k.style(Color(0.007, 0.008, 0.010), 0.35)
	k.box(Kit.TRIM, Vector3(-0.35, dash_y + 0.022, zd + 0.098), Vector3(0.142, 0.038, 0.004), false)
	k.box(Kit.TRIM, Vector3(0.0, dash_y - 0.036, zd + 0.096), Vector3(0.094, 0.033, 0.005), false)
	k.style(Color(0.003, 0.003, 0.004), 0.72)
	k.box(Kit.TRIM, Vector3(-0.004, dash_y - 0.054, zd + 0.1008), Vector3(0.044, 0.0055, 0.0018), false)
	k.style(Color(0.24, 0.25, 0.28), 0.28, 0.85)
	k.box(Kit.TRIM, Vector3(-0.004, dash_y - 0.0475, zd + 0.1012), Vector3(0.046, 0.0012, 0.0012), false)
	for kx: float in [-0.076, 0.076]:
		k.blob(Kit.TRIM, Vector3(kx, dash_y - 0.036, zd + 0.104), Vector3(0.009, 0.009, 0.008), 0.65, false, Basis.IDENTITY, 8, 5)
	# Sleek interior rear-view mirror mounted under the windscreen header centre, angled gently toward the driver.
	var mir_y: float = g.yf - 0.062
	var ws_y_bot := top_y(0.0, b[0])
	var ws_frac := clampf((g.yf - mir_y) / maxf(g.yf - ws_y_bot, 0.25), 0.0, 0.40)
	var mir_z: float = lerpf(g.roof[0], b[0], ws_frac) + 0.026
	var mir_rot := Basis(Vector3.UP, -0.14) * Basis(Vector3.RIGHT, 0.035)
	k.style(Color(0.014, 0.014, 0.017), 0.5)
	k.tube(Kit.TRIM, Vector3(0.0, g.yf - 0.012, g.roof[0] + 0.006), Vector3(0.0, mir_y + 0.008, mir_z - 0.004), 0.006, false, 6)
	k.blob(Kit.TRIM, Vector3(0.0, mir_y, mir_z), Vector3(0.094, 0.022, 0.011), 0.42, false, mir_rot, 12, 7)
	# Dark backing recessed behind the live reflective glass surface (added in _build_mirrors).
	k.style(Color(0.018, 0.020, 0.024), 0.35, 0.2)
	k.box(Kit.TRIM, Vector3(0.0, mir_y, mir_z) + mir_rot * Vector3(0.0, 0.0, 0.0095), Vector3(0.084, 0.017, 0.0012), false, mir_rot)
	mirrors.clear()
	mirrors.append({
		"name": "center",
		"center": Vector3(0.0, mir_y - RIDE, mir_z) + mir_rot * Vector3(0.0, 0.0, 0.0124),
		"basis": mir_rot,
		"half": Vector2(0.084, 0.0175),
		"uv_min": Vector2(0.30, 0.31),
		"uv_max": Vector2(0.70, 0.67),
		"round": false,
	})
	k.style(t.seat, 0.75)
	var back := minf(spec.height - 0.19, 1.0)
	var yf: float = g.yf
	var eye_y: float = minf(spec.height - 0.21, yf - 0.155) if not open else yf - 0.13
	eye_y = maxf(eye_y, dash_y + 0.19)
	eye = Vector3(-0.35, eye_y - RIDE, hip + 0.06)
	for x: float in [-0.35, 0.35]:
		var tilt := Basis(Vector3.RIGHT, 0.32)
		k.blob(Kit.TRIM, Vector3(x, 0.36, hip - 0.08), Vector3(0.23, 0.09, 0.27), 0.45, false)
		k.blob(Kit.TRIM, Vector3(x, lerpf(0.4, back, 0.45), hip + 0.24), Vector3(0.22, (back - 0.38) * 0.5, 0.075), 0.45, false, tilt)
		k.blob(Kit.TRIM, Vector3(x, back - 0.03, hip + 0.35), Vector3(0.12, 0.085, 0.05), 0.5, false, tilt)
	# Steering column shroud and separate animated steering wheel mesh.
	var wc := Vector3(-0.35, dash_y - 0.048, zd + 0.22)
	var wb := Basis(Vector3.RIGHT, -0.4)
	k.style(Color(0.016, 0.016, 0.019), 0.6)
	k.tube(Kit.TRIM, wc - wb.z * 0.21, wc - wb.z * 0.025, 0.033, false, 10)
	wheel_pos = wc - Vector3(0, RIDE, 0)
	wheel_basis = wb
	wheel_kit = _build_steering_wheel(spec.shape != "box80")
	# Instrument cluster: subtle backlit dial rings + 8-segment 1986 digital RPM bar + console tuner strip.
	var gz := zd + 0.104
	k.style(Color(0, 0, 0, 0), 0.65, 0.0)
	for cx: float in [-0.415, -0.285]:
		_dial_ring(Vector3(cx, dash_y + 0.016, gz), 0.024, 0.0185, 16)
	for i in 8:
		var bx := lerpf(-0.435, -0.265, float(i) / 7.0)
		var thresh := 0.08 + float(i) * 0.115
		k.style(Color(0, 0, 0, 0), 0.95, thresh)
		k.box(Kit.LIGHT, Vector3(bx, dash_y + 0.048, gz), Vector3(0.009, 0.0045, 0.0018), false)
	# Cobalt-blue high-beam telltale indicator pip between the dials (UV.y = 3.0).
	k.cabin = 3.0
	k.style(Color(0, 0, 0, 0), 1.0, 0.0)
	k.box(Kit.LIGHT, Vector3(-0.35, dash_y + 0.028, gz), Vector3(0.0055, 0.0038, 0.0016), false)
	# Crisp green left/right turn-signal arrow telltales flanking the dash cluster (UV.y = 4.0 / 5.0).
	_signal_arrow(Vector3(-0.456, dash_y + 0.046, gz + 0.0014), -1.0, 4.0)
	_signal_arrow(Vector3(-0.244, dash_y + 0.046, gz + 0.0014), 1.0, 5.0)
	k.cabin = 1.0
	# 1986 VFD stereo spectrum EQ display panel + warm cassette play indicator LED.
	_eq_panel(Vector3(0.0, dash_y - 0.024, zd + 0.1022), 0.056, 0.017)
	k.style(Color(0, 0, 0, 0), 0.60, 0.0)
	k.box(Kit.LIGHT, Vector3(0.050, dash_y - 0.054, zd + 0.1020), Vector3(0.0035, 0.0025, 0.0012), false)
	k.style(Color.BLACK, 0.5)

func _eq_panel(c: Vector3, hw_p: float, hh_p: float) -> void:
	# Single crisp quad facing +Z: UV = (0, 2.0) marks stereo EQ, UV2 = (u, v) in 0..1.
	var base := k.verts[Kit.LIGHT].size()
	var corners := [
		[Vector3(c.x - hw_p, c.y - hh_p, c.z), Vector2(0.0, 0.0)],
		[Vector3(c.x + hw_p, c.y - hh_p, c.z), Vector2(1.0, 0.0)],
		[Vector3(c.x + hw_p, c.y + hh_p, c.z), Vector2(1.0, 1.0)],
		[Vector3(c.x - hw_p, c.y + hh_p, c.z), Vector2(0.0, 1.0)],
	]
	for item: Array in corners:
		k.verts[Kit.LIGHT].append(item[0])
		k.norms[Kit.LIGHT].append(Vector3.BACK)
		k.cols[Kit.LIGHT].append(Color(0, 0, 0, 0))
		k.uvs[Kit.LIGHT].append(Vector2(0.0, 2.0))
		k.uv2s[Kit.LIGHT].append(item[1])
	k.tri(Kit.LIGHT, base, base + 2, base + 1)
	k.tri(Kit.LIGHT, base, base + 3, base + 2)

func _signal_arrow(c: Vector3, dir: float, uv_y: float) -> void:
	# Crisp 1986 emerald-green left/right arrow telltale facing +Z (triangle head + short tail stem).
	var pts := [
		c + Vector3(dir * 0.0118, 0.0, 0.0),          # 0: tip
		c + Vector3(dir * 0.0008, 0.0082, 0.0),       # 1: top barb
		c + Vector3(dir * 0.0008, -0.0082, 0.0),      # 2: bottom barb
		c + Vector3(dir * 0.0008, 0.0032, 0.0),       # 3: stem top-front
		c + Vector3(-dir * 0.0092, 0.0032, 0.0),      # 4: stem top-back
		c + Vector3(-dir * 0.0092, -0.0032, 0.0),     # 5: stem bot-back
		c + Vector3(dir * 0.0008, -0.0032, 0.0),      # 6: stem bot-front
	]
	var base := k.verts[Kit.LIGHT].size()
	for pt: Vector3 in pts:
		k.verts[Kit.LIGHT].append(pt)
		k.norms[Kit.LIGHT].append(Vector3.BACK)
		k.cols[Kit.LIGHT].append(Color(0, 0, 0, 0))
		k.uvs[Kit.LIGHT].append(Vector2(0.0, uv_y))
		k.uv2s[Kit.LIGHT].append(Vector2(1.0, 0.0))
	if dir > 0.0:
		k.tri(Kit.LIGHT, base + 0, base + 2, base + 1)
		k.tri(Kit.LIGHT, base + 4, base + 3, base + 6)
		k.tri(Kit.LIGHT, base + 4, base + 6, base + 5)
	else:
		k.tri(Kit.LIGHT, base + 0, base + 1, base + 2)
		k.tri(Kit.LIGHT, base + 3, base + 4, base + 5)
		k.tri(Kit.LIGHT, base + 3, base + 5, base + 6)

func _add_turn_signals() -> void:
	# Dedicated slim amber corner indicator lenses for cars whose Details pass did not already include them.
	# UV2.x = 2.0 tells lights.gdshader to treat them as amber turn-signal lenses (dark smoked amber when off).
	var sh := spec.shape
	k.cabin = 0.0
	k.flag = 0.0
	k.style(Color(0, 0, 0, 0), 2.0, 0.0)
	var front_rects := {
		"wedge": [0.60, 0.390, 0.75, 0.412],
		"tt": [0.66, 0.548, 0.74, 0.595],
		"r8": [0.74, 0.515, 0.835, 0.555],
		"p1": [0.70, 0.615, 0.79, 0.675],
		"s2000": [0.71, 0.565, 0.785, 0.625],
		"supra": [0.70, 0.535, 0.785, 0.595],
		"r34": [0.72, 0.575, 0.785, 0.665],
	}
	var rear_rects := {
		"wedge": [0.58, 0.654, 0.775, 0.680],
		"tt": [0.62, 0.570, 0.77, 0.596],
		"r8": [0.64, 0.646, 0.815, 0.662],
		"p1": [0.66, 0.530, 0.78, 0.575],
		"miata": [0.64, 0.548, 0.715, 0.596],
		"s2000": [0.68, 0.648, 0.76, 0.676],
		"supra": [0.66, 0.612, 0.785, 0.640],
		"rx7": [0.66, 0.615, 0.755, 0.650],
		"r34": [0.66, 0.660, 0.78, 0.692],
	}
	if front_rects.has(sh):
		var r: Array = front_rects[sh]
		k.patch(Kit.LIGHT, Kit.FRONT, Kit.round_poly(PackedVector2Array([Vector2(r[0], r[1]), Vector2(r[2], r[1]), Vector2(r[2], r[3]), Vector2(r[0], r[3])]), 0.006, 0.04), 0.009, 0.0, true)
	if rear_rects.has(sh):
		var r: Array = rear_rects[sh]
		k.patch(Kit.LIGHT, Kit.REAR, Kit.round_poly(PackedVector2Array([Vector2(r[0], r[1]), Vector2(r[2], r[1]), Vector2(r[2], r[3]), Vector2(r[0], r[3])]), 0.006, 0.04), 0.011, 0.0, true)

func _build_mirrors() -> void:
	# Left & right wing mirror glass quads matching Details.mirror(), sharing one wide rear SubViewport slice layout:
	# left wing u = 0.00..0.34, center rear-view u = 0.30..0.70, right wing u = 0.66..1.00 (horizontally flipped in shader).
	var wm: Array = WING_MIRRORS.get(spec.shape, WING_MIRRORS["wedge"])
	var mz: float = wm[0]
	var my: float = wm[1]
	var mx: float = wm[2]
	var sz: Vector3 = wm[3]
	var bx := (mx if mx > 0.0 else hw * 0.99) + sz.x * 0.55
	for side: float in [-1.0, 1.0]:
		var rot := Basis(Vector3.UP, side * 0.15)
		var trim_c := Vector3(side * (bx - 0.004), my - RIDE, mz + sz.z * 0.55)
		var glass_c := trim_c + rot * Vector3(0.0, 0.0, sz.z * 0.5 + 0.0055)
		mirrors.append({
			"name": "left" if side < 0.0 else "right",
			"center": glass_c,
			"basis": rot,
			"half": Vector2(sz.x * 0.80, sz.y * 0.74),
			"uv_min": Vector2(0.00 if side < 0.0 else 0.66, 0.24),
			"uv_max": Vector2(0.34 if side < 0.0 else 1.00, 0.76),
			"round": true,
		})
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for m: Dictionary in mirrors:
		var c: Vector3 = m.center
		var b: Basis = m.basis
		var half: Vector2 = m.half
		var uv0: Vector2 = m.uv_min
		var uv1: Vector2 = m.uv_max
		var n := (b * Vector3.BACK).normalized()
		if not m.round:
			# Crisp rounded-bezel interior rear-view quad (v_top -> uv0.y sky, v_bot -> uv1.y road).
			var base := verts.size()
			var corners := [
				[Vector2(-1.0, -1.0), Vector2(uv0.x, uv1.y)],
				[Vector2(1.0, -1.0), Vector2(uv1.x, uv1.y)],
				[Vector2(1.0, 1.0), Vector2(uv1.x, uv0.y)],
				[Vector2(-1.0, 1.0), Vector2(uv0.x, uv0.y)],
			]
			for item: Array in corners:
				var q: Vector2 = item[0]
				verts.append(c + b * Vector3(q.x * half.x, q.y * half.y, 0.0))
				norms.append(n)
				uvs.append(item[1])
			indices.append_array([base, base + 2, base + 1, base, base + 3, base + 2])
		else:
			# Smooth superellipse wing-mirror glass fan matching Details.mirror() contour.
			const SEGS := 16
			var ctr := verts.size()
			verts.append(c)
			norms.append(n)
			uvs.append((uv0 + uv1) * 0.5)
			for i in SEGS:
				var ang := TAU * float(i) / float(SEGS)
				var cx := signf(cos(ang)) * pow(absf(cos(ang)), 0.60)
				var cy := signf(sin(ang)) * pow(absf(sin(ang)), 0.60)
				verts.append(c + b * Vector3(cx * half.x, cy * half.y, 0.0))
				norms.append(n)
				var u := lerpf(uv0.x, uv1.x, 0.5 + 0.5 * cx)
				var v := lerpf(uv1.y, uv0.y, 0.5 + 0.5 * cy)
				uvs.append(Vector2(u, v))
			for i in SEGS:
				var i0 := ctr + 1 + i
				var i1 := ctr + 1 + ((i + 1) % SEGS)
				indices.append_array([ctr, i1, i0])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = indices
	mirror_mesh = ArrayMesh.new()
	mirror_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)

func _dial_ring(c: Vector3, r_out: float, r_in: float, segs: int) -> void:
	var pts := PackedVector3Array()
	var nrm := PackedVector3Array()
	var tris := PackedInt32Array()
	for i in segs + 1:
		var a := lerpf(-PI * 0.15, PI * 1.15, float(i) / segs)
		var d := Vector3(cos(a), sin(a), 0.0)
		pts.append(c + d * r_out)
		pts.append(c + d * r_in)
		nrm.append(Vector3.BACK)
		nrm.append(Vector3.BACK)
		if i < segs:
			var q := i * 2
			tris.append_array([q, q + 1, q + 3, q, q + 3, q + 2])
	k.soup(Kit.LIGHT, pts, nrm, tris, false)

func _build_steering_wheel(sporty: bool) -> Kit:
	var wk := Kit.new()
	wk.cabin = 1.0
	const R := 0.172
	const NR := 32
	const NT := 10
	# Smooth contoured leather rim.
	wk.style(Color(0.026, 0.026, 0.030), 0.48, 0.0)
	var pts := PackedVector3Array()
	var nn := PackedVector3Array()
	var tt := PackedInt32Array()
	for i in NR + 1:
		var a := TAU * i / NR
		var o := Vector3(cos(a), sin(a), 0.0)
		var rc := o * R
		var tr := 0.015 * (1.0 + (0.14 * pow(absf(cos(a)), 3.0) if sporty else 0.0))
		for j in NT + 1:
			var b := TAU * j / NT
			var d := o * cos(b) + Vector3.BACK * sin(b)
			pts.append(rc + d * tr)
			nn.append(d)
			if i < NR and j < NT:
				var h := i * (NT + 1) + j
				tt.append_array([h, h + 1, h + NT + 2, h, h + NT + 2, h + NT + 1])
	wk.soup(Kit.TRIM, pts, nn, tt, false)
	# Crisp 12-o'clock top-center stitch/marker on sporty cars so rotation reads unmistakably.
	if sporty:
		wk.style(Color(0.90, 0.15, 0.09), 0.36, 0.0)
		var mp := PackedVector3Array()
		var mn := PackedVector3Array()
		var mt := PackedInt32Array()
		const MN := 6
		for i in MN + 1:
			var a := PI * 0.5 + lerpf(-0.085, 0.085, float(i) / MN)
			var o := Vector3(cos(a), sin(a), 0.0)
			var rc := o * R
			for j in NT + 1:
				var b := TAU * j / NT
				var d := o * cos(b) + Vector3.BACK * sin(b)
				mp.append(rc + d * 0.0162)
				mn.append(d)
				if i < MN and j < NT:
					var h := i * (NT + 1) + j
					mt.append_array([h, h + 1, h + NT + 2, h, h + NT + 2, h + NT + 1])
		wk.soup(Kit.TRIM, mp, mn, mt, false)
	# 3-spoke brushed metallic skeleton, slightly dished towards the hub.
	var spoke_col := Color(0.19, 0.20, 0.23) if sporty else Color(0.04, 0.04, 0.045)
	wk.style(spoke_col, 0.28 if sporty else 0.45, 0.85 if sporty else 0.2)
	for sx: float in [-1.0, 1.0]:
		var tilt := Basis(Vector3.BACK, -0.10 * sx) * Basis(Vector3.UP, 0.14 * sx)
		wk.box(Kit.TRIM, Vector3(sx * 0.098, -0.010, -0.009), Vector3(0.068, 0.015, 0.008), false, tilt)
	if sporty:
		# Twin-rail bottom 6-o'clock spoke.
		for sx: float in [-0.014, 0.014]:
			wk.box(Kit.TRIM, Vector3(sx, -0.098, -0.009), Vector3(0.008, 0.068, 0.007), false, Basis(Vector3.RIGHT, -0.14))
	else:
		wk.box(Kit.TRIM, Vector3(0.0, -0.098, -0.009), Vector3(0.016, 0.068, 0.007), false, Basis(Vector3.RIGHT, -0.14))
	# Rounded centre horn boss with brushed metallic accent ring.
	wk.style(Color(0.024, 0.024, 0.028), 0.46, 0.0)
	wk.blob(Kit.TRIM, Vector3(0.0, 0.0, -0.014), Vector3(0.052, 0.050, 0.022), 0.55, false, Basis.IDENTITY, 16, 10)
	wk.style(Color(0.42, 0.44, 0.48), 0.20, 0.92)
	var rp := PackedVector3Array()
	var rn := PackedVector3Array()
	var rt := PackedInt32Array()
	for i in 21:
		var a := TAU * i / 20.0
		var d := Vector3(cos(a), sin(a), 0.0)
		rp.append(d * 0.036 + Vector3(0, 0, 0.0075))
		rp.append(d * 0.031 + Vector3(0, 0, 0.0075))
		rn.append(Vector3.BACK)
		rn.append(Vector3.BACK)
		if i < 20:
			var q := i * 2
			rt.append_array([q, q + 1, q + 3, q, q + 3, q + 2])
	wk.soup(Kit.TRIM, rp, rn, rt, false)
	wk.blob(Kit.TRIM, Vector3(0.0, 0.0, 0.006), Vector3(0.011, 0.011, 0.004), 0.7, false, Basis.IDENTITY, 10, 6)
	return wk
