extends DriveWorld
## Streams a real city baked by tools/mapdata/build_city.py. Subclasses set `data_dir` (and may override `_extras`).
## Blob keys: g road/ground/street lights, d facades and small props, l and s low-detail buildings (256 m, 1024 m),
## c collision cells (128 m), k landmarks, far = coarse land.
##
## Subclasses use these, so keep their names and signatures: _init (data_dir, radii, start_place), _extras, _process, _scan,
## _build(key) (worker thread; appends [key, data] to _done under _lock), _attach(key, data), _multi, _instances, _lights_step,
## place_lane, pose_of, _pose, ground_y, add_model, add_group, shift_origin, is_ready_to_drive, _live, _lamps, kit, meta, lanes, pack.
## A world that streams collision of its own should override ensure_ground(pos): call super, then load its ground there at once.
const Pack := preload("res://src/worlds/real_city/city_pack.gd")
const Kit := preload("res://src/worlds/real_city/city_kit.gd")
const Lanes := preload("res://src/worlds/real_city/city_lanes.gd")
const StreetKit := preload("res://src/props/street_dressing.gd")
const MapStore := preload("res://src/core/map_store.gd")
const GROUND := ["road", "sidewalk", "terrain", "concrete"]
const DETAIL := ["facade", "signs", "paint", "neon_a", "neon_b", "neon_c", "neon_d"]
## Species by street and their usual height. Other cities keep the ones in city_kit.gd.
const STREET_TREES := {
	"tokyo": [["zelkova", "ginkgo", "zelkova", "cherry"], 9.0], "charlotte": [["willow_oak", "maple", "willow_oak"], 10.0], "dubai": [["date_palm"], 8.0],
	"miami": [["live_oak", "ficus", "sabal"], 7.0], "vegas": [["mesquite", "date_palm"], 6.0], "valley": [["ficus", "jacaranda", "live_oak"], 8.0],
	"sf": [["plane", "ficus", "eucalyptus"], 8.0], "london": [["plane", "willow_oak", "plane"], 11.0]}
const PROPS := {"lamp": 820.0, "screen": 2000.0, "signal": 340.0, "tree": 1450.0, "tank": 850.0}
const SOLID_RADIUS := 170.0
const LIGHTS := 24
const MAX_KNOCKED := 8
const KNOCKED_LIFE := 7.0
const SPARK_LIFE := 0.35
const SPARK_COUNT := 14
## Signals and stop signs: a RoadControls node (src/roadsigns/road_controls.gd) is attached in _ready when it exists.
## It loads the data of the city named by the data folder. Lane ids are the index in lanes.bin and never change at run time; every lane ends at its
## junction's stop line. get_controls() passes calls through. The baked signal props hide while it is attached.
const CONTROLS := "res://src/roadsigns/road_controls.gd"

static var _base_meshes := {}      ## Shared lamp/signal_head/tank/quad across real cities.
static var _signs_cache := {}      ## data_dir -> sign ShaderMaterial (avoids re-decoding signs.dat).
static var _city_static := {}      ## data_dir -> {meta, hg, h} (read-only city tables).
static var _spark_mesh: QuadMesh
static var _bollard_mesh: ArrayMesh

var data_dir := ""
var detail_radius := 560.0
var ground_radius := 1350.0
var lod_radius := 2600.0
var start_place := ""

var meta := {}
var pack: Pack
var kit: Kit
var lanes: Lanes
var _live := {}                    ## key -> Node3D
var _busy := {}                    ## key -> true while a worker builds it
var _done: Array = []              ## [key, data] finished by workers
var _lock := Mutex.new()
var _queue: Array = []             ## [distance, key], nearest first
var _scan_at := Vector2(INF, INF)
var _water: MeshInstance3D
var _lamps := {}                   ## tile key -> PackedVector4Array (map x, y, z, kind)
var _lamp_bases := {}              ## g-tile key -> Array of [map_x, y, map_z, mm_idx, knocked, light_v4, basis]
var _lamp_mm := {}                 ## g-tile key -> MultiMeshInstance3D for kit.lamp
var _lamp_buf := {}                ## g-tile key -> PackedFloat32Array mutable copy of mm_lamp buffer
var _knocked_poles: Array = []     ## Active tumbling poles: {body, age, sparks, spark_age, spark_vel}
var _bollard_bases := {}           ## g-tile key -> Array of [map_x, y, map_z, mm_idx, knocked, basis]
var _bollard_mm := {}              ## g-tile key -> MultiMeshInstance3D for roadside curb bollards
var _bollard_buf := {}             ## g-tile key -> PackedFloat32Array mutable copy of bollard buffer
var _knocked_bollards: Array = []  ## Active tumbling bollards: {body, age, sparks, spark_age, spark_vel}
var _lights: Array[OmniLight3D] = []
var _light_of := {}                ## Vector4 lamp -> light
var _light_clock := 0.0
var _wet_time := 0.0
var _model_clock := 0.0
var _near_pending := false          ## A hand-made model close by has no mesh yet.
var _spawn := Transform3D.IDENTITY
var _ready_ok := false
var _scene_ready := false
var _quitting := false
var _controls: Node = null
var _models: Array = []            ## Hand-made models: {id, node, build, mats, near, mid, map, lod, busy}
var _h := PackedFloat32Array()     ## Terrain grid
var _hg := {}

func _ready() -> void:
	data_dir = MapStore.resolve_dir(data_dir)
	var cached: Dictionary = _city_static.get(data_dir, {})
	if cached.is_empty():
		meta = JSON.parse_string(FileAccess.get_file_as_string(data_dir + "/meta.json"))
		_hg = JSON.parse_string(FileAccess.get_file_as_string(data_dir + "/height.json"))
		_h = FileAccess.get_file_as_bytes(data_dir + "/height.bin").to_float32_array()
		_city_static[data_dir] = {"meta": meta, "hg": _hg, "h": _h}
	else:
		meta = cached.meta
		_hg = cached.hg
		_h = cached.h
	pack = Pack.new(data_dir + "/tiles")
	var signs_path := "" if _signs_cache.has(data_dir) else (data_dir + "/signs.dat")
	kit = Kit.new(signs_path)
	if _signs_cache.has(data_dir):
		kit.mats["signs"] = _signs_cache[data_dir]
	else:
		_signs_cache[data_dir] = kit.mats["signs"]
	if _base_meshes.is_empty():
		_base_meshes = {"lamp": kit.lamp, "signal_head": kit.signal_head, "tank": kit.tank, "quad": kit.quad}
	else:
		kit.lamp = _base_meshes.lamp
		kit.signal_head = _base_meshes.signal_head
		kit.tank = _base_meshes.tank
		kit.quad = _base_meshes.quad
	var street: Array = STREET_TREES.get(data_dir.get_file(), [])
	if not street.is_empty():
		kit.trees = street[0]
		kit.tree_height = street[1]
	lanes = Lanes.new(Pack.new(data_dir + "/lanes").read("lanes"))
	var place := start_place if start_place != "" else str(meta.spawn)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--place="):
			place = a.trim_prefix("--place=")
	if not meta.places.has(place):
		push_warning("Unknown place '%s'. Known: %s" % [place, ", ".join(meta.places.keys())])
		place = str(meta.spawn)
	var at := place_lane(place)
	# The scene starts centred on the spawn, so positions near the car stay exact.
	Game.origin_x = roundf(at.pos.x)
	Game.origin_z = roundf(at.pos.z)
	_spawn = _pose(at)
	_water = MeshInstance3D.new()
	var pl := PlaneMesh.new()
	pl.size = Vector2(26000, 26000)
	pl.subdivide_depth = 60
	pl.subdivide_width = 60
	pl.material = CityMaterials.water()
	_water.mesh = pl
	_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_water)
	for i in LIGHTS:
		var l := OmniLight3D.new()
		l.omni_range = 32.0
		l.omni_attenuation = 0.9
		l.light_energy = 0.0
		l.shadow_enabled = false
		l.visible = false
		add_child(l)
		_lights.append(l)
	var controls: Script = load(CONTROLS) if ResourceLoader.exists(CONTROLS) else null
	if controls and controls.can_instantiate():
		_controls = controls.new()
		_controls.load(data_dir.get_file())
		add_child(_controls)
	_extras()
	_scan(at.pos.x, at.pos.z)

