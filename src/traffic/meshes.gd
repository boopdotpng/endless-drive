class_name TrafficMeshes
## Builds every vehicle as two surfaces: bodywork, and an additive layer with lamp glows, light pools and contact shadow.
## Shapes are described along u, metres back from the front bumper. UV2.x is a part id the shaders switch on.

enum {PAINT, GLASS, TRIM, HEAD, TAIL, IND_L, IND_R, TIRE, RIM, LIT, CHECKER, ACCENT, CARGO, SIGN, CHROME, MARKER, BRAKE, GRILLE, PLATE, REVERSE}
enum {G_HEAD, G_TAIL, G_IND_L, G_IND_R, G_POOL, G_SHADOW, G_STREAK_HEAD, G_STREAK_TAIL, G_TAIL_POOL, G_UNDER, G_MARKER}

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _uv := PackedVector2Array()
var _uv2 := PackedVector2Array()
var _c0 := PackedFloat32Array()
var _i := PackedInt32Array()
var _gv := PackedVector3Array()
var _gn := PackedVector3Array()
var _guv := PackedVector2Array()
var _guv2 := PackedVector2Array()
var _gi := PackedInt32Array()
var fo := 0.9             ## Front overhang: z = u - fo.

static var _body_mat: ShaderMaterial
static var _glow_mat: ShaderMaterial

static func build(type: int) -> ArrayMesh:
	var m := TrafficMeshes.new()
	if type == TrafficTypes.LIST.size(): m._trailer()
	else:
		var spec: Dictionary = TrafficTypes.LIST[type]
		m.fo = spec.overhang
		m.call("_" + String(spec.kind), spec)
	return m._commit()

func _commit() -> ArrayMesh:
	if _body_mat == null:
		_body_mat = ShaderMaterial.new()
		_body_mat.shader = load("res://src/traffic/body.gdshader")
		_glow_mat = ShaderMaterial.new()
		_glow_mat.shader = load("res://src/traffic/glow.gdshader")
	var mesh := ArrayMesh.new()
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _v
	a[Mesh.ARRAY_NORMAL] = _n
	a[Mesh.ARRAY_TEX_UV] = _uv
	a[Mesh.ARRAY_TEX_UV2] = _uv2
	a[Mesh.ARRAY_CUSTOM0] = _c0
	a[Mesh.ARRAY_INDEX] = _i
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RG_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	mesh.surface_set_material(0, _body_mat)
	var g := []
	g.resize(Mesh.ARRAY_MAX)
	g[Mesh.ARRAY_VERTEX] = _gv
	g[Mesh.ARRAY_NORMAL] = _gn
	g[Mesh.ARRAY_TEX_UV] = _guv
	g[Mesh.ARRAY_TEX_UV2] = _guv2
	g[Mesh.ARRAY_INDEX] = _gi
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, g)
	mesh.surface_set_material(1, _glow_mat)
	return mesh

# ---------------------------------------------------------------- primitives

func _vert(p: Vector3, n: Vector3, part: int, uv: Vector2, aux := 0.0, hub := Vector2.ZERO) -> int:
	_v.append(p); _n.append(n); _uv.append(uv); _uv2.append(Vector2(part, aux))
	_c0.append(hub.x); _c0.append(hub.y)
	return _v.size() - 1

## Four corners in ring order; winding is worked out from the outward normal.
func _quad(p: Array[Vector3], n: Array[Vector3], part: int, uv: Array[Vector2], aux := 0.0, hub := Vector2.ZERO) -> void:
	var k: Array[int] = []
	for i in 4: k.append(_vert(p[i], n[i], part, uv[i], aux, hub))
	var face := (p[2] - p[0]).cross(p[3] - p[1])
	var out := n[0] + n[1] + n[2] + n[3]
	if face.dot(out) < 0.0: _i.append_array([k[0], k[1], k[2], k[0], k[2], k[3]])
	else: _i.append_array([k[0], k[2], k[1], k[0], k[3], k[2]])

func _flat(p: Array[Vector3], n: Vector3, part: int, aux := 0.0) -> void:
	_quad(p, [n, n, n, n], part, [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)], aux)

## Smooth patch of rows[column][row]; `centre` tells inside from outside; part_of(column, row) paints cells.
func _patch(g: Array, centre: Callable, part_of: Callable, uv_top := false) -> void:
	var nc := g.size()
	var nr: int = g[0].size()
	var norm := []
	for c in nc:
		var line: Array[Vector3] = []
		line.resize(nr)
		norm.append(line)
	for c in nc - 1:
		for r in nr - 1:
			var f: Vector3 = (g[c + 1][r + 1] - g[c][r]).cross(g[c][r + 1] - g[c + 1][r])
			var mid: Vector3 = (g[c][r] + g[c + 1][r + 1]) * 0.5
			if f.dot(mid - centre.call(mid)) < 0.0: f = -f
			norm[c][r] += f; norm[c + 1][r] += f; norm[c][r + 1] += f; norm[c + 1][r + 1] += f
	for c in nc - 1:
		for r in nr - 1:
			var part: int = part_of.call(c, r)
			if part < 0: continue
			var p: Array[Vector3] = [g[c][r], g[c + 1][r], g[c + 1][r + 1], g[c][r + 1]]
			if p[0].distance_squared_to(p[2]) + p[1].distance_squared_to(p[3]) < 0.00001: continue
			var n: Array[Vector3] = [norm[c][r].normalized(), norm[c + 1][r].normalized(), norm[c + 1][r + 1].normalized(), norm[c][r + 1].normalized()]
			var uv: Array[Vector2] = []
			for q in p: uv.append(Vector2(q.z + fo, q.x if uv_top else q.y))
			_quad(p, n, part, uv, 1.0 if uv_top else 0.0)

## Axis-aligned box from u0..u1, half width, y0..y1. `parts` is [front, back, sides, top].
func _box(u0: float, u1: float, hw: float, y0: float, y1: float, parts: Array, cx := 0.0, bottom := -1) -> void:
	var z0 := u0 - fo
	var z1 := u1 - fo
	var a := cx - hw
	var b := cx + hw
	_panel([Vector3(a, y0, z0), Vector3(b, y0, z0), Vector3(b, y1, z0), Vector3(a, y1, z0)], Vector3.FORWARD, parts[0])
	_panel([Vector3(a, y0, z1), Vector3(b, y0, z1), Vector3(b, y1, z1), Vector3(a, y1, z1)], Vector3.BACK, parts[1])
	_panel([Vector3(a, y0, z0), Vector3(a, y0, z1), Vector3(a, y1, z1), Vector3(a, y1, z0)], Vector3.LEFT, parts[2])
	_panel([Vector3(b, y0, z0), Vector3(b, y0, z1), Vector3(b, y1, z1), Vector3(b, y1, z0)], Vector3.RIGHT, parts[2])
	_panel([Vector3(a, y1, z0), Vector3(b, y1, z0), Vector3(b, y1, z1), Vector3(a, y1, z1)], Vector3.UP, parts[3])
	if bottom >= 0:
		_panel([Vector3(a, y0, z0), Vector3(b, y0, z0), Vector3(b, y0, z1), Vector3(a, y0, z1)], Vector3.DOWN, bottom)

## Box with normalized 0..1 UVs on every face (for lamps, grilles, plates and illuminated signs).
func _uv_box(u0: float, u1: float, hw: float, y0: float, y1: float, parts: Array, cx := 0.0, aux := 0.0) -> void:
	var z0 := u0 - fo
	var z1 := u1 - fo
	var a := cx - hw
	var b := cx + hw
	if parts[0] >= 0: _flat([Vector3(a, y0, z0), Vector3(b, y0, z0), Vector3(b, y1, z0), Vector3(a, y1, z0)], Vector3.FORWARD, parts[0], aux)
	if parts[1] >= 0: _flat([Vector3(a, y0, z1), Vector3(b, y0, z1), Vector3(b, y1, z1), Vector3(a, y1, z1)], Vector3.BACK, parts[1], aux)
	if parts[2] >= 0:
		_flat([Vector3(a, y0, z0), Vector3(a, y0, z1), Vector3(a, y1, z1), Vector3(a, y1, z0)], Vector3.LEFT, parts[2], aux)
		_flat([Vector3(b, y0, z0), Vector3(b, y0, z1), Vector3(b, y1, z1), Vector3(b, y1, z0)], Vector3.RIGHT, parts[2], aux)
	if parts[3] >= 0: _flat([Vector3(a, y1, z0), Vector3(b, y1, z0), Vector3(b, y1, z1), Vector3(a, y1, z1)], Vector3.UP, parts[3], aux)

