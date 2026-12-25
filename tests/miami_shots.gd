extends Node3D
## Several looks at Miami in one run. --dir=/tmp/x --shots=name:place:hour[:mode],...  mode: chase (default), or
## cam|x|y|z|yaw|pitch|fov in map metres and degrees. --film=LOOK works as in the game.
var args := {}
func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var main: Node = load("res://src/core/main.gd").new()
	main.name = "main"
	add_child(main)
	Game.day_length_min = 0.0
	var free := Camera3D.new()
	free.far = 9000.0
	add_child(free)
	var world: Node = Game.world
	var car := Game.car
	for s: String in str(args.shots).split(","):
		print("next %s at %d" % [s, Time.get_ticks_msec()])
		var f := s.split(":")
		var m: Array = world.meta.places[f[1]]
		var h := deg_to_rad(float(m[2]))
		var at: Dictionary = world.lanes.nearest(m[0], 60.0 if f[1].contains("bridge") else 15.0, m[1], Vector2(sin(h), -cos(h)))
		Game.time_of_day = float(f[2])
		var t: Transform3D = world._pose(at)
		car.freeze = true
		car.global_transform = t.translated(Vector3.UP * 0.35)
		car.linear_velocity = Vector3.ZERO
		await get_tree().process_frame
		if Vector2(t.origin.x, t.origin.z).length() > 1500.0:
			main._shift(Vector3(-roundf(t.origin.x), 0, -roundf(t.origin.z)))
		if f.size() > 3:
			var c := f[3].split("|")
			free.global_position = Vector3(float(c[1]) - Game.origin_x, float(c[2]), float(c[3]) - Game.origin_z)
			free.rotation_degrees = Vector3(float(c[5]), float(c[4]), 0)
			free.fov = float(c[6]) if c.size() > 6 else 60.0
			free.make_current()
		else:
			main.camera.make_current()
			if main.camera.has_method("snap"): main.camera.snap()
		var start := Time.get_ticks_msec()
		while Time.get_ticks_msec() - start < 2600 or (not (world.dressing.ready_meshes and world._queue.is_empty() and world._busy.is_empty()) and Time.get_ticks_msec() - start < 16000):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [args.get("dir", "/tmp"), f[0]])
		print("SHOT %s after %d ms, draws %d, prims %d k" % [f[0], Time.get_ticks_msec() - start, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000])
	get_tree().quit()