## Lane point of a named place (meta.json), facing its heading.
func place_lane(place: String) -> Dictionary:
	var p: Array = meta.places[place]
	var h := deg_to_rad(float(p[2]))
	return lanes.nearest(p[0], 45.0 if place.contains("bridge") else ground_y(p[0], p[1]), p[1], Vector2(sin(h), -cos(h)))

## Scene pose of a named place, for tests and menus. The ground there may still be loading: see is_loaded.
func pose_of(place: String) -> Transform3D:
	var pose := _pose(place_lane(place))
	ensure_ground(pose.origin)
	return pose

func is_loaded() -> bool:
	return _busy.is_empty() and _queue.is_empty() and _done.is_empty() and not _near_pending

## Hook for city-specific nodes.
func _extras() -> void:
	pass

## Terrain height at a map position.
func ground_y(x: float, z: float) -> float:
	var u := clampf((x - _hg.x) / _hg.step, 0.0, _hg.nx - 1.001)
	var v := clampf((z - _hg.z) / _hg.step, 0.0, _hg.nz - 1.001)
	var i := int(v) * int(_hg.nx) + int(u)
	var f := u - int(u)
	return lerpf(lerpf(_h[i], _h[i + 1], f), lerpf(_h[i + int(_hg.nx)], _h[i + int(_hg.nx) + 1], f), v - int(v))

## A hand-made model. build(lod) -> {material key: surface arrays} runs on a worker; lods 0, 1, 2 switch at `near` and `mid`
## metres. Add its footprint to the config's replaced buildings so nothing generated stands there.
func add_model(id: String, map: Transform3D, build: Callable, model_mats: Dictionary, near := 620.0, mid := 2400.0) -> void:
	var n := MeshInstance3D.new()
	n.position = Vector3(map.origin.x - Game.origin_x, map.origin.y, map.origin.z - Game.origin_z)
	n.basis = map.basis
	n.visibility_range_end = 0.0
	add_child(n)
	_models.append({"id": id, "node": n, "build": build, "mats": model_mats, "near": near, "mid": mid, "map": map.origin, "lod": -1, "busy": false})

## Many copies of one part, close enough together to be one draw. Uses lod 1 and hides past 2.0 km.
func add_group(places: Array, build: Callable, model_mats: Dictionary, share: String) -> void:
	var c := Vector3.ZERO
	for t: Transform3D in places:
		c += t.origin / places.size()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = ArrayMesh.new()
	mm.instance_count = places.size()
	for i in places.size():
		var t: Transform3D = places[i]
		t.origin -= c
		mm.set_instance_transform(i, t)
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.position = Vector3(c.x - Game.origin_x, c.y, c.z - Game.origin_z)
	n.visibility_range_end = 2000.0
	add_child(n)
	_models.append({"id": share, "node": n, "build": build, "mats": model_mats, "near": 0.0, "mid": INF, "map": c, "lod": -1, "busy": false, "share": share})

var _shared := {}                  ## share key -> ArrayMesh
func _models_step(mx: float, mz: float) -> void:
	var running := 0
	for m: Dictionary in _models:
		running += 1 if m.busy else 0
	# Nearest first, so a jump shows the bridge you stand on before anything else.
	for m: Dictionary in _models:
		m.d = Vector2(m.map.x - mx, m.map.z - mz).length()
	_models.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.d < b.d)
	_near_pending = false
	for m: Dictionary in _models:
		var d: float = m.d
		_near_pending = _near_pending or (m.lod < 0 and d < 1300.0)
		var near_r: float = m.near
		var mid_r: float = m.mid if m.has("share") else maxf(m.mid, 2400.0)
		var lod: int = 0 if d < near_r else (1 if d < mid_r else 2)
		if m.has("share") and (m.lod >= 0 or d > 2600.0):
			continue
		# One build at a time: the model scripts share static scratch data. Hysteresis stops flicker.
		if m.busy or lod == m.lod or (m.lod >= 0 and lod > m.lod and d < (near_r if m.lod == 0 else mid_r) * 1.15):
			continue
		if m.has("share") and _shared.has(m.share):
			if _shared[m.share] != null:
				m.lod = lod
				m.node.multimesh.mesh = _shared[m.share]
			continue
		if running >= 1 or (not _scene_ready and d > 1500.0):
			continue
		running += 1
		m.busy = true
		if m.has("share"):
			_shared[m.share] = null
		m.task = WorkerThreadPool.add_task(_build_model.bind(m, lod))

func _build_model(m: Dictionary, lod: int) -> void:
	var a: Dictionary = {} if _quitting else m.build.call(lod)
	var am := ArrayMesh.new()
	for k: String in a:
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a[k])
		am.surface_set_material(am.get_surface_count() - 1, m.mats[k])
	_model_done.call_deferred(m, lod, am)

func _model_done(m: Dictionary, lod: int, am: ArrayMesh) -> void:
	WorkerThreadPool.wait_for_task_completion(m.task)
	m.busy = false
	m.lod = lod
	if m.has("share"):
		_shared[m.share] = am
		m.node.multimesh.mesh = am
	else:
		m.node.mesh = am

func get_controls(near: Vector3, radius: float) -> Array[RoadControl]:
	return _controls.get_controls(near, radius) if _controls else ([] as Array[RoadControl])

func _pose(at: Dictionary) -> Transform3D:
	var d: Vector3 = at.dir
	return Transform3D(Basis.looking_at(d, Vector3.UP), Vector3(at.pos.x - Game.origin_x, at.pos.y + 0.05, at.pos.z - Game.origin_z))

func get_spawn() -> Transform3D:
	return _spawn

func get_reset(near: Vector3) -> Transform3D:
	var f := Vector2.ZERO
	if Game.car:
		var b := -Game.car.global_basis.z
		f = Vector2(b.x, b.z).normalized()
	var at := lanes.nearest(near.x + Game.origin_x, near.y, near.z + Game.origin_z, f)
	if at.is_empty():
		at = lanes.nearest(near.x + Game.origin_x, near.y, near.z + Game.origin_z)
	var pose := _spawn if at.is_empty() else _pose(at)
	ensure_ground(pose.origin)
	return pose

