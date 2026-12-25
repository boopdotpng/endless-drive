extends Node
## Drives from one world into the next without a menu, a loading screen or a stop.
##
## SEEK      a worker looks for a straight piece of the road ahead (road_ahead.gd)
## APPROACH  mist comes up and a tunnel mouth stands on the lane, wearing the name of the next place
## INSIDE    the car is in the passage (passage.gd). The old world is taken apart, the next is made on a thread and streams
##           round a stand-in car (stage.gd); hour, weather and neon ease over. The passage bends until it points the way
##           the new road does, so nothing is ever turned, only moved.
## LANDED    the far tube lies on the new world's lane; traffic fills in where nobody sees it
## LEAVING   out in the open; the mist lifts, the name appears, the tube is removed once out of sight
##
## Moves are plain shifts, announced like an origin shift, so autopilot, cameras and tire marks follow.
## CLI: --journey=now|MINUTES, --to=MODE, --passage=tunnel|bridge|forest|desert|rain, --journeylog

signal arrived(mode: String)

const Road := preload("res://src/journey/road_ahead.gd")
const Passage := preload("res://src/journey/passage.gd")
const Kit := preload("res://src/journey/passage_kit.gd")
const Stage := preload("res://src/journey/stage.gd")
const Title := preload("res://src/journey/place_title.gd")
const EVERY: Array[int] = [0, 5, 10, 20, 30, 60]     ## Minutes; 0 is off.
const ORDER: Array[String] = ["pch", "sf", "valley", "vegas", "highway", "city", "manhattan", "london", "paris", "riviera", "cape_town", "alps", "dubai", "hong_kong", "tokyo", "sydney", "blue_ridge", "charlotte", "miami", "keys", "rio"]
## Hours a place looks its best (past 24 is after midnight), and how wet it is on arrival.
const HOURS := {"pch": [16.8, 18.7], "sf": [17.0, 19.4], "valley": [16.4, 18.7], "vegas": [20.4, 25.5], "highway": [20.0, 27.0], "city": [20.8, 28.0], "tokyo": [20.4, 27.0],
	"dubai": [18.7, 20.6], "manhattan": [19.2, 24.0], "london": [19.0, 23.0], "paris": [18.5, 23.0], "riviera": [17.5, 20.0], "alps": [16.5, 19.2], "hong_kong": [20.0, 27.0],
	"rio": [17.6, 20.5], "cape_town": [17.2, 19.5], "sydney": [17.5, 21.0],
	"blue_ridge": [6.4, 9.5], "charlotte": [17.8, 20.6], "miami": [18.7, 21.5], "keys": [17.2, 18.9]}
const WET := {"pch": 0.12, "sf": 0.35, "valley": 0.0, "vegas": 0.1, "highway": 0.6, "city": 0.8, "tokyo": 0.9, "dubai": 0.08, "manhattan": 0.5, "london": 0.75,
	"paris": 0.4, "riviera": 0.15, "alps": 0.2, "hong_kong": 0.85, "rio": 0.25, "cape_town": 0.15, "sydney": 0.2,
	"blue_ridge": 0.25, "charlotte": 0.3, "miami": 0.7, "keys": 0.12}
const SCENES := {"pch>sf": "bridge", "sf>pch": "bridge", "sf>valley": "tunnel", "valley>vegas": "desert", "vegas>highway": "desert", "highway>city": "rain",
	"city>manhattan": "rain", "city>tokyo": "tunnel", "manhattan>london": "tunnel", "london>manhattan": "tunnel", "manhattan>tokyo": "tunnel",
	"london>paris": "tunnel", "paris>riviera": "bridge", "riviera>alps": "tunnel", "riviera>cape_town": "bridge", "cape_town>alps": "tunnel", "cape_town>dubai": "desert",
	"alps>dubai": "desert", "dubai>hong_kong": "bridge", "hong_kong>tokyo": "rain",
	"dubai>london": "bridge", "london>tokyo": "rain", "tokyo>dubai": "bridge", "tokyo>sydney": "bridge", "sydney>blue_ridge": "bridge", "sydney>pch": "bridge",
	"dubai>manhattan": "tunnel", "tokyo>blue_ridge": "forest",
	"manhattan>blue_ridge": "forest", "blue_ridge>charlotte": "forest", "charlotte>miami": "rain", "miami>keys": "bridge", "keys>miami": "bridge",
	"keys>rio": "bridge", "rio>pch": "bridge", "keys>pch": "bridge", "pch>tokyo": "tunnel"}
const COAST: Array[String] = ["pch", "sf", "miami", "keys", "riviera", "hong_kong", "rio", "cape_town", "sydney"]
const DESERT: Array[String] = ["vegas", "valley"]
const HILLS: Array[String] = ["blue_ridge", "pch", "valley", "sf", "riviera", "alps", "rio", "cape_town"]      ## Mouths in a hillside.
const TINTS := {"pch": Color("ffb35c"), "sf": Color("ff6b3d"), "valley": Color("ffc04a"), "vegas": Color("ff3d6a"), "highway": Color("7a7cff"), "city": Color("ff3dc8"), "tokyo": Color("ff3d7a"),
	"dubai": Color("8fe6ff"), "manhattan": Color("ff5a4a"), "london": Color("ff4a5e"), "paris": Color("ffd166"), "riviera": Color("ff8a5b"), "alps": Color("9fd8ff"), "hong_kong": Color("ff4499"),
	"rio": Color("ff7a5c"), "cape_town": Color("ffb05c"), "sydney": Color("5ee6ff"),
	"blue_ridge": Color("9fe08a"), "charlotte": Color("6ab8ff"), "miami": Color("ff6fb4"), "keys": Color("4fe6d2")}