func _panel(p: Array[Vector3], n: Vector3, part: int) -> void:
	if part < 0: return
	var uv: Array[Vector2] = []
	for q in p: uv.append(Vector2(q.z + fo, q.y) if absf(n.x) > 0.5 else Vector2(q.x, q.y if absf(n.z) > 0.5 else q.z + fo))
	_quad(p, [n, n, n, n], part, uv, 0.0 if absf(n.x) > 0.5 else 2.0)

## Cylinder along Z (for exhaust tips, fuel tanks).
func _cyl_z(cx: float, cy: float, u0: float, u1: float, r: float, seg: int, part: int, cap_front := true, cap_back := true, bore := false) -> void:
	var z0 := u0 - fo
	var z1 := u1 - fo
	for k in seg:
		var a0 := TAU * k / seg
		var a1 := TAU * (k + 1) / seg
		var d0 := Vector3(cos(a0), sin(a0), 0.0)
		var d1 := Vector3(cos(a1), sin(a1), 0.0)
		var c0 := Vector3(cx, cy, z0)
		var c1 := Vector3(cx, cy, z1)
		_quad([c0 + d0 * r, c0 + d1 * r, c1 + d1 * r, c1 + d0 * r], [d0, d1, d1, d0], part,
			[Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
		if cap_front:
			_quad([c0, c0 + d1 * 0.001, c0 + d1 * r, c0 + d0 * r], [Vector3.FORWARD, Vector3.FORWARD, Vector3.FORWARD, Vector3.FORWARD], part,
				[Vector2.ZERO, Vector2.ZERO, Vector2.ONE, Vector2.ONE])
		if cap_back:
			var cp := TRIM if bore else part
			_quad([c1, c1 + d1 * 0.001, c1 + d1 * r * (0.82 if bore else 1.0), c1 + d0 * r * (0.82 if bore else 1.0)], [Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK], cp,
				[Vector2.ZERO, Vector2.ZERO, Vector2.ONE, Vector2.ONE])

## Vertical cylinder (for truck exhaust stacks).
func _cyl_y(cx: float, u: float, y0: float, y1: float, r: float, seg: int, part: int) -> void:
	var z := u - fo
	for k in seg:
		var a0 := TAU * k / seg
		var a1 := TAU * (k + 1) / seg
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		var b0 := Vector3(cx, y0, z)
		var b1 := Vector3(cx, y1, z)
		_quad([b0 + d0 * r, b0 + d1 * r, b1 + d1 * r, b1 + d0 * r], [d0, d1, d1, d0], part,
			[Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])

## 3D rounded tire with beveled sidewall shoulders, concave metallic alloy rim and recessed hub/brake center.
func _wheel(x: float, u: float, r: float, w: float) -> void:
	var z := u - fo
	var hub := Vector2(r, z)
	var side := signf(x)
	var sx := Vector3(side, 0.0, 0.0)
	var seg := 18
	# Profile rings from outer rim bead around tire sidewall, tread crown, and inner sidewall.
	var r_rim := r * 0.65
	var rings: Array[Vector2] = [
		Vector2(x + side * 0.002, r_rim),                 # 0 outer bead
		Vector2(x + side * 0.024, r * 0.84),              # 1 outer sidewall bulge
		Vector2(x + side * 0.008, r * 0.985),             # 2 outer tread shoulder
		Vector2(x - side * (w * 0.5), r),                 # 3 tread center crown
		Vector2(x - side * (w - 0.008), r * 0.985),       # 4 inner tread shoulder
		Vector2(x - side * (w + 0.014), r * 0.84),        # 5 inner sidewall
		Vector2(x - side * w, r_rim),                     # 6 inner bead
	]
	var r_nrm: Array[Vector2] = [
		Vector2(side * 0.82, -0.57),
		Vector2(side * 0.96, 0.28),
		Vector2(side * 0.45, 0.89),
		Vector2(0.0, 1.0),
		Vector2(-side * 0.45, 0.89),
		Vector2(-side * 0.95, 0.30),
		Vector2(-side * 0.85, -0.52),
	]
	var z0: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
	var dish_x := x - side * 0.048
	var hub_x := x - side * 0.016
	for k in seg:
		var a0 := TAU * k / seg
		var a1 := TAU * (k + 1) / seg
		var d0 := Vector3(0.0, sin(a0), cos(a0))
		var d1 := Vector3(0.0, sin(a1), cos(a1))
		for j in rings.size() - 1:
			var x0 := rings[j].x; var rad0 := rings[j].y
			var x1 := rings[j + 1].x; var rad1 := rings[j + 1].y
			var n00 := (Vector3(r_nrm[j].x, 0.0, 0.0) + d0 * r_nrm[j].y).normalized()
			var n01 := (Vector3(r_nrm[j].x, 0.0, 0.0) + d1 * r_nrm[j].y).normalized()
			var n10 := (Vector3(r_nrm[j + 1].x, 0.0, 0.0) + d0 * r_nrm[j + 1].y).normalized()
			var n11 := (Vector3(r_nrm[j + 1].x, 0.0, 0.0) + d1 * r_nrm[j + 1].y).normalized()
			_quad([
				Vector3(x0, r, z) + d0 * rad0, Vector3(x0, r, z) + d1 * rad0,
				Vector3(x1, r, z) + d1 * rad1, Vector3(x1, r, z) + d0 * rad1
			], [n00, n01, n11, n10], TIRE, z0, 0.0, hub)
		# Bright stepped outer rim lip stepping into concave alloy dish.
		var lip_o := Vector3(x + side * 0.002, r, z)
		var lip_i := Vector3(dish_x, r, z)
		var uv_lip: Array[Vector2] = [Vector2(d0.z, d0.y) * 0.96, Vector2(d1.z, d1.y) * 0.96, Vector2(d1.z, d1.y) * 0.84, Vector2(d0.z, d0.y) * 0.84]
		_quad([lip_o + d0 * r_rim, lip_o + d1 * r_rim, lip_i + d1 * (r_rim * 0.88), lip_i + d0 * (r_rim * 0.88)],
			[(sx - d0 * 0.45).normalized(), (sx - d1 * 0.45).normalized(), (sx - d1 * 0.35).normalized(), (sx - d0 * 0.35).normalized()],
			RIM, uv_lip, 0.0, hub)
		# Concave spoke disc curving out to center lug hub.
		var hub_c := Vector3(hub_x, r, z)
		var uv_face: Array[Vector2] = [Vector2(d0.z, d0.y) * 0.84, Vector2(d1.z, d1.y) * 0.84, Vector2(d1.z, d1.y) * 0.20, Vector2(d0.z, d0.y) * 0.20]
		_quad([lip_i + d0 * (r_rim * 0.88), lip_i + d1 * (r_rim * 0.88), hub_c + d1 * (r_rim * 0.20), hub_c + d0 * (r_rim * 0.20)],
			[sx, sx, sx, sx], RIM, uv_face, 0.0, hub)
		# Center hub cap.
		var uv_cap: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2(d1.z, d1.y) * 0.20, Vector2(d0.z, d0.y) * 0.20]
		_quad([hub_c + sx * 0.006, hub_c + sx * 0.006 + d1 * 0.001, hub_c + d1 * (r_rim * 0.20), hub_c + d0 * (r_rim * 0.20)],
			[sx, sx, sx, sx], RIM, uv_cap, 0.0, hub)

func _axle(u: float, hw: float, r: float, w := 0.24) -> void:
	_wheel(-hw, u, r, w)
	_wheel(hw, u, r, w)

# ---------------------------------------------------------------- the lofted body shared by most types

## Monotone cubic Hermite curve (Fritsch-Carlson): silky smooth curves with zero overshoot.
static func _curve(pts: Array, u: float) -> float:
	var m := pts.size()
	if u <= pts[0].x: return pts[0].y
	if u >= pts[m - 1].x: return pts[m - 1].y
	var i := 0
	while i < m - 2 and pts[i + 1].x < u: i += 1
	var x0: float = pts[i].x; var y0: float = pts[i].y
	var x1: float = pts[i + 1].x; var y1: float = pts[i + 1].y
	var h := maxf(x1 - x0, 0.0001)
	var d := (y1 - y0) / h
	var a := d
	var b := d
	if i > 0:
		var dp: float = (y0 - pts[i - 1].y) / maxf(x0 - pts[i - 1].x, 0.0001)
		a = 0.0 if dp * d <= 0.0 else 2.0 * dp * d / (dp + d)
	if i < m - 2:
		var dn: float = (pts[i + 2].y - y1) / maxf(pts[i + 2].x - x1, 0.0001)
		b = 0.0 if dn * d <= 0.0 else 2.0 * dn * d / (dn + d)
	var s := (u - x0) / h
	var s2 := s * s
	var s3 := s2 * s
	return y0 * (2.0 * s3 - 3.0 * s2 + 1.0) + h * a * (s3 - 2.0 * s2 + s) + y1 * (3.0 * s2 - 2.0 * s3) + h * b * (s3 - s2)

## Recessed 3D dark wheel-well arch barrel so wheels sit inside genuine cavities from every angle.
func _arch_liner(w: float, arch: float, r: float, clear: float, width: Callable, depth := 0.28) -> void:
	var steps := 12
	for side: float in [-1.0, 1.0]:
		var prev_o := Vector3.ZERO
		var prev_i := Vector3.ZERO
		for j in steps + 1:
			var t := PI * j / float(steps)
			var u := w - cos(t) * arch
			var y := maxf(r + sin(t) * arch, clear)
			var xo: float = width.call(u) * 0.965
			var xi := maxf(xo - depth, 0.1)
			var po := Vector3(side * xo, y, u - fo)
			var pi := Vector3(side * xi, y, u - fo)
			if j > 0:
				var tm := PI * (j - 0.5) / float(steps)
				var nrm := Vector3(0.0, -sin(tm), cos(tm)).normalized()
				_quad([prev_o, po, pi, prev_i], [nrm, nrm, nrm, nrm], TRIM,
					[Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN])
				# Inner flat backplate closing the wheel well behind the tire.
				var b_nrm := Vector3(side, 0.0, 0.0)
				var hub_in := Vector3(side * xi, clear, w - fo)
				_quad([hub_in, hub_in + Vector3(0, 0, 0.001), pi, prev_i], [b_nrm, b_nrm, b_nrm, b_nrm], TRIM,
					[Vector2.ZERO, Vector2.ZERO, Vector2.ONE, Vector2.ONE])
			prev_o = po
			prev_i = pi

## p: L, W, deck[(u,y)], roof[(u,y)], glass[u ranges for the top strip], side_glass[u ranges], pillars[u],
## wheels[u], r, clear, nose, tail (plan taper), lean (tumblehome), lit (windows glow).
func _shell(p: Dictionary) -> void:
	var L: float = p.L
	var hw: float = p.W * 0.5
	var r: float = p.r
	var arch := r + 0.075
	var clear: float = p.get("clear", 0.2)
	var nose: float = p.get("nose", 0.22)
	var tail: float = p.get("tail", 0.12)
	var reach: float = p.get("reach", 0.58)
	var flare_amt: float = p.get("flare", 0.024)
	var deck: Array = p.deck
	var width := func(u: float) -> float:
		var a := clampf(1.0 - u / reach, 0.0, 1.0)
		var b := clampf(1.0 - (L - u) / reach, 0.0, 1.0)
		return hw * (1.0 - nose * a * a - tail * b * b)
	var us: Array[Vector2] = []  # u, y of the lower edge
	var k := 0.0
	var step := maxf(0.24, L / 24.0)
	while k <= L + 0.001:
		var in_arch := false
		for w: float in p.wheels:
			if absf(k - w) <= arch: in_arch = true
		if not in_arch: us.append(Vector2(k, clear + (0.09 * clampf(1.0 - minf(k, L - k) / 0.5, 0.0, 1.0))))
		k += step
	for w: float in p.wheels:
		us.append(Vector2(w - arch - 0.001, clear))
		us.append(Vector2(w + arch + 0.001, clear))
		for j in 11:
			var t := PI * j / 10.0
			us.append(Vector2(w - cos(t) * arch, maxf(r + sin(t) * arch, clear)))
	us.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	# 9 sculpted vertical stations: tucked dark rocker -> flared door crown -> chamfered shoulder & beltline.
	var rows := [0.0, 0.09, 0.26, 0.48, 0.66, 0.82, 0.92, 0.975, 1.0]
	var prof := [0.925, 0.972, 0.996, 1.00, 0.994, 0.972, 0.938, 0.902, 0.878]
	var flank_part: int = p.get("flank", PAINT)
	for side: float in [-1.0, 1.0]:
		var g := []
		for c in us:
			var line: Array[Vector3] = []
			var top := _curve(deck, c.x)
			# Subtle molded fender flare around each wheel arch.
			var flare := 0.0
			for w: float in p.wheels:
				var du := absf(c.x - w)
				if du < arch + 0.18:
					flare = maxf(flare, flare_amt * pow(1.0 - du / (arch + 0.18), 1.6))
			for q in rows.size():
				var y := lerpf(c.y, top, rows[q])
				var f_q := flare * (1.0 - absf(rows[q] - 0.42) * 1.4)
				line.append(Vector3(side * (width.call(c.x) * prof[q] + maxf(f_q, 0.0)), y, c.x - fo))
			g.append(line)
		_patch(g, func(m: Vector3) -> Vector3: return Vector3(0, 0.7, m.z), func(_c: int, q: int) -> int:
			if q == 0: return TRIM
			return flank_part)
	# Sculpted crowned hood/trunk deck with smooth chamfered edges.
	var topg := []
	for c in us:
		var line: Array[Vector3] = []
		var w: float = width.call(c.x) * prof[-1]
		var dc := _curve(deck, c.x)
		for q in 9:
			var x: float = [-1.0, -0.88, -0.62, -0.32, 0.0, 0.32, 0.62, 0.88, 1.0][q]
			var crown := 0.042 * (1.0 - x * x)
			# Subtle hood power-dome character lines near front of car.
			var dome := 0.012 * clampf(1.0 - absf(x) / 0.58, 0.0, 1.0) * clampf(1.0 - c.x / maxf(L * 0.38, 1.0), 0.0, 1.0)
			line.append(Vector3(x * w, dc + crown + dome, c.x - fo))
		topg.append(line)
	_patch(topg, func(m: Vector3) -> Vector3: return m + Vector3.DOWN, func(_c: int, _q: int) -> int: return PAINT, true)
	# Rounded bowed front & rear fascias.
	var f_bulge := 0.022 if nose <= 0.10 else 0.052
	for end in 2:
		var c := us[0] if end == 0 else us[-1]
		var g := []
		for q in rows.size():
			var line: Array[Vector3] = []
			for x: float in [-1.0, -0.78, -0.42, 0.0, 0.42, 0.78, 1.0]:
				var bulge := (f_bulge if end == 0 else 0.042) * (1.0 - x * x) * (1.0 - absf(rows[q] - 0.46) * 0.9)
				var y_top := 0.042 * (1.0 - x * x) if q == rows.size() - 1 else 0.0
				line.append(Vector3(x * width.call(c.x) * prof[q], lerpf(c.y, _curve(deck, c.x), rows[q]) + y_top, c.x - fo + (-bulge if end == 0 else bulge)))
			g.append(line)
		_patch(g, func(m: Vector3) -> Vector3: return Vector3(0, m.y, L * 0.5 - fo),
			func(q: int, _x: int) -> int: return TRIM if q < 1 else PAINT)
	# Dark recessed wheel-well arch liners + solid dark underbody chassis pan.
	for w: float in p.wheels:
		_arch_liner(w, arch, r, clear, width)
	var in0: float = 0.22 if _curve(deck, 0.22) > 0.65 else p.wheels[0] - arch - 0.02
	_box(in0, L - 0.22, hw - 0.28, clear + 0.02, minf(0.58, _curve(deck, in0) - 0.05), [TRIM, TRIM, TRIM, -1], 0.0, TRIM)
	for w: float in p.wheels: _axle(w, hw - 0.035, r, 0.22)
	if p.has("roof"): _cabin(p, width)

func _cabin(p: Dictionary, width: Callable) -> void:
	var roof: Array = p.roof
	var deck: Array = p.deck
	var lean: float = p.get("lean", 0.32)
	var glass: int = LIT if p.get("lit", false) else GLASS
	var belt_trim: int = p.get("belt_trim", TRIM)
	var us: Array[float] = []
	for i in roof.size() - 1:
		var n := maxi(2, ceili((roof[i + 1].x - roof[i].x) / 0.24))
		for j in n: us.append(lerpf(roof[i].x, roof[i + 1].x, float(j) / n))
	us.append(roof[-1].x)
	for q: float in p.pillars:
		us.append(q - 0.048)
		us.append(q - 0.026)
		us.append(q + 0.026)
		us.append(q + 0.048)
	for q: Vector2 in p.side_glass:
		us.append(q.x - 0.022)
		us.append(q.x)
		us.append(q.y)
		us.append(q.y + 0.022)
	for q: Vector2 in p.glass:
		us.append(q.x)
		us.append(q.y)
	us.sort()
	# Deduplicate near-identical u values to keep clean bevels without degenerate quads.
	var clean_us: Array[float] = []
	for u in us:
		if clean_us.is_empty() or u - clean_us[-1] > 0.008:
			clean_us.append(u)
	us = clean_us
	var foot := func(u: float) -> float: return _curve(deck, u) - 0.01
	var half := func(u: float, y: float) -> float: return width.call(u) * 0.89 - maxf(y - foot.call(u), 0.0) * lean
	var rows := [0.0, 0.08, 0.14, 0.84, 0.90, 0.96, 1.0]
	var is_glass := func(u: float, list: Array) -> bool:
		for q: Vector2 in list:
			if u > q.x and u < q.y: return true
		return false
	var is_pillar := func(u: float) -> bool:
		for w: float in p.pillars:
			if absf(u - w) < 0.046: return true
		return false
	for side: float in [-1.0, 1.0]:
		var g := []
		for u in us:
			var line: Array[Vector3] = []
			var y0: float = foot.call(u)
			var y1 := maxf(_curve(roof, u), y0)
			var in_sg: bool = is_glass.call(u, p.side_glass) and not is_pillar.call(u)
			for q in rows.size():
				var y := lerpf(y0, y1, rows[q])
				var roof_tuck := 0.052 if q == 6 else (0.024 if q == 5 else (0.008 if q == 4 else 0.0))
				# Genuine 2cm glass recess inside the door & pillar frame.
				var recess := 0.020 if (in_sg and (q == 2 or q == 3)) else 0.0
				line.append(Vector3(side * (half.call(u, y) - roof_tuck - recess), y, u - fo))
			g.append(line)
		_patch(g, func(m: Vector3) -> Vector3: return Vector3(0, m.y - 0.15, m.z), func(c: int, q: int) -> int:
			var u := (us[c] + us[c + 1]) * 0.5
			if q == 0: return belt_trim
			if q == 1 or q == 3:
				return TRIM if is_glass.call(u, p.side_glass) else PAINT
			if q == 2:
				if is_pillar.call(u): return p.get("pillar", TRIM)
				return glass if is_glass.call(u, p.side_glass) else PAINT
			return PAINT)
	# Smoothly arched roof, recessed front windscreen & rear window with crisp rubber seals.
	var tg := []
	for u in us:
		var line: Array[Vector3] = []
		var y: float = maxf(_curve(roof, u), foot.call(u))
		var w: float = half.call(u, y) - 0.052
		var in_g: bool = is_glass.call(u, p.glass)
		for q in 9:
			var x: float = [-1.0, -0.92, -0.78, -0.45, 0.0, 0.45, 0.78, 0.92, 1.0][q]
			var arch_y := 0.052 * (1.0 - x * x)
			var inset_y := -0.016 if (in_g and q >= 2 and q <= 6) else 0.0
			var bow_z := -0.055 * (1.0 - x * x) * (1.0 if u < L_mid(p) else -1.0)
			line.append(Vector3(x * w, y + arch_y + inset_y, u - fo + bow_z))
		tg.append(line)
	_patch(tg, func(m: Vector3) -> Vector3: return Vector3(0, m.y - 0.6, L_mid(p) - fo), func(c: int, q: int) -> int:
		var u := (us[c] + us[c + 1]) * 0.5
		if is_glass.call(u, p.glass):
			if q == 0 or q == 7: return PAINT
			if q == 1 or q == 6: return TRIM
			return glass
		return PAINT, true)

static func L_mid(p: Dictionary) -> float:
	return p.L * 0.5

# ---------------------------------------------------------------- lamps & exterior details

## Sculpted contour-hugging bumper scaled strictly to the tapered nose/tail width (never juts out past fenders).
func _bumper(u_face: float, hw_end: float, y0: float, y1: float, depth: float, front: bool, chrome := true, trim_part := TRIM) -> void:
	var u0 := u_face - depth if front else u_face - 0.04
	var u1 := u_face + 0.04 if front else u_face + depth
	var mid_w := hw_end * 0.86
	# Main center beam + slightly recessed chamfered outer corners hugging the fender line.
	_box(u0, u1, mid_w, y0, y1, [trim_part, trim_part, trim_part, trim_part], 0.0, trim_part)
	var cw := hw_end - mid_w
	for s: float in [-1.0, 1.0]:
		var cu0 := u0 + 0.025 if front else u0 - 0.14
		var cu1 := u1 + 0.14 if front else u1 - 0.025
		_box(cu0, cu1, cw * 0.5 + 0.015, y0 + 0.004, y1 - 0.004, [trim_part, trim_part, trim_part, trim_part], s * (mid_w + cw * 0.5))
	if chrome:
		var cy := lerpf(y0, y1, 0.52)
		var cu0 := u0 - 0.010 if front else u1
		var cu1 := u0 + 0.004 if front else u1 + 0.010
		_box(cu0, cu1, mid_w * 0.94, cy - 0.016, cy + 0.016, [CHROME, CHROME, CHROME, CHROME])

## Sleek straight horizontal body-side molding strip strictly between the wheel arches.
func _side_trim(u0: float, u1: float, hw: float, y0: float, y1: float, part := TRIM) -> void:
	for s: float in [-1.0, 1.0]:
		_box(u0, u1, 0.014, y0, y1, [part, part, part, part], s * (hw + 0.004))

## Recessed front grille with horizontal slats and optional chrome surround bezel.
func _grille(u: float, hw: float, y0: float, y1: float, chrome := true, depth := 0.06) -> void:
	_box(u - 0.006, u + depth, hw + 0.02, y0 - 0.012, y1 + 0.012, [TRIM, TRIM, TRIM, TRIM])
	_uv_box(u - 0.016, u + depth * 0.5, hw, y0, y1, [GRILLE, -1, TRIM, TRIM])
	if chrome:
		_box(u - 0.022, u + 0.01, hw + 0.022, y1, y1 + 0.018, [CHROME, CHROME, CHROME, CHROME])
		_box(u - 0.022, u + 0.01, hw + 0.022, y0 - 0.018, y0, [CHROME, CHROME, CHROME, CHROME])
		for s: float in [-1.0, 1.0]:
			_box(u - 0.020, u + 0.01, 0.012, y0, y1, [CHROME, CHROME, CHROME, CHROME], s * (hw + 0.012))

## Multi-element headlight assembly sitting cleanly flush within the tapered front fascia.
func _headlights(x0: float, x1: float, y0: float, y1: float, u: float, depth := 0.14, corner_ind := true, chrome_brow := true) -> void:
	var w := x1 - x0
	var ind_w := minf(w * 0.25, 0.085) if corner_ind else 0.0
	var lx1 := x1 - ind_w
	for s: float in [-1.0, 1.0]:
		_box(u + 0.008, u + depth, w * 0.5 + 0.012, y0 - 0.012, y1 + 0.012, [TRIM, TRIM, TRIM, TRIM], s * (x0 + x1) * 0.5)
		if chrome_brow:
			_box(u - 0.002, u + 0.025, w * 0.5 + 0.010, y1 + 0.002, y1 + 0.015, [CHROME, CHROME, CHROME, CHROME], s * (x0 + x1) * 0.5)
		var cx := s * (x0 + lx1) * 0.5
		_uv_box(u - 0.006, u + depth * 0.8, (lx1 - x0) * 0.5, y0, y1, [HEAD, TRIM, HEAD, TRIM], cx)
		var c := Vector3(cx, (y0 + y1) * 0.5, u - 0.01 - fo)
		_glow(c, G_HEAD, 0.30)
		_streak(c, G_STREAK_HEAD)
		if corner_ind:
			var ix := s * (lx1 + x1) * 0.5
			var ip := IND_L if s < 0.0 else IND_R
			_uv_box(u - 0.002, u + depth * 0.9, ind_w * 0.5, y0 + 0.004, y1 - 0.004, [ip, TRIM, ip, TRIM], ix)
			_glow(Vector3(ix, (y0 + y1) * 0.5, u - 0.01 - fo), G_IND_L if s < 0.0 else G_IND_R, 0.24)

## Multi-element taillight assembly: dark surround, ruby tail/brake lens, crystal reverse bar & amber outer indicator.
func _taillights(x0: float, x1: float, y0: float, y1: float, u: float, depth := 0.09, has_reverse := true, has_ind := true) -> void:
	var h := y1 - y0
	var w := x1 - x0
	var ind_w := minf(w * 0.24, 0.10) if has_ind else 0.0
	var tx1 := x1 - ind_w
	var rev_h := h * 0.26 if has_reverse else 0.0
	for s: float in [-1.0, 1.0]:
		_box(u - 0.01, u + depth - 0.005, w * 0.5 + 0.02, y0 - 0.014, y1 + 0.014, [TRIM, TRIM, TRIM, TRIM], s * (x0 + x1) * 0.5)
		var cx := s * (x0 + tx1) * 0.5
		_uv_box(u, u + depth + 0.008, (tx1 - x0) * 0.5, y0 + rev_h, y1, [TRIM, TAIL, TAIL, TRIM], cx)
		if has_reverse:
			_uv_box(u, u + depth + 0.006, (tx1 - x0) * 0.5, y0, y0 + rev_h, [TRIM, REVERSE, TRIM, TRIM], cx)
		var c := Vector3(cx, lerpf(y0 + rev_h, y1, 0.5), u + depth + 0.01 - fo)
		_glow(c, G_TAIL, 0.26)
		_streak(c, G_STREAK_TAIL)
		if has_ind:
			var ix := s * (tx1 + x1) * 0.5
			var ip := IND_L if s < 0.0 else IND_R
			_uv_box(u, u + depth + 0.008, ind_w * 0.5, y0, y1, [TRIM, ip, ip, TRIM], ix)
			_glow(Vector3(ix, (y0 + y1) * 0.5, u + depth + 0.01 - fo), G_IND_L if s < 0.0 else G_IND_R, 0.24)

## Center high-mounted stop lamp (CHMSL).
func _chmsl(hw: float, y: float, u: float) -> void:
	_box(u - 0.02, u + 0.025, hw + 0.018, y - 0.022, y + 0.022, [TRIM, TRIM, TRIM, TRIM])
	_uv_box(u - 0.01, u + 0.032, hw, y - 0.015, y + 0.015, [TRIM, BRAKE, TRIM, TRIM])

func _inds(x: float, y: float, u0: float, u1: float) -> void:
	for s: float in [-1.0, 1.0]:
		var p := IND_L if s < 0.0 else IND_R
		_uv_box(u0, u0 + 0.06, 0.05, y - 0.035, y + 0.035, [p, p, p, p], s * x)
		_uv_box(u1 - 0.06, u1, 0.05, y - 0.035, y + 0.035, [p, p, p, p], s * x)
		_glow(Vector3(s * x, y, u0 - fo), G_IND_L if s < 0.0 else G_IND_R, 0.22)
		_glow(Vector3(s * x, y, u1 - fo), G_IND_L if s < 0.0 else G_IND_R, 0.22)

func _g4(p: Array[Vector3], uv: Array[Vector2], kind: int, size: float) -> void:
	var k := _gv.size()
	for i in 4:
		_gv.append(p[i]); _gn.append(Vector3.UP); _guv.append(uv[i]); _guv2.append(Vector2(kind, size))
	_gi.append_array([k, k + 1, k + 2, k, k + 2, k + 3])

func _glow(c: Vector3, kind: int, size: float) -> void:
	_g4([c, c, c, c], [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)], kind, size)

