extends RefCounted
## Meshes and collision for one piece of a passage. See passage.gdshader for what the vertex data means.

const TOP := 5.3                ## Ceiling.
const STEP := 4.0
static var lamp_color := Color(1.0, 0.55, 0.22)
static var _mat: ShaderMaterial
static var _ground: ShaderMaterial
static var _props := {}

class Bits:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var t := PackedFloat32Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var c0 := PackedFloat32Array()
	var idx := PackedInt32Array()
	func quad(p: Array, nn: Vector3, along: Vector3, u: Array, s0: float, s1: float, kind: float, col: Color, w: float, tube: float, d0 := 60.0, d1 := 60.0) -> void:
		var o := v.size()
		for i in 4:
			v.append(p[i])
			n.append(nn)
			t.append_array([along.x, along.y, along.z, 1.0])
			c.append(col)
			uv.append(u[i])
			uv2.append(Vector2(s0 if i < 2 else s1, kind))
			c0.append_array([w, tube, d0 if i < 2 else d1, 0.0])
		# Front faces run clockwise; work out which way round this one lies.
		var turn: Vector3 = (p[1] - p[0]).cross(p[2] - p[0]) + (p[2] - p[0]).cross(p[3] - p[0])
		if turn.dot(nn) > 0.0:
			idx.append_array([o, o + 2, o + 1, o, o + 3, o + 2])
		else:
			idx.append_array([o, o + 1, o + 2, o, o + 2, o + 3])
	## Oriented box. a, b, h: half axes.
	func box(m: Vector3, a: Vector3, b: Vector3, h: Vector3, q: Vector2, s: float, kind: float, col: Color, w: float, tube := 0.0) -> void:
		for f: Array in [[a, b, h], [-a, h, b], [b, h, a], [-b, a, h], [h, a, b], [-h, b, a]]:
			var x: Vector3 = f[0]
			var y: Vector3 = f[1]
			var z: Vector3 = f[2]
			quad([m + x - y - z, m + x - y + z, m + x + y + z, m + x + y - z], x.normalized(), Vector3.FORWARD, [q, q, q, q], s, s, kind, col, w, tube)
	func mesh(mat: Material) -> ArrayMesh:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_TANGENT] = t
		a[Mesh.ARRAY_COLOR] = c
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_TEX_UV2] = uv2
		a[Mesh.ARRAY_CUSTOM0] = c0
		a[Mesh.ARRAY_INDEX] = idx
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		m.surface_set_material(0, mat)
		return m

static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://src/journey/passage.gdshader")
		_mat.set_shader_parameter("noise_tex", load("res://src/atmosphere/textures/noise.res"))
	return _mat

## The same shader; a plain plane has no kinds, so this copy is told what it is.
static func ground_material() -> ShaderMaterial:
	if _ground == null:
		_ground = ShaderMaterial.new()
		var s := Shader.new()
		s.code = (load("res://src/journey/passage.gdshader") as Shader).code.replace("kind = UV2.y;", "kind = 7.0;").replace("c0 = CUSTOM0;", "c0 = vec4(4.5, 0.0, 60.0, 0.0);")
		_ground.shader = s
		_ground.set_shader_parameter("noise_tex", load("res://src/atmosphere/textures/noise.res"))
	return _ground

static func home(p: Vector3) -> void:
	material().set_shader_parameter("home", p)
	ground_material().set_shader_parameter("home", p)

static func daylight(c: Color) -> void:
	material().set_shader_parameter("daylight", Vector3(c.r, c.g, c.b))

## Colours of one passage. lamps: 0 orange sodium, 1 green-white, 2 warm white.
static func dress(scene: String, lamps: int, stripe: Color) -> void:
	lamp_color = [Color(1.0, 0.52, 0.20), Color(0.80, 1.0, 0.86), Color(1.0, 0.82, 0.58)][lamps]
	var m := material()
	m.set_shader_parameter("lamp_color", Vector3(lamp_color.r, lamp_color.g, lamp_color.b))
	m.set_shader_parameter("stripe", Vector3(stripe.r, stripe.g, stripe.b) * 0.75)
	m.set_shader_parameter("open_lamps", 1.0 if scene in ["bridge", "rain"] else 0.0)
	var g := ground_material()
	if scene == "desert":
		g.set_shader_parameter("ground_a", Vector3(0.24, 0.165, 0.11))
		g.set_shader_parameter("ground_b", Vector3(0.17, 0.125, 0.10))
	else:
		g.set_shader_parameter("ground_a", Vector3(0.055, 0.070, 0.040))
		g.set_shader_parameter("ground_b", Vector3(0.030, 0.045, 0.040))

