extends Node3D
## Directs the camera while the autopilot drives: picks shots that suit the moment, checks
## them against the world before cutting, and lands the cuts on the music.
## Shots live in shots.gd. Tuning knobs are the constants below.

signal cut_made(shot: String, reason: String) ## reason: time, beat, drift, blocked, start, jump

const Shots := preload("res://src/car/cinema/shots.gd")
const Replay := preload("res://src/car/cinema/replay.gd")

const HOLD_CALM := 1.0         ## Hold multiplier with quiet or no music.
const HOLD_LOUD := 0.7         ## ... with loud music.
const MEMORY := 7              ## A shot is not used again for this many cuts.
const HANDBACK := 0.5          ## Seconds to glide back to the player's camera.
const INTRO := 1.8             ## Seconds to glide away from it.
const BLOCKED_MAX := 0.2       ## Cut after the car has been hidden this long.
const BEAT_WAIT := 2.6         ## How long a due cut waits for a beat.
const SPEED_SHAKE := 0.0028    ## Road buzz on body-mounted shots, screen halves.

## Trees have no collision, so in wooded worlds keep this close to the lane (metres).
const VERGE := {"blue_ridge": 6.5, "pch": 10.0, "valley": 8.0, "charlotte": 10.0, "keys": 11.0}

enum {OFF, ON, RETURN}

var mode := OFF
var cam: Camera3D
var shot := ""
var age := 0.0
var hold := 8.0
var log_cuts: Array[Dictionary] = []  ## Filled only when keep_log is set (tests).
var keep_log := false
var locked := false                   ## Stay on this shot (tests).
var only := PackedStringArray()       ## Restrict to these shots (tests, --cinema=a,b).
var replay := Replay.new()
var replaying := false

var _ap: Node
var _music: Node
var _menu: Node
var _main: Node
var _car_vis: CarVisual
var _replay_t := 0.0
var _replay_age := 0.0
var _live := {}
var _c := Shots.Ctx.new()
var _o := Shots.Pose.new()
var _pc := Shots.Ctx.new()            ## Scratch for predictions.
var _po := Shots.Pose.new()
var _def := {}
var _recent: Array[String] = []
var _line := 0.0                      ## Side of the line of action, 0 when neutral.
var _heading := 0.0
var _heading_v := 0.0
var _slope := 0.0
var _vel := Vector3.ZERO
var _lag := Vector3.ZERO
var _lag_v := Vector3.ZERO
var _bend := 0.0
var _lift := 0.0
var _lift_v := 0.0
var _arm := 1.0
var _aim := Vector2.ZERO              ## Smoothed pan and tilt of tripod shots.
var _aim_v := Vector2.ZERO
var _fresh := true                    ## First frame of a shot: no smoothing.
var _hidden := 0.0
var _hidden_traffic := 0.0
var _doomed := 0.0
var _probe := 0.0
var _next := {}                       ## Vetted follow-up: {id, s, k, anchor, at}
var _queue: Array[Dictionary] = []    ## Candidates still to vet.
var _sign := false                    ## The song sign is coming up.
var _scene := {}
var _scene_at := -9.0
var _drift_was := 0
var _drift_due := -1.0
var _traffic: Node
var _cars: Array[Array] = []          ## Nearby traffic: [centre, velocity, half length, half width]
var _cars_at := -9.0
var _clock := 0.0
var _noise := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()
var _blend := 1.0                     ## 1 when no glide is running.
var _from := {}                       ## Pose the glide starts from, relative to the car.
var _beat_prev := 0.0
var _beat_n := 0
var _beat_gap := 9.0
var _bars := PackedFloat32Array([0, 0, 0, 0])
var _energy := 0.0
var _energy_fast := 0.0
var _phrase_hit := false
var _music_breath := 0.0
var _sphere := PhysicsShapeQueryParameters3D.new()
var _ball := SphereShape3D.new()
var _ray := PhysicsRayQueryParameters3D.new()

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam = Camera3D.new()
	cam.name = "lens"
	cam.near = 0.08
	cam.far = 9000.0
	add_child(cam)
	_rng.randomize()
	_noise.seed = _rng.randi()
	_noise.frequency = 1.0
	_noise.fractal_octaves = 2
	_sphere.shape = _ball
	_main = get_parent()
	_ap = _main.get_node_or_null("autopilot")
	_music = _main.get_node_or_null("music")
	_traffic = _main.get_node_or_null("traffic")
	Game.origin_shifted.connect(_on_shift)
	Game.mode_changed.connect(func(_m: String) -> void: _abort_replay(); replay.clear(); _jump())
	Game.car_reset.connect(func() -> void: _abort_replay(); replay.clear(); _jump())
	if _ap:
		_ap.changed.connect(_on_autopilot)
		if _ap.active:
			_on_autopilot(true)

func _on_shift(o: Vector3) -> void:
	cam.global_position += o
	_c.anchor += o
	replay.shift(o)
	if replaying and _live.has("xf"):
		_live.xf.origin += o
	if _next.has("anchor"):
		_next.anchor += o
	for q in _queue:
		if q.has("anchor"):
			q.anchor += o

func _get_car_vis() -> CarVisual:
	var car := Game.car
	if not is_instance_valid(car):
		_car_vis = null
		return null
	if not is_instance_valid(_car_vis) or _car_vis.get_parent() != car:
		_car_vis = null
		for c in car.get_children():
			if c is CarVisual:
				_car_vis = c
				break
	return _car_vis

func _physics_process(dt: float) -> void:
	if replaying or Game.car == null or Game.car.freeze or Game.menu_open:
		return
	if "released" in _main and not _main.released:
		return
	replay.record(dt, Game.car, _get_car_vis())