func _streak(c: Vector3, kind: int) -> void:
	_g4([c, c, c, c], [Vector2(-1, 0), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 1)], kind, c.y)

func _ground(u0: float, u1: float, hw: float, kind: int, h := 0.05) -> void:
	_g4([Vector3(-hw, h, u0 - fo), Vector3(hw, h, u0 - fo), Vector3(hw, h, u1 - fo), Vector3(-hw, h, u1 - fo)],
		[Vector2(-1, 0), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 1)], kind, 0.0)

func _floor_lights(L: float, W: float, pool := 26.0) -> void:
	_ground(-pool, 0.2, 5.0, G_POOL)
	_ground(L - 1.5, L + 4.0, 2.2, G_TAIL_POOL)
	_ground(-0.5, L + 0.5, W * 0.5 + 0.45, G_SHADOW, 0.03)

## Contoured side mirrors: angled dark stalk, aerodynamic painted shell, and recessed mirror glass.
func _mirrors(u: float, x: float, y: float, h := 0.11, tall := false) -> void:
	for s: float in [-1.0, 1.0]:
		# Mounting stalk(s).
		if tall:
			_box(u + 0.02, u + 0.06, 0.055, y + h * 0.78, y + h * 0.86, [TRIM, TRIM, TRIM, TRIM], s * (x + 0.03))
			_box(u + 0.02, u + 0.06, 0.055, y + h * 0.14, y + h * 0.22, [TRIM, TRIM, TRIM, TRIM], s * (x + 0.03))
			_box(u, u + 0.09, 0.06, y, y + h, [TRIM, GLASS, TRIM, TRIM], s * (x + 0.11), TRIM)
		else:
			_box(u + 0.03, u + 0.09, 0.045, y - 0.01, y + 0.04, [TRIM, TRIM, TRIM, TRIM], s * (x + 0.025))
			_box(u, u + 0.11, 0.085, y + 0.01, y + h, [PAINT, TRIM, PAINT, PAINT], s * (x + 0.105), TRIM)
			_uv_box(u + 0.095, u + 0.116, 0.072, y + 0.02, y + h - 0.012, [-1, GLASS, -1, -1], s * (x + 0.105))

