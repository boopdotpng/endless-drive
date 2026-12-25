extends RefCounted
## Collision for the Valley from the baked heights. Safe on worker threads.

## One 128 m cell: the exact terrain triangles, plus walls, trunks and poles.
static func cell(data: Dictionary, i: int, j: int) -> StaticBody3D:
	var h: PackedFloat32Array = data.h.to_float32_array()
	var f := PackedVector3Array()
	f.resize(32 * 32 * 6)
	var a := posmod(i, 2) * 32
	var b := posmod(j, 2) * 32
	var o := 0
	for z in 32:
		for x in 32:
			var k := (b + z) * 65 + a + x
			var p := Vector3(x * 4.0, h[k], z * 4.0)
			var q := Vector3(x * 4.0 + 4.0, h[k + 1], z * 4.0)
			var r := Vector3(x * 4.0, h[k + 65], z * 4.0 + 4.0)
			var s := Vector3(x * 4.0 + 4.0, h[k + 66], z * 4.0 + 4.0)
			f[o] = p; f[o + 1] = q; f[o + 2] = s
			f[o + 3] = p; f[o + 4] = s; f[o + 5] = r
			o += 6
	var body := StaticBody3D.new()
	shape(body, f, Vector3.ZERO)
	var key := "col.%d_%d" % [i, j]
	if data.has(key):
		shape(body, data[key].to_vector3_array(), -Vector3(posmod(i, 2) * 128.0, 0, posmod(j, 2) * 128.0))
	return body

static func shape(body: StaticBody3D, f: PackedVector3Array, at: Vector3) -> void:
	var s := ConcavePolygonShape3D.new()
	s.backface_collision = true
	s.set_faces(f)
	var cs := CollisionShape3D.new()
	cs.shape = s
	cs.position = at
	body.add_child(cs)
