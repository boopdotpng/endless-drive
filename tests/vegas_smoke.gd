extends Node
## Headless: starts the Vegas map at several places and lets the autopilot drive 12 s from each. Prints trouble.
## tools/run.sh cpu res://tests/vegas_smoke.tscn -- --mode=vegas --places=desert,strip,fremont
func _ready() -> void:
	var places := "desert,strip,fremont"
	var secs := 12.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--places="): places = a.get_slice("=", 1)
		if a.begins_with("--secs="): secs = float(a.get_slice("=", 1))
	var W := load("res://src/worlds/vegas/vegas.gd")
	W.goto = places.get_slice(",", 0)
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	var resets := [0]
	Game.car_reset.connect(func() -> void: resets[0] += 1)
	for p in places.split(","):
		if p != places.get_slice(",", 0):
			W.goto = p
			main.start_mode("vegas")
		var t0 := Time.get_ticks_msec()
		while not main.released:
			await get_tree().process_frame
		var ms := Time.get_ticks_msec() - t0
		resets[0] = 0
		main.get_node("autopilot").set_active(true)
		var dist := 0.0
		var top := 0.0
		var line := ""
		for i in int(120 * secs):
			await get_tree().physics_frame
			var v := Game.car.linear_velocity.length()
			dist += v / 120.0
			top = maxf(top, v)
			if i == 300 and dist < 4.0:
				_why(main.get_node("autopilot"))
			if i % 240 == 100:
				var q := Game.car.global_position
				line += " (%.0f %.1f/%.1f %.0f v%.0f t%.1f b%.1f)" % [q.x + Game.origin_x, q.y, Game.world.ground_y(q.x + Game.origin_x, q.z + Game.origin_z), q.z + Game.origin_z, v, Game.car.throttle, Game.car.brake]
		print("PLACE %-13s ready %d ms, drove %.0f m, top %.0f km/h, resets %d %s" % [p, ms, dist, top * 3.6, resets[0], line])
	get_tree().quit()

## A car that will not start: what does the autopilot see?
func _why(ap: Node) -> void:
	var q := Game.car.global_position
	print("STUCK path %d at %d limit %.1f lanes %d wheels %s frozen %s blocked %s" % [ap.path.size(), ap.at, ap._limit, ap._lanes.size(), Game.car.wheel_contact, Game.car.freeze, ap._blocked(q - Game.car.global_basis.z * 8.0, -Game.car.global_basis.z, 6.0)])
	var best := 1e9
	for l: Lane in ap._lanes.values():
		for i in l.points.size():
			if l.points[i].distance_to(q) < best:
				best = l.points[i].distance_to(q)
	print("  nearest lane point %.2f m, car %s" % [best, q])
