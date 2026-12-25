extends Node
## Many screenshots of the Valley in one run, to keep the GPU queue short.
## Usage: tools/run.sh gpu res://tests/valley_tour.tscn -- --mode=valley --time=18.35 --out=PREFIX --stops=overlook:18.35,palms:19:h=30:up=6
## A stop is place:hour with optional h= heading offset, up= metres above the road, back= metres behind, fov=. Writes shots/valley/PREFIX_place_hour.png.
var stops := PackedStringArray()
var out := "t"
var main: Node

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--stops="):
			stops = a.trim_prefix("--stops=").split(",")
		elif a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	main = load("res://main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)
	await get_tree().process_frame
	await get_tree().process_frame
	_tour()

func _tour() -> void:
	var cam := Camera3D.new()
	cam.far = 9000.0
	add_child(cam)
	for s in stops:
		var f := s.split(":")
		var opt := {"h": 0.0, "up": 0.0, "back": 0.0, "fov": 62.0, "pitch": 0.0, "side": 0.0}
		for o in f.slice(2):
			opt[o.get_slice("=", 0)] = float(o.get_slice("=", 1))
		var w: Node3D = Game.world
		var p: Array = w.meta.places[f[0]]
		var h := deg_to_rad(float(p[2]))
		var at: Dictionary = w.lanes.nearest(p[0], 1000.0 if f[0] == "none" else 40.0, p[1], Vector2(sin(h), -cos(h)))
		main._shift(Vector3(Game.origin_x - at.pos.x, 0, Game.origin_z - at.pos.z))
		Game.time_of_day = float(f[1])
		main.get_node("atmosphere").snap()
		var pose: Transform3D = w._pose(at)
		Game.car.freeze = true
		Game.car.place(pose)
		main.camera.snap()
		var t0 := Time.get_ticks_msec()
		w.dress._at = Vector2(INF, INF)
		while Time.get_ticks_msec() - t0 < 1500 or ((not w.dress._queue.is_empty() or not w.dress._busy.is_empty() or not w._queue.is_empty()) and Time.get_ticks_msec() - t0 < 12000):
			w._ready_ok = false
			await get_tree().process_frame
		w._ready_ok = true
		if opt.up > 0.0 or opt.back > 0.0 or opt.h != 0.0 or opt.side != 0.0:
			var b := pose.basis.rotated(Vector3.UP, -deg_to_rad(opt.h))
			cam.transform = Transform3D(b.rotated(b.x, deg_to_rad(opt.pitch)), pose.origin + Vector3(0, 1.6 + opt.up, 0) - pose.basis.x * -opt.side + pose.basis.z * opt.back)
			cam.fov = opt.fov
			cam.make_current()
		else:
			main.camera.make_current()
		for i in 25:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("res://shots/valley/%s_%s_%s.jpg" % [out, f[0], f[1]], 0.9)
		print("STOP %s load=%dms draws=%d tris=%.2fM" % [s, Time.get_ticks_msec() - t0, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1e6])
	get_tree().quit()