## Fallback titles/subtitles until menu.gd adds new worlds.
const FALLBACK_PLACES := {
	"london": ["London", "Thames Embankment, 1986"],
	"paris": ["Paris", "Peripherique & Champs-Elysees"],
	"riviera": ["French Riviera", "Grande Corniche, Nice to Monaco"],
	"alps": ["Swiss Alps", "Furka & Susten Passes"],
	"hong_kong": ["Hong Kong", "Victoria Harbour & Kowloon"],
	"rio": ["Rio de Janeiro", "Copacabana & Avenida Niemeyer"],
	"cape_town": ["Cape Town", "Chapman's Peak Drive"],
	"sydney": ["Sydney", "Harbour Bridge & Bondi Coast"],
}
## Finite route-end automatic portals: [start_end (station 0), finish_end (station count-1)].
const ROUTE_ENDS := {
	"pch": ["sf", "valley"],
	"keys": ["miami", "miami"],
	"blue_ridge": ["charlotte", "charlotte"],
}
const ROUTE_END_DIST := 1200.0  ## Metres from the real end of a finite route to open a portal.
const HIGH := 3000.0            ## Passages lie up here, clear of any ground.
const MIST := 0.0105            ## Fog density that hides a tunnel mouth at 280 m.
const NEED: Array[float] = [240.0, 172.0]    ## Metres of old road the tube wants to cover, then what it settles for.

enum {IDLE, SEEK, APPROACH, INSIDE, LANDED, LEAVING}

var every := 0                  ## Index into EVERY.
var shuffle := false
var state := IDLE
var dest := ""
var clock := 0.0                ## Seconds driven since the last change.
var passage: Passage
var stage: Stage
var stats := {}                 ## For tests.
var min_open := 480.0           ## Metres of open road in a passage that has any.

var _main: Node
var _title: Title
var _verbose := false
var _forced := ""
var _worlds: Array[Dictionary] = []     ## Old worlds being taken apart.
var _bad: Array[String] = []            ## Worlds that did not load.
var _task := -1
var _plan: Road.Plan
var _last_lane := -1
var _retry := 0.0
var _land := 0                  ## Sample at which the passage settles on the new road.
var _to_local := Vector3.ZERO
var _aim := NAN
var _settle := 0.0
var _arrive := {}
var _near := INF
var _near_age := 0.0            ## Seconds since the car last made progress towards the mouth.
var _age := 0.0
var _left := 0.0
var _shown := false
var _named := false
var _from_route_end := false
var _route_end_side := -1       ## 0 start end, 1 finish end.
var _route_end_away := 0.0
var _route_end_cool := 0.0
var _arrive_places: Array[String] = []
var _seek_stale := false
var _hour := -1.0               ## Hour and weather kept against worlds that set their own.
var _wet := 0.0
var _rain := 0.0
var _hour_to := NAN
var _hour_rate := 0.0
var _recent: Array[String] = []
var _cars := -1                 ## Traffic's own limit, while it is held at none.
var _veil: MeshInstance3D
var _fog := 0.0
var _dim := 0.0
var _base := {}
var _mine := {}

func _ready() -> void:
	_main = get_parent()
	process_priority = 900          ## After the atmosphere and the worlds, before film mode.
	var layer := CanvasLayer.new()
	layer.layer = 9
	add_child(layer)
	_title = Title.new()
	layer.add_child(_title)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--journey="):
			var v := a.get_slice("=", 1)
			every = 1
			clock = EVERY[1] * 60.0 - (2.0 if v == "now" else float(v) * 60.0)
		elif a.begins_with("--to="):
			dest = a.get_slice("=", 1)
		elif a.begins_with("--passage="):
			_forced = a.get_slice("=", 1)
		elif a == "--journeylog":
			_verbose = true
	_listen.call_deferred()
	Game.car_reset.connect(_on_car_reset)
	Game.origin_shifted.connect(_on_origin_shifted)

func _on_origin_shifted(offset: Vector3) -> void:
	if state == SEEK and _task >= 0:
		_seek_stale = true
	elif (state == APPROACH or state == LEAVING) and is_instance_valid(passage):
		passage.root.position += offset
		for b in passage.root.find_children("*", "StaticBody3D", true, false):
			b.force_update_transform()
		passage.shift_origin(offset)

func _on_car_reset() -> void:
	if state == APPROACH and is_instance_valid(passage) and Game.car and passage.entered(Game.car.global_position) <= 0.0:
		_log("car reset before mouth; seeking again")
		_miss(1.5)

func _listen() -> void:
	var music := _main.get_node_or_null("music")
	if music and music.has_signal("song_changed"):
		music.song_changed.connect(func(_t: String, _a: String) -> void:
			if state in [INSIDE, LANDED]:
				_no_sign())

## No room for a neon sign in a tube: the card on screen announces the song.
func _no_sign() -> void:
	var s := _main.get_node_or_null("song_sign")
	if s and s.has_method("_give_up"):
		s._give_up()
		s._clear()

func _log(t: String) -> void:
	if _verbose:
		print("JOURNEY %5.1f %s" % [_age, t])

func _exit_tree() -> void:
	abort()
	Stage.flush_cleanup()

# --- where to ---

func _open(mode: String) -> bool:
	return _main.MODES.has(mode) and ResourceLoader.exists(_main.MODES[mode]) and not mode in _bad

func next_place() -> String:
	var list := ORDER.filter(func(m: String) -> bool: return _open(m) and m != Game.mode)
	if list.is_empty():
		return ""
	if shuffle:
		var fresh := list.filter(func(m: String) -> bool: return not m in _recent)
		return (fresh if not fresh.is_empty() else list).pick_random()
	var at := ORDER.find(Game.mode)
	for i in range(1, ORDER.size() + 1):
		if ORDER[(at + i) % ORDER.size()] in list:
			return ORDER[(at + i) % ORDER.size()]
	return ""

