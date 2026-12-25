extends "res://src/worlds/real_city/real_city.gd"
## Dubai: Sheikh Zayed Road from the Marina to the Trade Centre, with Downtown, the financial quarter and the beach road.
## The sleek modern city, the exception to the 1986 setting. Streaming comes from real_city.gd, towers from DubaiLandmarks.
## --place=szr|marina|downtown|lake|jumeirah|difc|trade_centre|safa|fog   --fog (low morning fog with only the towers above it)
const DKit := preload("res://src/worlds/dubai/kit.gd")
const Life := preload("res://src/worlds/dubai/life.gd")
const LANDMARKS := "res://src/landmarks/dubai/dubai_landmarks.gd"
const LED := Color(0.90, 0.95, 1.0)
const BLUE_HOUR := 19.3

var fog := 0.0                     ## 0 clear .. 1 full low fog.
var extras := {}
var _fog_forced := false
var _fog_day := false
var _fog_quad: MeshInstance3D
var _air: Node                     ## The atmosphere system, if present.
var _air_locked := false
var _heroes: Array = []            ## {id, node, at, dist, live, busy}
var _hero_done: Array = []
var _hero_lock := Mutex.new()
var _hero_tasks: Array[int] = []
var _hero_api: GDScript
var _tick := 0.0

func _init() -> void:
	data_dir = "res://data/dubai"
	detail_radius = 460.0
	ground_radius = 1150.0

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	_fog_forced = "--fog" in a or "--place=fog" in a
	fog = 1.0 if _fog_forced else 0.0
	var timed := false
	var wet := false
	for s in a:
		timed = timed or s.begins_with("--time=")
		wet = wet or s.begins_with("--wet=") or s.begins_with("--rain=")
	if not timed:
		Game.time_of_day = 6.7 if _fog_forced else BLUE_HOUR
	if not wet:                    # it hardly ever rains here
		Game.wetness = 0.08
		Game.rain = 0.0
	super()

func _extras() -> void:
	DKit.apply(kit, data_dir)
	extras = JSON.parse_string(FileAccess.get_file_as_string(data_dir + "/extras.json"))
	var life := Life.new()
	life.extras = extras
	add_child(life)
	_air = get_node_or_null("/root/Main/atmosphere")
	if _air == null and get_parent():
		_air = get_parent().get_node_or_null("atmosphere")
	if _air and "weather_locked" in _air:
		_air_locked = _air.weather_locked
		_air.weather_locked = true
	_fog_quad = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.material = DKit.shader("fog")
	(q.material as ShaderMaterial).render_priority = 100
	_fog_quad.mesh = q
	_fog_quad.extra_cull_margin = 16000.0
	_fog_quad.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
	_fog_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fog_quad.visible = false
	add_child(_fog_quad)
	if ResourceLoader.exists(LANDMARKS):
		_hero_api = load(LANDMARKS)
	if _hero_api and _hero_api.can_instantiate():
		_place_heroes()
	else:
		_hero_api = null
		push_warning("Dubai landmarks are missing; their sites stay empty.")

func _exit_tree() -> void:
	super()
	for t in _hero_tasks:
		WorkerThreadPool.wait_for_task_completion(t)
	if _air and "weather_locked" in _air:
		_air.weather_locked = _air_locked
	if Plants._ready:
		for lod in 3:
			Plants.material("date_palm", lod).set_shader_parameter("fairy", 0.0)

func _process(dt: float) -> void:
	super(dt)
	_heroes_step(dt)
	_air_step(dt)

func _lights_step(dt: float, p: Vector3) -> void:
	super(dt, p)
	for l: Vector4 in _light_of:
		var q: OmniLight3D = _light_of[l]
		q.omni_range = maxf(q.omni_range, 28.0)
		q.light_color = LED if fposmod(l.x * 0.37 + l.z * 0.21, 1.0) < 0.8 else Color(1.0, 0.84, 0.64)

# ------------------------------------------------------------- hand-made towers
func _map(lat: float, lon: float) -> Vector2:
	var o: Array = meta.origin
	var la := deg_to_rad(o[1])
	return Vector2((lon - o[0]) * (111412.84 * cos(la) - 93.5 * cos(3.0 * la)), -(lat - o[1]) * (111132.95 - 559.85 * cos(2.0 * la)))

func _place_heroes() -> void:
	for d: Dictionary in _hero_api.list():
		if d.id == "metro_station":
			for s: Array in extras.get("stations", []):
				_add_hero(d.id, Vector3(s[0], s[1], s[2]), s[3], 30.0)
			continue
		var m := _map(d.lat, d.lon)
		_add_hero(d.id, Vector3(m.x, 3.1, m.y), d.heading, d.height)

