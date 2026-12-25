class_name HouseBatch extends RefCounted
## Geometry of many houses, one surface per material, plus props and light spots. Fill it on any
## thread (one batch per thread), then call make_nodes() or mesh() on the main thread.
## Vertex inputs for every surface: UV metres, COLOR rgb sRGB tint + a seed, UV2 (material kind, extra).

enum { WALL, ROOF, OPENING, GROUND, LEAF, GLOW, COUNT }
const NAMES := ["wall", "roof", "opening", "ground", "leaf", "glow"]

class Surf extends RefCounted:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var t := PackedVector2Array()
	var t2 := PackedVector2Array()
	var i := PackedInt32Array()

	## Corners seen from the front: bottom left, bottom right, top right, top left.
	func quad(a: Vector3, b: Vector3, p: Vector3, d: Vector3, nn: Vector3, col: Color, r: Rect2, k: Vector2) -> void:
		var s := v.size()
		v.append(a); v.append(b); v.append(p); v.append(d)
		n.append(nn); n.append(nn); n.append(nn); n.append(nn)
		c.append(col); c.append(col); c.append(col); c.append(col)
		var x0 := r.position.x
		var y0 := r.position.y
		var x1 := x0 + r.size.x
		var y1 := y0 + r.size.y
		t.append(Vector2(x0, y0)); t.append(Vector2(x1, y0)); t.append(Vector2(x1, y1)); t.append(Vector2(x0, y1))
		t2.append(k); t2.append(k); t2.append(k); t2.append(k)
		i.append(s); i.append(s + 2); i.append(s + 1); i.append(s); i.append(s + 3); i.append(s + 2)

	## Four corners, each with its own UV.
	func quad_uv(a: Vector3, b: Vector3, p: Vector3, d: Vector3, nn: Vector3, col: Color, ta: Vector2, tb: Vector2, tp: Vector2, td: Vector2, k: Vector2) -> void:
		var s := v.size()
		v.append(a); v.append(b); v.append(p); v.append(d)
		n.append(nn); n.append(nn); n.append(nn); n.append(nn)
		c.append(col); c.append(col); c.append(col); c.append(col)
		t.append(ta); t.append(tb); t.append(tp); t.append(td)
		t2.append(k); t2.append(k); t2.append(k); t2.append(k)
		i.append(s); i.append(s + 2); i.append(s + 1); i.append(s); i.append(s + 3); i.append(s + 2)

	func tri(a: Vector3, b: Vector3, p: Vector3, nn: Vector3, col: Color, ta: Vector2, tb: Vector2, tp: Vector2, k: Vector2) -> void:
		var s := v.size()
		v.append(a); v.append(b); v.append(p)
		n.append(nn); n.append(nn); n.append(nn)
		c.append(col); c.append(col); c.append(col)
		t.append(ta); t.append(tb); t.append(tp)
		t2.append(k); t2.append(k); t2.append(k)
		i.append(s); i.append(s + 2); i.append(s + 1)

	## A box: o is the bottom centre, r the half width along x, f the half depth (r x up = f direction faces the viewer).
	## faces: 1 front, 2 back, 4 right, 8 left, 16 top, 32 bottom.
	func box(o: Vector3, r: Vector3, f: Vector3, h: float, col: Color, k: Vector2, faces := 31) -> void:
		var u := Vector3(0, h, 0)
		var a := o - r + f
		var b := o + r + f
		var p := o + r - f
		var d := o - r - f
		var w := 2.0 * r.length()
		var e := 2.0 * f.length()
		var rn := r / (w * 0.5)
		var fnn := f / (e * 0.5)
		if faces & 1: quad(a, b, b + u, a + u, fnn, col, Rect2(0, 0, w, h), k)
		if faces & 2: quad(p, d, d + u, p + u, -fnn, col, Rect2(0, 0, w, h), k)
		if faces & 4: quad(b, p, p + u, b + u, rn, col, Rect2(0, 0, e, h), k)
		if faces & 8: quad(d, a, a + u, d + u, -rn, col, Rect2(0, 0, e, h), k)
		if faces & 16: quad(a + u, b + u, p + u, d + u, Vector3.UP, col, Rect2(0, 0, w, e), k)
		if faces & 32: quad(d, p, b, a, Vector3.DOWN, col, Rect2(0, 0, w, e), k)

	## Upright prism (sides >= 3), smooth. r0 bottom, r1 top radius.
	func post(o: Vector3, r0: float, r1: float, h: float, sides: int, col: Color, k: Vector2, cap := true) -> void:
		var s := v.size()
		for j in sides + 1:
			var a := TAU * j / sides
			var d := Vector3(cos(a), 0, -sin(a))
			v.append(o + d * r0); v.append(o + d * r1 + Vector3(0, h, 0))
			n.append(d); n.append(d)
			c.append(col); c.append(col)
			var x := TAU * r0 * j / sides
			t.append(Vector2(x, 0)); t.append(Vector2(x, h))
			t2.append(k); t2.append(k)
			if j < sides:
				var q := s + j * 2
				i.append(q); i.append(q + 1); i.append(q + 3); i.append(q); i.append(q + 3); i.append(q + 2)
		if cap:
			var m := v.size()
			for j in sides:
				var a := TAU * j / sides
				v.append(o + Vector3(cos(a) * r1, h, -sin(a) * r1))
				n.append(Vector3.UP); c.append(col); t.append(Vector2(cos(a), sin(a)) * r1); t2.append(k)
				if j > 1:
					i.append(m); i.append(m + j); i.append(m + j - 1)

	## Horizontal polygon at height y facing up (or down). pts are (x, z).
	func flat(pts: PackedVector2Array, y: float, col: Color, k: Vector2, up := true) -> bool:
		var id := Geometry2D.triangulate_polygon(pts)
		if id.is_empty():
			return false
		var s := v.size()
		var nn := Vector3.UP if up else Vector3.DOWN
		for p in pts:
			v.append(Vector3(p.x, y, p.y)); n.append(nn); c.append(col); t.append(p); t2.append(k)
		for j in range(0, id.size(), 3):
			var a := pts[id[j]]
			var b := pts[id[j + 1]]
			var q := pts[id[j + 2]]
			var cw := (b - a).cross(q - a) > 0.0 # Clockwise from above, which is Godot's front.
			i.append(s + id[j])
			i.append(s + id[j + 1 if cw == up else j + 2])
			i.append(s + id[j + 2 if cw == up else j + 1])
		return true

	func arrays() -> Array:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_COLOR] = c
		a[Mesh.ARRAY_TEX_UV] = t
		a[Mesh.ARRAY_TEX_UV2] = t2
		a[Mesh.ARRAY_INDEX] = i
		return a