## Sleek door handles along both flanks.
func _handles(us_list: Array, x: float, y: float, part := CHROME) -> void:
	for s: float in [-1.0, 1.0]:
		for u: float in us_list:
			_box(u - 0.07, u + 0.07, 0.016, y - 0.016, y + 0.016, [part, part, part, part], s * (x + 0.008))

## Windshield base cowl vent + twin parked wiper blades.
func _wipers(u: float, hw: float, y: float) -> void:
	_box(u - 0.04, u + 0.04, hw * 0.82, y - 0.012, y + 0.016, [TRIM, TRIM, TRIM, TRIM])
	for cx: float in [-hw * 0.34, hw * 0.22]:
		_box(u - 0.015, u + 0.015, hw * 0.24, y + 0.014, y + 0.028, [TRIM, TRIM, TRIM, TRIM], cx)

## Styled rear (and optional front) 1986 license plate.
func _plate(u: float, y: float, front := false) -> void:
	if front:
		_uv_box(u - 0.024, u, 0.23, y, y + 0.115, [PLATE, TRIM, TRIM, TRIM])
	else:
		_uv_box(u, u + 0.024, 0.23, y, y + 0.115, [TRIM, PLATE, TRIM, TRIM])

## Chrome exhaust tip(s) tucked beneath the rear valance.
func _exhaust(xs: Array, y: float, u_end: float, r := 0.036) -> void:
	for x: float in xs:
		_cyl_z(x, y, u_end - 0.14, u_end + 0.05, r, 6, CHROME, false, true, true)

