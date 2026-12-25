extends Node
## Headless verification for streetlamp knockdown + is_scene_ready() in Manhattan.

func _ready() -> void:
	Game.time_of_day = 22.0
	Game.day_length_min = 0.0
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	var t0 := Time.get_ticks_msec()
	while (Game.world == null or not Game.world.is_scene_ready()) and Time.get_ticks_msec() - t0 < 25000:
		await get_tree().process_frame
	var scene_s := (Time.get_ticks_msec() - t0) / 1000.0
	if Game.world == null or not Game.world.is_scene_ready():
		print("KNOCKDOWN FAIL: scene not ready after %.1fs" % scene_s)
		get_tree().quit(1)
		return
	var w := Game.world
	# Verify is_scene_ready() actually waited for immediate g & d tiles around spawn.
	var sx: float = w._spawn.origin.x + Game.origin_x
	var sz: float = w._spawn.origin.z + Game.origin_z
	var g_count := 0
	var d_count := 0
	for k: String in w._live:
		if k[0] == "g": g_count += 1
		elif k[0] == "d": d_count += 1
	var near_unloaded := 0
	for m: Dictionary in w._models:
		if m.lod < 0 and Vector2(m.map.x - sx, m.map.z - sz).length() < 450.0:
			near_unloaded += 1
	# Wait briefly so _lights_step populates active OmniLight3D lights around spawn.
	for i in 30:
		await get_tree().process_frame
	# Find the closest standing lamp to the car (preferring one currently lit by a pooled OmniLight3D).
	var car := Game.car
	var cmx := car.global_position.x + Game.origin_x
	var cmz := car.global_position.z + Game.origin_z
	var best_key := ""
	var best_rec: Array = []
	var best_d := INF
	for pass_lit in 2:
		for key: String in w._lamp_bases:
			for rec: Array in w._lamp_bases[key]:
				if rec[4]:
					continue
				if pass_lit == 0 and not w._light_of.has(rec[5]):
					continue
				var d := Vector2(float(rec[0]) - cmx, float(rec[2]) - cmz).length()
				if d < best_d:
					best_d = d
					best_key = key
					best_rec = rec
		if not best_rec.is_empty():
			break
	if best_rec.is_empty():
		print("KNOCKDOWN FAIL: no standing streetlamps found in _lamp_bases")
		get_tree().quit(1)
		return
	var pole_pos := Vector3(float(best_rec[0]) - Game.origin_x, float(best_rec[1]), float(best_rec[2]) - Game.origin_z)
	var dir := Vector3(0.0, 0.0, -1.0)
	var start_pos := pole_pos - dir * 8.0 + Vector3(0.0, 0.25, 0.0)
	# Ensure ground collision exists at our approach line and let _lights_step light this exact pole.
	w.ensure_ground(start_pos)
	w.ensure_ground(pole_pos)
	car.freeze = false
	car.control_enabled = false
	car.place(Transform3D(Basis.looking_at(dir, Vector3.UP), start_pos))
	for i in 35:
		await get_tree().process_frame
	var lv: Vector4 = best_rec[5]
	var had_light: bool = w._light_of.has(lv)
	var pooled_light: OmniLight3D = w._light_of.get(lv)
	var lamps_before: int = w._lamps[best_key].size()
	var mm_node: MultiMeshInstance3D = w._lamp_mm[best_key]
	var idx: int = best_rec[3]

	# Drive straight into the streetlamp at 18 m/s!
	car.place(Transform3D(Basis.looking_at(dir, Vector3.UP), start_pos))
	car.linear_velocity = dir * 18.0
	car.throttle = 0.7
	var hit := false
	for step in 180:
		await get_tree().physics_frame
		if best_rec[4]:
			hit = true
			break
	if not hit:
		print("KNOCKDOWN FAIL: car did not knock lamp after 180 ticks (car=%s pole=%s)" % [car.global_position, pole_pos])
		get_tree().quit(1)
		return

	var headless := DisplayServer.get_name() == "headless"
	var buf_after: PackedFloat32Array = w._lamp_buf.get(best_key, PackedFloat32Array())
	var buf_ok: bool = buf_after.size() >= (idx + 1) * 16 and buf_after[idx * 16 + 7] <= -400.0 and buf_after[idx * 16] == 0.0
	var mm_buf := mm_node.multimesh.buffer
	var xf_after := mm_node.multimesh.get_instance_transform(idx)
	var mm_ok: bool = headless or (xf_after.origin.y <= -400.0 and xf_after.basis.x.length() < 0.01) or (mm_buf.size() >= (idx + 1) * 16 and mm_buf[idx * 16 + 7] <= -400.0 and mm_buf[idx * 16] == 0.0)
	var hidden_ok: bool = buf_ok and mm_ok
	var lamps_after: int = w._lamps[best_key].size()
	var removed_ok: bool = lamps_after == lamps_before - 1
	var light_off_ok: bool = (not w._light_of.has(lv)) and (pooled_light == null or not pooled_light.visible)
	var spawned_ok: bool = not w._knocked_poles.is_empty()
	var body: RigidBody3D = w._knocked_poles[-1].body if spawned_ok else null
	var sparks_ok: bool = spawned_ok and is_instance_valid(w._knocked_poles[-1].sparks)
	var body_ok: bool = body != null and body is RigidBody3D and body.collision_layer == 0 and body.collision_mask == 1
	var vel0 := body.linear_velocity if body else Vector3.ZERO
	var launch_ok: bool = vel0.dot(dir) > 5.0 and vel0.y > 1.0
	var pos0 := body.global_position if body else Vector3.ZERO
	# Step 20 physics frames to confirm the pole tumbles forward and car keeps flowing smoothly.
	for step in 20:
		await get_tree().physics_frame
	var moved_fwd := (body.global_position - pos0).dot(dir) if is_instance_valid(body) else 0.0
	var car_fwd := car.linear_velocity.dot(dir)
	var flow_ok: bool = moved_fwd > 1.5 and car_fwd > 8.0
	var ready_ok: bool = g_count > 0 and d_count > 0 and near_unloaded == 0

	var all_ok: bool = ready_ok and hidden_ok and removed_ok and light_off_ok and body_ok and launch_ok and sparks_ok and flow_ok
	print("KNOCKDOWN %s scene_ready=%.2fs(g=%d,d=%d,unloaded=%d) had_light=%s hidden=%s removed=%s(%d->%d) light_off=%s body=%s launch=%.1fm/s(vy=%.1f) sparks=%s moved=%.2fm car_fwd=%.1fm/s" % [
		"PASS" if all_ok else "FAIL", scene_s, g_count, d_count, near_unloaded, had_light, hidden_ok, removed_ok, lamps_before, lamps_after,
		light_off_ok, body_ok, vel0.dot(dir), vel0.y, sparks_ok, moved_fwd, car_fwd
	])
	get_tree().quit(0 if all_ok else 1)