var s: Array[Surf] = []
## Prop name -> Array of [Transform3D, Color]. Names are in HouseProps.
var props := {}
## Warm light spots for the chunk owner to place real lights at: [position, Color, range m].
var lights := []

func _init() -> void:
	for k in COUNT:
		s.append(Surf.new())

func prop(name: String, x: Transform3D, tint := Color.WHITE) -> void:
	if not props.has(name):
		props[name] = []
	props[name].append([x, tint])

## Add another batch, moved by x (rotation and translation only).
func append(o: HouseBatch, x: Transform3D) -> void:
	for k in COUNT:
		var a := s[k]
		var c := o.s[k]
		var at := a.v.size()
		a.v.append_array(x * c.v)
		a.n.append_array(Transform3D(x.basis, Vector3.ZERO) * c.n)
		a.c.append_array(c.c)
		a.t.append_array(c.t)
		a.t2.append_array(c.t2)
		for j in c.i:
			a.i.append(j + at)
	for name: String in o.props:
		for e: Array in o.props[name]:
			prop(name, x * (e[0] as Transform3D), e[1])
	for l: Array in o.lights:
		lights.append([x * (l[0] as Vector3), l[1], l[2]])

func triangles() -> int:
	var t := 0
	for k in COUNT:
		t += s[k].i.size()
	return t / 3

## Surface arrays by material name, empty ones left out.
func arrays() -> Dictionary:
	var out := {}
	for k in COUNT:
		if not s[k].i.is_empty():
			out[NAMES[k]] = s[k].arrays()
	return out

## One ArrayMesh with the shared materials assigned. Null when empty. Safe on a worker after HouseKit.prepare().
func mesh() -> ArrayMesh:
	var m := ArrayMesh.new()
	for k in COUNT:
		if not s[k].i.is_empty():
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, s[k].arrays())
			m.surface_set_material(m.get_surface_count() - 1, HouseKit.material(NAMES[k]))
	return m if m.get_surface_count() > 0 else null

## MultiMeshes by prop name.
func multimeshes() -> Dictionary:
	var out := {}
	for name: String in props:
		var list: Array = props[name]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = HouseProps.mesh(name)
		mm.instance_count = list.size()
		for j in list.size():
			mm.set_instance_transform(j, list[j][0])
			mm.set_instance_color(j, list[j][1])
		out[name] = mm
	return out

## Everything as one Node3D (main thread). far > 0 sets a visibility range; near > 0 hides it closer than that.
func make_nodes(near := 0.0, far := 0.0, solid := true) -> Node3D:
	var root := Node3D.new()
	var m := mesh()
	if m:
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.visibility_range_begin = near
		mi.visibility_range_end = far
		root.add_child(mi)
	for name: String in props:
		var list: Array = props[name]
		if HouseProps.PLANTS.has(name):
			if near > 0.0:
				continue
			var buf := PackedFloat32Array()
			for e: Array in list:
				Plants.put_xform(buf, e[0])
			var sp: Array = HouseProps.PLANTS[name]
			root.add_child(Plants.place(sp[0], buf, {"scale": sp[1], "view": HouseProps.reach(name), "shadow": HouseProps.casts(name), "solid": solid}))
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = HouseProps.mesh(name)
		mm.instance_count = list.size()
		for j in list.size():
			mm.set_instance_transform(j, list[j][0])
			mm.set_instance_color(j, list[j][1])
		var g := MultiMeshInstance3D.new()
		g.multimesh = mm
		g.name = name
		g.visibility_range_begin = near
		g.visibility_range_end = minf(far, HouseProps.reach(name)) if far > 0.0 else HouseProps.reach(name)
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if HouseProps.casts(name) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(g)
		if solid and near <= 0.0 and name in HouseProps.CARS:
			var items := []
			items.resize(list.size())
			for j in list.size():
				items[j] = list[j][0]
			ParkedCars.add_colliders(root, items, name)
	return root
