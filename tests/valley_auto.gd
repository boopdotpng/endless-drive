extends Node
## The autopilot on real Valley roads. tools/run.sh cpu res://tests/valley_auto.tscn -- --mode=valley --watch --place=mulholland --secs=70
func _ready() -> void:
	var secs := 70.0
	var place := "?"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--secs="):
			secs = float(a.trim_prefix("--secs="))
		elif a.begins_with("--place="):
			place = a.trim_prefix("--place=")
	var main: Node = load("res://main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)
	await get_tree().process_frame
	await get_tree().process_frame
	while not main.released:
		await get_tree().process_frame
	var resets := [0]
	Game.car_reset.connect(func() -> void: resets[0] += 1)
	var ap: Autopilot = main.get_node("autopilot")
	var dist := 0.0
	var worst := 0.0
	var off := 0
	var slow := 0
	var bump := 0.0
	var last := 0.0
	var n := int(secs * 120)
	var from := Vector2(Game.origin_x + Game.car.position.x, Game.origin_z + Game.car.position.z)
	for i in n:
		await get_tree().physics_frame
		var v := Game.car.linear_velocity
		dist += v.length() / 120.0
		if i > 240:
			worst = maxf(worst, absf(ap.cross_track))
			off += int(absf(ap.cross_track) > 3.4)
			slow += int(v.length() < 1.0)
			bump = maxf(bump, absf(v.y - last))
		last = v.y
		if i % 360 == 0 and OS.get_cmdline_user_args().has("--trace"):
			print("  t%d v%.1f gas%.2f brk%.2f limit%.0f signal%.0f path%d pos%s" % [i / 120, v.length(), Game.car.throttle, Game.car.brake, ap._limit, ap._signal_speed(v.length()), ap.path.size(), Game.car.global_position])
	var to := Vector2(Game.origin_x + Game.car.position.x, Game.origin_z + Game.car.position.z)
	print("AUTO %s km=%.2f resets=%d worst_x=%.1f off=%.1f%% stopped=%.0f%% drifts=%d jolt=%.2f from %s to %s stream_us=%d" % [place, dist / 1000.0, resets[0], worst, 100.0 * off / n, 100.0 * slow / n, ap.drifts, bump, from.round(), to.round(), Game.world.dress.worst_us])
	get_tree().quit()
