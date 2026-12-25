class_name DistantCity extends Node3D
## Far cities, carpets of light and lit things beside the road, for everything past a world's own loaded detail.
## One node draws any number of items in at most 4 draw calls (solids, lights, glow, mirror streaks).
## GPU at 3456x2234, scale 0.6: 0.07-0.33 ms for a city, 0.59 ms for a valley of 130,000 lights. Measured before the
## carpet's daytime ground detail and the last glow changes; not repeated since.
##
## Positions are true map metres (scene + Game.origin_x/z), x east, z south. The node follows origin shifts itself, so
## add it anywhere under the world and keep no reference unless you want one. Meshes build on a worker and fade in.
## It ignores the camera's far plane and the scene fog (it has its own haze), and is hidden by any nearer opaque geometry.
##
##   DistantCity.create(style, map_x, map_z, params)      -> one item
##   DistantCity.many([[style, x, z, params], ...], opts) -> several items, still 4 draws. Prefer this.
##   DistantCity.endless(seed, locate, opts)              -> cities that keep coming, for endless roads
##
## Styles   cities:    "downtown" (seeded; height, scale) "manhattan" "miami" "charlotte" "los_angeles" "town" "beach" (length)
##          carpets:   "carpet" (size Vector2, count, height = Callable(x, z) -> m, floor = draw dark ground)
##          furniture: "lamp_chain" (path, step, color, cars per km) "overpass" (length, deck_y) "refinery" "mast" (count, height)
##                     "airport" (aircraft land heading north before `heading`) "water_tower" "ferris_wheel" "stadium" "billboard"
## Params for every item: heading (radians clockwise), y (ground height), seed, glow (0..2, sky glow strength),
##          tall (height factor; cities default to 1.2 because a screen makes far things look small).
## Opts: water_y (surface height: turns on mirror streaks), dome (0..1, share of light given to the sky, default 1).
## Item params named water_y in create() work as the option.
## Height callables run on a worker thread: they must be pure and take metres from the item, before heading.
##
## Highway (the road only knows where it goes as it goes, so ask it; `path`, `_bx`, `_bz` as in endless_highway.gd):
##   add_child(DistantCity.endless(map_seed, func(n: int) -> Vector2:
##       var s := path.state(n * 110 + 60)                       # One city every 28 km or so, 6 km off the road.
##       return Vector2(s[0] - _bx + (6000.0 if n % 2 else -6000.0), s[1] - _bz), {water_y = WATER_Y}))
## PCH (Los Angeles basin behind the headlands, a pier fair, a town up the coast):
##   add_child(DistantCity.many([["los_angeles", 24000, -3000], ["ferris_wheel", 9000, 1200], ["town", -16000, -2500]], {water_y = 0.0}))
## Valley overlook (from a ridge 250-400 m up; leave floor on unless your terrain already covers the valley):
##   add_child(DistantCity.many([["carpet", 0, -9000, {size = Vector2(20000, 14000), count = 80000}],
##       ["airport", -5000, -7000, {heading = 0.3}], ["los_angeles", 14000, 12000]]))
## MacArthur Causeway (city to the west, beach strip to the east, bay all round):
##   add_child(DistantCity.many([["miami", -5200, 300], ["beach", 4200, 0, {length = 9000}]], {water_y = 0.0}))
## I-277 and the roads into Charlotte (skip it inside the loop where your own towers stand):
##   add_child(DistantCity.many([["charlotte", 0, 0], ["airport", -9500, 1500], ["mast", 6000, -4000], ["town", 15000, 9000]]))

const Kit := preload("res://src/skyline/skyline_kit.gd")
const Profiles := preload("res://src/skyline/skyline_profiles.gd")
const DIR := "res://src/skyline/"
const TICK := 0.25

static var _mats: Array[ShaderMaterial] = []
static var _pulse := -1.0            ## Last shared uniform update, seconds.
static var _domes := {}               ## Instance id -> light each node sends to the sky.
static var _sky: Node                ## The atmosphere system, when there is one.

var items: Array = []                ## [style, x, z, params] each.
var opts := {}
var threaded := true                 ## Set false before adding to the tree to build at once.
var fade := 0.0
var _anchor_x := 0.0                 ## Map position of this node.
var _anchor_z := 0.0
var _views: Array[Vector4] = []      ## Per item: centre x, z from the anchor, y, reach.
var _parts: Array[MeshInstance3D] = []
var _job: Job
var _task := -1
var _t := randf() * TICK

