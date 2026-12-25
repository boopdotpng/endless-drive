extends Node3D
## Boots a mode, owns the car, camera and origin shifting.
## CLI after "--": --mode=NAME --shot=FILE.png --at=SECONDS --time=HOUR --wet=0..1
##   --auto (hold throttle) --watch (self-driving) --film[=LOOK] --bench=SECONDS (print frame stats, then quit)
const MapStore := preload("res://src/core/map_store.gd")
const MODES := {
	"lot": "res://src/worlds/test_lot.gd",
	"city": "res://src/worlds/city/endless_city.gd",
	"highway": "res://src/worlds/highway/endless_highway.gd",
	"manhattan": "res://src/worlds/manhattan/manhattan.gd",
	"pch": "res://src/worlds/pch/pch.gd",
	"miami": "res://src/worlds/miami/miami.gd",
	"miami_city": "res://src/worlds/miami/miami_city.gd",
	"keys": "res://src/worlds/keys/keys.gd",
	"dubai": "res://src/worlds/dubai/dubai.gd",
	"tokyo": "res://src/worlds/tokyo/tokyo.gd",
	"vegas": "res://src/worlds/vegas/vegas.gd",
	"sf": "res://src/worlds/sf/sf.gd",
	"valley": "res://src/worlds/valley/valley.gd",
	"charlotte": "res://src/worlds/charlotte/charlotte.gd",
	"blue_ridge": "res://src/worlds/blue_ridge/blue_ridge.gd",
	"london": "res://src/worlds/london/london.gd",
	"paris": "res://src/worlds/paris/paris.gd",
	"hong_kong": "res://src/worlds/hong_kong/hong_kong.gd",
	"riviera": "res://src/worlds/riviera/riviera.gd",
	"alps": "res://src/worlds/alps/alps.gd",
	"cape_town": "res://src/worlds/cape_town/cape_town.gd",
	"rio": "res://src/worlds/rio/rio.gd",
	"sydney": "res://src/worlds/sydney/sydney.gd",
}
## Optional systems, added when their script exists.
const SYSTEMS: Array[String] = [
	"res://src/atmosphere/atmosphere.gd",
	"res://src/traffic/traffic.gd",
	"res://src/audio/car_audio.gd",
	"res://src/audio/radio.gd",
	"res://src/audio/music.gd",
	"res://src/car/rumble.gd",
	"res://src/car/recovery.gd",
	"res://src/car/triggers.gd",
	"res://src/car/autopilot.gd",
	"res://src/car/cinema/cinema.gd",
	"res://src/film/film_mode.gd",
	"res://src/signs/song_sign.gd",
	"res://src/living/living_world.gd",
	"res://src/journey/journey.gd",
	"res://src/ui/menu.gd",
]
const SHIFT_AT := 3000.0

var args := {}
var camera: ChaseCamera
var _clock := 0.0
var released := false
var _frames := PackedFloat32Array()
var _shot := false

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_setup_input()
	if args.has("time"):
		Game.time_of_day = float(args.time)
		Game.day_length_min = 0.0
	if args.has("traffic"):
		Game.traffic_density = float(args.traffic)
	if args.has("wet"):
		Game.wetness = float(args.wet)
	if args.has("bench"):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Game.car = Car.new()
	Game.car.apply_spec(CarSpec.find(args.get("car", "wedge")))
	Game.car.add_child(CarVisual.new())
	add_child(Game.car)
	camera = ChaseCamera.new()
	camera.car = Game.car
	add_child(camera)
	camera.make_current()
	camera.set_deferred("view", int(args.get("view", "0")))
	for path in SYSTEMS:
		if ResourceLoader.exists(path):
			var script: GDScript = load(path)
			if script == null or not script.can_instantiate():
				push_warning("Skipped (does not compile): " + path)
				continue
			var s: Node = script.new()
			s.name = path.get_file().get_basename()
			add_child(s)
	if not has_node("atmosphere"):
		_fallback_light()
	var scripted := args.has("mode") or args.has("shot") or args.has("bench")
	var start_m: String = args.get("mode", "lot")
	if not scripted:
		var boot_cfg := ConfigFile.new()
		if boot_cfg.load("user://settings.cfg") == OK:
			var saved_m: String = str(boot_cfg.get_value("world", "mode", "highway"))
			if MODES.has(saved_m) and ResourceLoader.exists(MODES[saved_m]) and MapStore.is_installed(saved_m):
				start_m = saved_m
			else:
				start_m = "highway"
		else:
			start_m = "highway"
	start_mode(start_m)
	if args.has("watch"):
		get_node("autopilot").set_active(true)