func get_lanes(near: Vector3, radius: float) -> Array[Lane]:
	return lanes.fetch(near, radius, Game.origin_x, Game.origin_z)

func is_ready_to_drive() -> bool:
	if not _ready_ok:
		ensure_ground(_spawn.origin)
		var x := _spawn.origin.x + Game.origin_x
		var z := _spawn.origin.z + Game.origin_z
		_ready_ok = true
		for d: Vector2 in [Vector2.ZERO, Vector2(40, 0), Vector2(-40, 0), Vector2(0, 40), Vector2(0, -40)]:
			var c := "c%d,%d" % [floori((x + d.x) / 128.0), floori((z + d.y) / 128.0)]
			var g := "g%d,%d" % [floori((x + d.x) / 256.0), floori((z + d.y) / 256.0)]
			if (pack.has(c) and not _live.has(c)) or (pack.has(g) and not _live.has(g)):
				_ready_ok = false
	return _ready_ok

## True once the immediate roads, facades (260 m) and nearby hand-made models (450 m) around spawn are attached.
func is_scene_ready() -> bool:
	if _scene_ready:
		return true
	if not is_ready_to_drive():
		return false
	var x := _spawn.origin.x + Game.origin_x
	var z := _spawn.origin.z + Game.origin_z
	var tx0 := floori((x - 260.0) / 256.0)
	var tx1 := floori((x + 260.0) / 256.0)
	var tz0 := floori((z - 260.0) / 256.0)
	var tz1 := floori((z + 260.0) / 256.0)
	for tx in range(tx0, tx1 + 1):
		for tz in range(tz0, tz1 + 1):
			if _rect_dist(x, z, tx, tz, 256.0) > 260.0:
				continue
			var g := "g%d,%d" % [tx, tz]
			if pack.has(g) and not _live.has(g):
				return false
			var d := "d%d,%d" % [tx, tz]
			if pack.has(d) and not _live.has(d):
				return false
	for m: Dictionary in _models:
		if m.lod < 0 and Vector2(m.map.x - x, m.map.z - z).length() < 450.0:
			return false
	_scene_ready = true
	return true

func shift_origin(offset: Vector3) -> void:
	lanes.shift(offset)
	_spawn.origin += offset

func _exit_tree() -> void:
	_quitting = true
	for m: Dictionary in _models:
		if m.busy:
			WorkerThreadPool.wait_for_task_completion(m.task)
	while not _busy.is_empty():
		_collect()
		OS.delay_msec(2)
	for key: String in _solid_busy:
		WorkerThreadPool.wait_for_task_completion(_solid_busy[key])
	for e: Array in _done:
		for t: Node3D in e[1].get("plants", []):
			t.free()
	_done.clear()
	for k: Dictionary in _knocked_poles:
		if is_instance_valid(k.body):
			k.body.queue_free()
		if is_instance_valid(k.sparks):
			k.sparks.queue_free()
	_knocked_poles.clear()
	for k: Dictionary in _knocked_bollards:
		if is_instance_valid(k.body):
			k.body.queue_free()
		if is_instance_valid(k.sparks):
			k.sparks.queue_free()
	_knocked_bollards.clear()
	_lamp_bases.clear()
	_lamp_mm.clear()
	_lamp_buf.clear()
	_bollard_bases.clear()
	_bollard_mm.clear()
	_bollard_buf.clear()

# ------------------------------------------------------------- streaming
func _process(dt: float) -> void:
	_frame = lerpf(_frame, dt, 0.2)
	var p := Game.car.global_position if Game.car else _spawn.origin
	var mx := p.x + Game.origin_x
	var mz := p.z + Game.origin_z
	if Vector2(mx, mz).distance_to(_scan_at) > 24.0:
		_scan(mx, mz)
	_model_clock -= dt
	if _model_clock <= 0.0:
		_model_clock = 0.0 if not _scene_ready else (0.05 if _near_pending else 0.3)
		_models_step(mx, mz)
	_collect()
	var budget := Time.get_ticks_usec() + (1500 if _scene_ready else 30000)
	while not _done.is_empty():
		_lock.lock()
		var e: Array = _done.pop_front()
		_lock.unlock()
		_attach(e[0], e[1])
		if Time.get_ticks_usec() > budget:
			break
	if not _scene_ready:
		is_scene_ready()
	var max_jobs := 5 if _scene_ready else 8
	while _busy.size() < max_jobs and not _queue.is_empty():
		_start(_queue.pop_front()[1])
	_lights_step(dt, p)
	_knocked_step(dt)
	if Game.car and p.y < -0.55:
		_wet_time += minf(dt, 0.05)
		if _wet_time > 0.25 and get_parent().has_method("reset_car"):
			_wet_time = 0.0
			get_parent().reset_car()
	else:
		_wet_time = 0.0
	_water.position = Vector3(snappedf(p.x, 200.0), 0.0, snappedf(p.z, 200.0))

func _rect_dist(x: float, z: float, tx: int, tz: int, size: float) -> float:
	var dx := maxf(maxf(tx * size - x, x - (tx + 1) * size), 0.0)
	var dz := maxf(maxf(tz * size - z, z - (tz + 1) * size), 0.0)
	return sqrt(dx * dx + dz * dz)

func _scan(x: float, z: float) -> void:
	_scan_at = Vector2(x, z)
	var want := {}
	var v := Game.car.linear_velocity if Game.car else Vector3.ZERO
	var boot := not _scene_ready
	# Look ahead along the motion. Collision (key c) has its own loader: see _solid_step.
	for spec: Array in [["g", 256.0, ground_radius, 60.0, 1.0], ["d", 256.0, detail_radius, 120.0, 1.0], ["l", 256.0, lod_radius, 500.0, 0.0]]:
		var s: float = spec[1]
		var r: float = spec[2]
		var ax: float = x + v.x * spec[4]
		var az: float = z + v.z * spec[4]
		for tx in range(floori((ax - r) / s), floori((ax + r) / s) + 1):
			for tz in range(floori((az - r) / s), floori((az + r) / s) + 1):
				var d := _rect_dist(ax, az, tx, tz, s)
				var key := "%s%d,%d" % [spec[0], tx, tz]
				if d < r and pack.has(key):
					if boot and spec[0] in ["g", "d"] and d <= 260.0:
						want[key] = d * 0.4 + (0.0 if spec[0] == "g" else 25.0)
					else:
						want[key] = d + spec[3] + (350.0 if boot else 0.0)
	if not _live.has("far") and not _busy.has("far"):
		want["far"] = 500.0 if boot else 100.0
	for key: String in pack.index:
		if key[0] == "s" or key[0] == "k":
			if not _live.has(key):
				var c := key.substr(1).split(",")
				want[key] = (550.0 if boot else 200.0) + 0.4 * _rect_dist(x, z, int(c[0]), int(c[1]), 1024.0)
	_queue.clear()
	for key: String in want:
		if not _live.has(key) and not _busy.has(key):
			_queue.append([want[key], key])
	_queue.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for key: String in _live.keys():
		if want.has(key) or key[0] in ["s", "k", "f", "c"]:
			continue
		var c := key.substr(1).split(",")
		var size := 256.0
		var lim: float = {"g": ground_radius + 200.0, "d": detail_radius + 160.0, "l": lod_radius + 300.0}[key[0]]
		if _rect_dist(x, z, int(c[0]), int(c[1]), size) > lim:
			_live[key].queue_free()
			_live.erase(key)
			_lamps.erase(key)
			_lamp_bases.erase(key)
			_lamp_mm.erase(key)
			_lamp_buf.erase(key)
			_bollard_bases.erase(key)
			_bollard_mm.erase(key)
			_bollard_buf.erase(key)
	_refresh_lods()

