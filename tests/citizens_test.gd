extends Node3D
## Verifies all 6 Blender citizen/wildlife GLB models (tri counts, UV2 limb masks, COLOR_0),
## strict sidewalk lane clearance on city streets, rain umbrella toggling with Game.rain,
## cozy car-proximity sidestep, pigeon scatter, origin shifting, Blue Ridge twilight deer, and zero leaks.

var fails := 0

func check(label: String, ok: bool, detail := "") -> void:
	if not ok:
		fails += 1
	print("%s %-42s %s" % ["PASS" if ok else "FAIL", label, detail])

func _ready() -> void:
	Game.day_length_min = 0.0
	Game.time_of_day = 15.0
	Game.wetness = 0.2
	Game.rain = 0.0

	# 1. Verify all 6 GLB models & zero node leaks when instantiating/freeing Citizens standalone
	var nodes_before := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var probe := Citizens.new()
	add_child(probe)
	await get_tree().process_frame
	var keys := probe.loaded_model_keys()
	check("all 6 citizen/wildlife GLBs loaded", keys.size() == 6, "loaded=%s" % str(keys))

	var all_uv2_ok := true
	var tri_summary := PackedStringArray()
	for k: String in ["walker", "umbrella", "seated", "dog", "bird", "deer"]:
		var m := probe.get_cached_mesh(k)
		if m == null or m.get_surface_count() != 1:
			all_uv2_ok = false
			continue
		var arr := m.surface_get_arrays(0)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var cols: Variant = arr[Mesh.ARRAY_COLOR]
		var uv2: Variant = arr[Mesh.ARRAY_TEX_UV2]
		var tris := (idx.size() / 3) if not idx.is_empty() else (verts.size() / 3)
		tri_summary.append("%s=%d" % [k, tris])
		if cols == null or uv2 == null or (uv2 as PackedVector2Array).is_empty():
			all_uv2_ok = false
	check("all 6 GLBs have 1 surf + COLOR + UV2", all_uv2_ok, " ".join(tri_summary))

	var wm := probe.get_cached_mesh("walker")
	var w_uv2: PackedVector2Array = wm.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
	var min_u := 99.0
	var max_u := -99.0
	var min_v := 99.0
	var max_v := -99.0
	for p: Vector2 in w_uv2:
		min_u = minf(min_u, p.x); max_u = maxf(max_u, p.x)
		min_v = minf(min_v, p.y); max_v = maxf(max_v, p.y)
	check("walker UV2 limb tags valid", min_u <= 0.12 and max_u >= 0.88 and min_v >= -0.01 and max_v >= 0.85,
		"u=[%.2f..%.2f] v=[%.2f..%.2f]" % [min_u, max_u, min_v, max_v])

	probe.free()
	await get_tree().process_frame
	var nodes_after := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	check("zero leaked nodes on Citizens free", nodes_after == nodes_before, "before=%d after=%d" % [nodes_before, nodes_after])

	# 2. Boot a live city world (check real_city compiles cleanly, else fall back to endless_city)
	var rc_script: GDScript = load("res://src/worlds/real_city/real_city.gd")
	var city_script: GDScript = load("res://src/worlds/manhattan/manhattan.gd") if (rc_script != null and rc_script.can_instantiate() and rc_script.get_script_method_list().size() > 0) else null
	var city_mode := "manhattan"
	if city_script == null or city_script.get_script_method_list().is_empty():
		city_script = load("res://src/worlds/city/endless_city.gd")
		city_mode = "city"
	var world: DriveWorld = city_script.new()
	if city_mode == "manhattan" and "start_place" in world:
		world.start_place = "times_square"
	add_child(world)
	Game.world = world

	var car := Car.new()
	car.control_enabled = false
	add_child(car)
	Game.car = car
	car.place(world.get_spawn())
	car.freeze = true

	var lw: Node3D = load("res://src/living/living_world.gd").new()
	lw.name = "living_world"
	add_child(lw)
	var cit: Citizens = lw.get_node("Citizens") as Citizens

	Game.mode = city_mode
	Game.mode_changed.emit(city_mode)

	var t0 := Time.get_ticks_msec()
	while not world.is_ready_to_drive() and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	for _i in 10:
		await get_tree().physics_frame
	for _retry in 6:
		cit.force_populate()
		if cit.walker_count() >= 20 and cit.dog_count() >= 1:
			break
		await get_tree().process_frame

	check("%s walkers spawned (>= 20)" % city_mode, cit.walker_count() >= 20, "walkers=%d seated=%d dogs=%d" % [cit.walker_count(), cit.seated_count(), cit.dog_count()])
	check("%s dogs spawned (>= 1)" % city_mode, cit.dog_count() >= 1, "dogs=%d" % cit.dog_count())
	check("%s pigeons spawned (>= 3)" % city_mode, cit.pigeon_count() >= 3, "pigeons=%d gulls=%d" % [cit.pigeon_count(), cit.seagull_count()])

	# 3. Strict driving-lane clearance & elevation grounding check for EVERY walker, seated figure, and dog
	var lane_violations := 0
	var y_violations := 0
	var car_y := car.global_position.y
	for w: Dictionary in cit._walkers:
		if not cit.is_point_clear_of_lanes(w.pos as Vector3, 0.75):
			lane_violations += 1
		if absf((w.pos as Vector3).y - car_y) > 25.0:
			y_violations += 1
	for s: Dictionary in cit._seated:
		if not cit.is_point_clear_of_lanes(s.pos as Vector3, 0.75):
			lane_violations += 1
		if absf((s.pos as Vector3).y - car_y) > 25.0:
			y_violations += 1
	for d: Dictionary in cit._dogs:
		if not cit.is_point_clear_of_lanes(d.pos as Vector3, 0.65):
			lane_violations += 1
		if absf((d.pos as Vector3).y - car_y) > 25.0:
			y_violations += 1
	check("ZERO citizens/dogs inside driving lanes", lane_violations == 0, "violations=%d" % lane_violations)
	check("ALL citizens/dogs grounded at street Y", y_violations == 0, "y_violations=%d" % y_violations)

	# 4. Rain umbrellas toggle cleanly with Game.rain
	check("umbrellas hidden when dry (rain=0)", cit.umbrella_count() == 0, "umbrellas=%d" % cit.umbrella_count())
	Game.rain = 0.85
	for _i in 50:
		await get_tree().process_frame
	var umb_on := cit.umbrella_count()
	check("umbrellas open in rain (rain=0.85)", umb_on >= int(cit.walker_count() * 0.5), "umbrellas=%d/%d" % [umb_on, cit.walker_count()])
	Game.rain = 0.0
	for _i in 50:
		await get_tree().process_frame
	check("umbrellas close when rain stops", cit.umbrella_count() == 0, "umbrellas=%d" % cit.umbrella_count())

	# 5. Cozy curb-sidestep when car approaches walker
	if cit.walker_count() > 0:
		var test_w: Dictionary = cit._walkers[0]
		var w_start: Vector3 = test_w.pos
		var approach := w_start - (test_w.outward as Vector3) * 2.5
		car.place(Transform3D(Basis.IDENTITY, approach))
		for _i in 55:
			await get_tree().process_frame
		var step_dist: float = (test_w.sidestep as Vector3).length()
		var moved_away: bool = (test_w.pos as Vector3).distance_to(approach) > w_start.distance_to(approach) + 1.0
		check("cozy sidestep moves walker away from car", bool(test_w.evading) and step_dist > 1.5 and moved_away,
			"evading=%s step=%.2fm" % [str(test_w.evading), step_dist])
	else:
		check("cozy sidestep moves walker away from car", false, "no walkers")

	# 6. Pigeon scatter when car approaches a perched pigeon
	if cit.pigeon_count() > 0:
		var test_p: Dictionary = cit._pigeons[0]
		var p_y0: float = (test_p.pos as Vector3).y
		car.place(Transform3D(Basis.IDENTITY, (test_p.pos as Vector3) + Vector3(3.0, 0.0, 0.0)))
		for _i in 40:
			await get_tree().process_frame
		check("pigeons scatter gracefully upward", bool(test_p.flying) and (test_p.pos as Vector3).y > p_y0 + 0.8,
			"flying=%s dy=+%.2fm" % [str(test_p.flying), (test_p.pos as Vector3).y - p_y0])

	# 7. Origin shift exactness (walkers)
	if cit.walker_count() > 0:
		var w0_before: Vector3 = cit._walkers[0].pos
		var shift := Vector3(1100.0, 0.0, -850.0)
		Game.origin_x -= shift.x
		Game.origin_z -= shift.z
		Game.origin_shifted.emit(shift)
		var w0_err: float = (cit._walkers[0].pos as Vector3).distance_to(w0_before + shift)
		check("origin_shifted moves walkers exactly", w0_err < 0.05, "w_err=%.4f" % w0_err)
	else:
		check("origin_shifted moves walkers exactly", false, "no walkers")

	# 8. Coastal seagulls check on PCH
	world.queue_free()
	await get_tree().process_frame
	var br: DriveWorld = load("res://src/worlds/blue_ridge/blue_ridge.gd").new()
	add_child(br)
	Game.world = br
	car.place(br.get_spawn())
	Game.mode = "blue_ridge"
	Game.mode_changed.emit("blue_ridge")
	var t_br := Time.get_ticks_msec()
	while not br.is_ready_to_drive() and Time.get_ticks_msec() - t_br < 8000:
		await get_tree().process_frame
	for _i in 20:
		await get_tree().physics_frame
	for _retry in 10:
		cit.force_populate()
		if cit.deer_count() >= 2:
			break
		await get_tree().physics_frame
		await get_tree().process_frame
	check("blue_ridge clears city walkers", cit.walker_count() == 0, "walkers=%d" % cit.walker_count())
	check("blue_ridge spawns twilight deer (>= 2)", cit.deer_count() >= 2, "deer=%d" % cit.deer_count())

	# 9. Seagulls on coastal mode (sf)
	Game.mode = "sf"
	Game.mode_changed.emit("sf")
	await get_tree().process_frame
	check("coastal mode (sf) spawns seagulls (>= 12)", cit.seagull_count() >= 12, "gulls=%d" % cit.seagull_count())

	br.queue_free()
	lw.queue_free()
	car.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

	print("CITIZENS TEST ", "OK" if fails == 0 else "%d FAILED" % fails)
	get_tree().quit(fails)
