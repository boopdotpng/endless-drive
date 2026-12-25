extends Node3D
## Streams data/vegas/dress.bin: palms, desert plants, poles and parked cars, one MultiMesh per kind and 256 m tile.
const Pack := preload("res://src/worlds/real_city/city_pack.gd")
const Props := preload("res://src/worlds/vegas/props.gd")
const REACH := 1150.0
const CAR_SOLID_RADIUS := 350.0
const PLANTS := {
	"fan_palm": ["fan_palm", 13.0 / 21.0], "date_palm": ["date_palm", 1.0],
	"mesquite": ["mesquite", 0.85], "bush": ["creosote", 0.95], "yucca": ["joshua", 1.0],
}
var pack: Pack
var props: Props
var _live := {}
var _car_bodies := {}            ## tile key -> Array[StaticBody3D]
var _busy := {}
var _done := []
var _lock := Mutex.new()
var _at := Vector2(INF, INF)
var _queue := []
var _job := []                  ## [key, batches] being attached

func _init() -> void:
	pack = Pack.new("res://data/vegas/dress")
	props = Props.new()
	Plants.prepare()

func _exit_tree() -> void:
	for t: int in _busy.values():
		WorkerThreadPool.wait_for_task_completion(t)
	for e: Array in _done:
		for item: Array in e[1]:
			if item.size() == 1 and item[0] is Node:
				item[0].free()
	if not _job.is_empty():
		for item: Array in _job[1]:
			if item.size() == 1 and item[0] is Node:
				item[0].free()

func _process(_dt: float) -> void:
	if Game.car == null:
		return
	var v := Game.car.linear_velocity
	var m := Vector2(Game.car.global_position.x + Game.origin_x + v.x * 2.0, Game.car.global_position.z + Game.origin_z + v.z * 2.0)
	if m.distance_to(_at) > 40.0:
		_scan(m)
	for key: String in _busy.keys():
		if WorkerThreadPool.is_task_completed(_busy[key]):
			WorkerThreadPool.wait_for_task_completion(_busy[key])
			_busy.erase(key)
	if _job.is_empty() and not _done.is_empty():
		_lock.lock()
		_job = _done.pop_front()
		_lock.unlock()
		var c: PackedStringArray = _job[0].substr(1).split(",")
		var node := Node3D.new()
		node.position = Vector3(int(c[0]) * 256.0 - Game.origin_x, 0, int(c[1]) * 256.0 - Game.origin_z) - position
		add_child(node)
		_live[_job[0]] = node
	if not _job.is_empty(): # A few batches a frame: nodes are made on the main thread.
		for i in mini(12, _job[1].size()):
			var item: Array = _job[1].pop_back()
			if _live.has(_job[0]):
				if item.size() == 1:
					_live[_job[0]].add_child(item[0])
				else:
					_add.callv([_job[0], _live[_job[0]]] + item)
			elif item.size() == 1 and item[0] is Node:
				item[0].free()
		if not _live.has(_job[0]) or _job[1].is_empty():
			_job = []
	while _busy.size() < 2 and get_parent()._ready_ok and not _queue.is_empty():
		var key: String = _queue.pop_front()[1]
		if not _live.has(key) and not _busy.has(key):
			_busy[key] = WorkerThreadPool.add_task(_build.bind(key), false, "vegas dress")

func _scan(m: Vector2) -> void:
	_at = m
	_queue.clear()
	for tx in range(floori((m.x - REACH) / 256.0), floori((m.x + REACH) / 256.0) + 1):
		for tz in range(floori((m.y - REACH) / 256.0), floori((m.y + REACH) / 256.0) + 1):
			var key := "t%d,%d" % [tx, tz]
			var d := Vector2(tx * 256.0 + 128.0, tz * 256.0 + 128.0).distance_to(m)
			if d < REACH + 100.0 and pack.has(key) and not _live.has(key):
				_queue.append([d, key])
	_queue.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for key: String in _live.keys():
		var c := key.substr(1).split(",")
		var d := Vector2(int(c[0]) * 256.0 + 128.0, int(c[1]) * 256.0 + 128.0).distance_to(m)
		if d > REACH + 400.0:
			_live[key].queue_free()
			_live.erase(key)
			_car_bodies.erase(key)
		elif _car_bodies.has(key):
			var layer := 1 if d <= CAR_SOLID_RADIUS + 180.0 else 0
			for b: StaticBody3D in _car_bodies[key]:
				b.collision_layer = layer

func _build(key: String) -> void:
	var data := pack.read(key)
	var list := []
	for k: String in data:
		var kind := k.substr(2)
		var buf: PackedFloat32Array = data[k].to_float32_array()
		var spec: Array = props.meshes[kind]
		if PLANTS.has(kind):
			var sp: Array = PLANTS[kind]
			list.append([Plants.place(sp[0], buf, {"view": spec[3] + 45.0, "scale": sp[1], "shadow": spec[4]})])
			continue
		# Quarter tiles keep the plants' level of detail honest near the car.
		for part: PackedFloat32Array in (_split(buf) if spec[2] < 200.0 else [buf]):
			if part.is_empty():
				continue
			var c := Vector3.ZERO
			var n := part.size() / 16
			for i in n:
				c += Vector3(part[i * 16 + 3], part[i * 16 + 7], part[i * 16 + 11]) / n
			for i in n:
				part[i * 16 + 3] -= c.x
				part[i * 16 + 7] -= c.y
				part[i * 16 + 11] -= c.z
			var pad := 45.0 if spec[2] < 200.0 else 128.0
			list.append([spec[0], part, c, 0.0, spec[2] + pad, spec[4], kind == "car"])
			if spec[1]:
				list.append([spec[1], part, c, spec[2] + pad, spec[3] + pad, false, false])
	_lock.lock()
	_done.append([key, list])
	_lock.unlock()

func _split(buf: PackedFloat32Array) -> Array:
	var out := []
	for i in 16:
		out.append(PackedFloat32Array())
	for i in buf.size() / 16:
		var q := clampi(int(buf[i * 16 + 3] / 64.0), 0, 3) + 4 * clampi(int(buf[i * 16 + 11] / 64.0), 0, 3)
		out[q].append_array(buf.slice(i * 16, i * 16 + 16))
	return out

func _add(key: String, node: Node3D, mesh: Mesh, buf: PackedFloat32Array, at: Vector3, from: float, to: float, shadow: bool, solid := false) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = buf.size() / 16
	mm.buffer = buf
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.position = at
	mi.visibility_range_begin = from
	mi.visibility_range_end = to
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mi)
	if solid:
		var body := ParkedCars.add_colliders_from_buffer(mi, buf, "sedan")
		if body:
			var c := key.substr(1).split(",")
			var d := Vector2(int(c[0]) * 256.0 + 128.0, int(c[1]) * 256.0 + 128.0).distance_to(_at)
			body.collision_layer = 1 if d <= CAR_SOLID_RADIUS + 180.0 else 0
			if not _car_bodies.has(key):
				_car_bodies[key] = []
			_car_bodies[key].append(body)