func place(mode: String) -> PackedStringArray:
	var menu := _main.get_node_or_null("menu")
	if menu:
		for w: Array in menu.WORLDS:
			if w[0] == mode:
				return PackedStringArray([w[1], w[2]])
	if FALLBACK_PLACES.has(mode):
		return PackedStringArray(FALLBACK_PLACES[mode])
	return PackedStringArray([mode.capitalize(), ""])

## Leave for another place at the next good spot. Safe to call at any time, including re-targeting during SEEK or unentered APPROACH.
func begin(to := "", by_hand := false) -> bool:
	if Game.world == null or Game.world.own_space:
		return false
	if to == "":
		to = next_place()
	if to == "" or to == Game.mode or not _open(to):
		return false
	if state == SEEK:
		if by_hand:
			_from_route_end = false
		if dest == to:
			return true
		dest = to
		_log("re-targeted to %s" % dest)
		var menu := _main.get_node_or_null("menu")
		if by_hand and menu:
			menu.toast("On the way to %s" % place(dest)[0])
		return true
	if state == APPROACH and by_hand and is_instance_valid(passage) and Game.car and passage.entered(Game.car.global_position) < -15.0:
		if dest == to:
			return true
		_from_route_end = false
		_drop_approach()
		dest = to
		state = SEEK
		_retry = 0.0
		_log("re-targeted approach from %s to %s" % [Game.mode, dest])
		var menu := _main.get_node_or_null("menu")
		if menu:
			menu.toast("On the way to %s" % place(dest)[0])
		return true
	if state != IDLE:
		return false
	dest = to
	state = SEEK
	_retry = 0.0
	if by_hand:
		_from_route_end = false
	_log("from %s to %s" % [Game.mode, dest])
	var menu := _main.get_node_or_null("menu")
	if by_hand and menu:
		menu.toast("On the way to %s" % place(dest)[0])
	return true

## Called by main.start_mode: another world was picked, whatever is under way ends here.
func abort() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	if _arrive.has("task"):
		WorkerThreadPool.wait_for_task_completion(_arrive.task)
	if stage and Game.world != stage.world:
		stage.cancel()
	elif stage:
		stage.release()
	if is_instance_valid(passage) and Game.world != passage:
		passage.queue_free()
	_reset()
	if is_instance_valid(_title):
		_title.hide_now()

func _reset() -> void:
	passage = null
	stage = null
	_plan = null
	_arrive = {}
	_arrive_places.clear()
	state = IDLE
	dest = ""
	clock = 0.0
	_hour = -1.0
	_hour_to = NAN
	_veil = null
	_from_route_end = false
	_route_end_side = -1
	_route_end_away = 0.0
	_hold_traffic(false)

func _hold_traffic(on: bool) -> void:
	var t := _main.get_node_or_null("traffic")
	if t == null or not "max_vehicles" in t:
		return
	if on and _cars < 0:
		_cars = t.max_vehicles
		t.max_vehicles = 0
	elif not on and _cars >= 0:
		t.max_vehicles = _cars
		_cars = -1

# --- every tick ---

func _physics_process(dt: float) -> void:
	if Game.world == null or Game.car == null or not _main.released:
		return
	_keep_hour(dt)
	if Game.menu_open or Game.car.freeze:
		return
	_age += dt
	match state:
		IDLE:
			clock += dt
			_route_end_cool = maxf(_route_end_cool - dt, 0.0)
			if Input.is_action_just_pressed("next_place"):
				begin(dest, true)
			elif _check_route_end():
				pass
			elif EVERY[every] > 0 and clock > EVERY[every] * 60.0 and not begin(dest):
				clock = 0.0
		SEEK: _seek(dt)
		APPROACH: _approach(dt)
		INSIDE:
			passage.locate(Game.car.global_position)
			if not _caught() and passage.done and passage.at >= _land:
				_touch_down()
		LANDED:
			passage.locate(Game.car.global_position)
			if passage.at >= passage.pts.size() - 2:
				_leave()
			else:
				_caught()
		LEAVING: _leaving(dt)

func _process(dt: float) -> void:
	for i in range(_worlds.size() - 1, -1, -1):
		if Stage.dismantle(_worlds[i], dt):
			_worlds.remove_at(i)
	if is_instance_valid(passage) and state != IDLE:
		passage.stream()
		_grow_ahead()
	if state == INSIDE:
		_load_step(dt)
	_air(dt)

# --- looking for a spot ---

func _pilot() -> Node:
	var p := _main.get_node_or_null("autopilot")
	if p == null or not p.active or p.path.size() - p.at <= 6:
		return null
	if p.path[p.at].distance_to(Game.car.global_position) > 25.0:
		return null
	return p

## Automatically open a seamless portal when approaching either real end of a finite route world, even if the timer is Off.
func _check_route_end() -> bool:
	if _route_end_cool > 0.0 or not (Game.world is RouteWorld):
		return false
	var rw := Game.world as RouteWorld
	if rw.data == null or rw.data.count < 200:
		return false
	var fwd := Road.flat(-Game.car.global_basis.z)
	var tang := Road.flat(rw.data.tangent(rw.station))
	var dot := fwd.dot(tang)
	var dist_start := rw.station * rw.data.step
	var dist_end := (rw.data.count - 1 - rw.station) * rw.data.step
	var side := -1
	if dist_start < ROUTE_END_DIST and dot < -0.35:
		side = 0
	elif dist_end < ROUTE_END_DIST and dot > 0.35:
		side = 1
	if side < 0:
		return false
	var to := ""
	if ROUTE_ENDS.has(Game.mode):
		var pick: String = ROUTE_ENDS[Game.mode][side]
		if _open(pick) and pick != Game.mode:
			to = pick
	if to == "":
		to = next_place()
	if to == "":
		return false
	_from_route_end = true
	_route_end_side = side
	_route_end_away = 0.0
	_log("route end (%s side %d, %.0f m left) -> %s" % [Game.mode, side, dist_start if side == 0 else dist_end, to])
	return begin(to, false)

