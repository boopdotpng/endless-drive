extends Node
## Fixed views and hours of one world, for tools/lookbook.sh. Args: --mode=NAME --dir=ABS [--hours=noon,night] [--views=chase,side]
const HOURS := {"noon": [13.0, 0.05], "golden": [18.0, 0.15], "dusk": [19.25, 0.45], "night": [22.5, 0.5]}  ## hour, wetness
const VIEWS := {"chase": [], "side": [Vector3(-1.2, 1.7, -8.0), Vector3(9.0, 2.6, -34.0)]}   ## Camera and target relative to the car.

func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	Game.day_length_min = 0.0
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	Game.day_length_min = 0.0
	var t0 := Time.get_ticks_msec()
	while not main.released and Time.get_ticks_msec() - t0 < 40000:
		await get_tree().process_frame
	if not main.released:
		print("LOOKBOOK %s NOT READY" % args.get("mode"))
		get_tree().quit(1)
		return
	var atmo: Node = main.get_node("atmosphere")
	atmo.weather_locked = true
	Game.rain = 0.0
	var loaded := Time.get_ticks_msec()
	await get_tree().create_timer(float(args.get("settle", "7"))).timeout
	var cam := Camera3D.new()
	cam.fov = 62.0
	cam.far = 12000.0
	main.add_child(cam)
	for h: String in args.get("hours", "noon,golden,dusk,night").split(","):
		Game.time_of_day = HOURS[h][0]
		Game.wetness = HOURS[h][1]
		atmo.snap()
		for v: String in args.get("views", "chase,side").split(","):
			if v == "chase":
				main.camera.make_current()
			else:
				var x: Transform3D = Game.car.global_transform
				cam.look_at_from_position(x * (VIEWS[v][0] as Vector3), x * (VIEWS[v][1] as Vector3))
				cam.make_current()
			for i in 50:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.save_png("%s/%s_%s_%s.png" % [args.dir, args.get("tag", args.mode), h, v])
	print("LOOKBOOK %s ok, loaded in %.1f s" % [args.get("tag", args.mode), (loaded - t0) / 1000.0])
	get_tree().quit()