# ------------------------------------------------------------- collision
## Ground comes before anything visual. Cells around the car and along its path load on their own high-priority tasks and are
## attached at once. A cell the car is about to touch loads on the spot, so a slow frame can never leave a hole.
var _solid_busy := {}              ## key -> task
var _solid_done := []
var _solid_clock := 0.0
var _frame := 0.02                 ## Smoothed frame time, s.
var solid_async := true            ## Tests turn this off to drive on the last-moment loader alone.
var solid_forced := 0              ## Cells that had to load on the main thread while driving. For tests.

func _physics_process(dt: float) -> void:
	if Game.car == null or Game.world != self:
		return
	var p := Game.car.global_position
	var v := Game.car.linear_velocity
	var at := Vector2(p.x + Game.origin_x, p.z + Game.origin_z)
	var vel := Vector2(v.x, v.z)
	if v.length_squared() > 4.0:
		_check_lamp_hits(at.x, p.y, at.y)
		_check_bollard_hits(at.x, p.y, at.y)
	_solid_attach()
	# Until the next rendered frame plus a margin this must exist.
	for key: String in _cells_along(at, vel * (0.12 + _frame * 2.0), 12.0):
		if not _live.has(key):
			_solid_now(key)
			solid_forced += 1 if _ready_ok else 0
	_solid_clock -= dt
	if _solid_clock > 0.0 or not solid_async:
		return
	_solid_clock = 0.1
	var ahead := _cells_along(at, vel * (2.5 + _frame * 10.0), SOLID_RADIUS * 0.6)
	ahead.merge(_cells_along(at, Vector2.ZERO, SOLID_RADIUS))
	for key: String in ahead:
		if not _live.has(key) and not _solid_busy.has(key):
			_solid_busy[key] = WorkerThreadPool.add_task(_solid_read.bind(key), true)
	for key: String in _live.keys():
		if key[0] == "c" and not ahead.has(key):
			var c := key.substr(1).split(",")
			if _rect_dist(at.x, at.y, int(c[0]), int(c[1]), 128.0) > SOLID_RADIUS + 130.0:
				_live[key].queue_free()
				_live.erase(key)

## Collision cells that exist within `radius` of the segment from `at` to `at + path`.
func _cells_along(at: Vector2, path: Vector2, radius: float) -> Dictionary:
	var out := {}
	var n := ceili(path.length() / 60.0)
	for i in n + 1:
		var q := at + path * (float(i) / maxi(n, 1))
		for cx in range(floori((q.x - radius) / 128.0), floori((q.x + radius) / 128.0) + 1):
			for cz in range(floori((q.y - radius) / 128.0), floori((q.y + radius) / 128.0) + 1):
				var key := "c%d,%d" % [cx, cz]
				if pack.has(key):
					out[key] = true
	return out

func _solid_read(key: String) -> void:
	var d := {} if _quitting else pack.read(key)
	var f: PackedVector3Array = d.f.to_vector3_array() if d.has("f") else PackedVector3Array()
	_lock.lock()
	_solid_done.append([key, f])
	_lock.unlock()

func _solid_attach() -> void:
	_lock.lock()
	var list := _solid_done
	_solid_done = []
	_lock.unlock()
	for e: Array in list:
		if _solid_busy.has(e[0]):
			WorkerThreadPool.wait_for_task_completion(_solid_busy[e[0]])
			_solid_busy.erase(e[0])
		if not _live.has(e[0]):
			_attach(e[0], {"faces": e[1]})

func _solid_now(key: String) -> void:
	var d := pack.read(key)
	if d.has("f"):
		_attach(key, {"faces": d.f.to_vector3_array()})

## Makes sure there is ground around a scene position before a car is put there.
func ensure_ground(pos: Vector3) -> void:
	for key: String in _cells_along(Vector2(pos.x + Game.origin_x, pos.z + Game.origin_z), Vector2.ZERO, 40.0):
		if not _live.has(key):
			_solid_now(key)

func _start(key: String) -> void:
	if _live.has(key) or _busy.has(key):
		return
	_busy[key] = WorkerThreadPool.add_task(_build.bind(key), key[0] == "g")

func _collect() -> void:
	for key: String in _busy.keys():
		if WorkerThreadPool.is_task_completed(_busy[key]):
			WorkerThreadPool.wait_for_task_completion(_busy[key])
			_busy.erase(key)

## Worker thread: reads the blob and builds meshes. Nodes, shapes and multimeshes are made on the main thread in _attach.
func _build(key: String) -> void:
	var out := {}
	if not _quitting:
		var data := pack.read(key)
		match key[0]:
			"g":
				out.meshes = [[Pack.mesh(data, GROUND, kit.mats), true]]
			"d":
				out.meshes = [[Pack.mesh(data, ["facade"], kit.mats), true], [Pack.mesh(data, DETAIL.slice(1), kit.mats), false]]
			"l", "s":
				out.meshes = [[Pack.mesh(data, ["lod"], kit.mats), key[0] == "l"]]
			"k":
				var names := []
				for n: String in data:
					if n.ends_with(".v"):
						names.append(n.trim_suffix(".v"))
				out.meshes = [[Pack.mesh(data, names, kit.mats), true]]
			_:
				out.meshes = [[Pack.mesh(data, ["terrain"], kit.mats), false]]
		for n: String in data:
			if n.begins_with("mm_"):
				out[n] = data[n].to_float32_array()
		_plant(out)
	_lock.lock()
	_done.append([key, out])
	_lock.unlock()

## Any thread: turns a tile's tree list into plants. Worlds with their own _build should call it there, not leave it to _multi.
func _plant(out: Dictionary) -> void:
	if out.has("mm_tree") and kit.tree == null:
		out.plants = Plants.place_mixed(kit.trees, out.mm_tree, kit.tree_height, {"view": PROPS.tree})
		out.erase("mm_tree")

func _node(data: Dictionary) -> Node3D:
	if data.has("faces"):
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(data.faces)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		var body := StaticBody3D.new()
		body.add_child(cs)
		return body
	var node := Node3D.new()
	for e: Array in data.get("meshes", []):
		if e[0].get_surface_count() == 0:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = e[0]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if e[1] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(mi)
	_plant(data)
	_multi(node, data)
	for t: Node3D in data.get("plants", []):
		node.add_child(t)
	return node

