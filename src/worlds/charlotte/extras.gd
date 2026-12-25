class_name CharlotteExtras extends Node3D
## Charlotte's own geometry on top of the shared city runtime: skyline towers, stadium, arena, ballpark, a parking deck
## you can drive up, light rail with trains, street oaks and the tree cover beyond the map. Baked by tools/mapdata/charlotte/.
## Built on a worker thread. Stays one direct child of the world, so main.gd moves it when the scene recentres.
const MapStore := preload("res://src/core/map_store.gd")
const DATA := "res://data/charlotte/"
const DIR := "res://src/worlds/charlotte/"
const LEAF := "res://src/worlds/route/"
const TREE_TILE := 256.0
const CAR_LEN := 27.0

var meta := {}
var ready_to_drive := false ## Everything is in place.
var oak: ArrayMesh              ## Willow oak about 15 m tall; the world reuses it, smaller, for park trees.
var oak_far: ArrayMesh
var _task := -1
var _built: Array[Node3D] = [] ## Filled by the worker, drained by _process.
var _lock := Mutex.new()
var _worker_done := false
var _mats := {}
var _trains: Array[Dictionary] = []
var _paths: Array[Curve3D] = []

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	meta = JSON.parse_string(FileAccess.get_file_as_string(MapStore.resolve(DATA + "extras_meta.json")))
	for n: String in ["solid", "wash", "turf", "beacon"]:
		_mats[n] = _shader(DIR + n + ".gdshader")
	for n: String in ["solid", "turf"]: # Both sample the shared noise.
		_mats[n].set_shader_parameter("noise_tex", load("res://src/atmosphere/textures/noise.res"))
	_mats.facade = CityMaterials.facade()
	_mats.screen = CityMaterials.billboard()
	Plants.prepare()
	_task = WorkerThreadPool.add_task(_build, false, "charlotte extras")

func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	for n in _built:
		n.free()

func _process(dt: float) -> void:
	if _task >= 0:
		var done := false
		var until := Time.get_ticks_usec() + 1500
		while Time.get_ticks_usec() < until:
			_lock.lock()
			var n: Node3D = _built.pop_front() if not _built.is_empty() else null
			done = _worker_done and _built.is_empty()
			_lock.unlock()
			if not n:
				break
			add_child(n)
		if done:
			WorkerThreadPool.wait_for_task_completion(_task)
			_task = -1
			_make_trains()
			ready_to_drive = true
	for t in _trains:
		_move_train(t, dt)

func _shader(path: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(path)
	return m

func _emit(n: Node3D) -> void:
	_lock.lock()
	_built.append(n)
	_lock.unlock()

# --- Worker -------------------------------------------------------------------
func _build() -> void:
	var idx: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MapStore.resolve(DATA + "extras.json")))
	var f := FileAccess.open(MapStore.resolve(DATA + "extras.bin"), FileAccess.READ)
	for key: String in idx:
		var arrays := _read(f, idx[key])
		if key == "homes":
			continue # Read by homes.gd.
		if key == "oaks":
			_oaks(arrays["rows.v"])
		else:
			_emit(_object(meta.objects[key], arrays))
	_lock.lock()
	_worker_done = true
	_lock.unlock()

## Blob format: Pack in tools/mapdata/city_mesh.py.
static func _read(f: FileAccess, at: Array) -> Dictionary:
	f.seek(int(at[0]))
	var b := f.get_buffer(int(at[1])).decompress(int(at[2]), FileAccess.COMPRESSION_ZSTD)
	var out := {}
	var p := 4
	for i in b.decode_u32(0):
		var ln := b.decode_u32(p)
		var name := b.slice(p + 4, p + 4 + ln).get_string_from_ascii()
		p += 4 + (ln + 3) / 4 * 4
		var size := b.decode_u32(p)
		out[name] = b.slice(p + 4, p + 4 + size)
		p += 4 + (size + 3) / 4 * 4
	return out

func _object(info: Dictionary, a: Dictionary) -> Node3D:
	var mesh := ArrayMesh.new()
	for key: String in a:
		if not key.ends_with(".i"):
			continue
		var s := key.trim_suffix(".i")
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = a[s + ".v"].to_vector3_array()
		arr[Mesh.ARRAY_NORMAL] = a[s + ".n"].to_vector3_array()
		if a.has(s + ".u"):
			arr[Mesh.ARRAY_TEX_UV] = a[s + ".u"].to_vector2_array()
		if a.has(s + ".w"):
			arr[Mesh.ARRAY_TEX_UV2] = a[s + ".w"].to_vector2_array()
		if a.has(s + ".c"):
			arr[Mesh.ARRAY_COLOR] = _colors(a[s + ".c"])
		arr[Mesh.ARRAY_INDEX] = a[key].to_int32_array()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _material(s))
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.name = "obj_" + str(info.id).replace(".0", "")
	m.position = Vector3(info.get("x", 0.0), 0, info.get("z", 0.0))
	if info.id is String and info.id == "canopy":
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if a.has("col.v"):
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(a["col.v"].to_vector3_array())
		var cs := CollisionShape3D.new()
		cs.shape = shape
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.add_child(cs)
		m.add_child(body)
	return m

