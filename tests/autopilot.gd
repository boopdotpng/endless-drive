extends Node3D
## Four minutes of self-driving on a circuit, faster than real time. -- --car=ID --trace
func reset_car() -> void:
	resets += 1
	Game.car.place(Game.world.get_spawn())
	Game.car_reset.emit()
var resets := 0
func _ready() -> void:
	Game.wetness = 0.4
	for a in ["auto", "throttle", "brake", "steer_left", "steer_right", "handbrake"]:
		InputMap.add_action(a)
	Game.world = load("res://tests/loop_world.gd").new()
	add_child(Game.world)
	var car := Car.new()
	var trace := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--car="): car.apply_spec(CarSpec.find(a.trim_prefix("--car=")))
		trace = trace or a == "--trace"
	add_child(car)
	Game.car = car
	car.place(Game.world.get_spawn())
	var ap := Autopilot.new()
	add_child(ap)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lead="): ap.lead_time = float(a.trim_prefix("--lead="))
		if a.begins_with("--line="): ap.line_gain = float(a.trim_prefix("--line="))
	ap.set_active(true)
	var worst := 0.0
	var big := 0.0
	var off := 0
	var dist := 0.0
	var spin := 0
	var slide_t := 0.0
	var n := 120 * 240
	for i in n:
		await get_tree().physics_frame
		var x := absf(ap.cross_track)
		worst = maxf(worst, x)
		if x > 3.4 and trace and i % 24 == 0:
			print("OFF t%.1f st%d v%.1f drift%.0f x%.1f inside%.1f steer%.2f gas%.2f k%.3f" % [i / 120.0, ap.state, car.speed, rad_to_deg(car.drift_angle), ap.cross_track, ap.cross_track * ap._side, car.steer, car.throttle, ap._bend(ap.at + 2)])
		off += 1 if x > 3.4 else 0
		big = maxf(big, absf(car.drift_angle))
		spin += 1 if absf(car.drift_angle) > 1.2 else 0
		slide_t += 1.0 / 120.0 if absf(car.drift_angle) > 0.2 else 0.0
		dist += car.linear_velocity.length() / 120.0
		if false and i % 30 == 0 and i < 120 * 60:
			print("%.1f st%d v%.1f drift%.0f x%.1f steer%.2f gas%.2f brk%.2f k%.3f" % [i / 120.0, ap.state, car.speed, rad_to_deg(car.drift_angle), ap.cross_track, car.steer, car.throttle, car.brake, ap._bend(ap.at + 3)])
	var ok := resets == 0 and spin == 0 and off < n * 0.01 and worst < 4.5 and ap.drifts >= 6 and dist > 2500.0
	print("AUTOPILOT %s %s drifts=%d slide=%.0fs maxdrift=%.0f worst_x=%.1f off=%.1f%% km=%.1f resets=%d" % [car.spec.id, "OK" if ok else "FAILED", ap.drifts, slide_t, rad_to_deg(big), worst, 100.0 * off / n, dist / 1000.0, resets])
	get_tree().quit(0 if ok else 1)
