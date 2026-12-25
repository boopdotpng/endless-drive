extends Node3D
## Main-thread cost, startup stall, bus layout and radio continuity. Runs headless.
var fails := 0

func check(label: String, v: float, lo: float, hi: float) -> void:
	var ok := v >= lo and v <= hi
	fails += 0 if ok else 1
	print("%s %-30s %9.3f [%.2f..%.2f]" % ["PASS" if ok else "FAIL", label, v, lo, hi])

func _ready() -> void:
	Game.day_length_min = 0.0
	Game.wetness = 0.6
	Game.rain = 0.5
	add_child(load("res://src/worlds/test_lot.gd").new())
	var car := Car.new()
	car.control_enabled = false
	add_child(car)
	Game.car = car
	car.place(Transform3D.IDENTITY)
	var t := Time.get_ticks_usec()
	var ca: Node = load("res://src/audio/car_audio.gd").new()
	ca.name = "car_audio"
	add_child(ca)
	var ra: Node = load("res://src/audio/radio.gd").new()
	add_child(ra)
	check("startup stall ms", (Time.get_ticks_usec() - t) / 1000.0, 0.0, 60.0)
	check("radio off at start", ra.station, -1, -1)
	var worst := 0.0
	while not ca._ready_to_play:
		await get_tree().process_frame
		var a := Time.get_ticks_usec()
		ca._process(0.0)
		worst = maxf(worst, (Time.get_ticks_usec() - a) / 1000.0)
	check("loop hand-over ms", worst, 0.0, 5.0)
	car.linear_velocity = Vector3(8, 0, -26)
	car.throttle = 1.0
	for i in 30: await get_tree().physics_frame
	var a := Time.get_ticks_usec()
	for i in 500: ca._process(1.0 / 120.0)
	check("car audio ms/frame", (Time.get_ticks_usec() - a) / 500000.0, 0.0, 0.15)
	a = Time.get_ticks_usec()
	for i in 200: ca._physics_process(1.0 / 120.0)
	check("car audio physics ms/tick", (Time.get_ticks_usec() - a) / 200000.0, 0.0, 0.05)
	print("gains ", ca._gain)
	# --station=N picks one whose sections are not cached yet, which is the hard case.
	var pick := 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--station="): pick = int(arg.substr(10))
	ra.set_station(pick)
	var wait := Time.get_ticks_msec()
	while ra._queue.is_empty() and Time.get_ticks_msec() - wait < 25000: await get_tree().process_frame
	var skips0: int = ra._playback.get_skips()
	check("first section wait s", (Time.get_ticks_msec() - wait) / 1000.0, 0.0, 12.0)
	# Hold real time: the fixed-fps clock runs ahead of the audio thread.
	var worst_r := 0.0
	var control := 0.0
	var sum := 0.0
	var n := 0
	wait = Time.get_ticks_msec()
	while Time.get_ticks_msec() - wait < 12000:
		OS.delay_msec(8)
		await get_tree().process_frame
		a = Time.get_ticks_usec()
		ra._process(0.0)
		var ms := (Time.get_ticks_usec() - a) / 1000.0
		worst_r = maxf(worst_r, ms)
		sum += ms
		# Control: the same clock around plain arithmetic shows how busy the machine is.
		a = Time.get_ticks_usec()
		var z := 0.0
		for q in 400: z += sqrt(q)
		control = maxf(control, (Time.get_ticks_usec() - a) / 1000.0)
		n += 1
	check("radio ms/frame", sum / n, 0.0, 0.3)
	check("radio worst ms", worst_r, 0.0, maxf(4.0, control * 3.0))
	print("control worst ms ", control)
	check("radio underruns", ra._playback.get_skips() - skips0, 0, 0)
	check("radio sections ready", ra._queue.size(), 1, 9)
	ra.set_station(-1)
	check("buses", float(AudioServer.get_bus_index("Music") > 0 and AudioServer.get_bus_index("World") > 0 and AudioServer.get_bus_index("Radio") > 0), 1, 1)
	print("AUDIO LIVE ", "OK" if fails == 0 else "%d FAILED" % fails)
	get_tree().quit(fails)
