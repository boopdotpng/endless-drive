class_name SignKit
## Road signs and traffic lights: faces, meshes, materials, and the rules for putting them beside a road.
## Everything is drawn from a handful of meshes through MultiMesh; Batch fills the instance buffers and may run on any thread
## (call prepare() once on the main thread first). road_controls.gd does the streaming; see there for how a world uses it.
##
## A sign is a row of numbers, the same as tools/mapdata/controls/build.py writes:
##   x, y, z (foot of the post), dx, dz (direction of the traffic it faces), face, height of its centre, mount
##   face >= 0 is an index from face("stop"); face < 0 is legend -1 - n of the current text atlas.
##   mount: 0 one post, 1 two posts, 2 fixed to something that is already there.
## A traffic light is a 22-number row, documented in build.py.

const MapStore := preload("res://src/core/map_store.gd")
const DIR := "res://src/roadsigns/"
const DATA := "res://data/controls/"
const STEEL := Color(0.42, 0.44, 0.45, 1.0)
const YELLOW := Color(0.62, 0.36, 0.03)
enum Style {MAST, SPAN, NEW_YORK, JAPAN, DUBAI, LED_MAST}
const MAIN := 1
const NIGHT := 2
const LED := 4
const JADE := 8
const ALWAYS := 16

static var names := {}                ## Face name -> index.
static var cells: Array = []          ## [u, v, du, dv, width, height, mount height]
static var meshes := {}
static var faces_tex: ImageTexture

static func prepare() -> void:
	if not cells.is_empty():
		return
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MapStore.resolve(DATA + "faces.json")))
	for k: String in d:
		names[k] = cells.size()
		cells.append(d[k])
	faces_tex = texture(MapStore.resolve(DATA + "faces.dat"))
	var flat := _board_mesh()
	meshes = {"board": flat, "text": flat, "post": _post_mesh(), "head": _head_mesh(false, true), "head_far": _head_mesh(false, false),
		"halo": _halo_mesh(false), "halo_bar": _halo_mesh(true), "bar": _head_mesh(true, true), "bar_far": _head_mesh(true, false), "ped": _ped_mesh()}

static func texture(path: String) -> ImageTexture:
	var im := Image.new()
	im.load_png_from_buffer(FileAccess.get_file_as_bytes(path))
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)

static func face(name: String) -> int:
	return names.get(name, -1)

static func material(kind: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = ResourceLoader.load(DIR + {"board": "board", "text": "board", "post": "post", "ped": "ped_head", "halo": "signal_halo", "halo_bar": "signal_halo"}.get(kind, "signal_head") + ".gdshader")
	if kind == "board" or kind == "text":
		m.set_shader_parameter("atlas", faces_tex)
		m.set_shader_parameter("use_legend", 1.0 if kind == "text" else 0.0)
	elif kind == "ped":
		m.set_shader_parameter("faces", faces_tex)
	return m

# --- Meshes -------------------------------------------------------------------------
class Tris:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var t := PackedVector2Array()
	var t2 := PackedVector2Array()
	func tri(a: Vector3, b: Vector3, c: Vector3, nn: Vector3, part := 0.0, ta := Vector2.ZERO, tb := Vector2.ZERO, tc := Vector2.ZERO) -> void:
		if (b - a).cross(c - a).dot(nn) > 0.0:
			var s := b
			b = c
			c = s
			var q := tb
			tb = tc
			tc = q
		v.append_array([a, b, c])
		n.append_array([nn, nn, nn])
		t.append_array([ta, tb, tc])
		t2.append_array([Vector2(part, 0), Vector2(part, 0), Vector2(part, 0)])
	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, nn: Vector3, part := 0.0, uv := false) -> void:
		var q := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)] if uv else [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
		tri(a, b, c, nn, part, q[0], q[1], q[2])
		tri(a, c, d, nn, part, q[0], q[2], q[3])
	func box(o: Vector3, h: Vector3, part := 0.0) -> void:
		for ax in 3:
			for sg: float in [-1.0, 1.0]:
				var nn := Vector3.ZERO
				nn[ax] = sg
				var a := Vector3.ZERO
				var b := Vector3.ZERO
				a[(ax + 1) % 3] = h[(ax + 1) % 3]
				b[(ax + 2) % 3] = h[(ax + 2) % 3]
				var c := o + nn * h[ax]
				quad(c - a - b, c + a - b, c + a + b, c - a + b, nn, part)
	func done() -> ArrayMesh:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_TEX_UV] = t
		a[Mesh.ARRAY_TEX_UV2] = t2
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		return m

