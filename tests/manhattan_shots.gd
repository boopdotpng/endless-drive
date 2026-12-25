extends Node
## Several screenshots from one run: tools/run.sh gpu res://tests/manhattan_shots.tscn -- --mode=manhattan --dir=/abs --list=fidi@21.5,times_square@13
## Optional third field: metres to move forward along the car's heading; fourth: camera height above the car, for overviews.
func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	Game.day_length_min = 0.0
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	var list: PackedStringArray = args.list.split(",")
	for item in list:
		var f := item.split("@")
		Game.time_of_day = float(f[1])
		var w: DriveWorld = Game.world
		Game.car.freeze = true
		Game.car.place(w.pose_of(f[0]))
		main.camera.snap()
		var t := 0.0
		while t < 9.0 and (t < 2.2 or not w.is_loaded()):
			await get_tree().process_frame
			t += get_process_delta_time()
			if f.size() > 3 and float(f[3]) > 0.0:
				main.camera.set_process(false)
				var c := Game.car.global_transform
				main.camera.global_transform = c.translated(Vector3.UP * float(f[3])).translated_local(Vector3(0, 0, 0))
				main.camera.rotate_object_local(Vector3.RIGHT, -0.18)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s_%s%s.png" % [args.dir, f[0], f[1], "_high" if f.size() > 3 else ""])
		main.camera.set_process(true)
		print("shot ", item, " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " tris ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), " wait %.1f" % t)
	get_tree().quit()
