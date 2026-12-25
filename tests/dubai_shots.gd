extends Node
## Many screenshots of Dubai from one launch.
## tools/run.sh gpu --resolution 1600x900 res://tests/dubai_shots.tscn -- --mode=dubai --time=19 --wet=0.05 --out=/tmp/ds --list=szr@19.05;downtown@13
## An item may add a free camera in map metres: name@time@x,y,z,tx,ty,tz. "fog" at the end of the name turns the morning fog on.
var main: Node

func _ready() -> void:
	main = load("res://main.tscn").instantiate()
	main.name = "Main"
	get_tree().root.add_child.call_deferred(main)
	await get_tree().process_frame
	await get_tree().process_frame
	var out := "/tmp/ds"
	var list := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a.begins_with("--list="): list = a.trim_prefix("--list=").split(";")
	var w: Node = Game.world
	var free := Camera3D.new()
	free.far = 9000.0
	add_child(free)
	for item in list:
		var f := item.split("@")
		var place: Array = w.meta.places.get(f[0], w.meta.places.szr)
		var h := deg_to_rad(place[2])
		if f.size() > 2:
			var v := f[2].split_floats(",")
			var at: Dictionary = w.lanes.nearest(v[0], 3.0, v[2])
			Game.car.place(w._pose(at))
		else:
			Game.car.place(w._pose(w.lanes.nearest(place[0], 3.0, place[1], Vector2(sin(h), -cos(h)))))
		Game.car.freeze = true
		Game.time_of_day = float(f[1])
		w._fog_forced = f[0].ends_with("fog")
		w.fog = 1.0 if w._fog_forced else 0.0
		await get_tree().physics_frame
		await get_tree().physics_frame
		main.get_node("atmosphere").snap()
		main.camera.snap()
		var until := Time.get_ticks_msec() + 9000
		while Time.get_ticks_msec() < until:
			await get_tree().process_frame
			if w.is_loaded() and w._hero_tasks.is_empty() and w._hero_done.is_empty() and Time.get_ticks_msec() > until - 8200:
				break
		if f.size() > 2:
			var v := f[2].split_floats(",")
			var o := Vector3(Game.origin_x, 0, Game.origin_z)
			free.look_at_from_position(Vector3(v[0], v[1], v[2]) - o, Vector3(v[3], v[4], v[5]) - o)
			free.make_current()
		else:
			main.camera.make_current()
		for i in 14:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("%s/%s_%s.jpg" % [out, f[0] if f.size() < 3 else f[0] + "_cam", f[1]], 0.9)
		print("shot %s draws %d tris %.2fM fps %d" % [item, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1e6, Engine.get_frames_per_second()])
	get_tree().quit()