## One metre square facing +Z, with a bare metal back.
static func _board_mesh() -> ArrayMesh:
	var s := Tris.new()
	var a := [Vector3(-0.5, 0.5, 0), Vector3(0.5, 0.5, 0), Vector3(0.5, -0.5, 0), Vector3(-0.5, -0.5, 0)]
	s.quad(a[0], a[1], a[2], a[3], Vector3.BACK, 0.0, true)
	s.quad(a[0], a[1], a[2], a[3], Vector3.FORWARD, 1.0, true)
	return s.done()

## Seven-sided tube one metre long and one wide, from y = 0 to 1.
static func _post_mesh() -> ArrayMesh:
	var s := Tris.new()
	for i in 7:
		var a := TAU * i / 7.0
		var b := TAU * (i + 1) / 7.0
		var p := Vector3(cos(a), 0, sin(a)) * 0.5
		var q := Vector3(cos(b), 0, sin(b)) * 0.5
		s.quad(p, q, q + Vector3.UP, p + Vector3.UP, (p + q).normalized())
		s.tri(p + Vector3.UP, q + Vector3.UP, Vector3.UP, Vector3.UP)
	return s.done()

## Three lamps facing +Z around the origin: a column with red on top, or a bar with red on the right.
static func _head_mesh(bar: bool, near: bool) -> ArrayMesh:
	var s := Tris.new()
	var gap := 0.36
	var r := 0.15
	var half := Vector3(gap * 1.5 + 0.02, 0.2, 0.09) if bar else Vector3(0.18, gap * 1.5, 0.1)
	s.box(Vector3(0, 0, -half.z), half)
	if near:
		s.box(Vector3(0, 0, -half.z * 1.1), Vector3(half.x + 0.13, half.y + 0.13, 0.012), 5.0)
	for i in 3:
		var o := Vector3(gap * (1 - i), 0, 0.012) if bar else Vector3(0, gap * (1 - i), 0.012)
		var m := 12 if near else 6
		for k in m:
			var a := TAU * k / m
			var b := TAU * (k + 1) / m
			var p := Vector3(cos(a), sin(a), 0) * r
			var q := Vector3(cos(b), sin(b), 0) * r
			s.tri(o, o + p, o + q, Vector3.BACK, i + 1.0, Vector2.ZERO, Vector2(p.x, p.y), Vector2(q.x, q.y))
		if near: # Visor: the upper three quarters of a tube, seen from both sides.
			for k in 8:
				var a := lerpf(-0.6, PI + 0.6, k / 8.0)
				var b := lerpf(-0.6, PI + 0.6, (k + 1) / 8.0)
				var p := Vector3(cos(a), sin(a), 0) * (r + 0.012)
				var q := Vector3(cos(b), sin(b), 0) * (r + 0.012)
				var pz := Vector3(0, 0, 0.1 + 0.14 * maxf(sin(a), 0.0))
				var qz := Vector3(0, 0, 0.1 + 0.14 * maxf(sin(b), 0.0))
				var nn := (p + q).normalized()
				s.quad(o + p, o + q, o + q + qz, o + p + pz, nn)
				s.quad(o + p, o + q, o + q + qz, o + p + pz, -nn, 4.0)
	return s.done()

## A quad per lamp, collapsed to the lamp's centre; the shader opens it towards the viewer.
static func _halo_mesh(bar: bool) -> ArrayMesh:
	var s := Tris.new()
	for i in 3:
		var o := Vector3(0.36 * (1 - i), 0, 0.2) if bar else Vector3(0, 0.36 * (1 - i), 0.2)
		var q := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
		for t: Array in [[0, 1, 2], [0, 2, 3]]:
			s.tri(o, o, o, Vector3.BACK, i + 1.0, q[t[0]], q[t[1]], q[t[2]])
	return s.done()

static func _ped_mesh() -> ArrayMesh:
	var s := Tris.new()
	s.box(Vector3(0, 0, -0.1), Vector3(0.2, 0.21, 0.1))
	s.quad(Vector3(-0.17, 0.18, 0.006), Vector3(0.17, 0.18, 0.006), Vector3(0.17, -0.18, 0.006), Vector3(-0.17, -0.18, 0.006), Vector3.BACK, 1.0, true)
	return s.done()

