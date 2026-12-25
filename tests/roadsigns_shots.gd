extends Node
## Screenshots of lights and signs in real worlds, or a contact sheet on the test lot.
## tools/run.sh gpu res://tests/roadsigns_shots.tscn -- --mode=lot --wet=0.7 --dir=/abs --shots=miami:0:19:35,lot:signs:22,lot:lights:22
## Fields: mode, junction (index into the data file's "places"; "-" = the world's own spawn), hour, metres before the stop line,
## optional view (chase, eye, side). lot takes a sheet name instead of a junction. --bench=SECONDS prints frame times with and without.
var args := {}

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	Game.day_length_min = 0.0
	Game.traffic_density = float(args.get("traffic", "0"))
	var free := Camera3D.new()
	free.fov = 60.0
	free.far = 9000.0
	add_child(free)
	for spec: String in args.shots.split(","):
		var f := spec.split(":")
		Game.time_of_day = float(f[2])
		var dist := float(f[3]) if f.size() > 3 else 35.0
		var view := f[4] if f.size() > 4 else "chase"
		if Game.mode != f[0]:
			main.start_mode(f[0])
		Game.time_of_day = float(f[2])
		if args.has("wet"):
			Game.wetness = float(args.wet)
		var rc: RoadControls = Game.world.get("controls") if "controls" in Game.world else null
		if rc == null:
			rc = Game.world.get_node_or_null("rs_test")
		if rc == null:
			rc = RoadControls.new()
			rc.name = "rs_test"
			Game.world.add_child(rc)
			rc.load("charlotte" if f[0] == "lot" else f[0])
			Game.world.child_entered_tree.connect(func(n: Node) -> void: _hide_old.call_deferred(n))
			for n in Game.world.get_children():
				_hide_old(n)
		var t0 := Time.get_ticks_msec()
		while not Game.world.is_ready_to_drive() and Time.get_ticks_msec() - t0 < 25000:
			await get_tree().process_frame
		var c := Game.car
		c.freeze = true
		if f[0] == "lot":
			_sheet(rc, f[1])
			c.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, 0.5, 0))
		elif f[1] != "-":
			var p: Array
			if f[1].contains(";"):
				p = Array(f[1].split(";")).map(func(s: String) -> float: return float(s))
			else:
				p = rc.header.places[int(f[1])]
			var d := Vector3(p[3], 0, p[4]).normalized()
			c.global_transform = Transform3D(Basis.looking_at(d), Vector3(p[0] - Game.origin_x, p[1] + 0.35, p[2] - Game.origin_z) - d * dist)
			c.reset_physics_interpolation()
		main.camera.snap()
		for k in str(args.get("hide", "")).split("+", false): # --hide=halo+text leaves kinds out, to find what draws what.
			if rc._kinds.has(k):
				rc._kinds[k].multimesh = null
				rc._kinds.erase(k)
				rc._kinds[k] = MultiMeshInstance3D.new()
				rc._kinds[k].multimesh = MultiMesh.new()
		var t := 0.0
		while t < float(args.get("wait", "4")):
			await get_tree().process_frame
			t += get_process_delta_time()
		if view != "chase":
			var b := c.global_basis
			free.global_position = c.global_position + (Vector3(0, 1.1, 0) if view == "eye" else b.x * 7.0 + Vector3(0, 2.0, 0))
			free.global_basis = Basis.looking_at(-b.z + Vector3(0, 0.05, 0) + (b.x * -0.35 if view == "side" else Vector3.ZERO))
			free.make_current()
			c.visible = false
			for q in 24:
				await get_tree().process_frame
		if args.has("bench"):
			await _bench(rc, spec)
		else:
			await RenderingServer.frame_post_draw
			var im := get_viewport().get_texture().get_image()
			im.resize(1382, 864)
			im.save_png("%s/%s.png" % [args.dir, spec.replace(":", "_").replace(";", "_")])
		c.visible = true
		main.camera.make_current()
		print("SHOT %s draws=%d stats=%s controls=%d" % [spec, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), rc.stats, rc.get_controls(c.global_position, 200.0).size()])
	get_tree().quit()

## The city engine's plain heads, until it drops them itself.
func _hide_old(n: Node) -> void:
	if not is_instance_valid(n) or not "kit" in Game.world or not "signal_head" in Game.world.kit:
		return
	for m in n.get_children():
		if m is MultiMeshInstance3D and m.multimesh.mesh == Game.world.kit.signal_head:
			m.visible = false

func _bench(rc: RoadControls, spec: String) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var out := []
	for on: bool in [false, true, false, true]:
		rc.visible = on
		rc.set_process(on)
		for q in 30:
			await get_tree().process_frame
		var t := Time.get_ticks_usec()
		var n := 0
		while Time.get_ticks_usec() - t < float(args.bench) * 1e6:
			await get_tree().process_frame
			n += 1
		out.append("%s %.3f ms %d draws" % ["with" if on else "without", (Time.get_ticks_usec() - t) / 1000.0 / n, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	print("BENCH ", spec, " ", out)

func _sheet(rc: RoadControls, what: String) -> void:
	rc._signs.clear()
	rc._lights.clear()
	if what == "lights":
		for i in 6:
			var x := (i - 2.5) * 11.0
			var z := -26.0
			var arm := [6.0, 8.0, 4.6, 6.0, 7.5, 7.0][i] as float
			rc._add_light(PackedFloat64Array([x - 3.0, 0, z + 14.0, 0, -1, x + 3.5, 0, z, arm, x - 7.0, 0, z, 0, 3.0, -RoadControl.now() - 3.8 + [30, 72, 40, 72, 30, 40][i] - 0.0, 30, 72, 0, i, 0, 2, i]))
	else:
		var names := ["stop", "yield", "speed_35", "speed_55", "curve_r", "adv_25", "chevron_r", "merge", "no_parking", "one_way_r", "I_95", "US_1", "CA_1", "deer", "rocks", "bridge_ices", "ped", "school", "road_work", "dead_end", "overlook", "exit", "jp_stop", "kmh_40", "jp_ped", "JN_246", "ae_stop", "ae_kmh_80", "E_E11", "mile"]
		for i in names.size():
			var q := SignKit.face(names[i])
			var row := i / 10
			rc._put(rc._signs, RoadControls.CELL, PackedFloat64Array([(i % 10 - 4.5) * (1.25 + row * 0.62), 0, -8.5 - row * 5.0, 0, -1, q, SignKit.cells[q][6] + row * 1.2, 0]))
		for i in 3:
			rc._put(rc._signs, RoadControls.CELL, PackedFloat64Array([(i - 1) * 11.0, 0, -52.0, 0, -1, -1 - rc._legends.find_custom(func(c: Array) -> bool: return c[5] > 1.0) - i, 6.2, 1]))
	rc._at = Vector2(INF, INF)
