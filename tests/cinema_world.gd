extends Node
## Watch mode in the real game, any world.
## tools/run.sh cpu res://tests/cinema_world.tscn -- --mode=pch --watch [--seconds=90]
## tools/run.sh gpu --fixed-fps 30 res://tests/cinema_world.tscn -- --mode=pch --watch --sheet=/abs/dir --every=2 [--cinema=lead,pan]
func _ready() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	var args: Dictionary = main.args
	var c: Node = main.get_node("cinema")
	c.keep_log = true
	c._rng.seed = int(args.get("seed", "1"))
	if args.has("cinema"):
		c.only = (args.cinema as String).split(",")
	while not main.released:
		await get_tree().process_frame
	var sheet: String = args.get("sheet", "")
	var every := float(args.get("every", "2"))
	var secs := float(args.get("seconds", "90" if sheet == "" else "40"))
	if sheet != "":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var t := 0.0
	var shot_at := every
	var n := 0
	var bad := 0
	var hidden := 0
	var seen := 0
	var under := 0
	var stopped := 0.0
	var cuts := 0
	var beat_t := -9.0
	var was := 0.0
	var m: Node = main.get_node_or_null("music")
	while t < secs:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		t += dt
		if sheet != "":
			if t > shot_at:
				shot_at += every
				await RenderingServer.frame_post_draw
				var img := get_viewport().get_texture().get_image()
				img.resize(864, 540, Image.INTERPOLATE_LANCZOS)
				img.save_png("%s/%03d.png" % [sheet, n])
				print("%03d %s age %.1f v%.0f" % [n, c.shot, c.age, Game.car.speed])
				n += 1
			continue
		if m:
			beat_t = t if m.beat > was + 0.15 else beat_t
			was = m.beat
		if c.log_cuts.size() != cuts:
			cuts = c.log_cuts.size()
			var k: Dictionary = c.log_cuts[-1]
			print("%6.1f %-10s %4.1fs -> %-10s %-8s v%.0f k%.2f open %.2f roof %.1f %s" % [t, k.from, k.held, k.to, k.why, Game.car.speed, c._c.k, c._scene.get("open", -1), c._scene.get("roof", -1), k.note if k.why == "blocked" else ("%.0f ms after the beat" % ((t - beat_t) * 1000.0) if k.why == "beat" else "")])
		stopped += dt if Game.car.speed < 1.0 else 0.0
		if c._def.get("free", false):
			continue
		var car := Game.car.get_global_transform_interpolated().origin
		var eye: Vector3 = c.cam.global_position
		var space := Game.car.get_world_3d().direct_space_state
		seen += 1
		var q: Vector3 = c.cam.global_transform.affine_inverse() * (car + Vector3.UP * 0.6)
		var h := tan(deg_to_rad(c.cam.fov) * 0.5)
		bad += 0 if (q.z < 0.0 and absf(q.y / q.z) < h and absf(q.x / q.z) < h * 1.6) or c.shot == "whoosh" else 1
		hidden += 0 if space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, car + Vector3.UP * 0.8, 1)).is_empty() else 1
		under += 0 if space.intersect_ray(PhysicsRayQueryParameters3D.create(eye + Vector3.UP * 0.6, eye + Vector3.DOWN * 0.05, 1)).is_empty() else 1
	print("WORLD %s out=%.1f%% hidden=%.1f%% under=%d of %d cuts=%d stopped=%.0fs" % [Game.mode, 100.0 * bad / maxi(seen, 1), 100.0 * hidden / maxi(seen, 1), under, seen, cuts, stopped])
	# The menu must be able to take the picture, and closing it must return the player's camera.
	var menu: Node = main.get_node_or_null("menu")
	if menu and sheet == "":
		var vp := get_viewport()
		menu.open()
		for i in 90:
			await get_tree().process_frame
		var a: bool = vp.get_camera_3d() == menu._cam
		menu.close()
		for i in 90:
			await get_tree().process_frame
		var b: bool = vp.get_camera_3d() == main.camera
		main.get_node("autopilot").set_active(true)
		for i in 30:
			await get_tree().process_frame
		var d: bool = vp.get_camera_3d() == c.cam
		main.get_node("autopilot").set_active(false)
		for i in 90:
			await get_tree().process_frame
		print("HANDOVER menu %s, back to player %s, watch again %s, returned %s" % [a, b, d, vp.get_camera_3d() == main.camera])
	get_tree().quit()