# --- Instances ------------------------------------------------------------------------
## Instance buffers for one neighbourhood, relative to (ox, oz). Reads only what prepare() made, so any thread may fill it.
class Batch:
	const KINDS: Array[String] = ["board", "text", "post", "head", "head_far", "bar", "bar_far", "ped", "halo", "halo_bar"]
	var ox := 0.0
	var oz := 0.0
	var eye := Vector2.ZERO        ## Viewer, relative to the origin.
	var texts: Array = []          ## Legend cells: u, v, du, dv, width, height, mount height, r, g, b.
	var buf := {}
	var knocked := {}              ## Snapshot of knocked post keys (Vector2i -> true), read-only on worker.
	var knock_map := {}            ## Post key -> metadata + MultiMesh indices for nearby mount==0 signs.

	func _init(x := 0.0, z := 0.0, legends: Array = []) -> void:
		ox = x
		oz = z
		texts = legends
		for k in KINDS:
			buf[k] = PackedFloat32Array()

	static func post_key(x: float, z: float) -> Vector2i:
		return Vector2i(roundi(x * 2.0), roundi(z * 2.0))

	func put(kind: String, b: Basis, o: Vector3, c: Color, d: Vector4) -> void:
		buf[kind].append_array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z, c.r, c.g, c.b, c.a, d.x, d.y, d.z, d.w])

	func pole(a: Vector3, b: Vector3, w: float, c := STEEL) -> void:
		var y := b - a
		var x := y.cross(Vector3.RIGHT if absf(y.normalized().y) > 0.9 else Vector3.UP).normalized() * w
		put("post", Basis(x, y, x.cross(y).normalized() * w), a, c, Vector4.ZERO)

	static func rnd(x: float, z: float, k := 0) -> float:
		return fposmod(sin(roundf(x * 3.0) * 12.9898 + roundf(z * 3.0) * 78.233 + k * 37.719) * 43758.5453, 1.0)

	func sign_row(s: PackedFloat64Array) -> void:
		var q := Vector3(s[0] - ox, s[1], s[2] - oz)
		var far := Vector2(q.x, q.z).distance_to(eye)
		var id := int(s[5])
		var c: Array = SignKit.cells[id] if id >= 0 else texts[-1 - id]
		var w: float = c[4]
		var h: float = c[5]
		if far > 420.0 and w < 2.0:
			return
		var mount := int(s[7])
		var pk := post_key(s[0], s[2])
		if not knocked.is_empty():
			if knocked.has(pk):
				return
			if mount == 2:
				for dx in range(-1, 2):
					for dz in range(-1, 2):
						if knocked.has(pk + Vector2i(dx, dz)):
							return
		var back := Vector3(-s[3], 0, -s[4]).normalized()       # Towards the driver.
		var b := Basis(Vector3.UP.cross(back), Vector3.UP, back)
		var seed := rnd(s[0], s[2])
		if mount != 2:
			# A few posts have met a bumper; every one is a hair off true.
			var lean := (seed - 0.5) * 0.035 + (0.16 * signf(seed - 0.97) if seed > 0.94 else 0.0)
			b = Basis(back, lean) * Basis(Vector3.UP, (rnd(s[0], s[2], 2) - 0.5) * 0.12) * b
		var top := s[6] + h * 0.5
		var o := q + b.y * s[6] + b.z * 0.05
		var tint := Color(1, 1, 1, seed)
		if id < 0:
			tint = Color(c[7], c[8], c[9], seed * 0.8)
		var bkind := "board" if id >= 0 else "text"
		var b_idx: int = buf[bkind].size() / 20
		put(bkind, Basis(b.x * w, b.y * h, b.z), o, tint, Vector4(c[0], c[1], c[2], c[3]))
		if mount == 0:
			var pw := 0.06 if w < 1.2 else 0.09
			var p_idx: int = buf["post"].size() / 20
			pole(q - b.y * 0.9, q + b.y * (top + 0.05), pw)
			if far < 220.0:
				knock_map[pk] = {
					"key": pk, "x": s[0], "y": s[1], "z": s[2], "basis": b,
					"post_top": top + 0.05, "post_w": pw, "knocked": false,
					"boards": [[id, w, h, s[6], tint, c[0], c[1], c[2], c[3]]],
					"insts": [[bkind, b_idx], ["post", p_idx]],
				}
		elif mount == 1:
			for x: float in [-0.32, 0.32]:
				pole(q + b.x * w * x - b.y * 1.4, q + b.x * w * x + b.y * (top + 0.02), 0.14)
		elif mount == 2 and far < 220.0 and not knock_map.is_empty():
			var host: Variant = knock_map.get(pk)
			if host == null:
				for dx in range(-1, 2):
					for dz in range(-1, 2):
						var cand: Variant = knock_map.get(pk + Vector2i(dx, dz))
						if cand != null and absf(float(cand.x) - s[0]) < 0.35 and absf(float(cand.z) - s[2]) < 0.35:
							host = cand
							break
					if host != null:
						break
			if host != null:
				host.boards.append([id, w, h, s[6], tint, c[0], c[1], c[2], c[3]])
				host.insts.append([bkind, b_idx])

	## Posts, arms, lamps and pedestrian signals of one approach.
	func control_row(c: PackedFloat64Array) -> void:
		if c[19] > 0.5:
			return
		var stop := Vector3(c[0] - ox, c[1], c[2] - oz)
		var far := Vector2(stop.x, stop.z).distance_to(eye)
		var d := Vector3(c[3], 0, c[4])
		var r := Vector3(-d.z, 0, d.x)
		var style := int(c[18])
		var fl := int(c[20])
		var flags := (MAIN if fl & 2 else 0) | (NIGHT if fl & 4 else 0) | (ALWAYS if fl & 16 else 0)
		if style >= Style.JAPAN:
			flags |= LED
		if style == Style.JAPAN:
			flags = (flags & ~LED) | JADE
		var data := Vector4(c[14], c[15], c[16], flags)
		var paint: Color = [Color(0.4, 0.42, 0.43, 1), Color(0.17, 0.12, 0.08, 0), Color(0.30, 0.32, 0.31, 1), Color(0.55, 0.56, 0.55, 1), Color(0.33, 0.35, 0.37, 1), Color(0.30, 0.25, 0.19, 0)][style]
		var shell: Color = [YELLOW, YELLOW, YELLOW, Color(0.52, 0.54, 0.53), Color(0.015, 0.015, 0.017), Color(0.02, 0.02, 0.02)][style]
		var p := Vector3(c[5] - ox, c[6], c[7] - oz)
		var q := Vector3(c[9] - ox, c[10], c[11] - oz)
		var b := Basis(Vector3.UP.cross(-d), Vector3.UP, -d)
		var kind := ("bar" if style == Style.JAPAN else "head") + ("" if far < 130.0 else "_far")
		var ln := func(a: Vector3, e: Vector3, w: float, col: Color = paint) -> void:
			if far < 520.0:
				pole(a, e, w, col)
		var hang := func(o: Vector3) -> void:
			put(kind, b, o, shell, data)
			put("halo_bar" if style == Style.JAPAN else "halo", b, o, shell, data)
		if style == Style.SPAN:
			var t0 := p + Vector3(0, 7.4, 0)
			var t1 := q + Vector3(0, 7.4, 0)
			t1.y = maxf(t1.y, t0.y - 1.0)
			ln.call(p - Vector3(0, 1, 0), p + Vector3(0, 8.0, 0), 0.26)
			ln.call(q - Vector3(0, 1, 0), t1 + Vector3(0, 0.6, 0), 0.26)
			# The wire sags to two lamps over the approach's own lanes.
			var wide := absf((t1 - t0).dot(r))
			var mid := clampf((p - stop).dot(r) / maxf(wide, 1.0), 0.15, 0.85)
			var last := t0
			for k in 2:
				var f := clampf(mid + (0.0 if k == 0 else 1.5 / maxf(wide, 6.0)) - 0.75 / maxf(wide, 6.0), 0.08, 0.92)
				var o := t0.lerp(t1, f) - Vector3(0, 0.75, 0)
				ln.call(last, o, 0.03, Color(0.05, 0.05, 0.05, 0))
				ln.call(o - Vector3(0, 0.3, 0), o, 0.05, Color(0.05, 0.05, 0.05, 0))
				hang.call(o - Vector3(0, 0.84, 0))
				last = o
			ln.call(last, t1, 0.03, Color(0.05, 0.05, 0.05, 0))
		else:
			var hh: float = [5.9, 0.0, 5.1, 5.3, 6.4, 6.1][style]
			var posts := [[p, c[8]]]
			if absf(c[12]) > 0.5:
				posts.append([q, c[12]])
			elif style == Style.DUBAI and q.distance_to(p) > 2.0:
				posts.append([q, 0.0])
			for e: Array in posts:
				var f: Vector3 = e[0]
				var arm: float = e[1]
				var top := f + Vector3(0, hh, 0)
				ln.call(f - Vector3(0, 0.9, 0), top + Vector3(0, 0.25, 0), 0.24 if style != Style.NEW_YORK else 0.17)
				if absf(arm) > 0.5:
					var tip := top - r * arm + Vector3(0, 0.35, 0)
					ln.call(top - Vector3(0, 0.1, 0), tip, 0.15 if style != Style.NEW_YORK else 0.07)
					if style == Style.NEW_YORK: # The guy rod that makes it New York.
						ln.call(f + Vector3(0, 6.2, 0), tip, 0.035)
						ln.call(top, f + Vector3(0, 6.3, 0), 0.12)
					var drop := Vector3(0, 0.62, 0) if style != Style.JAPAN else Vector3(0, 0.02, 0)
					hang.call(tip + r * signf(arm) * 0.25 - drop + b.z * 0.12)
					if absf(arm) > 7.0 and style != Style.JAPAN:
						hang.call(top.lerp(tip, 0.62) - drop + b.z * 0.12)
				# On the post itself, at driver height.
				if style != Style.JAPAN and (arm == 0.0 or style != Style.MAST or absf(arm) > 5.0):
					hang.call(f + Vector3(0, 3.35, 0) + b.z * (0.25 if style != Style.NEW_YORK else 0.21) + r * (0.0 if style != Style.NEW_YORK else -0.24))
		if far < 200.0 and not flags & ALWAYS:
			put("ped", b, p + Vector3(0, 2.55 if style != Style.JAPAN else 2.8, 0) + r * 0.3 * signf(c[8] if c[8] != 0.0 else 1.0) + b.z * 0.12, Color(0.02, 0.02, 0.02) if style > 2 else shell * 0.8, data)

