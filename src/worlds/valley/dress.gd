extends RefCounted
## Streams what tools/mapdata/valley/dressing.py baked: ground, shops, plants, wires, homes and the collision under them.
## Keys: t<tile> visuals, c<cell> collision, h / m<cell> homes in full and in outline, b<tile> homes as blocks. Tile 256 m, cell 128 m.
const Pack := preload("res://src/worlds/real_city/city_pack.gd")
const Kit := preload("res://src/worlds/valley/valley_kit.gd")
const Solid := preload("res://src/worlds/valley/solid.gd")
const TILE := 256.0
const CELL := 128.0
const REACH := {"t": 820.0, "c": 170.0, "h": 70.0, "m": 430.0, "b": 1350.0}
const SLACK := {"t": 160.0, "c": 130.0, "h": 60.0, "m": 100.0, "b": 200.0}
const RANK := {"c": -400.0, "t": 0.0, "h": 60.0, "m": 160.0, "b": 500.0}
const HOME := 20                   ## Floats per home, see dressing.py.
const TAGS := ["house", "apartments", "garage"]
const PARKED_CARS := ["sedan", "wagon", "van", "coupe"]
const CAR_SOLID_RADIUS := 320.0
const PLANTS := {
	"palm": ["fan_palm", 1.0], "queen": ["coconut", 0.85], "ficus": ["ficus", 1.0], "jacaranda": ["jacaranda", 0.95],
	"oak": ["live_oak", 0.85], "euca": ["eucalyptus", 0.95], "cypress": ["italian_cypress", 1.25], "shrub": ["scrub", 1.0],
}

var world: Node3D
var pack: Pack
var kit: Kit
var mask: ImageTexture
var live := {}
var worst_us := 0                  ## Slowest main-thread frame since the last reset, for tests.
var _mask_img := Image.create_empty(26, 22, false, Image.FORMAT_R8)
var _busy := {}
var _done: Array = []
var _lock := Mutex.new()
var _queue: Array = []
var _at := Vector2(INF, INF)
var _quit := false

func _init(w: Node3D, dir: String) -> void:
	world = w
	pack = Pack.new(dir + "/dress")
	kit = Kit.new()
	mask = ImageTexture.create_from_image(_mask_img)
	Plants.prepare()
	HouseKit.prepare()

func has_ground(x: float, z: float) -> bool:
	return live.has("c%d,%d" % [floori(x / CELL), floori(z / CELL)]) and live.has("t%d,%d" % [floori(x / TILE), floori(z / TILE)])

func step(x: float, z: float, v: Vector3, ready: bool) -> void:
	var t0 := Time.get_ticks_usec()
	if Vector2(x, z).distance_to(_at) > 20.0:
		_scan(x, z, v)
	for key: String in _busy.keys():
		if WorkerThreadPool.is_task_completed(_busy[key]):
			WorkerThreadPool.wait_for_task_completion(_busy[key])
			_busy.erase(key)
	var changed := false
	while true:
		_lock.lock()
		var e: Variant = _done.pop_front() if not _done.is_empty() else null
		_lock.unlock()
		if e == null:
			break
		_attach(e[0], e[1])
		changed = true
		if Time.get_ticks_usec() - t0 > (900 if ready else 9000):
			break
	while _busy.size() < (4 if ready else 8) and not _queue.is_empty():
		var key: String = _queue.pop_front()[1]
		if not live.has(key) and not _busy.has(key):
			_busy[key] = WorkerThreadPool.add_task(_build.bind(key), key[0] == "c")
	if changed:
		_levels()
	worst_us = maxi(worst_us, Time.get_ticks_usec() - t0)

func stop() -> void:
	_quit = true
	for key: String in _busy:
		WorkerThreadPool.wait_for_task_completion(_busy[key])
	_busy.clear()
	for e: Array in _done:
		e[1].free()
	_done.clear()

static func _size(k: String) -> float:
	return TILE if k == "t" or k == "b" else CELL

static func _dist(x: float, z: float, i: int, j: int, s: float) -> float:
	var dx := maxf(maxf(i * s - x, x - (i + 1) * s), 0.0)
	var dz := maxf(maxf(j * s - z, z - (j + 1) * s), 0.0)
	return sqrt(dx * dx + dz * dz)