func _route_end_turned_back(dt: float) -> bool:
	if not _from_route_end or not (Game.world is RouteWorld):
		return false
	var rw := Game.world as RouteWorld
	if rw.data == null or rw.data.count < 200:
		return false
	var fwd := Road.flat(-Game.car.global_basis.z)
	var tang := Road.flat(rw.data.tangent(rw.station))
	var dot := fwd.dot(tang)
	var dist := rw.station * rw.data.step if _route_end_side == 0 else (rw.data.count - 1 - rw.station) * rw.data.step
	var facing_end := (dot < -0.2) if _route_end_side == 0 else (dot > 0.2)
	if dist > ROUTE_END_DIST + 250.0 or not facing_end:
		_route_end_away += dt
	else:
		_route_end_away = 0.0
	return _route_end_away > 1.8

func _seek(dt: float) -> void:
	if _route_end_turned_back(dt):
		if _task >= 0:
			if not WorkerThreadPool.is_task_completed(_task):
				return
			WorkerThreadPool.wait_for_task_completion(_task)
			_task = -1
		_log("turned away from route end")
		_from_route_end = false
		_route_end_side = -1
		_route_end_cool = 12.0
		state = IDLE
		dest = ""
		return
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		if _seek_stale:
			_seek_stale = false
			_retry = 0.0
			return
		if _plan and _plan.ok and _plan.line[0].distance_to(Game.car.global_position) < 1500.0 and _adopt():
			_place_mouth()
			return
		_log("no spot: %s" % (_plan.why if _plan else "?"))
		_retry = 1.2
		return
	_retry -= dt
	if _retry > 0.0:
		return
	var car := Game.car
	var p := car.global_position
	var fwd := -car.global_basis.z
	var lanes := Game.world.get_lanes(p, 960.0 if Game.world is RouteWorld or Game.mode in ["highway", "vegas"] else 760.0)
	# Empty lot has no road lanes: synthesize a straight stretch ahead so even lot -> * works seamlessly.
	if lanes.is_empty() and Game.mode == "lot":
		var f := Road.flat(fwd)
		if f.length_squared() < 0.01:
			f = Vector3.FORWARD
		var synth := Lane.new()
		synth.id = 1
		synth.width = 7.2
		synth.speed = 24.0
		for i in 180:
			synth.points.append(Vector3(p.x, 0.0, p.z) + f * (i * 5.0))
		lanes.append(synth)
	var pilot := _pilot()
	var lead: PackedVector3Array = pilot.path.slice(pilot.at) if pilot else PackedVector3Array()
	var last: int = pilot._lane_id if pilot else -1
	_last_lane = last
	var near := clampf(maxf(car.linear_velocity.length(), 12.0) * 7.0, 250.0, 420.0)
	var end_mode := _from_route_end
	var needs := [240.0, 172.0, 132.0] if end_mode else Array(NEED)
	_plan = null
	_seek_stale = false
	_task = WorkerThreadPool.add_task(func() -> void:
		var road := Road.chain(lanes, p, fwd, 1500.0, lead, last)
		var plan := road
		if road.ok:
			for need in needs:
				plan = Road.fit(road, lanes, near, 1200.0, need)
				if not plan.ok:
					plan = Road.fit(road, lanes, near * 0.7, 1200.0, need)
				if not plan.ok and end_mode:
					plan = Road.fit(road, lanes, 120.0, 1200.0, need)
				if plan.ok:
					break
		_plan = plan, false, "road ahead")

## Make sure the autopilot goes the way the plan does.
func _adopt() -> bool:
	var pilot := _pilot()
	if (pilot == null) != (_last_lane == -1):
		_plan.why = "the driver changed"
		return false
	if pilot == null:
		return true
	var from := 0
	if pilot._lane_id != _last_lane:
		from = -1
		for i in _plan.added.size():
			if _plan.added[i].id == pilot._lane_id:
				from = i + 1
		if from < 0:
			_plan.why = "the autopilot turned off"
			return false
	for i in range(from, _plan.added.size()):
		pilot._append(_plan.added[i])
	return true

func _scene_for(from: String, to: String) -> String:
	if _forced in Passage.SCENES:
		return _forced
	if SCENES.has(from + ">" + to):
		return SCENES[from + ">" + to]
	if "blue_ridge" in [from, to]:
		return "forest"
	if from in DESERT and to in DESERT:
		return "desert"
	if from in DESERT or to in DESERT:
		return ["desert", "tunnel"].pick_random()
	if from in COAST or to in COAST:
		return "bridge"
	return ["tunnel", "rain", "tunnel"].pick_random()

func _place_mouth() -> void:
	passage = Passage.new()
	passage.scene = _scene_for(Game.mode, dest)
	passage.title = place(dest)[0]
	passage.tint = TINTS.get(dest, Color("ff4f8f"))
	passage.berm = Game.mode in HILLS
	passage.speed = clampf(_plan.speed, 19.0, 26.0)
	Kit.dress(passage.scene, 1 if dest in ["manhattan", "sf", "alps"] else (2 if dest in ["dubai", "charlotte"] else 0), passage.tint)
	passage.lay(_plan, Vector3.ZERO)
	passage.tail_end = passage.pts.size() - 1
	Kit.home(Vector3.ZERO)
	passage.visible = false
	_main.add_child(passage)
	state = APPROACH
	_age = 0.0
	_near = INF
	_near_age = 0.0
	_shown = false
	stats = {"from": Game.mode, "to": dest, "scene": passage.scene}
	_log("%s mouth %.0f m ahead, %.1f m wide" % [passage.scene, Game.car.global_position.distance_to(passage.pts[0]), passage.half[0] * 2.0])