func _multi(node: Node3D, data: Dictionary) -> void:
	for kind: String in PROPS:
		if not data.has("mm_" + kind) or (kind == "signal" and _controls):
			continue
		var buf: PackedFloat32Array = data["mm_" + kind]
		var custom := kind != "screen" and kind != "tank"
		var mesh: Mesh = {"lamp": kit.lamp, "screen": kit.quad, "signal": kit.signal_head, "tree": kit.tree, "tank": kit.tank}[kind]
		if kind == "tree":
			_instances(node, kit.tree_far, buf, custom, 170.0, PROPS.tree)
			_instances(node, mesh, buf, custom, 0.0, 170.0)
		else:
			_instances(node, mesh, buf, custom, 0.0, PROPS[kind])

func _instances(node: Node3D, mesh: Mesh, buf: PackedFloat32Array, custom: bool, near: float, far: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = custom
	mm.mesh = mesh
	mm.instance_count = buf.size() / (16 if custom else 12)
	mm.buffer = buf
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	# Ranges measure to the tile centre, so pad by its half diagonal.
	mi.visibility_range_begin = near + 128.0 if near > 0.0 else 0.0
	mi.visibility_range_end = far + 128.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if near == 0.0 and mesh != kit.quad else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mi)

func _attach(key: String, data: Dictionary) -> void:
	var node := _node(data)
	var size := 1024.0 if key[0] == "s" or key[0] == "k" else (128.0 if key[0] == "c" else 256.0)
	var ox := 0.0
	var oz := 0.0
	if key != "far":
		var c := key.substr(1).split(",")
		ox = int(c[0]) * size
		oz = int(c[1]) * size
	node.position = Vector3(ox - Game.origin_x, 0, oz - Game.origin_z)
	add_child(node)
	_live[key] = node
	if key[0] == "g" and data.has("mm_lamp"):
		var buf: PackedFloat32Array = data.mm_lamp
		var l := PackedVector4Array()
		var bases: Array = []
		for i in range(0, buf.size(), 16):
			var bx := buf[i + 3] + ox
			var by := buf[i + 7]
			var bz := buf[i + 11] + oz
			# The head hangs 2.4 m along local -Z.
			var lv := Vector4(bx - buf[i + 2] * 2.4, by + 8.0, bz - buf[i + 10] * 2.4, buf[i + 12])
			var basis := Basis(
				Vector3(buf[i + 0], buf[i + 4], buf[i + 8]),
				Vector3(buf[i + 1], buf[i + 5], buf[i + 9]),
				Vector3(buf[i + 2], buf[i + 6], buf[i + 10])
			)
			l.append(lv)
			bases.append([bx, by, bz, i >> 4, false, lv, basis])
		_lamps[key] = l
		if not bases.is_empty():
			_lamp_bases[key] = bases
			_lamp_buf[key] = buf.duplicate()
			for child in node.get_children():
				if child is MultiMeshInstance3D and child.multimesh != null and child.multimesh.mesh == kit.lamp:
					_lamp_mm[key] = child
					break
			_attach_bollards(key, node, ox, oz, bases)
			_attach_street_kit(key, node, ox, oz, bases)
	if key[0] in ["d", "l", "s"]:
		_refresh_lods()

## One level of detail per place: facades hide the 256 m boxes, which hide the 1024 m block once complete.
func _refresh_lods() -> void:
	for key: String in _live:
		if key[0] == "l":
			_live[key].visible = not _live.has("d" + key.substr(1)) and _live.has("l" + key.substr(1))
	for key: String in _live:
		if key[0] != "s":
			continue
		var c := key.substr(1).split(",")
		var full := true
		var any := false
		for i in 16:
			var t := "%d,%d" % [int(c[0]) * 4 + i % 4, int(c[1]) * 4 + i / 4]
			if not pack.has("l" + t):
				continue
			any = true
			if not _live.has("l" + t):
				full = false
				break
		_live[key].visible = not (full and any)
		if not full:                # the block still shows, so its loaded boxes must not
			for i in 16:
				var t := "l%d,%d" % [int(c[0]) * 4 + i % 4, int(c[1]) * 4 + i / 4]
				if _live.has(t):
					_live[t].visible = false

# ------------------------------------------------------------- street lights near the car
func _lights_step(dt: float, p: Vector3) -> void:
	var night := Game.night_amount()
	_light_clock -= dt
	if _light_clock <= 0.0:
		_light_clock = 0.25
		var best: Array = []
		if night > 0.02:
			var f := p + (Game.car.linear_velocity * 0.8 if Game.car else Vector3.ZERO)
			var mx := f.x + Game.origin_x
			var mz := f.z + Game.origin_z
			for key: String in _lamps:
				var c := key.substr(1).split(",")
				if _rect_dist(mx, mz, int(c[0]), int(c[1]), 256.0) > 130.0:
					continue
				for l: Vector4 in _lamps[key]:
					var d := Vector2(l.x - mx, l.z - mz).length() + absf(l.y - 8.0 - f.y) * 2.0
					if d < 130.0:
						best.append([d, l])
			best.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
			best.resize(mini(best.size(), LIGHTS))
		var keep := {}
		for b: Array in best:
			keep[b[1]] = true
		for l: Vector4 in _light_of.keys():
			if not keep.has(l):
				_light_of[l].visible = false
				_light_of.erase(l)
		var free: Array = _lights.filter(func(q: OmniLight3D) -> bool: return not q.visible)
		for l: Vector4 in keep:
			if _light_of.has(l) or free.is_empty():
				continue
			var q: OmniLight3D = free.pop_back()
			q.position = Vector3(l.x - Game.origin_x, l.y - 0.4, l.z - Game.origin_z)
			q.light_color = Color(1.0, 0.56, 0.2) if l.w < 0.5 else Color(0.62, 1.0, 0.9)
			q.light_energy = 0.0
			q.visible = true
			_light_of[l] = q
	for l: Vector4 in _light_of:
		var q: OmniLight3D = _light_of[l]
		q.light_energy = move_toward(q.light_energy, (8.5 if l.w < 0.5 else 6.0) * night, dt * 14.0)

# ------------------------------------------------------------- knockable streetlamp poles
func _check_lamp_hits(mx: float, my: float, mz: float) -> void:
	var tx0 := floori((mx - 20.0) / 256.0)
	var tx1 := floori((mx + 20.0) / 256.0)
	var tz0 := floori((mz - 20.0) / 256.0)
	var tz1 := floori((mz + 20.0) / 256.0)
	for tx in range(tx0, tx1 + 1):
		for tz in range(tz0, tz1 + 1):
			var key := "g%d,%d" % [tx, tz]
			var bases: Array = _lamp_bases.get(key, [])
			if bases.is_empty():
				continue
			for rec: Array in bases:
				if rec[4]:
					continue
				var dx: float = rec[0] - mx
				if absf(dx) >= 1.25:
					continue
				var dz: float = rec[2] - mz
				if absf(dz) >= 1.25:
					continue
				if dx * dx + dz * dz < 1.5625 and absf(my - float(rec[1])) < 3.5:
					_knock_lamp(key, rec)