static func build(p: Node, a: int, b: int) -> Node3D:
	var out := Node3D.new()
	var bits := Bits.new()
	var solid := PackedVector3Array()
	var o: Vector3 = p.pts[a]
	var count: int = p.pts.size()
	var concrete := Color(0.34, 0.32, 0.33)
	var hill := Color(0.16, 0.15, 0.10)
	var rows := []
	for i in range(a, b + 1):
		var r: Vector3 = p.right(i) + Vector3.UP * p.tilt[i]
		rows.append([p.pts[i] - o + Vector3.UP * _lift(p, i), r, p.half[i], p.to_daylight(i)])
	for i in range(a, b):
		var e: Array = rows[i - a]
		var f: Array = rows[i - a + 1]
		var along: Vector3 = (f[0] - e[0]).normalized()
		var s0 := i * STEP
		var s1 := s0 + STEP
		var inside: bool = p.tube[i] == 1 and p.tube[mini(i + 1, count - 1)] == 1
		var w0: float = e[2]
		var w1: float = f[2]
		var tb := 1.0 if inside else 0.0
		# Profile points as (offset from the wall line, height); x is mirrored for the other side.
		_span(bits, solid, e, f, along, Vector2(-w0, 0), Vector2(w0, 0), Vector2(-w1, 0), Vector2(w1, 0), s0, s1, 0.0, Color.WHITE, tb, true)
		for sg: float in [-1.0, 1.0]:
			if inside:
				# Beveled safety curb grounds the wall into the tarmac (visual only; wall collision holds the bore).
				var curb := Color(0.28, 0.26, 0.27)
				_span(bits, solid, e, f, along, Vector2((w0 - 0.36) * sg, 0), Vector2((w0 - 0.24) * sg, 0.24), Vector2((w1 - 0.36) * sg, 0), Vector2((w1 - 0.24) * sg, 0.24), s0, s1, 5.0, curb, 1.0, false, sg < 0.0)
				_span(bits, solid, e, f, along, Vector2((w0 - 0.24) * sg, 0.24), Vector2(w0 * sg, 0.26), Vector2((w1 - 0.24) * sg, 0.24), Vector2(w1 * sg, 0.26), s0, s1, 5.0, curb * 1.1, 1.0, false, sg < 0.0)
				_span(bits, solid, e, f, along, Vector2(w0 * sg, 0), Vector2(w0 * sg, 4.2), Vector2(w1 * sg, 0), Vector2(w1 * sg, 4.2), s0, s1, 1.0, Color.WHITE, 1.0, true, sg < 0.0)
				_span(bits, solid, e, f, along, Vector2(w0 * sg, 4.2), Vector2((w0 - 0.9) * sg, TOP), Vector2(w1 * sg, 4.2), Vector2((w1 - 0.9) * sg, TOP), s0, s1, 2.0, Color.WHITE, 1.0, false, sg < 0.0)
				var out0 := w0 + 0.6
				var out1 := w1 + 0.6
				if p.berm:
					_span(bits, solid, e, f, along, Vector2((out0 + 1.0) * sg, 6.7), Vector2((out0 + 4.5) * sg, 4.2), Vector2((out1 + 1.0) * sg, 6.7), Vector2((out1 + 4.5) * sg, 4.2), s0, s1, 4.0, hill * 1.15, 1.0, false, sg < 0.0)
					_span(bits, solid, e, f, along, Vector2((out0 + 4.5) * sg, 4.2), Vector2((out0 + 9.0) * sg, -3.0), Vector2((out1 + 4.5) * sg, 4.2), Vector2((out1 + 9.0) * sg, -3.0), s0, s1, 4.0, hill, 1.0, false, sg < 0.0)
				else:
					_span(bits, solid, e, f, along, Vector2(out0 * sg, 6.2), Vector2(out0 * sg, -2.5), Vector2(out1 * sg, 6.2), Vector2(out1 * sg, -2.5), s0, s1, 4.0, concrete * 0.8, 1.0, false, sg < 0.0)
			else:
				_edge(bits, solid, p, e, f, along, sg, i, s0, s1)
		if inside:
			_span(bits, solid, e, f, along, Vector2(w0 - 0.9, TOP), Vector2(-w0 + 0.9, TOP), Vector2(w1 - 0.9, TOP), Vector2(-w1 + 0.9, TOP), s0, s1, 2.0, Color.WHITE, 1.0, true)
			var rf0 := w0 + (1.6 if p.berm else 0.6)
			var rf1 := w1 + (1.6 if p.berm else 0.6)
			var ry := 6.7 if p.berm else 6.2
			_span(bits, solid, e, f, along, Vector2(-rf0, ry), Vector2(rf0, ry), Vector2(-rf1, ry), Vector2(rf1, ry), s0, s1, 4.0, hill * 1.2 if p.berm else concrete * 0.8, 1.0, false)
			if i % 3 == 0:              # Structural concrete rib & curb delineator every 12 m.
				var rib_col := Color(0.22, 0.21, 0.23)
				bits.box(e[0] + Vector3.UP * (TOP - 0.10), e[1] * (w0 - 0.92), along * 0.24, Vector3.UP * 0.10, Vector2(0, TOP), s0, 2.0, rib_col, w0, 1.0)
				for sg: float in [-1.0, 1.0]:
					bits.box(e[0] + e[1] * ((w0 - 0.07) * sg) + Vector3.UP * 2.2, e[1] * 0.07, along * 0.22, Vector3.UP * 2.0, Vector2(w0 * sg, 2.2), s0, 5.0, rib_col, w0, 1.0)
					var refl := Color(1.0, 0.62, 0.20) if sg > 0.0 else Color(0.95, 0.92, 0.85)
					bits.box(e[0] + e[1] * ((w0 - 0.28) * sg) + Vector3.UP * 0.30, e[1] * 0.04, along * 0.04, Vector3.UP * 0.06, Vector2(w0 * sg, 0.3), s0, 9.0, refl, w0, 1.0)
			if i % 3 == 1:              # Recessed lamp housing + glowing diffuser each side, every 12 m.
				for sg: float in [-1.0, 1.0]:
					var m: Vector3 = (e[0] + f[0]) * 0.5 + e[1] * ((w0 - 1.25) * sg) + Vector3.UP * (TOP - 0.16)
					bits.box(m + Vector3.UP * 0.06, e[1] * 0.22, along * 1.38, Vector3.UP * 0.05, Vector2(w0 * sg, TOP), s0, 2.0, Color(0.14, 0.14, 0.16), w0, 1.0)
					bits.box(m - Vector3.UP * 0.03, e[1] * 0.16, along * 1.28, Vector3.UP * 0.06, Vector2(w0 * sg, TOP), s0, 3.0, Color.WHITE, w0, 1.0)
		if (p.tube[i] == 1) != (p.tube[mini(i + 1, count - 1)] == 1):
			var opens: bool = p.tube[i] == 1
			_portal(bits, solid, out, p, f if opens else e, along * (1.0 if opens else -1.0), i, "")
	if a == 0:
		_portal(bits, solid, out, p, rows[0], -(rows[1][0] - rows[0][0]).normalized(), 0, p.title)
	if p.done and b == count - 1:
		_portal(bits, solid, out, p, rows[-1], (rows[-1][0] - rows[-2][0]).normalized(), b, "")
	var mi := MeshInstance3D.new()
	mi.mesh = bits.mesh(material())
	mi.layers = 2
	mi.extra_cull_margin = 2.0
	out.add_child(mi)
	_scenery(out, p, rows, a, b)
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(solid)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	var body := StaticBody3D.new()
	body.collision_mask = 0
	var pm := PhysicsMaterial.new()
	pm.friction = 0.1
	body.physics_material_override = pm
	body.add_child(cs)
	out.add_child(body)
	return out

