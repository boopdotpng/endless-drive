extends Node3D
## Captures San Francisco screenshots or postcards in one GPU run.
## Usage: tools/run.sh gpu res://tests/sf_shots.tscn -- --mode=sf --clean --jobs=/tmp/sf_jobs.txt
## Job line format (space-separated key=value):
##   place=hyde time=18.2 out=/abs.png [cam=x,y,z look=x,y,z fov=55] [abs_y=1] [hide_car=1] [wait=6] [jpg=1280x800]
##   (cam/look are map metres; y is metres above ground_y unless abs_y=1)
func _ready() -> void:
	var base := {}
	for s in OS.get_cmdline_user_args():
		var kv := s.trim_prefix("--").split("=", true, 1)
		base[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	print("SF_SHOTS waiting main.released")
	while not main.released:
		await get_tree().process_frame
	print("SF_SHOTS released!")
	Game.day_length_min = 0.0
	var atm := main.get_node_or_null("atmosphere")
	if atm:
		atm.set("weather_locked", true)
	var cam := Camera3D.new()
	cam.far = 25000.0
	cam.near = 0.3
	add_child(cam)
	var lines := PackedStringArray()
	if base.has("jobs"):
		lines = FileAccess.get_file_as_string(base.jobs).strip_edges().split("\n")
	else:
		lines = [""]
	for raw in lines:
		var line := raw.strip_edges()
		if line.begins_with("#"):
			continue
		var arg := base.duplicate()
		for tok in line.split(" ", false):
			var kv := tok.split("=", true, 1)
			arg[kv[0]] = kv[1] if kv.size() > 1 else "1"
		if not arg.has("out"):
			continue
		var world: Node3D = Game.world
		Game.time_of_day = float(arg.get("time", "18.2"))
		Game.wetness = float(arg.get("wet", "0.08"))
		if arg.has("place"):
			var pose: Transform3D = world.pose_of(arg.place)
			Game.car.global_transform = pose
			Game.car.linear_velocity = Vector3.ZERO
			Game.car.angular_velocity = Vector3.ZERO
			Game.car.visible = not arg.has("hide_car")
		if atm and atm.has_method("snap"):
			atm.snap()
		# Force world streaming around camera / car target.
		var target_pos := Game.car.global_position
		if arg.has("cam"):
			var cv := _v3(arg.cam)
			var lv := _v3(arg.look)
			var abs_y := arg.has("abs_y")
			var cy: float = cv.y if abs_y else float(world.ground_y(cv.x, cv.z)) + cv.y
			var ly: float = lv.y if abs_y else float(world.ground_y(lv.x, lv.z)) + lv.y
			var p := Vector3(cv.x - Game.origin_x, cy, cv.z - Game.origin_z)
			var l := Vector3(lv.x - Game.origin_x, ly, lv.z - Game.origin_z)
			cam.fov = float(arg.get("fov", "54"))
			cam.look_at_from_position(p, l)
			cam.make_current()
			# Move car near camera if hide_car so streaming centres on the view.
			if arg.has("hide_car"):
				Game.car.visible = false
				Game.car.freeze = true
				Game.car.global_position = p
			target_pos = p
		else:
			Game.car.visible = true
			Game.car.freeze = false
			var rig := main.get_node_or_null("camera_rig")
			if rig and rig.has_node("Camera3D"):
				rig.get_node("Camera3D").make_current()
		var wait_s := float(arg.get("wait", "5.0"))
		var deadline := Time.get_ticks_msec() + int(wait_s * 1000.0)
		var min_end := Time.get_ticks_msec() + mini(1200, int(wait_s * 1000.0))
		while Time.get_ticks_msec() < deadline:
			await get_tree().process_frame
			if Time.get_ticks_msec() > min_end and world.is_loaded():
				break
		if arg.has("cam"):
			var cv2 := _v3(arg.cam)
			var lv2 := _v3(arg.look)
			var abs_y2 := arg.has("abs_y")
			var cy2: float = cv2.y if abs_y2 else float(world.ground_y(cv2.x, cv2.z)) + cv2.y
			var ly2: float = lv2.y if abs_y2 else float(world.ground_y(lv2.x, lv2.z)) + lv2.y
			cam.look_at_from_position(Vector3(cv2.x - Game.origin_x, cy2, cv2.z - Game.origin_z), Vector3(lv2.x - Game.origin_x, ly2, lv2.z - Game.origin_z))
			cam.make_current()
		if atm and atm.has_method("snap"):
			atm.snap()
		for i in 12:
			await get_tree().process_frame
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			var out_path: String = arg.out
			if arg.has("jpg"):
				var sz := String(arg.jpg).split("x")
				if sz.size() == 2:
					img.resize(int(sz[0]), int(sz[1]), Image.INTERPOLATE_LANCZOS)
				img.save_jpg(out_path, 0.90)
			elif out_path.ends_with(".jpg"):
				img.save_jpg(out_path, 0.92)
			else:
				img.save_png(out_path)
		print("SF_SHOT %s time=%.1f draws=%d tris=%d loaded=%s" % [String(arg.out).get_file(), Game.time_of_day,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			str(world.is_loaded())])
	get_tree().quit()

static func _v3(s: String) -> Vector3:
	var p := s.split_floats(",")
	return Vector3(p[0], p[1], p[2])
