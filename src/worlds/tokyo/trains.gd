extends Node3D
## Commuter trains on the surface railways: ten-car sets on every long track, drawn as one MultiMesh around the car.
const CARS := 10
const CAR := 20.0
const GAP := 1500.0            ## Metres between trains on one track.
const SEE := 1500.0
const MAX := 260
const STRIPES := [Color(0.35, 0.72, 0.10), Color(1.0, 0.35, 0.02), Color(0.95, 0.78, 0.05), Color(0.0, 0.55, 0.78)]
var paths: Array = []          ## {p: PackedVector3Array, s: PackedFloat32Array, len, light, box: Rect2}
var _mm := MultiMesh.new()
var _t := 0.0

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var _ms := preload("res://src/core/map_store.gd")
	for d: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(_ms.resolve("res://data/tokyo/trains.json"))):
		var a: Array = d.points
		var p := PackedVector3Array()
		var s := PackedFloat32Array()
		var run := 0.0
		var box := Rect2(a[0], a[2], 0, 0)
		for i in range(0, a.size(), 3):
			var q := Vector3(a[i], a[i + 1], a[i + 2])
			if not p.is_empty():
				run += p[-1].distance_to(q)
			p.append(q)
			s.append(run)
			box = box.expand(Vector2(q.x, q.z))
		paths.append({"p": p, "s": s, "len": run, "light": d.light, "box": box.grow(SEE)})
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_custom_data = true
	_mm.mesh = _car()
	_mm.instance_count = MAX
	_mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _mm
	mi.custom_aabb = AABB(Vector3(-6000, -20, -6000), Vector3(12000, 120, 12000))
	add_child(mi)

func _at(path: Dictionary, s: float) -> Vector3:
	var i: int = clampi(path.s.bsearch(s), 1, path.s.size() - 1)
	var a: float = path.s[i - 1]
	return path.p[i - 1].lerp(path.p[i], clampf((s - a) / maxf(path.s[i] - a, 0.01), 0.0, 1.0))

func _process(dt: float) -> void:
	_t += dt
	if Game.car == null:
		return
	var me := Vector2(Game.car.global_position.x - position.x, Game.car.global_position.z - position.z)
	var n := 0
	for k in paths.size():
		var path: Dictionary = paths[k]
		if not path.box.has_point(me):
			continue
		var cars := 6 if path.light else CARS
		var speed := 13.0 if path.light else 17.0
		var trains := maxi(1, int(path.len / GAP))
		var span: float = path.len + cars * CAR
		for j in trains:
			var head := fposmod(_t * speed + (j + fposmod(k * 0.37, 1.0)) * span / trains, span)
			if Vector2(_at(path, head).x, _at(path, head).z).distance_to(me) > SEE + 200.0:
				continue
			for c in cars:
				var s := head - c * CAR
				if s - CAR < 0.0 or s > path.len or n >= MAX:
					continue
				var a := _at(path, s - 1.0)
				var b := _at(path, s - CAR + 1.0)
				if Vector2(a.x, a.z).distance_to(me) > SEE:
					continue
				_mm.set_instance_transform(n, Transform3D(Basis.looking_at(a - b, Vector3.UP), (a + b) * 0.5 + Vector3(0, 0.25, 0)))
				var col: Color = STRIPES[(k + int(path.light)) % 4]
				_mm.set_instance_custom_data(n, Color(col.r, col.g, col.b, 1.0 if c == cars - 1 else 0.0))
				n += 1
	_mm.visible_instance_count = n

## One car, nose towards -Z on both ends so any car may lead.
func _car() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := 1.45
	var l := CAR / 2.0 - 0.25
	var h := 3.55
	var quad := func(p: Array, n: Vector3, uv: Array, part: float) -> void:
		var o: Array = [0, 2, 1, 0, 3, 2] if (p[1] - p[0]).cross(p[2] - p[0]).dot(n) > 0.0 else [0, 1, 2, 0, 2, 3]
		for i: int in o:
			st.set_normal(n)
			st.set_uv(uv[i])
			st.set_uv2(Vector2(part, 0))
			st.add_vertex(p[i])
	for s: float in [-1.0, 1.0]:
		quad.call([Vector3(s * w, 0.3, -l), Vector3(s * w, 0.3, l), Vector3(s * w, h, l), Vector3(s * w, h, -l)], Vector3(s, 0, 0), [Vector2(0, 0.3), Vector2(CAR, 0.3), Vector2(CAR, h), Vector2(0, h)], 1.0)
		quad.call([Vector3(-w, 0.3, s * l), Vector3(w, 0.3, s * l), Vector3(w, h, s * l), Vector3(-w, h, s * l)], Vector3(0, 0, s), [Vector2(-w, 0.3), Vector2(w, 0.3), Vector2(w, h), Vector2(-w, h)], 3.0)
	quad.call([Vector3(-w, h, -l), Vector3(w, h, -l), Vector3(w, h, l), Vector3(-w, h, l)], Vector3.UP, [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], 2.0)
	quad.call([Vector3(-0.8, h + 0.35, -3), Vector3(0.8, h + 0.35, -3), Vector3(0.8, h + 0.35, 3), Vector3(-0.8, h + 0.35, 3)], Vector3.UP, [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], 2.0)
	for s: float in [-1.0, 1.0]:
		quad.call([Vector3(s * 0.8, h, -3), Vector3(s * 0.8, h, 3), Vector3(s * 0.8, h + 0.35, 3), Vector3(s * 0.8, h + 0.35, -3)], Vector3(s, 0, 0), [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], 2.0)
	var m := st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://src/worlds/tokyo/shaders/train.gdshader")
	m.surface_set_material(0, mat)
	return m