## The passage's own paving rises out of the old road and sinks into the new one, so no wheel meets a step.
static func _lift(p: Node, i: int) -> float:
	var h := 0.09 * smoothstep(0.0, 4.0, float(i))
	if p.done:
		h = minf(h, 0.09 * smoothstep(0.0, 4.0, float(p.pts.size() - 1 - i)))
	return h - 0.02 * float(i == 0 or (p.done and i == p.pts.size() - 1))

static func _span(bits: Bits, solid: PackedVector3Array, e: Array, f: Array, along: Vector3, a0: Vector2, b0: Vector2, a1: Vector2, b1: Vector2, s0: float, s1: float, kind: float, col: Color, tb: float, hard: bool, flip := false) -> void:
	if flip:
		var t := a0
		a0 = b0
		b0 = t
		t = a1
		a1 = b1
		b1 = t
	var p0: Vector3 = e[0] + e[1] * a0.x + Vector3.UP * a0.y
	var p1: Vector3 = e[0] + e[1] * b0.x + Vector3.UP * b0.y
	var p2: Vector3 = f[0] + f[1] * b1.x + Vector3.UP * b1.y
	var p3: Vector3 = f[0] + f[1] * a1.x + Vector3.UP * a1.y
	var n := (p1 - p0).cross(p3 - p0).normalized()
	bits.quad([p0, p1, p2, p3], n, along, [a0, b0, b1, a1], s0, s1, kind, col, e[2], tb, e[3], f[3])
	if hard:
		solid.append_array([p0, p1, p2, p0, p2, p3])