func _sees(p: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and cam.is_position_in_frustum(p)

func _drop_approach() -> void:
	if is_instance_valid(passage):
		passage.queue_free()
	passage = null
	_hold_traffic(false)

func _miss(retry := 7.0) -> void:
	_drop_approach()
	if _from_route_end:
		# Player chose not to enter the route-end portal (or turned around): let them keep driving the highway.
		_from_route_end = false
		_route_end_side = -1
		_route_end_cool = 25.0
		state = IDLE
		dest = ""
		return
	state = SEEK
	_retry = retry

func _approach(dt: float) -> void:
	var p := Game.car.global_position
	passage.locate(p, passage.at <= 1)
	var mouth: Vector3 = passage.root.position + passage.pts[0]
	var s: float = passage.entered(p)
	var d := p.distance_to(mouth)
	if not _shown and not passage.chunks.is_empty():
		if exp(-_fog * d) < 0.07 or d < 170.0 or not _sees(mouth) and not _sees(mouth + Vector3.UP * 8.0):
			_shown = true
			passage.visible = true
			stats.shown_at = d
	if d < 190.0:
		_hold_traffic(true)
	if d < _near - 3.0:
		_near = d
		_near_age = 0.0
	else:
		_near_age += dt
	var y_rel: float = p.y - passage.root.position.y - passage.pts[passage.at].y
	var inside_bore: bool = absf(passage.side) < passage.half[passage.at] - 0.35 and y_rel > -1.2 and y_rel < 3.6
	var off: bool = absf(passage.side) > passage.half[passage.at] + 2.5 or absf(y_rel) > 4.0
	if s <= 0.0 and _route_end_turned_back(dt):
		_log("turned away from route end portal")
		_miss()
		return
	if (s <= 0.0 and (d > _near + 140.0 or _near_age > 18.0 or _age > 45.0)) or (s > 14.0 and (off or not inside_bore)):
		_log("missed; will try again")
		_miss(2.5 if _near_age > 18.0 else 7.0)
		return
	if s < 26.0 or not _shown or not inside_bore:
		return
	# Let go of the old world as soon as nothing of it can be seen.
	var cam := get_viewport().get_camera_3d()
	var i0 := mini(passage.at, passage.pts.size() - 2)
	var dir := Road.flat(passage.pts[i0 + 1] - passage.pts[i0])
	var back := cam != null and (-cam.global_basis.z.dot(dir) < 0.35 or (cam.global_position - mouth).dot(dir) < 4.0)
	var deep := 120.0 if back or _traffic_ahead(dir) else 26.0
	if s >= minf(deep, passage.tail_end * Passage.STEP - 40.0):
		_lift()

func _traffic_ahead(dir: Vector3) -> bool:
	var t := _main.get_node_or_null("traffic")
	if t == null or not "vehicles" in t:
		return false
	for v in t.vehicles:
		var q: Vector3 = v.global_position
		var far := q - Game.car.global_position
		if far.length() < 230.0 and far.dot(dir) > 0.0:
			for j in range(passage.at, mini(passage.at + 60, passage.pts.size())):
				if (q - passage.root.position).distance_squared_to(passage.pts[j]) < 30.0:
					return true
	return false

## Move the car, the camera and the passage, and tell everyone but the worlds. main.gd calls it too, in a passage.
func recentre(offset: Vector3) -> void:
	var car := Game.car
	car.global_position += offset
	car.force_update_transform()
	car.reset_physics_interpolation()
	_main.camera.global_position += offset
	passage.root.position += offset
	for b in passage.root.find_children("*", "StaticBody3D", true, false):
		b.force_update_transform()
	passage.shift_origin(offset)
	for c in Game.origin_shifted.get_connections():
		var who: Object = c.callable.get_object()
		if who != self and not (who is Node and _in_world(who)):
			c.callable.call(offset)

func _in_world(n: Node) -> bool:
	var list: Array = _worlds.map(func(w: Dictionary) -> Variant: return w.world)
	if stage:
		list.append(stage.world)
	for w: Variant in list:
		if is_instance_valid(w) and (n == w or w.is_ancestor_of(n)):
			return true
	return false

func _lift() -> void:
	var t0 := Time.get_ticks_usec()
	var old := Game.world
	var p := Game.car.global_position
	Game.world = passage
	if "_quitting" in old:
		old._quitting = true
	_worlds.append({"world": old, "wait": 0.2})
	old.visible = false
	old.process_mode = Node.PROCESS_MODE_DISABLED
	_from_route_end = false
	_route_end_side = -1
	_arrive_places.clear()
	stats.caught = 0
	_hour = Game.time_of_day
	_wet = Game.wetness
	_rain = Game.rain
	recentre(Vector3(-roundf(p.x), HIGH - roundf(p.y), -roundf(p.z)))
	_hold_traffic(true)
	if _main.has_node("traffic"):
		_main.get_node("traffic").clear()
	_no_sign()
	_repath()
	_hang_veil()
	stage = Stage.new()
	_aim = NAN
	_settle = 0.0
	_arrive = {}
	_age = 0.0
	state = INSIDE
	stats.lift_ms = (Time.get_ticks_usec() - t0) / 1000.0
	_log("inside after %.0f m (%.1f ms)" % [passage.at * Passage.STEP, stats.lift_ms])

func _repath() -> void:
	var pilot := _main.get_node_or_null("autopilot")
	if pilot:
		pilot._forget()

## What is left of the old world, seen through the mouth behind: its light.
func _hang_veil() -> void:
	var q := QuadMesh.new()
	q.size = Vector2(passage.half[0] * 2.0 + 0.4, 6.0)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	q.material = m
	_veil = MeshInstance3D.new()
	_veil.mesh = q
	_veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_veil.transform = Transform3D(Basis.looking_at(Road.flat(passage.pts[1] - passage.pts[0])), passage.pts[0] + Vector3.UP * 2.5)
	passage.root.add_child(_veil)

# --- inside ---

func _load_step(dt: float) -> void:
	if stage.world == null:
		if stage.mode == "":
			# One world at a time, unless the old one is slow to go.
			if _worlds.is_empty() or _age > 5.0:
				stage.start(dest, _main.MODES[dest])
		elif not stage.busy():
			Game.mode = dest               ## The sky eases its neon and city glow towards it.
			if not stage.enter(_main):
				push_warning("Journey: %s did not load" % dest)
				_bad.append(dest)
				dest = next_place()
				stage = Stage.new()
				return
			_restore_hour()
			_choose_hour()
			stats.enter_ms = stage.stats.enter_ms
			_log("%s: %.0f ms on the thread, %.0f ms entering" % [dest, stage.stats.load_ms + stage.stats.make_ms, stage.stats.enter_ms])
			_aim = _yaw(-stage.world.get_arrival().basis.z)
		return
	if passage.done:
		return
	_settle += dt
	if _arrive.is_empty():
		if _settle > 0.4 and stage.ready():
			_ask_arrival()
	elif _arrive.has("task"):
		if WorkerThreadPool.is_task_completed(_arrive.task):
			WorkerThreadPool.wait_for_task_completion(_arrive.task)
			_arrive.erase("task")
			var plan: Road.Plan = _arrive.plan
			if not plan.ok:
				_log("no way in yet: " + plan.why)
				_arrive = {"wait": 1.0}
				return
			_aim = _yaw(plan.line[1] - plan.line[0])
			_arrive.at = plan.line[11]
			passage.lane_to = clampf(-(plan.lo + plan.hi) * 0.5, -1.9, 1.9)
			_arrive.t = 0.0
			var fwd := Road.flat(plan.line[12] - plan.line[10])
			stage.park(Transform3D(Basis.looking_at(fwd), plan.line[11] + Vector3.UP * 0.3), fwd * 0.1)
	elif _arrive.has("wait"):
		_arrive.wait -= dt
		if _arrive.wait < 0.0:
			_arrive = {}
	else:
		_arrive.t += dt

func _yaw(d: Vector3) -> float:
	return atan2(-d.x, -d.z)

## Where on the new world's road the passage should come out. Falls back to calmer named places if the default spawn is too steep/short (e.g. SF's Hyde St hill).
func _ask_arrival() -> void:
	var t: Transform3D = stage.world.get_arrival()
	if not _arrive_places.is_empty() and stage.world.has_method("place_lane") and stage.world.has_method("_pose"):
		var name: String = _arrive_places.pop_front()
		stage.swap(true)
		var at: Dictionary = stage.world.place_lane(name)
		if not at.is_empty():
			t = stage.world._pose(at)
		stage.swap(false)
	elif _arrive_places.is_empty() and "meta" in stage.world and stage.world.meta is Dictionary and stage.world.meta.has("places"):
		# Prepare fallback places in case the default spawn has a steep crest or dead end.
		var prefs := ["embarcadero", "marina", "market", "presidio", "park"] if dest == "sf" else []
		for k: String in prefs:
			if stage.world.meta.places.has(k):
				_arrive_places.append(k)
	stage.swap(true)
	var lanes := stage.world.get_lanes(t.origin, 900.0)
	stage.swap(false)
	var job := {"plan": null, "hidden": {}, "lanes": lanes}
	var need := clampf(48.0 + maxf(Game.car.linear_velocity.length(), 15.0) * 4.2, 172.0, 300.0)
	var max_grade := 0.08 if dest == "sf" else 0.14
	job.task = WorkerThreadPool.add_task(func() -> void:
		var road := Road.chain(lanes, t.origin, -t.basis.z, 900.0, PackedVector3Array(), -1, 25.0)
		var plan := road
		if road.ok:
			for n: float in [need, 172.0, 132.0]:
				plan = Road.fit(road, lanes, 4.0, 420.0, n, max_grade)
				if plan.ok:
					break
		if plan.ok:
			job.hidden = Road.under(plan, lanes)
		job.plan = plan, false, "way in")
	_arrive = job

## Keep road in front of the car, bending it towards the new world's heading once that is known.
func _grow_ahead() -> void:
	if passage.done or passage.pts.size() < 3:
		return
	var v := maxf(Game.car.linear_velocity.length(), 14.0)
	for guard in 12:
		var free := (passage.pts.size() - 1 - passage.tail_end) * Passage.STEP
		if passage.ahead() >= Passage.GROW or (state == APPROACH and free > 200.0):
			return
		var x: float = passage.pts.size() * Passage.STEP
		var k := (sin(x / 210.0) + 0.6 * sin(x / 97.0 + 1.0)) * 0.0011
		if not is_nan(_aim):
			var most := clampf(2.3 / (v * v), 1.0 / 900.0, 1.0 / 110.0)
			k = clampf(wrapf(_aim - passage.heading, -PI, PI) * 0.012, -most, most)
			if _may_land(v):
				_land_here()
				return
		# The first metres after the old road stay in the tube, until the road is level.
		var slope := move_toward((passage.pts[-1].y - passage.pts[-2].y) / Passage.STEP, 0.0, 0.004)
		passage.grow(k * minf(free / 40.0, 1.0), passage.scene != "tunnel" and free > 150.0 and is_zero_approx(slope), slope)

func _may_land(v: float) -> bool:
	if not _arrive.has("at") or _arrive.t < 0.8:
		return false
	if absf(wrapf(_aim - passage.heading, -PI, PI)) > 0.006 or absf(passage.bend) > 0.0004:
		return false
	# Complete any right-hand <-> left-hand lane handover smoothly inside the one-way passage before the exit tube.
	if not is_nan(passage.lane_to) and absf(passage.lane[-1] - passage.lane_to) > 0.25:
		return false
	if passage.open_from >= 0 and (passage.open_to - passage.open_from) * Passage.STEP < min_open:
		return false
	# The hour may still be moving, if it will be there by the time the car is.
	if not is_nan(_hour_to) and absf(_hour_gap()) > _hour_rate * (Passage.GROW + 80.0) / v:
		return false
	if not stage.settled() and _arrive.t < 9.0:
		return false
	var a: Vector3 = _arrive.at
	var q := PhysicsRayQueryParameters3D.create(a + Vector3.UP * 1.5, a + Vector3.DOWN * 2.5, 1)
	if Game.car.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
		if _arrive.t > 6.0:
			_log("no ground at the way in; asking again")
			_arrive = {}
		return false
	return true

## Lay the last stretch: level tube, then along the new world's own lane.
func _land_here() -> void:
	var plan: Road.Plan = _arrive.plan
	var climb: float = (plan.line[2].y - plan.line[0].y) / (2.0 * Passage.STEP)
	for i in 26:
		passage.grow(clampf(wrapf(_aim - passage.heading, -PI, PI) * 0.03, -0.0004, 0.0004), false, climb * smoothstep(4.0, 24.0, i))
	var r := Road.flat(plan.line[1] - plan.line[0]).cross(Vector3.UP)
	_to_local = passage.pts[-1] - plan.line[0] + (r + Vector3.UP * plan.tilt[0]) * passage.lane[-1]
	_land = passage.pts.size() + 10
	passage.lay(plan, _to_local, 16)
	_arrive.exit = _exit_lane(plan)
	passage.finish()
	stats.length = passage.length()
	_log("way in laid: %.0f m in all, %.0f m to go" % [passage.length(), passage.ahead()])

## The world's own lane from the far mouth on.
func _exit_lane(plan: Road.Plan) -> Lane:
	var end := plan.line[-1]
	var best := INF
	var from := 0
	var lane: Lane
	for l: Lane in _arrive.lanes:
		if plan.ids.has(l.id):
			for i in l.points.size() - 1:
				var d := Geometry3D.get_closest_point_to_segment(end, l.points[i], l.points[i + 1]).distance_squared_to(end)
				if d < best:
					best = d
					lane = l
					from = i + 1
	if lane == null:
		return null
	var cut := Lane.new()
	cut.id = lane.id
	cut.width = lane.width
	cut.speed = lane.speed
	cut.next = lane.next.duplicate()
	cut.points = PackedVector3Array([end]) + lane.points.slice(from)
	return cut

## Fell out or found a gap: set the car back on the road, as the reset button does.
func _caught() -> bool:
	var y: float = Game.car.global_position.y - passage.root.position.y - passage.pts[passage.at].y
	if y > -5.0 and absf(passage.side) < passage.half[passage.at] + 9.0:
		return false
	_log("caught at %d, height %.1f, side %.1f" % [passage.at, y, passage.side])
	stats.caught = stats.get("caught", 0) + 1
	_main.reset_car()
	return true

func _touch_down() -> void:
	var t0 := Time.get_ticks_usec()
	recentre(-_to_local - passage.root.position)
	stage.world.visible = true
	passage.exit_world = stage.world
	passage.exit_lane = _arrive.exit
	passage.exit_hidden = _arrive.hidden
	stage.follow(Game.car)
	_hold_traffic(false)
	# Everyone starts afresh in the new place, but the camera must not cut.
	var film := _main.get_node_or_null("cinema")
	var was: int = film.mode if film else 0
	if film:
		film.mode = 0
	Game.mode_changed.emit(dest)
	if film:
		film.mode = was
	_repath()
	state = LANDED
	_age = 0.0
	stats.land_ms = (Time.get_ticks_usec() - t0) / 1000.0
	_log("landed in %s, %.0f m of tube to go (%.1f ms)" % [dest, passage.ahead(), stats.land_ms])

func _leave() -> void:
	Game.world = stage.world
	stage.release()
	state = LEAVING
	_age = 0.0
	_left = 0.0
	_named = false
	_hour = -1.0
	_hour_to = NAN
	# From here on new cars appear only where they cannot be seen.
	var traffic := _main.get_node_or_null("traffic")
	if traffic and "_fill_until" in traffic:
		traffic._fill_until = 0.0
	_recent.append(dest)
	if _recent.size() > 4:
		_recent.pop_front()
	var menu := _main.get_node_or_null("menu")
	if menu:
		menu.cfg.set_value("world", "mode", dest)
		for i in menu.places.size():
			if menu.places[i][0] == dest:
				menu.place = i
	arrived.emit(dest)

func _leaving(dt: float) -> void:
	_left += Game.car.linear_velocity.length() * dt
	if not _named and _age > 3.0:
		_named = true
		_title.show_place(place(dest)[0], place(dest)[1], TINTS.get(dest, Color("ff6b9d")))
	if passage:
		var d := Game.car.global_position.distance_to(passage.root.position + passage.pts[-1])
		var seen := false
		for i: int in [1, 12, 24, 36]:
			if i < passage.pts.size():
				seen = seen or _sees(passage.root.position + passage.pts[-i] + Vector3.UP * 4.0)
		if d > 90.0 and not seen or d > 700.0:
			passage.queue_free()
			passage = null
	elif _age > 8.0:
		_reset()

# --- hour and weather ---

func _restore_hour() -> void:
	Game.time_of_day = _hour
	Game.wetness = _wet
	Game.rain = _rain

func _choose_hour() -> void:
	_hour_to = NAN
	if Game.day_length_min <= 0.0 or not HOURS.has(dest):      ## Frozen by the player.
		return
	var lo: float = HOURS[dest][0]
	var hi: float = HOURS[dest][1]
	for x: float in [_hour, _hour + 24.0]:
		if x >= lo and x <= hi:
			return
	# Time runs forward unless that means most of a day.
	_hour_to = fposmod(lo + 0.3 if fposmod(lo - _hour, 24.0) <= 15.0 else hi - 0.2, 24.0)
	_hour_rate = clampf(absf(_hour_gap()) / 20.0, 0.05, 0.7)

func _hour_gap() -> float:
	var g := fposmod(_hour_to - _hour, 24.0)
	return g if g <= 15.5 else g - 24.0

## Worlds set the hour and the weather when they are made. In a passage the journey has the last word.
func _keep_hour(dt: float) -> void:
	if _hour < 0.0 or not state in [INSIDE, LANDED]:
		return
	if Game.menu_open:              ## Changed by hand: take that over.
		_hour = Game.time_of_day
		_wet = Game.wetness
		_rain = Game.rain
		_hour_to = NAN
		return
	if Game.day_length_min > 0.0:
		_hour += dt * 24.0 / (Game.day_length_min * 60.0)
	if not is_nan(_hour_to):
		var g := _hour_gap()
		_hour += minf(_hour_rate * dt, absf(g)) * signf(g)
		if absf(g) < 0.02:
			_hour_to = NAN
	_hour = fposmod(_hour, 24.0)
	var air := _main.get_node_or_null("atmosphere")
	if stage and stage.world and air and (not air.weather_locked or dest == "dubai"):
		var wet: bool = passage.scene == "rain" and not passage.in_tube(passage.at)
		_wet = move_toward(_wet, 0.95 if wet else WET.get(dest, 0.4), dt * 0.05)
		_rain = move_toward(_rain, 0.75 if wet else 0.0, dt * (0.25 if wet else 0.08))
	_restore_hour()

# --- air ---

## Raise the mist and dim the daylight inside, on top of whatever the atmosphere and the world write.
func _air(dt: float) -> void:
	var a := _main.get_node_or_null("atmosphere")
	if a == null or not "env" in a:
		return
	var env: Environment = a.env
	var want := 0.0
	var dim := 0.0
	match state:
		APPROACH:
			want = MIST
			if passage and absf(passage.side) < passage.half[passage.at]:
				dim = smoothstep(4.0, 45.0, passage.entered(Game.car.global_position))
		INSIDE, LANDED:
			dim = smoothstep(0.0, 44.0, passage.to_daylight(passage.at + 3)) if passage.in_tube(passage.at) else 0.0
			want = MIST if state == LANDED else lerpf({"bridge": 0.0070, "forest": 0.0120, "desert": 0.0055, "rain": 0.0090, "tunnel": 0.0085}[passage.scene], 0.0085, dim)
		LEAVING:
			want = MIST * 0.8 * exp(-_left / 150.0) * exp(-_age / 9.0)
	_fog = lerpf(_fog, want, 1.0 - exp(-dt))
	_dim = lerpf(_dim, dim, 1.0 - exp(-dt * 3.0))
	if _fog < 0.00002 and _dim < 0.004 and want < 0.00002:
		for k: StringName in _mine:
			if env.get(k) == _mine[k]:
				env.set(k, _base[k])
		_mine.clear()
		_base.clear()
		return
	var thick := clampf(_fog / MIST, 0.0, 1.0)
	var hor: Vector3 = a.sky_horizon if "sky_horizon" in a else Vector3.ZERO
	var sky := Color(hor.x, hor.y, hor.z) if hor != Vector3.ZERO else env.fog_light_color
	var lamp: Color = Kit.lamp_color * 0.095 + Color(0.014, 0.016, 0.036)
	if is_instance_valid(passage):
		lamp += passage.tint * 0.016
	_put(env, &"fog_density", func(b: float) -> float: return b + _fog)
	_put(env, &"fog_sky_affect", func(b: float) -> float: return lerpf(b, 1.0, smoothstep(0.15, 0.9, thick) * 0.92))
	_put(env, &"fog_aerial_perspective", func(b: float) -> float: return lerpf(b, 0.1, thick))
	_put(env, &"fog_light_color", func(b: Color) -> Color: return b.lerp(sky, 0.75 * thick).lerp(lamp, _dim))
	_put(env, &"ambient_light_energy", func(b: float) -> float: return b * lerpf(1.0, 0.14, _dim))
	Kit.daylight(_base[&"fog_light_color"])
	if is_instance_valid(_veil):
		(_veil.mesh as QuadMesh).material.albedo_color = _base[&"fog_light_color"]

## The value someone else last wrote is the base; ours is laid over it (as film_world.gd does).
func _put(env: Environment, key: StringName, change: Callable) -> void:
	var now: Variant = env.get(key)
	if not _mine.has(key) or now != _mine[key]:
		_base[key] = now
	env.set(key, change.call(_base[key]))
	_mine[key] = env.get(key)