# --- Signs from lanes alone ---------------------------------------------------------------
## Settings for the generated worlds and scenic routes. `world` is read for road widths, bridges and mile posts when it has them.
static func region(name: String, world: Node = null) -> Dictionary:
	var out := {"edge": 0.7, "limit": 0, "chevrons": true, "left": 0.0, "misc": {}, "mile": Callable(), "digits": "", "skip": Callable(), "route": "", "guides": [], "limit_every": 1400.0}
	match name:
		"city":
			out.merge({"limit": 30, "limit_every": 900.0, "chevrons": false, "min_speed": 13.0, "misc": {"no_parking": 0.22, "no_standing": 0.1, "road_work": 0.01}}, true)
		"highway":
			# No guide signs: the highway builds its own gantries. Set "guides" to legend indices to add some.
			# Behind the parapet: shoulder to the paved edge, then the wall.
			out.merge({"limit": 55, "edge": 3.4, "limit_every": 2000.0, "misc": {"merge": 0.04, "bridge_ices": 0.05, "road_work": 0.015}, "route": "I_95",
				"mile": func(l: Lane) -> Vector2: return Vector2(((l.id >> 4) - (1 << 30)) * 256.0 + (256.0 if l.id & 8 else 0.0), -1.0 if l.id & 8 else 1.0), "digits": "dw"}, true)
			if world and "path" in world:
				out.skip = func(l: Lane, _at: float) -> bool: return world.path.type_at((l.id >> 4) - (1 << 30)) in ["tunnel", "bridge"]
				out.wide = func(l: Lane, at: float, _side: float) -> float:
					var c: int = (l.id >> 4) - (1 << 30)
					var n: float = c * 64 + (at if not l.id & 8 else 256.0 - at) / 4.0
					return world.path.half_width(int(n)) + 0.75 - _lane_offset(world, l)
		"pch", "blue_ridge", "keys":
			out.merge({"digits": "dw", "limit": 45 if name == "blue_ridge" else 0, "limit_every": 9000.0}, true)
			out.misc = {"pch": {"rocks": 0.045, "deer": 0.02, "overlook": 0.03, "winding_r": 0.02}, "blue_ridge": {"deer": 0.05, "rocks": 0.03, "bridge_ices": 0.02, "winding_l": 0.02}, "keys": {"deer": 0.02}}[name]
			out.route = {"pch": "CA_1", "blue_ridge": "", "keys": "US_1"}[name]
			if world and "data" in world:
				var d: RouteData = world.data
				var last := RouteRoad.chunk_count(d) - 1
				var st := func(l: Lane, at: float) -> int:
					var a := (l.id >> 1) * RouteRoad.LEN
					return clampi(a + int(at / d.step) if l.id & 1 == 0 else mini(a + RouteRoad.LEN, d.count - 1) - int(at / d.step), 0, d.count - 1)
				out.skip = func(l: Lane, at: float) -> bool: return l.id > last * 2 + 1 or d.is_bridge(st.call(l, at))
				out.wide = func(l: Lane, at: float, side: float) -> float:
					var way := 1.0 if l.id & 1 == 0 else -1.0
					return d.half + maxf(d.shoulder(st.call(l, at), int(side * way)) - 0.3, 0.35) - d.lane_x * side
				var length := (d.count - 1) * d.step
				if name == "keys": # Counts down to zero at the end of the road.
					out.mile = func(l: Lane) -> Vector2: return Vector2(length - st.call(l, 0.0) * d.step, -1.0 if l.id & 1 == 0 else 1.0)
				elif d.meta.has("miles"):
					var table: Array = d.meta.miles
					out.miles = func(i: int) -> float:
						for k in range(1, table.size()):
							if i <= int(table[k][0]):
								return lerpf(table[k - 1][1], table[k][1], inverse_lerp(float(table[k - 1][0]), float(table[k][0]), float(i)))
						return float(table[-1][1])
					out.mile = func(l: Lane) -> Vector2:
						var a: float = out.miles.call(st.call(l, 0.0))
						var b: float = out.miles.call(st.call(l, 200.0))
						return Vector2(a * 1609.344, signf(b - a) * clampf(absf(b - a) * 1609.344 / 200.0, 0.5, 1.5))
					out.plate = "mile_post"
					out.digits = "dk"
				else:
					out.mile = func(l: Lane) -> Vector2: return Vector2(st.call(l, 0.0) * d.step, 1.0 if l.id & 1 == 0 else -1.0)
	return out

