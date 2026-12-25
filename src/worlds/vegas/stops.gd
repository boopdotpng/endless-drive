extends Node3D
## Streams data/vegas/sites.json: motels and diners (RoadsideKit), downtown fronts, pylons and chapels (VegasLandmarks parts)
## and this map's own pieces (VegasPieces). Meshes build on workers, collision boxes follow the car.
const REACH := {"part:": 3200.0, "stateline": 9000.0, "billboard": 1500.0, "roadsign": 900.0, "front": 1500.0, "": 1550.0}
const MAX_LIGHTS := 6           ## Real lights under the nearest downtown canopies.
var sites: Array = []
var _nodes := {}                ## index -> Node3D
var _busy := {}                 ## index -> task
var _done := []
var _lock := Mutex.new()
var _bodies := {}               ## index -> StaticBody3D
var _clock := 0.0
var _parts := false
var _lights: Array[OmniLight3D] = []

func _ready() -> void:
	var _ms := preload("res://src/core/map_store.gd")
	sites = JSON.parse_string(FileAccess.get_file_as_string(_ms.resolve("res://data/vegas/sites.json")))
	RoadsideKit.materials()
	for i in MAX_LIGHTS:
		var l := OmniLight3D.new()
		l.omni_range = 24.0
		l.omni_attenuation = 0.9
		l.light_specular = 0.6
		l.visible = false
		add_child(l)
		_lights.append(l)
	_parts = ResourceLoader.exists("res://src/landmarks/vegas/vegas_landmarks.gd")

func _exit_tree() -> void:
	for t: int in _busy.values():
		WorkerThreadPool.wait_for_task_completion(t)

static func pose(s: Dictionary) -> Basis:
	# Lean with the ground so a lot never steps out of its slope.
	var x := Vector3(1, s.sx, 0).normalized()
	var z := Vector3(0, s.sz, 1).normalized()
	var y := z.cross(x).normalized()
	return Basis(Vector3.UP, -deg_to_rad(s.heading)) * Basis(x, y, x.cross(y).normalized()).orthonormalized()

func _reach(kind: String) -> float:
	return REACH["part:"] if kind.begins_with("part:") else REACH.get(kind, REACH[""])

func _process(dt: float) -> void:
	for i: int in _busy.keys():
		if WorkerThreadPool.is_task_completed(_busy[i]):
			WorkerThreadPool.wait_for_task_completion(_busy[i])
			_busy.erase(i)
	if not _done.is_empty():
		_lock.lock()
		var e: Array = _done.pop_front()
		_lock.unlock()
		_attach(e[0], e[1])
	_clock -= dt
	if _clock > 0.0 or Game.car == null or not get_parent()._ready_ok:
		return
	_clock = 0.3
	var v := Game.car.linear_velocity
	var m := Vector2(Game.car.global_position.x + Game.origin_x + v.x * 3.0, Game.car.global_position.z + Game.origin_z + v.z * 3.0)
	var want := []
	for i in sites.size():
		var s: Dictionary = sites[i]
		var d := Vector2(s.x, s.z).distance_to(m)
		var r := _reach(s.kind)
		if d < r and not _nodes.has(i) and not _busy.has(i):
			want.append([d, i])
		elif d > r + 400.0 and _nodes.has(i):
			_nodes[i].queue_free()
			_nodes.erase(i)
			_bodies.erase(i)
		if _nodes.has(i) and _bodies.has(i):
			var near: bool = d < 190.0
			if near != (_bodies[i].process_mode == Node.PROCESS_MODE_INHERIT):
				_bodies[i].process_mode = Node.PROCESS_MODE_INHERIT if near else Node.PROCESS_MODE_DISABLED
	_spill(m)
	want.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for e: Array in want:
		if _busy.size() >= 3:
			break
		_busy[e[1]] = WorkerThreadPool.add_task(_build.bind(e[1]), false, "vegas stop")

func _build(i: int) -> void:
	var s: Dictionary = sites[i]
	var kind: String = s.kind
	var out := {"meshes": [], "solids": [], "faces": PackedVector3Array()}
	if kind.begins_with("part:"):
		if _parts:
			for lod in 3:
				out.meshes.append(VegasLandmarks.build(kind.substr(5), lod))
			out.faces = VegasLandmarks.collision(kind.substr(5))
	else:
		for lod in 3:
			var d: Dictionary = VegasPieces.build(kind, s.region, int(s.seed), lod, s.w, s.get("h", 0.0)) if kind in VegasPieces.KINDS else RoadsideKit.build(kind, s.region, int(s.seed), lod)
			out.meshes.append(RoadsideKit.to_mesh(d))
			if lod == 0:
				out.solids = d.solids
	_lock.lock()
	_done.append([i, out])
	_lock.unlock()

func _attach(i: int, out: Dictionary) -> void:
	var s: Dictionary = sites[i]
	var kind: String = s.kind
	var root := Node3D.new()
	if out.meshes.is_empty():
		pass
	elif kind.begins_with("part:"):
		var at := VegasLandmarks.lod_distances(kind.substr(5))
		for lod in 3:
			var mi := MeshInstance3D.new()
			mi.mesh = VegasLandmarks.mesh(kind.substr(5), lod, out.meshes[lod])
			mi.visibility_range_begin = 0.0 if lod == 0 else at[lod - 1]
			mi.visibility_range_end = 0.0 if lod == 2 else at[lod]
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lod == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(mi)
	else:
		var meshes: Array[ArrayMesh] = []
		meshes.assign(out.meshes)
		root = RoadsideKit.assemble(meshes)
		if kind == "stateline":
			for lod in 3:
				root.get_child(lod).visibility_range_begin = [0.0, 380.0, 1500.0][lod]
				root.get_child(lod).visibility_range_end = [380.0, 1500.0, 0.0][lod]
	root.position = Vector3(s.x - Game.origin_x, s.y, s.z - Game.origin_z) - position
	root.basis = pose(s)
	add_child(root)
	_nodes[i] = root
	if out.solids.is_empty() and out.faces.is_empty():
		return
	var body := StaticBody3D.new()
	for q: AABB in out.solids:
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = q.size
		cs.shape = bx
		cs.position = q.get_center()
		body.add_child(cs)
	if not out.faces.is_empty():
		var cs := CollisionShape3D.new()
		var sh := ConcavePolygonShape3D.new()
		sh.backface_collision = true
		sh.set_faces(out.faces)
		cs.shape = sh
		body.add_child(cs)
	body.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(body)
	_bodies[i] = body

## Fremont Street is lit by its own fronts: the nearest canopies throw real light on the road.
func _spill(m: Vector2) -> void:
	var night := Game.night_amount()
	var near := []
	if night > 0.02:
		for i: int in _nodes:
			var s: Dictionary = sites[i]
			if s.kind == "front" or s.kind.begins_with("part:f_"):
				near.append([Vector2(s.x, s.z).distance_to(m), i])
		near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for k in MAX_LIGHTS:
		var on: bool = k < near.size() and near[k][0] < 95.0
		_lights[k].visible = on
		if on:
			var s: Dictionary = sites[near[k][1]]
			_lights[k].position = _nodes[near[k][1]].transform * Vector3(0, 5.0, 9.0)
			_lights[k].light_color = [Color(1.0, 0.72, 0.42), Color(1.0, 0.45, 0.55), Color(1.0, 0.80, 0.55), Color(0.70, 0.75, 1.0)][int(s.seed) % 4]
			_lights[k].light_energy = 2.6 * night * smoothstep(95.0, 60.0, near[k][0])
