extends Node
## Lets the autopilot drive and says where and why it stops. tools/run.sh cpu res://tests/miami_drive.tscn -- --mode=miami --place=ocean
func _ready() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	while not main.released: await get_tree().process_frame
	main.get_node("autopilot").set_active(true)
	var car := Game.car
	Game.car_reset.connect(func() -> void: print("RESET"))
	var dist := 0.0
	var still := 0
	var t0 := Time.get_ticks_msec()
	var step := 0
	while step < 9000 and Time.get_ticks_msec() - t0 < 50000:
		await get_tree().physics_frame
		step += 1
		dist += car.linear_velocity.length() / 120.0
		still = still + 1 if car.linear_velocity.length() < 0.6 else 0
		if still == 360 or step % 1200 == 0:
			var p := car.global_position + Vector3(Game.origin_x, 0, Game.origin_z)
			var f := -car.global_basis.z
			var q := PhysicsShapeQueryParameters3D.new()
			var b := BoxShape3D.new()
			b.size = Vector3(2.2, 0.8, 8.0)
			q.shape = b
			q.transform = Transform3D(car.global_basis, car.global_position + f * 6.5 + Vector3.UP * 0.75)
			q.collision_mask = 7
			q.exclude = [car.get_rid()]
			var hit := get_viewport().world_3d.direct_space_state.intersect_shape(q, 4)
			print("%s t=%.0f s d=%.0f m at (%.0f, %.1f, %.0f) dir (%.2f, %.2f) v=%.1f ahead: %s" % ["STILL" if still == 360 else "     ", step / 120.0, dist, p.x, p.y, p.z, f.x, f.z, car.linear_velocity.length(), hit.map(func(h: Dictionary) -> String: return str(h.collider) + "/" + str(h.rid.get_id()))])
	var ap: Node = main.get_node("autopilot")
	print("limit %.1f signal %.1f path left %d lane %s" % [ap._limit, ap._signal_speed(0.0), ap.path.size() - ap.at, ap._lane_here().id if ap._lane_here() else -1])
	var ln: Lane = ap._lane_here()
	for c: RoadControl in Game.world.get_controls(car.global_position, 80.0):
		print("  control lane %d kind %d state %d phase %d/%d green %.0f dist %.0f" % [c.lane, c.kind, c.state(RoadControl.now()), c.phase, c.phases, c.green, c.position.distance_to(car.global_position)])
	print("sim %.1f s in %.1f s, process %.1f ms, physics %.1f ms" % [step / 120.0, (Time.get_ticks_msec() - t0) / 1000.0, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0])
	get_tree().quit()