func _knock_lamp(key: String, rec: Array) -> void:
	rec[4] = true
	var idx: int = rec[3]
	var lv: Vector4 = rec[5]
	var basis: Basis = rec[6]
	var mm_node: MultiMeshInstance3D = _lamp_mm.get(key)
	if is_instance_valid(mm_node) and mm_node.multimesh != null and idx < mm_node.multimesh.instance_count:
		if _lamp_buf.has(key):
			var buf: PackedFloat32Array = _lamp_buf[key]
			var off := idx * 16
			if off + 11 < buf.size():
				for j in 12:
					buf[off + j] = 0.0
				buf[off + 7] = -500.0
				_lamp_buf[key] = buf
				mm_node.multimesh.buffer = buf
		mm_node.multimesh.set_instance_transform(idx, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(0.0, -500.0, 0.0)))
	# Extinguish the broken streetlamp in both _lamps and the active light pool.
	if _lamps.has(key):
		var arr: PackedVector4Array = _lamps[key]
		for i in arr.size():
			if arr[i] == lv:
				arr.remove_at(i)
				_lamps[key] = arr
				break
	if _light_of.has(lv):
		var q: OmniLight3D = _light_of[lv]
		q.light_energy = 0.0
		q.visible = false
		_light_of.erase(lv)
	var pole_origin := Vector3(float(rec[0]) - Game.origin_x, float(rec[1]), float(rec[2]) - Game.origin_z)
	var pole_xf := Transform3D(basis, pole_origin + Vector3(0.0, 0.15, 0.0))
	# Cap simultaneous tumbling poles for locked 120 FPS.
	while _knocked_poles.size() >= MAX_KNOCKED:
		_free_knocked(0)
	var body := RigidBody3D.new()
	body.name = "KnockedLamp"
	body.mass = 120.0
	body.collision_layer = 0
	body.collision_mask = 1
	body.linear_damp = 0.25
	body.angular_damp = 0.35
	body.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	body.center_of_mass = Vector3(0.0, 3.6, 0.0)
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.28
	pm.friction = 0.55
	body.physics_material_override = pm
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.18
	cap.height = 8.0
	cs.shape = cap
	cs.position = Vector3(0.0, 4.45, 0.0)
	body.add_child(cs)
	if kit and kit.lamp:
		var mi := MeshInstance3D.new()
		mi.mesh = kit.lamp
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		body.add_child(mi)
	body.transform = pole_xf
	add_child(body)
	var v := Game.car.linear_velocity
	var fwd := Vector3(v.x, 0.0, v.z)
	var spd := fwd.length()
	var dir := fwd / maxf(spd, 0.001)
	var side := Vector3(-dir.z, 0.0, dir.x)
	var rel := pole_xf.origin - Game.car.global_position
	var lat := clampf(rel.dot(side), -1.0, 1.0)
	body.linear_velocity = v * 1.15 + Vector3.UP * (3.8 + clampf(spd * 0.05, 0.0, 2.2)) + side * (lat * 2.0)
	body.angular_velocity = side * clampf(2.6 + spd * 0.14, 2.6, 9.5) + Vector3.UP * (lat * 2.6) + dir * (lat * 1.4)
	# Subtle tactile shave & feedback without punishing flow.
	Game.car.linear_velocity *= 0.96
	var parent := get_parent()
	if parent:
		var audio := parent.get_node_or_null("car_audio")
		if audio and audio.get("_ready_to_play") and audio.has_method("_shot"):
			audio.call("_shot", "bump", clampf(0.14 + spd * 0.008, 0.14, 0.34), randf_range(0.95, 1.18))
		var rumble := parent.get_node_or_null("rumble")
		if rumble and int(rumble.get("_device")) >= 0 and float(rumble.get("strength")) > 0.0:
			var st := float(rumble.get("strength"))
			Input.start_joy_vibration(int(rumble.get("_device")), 0.35 * st, 0.45 * st, 0.12)
	var sparks_pack := _spawn_sparks(pole_xf.origin + Vector3(0.0, 0.45, 0.0), dir, spd)
	_knocked_poles.append({"body": body, "age": 0.0, "sparks": sparks_pack[0], "spark_age": 0.0, "spark_vel": sparks_pack[1]})

func _spawn_sparks(at: Vector3, dir: Vector3, spd: float) -> Array:
	if _spark_mesh == null:
		_spark_mesh = QuadMesh.new()
		_spark_mesh.size = Vector2(0.11, 0.11)
		var sm := StandardMaterial3D.new()
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		sm.albedo_color = Color(4.5, 3.3, 1.4, 1.0)
		sm.cull_mode = BaseMaterial3D.CULL_DISABLED
		_spark_mesh.material = sm
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _spark_mesh
	mm.instance_count = SPARK_COUNT
	var vels := PackedVector3Array()
	for i in SPARK_COUNT:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		var a := randf() * TAU
		var r := randf_range(1.6, 5.2)
		vels.append(dir * (spd * 0.25) + Vector3(cos(a) * r, randf_range(2.2, 6.4), sin(a) * r))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mi)
	return [mi, vels]

func _knocked_step(dt: float) -> void:
	_step_knocked_list(_knocked_poles, dt, KNOCKED_LIFE)
	_step_knocked_list(_knocked_bollards, dt, 6.0)

func _step_knocked_list(list: Array, dt: float, max_life: float) -> void:
	for i in range(list.size() - 1, -1, -1):
		var e: Dictionary = list[i]
		e.age += dt
		if is_instance_valid(e.sparks):
			e.spark_age += dt
			if e.spark_age >= SPARK_LIFE:
				e.sparks.queue_free()
				e.sparks = null
			else:
				var t: float = e.spark_age
				var sc := maxf(1.0 - t / SPARK_LIFE, 0.01)
				var b := Basis.IDENTITY.scaled(Vector3.ONE * sc)
				var mm: MultiMesh = e.sparks.multimesh
				var vels: PackedVector3Array = e.spark_vel
				for j in vels.size():
					var vel := vels[j]
					var pos := vel * t + Vector3(0.0, -7.2 * t * t, 0.0)
					mm.set_instance_transform(j, Transform3D(b, pos))
		if e.age >= max_life:
			_free_from_list(list, i)

func _free_knocked(i: int) -> void:
	_free_from_list(_knocked_poles, i)

func _free_from_list(list: Array, i: int) -> void:
	var e: Dictionary = list[i]
	if is_instance_valid(e.body):
		e.body.queue_free()
	if is_instance_valid(e.sparks):
		e.sparks.queue_free()
	list.remove_at(i)

