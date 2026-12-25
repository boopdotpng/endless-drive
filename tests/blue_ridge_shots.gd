extends Node
## Many screenshots from one boot of the parkway.
## tools/run.sh gpu res://tests/blue_ridge_shots.tscn -- --mode=blue_ridge --dir=/tmp/br --list="name@mile@hour@season@cam;..."
## cam: empty for the chase view, or right,up,forward,yaw,pitch[,fov] relative to the road at that milepost.
var main: Node
var cam := Camera3D.new()

func _ready() -> void:
	print("boot at %d ms" % Time.get_ticks_msec())
	main = load("res://main.tscn").instantiate()
	add_child(main)
	print("booted at %d ms" % Time.get_ticks_msec())
	run.call_deferred()

func run() -> void:
	var args: Dictionary = main.args
	while not Game.world.is_ready_to_drive():
		await get_tree().process_frame
	var w: Node = Game.world
	for n in ["menu", "traffic", "autopilot", "music", "radio"]:
		if main.has_node(n):
			main.get_node(n).queue_free()
	Game.day_length_min = 0.0
	Game.rain = 0.0
	Game.wetness = 0.15
	cam.far = 100000.0
	cam.near = 0.1
	add_child(cam)
	DirAccess.make_dir_recursive_absolute(args.get("dir", "/tmp/br"))
	for s: String in String(args.list).split(";", false):
		var p := s.split("@")
		var i: int = w.station_at(float(p[1]))
		Game.time_of_day = float(p[2])
		w.set_season(p[3])
		w.teleport(i)
		for f in 3:
			await get_tree().physics_frame
		w._held = false                  # stay frozen for the picture
		Game.car.freeze = true
		main.camera.snap()
		w.forest.visible = not (p.size() > 5 and p[5] == "notrees")
		if p.size() > 4 and p[4] != "":
			var c := p[4].split_floats(",")
			var t: Transform3D = w.pose(i, 1)
			var f: Vector3 = -t.basis.z
			var o: Vector3 = w._scene(i) + t.basis.x * c[0] + Vector3.UP * c[1] + f * c[2]
			var yaw := atan2(-f.x, -f.z) - deg_to_rad(c[3])
			cam.fov = c[5] if c.size() > 5 else 60.0
			cam.global_transform = Transform3D(Basis.from_euler(Vector3(deg_to_rad(c[4]), yaw, 0)), o)
			cam.make_current()
		else:
			main.camera.make_current()
		var atmo: Node = main.get_node("atmosphere")
		atmo.snap()
		var t0 := Time.get_ticks_msec()
		var calm := 0
		var said := 0
		while calm < 25 and Time.get_ticks_msec() - t0 < 12000:
			await get_tree().process_frame
			calm = calm + 1 if w.settled() and w.is_ready_to_drive() else 0
			if args.has("verbose") and Time.get_ticks_msec() - said > 1000:
				said = Time.get_ticks_msec()
				print("  %d ms: busy %d, ready %s, terrain tiles %d, road %d, cells %d" % [said - t0, w._busy, w._ready_to_drive, w._tiles.size(), w._chunks.size(), w.forest._cells.size()])
		atmo.snap()
		for f in 6:
			await get_tree().process_frame
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
		if DisplayServer.get_name() != "headless":
			get_viewport().get_texture().get_image().save_png("%s/%s.png" % [args.get("dir", "/tmp/br"), p[0]])
		var rs := RenderingServer
		print("%s: settled in %d ms, draws %d, tris %.2f M, cells %d, video %d MB" % [p[0], Time.get_ticks_msec() - t0, rs.get_rendering_info(rs.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			rs.get_rendering_info(rs.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1e6, w.forest.stats.cells, rs.get_rendering_info(rs.RENDERING_INFO_VIDEO_MEM_USED) / 1048576])
	get_tree().quit()