func start_replay() -> bool:
	if replaying or Game.car == null or Game.world == null or replay.duration() < 0.5:
		return false
	var car := Game.car
	var fm := _main.get_node_or_null("film_mode")
	_live = {
		"xf": car.global_transform,
		"vel": car.linear_velocity,
		"ang": car.angular_velocity,
		"steer": car.steer_angle,
		"wspin": car.wheel_spin.duplicate(),
		"wlen": car.wheel_length.duplicate(),
		"brake": car.brake,
		"hbrake": car.handbrake,
		"throttle": car.throttle,
		"slide": car.slide,
		"rpm": car.rpm,
		"gear": car.gear,
		"speed": car.speed,
		"drift": car.drift_angle,
		"control_enabled": car.control_enabled,
		"freeze": car.freeze,
		"ap_active": _ap != null and _ap.active,
		"film_enabled": fm.enabled if fm else false,
		"film_letterbox": fm.letterbox if fm else false,
		"film_title": fm.title_card if fm else true,
	}
	replaying = true
	if _ap and _ap.active:
		_ap.set_active(false)
	car.replay_playing = true
	car.freeze = true
	car.control_enabled = false
	if fm and not fm.enabled:
		fm.title_card = false
		fm.letterbox = true
		fm.set_enabled(true)
	_replay_t = replay.start_time()
	_replay_age = 0.0
	replay.apply_to(car, _get_car_vis(), _replay_t)
	_begin()
	return true

func stop_replay(menu_opened := false) -> void:
	if not replaying:
		return
	replaying = false
	var vis := _get_car_vis()
	if vis:
		vis.replay_highbeam = -1.0
	var car := Game.car
	if is_instance_valid(car) and not _live.is_empty():
		car.replay_playing = false
		car.freeze = true if menu_opened else _live.freeze
		car.global_transform = _live.xf
		car.linear_velocity = _live.vel
		car.angular_velocity = _live.ang
		PhysicsServer3D.body_set_state(car.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, _live.xf)
		PhysicsServer3D.body_set_state(car.get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, _live.vel)
		PhysicsServer3D.body_set_state(car.get_rid(), PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, _live.ang)
		car.steer_angle = _live.steer
		for i in 4:
			car.wheel_spin[i] = _live.wspin[i]
			car.wheel_length[i] = _live.wlen[i]
		car.brake = _live.brake
		car.handbrake = _live.hbrake
		car.throttle = _live.throttle
		car.slide = _live.slide
		car.rpm = _live.rpm
		car.gear = _live.gear
		car.speed = _live.speed
		car.drift_angle = _live.drift
		car.control_enabled = _live.control_enabled
		car.reset_physics_interpolation()
	var fm := _main.get_node_or_null("film_mode")
	if fm and not _live.is_empty():
		fm.title_card = _live.film_title
		fm.letterbox = _live.film_letterbox
		fm.set_enabled(_live.film_enabled)
	var resume_ap: bool = _live.get("ap_active", false) and not menu_opened
	_live = {}
	if resume_ap and _ap:
		_ap.set_active(true)
	elif menu_opened or _menu_open():
		mode = OFF
	elif mode == ON:
		_give_back()

func _abort_replay() -> void:
	if not replaying:
		return
	replaying = false
	var vis := _get_car_vis()
	if vis:
		vis.replay_highbeam = -1.0
	var car := Game.car
	if is_instance_valid(car):
		car.replay_playing = false
		car.control_enabled = _live.get("control_enabled", true)
	var fm := _main.get_node_or_null("film_mode")
	if fm and not _live.is_empty():
		fm.title_card = _live.film_title
		fm.letterbox = _live.film_letterbox
		fm.set_enabled(_live.film_enabled)
	_live = {}
	mode = OFF
	if not _menu_open() and _main and _main.camera:
		_main.camera.make_current()

func _replay_trigger_pressed() -> bool:
	if InputMap.has_action("replay") and Input.is_action_just_pressed("replay"):
		return true
	if InputMap.has_action("music_mod") and InputMap.has_action("back"):
		if Input.is_action_pressed("music_mod") and Input.is_action_just_pressed("back"):
			return true
	return false

func _wants_replay_exit() -> bool:
	if InputMap.has_action("replay") and Input.is_action_just_pressed("replay"):
		return true
	if InputMap.has_action("back") and Input.is_action_just_pressed("back"):
		return true
	if InputMap.has_action("menu") and Input.is_action_just_pressed("menu"):
		return true
	if _replay_age < 0.25:
		return false
	for a: StringName in [&"throttle", &"brake", &"handbrake"]:
		if InputMap.has_action(a) and Input.get_action_strength(a) > 0.28:
			return true
	if _replay_age > 0.35 and InputMap.has_action("steer_left") and InputMap.has_action("steer_right"):
		if absf(Input.get_axis("steer_left", "steer_right")) > 0.55:
			return true
	return false

func _menu_open() -> bool:
	if _menu == null:
		_menu = _main.get_node_or_null("menu")
	return _menu != null and (_menu.is_overlay_open() if _menu.has_method("is_overlay_open") else (_menu._root != null and _menu._root.visible))

func _on_autopilot(on: bool) -> void:
	if replaying:
		return
	if on:
		_begin()
	elif mode == ON:
		if _menu_open():
			mode = OFF
		else:
			_give_back()

func _begin() -> void:
	mode = ON
	_recent.clear()
	_next = {}
	_queue.clear()
	_line = 0.0
	_drift_was = 0
	_drift_due = -1.0
	var was := get_viewport().get_camera_3d()
	if was and was != cam and Game.car:
		_remember(was)
		if _from.d > 25.0 or _from.y < 0.2:
			_blend = 1.0          ## Not a view worth leaving gently (still loading).
	_take({id = "low_rear" if only.is_empty() else only[0], s = 1.0, k = 1.0, anchor = Vector3.ZERO}, "start")

## The car was moved: start over from a clean cut.
func _jump() -> void:
	if mode == RETURN:
		mode = OFF
		if not _menu_open():
			_main.camera.make_current()
	elif mode == ON:
		_blend = 1.0
		_next = {}
		_queue.clear()
		_take({id = "safe", s = 1.0, k = 1.0, anchor = Vector3.ZERO}, "jump")