func start_mode(mode: String) -> void:
	if not MODES.has(mode) or not ResourceLoader.exists(MODES[mode]):
		push_error("Unknown mode: " + mode)
		return
	if has_node("journey"):
		get_node("journey").abort()
	if Game.world:
		Game.world.queue_free()
	Game.origin_x = 0.0
	Game.origin_z = 0.0
	Game.mode = mode
	Game.world = load(MODES[mode]).new()
	add_child(Game.world)
	Game.world.add_signs(mode)
	released = false
	Game.car.freeze = true
	Game.car.place(Game.world.get_spawn())
	camera.snap()
	Game.mode_changed.emit(mode)

func reset_car() -> void:
	var back: Node = get_node_or_null("recovery")
	var pose: Transform3D = back.pose() if back else Game.world.get_reset(Game.car.global_position)
	if Game.world.has_method("ensure_ground"):
		Game.world.ensure_ground(pose.origin)
	Game.car.place(pose)
	camera.snap()
	Game.car_reset.emit()

func _process(dt: float) -> void:
	if not released:
		if Game.world and Game.world.is_ready_to_drive():
			released = true
			var m := get_node_or_null("menu")
			Game.car.freeze = m != null and (m.is_overlay_open() if m.has_method("is_overlay_open") else m._root.visible)
		return
	_clock += dt
	if (not Game.menu_open and Input.is_action_just_pressed("reset")):
		reset_car()
	if args.has("auto"):
		Game.car.control_enabled = false
		Game.car.throttle = 0.6
	if args.has("shot") and not _shot and _clock > float(args.get("at", "3")):
		_shot = true
		_save_shot()
	if args.has("bench"):
		if _clock > 2.0:
			_frames.append(dt * 1000.0)
		if _clock > 2.0 + float(args.bench):
			_frames.sort()
			var n := _frames.size()
			var sum := 0.0
			for f in _frames:
				sum += f
			print("BENCH mode=%s frames=%d avg=%.2fms p95=%.2fms p99=%.2fms max=%.2fms" % [Game.mode, n, sum / n, _frames[int(n * 0.95)], _frames[int(n * 0.99)], _frames[n - 1]])
			get_tree().quit()

func _physics_process(_dt: float) -> void:
	var p := Game.car.global_position
	if Vector2(p.x, p.z).length() > SHIFT_AT:
		_shift(Vector3(-roundf(p.x), 0, -roundf(p.z)))
	if p.y < -200.0 and released:
		reset_car()

func _shift(offset: Vector3) -> void:
	if Game.world.own_space:   ## Between worlds: the map origin already belongs to the next one.
		get_node("journey").recentre(offset)
		return
	Game.origin_x -= offset.x
	Game.origin_z -= offset.z
	Game.car.global_position += offset
	Game.car.reset_physics_interpolation()
	camera.global_position += offset
	for c in Game.world.get_children():
		if c is Node3D:
			c.position += offset
			c.reset_physics_interpolation()
	Game.world.shift_origin(offset)
	Game.origin_shifted.emit(offset)

func _save_shot() -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(args.shot)
	if not args.has("bench"):
		get_tree().quit()