# ------------------------------------------------------------- knockable roadside curb bollards
static func _get_bollard_mesh() -> ArrayMesh:
	if _bollard_mesh != null:
		return _bollard_mesh
	var kit_bollard := StreetKit.mesh("bollard_post")
	if kit_bollard is ArrayMesh and kit_bollard.get_surface_count() > 0:
		_bollard_mesh = kit_bollard as ArrayMesh
		return _bollard_mesh
	var v_body := PackedVector3Array()
	var n_body := PackedVector3Array()
	var c_body := PackedColorArray()
	var v_band := PackedVector3Array()
	var n_band := PackedVector3Array()
	var add_cyl := func(vs: PackedVector3Array, ns: PackedVector3Array, cs: PackedColorArray, y0: float, y1: float, r0: float, r1: float, col: Color, use_c: bool) -> void:
		for s in 8:
			var a0 := TAU * s / 8.0
			var a1 := TAU * (s + 1) / 8.0
			var ca0 := cos(a0); var sa0 := sin(a0)
			var ca1 := cos(a1); var sa1 := sin(a1)
			var p00 := Vector3(ca0 * r0, y0, sa0 * r0)
			var p10 := Vector3(ca1 * r0, y0, sa1 * r0)
			var p11 := Vector3(ca1 * r1, y1, sa1 * r1)
			var p01 := Vector3(ca0 * r1, y1, sa0 * r1)
			var nm := Vector3((ca0 + ca1) * 0.5, 0.0, (sa0 + sa1) * 0.5).normalized()
			vs.append_array([p00, p10, p11, p00, p11, p01])
			for _k in 6:
				ns.append(nm)
				if use_c:
					cs.append(col)
	var iron := Color(0.16, 0.17, 0.19)
	var base_c := Color(0.12, 0.13, 0.15)
	var cap_c := Color(0.24, 0.25, 0.27)
	add_cyl.call(v_body, n_body, c_body, 0.0, 0.10, 0.125, 0.105, base_c, true)
	add_cyl.call(v_body, n_body, c_body, 0.10, 0.64, 0.095, 0.092, iron, true)
	add_cyl.call(v_body, n_body, c_body, 0.76, 0.86, 0.092, 0.088, iron, true)
	add_cyl.call(v_body, n_body, c_body, 0.86, 0.91, 0.088, 0.045, cap_c, true)
	# Top cap fan
	for s in 8:
		var a0 := TAU * s / 8.0
		var a1 := TAU * (s + 1) / 8.0
		v_body.append_array([Vector3(0.0, 0.92, 0.0), Vector3(cos(a1) * 0.045, 0.91, sin(a1) * 0.045), Vector3(cos(a0) * 0.045, 0.91, sin(a0) * 0.045)])
		for _k in 3:
			n_body.append(Vector3.UP)
			c_body.append(cap_c)
	# Subtle amber-white reflective safety collar band near top
	add_cyl.call(v_band, n_band, PackedColorArray(), 0.64, 0.76, 0.097, 0.097, Color.WHITE, false)
	var am := ArrayMesh.new()
	var a0 := []
	a0.resize(Mesh.ARRAY_MAX)
	a0[Mesh.ARRAY_VERTEX] = v_body
	a0[Mesh.ARRAY_NORMAL] = n_body
	a0[Mesh.ARRAY_COLOR] = c_body
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a0)
	var m_body := StandardMaterial3D.new()
	m_body.vertex_color_use_as_albedo = true
	m_body.metallic = 0.55
	m_body.roughness = 0.40
	am.surface_set_material(0, m_body)
	var a1 := []
	a1.resize(Mesh.ARRAY_MAX)
	a1[Mesh.ARRAY_VERTEX] = v_band
	a1[Mesh.ARRAY_NORMAL] = n_band
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a1)
	var m_band := StandardMaterial3D.new()
	m_band.albedo_color = Color(0.95, 0.74, 0.24)
	m_band.roughness = 0.22
	m_band.emission_enabled = true
	m_band.emission = Color(0.95, 0.58, 0.14)
	m_band.emission_energy_multiplier = 0.45
	am.surface_set_material(1, m_band)
	_bollard_mesh = am
	return _bollard_mesh

func _attach_bollards(key: String, node: Node3D, ox: float, oz: float, lamp_bases: Array) -> void:
	var b_list: Array = []
	var b_buf := PackedFloat32Array()
	for i in lamp_bases.size():
		if i % 2 != 0:
			continue
		var rec: Array = lamp_bases[i]
		var basis: Basis = rec[6]
		var side_v := basis.x.normalized()
		var back_v := basis.z.normalized()
		var off := side_v * 2.8 + back_v * 0.16
		var bx := float(rec[0]) + off.x
		var by := float(rec[1])
		var bz := float(rec[2]) + off.z
		# Ensure the bollard never crowds another streetlamp base.
		var clear := true
		for other: Array in lamp_bases:
			var dx := float(other[0]) - bx
			var dz := float(other[2]) - bz
			if dx * dx + dz * dz < 4.0:
				clear = false
				break
		if not clear:
			continue
		var lx := bx - ox
		var lz := bz - oz
		var idx := b_list.size()
		b_list.append([bx, by, bz, idx, false, basis])
		b_buf.append_array([
			basis.x.x, basis.y.x, basis.z.x, lx,
			basis.x.y, basis.y.y, basis.z.y, by,
			basis.x.z, basis.y.z, basis.z.z, lz,
		])
	if b_list.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _get_bollard_mesh()
	mm.instance_count = b_list.size()
	mm.buffer = b_buf
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.visibility_range_end = 260.0 + 128.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	node.add_child(mi)
	_bollard_bases[key] = b_list
	_bollard_mm[key] = mi
	_bollard_buf[key] = b_buf