# --- handing over to and from the player's camera ---

## Store a camera as heading, distance and height around the car, so a glide swings around it.
func _remember(k: Camera3D) -> void:
	var t := Game.car.get_global_transform_interpolated()
	var d := k.global_position - t.origin
	_from = {a = atan2(d.x, d.z), d = Vector2(d.x, d.z).length(), y = d.y, q = k.global_basis.get_rotation_quaternion(), fov = k.fov}
	_blend = 0.0

func _give_back() -> void:
	mode = RETURN
	_remember(cam)
	var want: Vector3 = _main.camera.global_position - Game.car.global_position
	var turn := absf(wrapf(atan2(want.x, want.z) - _from.a, -PI, PI))
	if _from.d > 14.0 or turn > 1.9 or Shots.S[shot].get("free", false):
		# Too far to fly politely: cut behind the car and settle in.
		_from = {a = atan2(want.x, want.z), d = Vector2(want.x, want.z).length() * 1.4, y = want.y * 1.25,
			q = _main.camera.global_basis.get_rotation_quaternion(), fov = _main.camera.fov - 6.0}

## Write the camera, part way from the stored pose to (pos, q, fov).
func _apply(pos: Vector3, q: Quaternion, fov: float, w: float) -> void:
	if w < 1.0:
		var o := Game.car.get_global_transform_interpolated().origin
		var d := pos - o
		var a: float = _from.a + wrapf(atan2(d.x, d.z) - _from.a, -PI, PI) * w
		var r := lerpf(_from.d, Vector2(d.x, d.z).length(), w)
		pos = o + Vector3(sin(a) * r, lerpf(_from.y, d.y, w), cos(a) * r)
		q = (_from.q as Quaternion).slerp(q, w)
		fov = lerpf(_from.fov, fov, w)
		var hit := _cast(o + Vector3.UP, pos, 1)
		if not hit.is_empty():
			pos = hit.position + hit.normal * 0.2
	cam.global_transform = Transform3D(Basis(q), pos)
	cam.fov = fov

# --- every frame ---

func _process(dt: float) -> void:
	_clock += dt
	if replaying:
		if _menu_open() or Game.menu_open:
			stop_replay(true)
			return
		if _wants_replay_exit():
			stop_replay(false)
		else:
			_replay_age += dt
			_replay_t += dt
			if _replay_t >= replay.end_time():
				stop_replay(false)
			elif Game.car:
				replay.apply_to(Game.car, _get_car_vis(), _replay_t)
	elif not Game.menu_open and not _menu_open() and Game.car != null and not Game.car.freeze:
		if _replay_trigger_pressed() and replay.duration() >= 0.5:
			start_replay()
	if mode == OFF or Game.car == null or Game.world == null:
		return
	if _menu_open():
		if mode == RETURN:
			mode = OFF
		return
	if not cam.current:
		cam.make_current()
	if mode == RETURN:
		_blend = minf(_blend + dt / HANDBACK, 1.0)
		var to: Camera3D = _main.camera
		_apply(to.global_position, to.global_basis.get_rotation_quaternion(), to.fov, smoothstep(0.0, 1.0, _blend))
		if _blend >= 1.0:
			mode = OFF
			to.make_current()
		return
	var beat := _listen(dt)
	_follow(dt)
	if not Game.car.freeze or replaying:
		age += dt
		if not locked:
			_direct(dt, beat)
	_c.t = age
	Shots.pose(shot, _c, _o)
	_shoot(dt)

## Track the car: heading, slope, inertia, coming bend.
func _follow(dt: float) -> void:
	var car := Game.car
	var t := car.get_global_transform_interpolated()
	var dir := _travel()
	var want := atan2(-dir.x, -dir.z)
	var soft: float = _def.get("soft", 4.0)
	if _fresh:
		# As if the rig had been following all along.
		_heading = want
		_heading_v = 0.0
		if replaying:
			var was := replay.dir_at(_replay_t - minf(1.5 / soft, 0.8))
			_heading += clampf(wrapf(atan2(-was.x, -was.z) - want, -PI, PI), -0.7, 0.7)
		elif _ap and _ap.path.size() > 4 and not car.freeze:
			var was := _path_dir(_ap.at + 1 - car.linear_velocity.length() * 2.0 / soft / 3.0)
			_heading += clampf(wrapf(atan2(-was.x, -was.z) - want, -PI, PI), -0.7, 0.7)
		_slope = asin(clampf(dir.y, -0.5, 0.5))
		_vel = car.linear_velocity
		_lag = Vector3.ZERO
		_lag_v = Vector3.ZERO
	else:
		var x := wrapf(_heading - want, -PI, PI)
		var r := _damp(x, _heading_v, soft, dt)
		_heading = want + r.x
		_heading_v = r.y
		_slope = lerpf(_slope, asin(clampf(dir.y, -0.5, 0.5)), 1.0 - exp(-dt * 3.0))
	_c.f = Vector3(-sin(_heading) * cos(_slope), sin(_slope), -cos(_heading) * cos(_slope))
	_c.r = Vector3(cos(_heading), 0, -sin(_heading))
	# The camera car needs a moment to match a change of speed.
	_vel = _vel.lerp(car.linear_velocity, 1.0 - exp(-dt * 1.6))
	var slip := (car.linear_velocity - _vel) * -0.16
	slip.y = 0.0
	for i in 3:
		var r := _damp(_lag[i] - slip[i], _lag_v[i], 5.0, dt)
		_lag[i] = slip[i] + r.x
		_lag_v[i] = r.y
	_c.car = t
	_c.p = t.origin
	_c.v = car.linear_velocity.length()
	_c.spec = car.spec
	var want_bend := replay.bend_at(_replay_t + 0.75) if replaying else (_bend_at(_ap.at + 6) if _ap else 0.0)
	_bend = lerpf(_bend, want_bend, 1.0 - exp(-dt * 1.2)) if not _fresh else want_bend
	_c.bend = _bend