func _fallback_light() -> void:
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.02, 0.015, 0.05)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.3, 0.3, 0.5)
	e.ssr_enabled = true
	e.glow_enabled = true
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	we.environment = e
	add_child(we)
	var l := DirectionalLight3D.new()
	l.rotation_degrees = Vector3(-50, 40, 0)
	l.light_energy = 0.4
	add_child(l)

func _setup_input() -> void:
	_action("throttle", [KEY_W, KEY_UP], [], JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_action("brake", [KEY_S, KEY_DOWN], [], JOY_AXIS_TRIGGER_LEFT, 1.0)
	_action("steer_left", [KEY_A, KEY_LEFT], [], JOY_AXIS_LEFT_X, -1.0)
	_action("steer_right", [KEY_D, KEY_RIGHT], [], JOY_AXIS_LEFT_X, 1.0)
	_action("air_pitch_up", [], [], JOY_AXIS_LEFT_Y, 1.0)
	_action("air_pitch_down", [], [], JOY_AXIS_LEFT_Y, -1.0)
	_action("handbrake", [KEY_SPACE], [JOY_BUTTON_A])
	_action("reset", [KEY_R], [JOY_BUTTON_Y])
	_action("camera", [KEY_C], [JOY_BUTTON_RIGHT_SHOULDER])
	_action("radio_next", [KEY_G], [])
	_action("music_seek_back", [KEY_COMMA], [])
	_action("music_seek_on", [KEY_PERIOD], [])
	_action("pick", [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE], [JOY_BUTTON_A])
	_action("music_pause", [KEY_M], [])
	_action("music_next", [KEY_N], [])
	_action("music_mod", [], [JOY_BUTTON_LEFT_SHOULDER])
	_action("pad_left", [], [JOY_BUTTON_DPAD_LEFT])
	_action("pad_right", [], [JOY_BUTTON_DPAD_RIGHT])
	_action("pad_up", [], [JOY_BUTTON_DPAD_UP])
	_action("music_prev", [KEY_B], [])
	_action("look_left", [], [], JOY_AXIS_RIGHT_X, -1.0)
	_action("look_right", [], [], JOY_AXIS_RIGHT_X, 1.0)
	_action("look_up", [], [], JOY_AXIS_RIGHT_Y, -1.0)
	_action("look_down", [], [], JOY_AXIS_RIGHT_Y, 1.0)
	_action("auto", [KEY_T], [JOY_BUTTON_X])
	_action("film", [KEY_F], [JOY_BUTTON_DPAD_DOWN])
	_action("look_back", [KEY_V], [JOY_BUTTON_RIGHT_STICK])
	_action("tab_prev", [KEY_Q], [JOY_BUTTON_LEFT_SHOULDER])
	_action("tab_next", [KEY_E], [JOY_BUTTON_RIGHT_SHOULDER])
	_action("watch", [KEY_TAB], [JOY_BUTTON_X])
	_action("next_place", [KEY_J], [JOY_BUTTON_BACK])
	_action("map", [KEY_P], [JOY_BUTTON_TOUCHPAD])
	_action("highbeam", [KEY_H], [JOY_BUTTON_LEFT_STICK])
	_action("roof", [KEY_U], [])
	_action("replay", [KEY_BACKSPACE], [])
	_action("back", [], [JOY_BUTTON_B])
	_action("menu", [KEY_ESCAPE], [JOY_BUTTON_START])

func _action(n: String, keys: Array, buttons: Array, axis := -1, dir := 0.0) -> void:
	InputMap.add_action(n, 0.08)
	for k in keys:
		var e := InputEventKey.new()
		e.physical_keycode = k
		InputMap.action_add_event(n, e)
	for j in buttons:
		var e := InputEventJoypadButton.new()
		e.button_index = j
		InputMap.action_add_event(n, e)
	if axis >= 0:
		var e := InputEventJoypadMotion.new()
		e.axis = axis
		e.axis_value = dir
		InputMap.action_add_event(n, e)
