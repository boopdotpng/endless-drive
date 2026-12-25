extends Node3D
## Multi-view screenshot harness for Hong Kong (central, victoria_peak, wan_chai, causeway_bay, waterfront, tst).
## Usage: tools/run.sh gpu res://tests/hong_kong_shots.tscn -- --mode=hong_kong --dir=/tmp/hk_shots
func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var out_dir: String = args.get("dir", "/tmp/hk_shots")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	Game.day_length_min = 0.0
	var t0 := Time.get_ticks_msec()
	while not main.released and Time.get_ticks_msec() - t0 < 25000:
		await get_tree().process_frame
	var world: Node = Game.world
	var free := Camera3D.new()
	free.far = 14000.0
	add_child(free)

	# Shots: [filename, place_name, time_of_day, wetness, cam_mode ("chase" or [x, y_above_ground, z, lx, ly, lz, fov] in map space), hide_hud]
	var shot_list: Array = [
		["central_night",       "central",       22.0, 0.85, "chase", true],
		["central_golden",      "central",       17.6, 0.25, "chase", true],
		["wan_chai_night",      "wan_chai",      22.5, 0.88, "chase", true],
		["causeway_bay_night",  "causeway_bay",  22.5, 0.85, "chase", true],
		["waterfront_night",    "waterfront",    22.0, 0.85, "chase", true],
		["central_boc_hero",    "central",       22.0, 0.88, [-310.0, 8.0, 560.0, -198.0, 175.0, 855.0, 62.0], true],
		["peak_overlook_night", "victoria_peak", 21.8, 0.72, [-1465.0, 44.0, 1735.0, -220.0, 105.0, 420.0, 58.0], true],
		["peak_overlook_golden","victoria_peak", 17.7, 0.20, [-1465.0, 44.0, 1735.0, -220.0, 105.0, 420.0, 58.0], true],
		["harbour_postcard_night", "tst",        21.6, 0.88, [440.0, 26.0, -520.0, -160.0, 115.0, 580.0, 54.0], true],
		["harbour_postcard_dusk",  "tst",        18.75, 0.82, [440.0, 26.0, -520.0, -160.0, 115.0, 580.0, 54.0], true],
	]
	if args.has("only"):
		var want := str(args.only).split(",")
		shot_list = shot_list.filter(func(x: Array) -> bool: return want.has(x[0]))

	# Hide HUD / music toast overlays so screenshots & postcards are pure cinematic frames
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
		if spec[4] is String:
			main.camera.make_current()
			main.camera.snap()
		else:
			var c: Array = spec[4]
			var o := Vector3(Game.origin_x, 0.0, Game.origin_z)
			var base_y: float = 0.0 if fname.begins_with("harbour_postcard") else world.ground_y(float(c[0]), float(c[2]))
			var cy: float = base_y + float(c[1])
			free.fov = float(c[6])
			free.look_at_from_position(Vector3(c[0], cy, c[2]) - o, Vector3(c[3], c[4], c[5]) - o)
			free.make_current()
		var s0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - s0 < 1200 or (not world.is_loaded() and Time.get_ticks_msec() - s0 < 12000):
			await get_tree().process_frame
		# Let atmosphere / reflections settle for a few frames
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