func _travel() -> Vector3:
	if replaying:
		return replay.dir_at(_replay_t)
	var car := Game.car
	var nose := -car.global_basis.z
	if _ap and _ap.path.size() > 4:
		nose = _path_dir(_ap.at)
	var v := car.linear_velocity
	var k := smoothstep(2.0, 6.0, v.length())
	return (nose * (1.0 - k) + v.normalized() * k).normalized() if k > 0.0 else nose

## Turn the pose into a camera: framing, operator noise, ground clearance.
func _shoot(dt: float) -> void:
	var mount: bool = _def.get("mount", false)
	var fixed: bool = _def.get("fixed", false)
	var pos := _o.pos
	var ndc := _o.ndc
	if not mount and not fixed:
		pos += _lag
		# Calm musical dolly drift during Auto/Watch and Replay when music is active.
		if _music_breath > 0.005 and shot != "safe":
			var to_car := _o.aim - pos
			if to_car.length_squared() > 9.0:
				pos += to_car.normalized() * (_music_breath * 0.18)
	# Operator noise lives in screen space, so it feels the same through any lens.
	var hand: float = _def.hand
	var w := _clock * 0.55
	ndc += Vector2(_noise.get_noise_1d(w), _noise.get_noise_1d(w + 91.0)) * hand * 2.4
	if mount:
		var buzz := SPEED_SHAKE * clampf(_c.v / 25.0, 0.0, 1.3)
		ndc += Vector2(_noise.get_noise_1d(_clock * 6.0 + 300.0), _noise.get_noise_1d(_clock * 7.0 + 700.0)) * buzz * 2.0
	elif not fixed:
		pos += Vector3(_noise.get_noise_1d(w * 0.6 + 20.0), _noise.get_noise_1d(w * 0.6 + 50.0) * 0.5, _noise.get_noise_1d(w * 0.6 + 80.0)) * clampf(pos.distance_to(_c.p) * 0.02, 0.02, 0.4)
	if shot == "safe":
		var from := _c.p + Vector3.UP * 1.1
		var hit := _cast(from, pos, 1)
		var reach := 1.0 if hit.is_empty() else maxf(from.distance_to(hit.position) - 0.3, 0.8) / from.distance_to(pos)
		_arm = reach if reach < _arm or _fresh else lerpf(_arm, reach, 1.0 - exp(-dt * 2.0))
		pos = from.lerp(pos, _arm)
	elif not _def.get("free", false):
		pos.y += _clearance(pos, dt, 0.1 if mount else 0.26)
	var aspect := get_viewport().get_visible_rect().size.aspect()
	var fov := _o.fov - _music_breath * 1.35
	var b := _frame(pos, _o.aim, ndc, fov, aspect, _o.up, fixed, dt)
	if _o.roll != 0.0:
		b = b * Basis(Vector3.BACK, _o.roll)
	if _blend < 1.0:
		_blend = minf(_blend + dt / INTRO, 1.0)
	_apply(pos, b.get_rotation_quaternion(), fov, smoothstep(0.0, 1.0, _blend))
	_fresh = false

## A basis that puts `aim` at `ndc` on screen with a level horizon.
func _frame(pos: Vector3, aim: Vector3, ndc: Vector2, fov: float, aspect: float, up: Vector3, pan: bool, dt: float) -> Basis:
	var d := aim - pos
	var half := tan(deg_to_rad(fov) * 0.5)
	var ax := atan(ndc.x * half * aspect)
	var ay := atan(ndc.y * half)
	if up != Vector3.UP:
		return Basis.looking_at(d, up) * Basis(Vector3.UP, ax) * Basis(Vector3.RIGHT, -ay)
	var want := Vector2(atan2(-d.x, -d.z) + ax, atan2(d.y, Vector2(d.x, d.z).length()) - ay)
	if pan:
		# A person on a tripod: quick, but a little late when the car whips past.
		if _fresh:
			_aim = want
			_aim_v = Vector2.ZERO
		else:
			var om := 11.0 if shot == "whoosh" else 20.0
			var x := _damp(wrapf(_aim.x - want.x, -PI, PI), _aim_v.x, om, dt)
			var y := _damp(_aim.y - want.y, _aim_v.y, om, dt)
			_aim = Vector2(want.x + x.x, want.y + y.x)
			_aim_v = Vector2(x.y, y.y)
		want = _aim
	return Basis(Vector3.UP, want.x) * Basis(Vector3.RIGHT, want.y)

## Extra height needed to stay above the ground, eased.
func _clearance(pos: Vector3, dt: float, room: float) -> float:
	var hit := _cast(pos + Vector3.UP * 0.9, pos + Vector3.DOWN * 1.5, 1)
	var need := 0.0
	if not hit.is_empty():
		need = maxf(hit.position.y + room - pos.y, 0.0)
	if _fresh:
		_lift = need
		_lift_v = 0.0
	else:
		var r := _damp(_lift - need, _lift_v, 9.0, dt)
		_lift = maxf(need + r.x, need - room * 0.5)
		_lift_v = r.y
	return _lift

# --- directing ---