static func _lane_offset(world: Node, l: Lane) -> float:
	var P: GDScript = world.path.get_script()
	return P.get_script_constant_map().INNER + ((l.id & 7) + 0.5) * P.get_script_constant_map().LANE_W

## Speed limits, curve warnings from the real bend, chevrons, mile markers, guide signs and odd warnings for lanes that have no
## map data. Rows are in the same space as the lanes. Depends only on (seed, lane id, lane shape), so a lane always gets the same signs.
static func scatter(lanes: Array[Lane], seed: int, reg: Dictionary) -> Array[PackedFloat64Array]:
	var out: Array[PackedFloat64Array] = []
	for l in lanes:
		if l.right < 0:
			_scatter_lane(l, seed, reg, out)
	return out

static func _scatter_lane(l: Lane, seed: int, reg: Dictionary, out: Array[PackedFloat64Array]) -> void:
	var n := l.points.size()
	if n < 3 or l.speed < reg.get("min_speed", 0.0):
		return
	var cum := PackedFloat32Array([0.0])
	for i in range(1, n):
		cum.append(cum[i - 1] + l.points[i].distance_to(l.points[i - 1]))
	var length := cum[n - 1]
	if length < 55.0:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(seed, l.id & 0x7fffffff)) ^ (l.id >> 31)
	var used: Array[float] = []
	# side 1 = right of travel. Returns the row, or an empty one if the spot is taken or unsuitable.
	var put := func(at: float, name: int, side: float, h: float, mount := 0, room := 14.0, facing := 1.0) -> PackedFloat64Array:
		if at < 2.0 or at > length - 2.0 or name == -1 and h == 0.0:
			return PackedFloat64Array()
		if (reg.skip as Callable).is_valid() and reg.skip.call(l, at):
			return PackedFloat64Array()
		if mount != 2:
			for u in used:
				if absf(u - at) < room:
					return PackedFloat64Array()
			used.append(at)
		var i := clampi(cum.bsearch(at) - 1, 0, n - 2)
		var p := l.points[i].lerp(l.points[i + 1], (at - cum[i]) / maxf(cum[i + 1] - cum[i], 0.01))
		var d := l.points[i + 1] - l.points[i]
		d.y = 0.0
		d = d.normalized()
		var off: float = reg.wide.call(l, at, side) if reg.has("wide") else l.width * 0.5 + reg.edge
		p += Vector3(-d.z, 0, d.x) * off * side
		var row := PackedFloat64Array([p.x, p.y, p.z, d.x * facing, d.z * facing, name, h, mount])
		out.append(row)
		return row
	var std := func(at: float, name: String, side := 1.0, room := 14.0) -> PackedFloat64Array:
		var f := face(name)
		return PackedFloat64Array() if f < 0 else put.call(at, f, side, cells[f][6], 0, room)
	# Mile markers come first: they cannot move.
	if (reg.mile as Callable).is_valid():
		var m: Vector2 = reg.mile.call(l)
		var a := m.x / 1609.344
		var b := (m.x + m.y * length) / 1609.344
		for k in range(ceili(minf(a, b)), floori(maxf(a, b)) + 1):
			if k < 0:
				continue
			var at := (k * 1609.344 - m.x) / m.y
			var plate: String = reg.get("plate", "mile")
			var row: PackedFloat64Array = std.call(at, plate, 1.0, 1.0)
			if row.is_empty():
				continue
			var s := str(k)
			for q in s.length():
				var g := row.duplicate()
				g[0] -= g[3] * 0.012
				g[2] -= g[4] * 0.012
				g[5] = face(reg.digits + "_" + s[q])
				g[6] = row[6] + (-0.06 if plate == "mile" else 0.16) - (q - (s.length() - 1) * 0.5) * 0.18
				g[7] = 2.0
				out.append(g)
	_bends(l, cum, reg, std, out)
	if reg.limit > 0 and rng.randf() < length / reg.limit_every:
		std.call(rng.randf_range(0.25, 0.75) * length, "speed_%d" % reg.limit)
	if reg.route != "" and rng.randf() < length / 5200.0:
		std.call(rng.randf_range(0.2, 0.8) * length, "" + reg.route)
	if not reg.guides.is_empty() and rng.randf() < length / 2600.0:
		var id: int = reg.guides[rng.randi() % reg.guides.size()]
		put.call(rng.randf_range(0.3, 0.7) * length, -1 - id, 1.0, 3.6, 1, 40.0)
	for k: String in reg.misc:
		if rng.randf() < reg.misc[k] * length / 288.0 * (1.0 if length > 100.0 else 2.0):
			std.call(rng.randf_range(0.1, 0.9) * length, k)

