extends Node
## Aims the car at real trees of a world and checks that the trunk stops it. Also times PlantTrunks.
## tools/run.sh cpu res://tests/foliage_trunks.tscn -- --mode=manhattan
func _ready() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	var t0 := Time.get_ticks_msec()
	while not main.released and Time.get_ticks_msec() - t0 < 35000:
		await get_tree().process_frame
	for i in 240:
		await get_tree().physics_frame
	var pt := PlantTrunks.node
	if pt == null:
		print("TRUNKS %s FAIL no solid plants" % Game.mode)
		get_tree().quit(1)
		return
	if " ".join(OS.get_cmdline_user_args()).contains("--soft"): # proof that the test can fail
		pt.set_physics_process(false)
		for t: Node3D in pt.solid.keys():
			pt._drop(t)
	Game.car.control_enabled = false
	Game.car.set_physics_process(false)          # aim by hand, without grip or engine
	var space := Game.car.get_world_3d().direct_space_state
	var tried := 0
	var hit := 0
	var soft_ok := false
	var clear_from := Vector3.INF
	var clear_dir := Vector3.ZERO
	var used := {}
	var near := []
	for t: Node3D in PlantTrunks.tiles:
		for k: Vector2i in t.trunks:
			var a: PackedFloat32Array = t.trunks[k]
			for q in a.size() / 4:
				var at := t.global_position + Vector3(a[q * 4], a[q * 4 + 1], a[q * 4 + 2])
				var d := at.distance_to(Game.car.global_position)
				if d < 400.0:
					near.append([d, at, a[q * 4 + 3], t.name])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for e: Array in near:
		if tried >= 6:
			break
		var at: Vector3 = e[1]
		if used.has(Vector2i(at.x / 12.0, at.z / 12.0)):
			continue
		used[Vector2i(at.x / 12.0, at.z / 12.0)] = true
		# A clear run-up of 12 m from some side.
		var from := Vector3.INF
		var dir := Vector3.ZERO
		for s in 12:
			var d := Vector3(cos(s * TAU / 12.0), 0, sin(s * TAU / 12.0))
			var clear := true
			for side: float in [-1.1, 0.0, 1.1]:
				var o := d.cross(Vector3.UP) * side
				if not space.intersect_ray(PhysicsRayQueryParameters3D.create(at + d * 13.0 + o + Vector3(0, 1.1, 0), at + d * 1.6 + o + Vector3(0, 1.1, 0), 1)).is_empty():
					clear = false
			var over := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + d * 11.0 + Vector3(0, 40.0, 0), at + d * 11.0 + Vector3(0, 0.2, 0), 1))
			if not over.is_empty():
				clear = false
			if clear:
				from = at + d * 11.0
				dir = -d
				break
		if from == Vector3.INF:
			continue
		if clear_from == Vector3.INF:
			clear_from = from
			clear_dir = dir
		var car := Game.car
		car.place(Transform3D(Basis.looking_at(dir), from + Vector3(0, 1.0, 0)))
		for i in 30:
			car.linear_velocity = Vector3.ZERO
			car.global_position = from + Vector3(0, 1.0, 0)
			await get_tree().physics_frame
		car.gravity_scale = 0.0
		car.angular_velocity = Vector3.ZERO
		car.linear_velocity = dir * 14.0
		var through := false
		for i in 150:
			await get_tree().physics_frame
			var rel := (car.global_position - at)
			if rel.dot(dir) > 1.0 and absf(rel.dot(dir.cross(Vector3.UP))) < 1.0:
				through = true
		car.gravity_scale = 1.0
		tried += 1
		if not through:
			hit += 1
		else:
			print("  drove through %s at %s, radius %.2f, car %s" % [e[3], at, e[2], car.global_position])
	if clear_from != Vector3.INF:
		# Verify soft bushes placed via Plants.place() do not block the car (high above ground so no other tree interferes).
		var start := clear_from + Vector3(0, 25.0, 0)
		var bush_at := start + clear_dir * 4.5
		var sbuf := PackedFloat32Array()
		Plants.put(sbuf, 0.0, 0.0, 0.0, 1.0, 0.0)
		var bush := Plants.place("shrub", sbuf)
		bush.position = bush_at
		Game.world.add_child(bush)
		var car := Game.car
		car.place(Transform3D(Basis.looking_at(clear_dir), start + Vector3(0, 1.0, 0)))
		for i in 15:
			car.linear_velocity = Vector3.ZERO
			car.global_position = start + Vector3(0, 1.0, 0)
			await get_tree().physics_frame
		car.gravity_scale = 0.0
		car.angular_velocity = Vector3.ZERO
		car.linear_velocity = clear_dir * 14.0
		for i in 120:
			await get_tree().physics_frame
			if (car.global_position - bush_at).dot(clear_dir) > 1.5:
				soft_ok = bush.trunks.is_empty()
				break
		car.gravity_scale = 1.0
		bush.queue_free()
	var ok := tried > 0 and hit == tried and soft_ok
	print("TRUNKS %s %s stopped %d of %d, soft bush %s, tiles %d, solid now %d, in lanes and left soft %d, worst step %d us" % [Game.mode, "OK" if ok else "FAIL", hit, tried, "OK" if soft_ok else "FAIL", PlantTrunks.tiles.size(), pt.count, pt.skipped, pt.worst_us])
	get_tree().quit(0 if ok else 1)