func _direct(dt: float, beat: bool) -> void:
	if _clock - _scene_at > 0.4:
		_read_scene()
	_watch(dt)
	_scout()
	_mind_sign()
	var st: int = (2 if replay.sliding_at(_replay_t) else 0) if replaying else (_ap.state if _ap else 0)
	var into := (st == 1 or st == 2) and not (_drift_was == 1 or _drift_was == 2)
	_drift_was = st
	if into and age > 3.2 and Shots.drift_weight(shot) < 0.9:
		_drift_due = 0.45
		_next = {}
		_queue.clear()
	if _drift_due > 0.0:
		_drift_due -= dt
		if beat or _drift_due <= 0.0:
			_drift_due = -1.0
			_cut("drift")
			return
	if _hidden > BLOCKED_MAX or _hidden_traffic > 0.7:
		_cut("blocked")
		return
	if _doomed > 0.0:
		_doomed -= dt
		if (beat and age > 1.5) or _doomed <= 0.0:
			_cut("blocked")
			return
	if _next.is_empty():
		return
	# Never leave in the middle of a slide unless the shot has run its course.
	if (st == 1 or st == 2) and age < hold + 3.0 and age < 13.0:
		return
	# Musical phrase / drop transition: if music hits a major phrase boundary after a solid hold, cut right on it.
	if _music_on() and _phrase_hit and age >= maxf(hold * 0.64, 3.4):
		_cut("beat")
		return
	if age < hold - 0.8:
		return
	var late := age - (hold - 0.8)
	if _music_on():
		var down := _beat_n % 4 == _downbeat()
		var phrase_bar := _beat_n % 8 == _downbeat() or _phrase_hit
		if beat and (phrase_bar or (down and late > BEAT_WAIT * 0.35) or late > BEAT_WAIT * 0.75):
			_cut("beat")
		elif late > BEAT_WAIT + 0.8:
			_cut("time")
	elif late > 0.8:
		_cut("time")

## While the roadside song sign wants to be read, get to a view down the road and stay there.
func _mind_sign() -> void:
	var sign := _main.get_node_or_null("song_sign")
	var want: bool = sign != null and sign.has_method("wants_view") and sign.wants_view()
	if want != _sign:
		_sign = want
		_next = {}
		_queue.clear()
	if not want or (not replaying and _ap != null and _ap.state != 0) or (replaying and replay.sliding_at(_replay_t)):
		return                       ## A slide in progress keeps its shot.
	if Shots.FORWARD.has(shot):
		hold = clampf(age + 1.5, hold, 14.0)
	elif age > 2.5:
		hold = minf(hold, age + 0.8)

func _music_on() -> bool:
	return _music != null and _music.playing and _music.connected and _beat_gap < 2.5

## True on the frame a beat arrives. Also learns which beat of four carries the most bass & detects phrases.
func _listen(dt: float) -> bool:
	_beat_gap += dt
	_phrase_hit = false
	if _music == null or not _music.playing or not _music.connected:
		_energy = lerpf(_energy, 0.0, 1.0 - exp(-dt * 0.5))
		_energy_fast = lerpf(_energy_fast, 0.0, 1.0 - exp(-dt * 2.5))
		_music_breath = lerpf(_music_breath, 0.0, 1.0 - exp(-dt * 2.5))
		return false
	var sum := 0.0
	for b: float in _music.bands:
		sum += b
	var inst := sum / maxf(_music.bands.size(), 1.0)
	_energy = lerpf(_energy, inst, 1.0 - exp(-dt * 0.35))
	_energy_fast = lerpf(_energy_fast, inst, 1.0 - exp(-dt * 2.6))
	var bass: float = (float(_music.bands[0]) + float(_music.bands[1]) + float(_music.bands[2])) / 3.0 if _music.bands.size() >= 3 else inst
	var breath_target: float = clampf(bass * 0.65 + float(_music.beat) * 0.35, 0.0, 1.0)
	_music_breath = lerpf(_music_breath, breath_target, 1.0 - exp(-dt * 3.0))
	var now: float = _music.beat
	var hit := now > _beat_prev + 0.15 and now > 0.5 and _beat_gap > 0.2
	_beat_prev = now
	if hit:
		_beat_gap = 0.0
		_beat_n += 1
		for i in 4:
			_bars[i] *= 0.94
		_bars[_beat_n % 4] += (_music.bands[0] + _music.bands[1]) * 0.5 * now
		if _beat_n % 4 == _downbeat():
			var surge := (_energy_fast - _energy) > 0.13
			_phrase_hit = (_beat_n % 16 == _downbeat()) or surge
	return hit

func _downbeat() -> int:
	var best := 0
	for i in 4:
		if _bars[i] > _bars[best] * 1.03:
			best = i
	return best

func _cut(reason: String) -> void:
	var pick := {}
	if reason == "drift":
		_queue = _rank(true)
	elif _next.is_empty() and _queue.is_empty():
		_queue = _rank(false)
	if not _next.is_empty() and _vet(_next):
		pick = _next
	var tries := 0
	while pick.is_empty() and not _queue.is_empty() and tries < 5:
		tries += 1
		var q: Dictionary = _queue.pop_front()
		if _vet(q):
			pick = q
	if pick.is_empty():
		if reason == "drift":
			_queue.clear()
			return                     ## Nothing better than what we have.
		pick = {id = "safe", s = 1.0, k = 1.0, anchor = Vector3.ZERO}
	_take(pick, reason)

func _take(q: Dictionary, reason: String) -> void:
	if keep_log:
		log_cuts.append({note = "%.2f %.2f %.2f" % [_hidden, _hidden_traffic, _doomed], at = _clock, from = shot, held = age, to = q.id, why = reason, line = _line, s = q.s})
	if shot != "" and Game.car:
		var d := cam.global_position - Game.car.global_position
		var x := d.normalized().dot(_c.r)
		_line = signf(x) if absf(x) > 0.28 else 0.0
	shot = q.id
	_def = Shots.S[shot]
	_c.s = q.s
	_c.k = q.k
	_c.anchor = q.anchor
	age = 0.0
	var h: Array = _def.hold
	hold = clampf(lerpf(h[0], h[1], _rng.randf_range(0.35, 1.0)) * lerpf(HOLD_CALM, HOLD_LOUD, smoothstep(0.15, 0.55, _energy)), minf(h[0], 5.0), 14.0)
	_fresh = true
	_hidden = 0.0
	_hidden_traffic = 0.0
	_doomed = 0.0
	_probe = 0.4
	_arm = 1.0
	_next = {}
	_queue.clear()
	if shot != "safe":
		_recent.push_front(shot)
		if _recent.size() > MEMORY:
			_recent.pop_back()
	cut_made.emit(shot, reason)

