extends Node3D
## Captures multiple Paris views in one windowed GPU run.
## tools/run.sh gpu res://tests/paris_shots.tscn -- --mode=paris --list=champs_elysees@18.6,eiffel@21.5 --out=/tmp/paris_shots
func _ready() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args():
		var kv := s.trim_prefix("--").split("=", true, 1)
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var items: PackedStringArray = str(a.get("list", "champs_elysees@18.6")).split(",")
	var world_script := load("res://src/worlds/paris/paris.gd")
	world_script.goto = items[0].get_slice("@", 0)
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	if a.has("clean"):
		for n in main.find_children("*", "CanvasLayer", true, false):
			n.visible = false
	Game.day_length_min = 0.0
	var first := true
	var shot := 0
	for item: String in items:
		var place := item.get_slice("@", 0)
		var hr := float(item.get_slice("@", 1))
		world_script.goto = place
		Game.time_of_day = hr
		if a.has("wet"):
			Game.wetness = float(a.wet)
		var t0 := Time.get_ticks_msec()
		if not first:
			main.start_mode("paris")
		first = false
		Game.time_of_day = hr
		var atm := get_tree().root.find_child("atmosphere", true, false)
		if atm:
			atm.snap()
		while not Game.world.is_ready_to_drive():
			await get_tree().process_frame
		# Wait for hand-modeled landmarks & nearby tiles to attach
		var end := Time.get_ticks_msec() + int(float(a.get("wait", "3.0")) * 1000)
		while Time.get_ticks_msec() < end:
			await get_tree().process_frame
			if Game.world.is_loaded() and Time.get_ticks_msec() - t0 > 900:
				break
		for i in 12:
			await get_tree().process_frame
		if a.has("cam"):
			var views := str(a.cam).split(";")
			var c := views[mini(shot, views.size() - 1)].split_floats(",")
			c[1] += Game.world.ground_y(c[0], c[2])
			c[4] += Game.world.ground_y(c[3], c[5])
			var cam := Camera3D.new()
			cam.fov = 58
			cam.far = 12000
			add_child(cam)
			cam.look_at_from_position(Vector3(c[0] - Game.origin_x, c[1], c[2] - Game.origin_z), Vector3(c[3] - Game.origin_x, c[4], c[5] - Game.origin_z))
			cam.make_current()
			for i in 10:
				await get_tree().process_frame
		shot += 1
		await RenderingServer.frame_post_draw
		var fn := "%s/%s_%s%s.png" % [a.get("out", "/tmp"), place + (str(shot) if a.has("cam") else ""), item.get_slice("@", 1).replace(".", ""), a.get("tag", "")]
		get_viewport().get_texture().get_image().save_png(fn)
		print("SHOT %s -> %s ready=%dms draws=%d tris=%d" % [item, fn, Time.get_ticks_msec() - t0, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	get_tree().quit()