func _attach_street_kit(key: String, node: Node3D, ox: float, oz: float, lamp_bases: Array) -> void:
	if lamp_bases.is_empty() or lanes == null:
		return
	var city := data_dir.get_file()
	var batches := {
		"cafe_set": [] as Array[Transform3D],
		"bus_shelter": [] as Array[Transform3D],
		"street_bench": [] as Array[Transform3D],
		"planter_box": [] as Array[Transform3D],
		"vending_kiosk": [] as Array[Transform3D],
	}
	var placed: Array[Vector2] = []
	var seed_base := hash(key) ^ hash(city)
	for i in lamp_bases.size():
		if i % 3 != 1:
			continue
		var rec: Array = lamp_bases[i]
		var lx_map := float(rec[0])
		var by := float(rec[1])
		var lz_map := float(rec[2])
		# Only dress ground-level sidewalks (skip elevated viaducts/bridges).
		if absf(by - ground_y(lx_map, lz_map)) > 1.35:
			continue
		var h: int = absi(seed_base + i * 2654435761)
		var roll := float(h % 1000) / 1000.0
		var kind := "street_bench"
		if city in ["tokyo", "hong_kong"]:
			kind = "vending_kiosk" if roll < 0.34 else ("planter_box" if roll < 0.60 else ("bus_shelter" if roll < 0.78 else "street_bench"))
		elif city in ["paris", "riviera", "sf", "miami", "miami_city", "rio", "cape_town", "sydney"]:
			kind = "cafe_set" if roll < 0.32 else ("planter_box" if roll < 0.56 else ("street_bench" if roll < 0.78 else ("bus_shelter" if roll < 0.90 else "vending_kiosk")))
		else:
			kind = "planter_box" if roll < 0.30 else ("street_bench" if roll < 0.58 else ("bus_shelter" if roll < 0.76 else ("cafe_set" if roll < 0.88 else "vending_kiosk")))
		var basis: Basis = rec[6]
		var side_v := Vector3(basis.x.x, 0.0, basis.x.z).normalized()
		var back_v := Vector3(basis.z.x, 0.0, basis.z.z).normalized()
		if side_v.length_squared() < 0.1 or back_v.length_squared() < 0.1:
			continue
		var side_sign := 1.0 if ((h >> 3) & 1) == 0 else -1.0
		var depth := 1.65 if kind in ["bus_shelter", "cafe_set"] else 1.25
		var bx := lx_map + side_v.x * (3.6 * side_sign) + back_v.x * depth
		var bz := lz_map + side_v.z * (3.6 * side_sign) + back_v.z * depth
		var clear := true
		for p2 in placed:
			if p2.distance_squared_to(Vector2(bx, bz)) < 25.0:
				clear = false
				break
		if not clear:
			continue
		for other: Array in lamp_bases:
			var dx := float(other[0]) - bx
			var dz := float(other[2]) - bz
			if dx * dx + dz * dz < 4.5:
				clear = false
				break
		if not clear:
			continue
		# Strictly clear of every nearby drivable lane (including half-width + generous sidewalk buffer).
		var req_rad := float(StreetKit.PROP_RADIUS.get(kind, 1.2)) + 0.85
		for id: int in lanes.ids_near(bx, bz, 18.0):
			var hw := lanes.width[id] * 0.5 + req_rad
			var hw2 := hw * hw
			var s0 := lanes.start[id]
			var s1 := lanes.start[id + 1] - 1
			for si in range(s0, s1):
				var a := lanes.points[si]
				if absf(a.y - by) > 3.5:
					continue
				var b := lanes.points[si + 1]
				var abx := b.x - a.x
				var abz := b.z - a.z
				var ab2 := abx * abx + abz * abz
				var t := clampf(((bx - a.x) * abx + (bz - a.z) * abz) / ab2, 0.0, 1.0) if ab2 > 1e-4 else 0.0
				var cx := a.x + abx * t - bx
				var cz := a.z + abz * t - bz
				if cx * cx + cz * cz < hw2:
					clear = false
					break
			if not clear:
				break
		if not clear:
			continue
		placed.append(Vector2(bx, bz))
		# Face the road (-back_v = -basis.z is toward road; local -Z of kit assets faces road).
		var prop_basis := Basis(side_v, Vector3.UP, back_v).orthonormalized()
		var xform := Transform3D(prop_basis, Vector3(bx - ox, by, bz - oz))
		(batches[kind] as Array[Transform3D]).append(xform)
	var vis := {"cafe_set": 160.0, "bus_shelter": 210.0, "street_bench": 145.0, "planter_box": 155.0, "vending_kiosk": 165.0}
	for kind: String in batches:
		var xforms: Array[Transform3D] = batches[kind]
		if not xforms.is_empty():
			var mmi := StreetKit.place_batch(kind, xforms, PackedColorArray(), float(vis[kind]) + 128.0)
			node.add_child(mmi)

func _check_bollard_hits(mx: float, my: float, mz: float) -> void:
	var tx0 := floori((mx - 12.0) / 256.0)
	var tx1 := floori((mx + 12.0) / 256.0)
	var tz0 := floori((mz - 12.0) / 256.0)
	var tz1 := floori((mz + 12.0) / 256.0)
	for tx in range(tx0, tx1 + 1):
		for tz in range(tz0, tz1 + 1):
			var key := "g%d,%d" % [tx, tz]
			var bases: Array = _bollard_bases.get(key, [])
			if bases.is_empty():
				continue
			for rec: Array in bases:
				if rec[4]:
					continue
				var dx: float = rec[0] - mx
				if absf(dx) >= 1.15:
					continue
				var dz: float = rec[2] - mz
				if absf(dz) >= 1.15:
					continue
				if dx * dx + dz * dz < 1.3225 and absf(my - float(rec[1])) < 2.5:
					_knock_bollard(key, rec)

func _knock_bollard(key: String, rec: Array) -> void:
	rec[4] = true
	var idx: int = rec[3]
	var basis: Basis = rec[5]
	var mm_node: MultiMeshInstance3D = _bollard_mm.get(key)
	if is_instance_valid(mm_node) and mm_node.multimesh != null and idx < mm_node.multimesh.instance_count:
		if _bollard_buf.has(key):
			var buf: PackedFloat32Array = _bollard_buf[key]
			var off := idx * 12
			if off + 11 < buf.size():
				for j in 12:
					buf[off + j] = 0.0
				buf[off + 7] = -500.0
				_bollard_buf[key] = buf
				mm_node.multimesh.buffer = buf
		mm_node.multimesh.set_instance_transform(idx, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(0.0, -500.0, 0.0)))
	while _knocked_bollards.size() >= MAX_KNOCKED:
		_free_from_list(_knocked_bollards, 0)
	var origin := Vector3(float(rec[0]) - Game.origin_x, float(rec[1]) + 0.06, float(rec[2]) - Game.origin_z)
	var body := RigidBody3D.new()
	body.name = "KnockedBollard"
	body.mass = 22.0
	body.collision_layer = 0
	body.collision_mask = 1
	body.linear_damp = 0.22
	body.angular_damp = 0.28
	body.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	body.center_of_mass = Vector3(0.0, 0.45, 0.0)
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.36
	pm.friction = 0.48
	body.physics_material_override = pm
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.11
	cap.height = 0.92
	cs.shape = cap
	cs.position = Vector3(0.0, 0.46, 0.0)
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = _get_bollard_mesh()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	body.add_child(mi)
	body.transform = Transform3D(basis, origin)
	add_child(body)
	var v := Game.car.linear_velocity
	var fwd := Vector3(v.x, 0.0, v.z)
	var spd := fwd.length()
	var dir := fwd / maxf(spd, 0.001)
	var side := Vector3(-dir.z, 0.0, dir.x)
	var rel := origin - Game.car.global_position
	var lat := clampf(rel.dot(side), -1.0, 1.0)
	body.linear_velocity = v * 1.24 + Vector3.UP * (3.6 + clampf(spd * 0.07, 0.0, 2.8)) + side * (lat * 2.2)
	body.angular_velocity = side * clampf(4.8 + spd * 0.22, 4.8, 13.0) + Vector3.UP * (lat * 3.5) + dir * (lat * 2.0)
	# Subtle 3% speed shave so knocking bollards feels crisp & effortless.
	Game.car.linear_velocity *= 0.97
	var parent := get_parent()
	if parent:
		var audio := parent.get_node_or_null("car_audio")
		if audio and audio.has_method("play_clank"):
			audio.call("play_clank", spd)
		var rumble := parent.get_node_or_null("rumble")
		if rumble and int(rumble.get("_device")) >= 0 and float(rumble.get("strength")) > 0.0:
			var st := float(rumble.get("strength"))
			Input.start_joy_vibration(int(rumble.get("_device")), 0.20 * st, 0.24 * st, 0.08)
	var sparks_pack := _spawn_sparks(origin + Vector3(0.0, 0.30, 0.0), dir, spd)
	_knocked_bollards.append({"body": body, "age": 0.0, "sparks": sparks_pack[0], "spark_age": 0.0, "spark_vel": sparks_pack[1]})
