extends Node3D
## tools/run.sh gpu res://tests/traffic_shots.tscn -- --kind=fleet|highway|grid --out=/abs/prefix [--bench=6]
## Saves night, dusk and day pictures; --bench prints frame times and traffic CPU cost instead.
var traffic: Traffic
var cam := Camera3D.new()
var args := {}

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var kind: String = args.get("kind", "fleet")
	seed(3)
	Game.day_length_min = 0.0
	Game.time_of_day = 22.0
	Game.traffic_density = float(args.get("density", "0.5"))
	get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_METALFX_TEMPORAL
	get_viewport().scaling_3d_scale = 0.6
	Game.car = Car.new()
	Game.car.control_enabled = false
	Game.car.freeze = true
	add_child(Game.car)
	var w: Node3D = load("res://tests/traffic_world.gd").new()
	w.kind = "grid" if kind != "highway" else "highway"
	Game.world = w
	add_child(w)
	Game.car.global_transform = w.get_spawn()
	add_child(load("res://src/atmosphere/atmosphere.gd").new())
	cam.far = 9000.0
	cam.fov = 65.0
	add_child(cam)
	cam.make_current()
	traffic = Traffic.new()
	traffic.name = "traffic"
	add_child(traffic)
	if kind == "fleet":
		traffic.set_physics_process(false)
		traffic.set_process(false)
	Game.mode_changed.emit("test")
	await _run(kind)
	get_tree().quit()

func _fleet() -> void:
	for i in 8:
		var v := TrafficVehicle.new()
		var spec: Dictionary = TrafficTypes.LIST[i]
		v.type = i
		v.length = spec.length
		v.overhang = spec.overhang
		v.color = spec.colors[0]
		v.color.a = 1.0
		v.fade = 1.0
		v.custom = Color(0.1, 1.0 if i == 2 else 0.0, 1.0, 1.0 if i == 1 else 0.0)
		v.dir = Vector3(0, 0, 1)
		v.front = Vector3(-10.5 + i * 3.2, 0, 0)
		v.slot = traffic._take_slot(i, v)
		if i == 6:
			v.slot2 = traffic._take_slot(8, v)
			v.tdir = v.dir
			v.tail = v.front - v.dir * (v.HITCH + v.TRAILER_WB)
		traffic.vehicles.append(v)
		traffic._draw_one(v)
		traffic._send_color(v)
		traffic.send_custom(v)

func _snap(tag: String) -> void:
	for i in 30: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s_%s.png" % [args.out, tag])

func _lamps(on: float) -> void:
	for v in traffic.vehicles:
		v.custom.b = on
		traffic.send_custom(v)

func _run(kind: String) -> void:
	if kind == "fleet":
		Game.car.global_position = Vector3(60, 0, 0)
		_fleet()
		for t: Array in [["day", 13.0, 0.0], ["dusk", 18.8, 1.0], ["night", 22.0, 1.0]]:
			Game.time_of_day = t[1]
			_lamps(t[2])
			cam.look_at_from_position(Vector3(-10, 3.4, 11), Vector3(-1, 0.7, -2))
			await _snap("front_" + t[0])
			cam.look_at_from_position(Vector3(13, 4.5, -23), Vector3(-1, 1, -5))
			await _snap("back_" + t[0])
		for i: int in [0, 1, 2, 3, 7]:
			Game.time_of_day = 13.0
			_lamps(0.0)
			var c := Vector3(-10.5 + i * 3.2, 0.7, -1.4)
			for v in traffic.vehicles:
				RenderingServer.multimesh_instance_set_transform(traffic._rid[v.type], v.slot, Transform3D(Basis(), Vector3(0, -50, 0)) if v.type != i else Transform3D(Basis.looking_at(v.dir), v.front))
			cam.look_at_from_position(c + Vector3(3.6, 1.1, 4.2), c)
			await _snap("close%d" % i)
		return
	var w := Game.world
	var s := 80.0
	var shots := 0
	if args.has("bench"):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var frames := PackedFloat32Array()
	var clock := 0.0
	var tags := [["night", 22.0], ["dusk", 18.8], ["day", 13.0]]
	while true:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		clock += dt
		if kind == "highway":
			s += 40.0 * dt
			var q: float = s / w.step_len
			var i := int(q)
			var n: int = w.centre.size()
			var c: Vector3 = w.centre[i % n].lerp(w.centre[(i + 1) % n], q - i)
			var r: Vector3 = w.right[i % n].lerp(w.right[(i + 1) % n], q - i).normalized()
			var f := Vector3(r.z, 0, -r.x)
			var y: float = (w.centre[(i + 6) % n].y - c.y) / (6.0 * w.step_len)
			Game.car.global_transform = Transform3D(Basis.looking_at(f), c + r * 5.5)
			Game.car.linear_velocity = f * 40.0
			var eye := c + r * 5.5 - f * 6.0 + Vector3.UP * 2.0
			cam.look_at_from_position(eye, eye + f * 10.0 + Vector3.UP * (y * 10.0 - 0.8))
		else:
			Game.car.global_position = Vector3(8.5, 0, 30)
			cam.look_at_from_position(Vector3(10, 4.0, 22), Vector3(-3, 0, -8))
		if args.has("bench"):
			if clock > 3.0:
				if frames.is_empty():
					traffic.stats = {"step_us": 0.0, "draw_us": 0.0, "poll_us": 0.0, "ticks": 0, "frames": 0}
				frames.append(dt * 1000.0)
			if clock > 3.0 + float(args.bench):
				frames.sort()
				var z := frames.size()
				print("BENCH %s: %d vehicles, frame p50 %.2f p95 %.2f p99 %.2f ms; traffic draw %.0f us/frame, tick %.0f us x %.2f/frame; world poll max %.0f us; near %d, draws %d" % [kind, traffic.vehicles.size(), frames[z / 2], frames[int(z * 0.95)], frames[int(z * 0.99)],
					traffic.stats.draw_us / traffic.stats.frames, traffic.stats.step_us / traffic.stats.ticks, float(traffic.stats.ticks) / traffic.stats.frames, traffic.stats.poll_us, traffic._near.size(), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
				return
		elif clock > 2.5 + shots * 1.5:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s_%s.png" % [args.out, tags[shots][0]])
			shots += 1
			if shots == 3:
				if kind == "grid" or args.has("single"): return
				# One visit to the GPU queue for both places.
				kind = "grid"
				shots = 0
				args.out += "_grid"
				w = load("res://tests/traffic_world.gd").new()
				w.kind = "grid"
				Game.world.queue_free()
				Game.world = w
				add_child(w)
				Game.car.linear_velocity = Vector3.ZERO
				Game.mode_changed.emit("test")
				clock = -4.0
			Game.time_of_day = tags[shots][1]