# ---------------------------------------------------------------- the fleet

func _compact(s: Dictionary) -> void:
	var L: float = s.length
	var hw: float = s.width * 0.5
	var nose := 0.14
	var tail := 0.09
	_shell({"L": L, "W": s.width, "r": 0.31, "wheels": [0.75, 3.25], "nose": nose, "tail": tail,
		"deck": [Vector2(0, 0.58), Vector2(0.14, 0.74), Vector2(0.48, 0.84), Vector2(0.95, 0.94), Vector2(3.55, 0.99), Vector2(L, 0.92)],
		"roof": [Vector2(0.86, 0.93), Vector2(1.58, 1.40), Vector2(2.05, 1.50), Vector2(3.08, 1.48), Vector2(3.45, 1.40), Vector2(3.82, 0.96)],
		"glass": [Vector2(0.92, 1.58), Vector2(3.46, 3.80)], "side_glass": [Vector2(1.12, 3.36)], "pillars": [2.08, 2.94]})
	var hw_f := hw * (1.0 - nose)
	var hw_r := hw * (1.0 - tail)
	_bumper(-0.01, hw_f * 0.98, 0.26, 0.45, 0.065, true, false)
	_bumper(L + 0.01, hw_r * 0.98, 0.28, 0.47, 0.06, false, false)
	_side_trim(1.18, 2.82, hw, 0.44, 0.49, TRIM)
	_grille(-0.032, 0.33, 0.50, 0.65, true)
	_headlights(0.37, hw_f * 0.92, 0.51, 0.65, 0.008, 0.14, true, false)
	_taillights(0.46, hw_r * 0.93, 0.66, 0.88, L - 0.06, 0.08, true, true)
	_chmsl(0.15, 1.38, 3.46)
	# Subtle rear hatch lip spoiler.
	_box(3.38, 3.55, hw * 0.66, 1.39, 1.44, [TRIM, TRIM, TRIM, TRIM])
	_plate(L + 0.045, 0.51)
	_plate(-0.075, 0.30, true)
	_exhaust([-0.46], 0.24, L - 0.02, 0.034)
	_mirrors(1.34, 0.78, 0.94, 0.11)
	_handles([2.00, 2.86], hw * 0.97, 0.83, TRIM)
	_wipers(0.92, hw * 0.75, 0.95)
	_floor_lights(L, s.width)

