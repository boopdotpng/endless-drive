extends Node3D
## Streams the houses of Dilworth, Elizabeth, Wesley Heights and the rest: real footprints, drawn by HouseKit.
## Each 128 m cell shows one level of detail at a time. Collision comes with the city's own cells.
const Pack := preload("res://src/worlds/real_city/city_pack.gd")
const CELL := 128.0
const REACH: Array[float] = [48.0, 330.0, 1050.0] ## Metres to a cell's edge for full, shell and block houses.
const ROW := 10                    ## Floats per home, see extras.py.
const TAGS := ["house", "terrace", "garage"]
const WORKERS := 3

var meta := {}
var _info: Array[Dictionary] = []  ## Per home, from HouseSite.
var _rows: PackedFloat32Array
var _poly: PackedVector2Array
var _ground: PackedFloat32Array
var _cells := {}                   ## Vector2i -> PackedInt32Array of homes
var _live := {}                    ## Vector2i -> [lod, Node3D]
var _busy := {}                    ## Vector2i -> task id
var _done: Array = []              ## [cell, lod, HouseBatch, arrays ready]
var _lock := Mutex.new()
var _task := -1
var _at := Vector2(INF, INF)
var _queue: Array = []
var _quit := false

func _ready() -> void:
	HouseKit.prepare()
	_task = WorkerThreadPool.add_task(_load, false, "charlotte homes")

func _exit_tree() -> void:
	_quit = true
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
	for c: Vector2i in _busy:
		WorkerThreadPool.wait_for_task_completion(_busy[c])
	for e: Array in _done:
		e[2].free()

func _load() -> void:
	var d := Pack.new("res://data/charlotte/extras").read("homes")
	_rows = d["homes.v"].to_float32_array()
	_poly = d["poly.v"].to_vector2_array()
	_ground = d["ground.v"].to_float32_array()
	var way: PackedFloat32Array = d["way.v"].to_float32_array()
	var street: PackedVector2Array = d["street.v"].to_vector2_array()
	var roads := []
	for i in range(0, way.size(), 4):
		roads.append({"points": street.slice(int(way[i]), int(way[i] + way[i + 1])), "half": way[i + 2], "id": int(way[i + 3])})
	var list := []
	for o in range(0, _rows.size(), ROW):
		list.append({"poly": _poly.slice(int(_rows[o + 8]), int(_rows[o + 8] + _rows[o + 9])), "height": _rows[o + 4], "year": int(_rows[o + 5]), "tag": TAGS[int(_rows[o + 6])], "id": int(_rows[o + 7])})
		var c := Vector2i(floori(_rows[o] / CELL), floori(_rows[o + 1] / CELL))
		if not _cells.has(c):
			_cells[c] = PackedInt32Array()
		_cells[c].append(o / ROW)
	_info = HouseSite.derive(list, roads, "charlotte", [], 1.8)

func _process(_dt: float) -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	var p := (Game.car.global_position if Game.car else Vector3.ZERO) - global_position
	if Vector2(p.x, p.z).distance_to(_at) > 12.0:
		_scan(p)
	for c: Vector2i in _busy.keys():
		if WorkerThreadPool.is_task_completed(_busy[c]):
			WorkerThreadPool.wait_for_task_completion(_busy[c])
			_busy.erase(c)
	var until := Time.get_ticks_usec() + 900
	while Time.get_ticks_usec() < until:
		_lock.lock()
		var e: Variant = _done.pop_front() if not _done.is_empty() else null
		_lock.unlock()
		if e == null:
			break
		if _live.has(e[0]):
			_live[e[0]][1].queue_free()
		_live[e[0]] = [e[1], e[2]]
		add_child(e[2])
	while _busy.size() < WORKERS and not _queue.is_empty():
		var q: Array = _queue.pop_front()
		if not _busy.has(q[1]) and _level(q[1]) != q[2]:
			_busy[q[1]] = WorkerThreadPool.add_task(_build.bind(q[1], q[2]))

func _level(c: Vector2i) -> int:
	return _live[c][0] if _live.has(c) else 9

func _scan(p: Vector3) -> void:
	_at = Vector2(p.x, p.z)
	var ahead := p + (Game.car.linear_velocity * 0.8 if Game.car else Vector3.ZERO)
	_queue.clear()
	for c: Vector2i in _cells:
		var dx := maxf(maxf(c.x * CELL - ahead.x, ahead.x - (c.x + 1) * CELL), 0.0)
		var dz := maxf(maxf(c.y * CELL - ahead.z, ahead.z - (c.y + 1) * CELL), 0.0)
		var d := sqrt(dx * dx + dz * dz)
		var now := _level(c)
		var want := 9
		for l in 3:
			# Leave a level a little later than it is entered.
			if d < REACH[l] * (1.25 if now <= l else 1.0):
				want = l
				break
		if want == now:
			continue
		if want == 9:
			_live[c][1].queue_free()
			_live.erase(c)
		else:
			_queue.append([d + (0.0 if now == 9 else 80.0), c, want])
	_queue.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])

func _height(x: float, z: float) -> float:
	var g: Array = meta.ground
	var n := int(g[3])
	var fx := clampf((x - g[0]) / g[2], 0.0, n - 1.001)
	var fz := clampf((z - g[1]) / g[2], 0.0, n - 1.001)
	var k := int(fz) * n + int(fx)
	var u := fx - int(fx)
	var v := fz - int(fz)
	if u >= v:
		return _ground[k] + u * (_ground[k + 1] - _ground[k]) + v * (_ground[k + n + 1] - _ground[k + 1])
	return _ground[k] + v * (_ground[k + n] - _ground[k]) + u * (_ground[k + n + 1] - _ground[k + n])

## Worker: one batch in the cell's own space, so floats stay short.
func _build(c: Vector2i, lod: int) -> void:
	var corner := Vector2(c) * CELL
	var ground := func(x: float, z: float) -> float: return _height(x + corner.x, z + corner.y) + 0.17
	var batch := HouseBatch.new()
	for i: int in _cells[c]:
		if _quit:
			break
		var o := i * ROW
		var tag := int(_rows[o + 6])
		if lod == 2 and tag == 2:
			continue
		var poly := _poly.slice(int(_rows[o + 8]), int(_rows[o + 8] + _rows[o + 9]))
		for k in poly.size():
			poly[k] -= corner
		var info := _info[i].duplicate()
		info.ground = _rows[o + 2]
		info.slope = _rows[o + 3]
		info.ground_at = ground
		var p: Dictionary = HouseKit.plan(poly, _rows[o + 4], info, int(_rows[o + 7]))
		if p.is_empty():
			continue
		HouseKit.emit(p, lod, batch)
		if lod < 2 and tag != 2:
			HouseKit.lot(p, lod, batch)
	var node := batch.make_nodes()
	node.position = Vector3(corner.x, 0, corner.y)
	_lock.lock()
	_done.append([c, lod, node])
	_lock.unlock()