func _scan(x: float, z: float, v: Vector3) -> void:
	_at = Vector2(x, z)
	_queue.clear()
	for k: String in REACH:
		var s := _size(k)
		var r: float = REACH[k]
		var ax := x + v.x * 1.2
		var az := z + v.z * 1.2
		for i in range(floori((ax - r) / s), floori((ax + r) / s) + 1):
			for j in range(floori((az - r) / s), floori((az + r) / s) + 1):
				var d := _dist(ax, az, i, j, s)
				var key := "%s%d,%d" % [k, i, j]
				if d < r and not live.has(key) and pack.has("%d_%d" % [floori(i * s / TILE), floori(j * s / TILE)]):
					_queue.append([d + RANK[k], key])
	_queue.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for key: String in live.keys():
		var c := key.substr(1).split(",")
		var k := key[0]
		var d := _dist(x, z, int(c[0]), int(c[1]), _size(k))
		if d > REACH[k] + SLACK[k]:
			live[key].queue_free()
			live.erase(key)
			if k == "t":
				_mark(int(c[0]), int(c[1]), false)
				world._lamps.erase("v" + key.substr(1))
		elif k == "t" and live[key].has_meta("car_bodies"):
			var layer := 1 if d <= CAR_SOLID_RADIUS else 0
			for b: StaticBody3D in live[key].get_meta("car_bodies"):
				b.collision_layer = layer
	_levels()

## Tells the far terrain where real tiles stand.
func _mark(i: int, j: int, on: bool) -> void:
	if i >= -13 and i < 13 and j >= -11 and j < 11:
		_mask_img.set_pixel(i + 13, j + 11, Color(1, 0, 0) if on else Color(0, 0, 0))
		mask.update(_mask_img)

## Loads missing collision around a map position at once, before a car stands on it.
func ensure(x: float, z: float, r: float) -> void:
	for i in range(floori((x - r) / CELL), floori((x + r) / CELL) + 1):
		for j in range(floori((z - r) / CELL), floori((z + r) / CELL) + 1):
			var key := "c%d,%d" % [i, j]
			var tile := "%d_%d" % [floori(i / 2.0), floori(j / 2.0)]
			if not live.has(key) and pack.has(tile):
				_attach(key, Solid.cell(pack.read(tile), i, j))

func _attach(key: String, node: Node3D) -> void:
	if live.has(key):             # ensure() was faster than the worker
		node.free()
		return
	var c := key.substr(1).split(",")
	var s := _size(key[0])
	node.position = Vector3(int(c[0]) * s - Game.origin_x, 0, int(c[1]) * s - Game.origin_z)
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	world.add_child(node)
	live[key] = node
	if key[0] == "t":
		_mark(int(c[0]), int(c[1]), true)
		if node.has_meta("lamps"):
			world._lamps["v" + key.substr(1)] = node.get_meta("lamps")
		if node.has_meta("car_bodies"):
			var layer := 1 if _dist(_at.x, _at.y, int(c[0]), int(c[1]), TILE) <= CAR_SOLID_RADIUS else 0
			for b: StaticBody3D in node.get_meta("car_bodies"):
				b.collision_layer = layer

## One level of detail per place.
func _levels() -> void:
	for key: String in live:
		if key[0] == "m":
			live[key].visible = not live.has("h" + key.substr(1))
		elif key[0] == "b":
			var c := key.substr(1).split(",")
			var full := true
			for i in 4:
				if not live.has("m%d,%d" % [int(c[0]) * 2 + i % 2, int(c[1]) * 2 + i / 2]):
					full = false
			live[key].visible = not full
	# Outlines only show once their whole tile is ready, so nothing is drawn twice.
	for key: String in live:
		if key[0] == "m" and live[key].visible:
			var c := key.substr(1).split(",")
			var b: Node3D = live.get("b%d,%d" % [floori(int(c[0]) / 2.0), floori(int(c[1]) / 2.0)])
			if b and b.visible:
				live[key].visible = false

# ------------------------------------------------------------- workers
func _build(key: String) -> void:
	var node := Node3D.new()
	if not _quit:
		var c := key.substr(1).split(",")
		var i := int(c[0])
		var j := int(c[1])
		match key[0]:
			"t": _tile(node, pack.read("%d_%d" % [i, j]), i, j)
			"c":
				node.free()
				node = Solid.cell(pack.read("%d_%d" % [floori(i / 2.0), floori(j / 2.0)]), i, j)
			"h": _homes(node, pack.read("%d_%d" % [floori(i / 2.0), floori(j / 2.0)]), Vector2(posmod(i, 2), posmod(j, 2)) * CELL, CELL, 0)
			"m": _homes(node, pack.read("%d_%d" % [floori(i / 2.0), floori(j / 2.0)]), Vector2(posmod(i, 2), posmod(j, 2)) * CELL, CELL, 1)
			"b": _homes(node, pack.read("%d_%d" % [i, j]), Vector2.ZERO, TILE, 2)
	_lock.lock()
	_done.append([key, node])
	_lock.unlock()

