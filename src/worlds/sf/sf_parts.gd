extends RefCounted
## Unit meshes for what tools/mapdata/sf/tiles.py places. Local +z looks out of the wall (cars: -z is forward), x to the viewer's right, y up.
var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _u := PackedVector2Array()
var _w := PackedVector2Array()

static func make(part: Material, car: Material) -> Dictionary:
	var k: Object = load("res://src/worlds/sf/sf_parts.gd").new()
	var out := {}
	k._bay([Vector2(-0.5, 0), Vector2(-0.26, 1), Vector2(0.26, 1), Vector2(0.5, 0)])
	out.bay = k._mesh(part)
	k._bay([Vector2(-0.5, 0), Vector2(-0.5, 1), Vector2(0.5, 1), Vector2(0.5, 0)])
	out.box = k._mesh(part)
	k._bay([Vector2(-0.5, 0), Vector2(-0.42, 0.6), Vector2(-0.2, 0.95), Vector2(0.2, 0.95), Vector2(0.42, 0.6), Vector2(0.5, 0)])
	out.round = k._mesh(part)
	# Cornice: a flared band with a lid. The face leans outwards.
	k._face([Vector3(-0.5, 0, 0.35), Vector3(0.5, 0, 0.35), Vector3(0.5, 1, 1), Vector3(-0.5, 1, 1)], Vector2(1, 0), 1)
	k._face([Vector3(-0.5, 0, 0), Vector3(-0.5, 0, 0.35), Vector3(-0.5, 1, 1), Vector3(-0.5, 1, 0)], Vector2(0, 1), 1)
	k._face([Vector3(0.5, 0, 0.35), Vector3(0.5, 0, 0), Vector3(0.5, 1, 0), Vector3(0.5, 1, 1)], Vector2(0, 1), 1)
	k._face([Vector3(-0.5, 1, 1), Vector3(0.5, 1, 1), Vector3(0.5, 1, 0), Vector3(-0.5, 1, 0)], Vector2(1, 0), 3)
	k._face([Vector3(-0.5, 0, 0), Vector3(0.5, 0, 0), Vector3(0.5, 0, 0.35), Vector3(-0.5, 0, 0.35)], Vector2(1, 0), 3)
	out.cornice = k._mesh(part)
	k._tri([Vector3(-0.5, 0, 0.02), Vector3(0.5, 0, 0.02), Vector3(0, 1, 0.02)], [Vector2(0, 0), Vector2(1, 0), Vector2(0.5, 1)], Vector2(1, 0), 2)
	k._face([Vector3(-0.54, -0.06, 0.05), Vector3(0, 1.04, 0.05), Vector3(0, 1.04, -1), Vector3(-0.54, -0.06, -1)], Vector2(0, 1), 3)
	k._face([Vector3(0.54, -0.06, -1), Vector3(0, 1.04, -1), Vector3(0, 1.04, 0.05), Vector3(0.54, -0.06, 0.05)], Vector2(0, 1), 3)
	out.gable = k._mesh(part)
	k._face([Vector3(-0.5, -0.4, 0.8), Vector3(0.5, -0.4, 0.8), Vector3(0.5, 0.6, 0), Vector3(-0.5, 0.6, 0)], Vector2(1, 0), 4)
	out.hood = k._mesh(part)
	k._block(Vector3(-0.5, 0, -0.5), Vector3(0.5, 1, 0.5), 3)
	out.hut = k._mesh(part)
	for i in 6:
		k._block(Vector3(-0.5, -0.6, 0.0), Vector3(0.5, (i + 1) / 6.0, (6 - i) / 6.0), 5)
	out.stoop = k._mesh(part)
	out.sedan = ParkedCars.build("sedan", car, "sf")
	out.hatch = ParkedCars.build("hatch", car, "sf")
	out.van = ParkedCars.build("buzz", car, "sf")
	return out

## Walls between points (x, z) seen from outside, with lids.
func _bay(p: Array) -> void:
	for i in p.size() - 1:
		var a: Vector2 = p[i]
		var b: Vector2 = p[i + 1]
		_face([Vector3(a.x, 0, a.y), Vector3(b.x, 0, b.y), Vector3(b.x, 1, b.y), Vector3(a.x, 1, a.y)], (b - a).abs(), 0)
	for i in range(1, p.size() - 1):
		for y: float in [0.0, 1.0]:
			_tri([Vector3(p[0].x, y, 0), Vector3(p[i].x, y, p[i].y), Vector3(p[i + 1].x, y, p[i + 1].y)], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], Vector2(1, 0), 3, Vector3(0, y * 2.0 - 1.0, 0))

func _block(a: Vector3, b: Vector3, kind: int) -> void:
	var q := func(x: float, y: float, z: float) -> Vector3: return Vector3(b.x if x > 0 else a.x, b.y if y > 0 else a.y, b.z if z > 0 else a.z)
	_face([q.call(-1, -1, 1), q.call(1, -1, 1), q.call(1, 1, 1), q.call(-1, 1, 1)], Vector2(1, 0), kind)
	_face([q.call(1, -1, -1), q.call(-1, -1, -1), q.call(-1, 1, -1), q.call(1, 1, -1)], Vector2(1, 0), kind)
	_face([q.call(-1, -1, -1), q.call(-1, -1, 1), q.call(-1, 1, 1), q.call(-1, 1, -1)], Vector2(0, 1), kind)
	_face([q.call(1, -1, 1), q.call(1, -1, -1), q.call(1, 1, -1), q.call(1, 1, 1)], Vector2(0, 1), kind)
	_face([q.call(-1, 1, 1), q.call(1, 1, 1), q.call(1, 1, -1), q.call(-1, 1, -1)], Vector2(1, 0), kind)

## Corners counter-clockwise seen from outside, starting bottom left.
func _face(p: Array, width: Vector2, kind: int) -> void:
	_tri([p[0], p[1], p[2]], [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1)], width, kind)
	_tri([p[0], p[2], p[3]], [Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)], width, kind)

func _tri(p: Array, uv: Array, width: Vector2, kind: int, facing := Vector3.ZERO) -> void:
	_raw(p, Color(kind / 5.0, 0, 0), uv, width, facing)

## Adds a triangle; Godot's front faces wind clockwise.
func _raw(p: Array, c: Color, uv: Array, w: Vector2, facing := Vector3.ZERO) -> void:
	var n: Vector3 = (p[1] - p[0]).cross(p[2] - p[0]).normalized()
	var order := [0, 2, 1]
	if facing != Vector3.ZERO and n.dot(facing) < 0.0:
		n = -n
		order = [0, 1, 2]
	for i: int in order:
		_v.append(p[i])
		_n.append(n)
		_c.append(c)
		_u.append(uv[i])
		_w.append(w)

func _mesh(m: Material) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _v
	a[Mesh.ARRAY_NORMAL] = _n
	a[Mesh.ARRAY_COLOR] = _c
	a[Mesh.ARRAY_TEX_UV] = _u
	a[Mesh.ARRAY_TEX_UV2] = _w
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	mesh.surface_set_material(0, m)
	_v = PackedVector3Array()
	_n = PackedVector3Array()
	_c = PackedColorArray()
	_u = PackedVector2Array()
	_w = PackedVector2Array()
	return mesh
