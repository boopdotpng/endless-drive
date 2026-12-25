extends Node
## Several route screenshots from one launch.
## tools/run.sh gpu res://tests/route_shots.tscn -- --mode=pch --dir=/tmp/pch --shots=bixby:10:chase,bixby:18.6:bridge
## Each shot: place or km, hour, view (chase, bridge, under, air, back, hood, out), optionally :wet.
var main: Node

func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	main = load("res://main.tscn").instantiate()
	add_child(main)
	var dir: String = args.get("dir", "/tmp/route")
	DirAccess.make_dir_recursive_absolute(dir)
	Game.day_length_min = 0.0
	var world := Game.world as RouteWorld
	var cam := Camera3D.new()
	cam.far = 26000.0
	cam.near = 0.1
	cam.fov = 62.0
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(cam)
	while not world.is_ready_to_drive():
		await get_tree().process_frame
	print("first load %d ms" % Time.get_ticks_msec())
	for spec: String in String(args.shots).split(","):
		var f := spec.split(":")
		var i := int(world.data.meta.places[f[0]]) if world.data.meta.places.has(f[0]) else int(float(f[0]) * 1000.0 / world.data.step)
		Game.time_of_day = float(f[1])
		Game.wetness = float(f[3]) if f.size() > 3 else 0.15
		if main.has_node("atmosphere"):
			main.get_node("atmosphere").snap()
		Game.car.control_enabled = false
		Game.car.throttle = 0.0
		Game.car.brake = 1.0
		world.teleport(i, -1 if f[2] == "back" else 1)
		var t0 := Time.get_ticks_msec()
		while not (world.is_ready_to_drive() and world.settled()) and Time.get_ticks_msec() - t0 < 15000:
			await get_tree().process_frame
		main.camera.snap()
		var p := Game.car.global_transform
		var side := p.basis.x
		var ahead := -p.basis.z
		match f[2]:
			"chase", "back":
				main.camera.make_current()
			"hood":
				cam.look_at_from_position(p.origin + Vector3.UP * 1.3 + ahead * 0.2, p.origin + ahead * 30.0 + Vector3.UP * 0.8)
				cam.make_current()
			"bridge":
				# From the seaward side, looking at the nearest bridge ahead.
				var b: Dictionary = {}
				for q: Dictionary in world.data.meta.bridges:
					if q.b >= i and b.is_empty():
						b = q
				var m := int(b.a + b.b) / 2
				var c := world.pose(m, 1)
				var away: float = (b.b - b.a) * world.data.step
				var eye: Vector3 = c.origin + c.basis.x * away * 0.75 + c.basis.z * away * 0.45 + Vector3.UP * 6.0
				cam.look_at_from_position(eye, c.origin - Vector3.UP * away * 0.08)
				cam.make_current()
			"under":
				var q := p.origin + side * 45.0 - Vector3.UP * 30.0
				cam.look_at_from_position(q, p.origin + ahead * 60.0 - Vector3.UP * 28.0)
				cam.make_current()
			"air":
				cam.look_at_from_position(p.origin + Vector3.UP * 70.0 - ahead * 120.0 + side * 60.0, p.origin + ahead * 200.0)
				cam.make_current()
			"out":
				cam.look_at_from_position(p.origin + Vector3.UP * 3.0 + side * 9.0 + ahead * 14.0, p.origin + Vector3.UP * 1.0)
				cam.make_current()
		await get_tree().create_timer(0.5).timeout
		await RenderingServer.frame_post_draw
		var file := "%s/%s.png" % [dir, spec.replace(":", "_")]
		get_viewport().get_texture().get_image().save_png(file)
		print("%s draws %d tris %.2fM settle %d ms" % [file, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1e6, Time.get_ticks_msec() - t0])
	get_tree().quit()