func _tile(node: Node3D, data: Dictionary, i: int, j: int) -> void:
	for e: Array in [["ground", 0.0, false], ["shop", 0.0, true], ["vsign", 0.0, false]]:
		if data.has(e[0] + ".v"):
			var mi := MeshInstance3D.new()
			mi.mesh = Pack.mesh(data, [e[0]], kit.mats)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if e[2] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.add_child(mi)
	var car_bodies: Array[StaticBody3D] = []
	for kind: String in Kit.REACH:
		if not data.has("p." + kind):
			continue
		var buf: PackedFloat32Array = data["p." + kind].to_float32_array()
		if PLANTS.has(kind):
			var sp: Array = PLANTS[kind]
			node.add_child(Plants.place(sp[0], buf, {"view": Kit.REACH[kind] + 128.0, "scale": sp[1], "shadow": not (kind in Kit.NO_SHADOW)}))
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = kit.props[kind]
		mm.instance_count = buf.size() / 16
		mm.buffer = buf
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.visibility_range_end = Kit.REACH[kind] + 128.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if kind in Kit.NO_SHADOW else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		node.add_child(mi)
		if kind in PARKED_CARS:
			var body := ParkedCars.add_colliders_from_buffer(node, buf, kind)
			if body:
				body.collision_layer = 0
				car_bodies.append(body)
	if not car_bodies.is_empty():
		node.set_meta("car_bodies", car_bodies)
	if data.has("wire"):
		var mi := MeshInstance3D.new()
		mi.mesh = _wires(data.wire.to_float32_array())
		mi.visibility_range_end = 560.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(mi)
	if data.has("lamps"):
		var l := PackedVector4Array()
		var a: PackedFloat32Array = data.lamps.to_float32_array()
		for k in range(0, a.size(), 4):
			l.append(Vector4(a[k], a[k + 1], a[k + 2], 1.0 - a[k + 3]))
		node.set_meta("lamps", l)

## Each wire: a, b, sag. Six straight pieces of a parabola.
func _wires(a: PackedFloat32Array) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var u := PackedVector2Array()
	var ix := PackedInt32Array()
	for k in range(0, a.size(), 7):
		var p := Vector3(a[k], a[k + 1], a[k + 2])
		var q := Vector3(a[k + 3], a[k + 4], a[k + 5])
		var from := v.size()
		for s in 7:
			var t := s / 6.0
			var at := p.lerp(q, t) - Vector3(0, a[k + 6] * 4.0 * t * (1.0 - t), 0)
			var d := q - p - Vector3(0, a[k + 6] * 4.0 * (1.0 - 2.0 * t), 0)
			for e: float in [-1.0, 1.0]:
				v.append(at)
				n.append(d.normalized())
				u.append(Vector2(e, t))
			if s < 6:
				var o := from + s * 2
				ix.append_array([o, o + 1, o + 2, o + 1, o + 3, o + 2])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = u
	arr[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(0, kit.mats.wire)
	return m

func _homes(node: Node3D, data: Dictionary, corner: Vector2, size: float, lod: int) -> void:
	if not data.has("homes"):
		return
	var a: PackedFloat32Array = data.homes.to_float32_array()
	var xy: PackedVector2Array = data.homes_poly.to_vector2_array()
	var h: PackedFloat32Array = data.h.to_float32_array()
	# Batch space is the cell's own corner, so floats stay short.
	var ground := func(x: float, z: float) -> float:
		var u := clampf((x + corner.x) / 4.0, 0.0, 63.999)
		var v := clampf((z + corner.y) / 4.0, 0.0, 63.999)
		var k := int(v) * 65 + int(u)
		var fu := u - int(u)
		var fv := v - int(v)
		return 0.1 + h[k] + (fu * (h[k + 1] - h[k]) + fv * (h[k + 66] - h[k + 1]) if fu >= fv else fv * (h[k + 65] - h[k]) + fu * (h[k + 66] - h[k + 65]))
	var batch := HouseBatch.new()
	for o in range(0, a.size(), HOME):
		if a[o] < corner.x or a[o] >= corner.x + size or a[o + 1] < corner.y or a[o + 1] >= corner.y + size or _quit:
			continue
		var tag := int(a[o + 5])
		if lod == 2 and tag == 2:
			continue
		var poly := xy.slice(int(a[o + 16]), int(a[o + 16]) + int(a[o + 17]))
		for k in poly.size():
			poly[k] -= corner
		var pools: Array[PackedVector2Array] = []
		if a[o + 19] > 2.0:
			var p := xy.slice(int(a[o + 18]), int(a[o + 18]) + int(a[o + 19]))
			for k in p.size():
				p[k] -= corner
			pools.append(p)
		var info := {"region": "valley", "ground": a[o + 2], "year": int(a[o + 4]), "tag": TAGS[tag], "street": Vector2(a[o + 6], a[o + 7]), "setback": maxf(a[o + 8], 0.5), "slope": a[o + 9],
			"left": a[o + 10], "right": a[o + 11], "back": a[o + 12], "tract": int(a[o + 13]), "index": int(a[o + 14]), "pools": pools, "ground_at": ground}
		var p := HouseKit.plan(poly, a[o + 3], info, int(a[o + 15]))
		HouseKit.emit(p, lod, batch)
		if lod < 2 and a[o + 8] >= 0.0:     # -1: no room for a garden beside the road
			HouseKit.lot(p, lod, batch)
	node.add_child(batch.make_nodes(0.0, 0.0, lod == 0))
