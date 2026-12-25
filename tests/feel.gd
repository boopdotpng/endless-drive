extends Node3D
## Numbers behind "does not turn enough" and "wobbles". Prints a table. -- --car=ID
var car: Car
func hold(v: float) -> void:
	car.throttle = clampf((v - car.speed) * 0.4 + 0.25, 0.0, 1.0)
	car.brake = 0.0
func _ready() -> void:
	Game.wetness = 0.0
	add_child(load("res://src/worlds/test_lot.gd").new())
	car = Car.new()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--car="): car.apply_spec(CarSpec.find(a.trim_prefix("--car=")))
	car.control_enabled = false
	add_child(car)
	Game.car = car
	for kmh: float in [40.0, 80.0, 120.0, 180.0]:
		var v := kmh / 3.6
		car.place(Transform3D.IDENTITY)
		car.steer = 0.0
		for i in 60: await get_tree().physics_frame
		car.linear_velocity = Vector3(0, 0, -v)
		for i in 60:
			hold(v)
			await get_tree().physics_frame
		# Full stick, moving at the speed a thumb does.
		var yaw := PackedFloat32Array()
		for i in 300:
			car.steer = move_toward(car.steer, 1.0, 1.0 / 120.0 * 6.0)
			hold(v)
			await get_tree().physics_frame
			yaw.append(-car.angular_velocity.y)
		var steady := 0.0
		for i in range(180, 300): steady += yaw[i] / 120.0
		var rise := 0
		while rise < 299 and yaw[rise] < steady * 0.9: rise += 1
		var now := car.linear_velocity.length()
		# A bump sideways at speed on a straight: how long does it shake?
		car.place(Transform3D.IDENTITY)
		car.steer = 0.0
		for i in 60: await get_tree().physics_frame
		car.linear_velocity = Vector3(0, 0, -v)
		for i in 60:
			hold(v)
			await get_tree().physics_frame
		car.angular_velocity.y += 0.25
		var flips := 0
		var last := 0.0
		var settle := 0
		for i in 360:
			hold(v)
			await get_tree().physics_frame
			var w := car.angular_velocity.y
			if absf(w) > 0.01:
				settle = i
				if last != 0.0 and signf(w) != signf(last): flips += 1
				last = w
		print("FEEL %s %3.0f km/h: %.2f g, %4.0f deg/s, radius %4.0f m, bite %.2f s, tail %4.1f deg | bump: %d swings, settles %.2f s" % [car.spec.id, kmh, steady * now / 9.81, rad_to_deg(steady), now / maxf(steady, 0.001), rise / 120.0, rad_to_deg(absf(car.drift_angle)), flips, settle / 120.0])
	get_tree().quit()
