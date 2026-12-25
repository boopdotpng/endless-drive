extends Node3D
## Many pictures of the Vegas map from one run.
## tools/run.sh gpu res://tests/vegas_shots.tscn -- --list=desert@21,strip@19.2 [--wait=5] [--cam=x,y,z,lx,ly,lz map metres, height over ground; several with ;] [--drive] --out=/abs/dir
func _ready() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args():
		var kv := s.trim_prefix("--").split("=", true, 1)
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	# Pass --mode=vegas so the menu stays away.
	var world_script := load("res://src/worlds/vegas/vegas.gd")
	world_script.goto = str(a.get("list", "desert@21")).get_slice("@", 0)
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	Game.day_length_min = 0.0
	var first := true
	var shot := 0
	for item: String in str(a.get("list", "desert@21")).split(","):
		var place := item.get_slice("@", 0)
		Game.time_of_day = float(item.get_slice("@", 1))
		world_script.goto = place
		var t0 := Time.get_ticks_msec()
		if not first:
			main.start_mode("vegas")
		first = false
		Game.time_of_day = float(item.get_slice("@", 1))
		var atm := get_tree().root.find_child("atmosphere", true, false)
		if atm:
			atm.snap()
		while not Game.world.is_ready_to_drive():
			await get_tree().process_frame
		var ready_ms := Time.get_ticks_msec() - t0
		if a.has("drive"):
			Game.car.control_enabled = false
			Game.car.throttle = 0.7
		var end := Time.get_ticks_msec() + int(float(a.get("wait", "5")) * 1000)
		while Time.get_ticks_msec() < end:
			await get_tree().process_frame
		if a.has("cam"):
			var views := str(a.cam).split(";")   # one per picture, y above the ground
			var c := views[mini(shot, views.size() - 1)].split_floats(",")
			c[1] += Game.world.ground_y(c[0], c[2])
			c[4] += Game.world.ground_y(c[3], c[5])
			shot += 1
			var cam := Camera3D.new()
			cam.fov = 60
			cam.far = 9000
			add_child(cam)
			cam.look_at_from_position(Vector3(c[0] - Game.origin_x, c[1], c[2] - Game.origin_z), Vector3(c[3] - Game.origin_x, c[4], c[5] - Game.origin_z))
			cam.make_current()
			for i in 12:
				await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s_%s%s.png" % [a.get("out", "/tmp"), place + (str(shot) if a.has("cam") else ""), item.get_slice("@", 1).replace(".", ""), a.get("tag", "")])
		print("SHOT %s ready %d ms draws %d tris %d" % [item, ready_ms, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	get_tree().quit()