func _material(s: String) -> Material:
	if s.begins_with("neon"):
		_lock.lock()
		if not _mats.has(s):
			_mats[s] = CityMaterials.neon(Color(s.substr(4)), 3.2)
		_lock.unlock()
	return _mats[s]

static func _colors(b: PackedByteArray) -> PackedColorArray:
	var f := b.to_float32_array()
	var c := PackedColorArray()
	c.resize(f.size() / 4)
	for i in c.size():
		c[i] = Color(f[i * 4], f[i * 4 + 1], f[i * 4 + 2], f[i * 4 + 3])
	return c

# --- Trees --------------------------------------------------------------------
func _oaks(raw: PackedByteArray) -> void:
	var r := raw.to_float32_array()
	var tiles := {}
	for i in range(0, r.size(), 6):
		var t := Vector2i(floori(r[i] / TREE_TILE), floori(r[i + 2] / TREE_TILE))
		if not tiles.has(t):
			tiles[t] = PackedFloat32Array()
		Plants.put(tiles[t], r[i] - t.x * TREE_TILE, r[i + 1], r[i + 2] - t.y * TREE_TILE, r[i + 3] * 1.05, r[i + 5] * TAU)
	for t: Vector2i in tiles:
		var g := Plants.place("willow_oak", tiles[t], {"view": 1500.0})
		g.position = Vector3(t.x, 0, t.y) * TREE_TILE
		_emit(g)

## Willow oak: short trunk, broad crown of leaf cards about 17 m tall and 15 m wide.
func _oak_mesh(cards: int, limbs: int, size_k := 1.0) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var col := PackedColorArray()
	var centre := Vector3(0, 9.5, 0)
	for i in cards:
		var k := (i + 0.5) / cards
		var a := i * 2.39996
		var h := 1.0 - 1.75 * k
		var ring := sqrt(maxf(1.0 - h * h, 0.0))
		var out := Vector3(cos(a) * ring, h, sin(a) * ring)
		var p := centre + out * Vector3(5.6, 5.4, 5.6) * rng.randf_range(0.75, 1.0)
		var size := rng.randf_range(2.3, 3.1) * (1.0 if limbs else 2.0)
		var yaw := rng.randf() * TAU
		var x := Vector3(cos(yaw), rng.randf_range(-0.25, 0.25), sin(yaw)).normalized() * size
		var y := x.cross(out if absf(x.normalized().dot(out)) < 0.8 else Vector3.UP).normalized() * size
		var shade := lerpf(0.62, 1.1, clampf((p.y - 4.0) / 11.0, 0.0, 1.0)) * rng.randf_range(0.88, 1.1)
		for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			var q := p + x * (c.x * 2.0 - 1.0) + y * (1.0 - c.y * 2.0)
			v.append(q)
			n.append(((q - centre) * Vector3(1, 1, 1) + Vector3(0, 2, 0)).normalized())
			uv.append(c)
			col.append(Color(shade, shade, shade, 0.35))
	var m := ArrayMesh.new()
	_surface(m, _scaled(v, size_k), n, uv, col, _mats.leaves)
	v = PackedVector3Array()
	n = PackedVector3Array()
	uv = PackedVector2Array()
	col = PackedColorArray()
	var parts := [[Vector3(0, -1, 0), Vector3(0.2, 6.0, 0.1), 0.48, 0.34]]
	if limbs:
		for a: float in [0.4, 2.3, 4.5]:
			parts.append([Vector3(0.15, 4.6, 0.1), Vector3(cos(a) * 3.4, 10.0, sin(a) * 3.4), 0.24, 0.08])
	for p: Array in parts:
		var d: Vector3 = (p[1] - p[0]).normalized()
		var s := d.cross(Vector3(0, 0, 1)).normalized()
		var t := s.cross(d)
		var sides := 6 if limbs else 3
		for i in sides:
			var e0 := s * cos(TAU * i / sides) + t * sin(TAU * i / sides)
			var e1 := s * cos(TAU * (i + 1) / sides) + t * sin(TAU * (i + 1) / sides)
			var quad: Array[Vector3] = [p[0] + e0 * p[2], p[0] + e1 * p[2], p[1] + e1 * p[3], p[1] + e0 * p[3]]
			var flip := (quad[1] - quad[0]).cross(quad[2] - quad[0]).dot(e0) > 0.0
			for j: int in ([0, 2, 1, 0, 3, 2] if flip else [0, 1, 2, 0, 2, 3]):
				v.append(quad[j])
				n.append(e0 if j in [0, 3] else e1)
				uv.append(Vector2.ZERO)
				col.append(Color(0.33, 0.29, 0.25, 0.95))
	_surface(m, _scaled(v, size_k), n, uv, col, _mats.solid)
	return m

