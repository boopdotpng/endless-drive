extends "res://tests/traffic.gd"
## Rides a real world's lanes and audits the traffic there:
## tools/run.sh cpu res://tests/traffic_worlds.tscn -- --world=res://src/worlds/highway/endless_highway.gd [--speed=30] [--secs=60]
func _run() -> void:
	var args := {"speed": "30", "secs": "60", "world": "res://src/worlds/highway/endless_highway.gd"}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		if kv.size() == 2: args[kv[0]] = kv[1]
	world = load(args.world).new()
	Game.world = world
	Game.mode = "test"
	add_child(world)
	var car := Game.car
	car.place(world.get_spawn())
	Game.mode_changed.emit("test")
	traffic.set_physics_process(true)
	traffic.set_process(true)
	# Worlds stream on threads in real time, which headless frames outrun.
	for i in 4000:
		await get_tree().physics_frame
		OS.delay_msec(4)
		if world.is_ready_to_drive() and traffic.vehicles.size() > 5: break
	print("  %d tracks, zones %d, target %d, vehicles %d, city %s" % [traffic.tracks.size(), traffic.tracks.values().reduce(func(n: int, t: TrafficTrack) -> int: return n + t.zones.size(), 0), traffic.target, traffic.vehicles.size(), traffic._city])
	var v := float(args.speed)
	var lane: Lane
	var best := INF
	var s := 0.0
	for l: Lane in world.get_lanes(car.global_position, 60.0):
		for i in l.points.size() - 1:
			var d := l.points[i].distance_to(car.global_position) + 20.0 * (1.0 - (l.points[i + 1] - l.points[i]).normalized().dot(-car.global_basis.z))
			if d < best: best = d; lane = l; s = 0.0; for k in i: s += l.points[k].distance_to(l.points[k + 1])
	var over := 0
	var worst := 0.0
	var count := 0.0
	var stuck := 0.0
	var ticks := int(float(args.secs) * 120)
	traffic.stats = {"step_us": 0.0, "draw_us": 0.0, "poll_us": 0.0, "ticks": 0, "frames": 0}
	var polls := 0.0
	var t: TrafficTrack
	for i in ticks:
		await get_tree().physics_frame
		if lane == null: break
		if t == null or t.lane != lane:
			t = traffic.tracks.get(lane.id)
			if t == null: continue
		s += v / 120.0
		if s > t.length:
			s -= t.length
			if t.nexts.is_empty():
				print("  lane ended at %d s" % (i / 120))
				break
			t = t.nexts[0]
			lane = t.lane
		car.global_transform = Transform3D(Basis.looking_at(t.dir_at(s)), t.pos_at(s))
		car.linear_velocity = t.dir_at(s) * v
		if car.global_position.length() > 3000.0:
			var o := Vector3(-roundf(car.global_position.x), 0, -roundf(car.global_position.z))
			for c in world.get_children(): if c is Node3D: c.position += o
			recentre()
		if i % 60 == 0:
			over += overlaps(over < 6)
			count += traffic.vehicles.size()
			for q in traffic.vehicles: stuck = maxf(stuck, q.stuck)
	print("  end %d tracks, target %d, vehicles %.0f avg" % [traffic.tracks.size(), traffic.target, count / (ticks / 60.0)])
	check("overlaps", over, 0, 0)
	check("longest standstill", stuck, 0, 45)
	print("  tick %.0f us, draw %.0f us/frame, slowest get_lanes %.0f us" % [traffic.stats.step_us / traffic.stats.ticks, traffic.stats.draw_us / maxi(traffic.stats.frames, 1), traffic.stats.poll_us])
	traffic.clear()
	get_tree().quit(fails)