## Is the car visible now, and will it be in a moment?
func _watch(dt: float) -> void:
	if _def.get("free", false):
		return
	var eye := cam.global_position
	var top := _c.p + Vector3.UP * 0.9
	if shot != "safe" and age > 0.05:
		_hidden = _hidden + dt if _is_blocked(top, eye) else maxf(_hidden - dt * 2.0, 0.0)
		_note_traffic()
		var since := _clock - _cars_at
		var veil := not _cast(top, eye, 4).is_empty() or _traffic_between(_c.p, eye, since)
		if _traffic_hits(eye, since, 0.3) and not _def.get("mount", false):
			_hidden = 1.0
		_hidden_traffic = _hidden_traffic + dt if veil else maxf(_hidden_traffic - dt, 0.0)
		if not _def.get("mount", false):
			_ball.radius = 0.3
			_sphere.transform.origin = eye
			_sphere.collision_mask = 4
			if not get_world_3d().direct_space_state.intersect_shape(_sphere, 1).is_empty():
				_hidden = 1.0
	if _def.get("fixed", false):
		# The tripod is done once the car has gone by.
		var past := (_c.p - eye).dot(_c.f)
		if past > lerpf(14.0, 34.0, smoothstep(8.0, 25.0, _c.v)) * (0.6 if shot == "whoosh" else 1.0):
			hold = minf(hold, maxf(age, 4.5))
		return
	_probe -= dt
	if _probe <= 0.0 and _doomed <= 0.0 and shot != "safe":
		_probe = 0.15
		_note_traffic()
		_c.t = age
		for tau: float in [0.5, 0.9]:
			if not _will_see({id = shot, s = _c.s, k = _c.k, anchor = _c.anchor}, tau, age + tau):
				_doomed = tau - 0.1
				break

## Keep one tested follow-up ready, a little work per frame.
func _scout() -> void:
	if age < hold - 2.2 and _doomed <= 0.0 and _hidden <= 0.0 and _hidden_traffic <= 0.2:
		return
	if not _next.is_empty():
		if _clock - _next.at > 0.5:
			if _vet(_next):
				_next.at = _clock
			else:
				_next = {}
		return
	if _queue.is_empty():
		var drifting: bool = replay.sliding_at(_replay_t) if replaying else (_ap != null and (_ap.state == 1 or _ap.state == 2))
		_queue = _rank(drifting)
	if _queue.is_empty():
		return
	var q: Dictionary = _queue.pop_front()
	if _vet(q):
		q.at = _clock
		_next = q
	elif _queue.is_empty() and age > hold + 2.0:
		_next = {id = "safe", s = 1.0, k = 1.0, anchor = Vector3.ZERO, at = _clock}

## Candidates in the order to try them: a weighted shuffle of what suits the scene.
func _rank(drift: bool) -> Array[Dictionary]:
	if _scene.is_empty():
		_read_scene()
	var bag: Array[Array] = []
	for id: String in Shots.S:
		if id == "safe" or (not only.is_empty() and not only.has(id)):
			continue
		if _recent.has(id) and only.size() != 1:
			if only.is_empty() or _recent.find(id) == 0:
				continue
		if (id == "dash" and _recent.has("hood")) or (id == "hood" and _recent.has("dash")):
			continue                 ## Too alike to use near each other.
		var w := Shots.drift_weight(id) if drift else Shots.weight(id, _scene)
		if _scene.soon and not drift:
			w *= 0.6 + 0.6 * Shots.drift_weight(id)   ## A slide is coming: be in a place to see it.
		if _sign and not drift:
			w = maxf(w, 0.3) * 4.0 if Shots.FORWARD.has(id) else w * 0.05
		if not only.is_empty():
			w = maxf(w, 1.0)
		if w > 0.01:
			bag.append([pow(_rng.randf(), 1.0 / w), id])
	bag.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var out: Array[Dictionary] = []
	for e in bag.slice(0, 8):
		var id: String = e[1]
		var sides: Array[float] = [1.0]
		if Shots.S[id].get("sided", false):
			var first := _line if _line != 0.0 else (1.0 if _rng.randf() < 0.5 else -1.0)
			sides.assign([first] if _line != 0.0 else [first, -first])
			if id == "corner" or id.begins_with("drift"):
				# The outside of the bend, or the inside for drift_in and drift_nose.
				var o := -signf(_scene.turn)
				if id == "drift_in" or id == "drift_nose":
					o = -o
				if _line != 0.0 and o != _line:
					continue
				sides.assign([o])
		for s in sides:
			for k: float in Shots.S[id].reach:
				out.append({id = id, s = s, k = k, anchor = Vector3.ZERO})
	return out

## Would this shot work if we cut to it now?
func _vet(q: Dictionary) -> bool:
	var d: Dictionary = Shots.S[q.id]
	_note_traffic()
	var veiled := 0
	if d.get("free", false):
		return true
	if d.get("fixed", false) and not _place(q):
		return false
	var taus: Array[float] = [0.0, 0.8, 1.6, 2.5, 3.5, 4.6]
	for i in taus.size():
		if not _will_see(q, taus[i], taus[i], 0.0 if d.get("mount", false) else 0.3):
			return false
		if i == 0 and _too_similar():
			return false
		veiled += 1 if _traffic_between(_pc.p, _po.pos, taus[i]) else 0
		if veiled > (0 if (q.id as String).begins_with("tele") else 1):
			return false
	return true

func _note_traffic() -> void:
	if _traffic == null or _clock - _cars_at < 0.2:
		return
	_cars_at = _clock
	_cars.clear()
	var here := Game.car.global_position
	for v in _traffic.vehicles:
		var at: Vector3 = v.global_position
		if not v.is_player and at.distance_squared_to(here) < 22500.0:
			_cars.append([at, v.velocity, v.length * 0.5, v.half_w])

