extends Node
## Drives the real car on San Francisco's iconic steep hills & bridges (Lombard, Filbert, Jones, Hyde, Embarcadero,
## Golden Gate Bridge, Bay Bridge) to verify 0 resets, 0 script errors, and smooth hill/crest behaviour.
func _ready() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	while not main.released:
		await get_tree().process_frame
	var ap := main.get_node("autopilot")
	ap.set_active(true)
	var places := ["hyde", "lombard", "filbert", "jones", "embarcadero", "golden_gate_bridge", "bay_bridge", "alamo"]
	var total_resets := 0
	var resets := [0]
	Game.car_reset.connect(func() -> void: resets[0] += 1)
	for place: String in places:
		resets[0] = 0
		var pose: Transform3D = Game.world.pose_of(place)
		Game.car.global_transform = pose
		Game.car.linear_velocity = Vector3.ZERO
		Game.car.angular_velocity = Vector3.ZERO
		var start := Game.car.global_position
		var dist := 0.0
		var prev := start
		var air := 0
		var max_v := 0.0
		var max_jolt := 0.0
		var prev_vy := 0.0
		var min_y := 1e9
		var max_y := -1e9
		var steps := 1440  # 12 s per place at 120 Hz
		for i in steps:
			await get_tree().physics_frame
			var p := Game.car.global_position
			dist += p.distance_to(prev)
			prev = p
			var v := Game.car.linear_velocity
			max_v = maxf(max_v, v.length())
			if Game.car.wheel_contact.count(true) == 0:
				air += 1
			if i > 10:
				max_jolt = maxf(max_jolt, absf(v.y - prev_vy) * 120.0)
			prev_vy = v.y
			min_y = minf(min_y, p.y)
			max_y = maxf(max_y, p.y)
		total_resets += resets[0]
		print("SF_HILL %-20s drove=%4.0fm elev=%.1f..%.1fm top=%3.0fkm/h air=%4.1f%% jolt=%5.1f resets=%d" % [
			place, dist, min_y, max_y, max_v * 3.6, 100.0 * air / steps, max_jolt, resets[0]])
	print("SF_HILLS TOTAL_RESETS=%d" % total_resets)
	get_tree().quit(0 if total_resets == 0 else 1)
