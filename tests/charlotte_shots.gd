extends Node3D
## Several looks at Charlotte in one run. --dir=/tmp/x --shots=name;place;hour[;x|y|z|lookx|looky|lookz|fov],...
## Without a camera the chase view is used; with one, map metres. tools/run.sh gpu res://tests/charlotte_shots.tscn -- --mode=charlotte ...
func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var main: Node = load("res://src/core/main.gd").new()
	main.name = "main"
	add_child(main)
	Game.day_length_min = 0.0
	var free := Camera3D.new()
	free.far = 12000.0
	add_child(free)
	var world: Node = Game.world
	for s: String in str(args.shots).split(","):
		var f := s.split(";")
		Game.time_of_day = float(f[2])
		world.go(f[1])
		Game.car.freeze = true
		if f.size() > 3 and f[3] == "train":
			free.fov = 60.0
			free.make_current()
		elif f.size() > 3:
			var c := f[3].split_floats("|")
			var o := Vector3(Game.origin_x, 0, Game.origin_z)
			free.look_at_from_position(Vector3(c[0], c[1], c[2]) - o, Vector3(c[3], c[4], c[5]) - o)
			free.fov = c[6] if c.size() > 6 else 60.0
			free.make_current()
		else:
			main.camera.make_current()
			main.camera.snap()
		var start := Time.get_ticks_msec()
		while Time.get_ticks_msec() - start < 1800 or (not (world.extras.ready_to_drive and world._queue.is_empty() and world._busy.is_empty()) and Time.get_ticks_msec() - start < 15000):
			await get_tree().process_frame
		if f.size() > 3 and f[3] == "train": # Beside the first train, wherever it is.
			var t: Transform3D = world.extras._trains[0].cars[0].global_transform
			free.look_at_from_position(t * Vector3(-16, 7, -34), t.origin + Vector3(0, 2, 0))
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [args.get("dir", "/tmp"), f[0]])
		print("SHOT %s after %d ms, draws %d, prims %d k" % [f[0], Time.get_ticks_msec() - start, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000])
	get_tree().quit()
