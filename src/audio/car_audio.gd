extends Node
## Tires, road, wind, rain and soft contacts, quiet enough to sit under music. No engine.
## Buses: World (this node), Radio, Music. The Music bus is only created here, never touched.
const Sounds := preload("res://src/audio/car_sounds.gd")

var volume := 1.0                 ## 0..1, for the menu.
var in_tunnel := 0.0              ## 0 open air .. 1 enclosed, smoothed. Radio reads it.

var _loops := {}                  ## id -> AudioStreamPlayer
var _gain := {}                   ## id -> current linear gain
var _made := {}
var _shots := {}
var _voices: Array[AudioStreamPlayer] = []
var _next := 0
var _lock := Mutex.new()
var _task := -1
var _ready_to_play := false
var _reverb := AudioEffectReverb.new()
var _eq := AudioEffectEQ6.new()
var _probe := 0.0
var _roof := 0.0
var _last_len: Array[float] = [0.3, 0.3, 0.3, 0.3]
var _last_vel := Vector3.ZERO
var _thump_wait := 0.0
var _hit_wait := 0.0
var _slam_wait := 0.0
var _shunt_wait := 0.0
var _clank_wait := 0.0
var _whoosh_wait := 0.0
var _scrape := 0.0
var _traffic: Node
var _living: Node
var _impact_car: Car
var _hush := 0.5
var _echoing := false

static func bus(n: String) -> int:
	var i := AudioServer.get_bus_index(n)
	if i < 0:
		i = AudioServer.bus_count
		AudioServer.add_bus(i)
		AudioServer.set_bus_name(i, n)
		AudioServer.set_bus_send(i, "Master")
	return i

func _ready() -> void:
	bus("Music")
	bus("Radio")
	var w := bus("World")
	_reverb.room_size = 0.78
	_reverb.damping = 0.48
	_reverb.spread = 1.0
	_reverb.hipass = 0.12
	_reverb.dry = 1.0
	_reverb.wet = 0.0
	AudioServer.add_bus_effect(w, _reverb)
	AudioServer.set_bus_effect_enabled(w, 0, false)
	AudioServer.add_bus_effect(w, _eq)
	AudioServer.set_bus_effect_enabled(w, 1, false)
	# A reset or mode change is a jump, not a crash.
	Game.car_reset.connect(func() -> void: _hush = 0.3)
	Game.mode_changed.connect(func(_m: String) -> void: _hush = 0.5)
	for i in 8:
		var p := AudioStreamPlayer.new()
		p.bus = "World"
		add_child(p)
		_voices.append(p)
	var ids := Sounds.LOOPS + Sounds.SHOTS
	_task = WorkerThreadPool.add_group_task(func(i: int) -> void:
		var s := Sounds.make(ids[i])
		_lock.lock()
		_made[ids[i]] = s
		_lock.unlock(), ids.size(), 3, false, "road sounds")

func _start() -> void:
	WorkerThreadPool.wait_for_group_task_completion(_task)
	_task = -1
	for id in Sounds.LOOPS:
		var p := AudioStreamPlayer.new()
		p.stream = _made[id]
		p.bus = "World"
		p.volume_linear = 0.0
		add_child(p)
		_loops[id] = p
		_gain[id] = 0.0
	for id in Sounds.SHOTS:
		_shots[id] = _made[id]
	_made.clear()
	_ready_to_play = true

func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_group_task_completion(_task)

