extends Node
## Drives through passages and checks that nothing is felt. -- --route=pch,tokyo,dubai [--kmh=60] [--log]
## Reports speed steps, wheels off the ground, resets, longest frame and memory per change.
var main: Node

func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var route: PackedStringArray = args.get("route", "pch,tokyo").split(",")
	var goal := float(args.get("kmh", "100")) / 3.6
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	# The journey may not be wired into main.gd yet.
	if not main.has_node("journey"):
		print("JOURNEYS not wired into main.gd")
		get_tree().quit(1)
		return
	main.start_mode(route[0])
	Game.day_length_min = 24.0
	var j: Node = main.get_node("journey")
	j._verbose = args.has("log")
	var resets := [0]
	Game.car_reset.connect(func() -> void: resets[0] += 1)
	var t0 := Time.get_ticks_msec()
	while not main.released and Time.get_ticks_msec() - t0 < 30000:
		await get_tree().process_frame
	main.get_node("autopilot").set_active(true)
	for i in 240: await get_tree().physics_frame
	var bad := 0
	for n in range(1, route.size()):
		var car := Game.car
		var from: String = Game.mode
		var caught: int = 0
		resets[0] = 0
		j.begin(route[n])
		var step := 0.0
		var step_at := ""
		var hits := 0
		var run := 0
		var air := 0
		var air_at := ""
		var off := 0.0
		var ticks := 0
		var longest := 0
		var long_at := ""
		var last := Time.get_ticks_usec()
		var frame := Engine.get_process_frames()
		var was := car.linear_velocity
		while (j.state != 0 or ticks < 20) and ticks < 120 * 200:
			await get_tree().physics_frame
			ticks += 1
			if Engine.get_process_frames() != frame:
				frame = Engine.get_process_frames()
				var now := Time.get_ticks_usec()
				if now - last > 60000 and args.has("log"):
					print("   slow frame %.0f ms, state %d age %.2f arrive %s" % [(now - last) / 1000.0, j.state, j._age, j._arrive.keys()])
				if now - last > longest:
					longest = now - last
					long_at = "state %d age %.1f" % [j.state, j._age]
				last = now
			var v := car.linear_velocity
			var near: bool = j.state >= 3 or (j.passage and j.passage.entered(car.global_position) > -30.0)
			var at := "state %d at %d" % [j.state, j.passage.at if j.passage else -1]
			var dv := (v - was).length()
			was = v
			if near and dv > step:
				step = dv
				step_at = at
			hits += 1 if near and dv > 1.0 else 0
			run = 0 if car.wheel_contact.has(true) else run + 1
			if near and run > air:
				air = run
				air_at = at
			caught = maxi(caught, j.stats.get("caught", 0))
			if j.state == 3: off = maxf(off, absf(j.passage.side - j.passage.lane[j.passage.at]))
			if args.has("kmh") and j.state in [2, 3, 4] and j.passage and j.passage.entered(car.global_position) > -120.0:
				car.throttle = clampf((goal - car.speed) * 0.5, 0.0, 1.0)
				car.brake = clampf((car.speed - goal) * 0.2 - 0.2, 0.0, 0.6)
		for i in 60: await get_tree().physics_frame
		var ok: bool = j.state == 0 and Game.mode == route[n] and resets[0] == 0 and air < 8 and step < 0.9 and caught == 0
		bad += 0 if ok else 1
		print("TRIP %s %s>%s %s %.0fs passage=%.0fm shown=%.0fm step=%.2f(%s) hits=%d air=%d(%s) off=%.1f resets=%d enter=%.0f lift=%.1f land=%.1f longest=%.0fms(%s) mem=%.0fMB nodes=%d hour=%.1f" % ["OK" if ok else "BAD", from, Game.mode, j.stats.get("scene", "?"),
			ticks / 120.0, j.stats.get("length", 0.0), j.stats.get("shown_at", 0.0), step, step_at, hits, air, air_at, off, resets[0], j.stats.get("enter_ms", 0.0), j.stats.get("lift_ms", 0.0), j.stats.get("land_ms", 0.0), longest / 1000.0, long_at,
			OS.get_static_memory_usage() / 1e6, Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Game.time_of_day])
	print("JOURNEYS %s" % ("OK" if bad == 0 else "%d BAD" % bad))
	get_tree().quit(bad)
