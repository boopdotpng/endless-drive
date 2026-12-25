extends Node
## Several Keys screenshots in one run. tools/run.sh gpu res://tests/keys_shots.tscn -- --mode=keys --shots=NAME:MILE:HOUR[:x,y,z,yaw,pitch];...
## The optional camera is relative to the car, degrees. Files go to shots/keys/NAME.png. --still parks the car, --hold=SECONDS per shot.
var main: Node

func _ready() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	_run.call_deferred()

func _run() -> void:
	var list := ""
	var hold := 2.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			list = a.trim_prefix("--shots=")
		elif a.begins_with("--hold="):
			hold = float(a.trim_prefix("--hold="))
	while not main.released:
		await get_tree().process_frame
	print("BOOT %d ms" % Time.get_ticks_msec())
	Game.day_length_min = 0.0
	var w: RouteWorld = Game.world
	var cam := Camera3D.new()
	cam.far = 26000.0
	cam.near = 0.2
	add_child(cam)
	for e in list.split(";", false):
		var f := e.split(":")
		var i := roundi((float(w.parts.mile0) - float(f[1])) * 1609.344 / w.data.step)
		Game.time_of_day = float(f[2])
		w.teleport(clampi(i, 5, w.data.count - 6))
		main.get_node("atmosphere").snap()
		w._sky_t = 0.0
		main.camera.make_current()
		main.camera.snap()
		var t := 0.0
		while t < hold or (not w.settled() and t < 12.0):
			await get_tree().process_frame
			t += get_process_delta_time()
			Game.car.freeze = true
			if f.size() > 3:
				var c := f[3].split_floats(",")
				var b := Game.car.global_transform
				cam.global_transform = Transform3D(b.basis * Basis(Vector3.UP, deg_to_rad(-c[3])) * Basis(Vector3.RIGHT, deg_to_rad(c[4])), b * Vector3(c[0], c[1], c[2]))
				cam.make_current()
			else:
				main.camera.snap()
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("res://shots/keys/%s.jpg" % f[0], 0.92)
		print("SHOT %s busy=%d draws=%d tris=%d" % [f[0], w._busy, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	get_tree().quit()