func _process(dt: float) -> void:
	if not _ready_to_play:
		if _task >= 0 and WorkerThreadPool.is_group_task_completed(_task):
			_start()
		return
	var car := Game.car
	if car == null:
		return
	if _traffic == null or not is_instance_valid(_traffic):
		_traffic = get_node_or_null("../traffic")
		if _traffic and _traffic.has_signal("near_pass"):
			_traffic.connect("near_pass", _on_near_pass)
	if _living == null or not is_instance_valid(_living):
		_living = get_node_or_null("../living_world")
	if _impact_car != car:
		if is_instance_valid(_impact_car) and _impact_car.has_signal("impact") and _impact_car.impact.is_connected(_on_car_impact):
			_impact_car.impact.disconnect(_on_car_impact)
		_impact_car = car
		if car.has_signal("impact") and not car.impact.is_connected(_on_car_impact):
			car.impact.connect(_on_car_impact)
	var v := absf(car.speed)
	var k := clampf(v / 45.0, 0.0, 1.3)
	var slide := 0.0
	var contact := 0.0
	for i in 4:
		slide = maxf(slide, car.wheel_slip[i])
		contact += 0.25 if car.wheel_contact[i] else 0.0
	slide *= clampf(car.linear_velocity.length() / 7.0, 0.0, 1.0) * contact
	var wet := Game.wetness
	if _living != null and "tunnel_factor" in _living:
		in_tunnel = clampf(float(_living.tunnel_factor), 0.0, 1.0)
	else:
		in_tunnel = lerpf(in_tunnel, _roof, 1.0 - exp(-dt * 3.0))
	var open := 1.0 - 0.72 * in_tunnel
	_level("road", 0.22 * pow(k, 0.8) * contact * (1.0 - 0.35 * wet) * (1.0 + 0.24 * in_tunnel), 0.75 + 0.45 * k, dt)
	# A breath of air at speed, never a roar: starts late, stays low and does not whistle up.
	_level("wind", 0.055 * smoothstep(0.55, 1.3, k) * open, 0.72 + 0.10 * k, dt)
	_level("skid", 0.20 * slide * slide * (1.0 - 0.7 * wet), 0.84 + 0.16 * clampf(v / 30.0, 0.0, 1.0) + 0.05 * slide, dt)
	_level("scrub", 0.24 * slide * (1.0 - 0.4 * wet), 0.8 + 0.4 * clampf(v / 30.0, 0.0, 1.0), dt)
	_level("spray", (0.13 * k * contact + 0.10 * slide) * smoothstep(0.2, 0.9, wet), 0.85 + 0.3 * k, dt)
	_level("rain", 0.20 * Game.rain * (1.0 - in_tunnel), 1.0, dt)
	_level("tunnel", 0.20 * in_tunnel * (0.28 + 0.72 * k), 0.85 + 0.28 * k, dt)
	_scrape = move_toward(_scrape, 0.0, dt * 3.2)
	if "scrape_level" in car:
		_scrape = maxf(_scrape, float(car.scrape_level) * 0.9)
	_level("scrape", 0.14 * _scrape, 0.88 + 0.22 * clampf(v / 32.0, 0.0, 1.0), dt)
	var b := AudioServer.get_bus_index("World")
	# Switching an effect waits for the audio thread, so use hysteresis and only toggle on change.
	var want_echo := in_tunnel > 0.05 if not _echoing else in_tunnel > 0.02
	if want_echo != _echoing:
		_echoing = want_echo
		AudioServer.set_bus_effect_enabled(b, 0, _echoing)
		AudioServer.set_bus_effect_enabled(b, 1, _echoing)
	if _echoing:
		_reverb.room_size = lerpf(0.68, 0.88, in_tunnel)
		_reverb.damping = lerpf(0.55, 0.34, in_tunnel)
		_reverb.wet = 0.44 * in_tunnel
		_eq.set_band_gain_db(0, 1.5 * in_tunnel)
		_eq.set_band_gain_db(1, 3.6 * in_tunnel)
		_eq.set_band_gain_db(2, 4.2 * in_tunnel)
		_eq.set_band_gain_db(3, 0.6 * in_tunnel)
		_eq.set_band_gain_db(4, -1.6 * in_tunnel)
		_eq.set_band_gain_db(5, -2.8 * in_tunnel)
	AudioServer.set_bus_volume_linear(b, volume)

func _level(id: String, want: float, pitch: float, dt: float) -> void:
	var g: float = lerpf(_gain[id], want, 1.0 - exp(-dt * 9.0))
	_gain[id] = g
	var p: AudioStreamPlayer = _loops[id]
	if g < 0.0008 and want < 0.0008:
		if p.playing:
			p.stop()
		return
	if not p.playing:
		p.play(randf() * 3.9)
	p.volume_linear = g
	p.pitch_scale = maxf(pitch, 0.1)