## Edge of the road in the open: a bridge parapet, or posts and a rail.
static func _edge(bits: Bits, solid: PackedVector3Array, p: Node, e: Array, f: Array, along: Vector3, sg: float, i: int, s0: float, s1: float) -> void:
	var w0: float = e[2]
	var w1: float = f[2]
	var flip := sg < 0.0
	# Invisible wall, a little higher than what is drawn.
	var a: Vector3 = e[0] + e[1] * w0 * sg
	var b: Vector3 = f[0] + f[1] * w1 * sg
	var u := Vector3.UP * 2.4
	solid.append_array([a, a + u, b + u, a, b + u, b])
	if p.scene in ["bridge", "rain"]:
		var c := Color(0.21, 0.20, 0.23)
		_span(bits, solid, e, f, along, Vector2(w0 * sg, 0), Vector2((w0 + 0.12) * sg, 0.86), Vector2(w1 * sg, 0), Vector2((w1 + 0.12) * sg, 0.86), s0, s1, 5.0, c, 0.0, false, flip)
		_span(bits, solid, e, f, along, Vector2((w0 + 0.12) * sg, 0.86), Vector2((w0 + 0.42) * sg, 0.86), Vector2((w1 + 0.12) * sg, 0.86), Vector2((w1 + 0.42) * sg, 0.86), s0, s1, 5.0, c * 1.15, 0.0, false, flip)
		_span(bits, solid, e, f, along, Vector2((w0 + 0.42) * sg, 0.86), Vector2((w0 + 0.42) * sg, -1.6), Vector2((w1 + 0.42) * sg, 0.86), Vector2((w1 + 0.42) * sg, -1.6), s0, s1, 4.0, c * 0.8, 0.0, false, flip)
		# Slim hand rail.
		bits.box((a + b) * 0.5 + e[1] * 0.27 * sg + Vector3.UP * 1.18, e[1] * 0.035, (b - a) * 0.5, Vector3.UP * 0.035, Vector2(w0 * sg, 1.2), s0 + 2.0, 5.0, Color(0.30, 0.31, 0.34), w0)
		bits.box(a + e[1] * 0.27 * sg + Vector3.UP * 1.0, e[1] * 0.03, along * 0.03, Vector3.UP * 0.18, Vector2(w0 * sg, 1.0), s0, 5.0, Color(0.30, 0.31, 0.34), w0)
	else:
		var gravel := Color(0.20, 0.15, 0.11) if p.scene == "desert" else Color(0.075, 0.075, 0.055)
		_span(bits, solid, e, f, along, Vector2(w0 * sg, 0), Vector2((w0 + 2.2) * sg, -0.12), Vector2(w1 * sg, 0), Vector2((w1 + 2.2) * sg, -0.12), s0, s1, 5.0, gravel, 0.0, false, flip)
		_span(bits, solid, e, f, along, Vector2((w0 + 2.2) * sg, -0.12), Vector2((w0 + 5.5) * sg, -0.9), Vector2((w1 + 2.2) * sg, -0.12), Vector2((w1 + 5.5) * sg, -0.9), s0, s1, 5.0, gravel * 0.8, 0.0, false, flip)
		var steel := Color(0.34, 0.33, 0.33)
		bits.box((a + b) * 0.5 + e[1] * 0.5 * sg + Vector3.UP * 0.62, e[1] * 0.03, (b - a) * 0.5, Vector3.UP * 0.15, Vector2(w0 * sg, 0.6), s0 + 2.0, 5.0, steel, w0)
		bits.box(a + e[1] * 0.6 * sg + Vector3.UP * 0.35, e[1] * 0.05, along * 0.05, Vector3.UP * 0.4, Vector2(w0 * sg, 0.4), s0, 5.0, steel * 0.7, w0)
		if i % 6 == 0:                 # Cat's eyes on the rail lead the way.
			bits.box(a + e[1] * 0.45 * sg + Vector3.UP * 0.92, e[1] * 0.05, along * 0.02, Vector3.UP * 0.07, Vector2(w0 * sg, 0.9), s0, 9.0, Color(1.0, 0.62, 0.18) if sg > 0.0 else Color(1.0, 0.93, 0.8), w0)