class Job extends RefCounted:
	var items: Array
	var mirror: bool
	var ax: float
	var az: float
	var out: Array
	func run() -> void:
		var kit := Kit.new()
		kit.mirror = mirror
		var pro := Profiles.new()
		for it: Array in items:
			var p: Dictionary = it[3]
			kit.r.seed = int(p.get("seed", hash([it[0], int(it[1]), int(it[2])])))
			kit.at(Vector3(it[1] - ax, p.get("y", 0.0), it[2] - az), p.get("heading", 0.0))
			kit.tall = p.get("tall", 1.2 if it[0] in Profiles.CITIES else 1.0)
			kit.gain = p.get("glow", 1.0)
			pro.build(kit, it[0], p)
		out = kit.commit()

static func create(style: String, map_x: float, map_z: float, params := {}) -> DistantCity:
	return many([[style, map_x, map_z, params]], params)

static func many(list: Array, options := {}) -> DistantCity:
	var c := DistantCity.new()
	c.opts = options
	var n := float(maxi(list.size(), 1))
	for it: Array in list:
		c.items.append([it[0], float(it[1]), float(it[2]), it[3] if it.size() > 3 else {}])
		c._anchor_x += it[1] / n
		c._anchor_z += it[2] / n
	return c

## Cities for a road without end. locate(n) gives the map position of city n (any integer, spaced along the road).
static func endless(map_seed: int, locate: Callable, options := {}) -> Node3D:
	var e: Node3D = load(DIR + "endless_cities.gd").new()
	e.map_seed = map_seed
	e.locate = locate
	e.opts = options
	return e

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_materials()
	Game.origin_shifted.connect(_place)
	_place(Vector3.ZERO)
	for it: Array in items:
		var reach: float = Profiles.REACH.get(it[0], 9000.0)
		if it[3].has("size"):
			reach = it[3].size.length() * 0.8
		elif it[0] in Profiles.CARPETS:
			reach = 16000.0
		for q: Vector2 in it[3].get("path", PackedVector2Array()):
			reach = maxf(reach, q.length()) if it[0] == "lamp_chain" else reach
		reach = maxf(reach, float(it[3].get("length", 0.0)))
		_views.append(Vector4(it[1] - _anchor_x, it[2] - _anchor_z, it[3].get("y", 0.0), reach))
	_job = Job.new()
	_job.items = items
	_job.mirror = opts.has("water_y")
	_job.ax = _anchor_x
	_job.az = _anchor_z
	if threaded:
		_task = WorkerThreadPool.add_task(_job.run, false, "distant city")
	else:
		fade = 1.0
		_job.run()
		_finish()

func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_job = null
	_domes.erase(get_instance_id())
	if _domes.is_empty() and is_instance_valid(_sky) and "light_dome" in _sky:
		_sky.light_dome = Vector3.ZERO

func _place(_offset: Vector3) -> void:
	global_position = Vector3(_anchor_x - Game.origin_x, 0, _anchor_z - Game.origin_z)

func _finish() -> void:
	for i in _job.out.size():
		var mesh: ArrayMesh = _job.out[i]
		if not mesh:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = _mats[i]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		# Culled by the view test in _process; the box only has to pass the engine's far plane.
		mi.custom_aabb = AABB(Vector3(-1e5, -1e4, -1e5), Vector3(2e5, 2e4, 2e5))
		mi.set_instance_shader_parameter(&"fade", fade)
		mi.set_instance_shader_parameter(&"water_y", float(opts.get("water_y", -10000.0)))
		add_child(mi)
		_parts.append(mi)
	_job = null

