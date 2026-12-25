extends Node
## Many screenshots of the endless worlds in one run.
## tools/run.sh gpu res://tests/procedural_shots.tscn -- --mode=lot --dir=/tmp/x --shots=city:glow:22,highway:tunnel:22:air
## Fifth field: metres further on (highway only). Fourth field: chase (default), drive (throttle held), air (high behind), side (low, to the right), back (looking behind).

## With --benchlanes=SECONDS it instead carries the car along the lanes at --kmh=250 and prints frame times per spec.

const Stream := preload("res://src/worlds/shared_gen/stream_world.gd")

func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	Game.day_length_min = 0.0
	var free := Camera3D.new()
	free.far = 9000.0
	free.fov = 65.0
	add_child(free)
	if args.has("benchlanes"):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		for spec: String in args.shots.split(","):
			await _bench(main, spec, float(args.benchlanes), float(args.get("kmh", "250")) / 3.6)
		get_tree().quit()
		return
	for spec: String in args.shots.split(","):
		var f := spec.split(":")
		Stream.force = {"place": f[1], "skip": f[4] if f.size() > 4 else "0"}
		Game.time_of_day = float(f[2])
		var view := f[3] if f.size() > 3 else "chase"
		main.start_mode(f[0])
		var t0 := Time.get_ticks_msec()
		while not Game.world.is_ready_to_drive():
			var f0 := Time.get_ticks_msec()
			await get_tree().process_frame
			if Time.get_ticks_msec() - f0 > 300:
				print("  slow frame %d ms, %d chunks, %d tasks" % [Time.get_ticks_msec() - f0, Game.world.chunks.size(), Game.world._tasks.size()])
		var ready_ms := Time.get_ticks_msec() - t0
		if view == "drive":
			Game.car.control_enabled = false
			Game.car.throttle = 0.8
		var c := Game.car
		var wait := float(args.get("wait", "3.5"))
		var t := 0.0
		while t < wait:
			await get_tree().process_frame
			t += get_process_delta_time()
			var b := c.global_basis
			match view:
				"air": free.global_transform = Transform3D(Basis.IDENTITY, c.global_position + b.z * 70 + Vector3(0, 55, 0)).looking_at(c.global_position - b.z * 90, Vector3.UP)
				"side": free.global_transform = Transform3D(Basis.IDENTITY, c.global_position - b.x * 9 + b.z * 3 + Vector3(0, 2.2, 0)).looking_at(c.global_position + b.x * 30 - b.z * 25 + Vector3(0, 7, 0), Vector3.UP)
				"back": free.global_transform = Transform3D(Basis.IDENTITY, c.global_position + b.x * 2 + Vector3(0, 3, 0)).looking_at(c.global_position + b.z * 40 + Vector3(0, 8, 0), Vector3.UP)
		if view in ["air", "side", "back"]:
			free.make_current()
			for q in 25: # Let the temporal upscaler settle.
				await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.resize(1152, 720)
		img.save_png("%s/%s.png" % [args.dir, spec.replace(":", "_")])
		main.camera.make_current()
		c.throttle = 0.0
		c.control_enabled = true
		print("SHOT %s ready=%dms attach_max=%.1fms draws=%d tris=%.2fM chunks=%d" % [spec, ready_ms, Game.world.stat_attach_us / 1000.0,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1e6, Game.world.chunks.size()])
	get_tree().quit()

func _bench(main: Node, spec: String, seconds: float, speed: float) -> void:
	var f := spec.split(":")
	Stream.force = {"place": f[1]}
	Game.time_of_day = float(f[2])
	main.start_mode(f[0])
	while not Game.world.is_ready_to_drive():
		await get_tree().process_frame
	await get_tree().create_timer(1.5).timeout
	var c := Game.car
	c.freeze = true
	var w: Node3D = Game.world
	var near := c.global_position
	var lane: Lane
	for l: Lane in w.get_lanes(near, 30.0):
		if lane == null or l.points[0].distance_to(near) < lane.points[0].distance_to(near):
			lane = l
	var i := 0
	var t := 0.0
	var frames := PackedFloat32Array()
	var stream := PackedFloat32Array()
	var went := 0.0
	var last := Time.get_ticks_usec()
	var pos := lane.points[0]
	w.stat_attach_us = 0
	while t < seconds:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var dt := (now - last) / 1e6
		last = now
		t += dt
		if t > 0.5:
			frames.append(dt * 1000.0)
			stream.append(w.stat_attach_us / 1000.0)
		w.stat_attach_us = 0
		var step := speed * minf(dt, 0.05)
		went += step
		while step > 0.0:
			if i >= lane.points.size() - 1:
				var nx: Lane = null
				for id in lane.next: # Prefer the straightest way on.
					if w.lanes.has(id) and (nx == null or w.lanes[id].speed > nx.speed):
						nx = w.lanes[id]
				if nx == null:
					step = 0.0
					break
				lane = nx
				i = 0
			pos = c.global_position if i < 0 else pos
			var d := pos.distance_to(lane.points[i + 1])
			if d > step:
				pos = pos.move_toward(lane.points[i + 1], step)
				step = 0.0
			else:
				pos = lane.points[i + 1]
				step -= d
				i += 1
		var j := mini(i + 1, lane.points.size() - 1)
		if pos.distance_to(lane.points[j]) > 0.05:
			c.global_transform = Transform3D(Basis.looking_at(lane.points[j] - pos, Vector3.UP), pos + Vector3(0, 0.05, 0))
		c.reset_physics_interpolation()
	frames.sort()
	stream.sort()
	var n := frames.size()
	var sum := 0.0
	for x in frames:
		sum += x
	print("BENCH %s %.0f km/h, %.1f km: avg=%.2fms p95=%.2fms p99=%.2fms max=%.2fms | streaming p99=%.2fms max=%.2fms | draws=%d tris=%.2fM" % [spec, speed * 3.6, went / 1000.0,
		sum / n, frames[int(n * 0.95)], frames[int(n * 0.99)], frames[n - 1], stream[int(n * 0.99)], stream[n - 1],
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1e6])
	c.freeze = false
