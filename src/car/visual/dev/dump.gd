extends Node
## Headless: writes car meshes as raw triangles for an offline preview. After "--": --cars=a,b --out=DIR
func _ready() -> void:
	var out := "/tmp/cardump"
	var ids := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--cars="): ids = a.substr(7).split(",")
		if a.begins_with("--out="): out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	for s in CarSpec.all():
		if not ids.is_empty() and not s.id in ids: continue
		CarVisual.ensure(s)
		var made: Dictionary = CarVisual._cache[s.id]
		var f := FileAccess.open("%s/%s.bin" % [out, s.id], FileAccess.WRITE)
		for q in 4:
			_surf(f, made.mesh, q, q, Transform3D.IDENTITY)
		var w: ArrayMesh = CarVisual._cache[CarVisual._wheel_key(s, -1)]
		var c := Car.new()
		c.apply_spec(s)
		for i in 4:
			_surf(f, w, 0, 1, Transform3D(Basis(Vector3.UP, PI if i % 2 == 0 else 0.0), c.wheels[i] - Vector3.UP * 0.248))
		c.free()
		f.close()
		print("%s %s" % [s.id, s.paint.to_html(false)])
	get_tree().quit()

func _surf(f: FileAccess, m: ArrayMesh, q: int, kind: int, x: Transform3D) -> void:
	var a := m.surface_get_arrays(q)
	var v: PackedVector3Array = x * (a[0] as PackedVector3Array)
	var n: PackedVector3Array = Transform3D(x.basis) * (a[1] as PackedVector3Array)
	var c: PackedColorArray = a[3]
	var u: PackedVector2Array = a[5]
	var i: PackedInt32Array = a[12]
	f.store_32(kind); f.store_32(v.size()); f.store_32(i.size())
	f.store_buffer(v.to_byte_array()); f.store_buffer(n.to_byte_array()); f.store_buffer(c.to_byte_array()); f.store_buffer(u.to_byte_array()); f.store_buffer(i.to_byte_array())
