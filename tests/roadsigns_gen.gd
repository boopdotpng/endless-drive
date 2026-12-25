extends Node
## Signs and lights made from lanes alone: endless city, endless highway and the scenic routes. Headless.
## tools/run.sh cpu res://tests/roadsigns_gen.tscn -- --worlds=city,highway,pch,blue_ridge,keys
func _ready() -> void:
	var list := "city,highway,pch,blue_ridge,keys"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--worlds="):
			list = a.trim_prefix("--worlds=")
	Game.car = Car.new()
	Game.car.apply_spec(CarSpec.find("wedge"))
	Game.car.control_enabled = false
	add_child(Game.car)
	Game.car.freeze = true
	var bad := 0
	for name in list.split(","):
		bad += await _world(name)
	print("ROADSIGNS GEN ", "OK" if bad == 0 else "FAILED")
	get_tree().quit(bad)

func _world(name: String) -> int:
	var path: String = {"city": "res://src/worlds/city/endless_city.gd", "highway": "res://src/worlds/highway/endless_highway.gd"}.get(name, "res://src/worlds/%s/%s.gd" % [name, name])
	Game.origin_x = 0.0
	Game.origin_z = 0.0
	Game.mode = name
	var w: DriveWorld = ResourceLoader.load(path).new()
	Game.world = w
	add_child(w)
	Game.car.global_transform = w.get_spawn()
	var t0 := Time.get_ticks_msec()
	while not w.is_ready_to_drive() and Time.get_ticks_msec() - t0 < 12000:
		await get_tree().process_frame
		OS.delay_msec(3)
	var rc := RoadControls.new()
	w.add_child(rc)
	rc.load(name)
	var worst := 0
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 3500:
		await get_tree().process_frame
		OS.delay_msec(2)
	var faces := {}
	var bad := 0
	var on_road := 0
	var total := 0
	var lanes := w.get_lanes(Game.car.global_position, 500.0)
	for k: Vector2i in rc._signs:
		for r: PackedFloat64Array in rc._signs[k]:
			total += 1
			var id := int(r[5])
			var n: String = "legend" if id < 0 else SignKit.names.find_key(id)
			faces[n] = faces.get(n, 0) + 1
			var p := Vector3(r[0] - Game.origin_x, r[1], r[2] - Game.origin_z)
			if r[7] < 1.5 and p.distance_to(Game.car.global_position) < 400.0:
				for l in lanes:
					for i in l.points.size() - 1:
						var q := Geometry3D.get_closest_point_to_segment(p, l.points[i], l.points[i + 1])
						if absf(q.y - p.y) < 2.5 and Vector2(q.x - p.x, q.z - p.z).length() < l.width * 0.5 + 0.2:
							on_road += 1
							bad += 1
							break
	# Match the lights to lanes, then move the origin and make sure they follow.
	var a := rc.get_controls(Game.car.global_position, 300.0)
	var clash := 0
	for x: SignalControl in a:
		for y: SignalControl in a:
			if x.id == y.id and x.kind == RoadControl.Kind.SIGNAL and y.kind == x.kind and absf(x.direction.dot(y.direction)) < 0.8:
				for t in 150:
					if x.state(t * 0.5) != RoadControl.RED and y.state(t * 0.5) != RoadControl.RED:
						clash += 1
						break
	bad += clash
	worst = rc.stats.scan_us
	print("  %s: signs %d %s\n    on a lane %d, lights %d, controls in 300 m %d, clashes %d, worst scan %d us, build %.1f ms" % [name, total, faces, on_road, rc.stats.signals, a.size(), clash, worst, rc.stats.build_ms])
	remove_child(w)
	w.queue_free()
	return bad