func _physics_process(dt: float) -> void:
	var car := Game.car
	if not _ready_to_play or car == null or car.freeze:
		_last_vel = Vector3.ZERO
		return
	if _living == null or not is_instance_valid(_living):
		_probe -= dt
		if _probe <= 0.0:
			_probe = 0.15
			var from := car.global_position + Vector3.UP * 1.6
			var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.UP * 14.0, 1)
			_roof = 0.0 if car.get_world_3d().direct_space_state.intersect_ray(q).is_empty() else 1.0
	_thump_wait -= dt
	_hit_wait -= dt
	_slam_wait = maxf(_slam_wait - dt, 0.0)
	_shunt_wait = maxf(_shunt_wait - dt, 0.0)
	_clank_wait = maxf(_clank_wait - dt, 0.0)
	_whoosh_wait = maxf(_whoosh_wait - dt, 0.0)
	var knock := 0.0
	for i in 4:
		knock = maxf(knock, (_last_len[i] - car.wheel_length[i]) / dt)
		_last_len[i] = car.wheel_length[i]
	if _hush <= 0.0 and knock > 0.9 and _thump_wait <= 0.0:
		_thump_wait = 0.12
		_shot("thump", clampf((knock - 0.7) * 0.16, 0.03, 0.30), randf_range(0.9, 1.12))
	# Anything the tires cannot explain (about 2.5 g sideways) is a wall or another car.
	var dv := car.linear_velocity - _last_vel
	_last_vel = car.linear_velocity
	dv -= car.global_basis.y * dv.dot(car.global_basis.y)
	var g := dv.length() / dt
	_hush = maxf(_hush - dt, 0.0)
	if _hush <= 0.0 and g > 60.0 and g < 20000.0 and dv.length() < 40.0 and car.linear_velocity.length() + dv.length() > 1.0:
		_scrape = minf(_scrape + 0.30, 1.0)
		if _hit_wait <= 0.0 and _slam_wait <= 0.0 and _shunt_wait <= 0.0 and dv.length() > 0.8:
			_hit_wait = 0.25
			_shot("bump", clampf(dv.length() * 0.045, 0.05, 0.28), randf_range(0.85, 1.05))

func _on_car_impact(tier: int, intensity: float, _pos: Vector3, _normal: Vector3, _tang: Vector3) -> void:
	if not _ready_to_play or _hush > 0.0:
		return
	var k := clampf(intensity, 0.0, 1.0)
	if tier == Car.ImpactTier.GLANCE:
		_scrape = maxf(_scrape, clampf(0.22 + k * 0.72, 0.22, 0.94))
	elif tier == Car.ImpactTier.TRAFFIC:
		if _shunt_wait <= 0.0:
			_shunt_wait = 0.26
			_hit_wait = 0.28
			_shot("shunt", clampf(0.10 + k * 0.16, 0.10, 0.26), randf_range(0.88, 1.06))
			if k > 0.18:
				_shot("chirp", clampf(0.045 + k * 0.085, 0.045, 0.13), randf_range(0.92, 1.12))
	elif tier == Car.ImpactTier.SLAM:
		if _slam_wait <= 0.0:
			_slam_wait = 0.28
			_hit_wait = 0.30
			_shot("slam", clampf(0.14 + k * 0.19, 0.14, 0.33), randf_range(0.86, 1.04))
			_scrape = maxf(_scrape, 0.35 * k)

func play_clank(speed_mps: float) -> void:
	if not _ready_to_play or _hush > 0.0 or _clank_wait > 0.0:
		return
	_clank_wait = 0.07
	var k := clampf(speed_mps / 32.0, 0.15, 1.0)
	_shot("clank", clampf(0.09 + k * 0.13, 0.09, 0.22), randf_range(0.92, 1.16))

func _shot(id: String, gain: float, pitch := 1.0) -> void:
	var p := _voices[_next]
	_next = (_next + 1) % _voices.size()
	p.stream = _shots[id]
	p.volume_linear = gain
	p.pitch_scale = pitch
	p.play()

func _on_near_pass(_vehicle: Object, speed_diff: float, side: float) -> void:
	if not _ready_to_play or _hush > 0.0 or _whoosh_wait > 0.0:
		return
	_whoosh_wait = 0.5
	var s := clampf(speed_diff / 32.0, 0.2, 1.0)
	var prox := clampf(1.0 - (absf(side) - 1.8) / 5.2, 0.45, 1.0)
	_shot("whoosh_r" if side > 0.0 else "whoosh_l", 0.065 * s * prox, randf_range(0.88, 1.04) + 0.14 * s)