## Warnings before a bend and chevrons round its outside, from the lane's own curvature.
static func _bends(l: Lane, cum: PackedFloat32Array, reg: Dictionary, std: Callable, out: Array[PackedFloat64Array]) -> void:
	var n := l.points.size()
	var bend := PackedFloat32Array()
	bend.resize(n)
	for i in range(1, n - 1):
		var a := l.points[i] - l.points[i - 1]
		var b := l.points[i + 1] - l.points[i]
		var u := Vector2(a.x, a.z)
		var v := Vector2(b.x, b.z)
		bend[i] = u.angle_to(v) / maxf((u.length() + v.length()) * 0.5, 0.5)    # + turns right (z points south)
	var i := 1
	while i < n - 1:
		if absf(bend[i]) < 0.0075:
			i += 1
			continue
		var j := i
		var sgn := signf(bend[i])
		var turn := 0.0
		var peak := 0.0
		while j < n - 1 and bend[j] * sgn > 0.0045:
			turn += absf(bend[j]) * (cum[j + 1] - cum[j])
			peak = maxf(peak, absf(bend[j]))
			j += 1
		if turn > 0.42:
			var side := "r" if sgn > 0.0 else "l"
			var r := 1.0 / peak
			var adv := clampi(int(sqrt(2.6 * r) * 2.237 / 5.0) * 5, 15, 50)
			var row: PackedFloat64Array = std.call(maxf(cum[i] - 55.0, 4.0), ("turn_" if turn > 1.2 and r < 35.0 else "curve_") + side, 1.0, 9.0)
			if not row.is_empty() and adv < 45:
				var g := row.duplicate()
				g[5] = face("adv_%d" % adv)
				g[6] = cells[int(g[5])][6]
				g[7] = 2.0
				out.append(g)
			if reg.chevrons and r < 110.0:
				var at := cum[i] + 4.0
				while at < cum[j]:
					if sgn < 0.0 or reg.has("wide"):
						std.call(at, "chevron_" + side, -sgn, 5.0)
					at += maxf(r * 0.4, 9.0)
		i = j + 1