func _sedan(s: Dictionary) -> void:
	_sedan_body(s, 0.0, false)
	_floor_lights(s.length, s.width)

func _sedan_body(s: Dictionary, tall: float, is_taxi: bool) -> void:
	var L: float = s.length
	var hw: float = s.width * 0.5
	var nose := 0.15
	var tail := 0.10
	var d := {"L": L, "W": s.width, "r": 0.34, "wheels": [float(s.overhang), s.overhang + s.wheelbase], "nose": nose, "tail": tail,
		"belt_trim": CHROME,
		"deck": [Vector2(0, 0.56), Vector2(0.14, 0.70), Vector2(0.62, 0.82), Vector2(1.36, 0.92), Vector2(3.85, 0.98), Vector2(L - 0.14, 0.96), Vector2(L, 0.87)],
		"roof": [Vector2(1.30, 0.91), Vector2(2.04, 1.33 + tall), Vector2(2.50, 1.43 + tall), Vector2(3.12, 1.42 + tall), Vector2(3.56, 1.33 + tall), Vector2(4.28, 0.97)],
		"glass": [Vector2(1.38, 2.04), Vector2(3.56, 4.24)], "side_glass": [Vector2(1.64, 3.92)], "pillars": [2.70, 3.48]}
	if is_taxi:
		d.flank = CHECKER
	_shell(d)
	var hw_f := hw * (1.0 - nose)
	var hw_r := hw * (1.0 - tail)
	_bumper(-0.01, hw_f * 0.98, 0.27, 0.44, 0.072, true, true)
	_bumper(L + 0.01, hw_r * 0.98, 0.28, 0.46, 0.068, false, true)
	if not is_taxi:
		_side_trim(1.34, 3.28, hw, 0.52, 0.555, CHROME)
		_side_trim(1.34, 3.28, hw, 0.495, 0.52, TRIM)
	_grille(-0.036, 0.35, 0.49, 0.64, true)
	_headlights(0.39, hw_f * 0.92, 0.50, 0.64, 0.008, 0.15, true, true)
	_taillights(0.34, hw_r * 0.93, 0.71, 0.85, L - 0.055, 0.08, true, true)
	# Chrome trunk garnish strip between taillights.
	_box(L + 0.012, L + 0.038, 0.33, 0.77, 0.81, [TRIM, CHROME, TRIM, TRIM])
	_chmsl(0.16, 1.04, 4.18)
	_plate(L + 0.045, 0.53)
	_plate(-0.082, 0.30, true)
	_exhaust([-0.52, 0.52], 0.24, L - 0.01, 0.036)
	_mirrors(1.74, 0.82, 0.93, 0.11)
	_handles([2.58, 3.38], hw * 0.98, 0.83, CHROME)
	_wipers(1.36, hw * 0.78, 0.94)

func _taxi(s: Dictionary) -> void:
	_sedan_body(s, 0.08, true)
	# Sculpted NYC roof taxi medallion: dark mounting plinth + glowing warm amber/ivory dome + cap.
	_box(2.50, 2.86, 0.38, 1.50, 1.54, [TRIM, TRIM, TRIM, TRIM])
	_uv_box(2.54, 2.82, 0.35, 1.54, 1.70, [SIGN, SIGN, SIGN, TRIM], 0.0, 1.0)
	_box(2.57, 2.79, 0.32, 1.70, 1.725, [TRIM, TRIM, TRIM, TRIM])
	_glow(Vector3(0.0, 1.63, 2.52 - fo), G_MARKER, 0.38)
	_glow(Vector3(0.0, 1.63, 2.84 - fo), G_MARKER, 0.34)
	_floor_lights(s.length, s.width)

func _van(s: Dictionary) -> void:
	var L: float = s.length
	var hw: float = s.width * 0.5
	var nose := 0.11
	var tail := 0.03
	_shell({"L": L, "W": s.width, "r": 0.35, "wheels": [float(s.overhang), s.overhang + s.wheelbase], "nose": nose, "tail": tail, "lean": 0.09,
		"deck": [Vector2(0, 0.68), Vector2(0.12, 0.88), Vector2(0.75, 1.12), Vector2(1.22, 1.18), Vector2(L, 1.18)],
		"roof": [Vector2(0.70, 1.10), Vector2(1.55, 2.00), Vector2(2.00, 2.20), Vector2(3.05, 2.25), Vector2(L - 0.16, 2.22), Vector2(L - 0.04, 2.08), Vector2(L, 1.18)],
		"glass": [Vector2(0.78, 1.55)], "side_glass": [Vector2(1.05, 2.25)], "pillars": [1.45]})
	var hw_f := hw * (1.0 - nose)
	var hw_r := hw * (1.0 - tail)
	_bumper(-0.01, hw_f * 0.98, 0.34, 0.54, 0.075, true, true)
	_bumper(L + 0.01, hw_r * 0.98, 0.35, 0.54, 0.075, false, true)
	_side_trim(1.42, 3.78, hw, 0.56, 0.62, TRIM)
	_grille(-0.036, 0.46, 0.62, 0.87, true)
	_headlights(0.50, hw_f * 0.92, 0.66, 0.86, 0.012, 0.15, true, false)
	# Rear double doors with recessed windows, center seam & chrome handle.
	for x: float in [-1.0, 1.0]:
		_box(L - 0.02, L + 0.015, 0.38, 1.42, 1.97, [TRIM, TRIM, TRIM, TRIM], x * 0.44)
		_uv_box(L - 0.01, L + 0.022, 0.34, 1.46, 1.93, [TRIM, GLASS, TRIM, TRIM], x * 0.44)
	_box(L - 0.02, L + 0.024, 0.014, 0.56, 2.12, [TRIM, TRIM, TRIM, TRIM])
	_box(L + 0.015, L + 0.045, 0.03, 1.12, 1.24, [CHROME, CHROME, CHROME, CHROME], 0.09)
	# Sliding side door rail trim on right flank.
	_box(2.35, 4.45, 0.016, 1.14, 1.185, [TRIM, TRIM, TRIM, TRIM], hw * 0.985)
	_taillights(0.76, hw_r * 0.94, 0.90, 1.36, L - 0.045, 0.07, true, true)
	_chmsl(0.16, 2.12, L - 0.02)
	_plate(L + 0.045, 0.62)
	_plate(-0.085, 0.38, true)
	_exhaust([-0.62], 0.29, L - 0.02, 0.04)
	_mirrors(1.34, 0.92, 1.16, 0.30, true)
	_handles([1.96], hw * 0.98, 1.02, TRIM)
	_wipers(0.80, hw * 0.78, 1.14)
	_floor_lights(L, s.width)

