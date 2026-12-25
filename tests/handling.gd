extends Node3D
## Scripted driver. Run headless with --fixed-fps 120 so it is faster than real time.
var car: Car
var fails := 0

func _ready() -> void:
	Game.wetness = 0.0
	Game.day_length_min = 0.0
	add_child(load("res://src/worlds/test_lot.gd").new())
	car = Car.new()
	car.control_enabled = false
	add_child(car)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--car="): car.apply_spec(CarSpec.find(a.trim_prefix("--car=")))
	Game.car = car
	_run()

func check(label: String, value: float, lo: float, hi: float) -> void:
	var ok := value >= lo and value <= hi
	fails += 0 if ok else 1
	print("%s %-28s %8.2f  [%.2f..%.2f]" % ["PASS" if ok else "FAIL", label, value, lo, hi])

func fresh(v := 0.0) -> void:
	car.throttle = 0.0; car.brake = 0.0; car.steer = 0.0; car.handbrake = 0.0
	car.place(Transform3D.IDENTITY)
	for i in 120: await get_tree().physics_frame
	car.linear_velocity = Vector3(0, 0, -v)
	for i in 3: await get_tree().physics_frame

func _run() -> void:
	await fresh()
	check("ride height", car.global_position.y, -0.05, 0.2)
	check("rest drift", car.linear_velocity.length(), 0.0, 0.05)
	var t := 0.0
	car.throttle = 1.0
	while car.speed < 27.78 and t < 20.0:
		await get_tree().physics_frame
		t += 1.0 / 120.0
	var humble := car.spec.torque < 230.0
	check("0-100 km/h s", t, 1.8, 10.0 if humble else 6.0)
	while t < 45.0:
		await get_tree().physics_frame
		t += 1.0 / 120.0
	check("top speed km/h", car.speed * 3.6, 150.0 if humble else 200.0, 350.0)
	await fresh(27.78)
	var z := car.global_position.z
	car.brake = 1.0
	while car.speed > 0.7: await get_tree().physics_frame
	check("100-0 km/h m", z - car.global_position.z, 18.0, 48.0)
	# Steady corner without power: must not spin.
	await fresh(22.0)
	car.steer = 1.0
	car.throttle = 0.25
	var worst := 0.0
	var yaw := 0.0
	for i in 480:
		await get_tree().physics_frame
		worst = maxf(worst, absf(car.drift_angle))
		if i >= 240: yaw += absf(car.angular_velocity.y * car.linear_velocity.length()) / 9.81 / 240.0
	check("grip corner drift deg", rad_to_deg(worst), 0.0, 9.0)
	check("grip corner g", yaw, 1.1, 2.4)
	# Full stick on full throttle: planted, whatever the car.
	await fresh(16.0)
	car.steer = 1.0
	car.throttle = 1.0
	worst = 0.0
	for i in 360:
		await get_tree().physics_frame
		worst = maxf(worst, absf(car.drift_angle))
	check("full throttle corner deg", rad_to_deg(worst), 0.0, 9.0)
	# A quick lane change at speed must settle at once.
	await fresh(33.0)
	worst = 0.0
	for i in 300:
		car.steer = 1.0 if i < 50 else (-1.0 if i < 100 else 0.0)
		car.throttle = 0.4
		await get_tree().physics_frame
		worst = maxf(worst, absf(car.drift_angle))
	check("flick at 120 km/h deg", rad_to_deg(worst), 0.0, 10.0)
	check("flick settles deg", rad_to_deg(absf(car.drift_angle)), 0.0, 1.5)
	# Ordinary trail braking stays planted.
	await fresh(24.0)
	car.steer = 0.5
	car.brake = 0.45
	worst = 0.0
	for i in 150:
		await get_tree().physics_frame
		worst = maxf(worst, absf(car.drift_angle))
	check("trail braking deg", rad_to_deg(worst), 0.0, 9.0)
	# Brake while turning, then power: the deliberate way in.
	await fresh(21.0)
	car.steer = 0.9
	for i in 20: await get_tree().physics_frame
	car.brake = 0.7
	for i in 40: await get_tree().physics_frame
	car.brake = 0.0
	car.throttle = 0.9
	car.steer = 0.5
	worst = 0.0
	for i in 240:
		await get_tree().physics_frame
		worst = maxf(worst, absf(car.drift_angle))
	check("brake flick drifts deg", rad_to_deg(worst), 14.0, 55.0)
	# Handbrake entry then power: should settle into a held slide, not a spin.
	await fresh(20.0)
	car.steer = 0.8
	car.handbrake = 1.0
	for i in 60: await get_tree().physics_frame
	car.handbrake = 0.0
	car.throttle = 0.9
	car.steer = 0.45
	var lo := 9.0
	var hi := 0.0
	for i in 600:
		await get_tree().physics_frame
		if i > 180:
			lo = minf(lo, absf(car.drift_angle))
			hi = maxf(hi, absf(car.drift_angle))
	check("drift hold min deg", rad_to_deg(lo), 15.0, 45.0)
	check("drift hold max deg", rad_to_deg(hi), 20.0, 50.0)
	check("drift speed km/h", car.linear_velocity.length() * 3.6, 30.0, 140.0)
	car.throttle = 0.2
	car.steer = 0.0
	for i in 240: await get_tree().physics_frame
	check("drift exit deg", rad_to_deg(absf(car.drift_angle)), 0.0, 5.0)
	check("upright", car.global_basis.y.y, 0.97, 1.0)
	print("HANDLING %s " % car.spec.id, "OK" if fails == 0 else "%d FAILED" % fails)
	get_tree().quit(fails)