## The face of a tube: an architectural 1986 portal with recessed signboard, glowing trim and deep footings. out: away from the tube.
static func _portal(bits: Bits, solid: PackedVector3Array, node: Node3D, p: Node, e: Array, out: Vector3, i: int, words: String) -> void:
	var r: Vector3 = e[1]
	var w: float = e[2]
	var m: Vector3 = e[0]
	var s := i * STEP
	var ww := w + (3.2 if p.berm else 2.0)
	var top := 8.8
	var c := Color(0.38, 0.35, 0.36) if not p.berm else Color(0.34, 0.31, 0.29)
	var deep := out * 0.82
	var up := Vector3.UP
	var lit := Color(p.tint, 0.72)
	for sg: float in [-1.0, 1.0]:
		var side := r * (ww - w) * 0.5
		# Extend piers well below road level (-2.5 m) so portals never float on cambered or sloped roads.
		bits.box(m + r * (ww + w) * 0.5 * sg + up * (top * 0.5 - 1.25), side, deep, up * (top * 0.5 + 1.25), Vector2(w * sg, 2.0), s, 4.0, c, w)
		# Pilaster buttress framing the entrance.
		bits.box(m + r * (w + 0.55) * sg + out * 0.86 + up * (top * 0.5 - 0.6), r * 0.32, out * 0.14, up * (top * 0.5 + 0.6), Vector2(w * sg, 2.5), s, 4.0, c * 1.08, w)
		# Chamfered shoulder of the opening.
		var h0 := m + r * w * sg + up * 4.2
		var h1 := m + r * (w - 0.9) * sg + up * TOP
		var h2 := m + r * w * sg + up * TOP
		var o := out * 0.82
		var q := Vector2(w * sg, 4.0)
		bits.quad([h0 + o, h2 + o, h1 + o, h1 + o], out, r, [q, q, q, q], s, s, 4.0, c, w, 0.0)
		bits.quad([h1 + o, h0 + o, h0 - o, h1 - o], (-r * sg - up).normalized(), out, [q, q, q, q], s, s, 4.0, c * 0.85, w, 0.0)
		# Glowing rim tubes framing the bore opening.
		bits.box(m + r * (w + 0.18) * sg + out * 0.88 + up * 2.05, r * 0.055, out * 0.055, up * 2.1, Vector2(w, 2), s, 6.0, lit, w)
		var d := (h1 - h0) * 0.5
		bits.box((h0 + h1) * 0.5 + (r * sg + up).normalized() * 0.22 + out * 0.88, d * 1.08, out * 0.055, d.cross(out).normalized() * 0.055, Vector2(w, 2), s, 6.0, lit, w)
		var wall := m + r * (w + 0.05) * sg - up * 0.5
		var far := m + r * ww * sg - up * 0.5
		solid.append_array([wall + deep, far + deep, far + deep + up * 8.0, wall + deep, far + deep + up * 8.0, wall + deep + up * 8.0])
	# Main header & heavy cornice ledge.
	bits.box(m + up * (TOP + top) * 0.5, r * ww, deep, up * (top - TOP) * 0.5, Vector2(0, 7), s, 4.0, c, w)
	bits.box(m + up * (top + 0.16), r * (ww + 0.35), out * 1.15, up * 0.24, Vector2(0, 8), s, 4.0, c * 1.14, w)
	bits.box(m + up * (TOP + 0.22) + out * 0.88, r * (w - 0.8), out * 0.055, up * 0.055, Vector2(0, 7), s, 6.0, lit, w)
	# Warm overhead wash lamps tucked under the cornice.
	var wash := Color(1.0, 0.68, 0.34, 0.75)
	for sg: float in [-1.0, 1.0]:
		bits.box(m + r * (w * 0.48) * sg + out * 1.02 + up * (top - 0.14), r * 0.55, out * 0.10, up * 0.05, Vector2(0, 8), s, 6.0, wash, w)
	if words != "":
		# Dark recessed signboard fascia so glowing script pops at both sunset and midnight.
		var sw := minf(w * 0.92, 6.2)
		var board_c := Color(0.055, 0.052, 0.075)
		bits.box(m + out * 0.88 + up * 7.12, r * sw, out * 0.09, up * 1.08, Vector2(0, 7), s, 4.0, board_c, w)
		# Crisp neon border bars above and below the signboard.
		var bar := Color(p.tint.lerp(Color.WHITE, 0.2), 0.78)
		bits.box(m + out * 0.99 + up * 8.20, r * sw, out * 0.035, up * 0.035, Vector2(0, 8), s, 6.0, bar, w)
		bits.box(m + out * 0.99 + up * 6.04, r * sw, out * 0.035, up * 0.035, Vector2(0, 6), s, 6.0, bar, w)
		var l := Label3D.new()
		l.text = words
		l.font = SongCard.make_font(["Snell Roundhand", "SignPainter", "Bodoni 72", "Georgia"], 700, false)
		l.font_size = 220
		l.pixel_size = minf(0.0088, (sw * 1.82) / maxf(l.font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 220).x, 1.0))
		l.outline_size = 10
		l.outline_modulate = Color(p.tint.r * 0.45, p.tint.g * 0.45, p.tint.b * 0.45, 0.75)
		l.modulate = Color(p.tint.r * 2.1 + 0.95, p.tint.g * 2.1 + 0.95, p.tint.b * 2.1 + 0.95)
		l.shaded = false
		l.double_sided = false
		l.position = m + out * 1.04 + up * 7.14
		l.basis = Basis.looking_at(-out, up)
		node.add_child(l)