func _box_truck(s: Dictionary) -> void:
	var L: float = s.length
	_cab(2.12, 2.12, 2.38, 0.42, [float(s.overhang)], 1.20)
	# Aero roof wind fairing bridging cab to cargo box.
	_flat([Vector3(-0.92, 2.36, 0.75 - fo), Vector3(0.92, 2.36, 0.75 - fo), Vector3(1.06, 3.16, 2.24 - fo), Vector3(-1.06, 3.16, 2.24 - fo)], Vector3(0.0, 0.88, -0.47).normalized(), PAINT)
	# Chassis frame rails + rear axle + mudflaps.
	_box(1.9, L - 0.1, 0.50, 0.50, 0.82, [TRIM, TRIM, TRIM, TRIM])
	_box(2.24, L, s.width * 0.5, 0.96, 3.22, [CARGO, CARGO, CARGO, CARGO])
	# Bright extruded aluminum box frame rails & lower rub rail.
	_box(2.23, L + 0.015, s.width * 0.5 + 0.02, 0.90, 1.00, [CHROME, CHROME, CHROME, CHROME])
	_box(2.23, L + 0.015, s.width * 0.5 + 0.02, 3.16, 3.24, [CHROME, CHROME, CHROME, CHROME])
	for sx: float in [-1.0, 1.0]:
		_box(2.22, 2.30, 0.035, 0.96, 3.22, [CHROME, CHROME, CHROME, CHROME], sx * (s.width * 0.5))
		_box(L - 0.06, L + 0.02, 0.035, 0.96, 3.22, [CHROME, CHROME, CHROME, CHROME], sx * (s.width * 0.5))
	# Rear roll-up door seam & chrome latch handle.
	_box(L - 0.015, L + 0.022, 0.018, 1.02, 3.12, [TRIM, TRIM, TRIM, TRIM])
	_box(L + 0.01, L + 0.04, 0.22, 1.08, 1.14, [CHROME, CHROME, CHROME, CHROME])
	# Vertical chrome exhaust stack behind cab.
	_cyl_y(0.96, 2.15, 0.75, 2.95, 0.055, 6, CHROME)
	_axle(s.overhang + s.wheelbase, 1.08, 0.42, 0.46)
	for x: float in [-1.0, 1.0]:
		# Rear mudflaps & side marker lights.
		_box(s.overhang + s.wheelbase + 0.48, s.overhang + s.wheelbase + 0.52, 0.24, 0.24, 0.88, [TRIM, TRIM, TRIM, TRIM], x * 0.95)
		for k in 3:
			_uv_box(2.34 + k * 2.45, 2.44 + k * 2.45, 0.03, 3.10, 3.17, [MARKER, MARKER, MARKER, MARKER], x * (s.width * 0.5 + 0.02))
	# 5 iconic amber roof clearance lights across the front top of the cargo box!
	for mx: float in [-0.98, -0.30, 0.0, 0.30, 0.98]:
		_uv_box(2.19, 2.26, 0.055, 3.16, 3.24, [MARKER, TRIM, MARKER, MARKER], mx)
		_glow(Vector3(mx, 3.20, 2.18 - fo), G_MARKER, 0.20)
	# Rear steel step bumper & taillights.
	_box(L - 0.14, L + 0.04, 1.08, 0.50, 0.66, [CHROME, CHROME, TRIM, TRIM])
	_taillights(0.76, 1.10, 0.70, 0.88, L - 0.03, 0.06, true, true)
	_plate(L + 0.045, 0.52)
	_floor_lights(L, s.width)

## Cab-over cab: length, width, height, wheel radius, axle positions, window sill.
func _cab(L: float, W: float, H: float, r: float, wheels: Array, sill: float) -> void:
	var hw := W * 0.5
	var nose := 0.06
	_shell({"L": L, "W": W, "r": r, "wheels": wheels, "nose": nose, "tail": 0.0, "clear": 0.36, "lean": 0.06, "reach": 0.42,
		"deck": [Vector2(0, sill), Vector2(L, sill)],
		"roof": [Vector2(0.0, sill), Vector2(0.28, H - 0.30), Vector2(0.55, H - 0.04), Vector2(L - 0.1, H), Vector2(L, sill)],
		"glass": [Vector2(0.02, 0.28)], "side_glass": [Vector2(0.24, L - 0.62)], "pillars": []})
	var hw_f := hw * (1.0 - nose)
	# Heavy chrome front bumper + bold slatted chrome radiator grille clear of front nose curve.
	_bumper(-0.015, hw_f * 0.98, 0.38, 0.57, 0.085, true, true, CHROME)
	_grille(-0.032, W * 0.32, 0.68, sill - 0.08, true, 0.06)
	_headlights(W * 0.27, hw_f * 0.92, 0.60, 0.76, -0.01, 0.12, true, false)
	_plate(-0.102, 0.41, true)
	_mirrors(0.18, hw + 0.02, sill + 0.12, 0.56, true)
	_handles([L - 0.72], hw * 0.98, sill - 0.18, CHROME)
	_wipers(0.04, hw * 0.78, sill + 0.02)

func _bus(s: Dictionary) -> void:
	var L: float = s.length
	var hw: float = s.width * 0.5
	_shell({"L": L, "W": s.width, "r": 0.48, "wheels": [float(s.overhang), s.overhang + s.wheelbase], "nose": 0.07, "tail": 0.04, "clear": 0.30, "lean": 0.04, "reach": 0.48, "lit": true, "pillar": TRIM, "flare": 0.012,
		"deck": [Vector2(0, 1.12), Vector2(L, 1.12)],
		"roof": [Vector2(0.0, 1.12), Vector2(0.16, 2.48), Vector2(0.32, 2.98), Vector2(0.75, 3.12), Vector2(L - 0.5, 3.12), Vector2(L - 0.12, 2.92), Vector2(L, 1.12)],
		"glass": [Vector2(0.02, 0.16)], "side_glass": [Vector2(0.28, L - 0.48)], "pillars": [1.55, 2.95, 4.35, 5.75, 7.15, 8.55, 9.95]})
	# Recessed illuminated amber front destination header framed in dark bezel.
	_box(0.08, 0.30, 0.90, 2.54, 2.88, [TRIM, TRIM, TRIM, TRIM])
	_uv_box(0.06, 0.14, 0.84, 2.58, 2.84, [SIGN, -1, TRIM, TRIM], 0.0, 0.0)
	# Sleek roof HVAC pod with side louver trim.
	_box(1.1, L - 0.9, 0.86, 3.10, 3.28, [TRIM, TRIM, TRIM, PAINT])
	_box(1.4, L - 1.2, 0.88, 3.14, 3.23, [TRIM, TRIM, GRILLE, -1])
	# Rear engine ventilation grille & chrome bumper accents.
	_uv_box(L - 0.03, L + 0.035, 0.88, 1.28, 1.98, [-1, GRILLE, TRIM, TRIM])
	var hw_f := hw * (1.0 - 0.07)
	var hw_r := hw * (1.0 - 0.04)
	_bumper(-0.01, hw_f * 0.98, 0.34, 0.55, 0.08, true, false)
	_bumper(L + 0.01, hw_r * 0.98, 0.36, 0.57, 0.08, false, false)
	# Crisp chrome & accent waist stripe along full flank.
	_box(0.35, L - 0.25, hw + 0.008, 1.00, 1.05, [ACCENT, ACCENT, ACCENT, ACCENT])
	_box(0.35, L - 0.25, hw + 0.010, 1.05, 1.08, [CHROME, CHROME, CHROME, CHROME])
	# Front transit grille + twin headlights + 5 amber roof clearance markers.
	_grille(-0.02, 0.56, 0.62, 0.86, true, 0.05)
	_headlights(0.72, 1.10, 0.60, 0.80, -0.025, 0.10, true)
	for mx: float in [-1.05, -0.32, 0.0, 0.32, 1.05]:
		_uv_box(0.24, 0.32, 0.05, 2.98, 3.05, [MARKER, TRIM, MARKER, MARKER], mx)
	_taillights(0.92, 1.16, 0.86, 1.34, L - 0.03, 0.075, true, true)
	_chmsl(0.24, 2.90, L - 0.08)
	_plate(L + 0.045, 0.64)
	_plate(-0.095, 0.40, true)
	_mirrors(0.06, hw + 0.02, 1.85, 0.46, true)
	_wipers(0.06, hw * 0.82, 1.16)
	_floor_lights(L, s.width)

