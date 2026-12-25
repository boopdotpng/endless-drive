extends Node
## Can a world be driven? Loads -- --mode=NAME, lets the autopilot drive 40 s, reports.
func _ready() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	var t0 := Time.get_ticks_msec()
	while not main.released and Time.get_ticks_msec() - t0 < 35000:
		await get_tree().process_frame
	var ready_s := (Time.get_ticks_msec() - t0) / 1000.0
	if not main.released or Game.world == null:
		print("SMOKE %s NOT READY after %.0fs" % [Game.mode, ready_s])
		get_tree().quit(1)
		return
	var ap: Autopilot = main.get_node("autopilot")
	ap.set_active(true)
	var resets := [0]
	Game.car_reset.connect(func() -> void: resets[0] += 1)
	var dist := 0.0
	var top := 0.0
	var jolt := 0.0
	var air := 0
	var vy := 0.0
	var steps := 0
	var t1 := Time.get_ticks_msec()
	while steps < 4800 and Time.get_ticks_msec() - t1 < 28000:
		await get_tree().physics_frame
		steps += 1
		var v := Game.car.linear_velocity
		dist += v.length() / 120.0
		top = maxf(top, v.length())
		if steps > 240:
			jolt = maxf(jolt, absf(v.y - vy))
			air += 0 if Game.car.wheel_contact.has(true) else 1
		vy = v.y
	var ok: bool = resets[0] == 0 and dist > steps / 120.0 * 6.0 and air < steps * 0.02
	print("SMOKE %s %s load=%.1fs drove=%.0fm in %.0fs top=%.0fkm/h resets=%d airborne=%.1f%% jolt=%.2f lanes=%d" % [Game.mode, "OK" if ok else "ROUGH", ready_s, dist, steps / 120.0, top * 3.6, resets[0], 100.0 * air / maxi(steps, 1), jolt, Game.world.get_lanes(Game.car.global_position, 200.0).size()])
	get_tree().quit()