# --- scenery in the open ---

static func _scenery(node: Node3D, p: Node, rows: Array, a: int, b: int) -> void:
	if p.tube[a] == 1 and p.tube[b] == 1:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = a * 7919 + 11
	var e: Array = rows[0]
	var along: Vector3 = (rows[1][0] - e[0]).normalized()
	var s := a * STEP
	var w: float = e[2]
	match p.scene:
		"bridge", "rain":
			var bits := Bits.new()
			var steel := Color(0.24, 0.25, 0.28)
			if p.tube[a] == 0:
				for sg: float in [-1.0, 1.0]:
					var foot: Vector3 = e[0] + e[1] * (w + 0.7) * sg
					bits.box(foot + Vector3.UP * 4.0, e[1] * 0.09, along * 0.09, Vector3.UP * 4.6, Vector2(w * sg, 3), s, 8.0, steel, w)
					bits.box(foot + Vector3.UP * 8.6 - e[1] * 1.0 * sg, e[1] * 1.1, along * 0.05, Vector3.UP * 0.05, Vector2(w * sg, 8), s, 8.0, steel, w)
					bits.box(foot + Vector3.UP * 8.48 - e[1] * 1.9 * sg, e[1] * 0.45, along * 0.14, Vector3.UP * 0.05, Vector2(w * sg, 8), s, 6.0, Color(1.0, 0.62, 0.26, 0.15 + 0.85 * Game.night_amount()), w)
			var c := a / 12
			var open: int = p.open_from / 12
			if (c - open) % 6 == 3 and p.tube[mini(a + 40, p.tube.size() - 1)] == 0:
				_pylon(bits, p, a, rows[0][0], e[1], along, w)
			if not bits.v.is_empty():
				_add(node, bits.mesh(material()))
		"forest":
			for kind in 2:
				var list: Array[Transform3D] = []
				for i in (34 if kind == 0 else 26):
					var j := rng.randi_range(0, rows.size() - 2)
					if p.tube[a + j] == 1:
						continue
					var sg := 1.0 if rng.randf() < 0.5 else -1.0
					var x: float = (rows[j][2] + 5.5 + pow(rng.randf(), 1.6) * (62.0 if kind == 0 else 16.0)) * sg
					var at: Vector3 = rows[j][0] + rows[j][1] * x + along * rng.randf() * STEP
					at.y = rows[j][0].y - 0.7
					var g := rng.randf_range(0.7, 1.45) if kind == 0 else rng.randf_range(0.6, 1.5)
					list.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(g, g * rng.randf_range(0.9, 1.3), g)), at))
				_scatter(node, _prop("pine%d" % (a / 12 % 3) if kind == 0 else "fern"), list)
		"desert":
			for kind in 2:
				var list: Array[Transform3D] = []
				for i in (30 if kind == 0 else 2):
					var j := rng.randi_range(0, rows.size() - 2)
					if p.tube[a + j] == 1:
						continue
					var sg := 1.0 if rng.randf() < 0.5 else -1.0
					var x: float = (rows[j][2] + 6.0 + pow(rng.randf(), 1.5) * (80.0 if kind == 0 else 40.0)) * sg
					var at: Vector3 = rows[j][0] + rows[j][1] * x
					at.y = rows[j][0].y - 0.75
					var g := rng.randf_range(0.5, 1.6) if kind == 0 else rng.randf_range(0.8, 1.3)
					list.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * g), at))
				_scatter(node, _prop("fern" if kind == 0 else "joshua"), list)
			# A line of old telegraph poles keeps you company.
			if p.tube[a] == 0 and p.tube[mini(b, p.tube.size() - 1)] == 0:
				var bits := Bits.new()
				var wood := Color(0.10, 0.075, 0.06)
				var r: Vector3 = e[1]
				var foot: Vector3 = e[0] + r * (w + 13.0)
				bits.box(foot + Vector3.UP * 3.6, r * 0.11, along * 0.11, Vector3.UP * 4.4, Vector2(w + 13, 4), s, 8.0, wood, w)
				bits.box(foot + Vector3.UP * 7.4, r * 1.1, along * 0.06, Vector3.UP * 0.07, Vector2(w + 13, 7), s, 8.0, wood, w)
				var g: Array = rows[-1]
				var next: Vector3 = g[0] + g[1] * (g[2] + 13.0)
				for x: float in [-0.95, 0.95]:
					var was: Vector3 = foot + r * x + Vector3.UP * 7.55
					for q in 8:
						var k := (q + 1) / 8.0
						var now := (foot + r * x).lerp(next + g[1] * x, k) + Vector3.UP * (7.55 - 1.1 * 4.0 * k * (1.0 - k))
						bits.box((was + now) * 0.5, r * 0.012, (now - was) * 0.5, Vector3.UP * 0.012, Vector2(w + 13, 7), s, 8.0, wood * 0.4, w)
						was = now
				_add(node, bits.mesh(material()))