func _process(dt: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_finish()
	if _parts.is_empty():
		return
	if fade < 1.0:
		fade = minf(fade + dt / 1.4, 1.0)
		for m in _parts:
			m.set_instance_shader_parameter(&"fade", fade)
	var cam := get_viewport().get_camera_3d()
	if cam:
		visible = _in_view(cam)
	_t += dt
	if _t > TICK:
		_t = 0.0
		_update_shared()
		if cam:
			_light_sky(cam.global_position)

## Any item inside a cone round the view.
func _in_view(cam: Camera3D) -> bool:
	var f := -cam.global_basis.z
	var o := cam.global_position - global_position
	var half := deg_to_rad(cam.fov) * 0.5
	half = atan(tan(half) * 2.0) + 0.05 # Wide enough for the width and corners of a 16:9 frame.
	for v in _views:
		var d := Vector3(v.x - o.x, v.z - o.y, v.y - o.z)
		var l := d.length()
		if l < v.w * 1.05 or acos(clampf(d.dot(f) / l, -1.0, 1.0)) < half + asin(v.w / l):
			return true
	return false

## Tells the sky where the brightest city lies, so clouds and water pick up its glow.
func _light_sky(from: Vector3) -> void:
	if not is_instance_valid(_sky) or not "light_dome" in _sky:
		return
	var sum := Vector3.ZERO
	for i in items.size():
		if not (items[i][0] in Profiles.CITIES or items[i][0] in Profiles.CARPETS):
			continue
		var v := _views[i]
		var d := Vector3(v.x + global_position.x - from.x, 0, v.y + global_position.z - from.z)
		var l := d.length()
		var big := 0.5 if items[i][0] == "town" else 1.0
		sum += d / maxf(l, 1.0) * big * items[i][3].get("glow", 1.0) * smoothstep(2000.0, 9000.0, l) * smoothstep(58000.0, 16000.0, l)
	_domes[get_instance_id()] = sum.limit_length(1.0) * 0.55 * float(opts.get("dome", 1.0))
	sum = Vector3.ZERO
	for id: int in _domes:
		sum += _domes[id]
	_sky.light_dome = _sky.light_dome.lerp(sum.limit_length(0.7), 0.2)

static func _materials() -> void:
	if _mats.is_empty():
		for n: String in ["structure", "lights", "glow", "streak"]:
			var m := ShaderMaterial.new()
			m.shader = load(DIR + n + ".gdshader")
			_mats.append(m)
		_mats[2].set_shader_parameter("noise_tex", load("res://src/atmosphere/textures/noise.res"))
		_mats[1].render_priority = 2
		_mats[2].render_priority = -2

## Share of windows lit through the evening. Offices empty from six, homes peak near nine, signs last until late.
static func lit_shares(hour: float) -> Vector3:
	var h := fposmod(hour - 12.0, 24.0) # Hours after noon.
	var office := lerpf(0.06, 0.62, smoothstep(5.4, 7.5, h)) * lerpf(1.0, 0.42, smoothstep(8.0, 12.5, h)) * lerpf(1.0, 0.55, smoothstep(13.0, 15.0, h))
	var home := smoothstep(5.0, 8.0, h) * lerpf(1.0, 0.10, smoothstep(9.3, 13.0, h)) * 0.72
	home += 0.30 * smoothstep(17.0, 18.5, h) * (1.0 - smoothstep(19.0, 20.5, h))
	var shop := smoothstep(5.0, 7.0, h) * lerpf(1.0, 0.28, smoothstep(9.5, 13.5, h))
	return Vector3(office, home, shop)

func _update_shared() -> void:
	var now := Time.get_ticks_msec() * 0.001
	if now - _pulse < TICK * 0.8 and _pulse >= 0.0:
		return
	_pulse = now
	refresh_shared()

## Pushes haze and opening hours to the shaders at once. Called every quarter second; call it after a time jump.
func refresh_shared() -> void:
	if not is_instance_valid(_sky):
		_sky = get_tree().root.find_child("atmosphere", true, false)
	var haze := Vector3(0.05, 0.03, 0.045)
	if is_instance_valid(_sky) and "haze_color" in _sky:
		haze = _sky.haze_color
	else:
		var env := get_viewport().find_world_3d().environment
		if env:
			var c := env.fog_light_color
			haze = Vector3(c.r, c.g, c.b) * env.fog_light_energy
	var s := lit_shares(Game.time_of_day)
	var murk := 1.0 + 5.0 * Game.rain
	for m in _mats:
		m.set_shader_parameter("haze", haze)
		m.set_shader_parameter("office", s.x)
		m.set_shader_parameter("home", s.y)
		m.set_shader_parameter("shop", s.z)
		m.set_shader_parameter("clear_m", 14500.0 / murk)
		m.set_shader_parameter("light_m", 38000.0 / murk)
	_mats[2].set_shader_parameter("cloud", clampf(Game.rain * 1.4, 0.0, 1.0))
