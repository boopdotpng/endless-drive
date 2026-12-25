extends Node
## Captures GPU verification shots for cockpit rain/wipers, 1986 stereo EQ, high-beams, pop-up wink, and cinematic replay.
var _out := "/tmp/car_immersion_shots"

func _wait_frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	var path := "%s/%s.png" % [_out, name]
	get_viewport().get_texture().get_image().save_png(path)
	print("SHOT ", path)

func _set_demo_music(active: bool) -> void:
	RenderingServer.global_shader_parameter_set(&"music_active", 1.0 if active else 0.0)
	RenderingServer.global_shader_parameter_set(&"music_bass", 0.78 if active else 0.0)
	RenderingServer.global_shader_parameter_set(&"music_mid", 0.62 if active else 0.0)
	RenderingServer.global_shader_parameter_set(&"music_treble", 0.48 if active else 0.0)
	RenderingServer.global_shader_parameter_set(&"music_beat", 0.65 if active else 0.0)
	var img := Image.create_empty(16, 1, false, Image.FORMAT_RF)
	var vals := [0.85, 0.92, 0.78, 0.70, 0.64, 0.80, 0.56, 0.48, 0.62, 0.72, 0.54, 0.42, 0.58, 0.45, 0.36, 0.30]
	for i in 16:
		img.set_pixel(i, 0, Color(vals[i] if active else 0.0, 0.0, 0.0, 1.0))
	Game.spectrum.update(img)

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(_out)
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	await _wait_frames(8)
	if main.has_node("menu"):
		var m: Node = main.get_node("menu")
		if m.has_method("close"):
			m.close()
		elif m.get("_root"):
			m._root.visible = false
		Game.menu_open = false
	main.camera.make_current()
	Game.time_of_day = 21.5
	Game.day_length_min = 0.0
	Game.wetness = 0.95
	Game.rain = 0.85
	if main.has_node("atmosphere"):
		main.get_node("atmosphere").weather_locked = true
	main.start_mode("manhattan")
	while not main.released:
		await _wait_frames(2)
	var car: Car = Game.car
	car.freeze = false
	var vis: CarVisual = null
	for c in car.get_children():
		if c is CarVisual:
			vis = c
	while vis._shown != vis._want:
		await _wait_frames(1)
	if main.has_node("atmosphere"):
		main.get_node("atmosphere").snap()

	# 1. Drive briefly so speed builds and replay buffer fills (~1.5 s), then capture FP rain + wipers + stereo EQ + high-beam!
	car.control_enabled = false
	car.throttle = 0.65
	main.camera.view = 3
	_set_demo_music(true)
	await _wait_frames(95)
	# Wait until wipers are mid-sweep across the driver's windshield so we see both blade & clean arc!
	for i in 60:
		if vis._wiper_u > 0.35 and vis._wiper_u < 0.72:
			break
		await _wait_frames(1)
	await _snap("fp_rain_night_lowbeam")
	vis.flash_highbeam(1.0)
	await _wait_frames(12)
	await _snap("fp_rain_night_highbeam")

	# 2. Trigger cinematic replay of that exact drive!
	var cinema: Node = main.get_node("cinema")
	var ok_rep: bool = cinema.start_replay()
	print("REPLAY_STARTED ", ok_rep, " dur=", cinema.replay.duration(), " shot=", cinema.shot)
	await _wait_frames(35)
	await _snap("replay_cinema_manhattan")
	cinema.stop_replay(false)
	cinema.mode = cinema.OFF
	await _wait_frames(8)

	# 3. Daylight front-quarter shot of Wedge winking its pop-up headlights on high-beam flash!
	_set_demo_music(false)
	Game.time_of_day = 15.5
	Game.rain = 0.0
	Game.wetness = 0.1
	if main.has_node("atmosphere"):
		main.get_node("atmosphere").snap()
	car.throttle = 0.0
	car.brake = 1.0
	car.linear_velocity = Vector3.ZERO
	await _wait_frames(8)
	var cam := Camera3D.new()
	add_child(cam)
	cam.make_current()
	var xf := car.global_transform
	cam.look_at_from_position(xf * Vector3(-2.3, 1.15, -4.1), xf * Vector3(0.0, 0.55, -1.0), Vector3.UP)
	vis.flash_highbeam(1.5)
	await _wait_frames(28)
	await _snap("day_popup_wink")

	get_tree().quit(0)
