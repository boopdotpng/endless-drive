extends Node
## Tests GTA V aerial control, right-stick camera curve, choosy recovery hint, and traffic-free reset.
## Pass: -- --mode=lot --wet=0
var fails := 0
var _hints := 0

func check(label: String, ok: bool, info := "") -> void:
	fails += 0 if ok else 1
	print("%s %s %s" % ["PASS" if ok else "FAIL", label, info])

func axis(a: int, v: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = a
	e.axis_value = v
	Input.parse_input_event(e)

func wait(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func drop_airborne(car: Car) -> void:
	car.place(Transform3D(Basis.IDENTITY, Vector3(0, 80.0, 0)))
	car.linear_velocity = Vector3(0, 6.0, -20.0)
	car.angular_velocity = Vector3.ZERO

func _ready() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	await wait(60)
	var car: Car = Game.car
	var cam: ChaseCamera = main.camera
	var rec: Node = main.get_node("recovery")

	# 1. Camera far plane & smooth non-linear right-stick curve.
	check("camera far extended", cam.far >= 16000.0, "%.0f" % cam.far)
	axis(JOY_AXIS_RIGHT_X, 0.12)
	await wait(60)
	check("right stick deadzone holds centre", absf(cam.look.x) < 0.01, "%.4f" % cam.look.x)
	axis(JOY_AXIS_RIGHT_X, 0.40)
	await wait(90)
	check("gentle right stick moves gently", cam.look.x > 0.02 and cam.look.x < 0.30, "%.3f rad" % cam.look.x)
	axis(JOY_AXIS_RIGHT_X, 1.0)
	await wait(120)
	check("full right stick sweeps smoothly", cam.look.x > 1.25 and cam.look.x < 1.55, "%.3f rad" % cam.look.x)
	axis(JOY_AXIS_RIGHT_X, 0.0)
	await wait(150)

	# 2. Grounded driving unaffected by air pitch axis.
	car.place(Transform3D.IDENTITY)
	await wait(40)
	axis(JOY_AXIS_LEFT_Y, 1.0)
	await wait(60)
	check("grounded unaffected by air_pitch_up", car._air_time == 0.0 and absf((-car.global_basis.z).y) < 0.08, "air=%.2f nose_y=%.3f" % [car._air_time, (-car.global_basis.z).y])
	axis(JOY_AXIS_LEFT_Y, 0.0)

	# 3. Airborne pitch up (pull stick back = +1.0) -> nose up.
	drop_airborne(car)
	axis(JOY_AXIS_LEFT_Y, 1.0)
	await wait(75)
	var nose_up := (-car.global_basis.z).y
	check("air_pitch_up raises nose", nose_up > 0.25, "nose_y=%.3f" % nose_up)
	axis(JOY_AXIS_LEFT_Y, 0.0)

	# 4. Airborne pitch down (push stick forward = -1.0) -> nose down.
	drop_airborne(car)
	axis(JOY_AXIS_LEFT_Y, -1.0)
	await wait(75)
	var nose_down := (-car.global_basis.z).y
	check("air_pitch_down lowers nose", nose_down < -0.25, "nose_y=%.3f" % nose_down)
	axis(JOY_AXIS_LEFT_Y, 0.0)

	# 5. Airborne roll right (steer_right = +1.0) -> right side down (basis.x.y < 0).
	drop_airborne(car)
	axis(JOY_AXIS_LEFT_X, 1.0)
	await wait(75)
	var roll_r := car.global_basis.x.y
	check("steer_right rolls clockwise in air", roll_r < -0.25, "right_y=%.3f" % roll_r)

	# 6. Releasing stick damps mid-air spin smoothly.
	axis(JOY_AXIS_LEFT_X, 0.0)
	await wait(100)
	var damped := car.angular_velocity.length()
	check("air spin damps on release", damped < 0.35, "omega=%.3f" % damped)

	# 7. Airborne roll left (steer_left = -1.0) -> left side down (basis.x.y > 0).
	drop_airborne(car)
	axis(JOY_AXIS_LEFT_X, -1.0)
	await wait(75)
	var roll_l := car.global_basis.x.y
	check("steer_left rolls counter-clockwise in air", roll_l > 0.25, "right_y=%.3f" % roll_l)
	axis(JOY_AXIS_LEFT_X, 0.0)

	# 8. Recovery hint is choosy: silent when parked / slow-starting / self-righting.
	_hints = 0
	rec.hint.connect(func(_t: String) -> void: _hints += 1)
	car.place(Transform3D.IDENTITY)
	await wait(60)
	# Holding brake + throttle (burnout/parked) for 5 s must not nag.
	axis(JOY_AXIS_TRIGGER_RIGHT, 0.8)
	axis(JOY_AXIS_TRIGGER_LEFT, 0.8)
	await wait(600)
	axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	check("no hint while holding brake + throttle", _hints == 0, "hints=%d" % _hints)

	# Normal flip auto-rights without emitting a hint.
	car.place(Transform3D(Basis(Vector3.BACK, PI), Vector3(0, 1.2, 0)))
	await wait(360)
	check("no hint during successful self-right", _hints == 0 and car.global_basis.y.y > 0.9, "hints=%d up=%.2f" % [_hints, car.global_basis.y.y])

	# Genuinely wedged against a wall at full throttle for > 4.5 s DOES emit once, then respects cooldown.
	var wall := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	cs.shape.size = Vector3(20, 6, 1)
	wall.add_child(cs)
	add_child(wall)
	car.place(Transform3D.IDENTITY)
	wall.global_position = Vector3(0, 2.0, -3.0)
	await wait(30)
	axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await wait(680)
	check("emits hint once when truly wedged", _hints == 1, "hints=%d" % _hints)
	await wait(660)
	check("respects 45s hint cooldown", _hints == 1, "hints=%d" % _hints)
	axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	wall.queue_free()

	# 9. Traffic-free reset pose: never overlaps a traffic vehicle.
	main.start_mode("highway")
	while not main.released:
		await get_tree().process_frame
	var traffic: Node = main.get_node_or_null("traffic")
	for _i in 360:
		await get_tree().physics_frame
		if traffic != null and not traffic.vehicles.is_empty():
			break
	var test_pose: Transform3D = Game.world.get_reset(car.global_position)
	var had_blocker := false
	if traffic != null and not traffic.vehicles.is_empty():
		var blocker = traffic.vehicles[0]
		blocker.front = test_pose.origin + blocker.dir * (blocker.length * 0.5 - blocker.overhang)
		blocker.rear = blocker.front - blocker.dir * blocker.wheelbase
		had_blocker = true
	var chosen: Transform3D = rec.pose()
	var min_d := INF
	if traffic != null:
		for v in traffic.vehicles:
			min_d = minf(min_d, chosen.origin.distance_to(v.global_position))
	check("reset pose clear of traffic", had_blocker and min_d >= 8.0, "blocker=%s n=%d min_d=%.1f m" % [str(had_blocker), traffic.vehicles.size() if traffic else 0, min_d])

	print("CAR_AIR_TEST ", "OK" if fails == 0 else "%d FAILED" % fails)
	get_tree().quit(fails)