static func _scaled(v: PackedVector3Array, k: float) -> PackedVector3Array:
	return Transform3D(Basis.from_scale(Vector3.ONE * k), Vector3.ZERO) * v

## Smaller copies for the trees the shared bake puts in parks and gardens.
func garden_tree(near: bool) -> ArrayMesh:
	return _oak_mesh(30 if near else 7, 1 if near else 0, 0.62)

func _surface(m: ArrayMesh, v: PackedVector3Array, n: PackedVector3Array, uv: PackedVector2Array, col: PackedColorArray, mat: Material) -> void:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_COLOR] = col
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	m.surface_set_material(m.get_surface_count() - 1, mat)

# --- Trains -------------------------------------------------------------------
func _make_trains() -> void:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.82, 0.83, 0.85)
	paint.metallic = 0.4
	paint.roughness = 0.3
	var skirt := StandardMaterial3D.new()
	skirt.albedo_color = Color(0.05, 0.12, 0.3)
	skirt.roughness = 0.35
	var glass := CityMaterials.neon(Color(0.80, 1.0, 0.88), 1.3) # Fluorescent carriages.
	var lamp := CityMaterials.neon(Color(1.0, 0.9, 0.7), 5.0)
	var car := ArrayMesh.new()
	var boxes := [
		[Vector3(2.65, 1.0, CAR_LEN - 0.7), Vector3(0, 0.95, 0), skirt], [Vector3(2.65, 1.1, CAR_LEN - 0.7), Vector3(0, 3.1, 0), paint],
		[Vector3(2.60, 0.95, CAR_LEN - 2.0), Vector3(0, 2.0, 0), glass], [Vector3(2.62, 0.95, 0.6), Vector3(0, 2.0, 0), paint],
		[Vector3(2.62, 0.95, 0.5), Vector3(0, 2.0, 8.5), paint], [Vector3(2.62, 0.95, 0.5), Vector3(0, 2.0, -8.5), paint],
		[Vector3(1.6, 0.25, CAR_LEN * 0.6), Vector3(0, 3.8, 0), skirt], [Vector3(0.1, 1.5, 0.1), Vector3(0, 4.6, 3), skirt],
		[Vector3(1.8, 0.14, 0.1), Vector3(0, 1.35, CAR_LEN * 0.5 - 0.33), lamp], [Vector3(1.8, 0.14, 0.1), Vector3(0, 1.35, -CAR_LEN * 0.5 + 0.33), lamp],
	]
	for b: Array in boxes:
		var bm := BoxMesh.new()
		bm.size = b[0]
		var arr := bm.get_mesh_arrays()
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for i in vs.size():
			vs[i] += b[1]
		arr[Mesh.ARRAY_VERTEX] = vs
		car.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		car.surface_set_material(car.get_surface_count() - 1, b[2])
	for line: Array in meta.rail:
		var c := Curve3D.new()
		c.bake_interval = 6.0
		for p: Array in line:
			c.add_point(Vector3(p[0], p[1], p[2]))
		_paths.append(c)
	for i in 3:
		var cars: Array[MeshInstance3D] = []
		for j in 2:
			var m := MeshInstance3D.new()
			m.mesh = car
			m.visibility_range_end = 1800.0
			add_child(m)
			cars.append(m)
		var path: Curve3D = _paths[mini(i, _paths.size() - 1)]
		_trains.append({"cars": cars, "path": path, "s": path.get_baked_length() * [0.45, 0.35, 0.75][i], "dir": 1.0 if i != 1 else -1.0})

func _move_train(t: Dictionary, dt: float) -> void:
	var path: Curve3D = t.path
	var n := path.get_baked_length()
	t.s = fposmod(t.s + t.dir * 13.0 * dt, n)
	for j in t.cars.size():
		var s: float = clampf(t.s + (j - 0.5) * CAR_LEN, 10.0, n - 10.0)
		var a := path.sample_baked(s - 8.5)
		var b := path.sample_baked(s + 8.5)
		t.cars[j].transform = Transform3D(Basis.looking_at(b - a), (a + b) * 0.5)