func _add_hero(id: String, at: Vector3, heading: float, height: float) -> void:
	var n := Node3D.new()
	n.transform = Transform3D(_hero_api.basis(heading), at - Vector3(Game.origin_x, 0, Game.origin_z))
	add_child(n)
	_heroes.append({"id": id, "node": n, "at": at, "height": height, "dist": _hero_api.lod_distances(id), "live": {}, "busy": false, "want": 2})

var _hero_mesh := {}               ## "id lod" -> ArrayMesh, shared by repeated models

func _hero_build(id: String, lod: int) -> void:
	var a: Dictionary = {} if _quitting else _hero_api.build(id, lod)
	_hero_lock.lock()
	_hero_done.append([id, lod, a])
	_hero_lock.unlock()

func _heroes_step(dt: float) -> void:
	if _hero_api == null:
		return
	if not _hero_done.is_empty():
		_hero_lock.lock()
		var e: Array = _hero_done.pop_front()
		_hero_lock.unlock()
		if not e[2].is_empty():
			_hero_mesh["%s %d" % [e[0], e[1]]] = _hero_api.mesh(e[0], e[1], e[2])
	_tick -= dt
	if _tick > 0.0:
		return
	_tick = 0.2
	for key: String in _live:          # viaduct, gantries, cranes and crowns: beyond this the haze has them
		if key[0] == "k" and not _live[key].has_meta("far"):
			_live[key].set_meta("far", true)
			for c in _live[key].get_children():
				if c is GeometryInstance3D:
					c.visibility_range_end = 5200.0
	for i in range(_hero_tasks.size() - 1, -1, -1):
		if WorkerThreadPool.is_task_completed(_hero_tasks[i]):
			WorkerThreadPool.wait_for_task_completion(_hero_tasks[i])
			_hero_tasks.remove_at(i)
	var p := Game.car.global_position if Game.car else _spawn.origin
	for h: Dictionary in _heroes:
		var d: float = Vector2(h.node.position.x - p.x, h.node.position.z - p.z).length()
		var lod := 0 if d < h.dist[0] else (1 if d < h.dist[1] else 2)
		# Keep the finer model a little longer, so the edge of a range does not flicker.
		if lod > h.want and d < float(h.dist[h.want]) * 1.12:
			lod = h.want
		h.want = lod
		var best := -1
		for l: int in [lod, lod + 1, lod + 2, lod - 1, lod - 2]:
			if l >= 0 and l <= 2 and _hero_mesh.has("%s %d" % [h.id, l]):
				best = l
				break
		for l: int in ([2, lod] if best < 0 else [lod]):
			var key := "%s %d" % [h.id, l]
			if not _hero_mesh.has(key) and _hero_tasks.size() < 2:
				_hero_mesh[key] = null
				_hero_tasks.append(WorkerThreadPool.add_task(_hero_build.bind(h.id, l)))
		if best >= 0 and _hero_mesh["%s %d" % [h.id, best]] != null and h.live.get("lod", -1) != best:
			if not h.live.has("mi"):
				h.live.mi = MeshInstance3D.new()
				h.node.add_child(h.live.mi)
			h.live.mi.mesh = _hero_mesh["%s %d" % [h.id, best]]
			h.live.mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if best < 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			h.live.lod = best

# ------------------------------------------------------------- air
## Dust by day, thick gold at sunset, clear long views at night; on some mornings a low fog with only the towers above it.
func _air_step(dt: float) -> void:
	var t := Game.time_of_day
	if not _fog_forced:
		if t > 3.9 and t < 4.1:
			_fog_day = _fog_day or randf() < dt * 0.02      # about one morning in five or six at the usual clock
		elif t > 9.0:
			_fog_day = false
		var want := smoothstep(4.6, 5.8, t) * (1.0 - smoothstep(7.6, 8.8, t)) if _fog_day else 0.0
		fog = move_toward(fog, want, dt * 0.05)
	if _air == null:
		return
	var night := Game.night_amount()
	var hor: Vector3 = _air.haze_color
	RenderingServer.global_shader_parameter_set(&"neon_era", 0.35)     # LEDs and cool offices, whatever the year elsewhere
	_fog_quad.visible = fog > 0.01
	if _fog_quad.visible:
		var m: ShaderMaterial = _fog_quad.mesh.surface_get_material(0)
		var f := hor * 1.05 + Vector3(0.05, 0.05, 0.06) * night
		var sun: Vector3 = _air.sun_dir
		m.set_shader_parameter("density", 0.0062 * fog)
		m.set_shader_parameter("tint", f)
		m.set_shader_parameter("sun_dir", sun)
		m.set_shader_parameter("sun_tint", Vector3(0.9, 0.5, 0.22) * smoothstep(-0.05, 0.12, sun.y) * 0.7)
