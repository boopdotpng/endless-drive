extends Node
## Drives a real car along the route, round the turning circle and back, with everything streaming.
## tools/run.sh cpu res://tests/route_drive.tscn -- --mode=pch --place=1.2 --north --kmh=120 --secs=60 [--jump=KM]
var main: Node
var fails := 0

func check(label: String, value: float, lo: float, hi: float) -> void:
	var ok := value >= lo and value <= hi
	fails += 0 if ok else 1
	print("%s %-30s %9.3f  [%.2f..%.2f]" % ["PASS" if ok else "FAIL", label, value, lo, hi])

func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	Game.traffic_density = 0.0
	main = load("res://main.tscn").instantiate()
	add_child(main)
	if main.has_node("traffic"):
		main.get_node("traffic").process_mode = Node.PROCESS_MODE_DISABLED
	Game.wetness = 0.0
	var w := Game.world as RouteWorld
	var car := Game.car
	while not w.is_ready_to_drive():
		await get_tree().process_frame
	for i in 180:
		await get_tree().physics_frame
	if args.has("jump"):              # hop to another kilometre first
		w.teleport(int(float(args.jump) * 1000.0 / w.data.step))
		while not w.is_ready_to_drive():
			await get_tree().process_frame
		for i in 180:
			await get_tree().physics_frame
		check("lands on the road m", car.global_position.y - w.data.y(w.station), -0.4, 0.4)
	var v := float(args.get("kmh", "110")) / 3.6
	var worst_v := 0.0
	var worst_off := 0.0
	var air := 0
	var top := 0.0
	var dist := 0.0
	var tilt := 1.0
	var from := w.station
	var lowest := from
	var highest := from
	var low := 1e9
	var prev := car.linear_velocity
	var hits := 0
	for i in int(float(args.get("secs", "60")) * 120.0):
		w.drive(car, v)
		await get_tree().physics_frame
		if not w.settled():
			OS.delay_msec(1)
		var now := car.linear_velocity
		# Bump felt by the body, beyond what following the road needs.
		var jolt := absf((now - prev).dot(car.global_basis.y)) * 120.0
		if i > 60:
			worst_v = maxf(worst_v, jolt)
			if jolt > 25.0:
				hits += 1
		prev = now
		dist += now.length() / 120.0
		top = maxf(top, now.length())
		tilt = minf(tilt, car.global_basis.y.y)
		if not car.wheel_contact.has(true):
			air += 1
		var s := w.station
		var p := w.pose(s, 1).origin - w.data.right(s) * w.data.lane_x
		if s > 14 and s < w.data.count - 15:
			var u := Vector2(car.global_position.x - p.x, car.global_position.z - p.z).length()
			worst_off = maxf(worst_off, u)
		low = minf(low, car.global_position.y - p.y)
		lowest = mini(lowest, s)
		highest = maxi(highest, s)
	print("drove %.2f km, stations %d..%d (from %d), top %.0f km/h, origin %d %d" % [dist / 1000.0, lowest, highest, from, top * 3.6, Game.origin_x, Game.origin_z])
	for part: String in w.stats:
		print("  main thread %-8s max %5d us, mean %4d us" % [part, w.stats[part][0], w.stats[part][1] / w.stats[part][2]])
	check("furthest from centreline m", worst_off, 0.0, w.data.half + 0.5)
	check("worst vertical jolt m/s2", worst_v, 0.0, 30.0)
	check("airborne ticks", air, 0, 6)
	check("upright", tilt, 0.9, 1.0)
	check("lowest below road m", low, -0.7, 1.0)
	print("DRIVE ", "OK" if fails == 0 else "%d FAILED" % fails)
	get_tree().quit(fails)