## A cable-stayed tower: two legs, a crossbeam, and stays fanning down to the deck.
static func _pylon(bits: Bits, p: Node, a: int, m: Vector3, r: Vector3, along: Vector3, w: float) -> void:
	var c := Color(0.42, 0.41, 0.43)
	var s := a * STEP
	var up := Vector3.UP
	for sg: float in [-1.0, 1.0]:
		var foot := m + r * (w + 1.6) * sg - up * 9.5
		var head := m + r * 1.0 * sg + up * 46.0
		var leg := (head - foot) * 0.5
		var x := leg.cross(along).normalized()
		bits.box(foot + leg, x * 0.7, leg, along * 0.9, Vector2(w * sg, 5), s, 8.0, c, w)
		for q in range(1, 9):
			for dir: float in [-1.0, 1.0]:
				var i := a + int(dir * q * 2.6)
				if i < 1 or i >= p.pts.size() - 1:
					continue
				var deck: Vector3 = p.pts[i] - p.pts[a] + m + p.right(i) * (p.half[i] + 0.35) * sg + up * 0.9
				var high := foot + leg * 2.0 * (0.66 + q * 0.038)
				var d := (deck - high) * 0.5
				var y := d.cross(r).normalized()
				bits.box(high + d, d.cross(y).normalized() * 0.05, d, y * 0.05, Vector2(w * sg, 6), s, 8.0, Color(0.5, 0.47, 0.45), w)
	bits.box(m + up * 45.6, r * 1.8, along * 0.8, up * 1.4, Vector2(0, 40), s, 8.0, c, w)
	bits.box(m + up * 23.0, r * 3.9, along * 0.65, up * 0.85, Vector2(0, 23), s, 8.0, c * 0.95, w)
	bits.box(m + up * 22.1, r * 3.4, along * 0.12, up * 0.12, Vector2(0, 22), s, 6.0, Color(p.tint.lerp(Color(1.0, 0.72, 0.38), 0.55), 0.65), w)
	for sg: float in [-1.0, 1.0]:
		bits.box(m + r * 1.1 * sg + up * 47.6, r * 0.22, along * 0.22, up * 0.35, Vector2(0, 40), s, 6.0, Color(1.0, 0.08, 0.05, 0.95), w)

static func _add(node: Node3D, mesh: Mesh) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.extra_cull_margin = 4.0
	node.add_child(mi)