## Would a vehicle be within `room` metres of the lens tau seconds from now?
func _traffic_hits(eye: Vector3, tau: float, room: float) -> bool:
	for v in _cars:
		var vel: Vector3 = v[1]
		var d: Vector3 = eye - (v[0] as Vector3) - vel * tau
		if absf(d.y) > 3.0:
			continue
		var f := vel.normalized() if vel.length_squared() > 1.0 else Vector3.ZERO
		var along: float = maxf(absf(d.dot(f)) - (v[2] if f != Vector3.ZERO else 0.0), 0.0)
		var side: float = (d - f * d.dot(f)).length() - (v[3] if f != Vector3.ZERO else v[2])
		if along < room and side < room:
			return true
	return false

## Would a vehicle hide the car from a low camera?
func _traffic_between(car: Vector3, eye: Vector3, tau: float) -> bool:
	if eye.y - car.y > 3.0:
		return false
	for v in _cars:
		var p: Vector3 = v[0] + v[1] * tau
		var near := Geometry3D.get_closest_point_to_segment(p, car, eye)
		if Vector2(near.x - p.x, near.z - p.z).length() < 1.2 and absf(near.y - p.y) < 2.5:
			return true
	return false

## Thirty-degree rule: a cut must change angle or size clearly. Uses the last prediction.
func _too_similar() -> bool:
	if shot == "" or _def.get("free", false):
		return false
	var a := cam.global_position - _c.p
	var b := _po.pos - _pc.p
	if a.angle_to(b) > 0.5:
		return false
	var size := (a.length() * tan(deg_to_rad(cam.fov) * 0.5)) / (b.length() * tan(deg_to_rad(_po.fov) * 0.5))
	return size < 1.7 and size > 0.59

## Predict the shot tau seconds from now and test it, with `spare` metres of margin. Leaves the prediction in _pc and _po.
func _will_see(q: Dictionary, tau: float, t: float, spare := 0.0) -> bool:
	var car := Game.car
	var d: Dictionary = Shots.S[q.id]
	if replaying:
		var ft := _replay_t + tau
		var s := replay.sample_pose(ft)
		_pc.car = s.xf
		_pc.p = (s.xf as Transform3D).origin
		_pc.f = replay.dir_at(ft - minf(1.5 / float(d.soft), 0.7))
		_pc.r = Vector3(-_pc.f.z, 0, _pc.f.x).normalized()
		_pc.v = (s.vel as Vector3).length()
		_pc.t = t
		_pc.s = q.s
		_pc.k = q.k
		_pc.anchor = q.anchor
		_pc.bend = replay.bend_at(ft + 0.75)
		_pc.spec = car.spec
	else:
		var v := car.linear_velocity.length()
		var i: float = _ap.at + v * tau / 3.0
		var here := _path_at(_ap.at)
		var off := car.global_position - here
		if _ap.path.size() < 4:
			off = Vector3.ZERO
		_pc.p = _path_at(i) + off * exp(-tau)
		_pc.f = _path_dir(i + 1.0 - v * 2.0 / float(d.soft) / 3.0)
		_pc.r = Vector3(-_pc.f.z, 0, _pc.f.x).normalized()
		var nose := _path_dir(i)
		_pc.car = Transform3D(Basis.looking_at(nose, Vector3.UP), _pc.p) if tau > 0.0 else car.global_transform
		_pc.v = v
		_pc.t = t
		_pc.s = q.s
		_pc.k = q.k
		_pc.anchor = q.anchor
		_pc.bend = _bend_at(i + 6.0)
		_pc.spec = car.spec
	Shots.pose(q.id, _pc, _po)
	var eye := _po.pos
	var space := get_world_3d().direct_space_state
	# Low cameras ride up over the ground, so test them with that lift applied.
	var hit := _cast(eye + Vector3.UP * 0.9, eye + Vector3.DOWN * 0.3, 1)
	if not hit.is_empty():
		eye.y = maxf(eye.y, hit.position.y + 0.26)
	if spare > 0.0 and VERGE.has(Game.mode) and not _on_verge(eye):
		return false
	var top := _pc.p + Vector3.UP * 0.9
	if _is_blocked(top, eye + (eye - top).normalized() * spare * 2.0):
		return false
	if _traffic_hits(eye, tau, 0.45 + spare * 2.0):
		return false
	_ball.radius = 0.3 + spare
	_sphere.transform.origin = eye + Vector3.UP * (0.08 + spare)
	_sphere.collision_mask = 5 if tau < 0.1 else 1
	return d.get("mount", false) or space.intersect_shape(_sphere, 1).is_empty()

## Is the lens, and the view from it to the car, clear of the trees beside the road?
func _on_verge(eye: Vector3) -> bool:
	var room: float = VERGE[Game.mode]
	for k: float in [1.0, 0.6, 0.3]:
		var p := _pc.p.lerp(eye, k)
		var best := INF
		if replaying:
			for step in range(-4, 16):
				var rp := replay.pos_at(_replay_t + step * 0.4)
				var d := rp - p
				best = minf(best, d.x * d.x + d.z * d.z)
		else:
			for j in range(maxi(_ap.at - 14, 0), mini(_ap.at + 60, _ap.path.size())):
				var d: Vector3 = _ap.path[j] - p
				best = minf(best, d.x * d.x + d.z * d.z)
		if best > room * room:
			return false
	return true

