extends Node
## Driver's view of a world at the leafiest lane near the start.
## tools/run.sh gpu res://tests/foliage_world.tscn -- --mode=manhattan --time=16 --out=/abs/x.png [--n=0] [--place=..]
func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	var t0 := Time.get_ticks_msec()
	while not main.released and Time.get_ticks_msec() - t0 < 35000:
		await get_tree().process_frame
	await get_tree().create_timer(float(args.get("load", "7"))).timeout
	var best := []
	var spots := {}
	for t: Node3D in PlantTrunks.tiles:
		for k: Vector2i in t.trunks:
			var o: Vector3 = t.global_position + Vector3(k.x * 16.0 + 8.0, 0, k.y * 16.0 + 8.0)
			var c := Vector2i(floori(o.x / 32.0), floori(o.z / 32.0))
			spots[c] = int(spots.get(c, 0)) + t.state[k].size()
	for l in Game.world.get_lanes(Game.car.global_position, 420.0):
		var pts := l.points
		var i := pts.size() / 2
		if i + 1 >= pts.size() or pts[0].distance_to(pts[-1]) < 25.0:
			continue
		var f := (pts[i + 1] - pts[i]).normalized()
		var n := 0
		for s in 4:
			var p := pts[i] + f * (12.0 + s * 26.0)
			n += mini(int(spots.get(Vector2i(floori(p.x / 32.0), floori(p.z / 32.0)), 0)), 6)
		best.append([n + l.width * 0.01, pts[i], f])
	best.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var pick := mini(int(args.get("n", "0")) * 7, best.size() - 1)
	if pick >= 0 and not args.has("stay"):
		Game.car.place(Transform3D(Basis.looking_at(best[pick][2]), best[pick][1] + Vector3(0, 0.6, 0)))
		main.camera.snap()
		print("PLACE score %.1f at map %.0f, %.0f" % [best[pick][0], best[pick][1].x + Game.origin_x, best[pick][1].z + Game.origin_z])
	Game.menu_open = false
	await get_tree().create_timer(3.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(args.out)
	print("DRAWS %d  TRIS %d  trunk step now %d us, worst %d us" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), PlantTrunks.node.time_us if PlantTrunks.node else 0, PlantTrunks.node.worst_us if PlantTrunks.node else 0])
	get_tree().quit()