static func _scatter(node: Node3D, mesh: Mesh, list: Array[Transform3D]) -> void:
	if list.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = list.size()
	for i in list.size():
		mm.set_instance_transform(i, list[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	node.add_child(mi)

static func _prop(id: String) -> Mesh:
	if _props.has(id):
		return _props[id]
	var bits := Bits.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = id.hash()
	var far := Vector2(30, 0)
	if id.begins_with("pine"):
		bits.box(Vector3(0, 3.0, 0), Vector3(0.16, 0, 0), Vector3(0, 0, 0.16), Vector3(0, 3.4, 0), far, 24.0, 8.0, Color(0.055, 0.042, 0.035), 4.5)
		var tiers := 9
		for t in tiers:
			var k := float(t) / tiers
			var y := 1.8 + 13.2 * k
			var rad := lerpf(3.0, 0.35, pow(k, 0.85)) * rng.randf_range(0.85, 1.12)
			var lean := Vector3(rng.randf_range(-0.12, 0.12), 0, rng.randf_range(-0.12, 0.12))
			var sides := 9
			var spin := rng.randf() * TAU
			for q in sides:
				var a0 := spin + TAU * q / sides
				var a1 := spin + TAU * (q + 1) / sides
				var r0 := rad * (1.0 if q % 2 == 0 else 0.66) * rng.randf_range(0.9, 1.1)
				var tip := lean + Vector3(0, y + 2.9 - k, 0)
				var g0 := lean + Vector3(cos(a0) * r0, y - 0.35 * rad * 0.5, sin(a0) * r0)
				var g1 := lean + Vector3(cos(a1) * rad * 0.8, y, sin(a1) * rad * 0.8)
				var n := Vector3(cos((a0 + a1) * 0.5), 0.55, sin((a0 + a1) * 0.5)).normalized()
				var c := Color(0.030, 0.055, 0.042).lerp(Color(0.060, 0.095, 0.060), k) * rng.randf_range(0.85, 1.15)
				bits.quad([g0, tip, tip, g1], n, Vector3.FORWARD, [far, far, far, far], 24.0, 24.0, 8.0, c, 4.5, 0.0)
				bits.quad([g1, tip, tip, g0], -n, Vector3.FORWARD, [far, far, far, far], 24.0, 24.0, 8.0, c * 0.55, 4.5, 0.0)
	elif id == "fern":
		for q in 9:
			var a := TAU * q / 9.0 + rng.randf() * 0.5
			var d := Vector3(cos(a), 0, sin(a))
			var side := d.cross(Vector3.UP) * rng.randf_range(0.16, 0.28)
			var h := rng.randf_range(0.5, 0.95)
			var tip := d * rng.randf_range(0.5, 0.95) + Vector3.UP * h
			var c := Color(0.075, 0.072, 0.050) * rng.randf_range(0.8, 1.25)
			var n := (Vector3.UP * 1.4 + d).normalized()
			bits.quad([-side * 0.6, tip, tip + side * 0.3, side], n, Vector3.FORWARD, [far, far, far, far], 24.0, 24.0, 8.0, c, 4.5, 0.0)
			bits.quad([side, tip + side * 0.3, tip, -side * 0.6], n, Vector3.FORWARD, [far, far, far, far], 24.0, 24.0, 8.0, c, 4.5, 0.0)
	else:                              # joshua: a few crooked arms with shaggy ends
		var bark := Color(0.085, 0.065, 0.05)
		var todo := [[Vector3(0, -0.2, 0), Vector3(0.05, 1.9, 0), 0.17, 0]]
		while not todo.is_empty():
			var e: Array = todo.pop_back()
			var from: Vector3 = e[0]
			var arm: Vector3 = e[1]
			var x := arm.cross(Vector3(0.3, 0.1, 0.9)).normalized() * float(e[2])
			var z := x.cross(arm).normalized() * float(e[2])
			bits.box(from + arm * 0.5, x, arm * 0.5, z, far, 24.0, 8.0, bark, 4.5)
			var end := from + arm
			if e[3] < 2:
				for q in (3 if e[3] == 0 else 2):
					var a := rng.randf() * TAU
					todo.append([end, Vector3(cos(a) * 0.8, rng.randf_range(0.7, 1.2), sin(a) * 0.8), float(e[2]) * 0.8, int(e[3]) + 1])
			else:
				for q in 8:
					var a := TAU * q / 8.0
					var d := Vector3(cos(a) * 0.75, rng.randf_range(0.1, 0.9), sin(a) * 0.75).normalized() * 0.55
					var y := d.cross(Vector3.UP).normalized() * 0.09
					bits.quad([end - y, end + d, end + d, end + y], (d + Vector3.UP).normalized(), Vector3.FORWARD, [far, far, far, far], 24.0, 24.0, 8.0, Color(0.09, 0.10, 0.06), 4.5, 0.0)
					bits.quad([end + y, end + d, end + d, end - y], (d + Vector3.UP).normalized(), Vector3.FORWARD, [far, far, far, far], 24.0, 24.0, 8.0, Color(0.09, 0.10, 0.06), 4.5, 0.0)
	_props[id] = bits.mesh(material())
	return _props[id]