## Put a tripod beside the road ahead. False if there is no good spot.
func _place(q: Dictionary) -> bool:
	if replaying:
		var ahead_t := 2.8 if q.id == "whoosh" else 3.2
		if _replay_t + ahead_t > replay.end_time() - 0.6:
			return false
		var side: float = (2.5 if q.id == "whoosh" else (9.5 if q.id == "corner" else 7.5)) * float(q.k)
		var high: float = 0.27 if q.id == "whoosh" else (0.75 if q.id == "corner" else 1.35)
		var p := replay.pos_at(_replay_t + ahead_t)
		var f := replay.dir_at(_replay_t + ahead_t)
		var a: Vector3 = p + Vector3(-f.z, 0, f.x).normalized() * (side * q.s)
		var hit := _cast(a + Vector3.UP * 4.0, a + Vector3.DOWN * 3.0, 1)
		if hit.is_empty() or hit.normal.y < 0.7 or absf(hit.position.y - p.y) > 2.4:
			return false
		q.anchor = hit.position + Vector3.UP * high
		return true
	if _ap.path.size() < 30:
		return false
	var v := maxf(Game.car.linear_velocity.length(), 5.0)
	var ahead := clampf(v * 3.4, 26.0, 95.0)
	var side := 7.5
	var high := 1.35
	match q.id:
		"whoosh":
			ahead = clampf(v * 3.0, 24.0, 80.0)
			side = 2.5
			high = 0.27
		"corner":
			if not _scene.corner:
				return false
			ahead = _scene.corner_at * 3.0 - _scene.corner_from * 3.0 + 7.0
			side = 9.5
			high = 0.75
			if ahead < v * 1.6:
				return false
	side *= q.k
	var i: float = _ap.at + ahead / 3.0
	if i > _ap.path.size() - 3:
		return false
	var p := _path_at(i)
	var f := _path_dir(i)
	var a: Vector3 = p + Vector3(-f.z, 0, f.x).normalized() * (side * q.s)
	var hit := _cast(a + Vector3.UP * 4.0, a + Vector3.DOWN * 3.0, 1)
	if hit.is_empty() or hit.normal.y < 0.7 or absf(hit.position.y - p.y) > 2.4:
		return false
	q.anchor = hit.position + Vector3.UP * high
	return true

## What is around the car: speed, road shape, openness, light.
func _read_scene() -> void:
	_scene_at = _clock
	var at: int = _ap.at if _ap else 0
	var worst := 0.0
	var corner := -1
	var turn := 0.0
	if replaying:
		for step in range(1, 16):
			var b := replay.bend_at(_replay_t + step * 0.35)
			worst = maxf(worst, absf(b))
			if absf(b) > 0.016 and corner < 0:
				corner = step
				turn = signf(b)
		if replay.sliding_at(_replay_t):
			turn = signf(replay.bend_at(_replay_t + 0.3))
	else:
		for j in range(2, 36):
			var b := _bend_at(at + j)
			worst = maxf(worst, absf(b))
			if absf(b) > 0.016 and corner < 0:
				corner = at + j
				turn = signf(b)
		if _ap and _ap.state != 0:
			turn = signf(_bend_at(at + 2))
	var p := Game.car.global_position + Vector3.UP * 1.5
	var free := 0.0
	for j in 8:
		var a := TAU * j / 8.0
		free += 0.125 if _cast(p, p + Vector3(sin(a) * 40.0, 18.0, cos(a) * 40.0), 1).is_empty() else 0.0
	var roof := 0.0
	for j: int in [0, 8, 16]:
		var q := (replay.pos_at(_replay_t + j * 0.15) if replaying else _path_at(at + j)) + Vector3.UP * 1.0
		roof += 0.0 if _cast(q, q + Vector3.UP * 13.0, 1).is_empty() else 0.334
	var h := Game.time_of_day
	var has_corner := corner > 2 if replaying else corner > at + 5
	var soon := (corner > 0 and corner * 0.35 < 3.5) if replaying else (corner > at and (corner - at) * 3.0 < Game.car.linear_velocity.length() * 4.0)
	_scene = {
		v = Game.car.linear_velocity.length(),
		straight = 1.0 - smoothstep(0.002, 0.009, worst),
		corner = has_corner, corner_at = corner, corner_from = at, turn = turn if turn != 0.0 else 1.0,
		soon = soon,
		open = free, roof = minf(roof, 1.0),
		night = Game.night_amount(), wet = Game.wetness,
		golden = maxf(1.0 - absf(h - 18.4) / 1.6, 1.0 - absf(h - 6.4) / 1.2) if h > 5.0 and h < 20.5 else 0.0,
	}
	_scene.golden = maxf(_scene.golden, 0.0)

# --- small helpers ---

## One step of a critically damped spring towards zero. Returns (offset, velocity).
static func _damp(x: float, v: float, omega: float, dt: float) -> Vector2:
	var e := exp(-omega * dt)
	var k := (v + omega * x) * dt
	return Vector2((x + k) * e, (v - omega * k) * e)

func _path_at(i: float) -> Vector3:
	var path: PackedVector3Array = _ap.path
	if path.size() < 4:
		return Game.car.global_position - Game.car.global_basis.z * (i - _ap.at) * 3.0
	i = clampf(i, 0.0, path.size() - 1.001)
	return path[int(i)].lerp(path[int(i) + 1], fmod(i, 1.0))

func _path_dir(i: float) -> Vector3:
	return (_path_at(i + 1.5) - _path_at(i - 1.5)).normalized() if _ap.path.size() >= 4 else -Game.car.global_basis.z

func _bend_at(i: float) -> float:
	if _ap.path.size() < 8 or i > _ap.path.size() - 5:
		return 0.0
	var a := _path_dir(i - 2.0)
	var b := _path_dir(i + 2.0)
	return -atan2(a.cross(b).y, a.dot(b)) / 12.0

func _cast(a: Vector3, b: Vector3, mask: int) -> Dictionary:
	_ray.from = a
	_ray.to = b
	_ray.collision_mask = mask
	return get_world_3d().direct_space_state.intersect_ray(_ray)

func _is_blocked(car: Vector3, eye: Vector3) -> bool:
	return not _cast(car, eye, 1).is_empty()
