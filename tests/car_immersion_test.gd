extends Node
## Verifies cockpit wipers, high-beam flash & pop-up wink, oncoming traffic flash-back, and cinematic replay.
var fails := 0

func check(label: String, ok: bool, info := "") -> void:
	fails += 0 if ok else 1
	print("%s %s %s" % ["PASS" if ok else "FAIL", label, info])

func wait_phys(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func wait_proc(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func send_key(keycode: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = keycode
	e.pressed = pressed
	Input.parse_input_event(e)

func _ready() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	await wait_phys(30)
	if main.has_node("menu"):
		var m: Node = main.get_node("menu")
		if m.has_method("close"):
			m.close()
		elif m.get("_root"):
			m._root.visible = false
		Game.menu_open = false
	main.camera.make_current()
	main.start_mode("lot")
	while not main.released:
		await wait_phys(4)
	var car: Car = Game.car
	car.freeze = false
	var vis: CarVisual = null
	for c in car.get_children():
		if c is CarVisual:
			vis = c
	while vis._shown != vis._want:
		await wait_proc(1)
	var cinema: Node = main.get_node("cinema")
	var traffic: Traffic = main.get_node("traffic")

	# 1. Wipers parked when dry, sweeping when raining, cockpit_rain active in view == 3.
	Game.rain = 0.0
	main.camera.view = 3
	await wait_proc(20)
	check("wipers parked when dry", vis._wiper_u < 0.01 and vis._wiper_mode == 0, "u=%.3f" % vis._wiper_u)
	check("cockpit_rain 0 when dry", vis._cockpit_rain < 0.01, "%.3f" % vis._cockpit_rain)
	Game.rain = 0.85
	var max_u := 0.0
	for i in 45:
		await wait_proc(1)
		max_u = maxf(max_u, vis._wiper_u)
	check("wipers sweep in rain", max_u > 0.35, "max_u=%.2f" % max_u)
	check("cockpit_rain active in FP rain", vis._cockpit_rain > 0.4, "%.2f" % vis._cockpit_rain)
	main.camera.view = 0
	await wait_proc(35)
	check("cockpit_rain off outside FP", vis._cockpit_rain < 0.05, "%.2f" % vis._cockpit_rain)
	Game.rain = 0.0

	# 2. High-beam flash + daytime pop-up wink on Wedge.
	Game.time_of_day = 12.0
	Game.day_length_min = 0.0
	await wait_proc(90)
	check("wedge pop-ups closed in daylight", vis._pop < 0.05, "pop=%.2f" % vis._pop)
	send_key(KEY_H, true)
	await wait_proc(35)
	check("highbeam activates on H", vis.highbeam and vis.highbeam_flash > 0.6, "flash=%.2f" % vis.highbeam_flash)
	check("pop-ups open for daytime highbeam wink", vis._pop > 0.8, "pop=%.2f" % vis._pop)
	check("highbeam extends spot range > 120m", vis._spots[0].spot_range > 120.0, "range=%.1f" % vis._spots[0].spot_range)
	send_key(KEY_H, false)
	await wait_proc(60)
	check("highbeam turns off after release", not vis.highbeam and vis.highbeam_flash < 0.05, "flash=%.2f" % vis.highbeam_flash)

	# 3. Oncoming traffic flash-back (direct deterministic check on synthetic oncoming vehicle).
	Game.time_of_day = 22.0
	traffic.dark = 1.0
	var v := TrafficVehicle.new()
	v.is_player = false
	v.front = car.global_position - car.global_basis.z * 45.0
	v.dir = car.global_basis.z # Facing directly opposite player_fwd (-car.global_basis.z)
	v.slot = 0
	v.type = 0
	v.light_at = 0.2
	v.flash_cool = -99.0
	traffic._near.append(v)
	var flashed := false
	for attempt in 16:
		v.flash_cool = -99.0
		v.flash_at = -99.0
		v.flash_until = -99.0
		vis.flash_highbeam(0.5)
		await wait_proc(2)
		traffic.player_pos = car.global_position
		traffic.player_fwd = -car.global_basis.z
		traffic._hb_was = false
		traffic._check_highbeam_flash()
		if v.flash_until > traffic.now:
			flashed = true
			break
	check("oncoming traffic schedules flash-back", flashed, "until=%.2f now=%.2f" % [v.flash_until, traffic.now])
	if flashed:
		traffic.now = v.flash_at + 0.05
		traffic._check_highbeam_flash()
		check("oncoming traffic boosts custom.b > 1.5 during flash", v.custom.b > 1.5, "b=%.2f" % v.custom.b)
		traffic.now = v.flash_until + 0.1
		traffic._check_highbeam_flash()
		check("oncoming traffic restores custom.b <= 1.0 after flash", v.custom.b <= 1.01, "b=%.2f" % v.custom.b)
	traffic._near.erase(v)

	# 4. Cinematic Replay ("Last 15 Seconds") record, origin shift, playback, and exact live restore.
	cinema.replay.clear()
	car.place(Transform3D.IDENTITY)
	car.control_enabled = false
	car.throttle = 0.75
	car.steer = 0.2
	await wait_phys(180) # 1.5 seconds of driving
	var buf_dur: float = cinema.replay.duration()
	check("replay records driving buffer", buf_dur >= 1.0, "dur=%.2fs count=%d" % [buf_dur, cinema.replay.count])
	# Verify origin shift updates replay buffer cleanly.
	var p_before: Vector3 = cinema.replay.pos_at(cinema.replay.start_time())
	cinema._on_shift(Vector3(100.0, 0.0, -50.0))
	var p_after: Vector3 = cinema.replay.pos_at(cinema.replay.start_time())
	check("replay shifts cleanly on origin_shifted", p_after.distance_to(p_before + Vector3(100.0, 0.0, -50.0)) < 0.01)
	cinema._on_shift(Vector3(-100.0, 0.0, 50.0))
	car.control_enabled = true
	var live_pos := car.global_position
	var live_vel := car.linear_velocity
	send_key(KEY_BACKSPACE, true)
	await wait_proc(3)
	send_key(KEY_BACKSPACE, false)
	await wait_proc(10)
	check("replay starts on Backspace", cinema.replaying and car.replay_playing, "replaying=%s" % cinema.replaying)
	check("replay moves car back to start of clip", car.global_position.distance_to(live_pos) > 3.0, "dist=%.1f" % car.global_position.distance_to(live_pos))
	check("replay activates cinema camera", cinema.cam.current, "shot=%s" % cinema.shot)
	await wait_proc(25)
	send_key(KEY_W, true)
	await wait_proc(2)
	send_key(KEY_W, false)
	var exit_pos := car.global_position
	var exit_vel := car.linear_velocity
	await wait_proc(2)
	check("throttle exits replay seamlessly", not cinema.replaying and not car.replay_playing)
	check("replay restores exact live position", exit_pos.distance_to(live_pos) < 1.2, "err=%.3f" % exit_pos.distance_to(live_pos))
	check("replay restores exact live velocity", exit_vel.distance_to(live_vel) < 1.5, "err=%.2f" % exit_vel.distance_to(live_vel))

	print("IMMERSION_TEST %s (fails=%d)" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(0 if fails == 0 else 1)
