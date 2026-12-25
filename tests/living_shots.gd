extends Node
## Takes framed verification shots of LivingWorld harbour boats and sky planes in a real world.
## Usage: tools/run.sh gpu res://tests/living_shots.tscn -- --mode=tokyo --time=19.2 --out=/abs/dir

func _ready() -> void:
	var out_dir := "/tmp/living_shots"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.get_slice("=", 1)
	DirAccess.make_dir_recursive_absolute(out_dir)

	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	var t0 := Time.get_ticks_msec()
	while not main.released and Time.get_ticks_msec() - t0 < 25000:
		await get_tree().process_frame
	for i in 12:
		await get_tree().process_frame

	var lw: Node3D = main.get_node_or_null("living_world")
	if lw == null:
		push_error("living_world missing")
		get_tree().quit(1)
		return

	# Shot 1: In-game driver view right at spawn
	await RenderingServer.frame_post_draw
	var p1 := out_dir.path_join("%s_driver.png" % Game.mode)
	get_viewport().get_texture().get_image().save_png(p1)
	print("SHOT ", p1)

	# Shot 2: Harbour vantage looking directly at a drifting boat + distant sky plane
	var cam := Camera3D.new()
	cam.far = 16000.0
	cam.fov = 48.0
	add_child(cam)
	cam.make_current()

	if lw._boats.size() > 0:
		var xf: Transform3D = lw._boats_mm.multimesh.get_instance_transform(0)
		var bpos: Vector3 = lw._boats_root.global_position + xf.origin
		var fwd: Vector3 = (-xf.basis.z).normalized()
		var side: Vector3 = xf.basis.x.normalized()
		var eye := bpos - fwd * 120.0 + side * 145.0 + Vector3(0.0, 26.0, 0.0)
		cam.look_at_from_position(eye, bpos + Vector3(0.0, 6.0, 0.0), Vector3.UP)
		for i in 6:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var p2 := out_dir.path_join("%s_boat_harbour.png" % Game.mode)
		get_viewport().get_texture().get_image().save_png(p2)
		print("SHOT ", p2)

	if lw._planes.size() > 0:
		var pxf: Transform3D = lw._planes_mm.multimesh.get_instance_transform(0)
		var ppos: Vector3 = pxf.origin
		var car_pos := Game.car.global_position
		var dir_to_plane := (ppos - car_pos).normalized()
		var eye := car_pos + Vector3(0.0, 18.0, 0.0)
		cam.fov = 38.0
		cam.look_at_from_position(eye, ppos - dir_to_plane * 0.0, Vector3.UP)
		for i in 6:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var p3 := out_dir.path_join("%s_sky_plane.png" % Game.mode)
		get_viewport().get_texture().get_image().save_png(p3)
		print("SHOT ", p3)

	get_tree().quit(0)
