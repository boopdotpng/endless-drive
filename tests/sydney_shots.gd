extends Node3D
## Multi-view screenshot harness for Sydney (Harbour Bridge, Cahill Expressway, Opera House, CBD, Bondi, Harbour panoramas).
## Usage: tools/run.sh gpu res://tests/sydney_shots.tscn -- --mode=sydney --dir=/tmp/sydney_shots
func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var out_dir: String = args.get("dir", "/tmp/sydney_shots")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	Game.day_length_min = 0.0
	var t0 := Time.get_ticks_msec()
	while not main.released and Time.get_ticks_msec() - t0 < 25000:
		await get_tree().process_frame
	var world: Node = Game.world
	var free := Camera3D.new()
	free.far = 16000.0
	add_child(free)

	# Shots: [filename, place_name, time_of_day, wetness, cam_mode ("chase" or [x, y_abs, z, lx, ly, lz, fov])]
	var shot_list: Array = [
		["bridge_golden",          "harbour_bridge", 18.4,  0.20, "chase"],
		["bridge_night",           "harbour_bridge", 21.2,  0.35, "chase"],
		["cahill_golden",          "cahill",         18.4,  0.20, "chase"],
		["opera_golden",           "opera_house",    18.4,  0.20, "chase"],
		["cbd_golden",             "cbd",            18.4,  0.20, "chase"],
		["bondi_golden",           "bondi",          17.85, 0.15, "chase"],
		["opera_closeup_sunset",   "opera_house",    18.45, 0.22, [275.0, 28.0, -475.0, -40.0, 32.0, -400.0, 50.0]],
		["harbour_panorama_sunset","mrs_macquarie",  18.45, 0.22, [450.0, 38.0, -245.0, -210.0, 48.0, -565.0, 50.0]],
		["harbour_panorama_night", "mrs_macquarie",  21.2,  0.35, [450.0, 38.0, -245.0, -210.0, 48.0, -565.0, 50.0]],
		["harbour_west_sunset",    "harbour_bridge", 18.42, 0.24, [-940.0, 54.0, -1040.0, -180.0, 44.0, -440.0, 52.0]],
		["harbour_west_night",     "harbour_bridge", 21.2,  0.35, [-940.0, 54.0, -1040.0, -180.0, 44.0, -440.0, 52.0]],
	]
	if args.has("only"):
		var want := str(args.only).split(",")
		shot_list = shot_list.filter(func(x: Array) -> bool: return want.has(x[0]))

	for child in main.get_children():
		if child is CanvasLayer:
			child.visible = false

	for spec: Array in shot_list:
		var fname: String = spec[0]
		var place: String = spec[1]
		Game.time_of_day = float(spec[2])
		Game.wetness = float(spec[3])
		var pose: Transform3D = world.pose_of(place)
		Game.car.global_transform = pose
		Game.car.linear_velocity = Vector3.ZERO
		Game.car.angular_velocity = Vector3.ZERO
		Game.car.freeze = true
		# Wait 3 frames so main.gd finishes any origin-shift recenter BEFORE positioning free camera!
		for _f in 3:
			await get_tree().process_frame
		if spec[4] is String:
			main.camera.make_current()
			main.camera.snap()
		else:
			var c: Array = spec[4]
			var o := Vector3(Game.origin_x, 0.0, Game.origin_z)
			free.fov = float(c[6])
			free.look_at_from_position(Vector3(c[0], float(c[1]), c[2]) - o, Vector3(c[3], float(c[4]), c[5]) - o)
			free.make_current()
		var s0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - s0 < 1000 or (not world.is_loaded() and Time.get_ticks_msec() - s0 < 10000):
			await get_tree().process_frame
		for _i in 6:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var path := "%s/%s.png" % [out_dir, fname]
		img.save_png(path)
		print("SHOT %s saved (%d ms, draws=%d, prims=%dk)" % [
			fname, Time.get_ticks_msec() - s0,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000
		])
	get_tree().quit()