func _semi(s: Dictionary) -> void:
	_cab(2.48, 2.50, 3.55, 0.50, [1.4], 1.75)
	# Sculpted roof aero fairing, frame rails, vertical chrome stacks & cylindrical chrome fuel tanks.
	_flat([Vector3(-1.08, 3.45, 0.72 - fo), Vector3(1.08, 3.45, 0.72 - fo), Vector3(1.08, 3.96, 2.34 - fo), Vector3(-1.08, 3.96, 2.34 - fo)], Vector3(0.0, 0.94, -0.34).normalized(), PAINT)
	_box(2.26, 2.34, 1.08, 3.40, 3.96, [TRIM, TRIM, TRIM, TRIM])
	_box(2.30, 6.25, 0.46, 0.60, 0.96, [TRIM, TRIM, TRIM, TRIM])
	for x: float in [-1.0, 1.0]:
		# Dual vertical chrome exhaust stacks behind cab!
		_cyl_y(x * 1.12, 2.52, 0.95, 3.88, 0.075, 8, CHROME)
		# Cylindrical chrome diesel fuel tanks with dark mounting straps.
		_cyl_z(x * 0.92, 0.74, 2.55, 3.92, 0.28, 10, CHROME, true, true, false)
		for su: float in [2.82, 3.65]:
			_cyl_z(x * 0.92, 0.74, su - 0.03, su + 0.03, 0.292, 10, TRIM, false, false, false)
		# Rear mudflaps behind tandem drive axles.
		_box(6.18, 6.23, 0.28, 0.24, 0.92, [TRIM, TRIM, TRIM, TRIM], x * 0.98)
	# 5 amber cab roof clearance lights.
	for mx: float in [-0.95, -0.34, 0.0, 0.34, 0.95]:
		_uv_box(0.32, 0.40, 0.055, 3.52, 3.60, [MARKER, TRIM, MARKER, MARKER], mx)
		_glow(Vector3(mx, 3.56, 0.31 - fo), G_MARKER, 0.22)
	_axle(1.4 + 3.25, 1.22, 0.50, 0.55)
	_axle(1.4 + 4.35, 1.22, 0.50, 0.55)
	_inds(1.12, 0.62, 0.02, 6.22)
	_ground(-30.0, 0.2, 5.5, G_POOL)
	_ground(-0.5, 6.5, 1.7, G_SHADOW, 0.03)

## Origin at the kingpin. Rear overhang matches the vehicle's length in types.gd.
func _trailer() -> void:
	fo = 0.95
	var L := 12.55
	_box(0.0, L, 1.27, 1.20, 3.96, [CARGO, CARGO, CARGO, CARGO])
	# Bright aluminum upper/lower frame extrusions.
	_box(0.0, L + 0.015, 1.29, 1.12, 1.24, [CHROME, CHROME, CHROME, CHROME])
	_box(0.0, L + 0.015, 1.29, 3.88, 3.98, [CHROME, CHROME, CHROME, CHROME])
	# Aero side underride skirts + landing gear legs.
	_box(4.4, 8.2, 1.20, 0.46, 1.12, [TRIM, TRIM, TRIM, TRIM])
	_box(4.4, 8.2, 1.21, 0.41, 0.46, [ACCENT, ACCENT, ACCENT, ACCENT])
	for sx: float in [-1.0, 1.0]:
		_box(2.55, 2.75, 0.06, 0.38, 1.16, [TRIM, TRIM, TRIM, TRIM], sx * 0.88)
	_box(3.0, L - 0.3, 0.50, 0.90, 1.12, [TRIM, TRIM, TRIM, TRIM])
	_box(L - 0.015, L + 0.025, 0.02, 1.24, 3.86, [TRIM, TRIM, TRIM, TRIM])
	_box(L - 0.16, L + 0.04, 1.16, 0.48, 0.66, [CHROME, CHROME, TRIM, TRIM])
	_axle(fo + 8.1, 1.22, 0.50, 0.55)
	_axle(fo + 9.3, 1.22, 0.50, 0.55)
	for x: float in [-1.0, 1.0]:
		for k in 5:
			_uv_box(0.35 + k * 2.92, 0.48 + k * 2.92, 0.025, 1.28, 1.35, [MARKER, MARKER, MARKER, MARKER], x * 1.29)
		_uv_box(L, L + 0.035, 0.06, 3.82, 3.90, [TAIL, TAIL, TAIL, TAIL], x * 1.12)
		_box(fo + 9.82, fo + 9.87, 0.28, 0.22, 0.92, [TRIM, TRIM, TRIM, TRIM], x * 0.98)
	# Triple red rear center identification markers at roof line.
	for cx: float in [-0.22, 0.0, 0.22]:
		_uv_box(L, L + 0.035, 0.045, 3.82, 3.90, [TAIL, TAIL, TAIL, TAIL], cx)
	_taillights(0.76, 1.14, 0.90, 1.08, L - 0.02, 0.06, true, true)
	_plate(L + 0.048, 0.52)
	_ground(L - 1.5, L + 4.0, 2.2, G_TAIL_POOL)
	_ground(-0.5, L + 0.5, 1.8, G_SHADOW, 0.03)

func _wedge(s: Dictionary) -> void:
	var L: float = s.length
	var hw: float = s.width * 0.5
	var nose := 0.14
	var tail := 0.07
	_shell({"L": L, "W": s.width, "r": 0.35, "wheels": [float(s.overhang), s.overhang + s.wheelbase], "nose": nose, "tail": tail, "clear": 0.14, "lean": 0.60, "flare": 0.034,
		"deck": [Vector2(0, 0.42), Vector2(0.14, 0.52), Vector2(0.56, 0.70), Vector2(0.98, 0.79), Vector2(1.40, 0.80), Vector2(1.75, 0.81), Vector2(3.55, 0.89), Vector2(L - 0.10, 0.92), Vector2(L, 0.85)],
		"roof": [Vector2(1.20, 0.78), Vector2(2.20, 1.09), Vector2(2.60, 1.14), Vector2(3.00, 1.12), Vector2(4.36, 0.91)],
		"glass": [Vector2(1.26, 2.24), Vector2(3.04, 3.88)], "side_glass": [Vector2(1.60, 3.28)], "pillars": [2.94]})
	var hw_f := hw * (1.0 - nose)
	var hw_r := hw * (1.0 - tail)
	# Sleek flush nose intake + integrated recessed slit headlights (no protruding blocks).
	_grille(-0.025, 0.54, 0.21, 0.33, false, 0.07)
	_headlights(0.24, hw_f * 0.88, 0.39, 0.455, 0.012, 0.13, true, false)
	# Full-width smoked exotic taillight bar + rear diffuser + quad chrome exhaust tips!
	_taillights(0.06, hw_r * 0.93, 0.73, 0.82, L - 0.025, 0.065, true, true)
	_box(L - 0.05, L + 0.05, 0.78, 0.20, 0.46, [TRIM, GRILLE, TRIM, TRIM])
	_exhaust([-0.46, -0.34, 0.34, 0.46], 0.25, L + 0.01, 0.036)
	# Rear engine deck louver slats + sculpted exotic wing on twin struts.
	for k in 4:
		var lu := 3.16 + k * 0.17
		_box(lu, lu + 0.07, 0.46, 0.96 - k * 0.035, 1.00 - k * 0.035, [TRIM, TRIM, TRIM, TRIM])
	_box(L - 0.36, L + 0.03, 0.94, 1.00, 1.045, [PAINT, PAINT, PAINT, PAINT], 0.0, TRIM)
	for x: float in [-1.0, 1.0]:
		_box(L - 0.30, L - 0.11, 0.024, 0.86, 1.02, [TRIM, TRIM, TRIM, TRIM], x * 0.68)
		# Side NACA air intake scoop behind door + subtle neon sill accent.
		_box(2.75, 3.25, 0.03, 0.36, 0.64, [TRIM, TRIM, TRIM, TRIM], x * (hw - 0.015))
		_box(1.50, 3.00, 0.014, 0.19, 0.22, [ACCENT, ACCENT, ACCENT, ACCENT], x * (hw - 0.01))
	_chmsl(0.18, 1.05, L - 0.02)
	_plate(L + 0.05, 0.50)
	_mirrors(1.74, 0.84, 0.81, 0.085)
	_wipers(1.26, hw * 0.72, 0.81)
	_ground(-0.9, L + 0.9, 2.0, G_UNDER, 0.045)
	_floor_lights(L, s.width)
