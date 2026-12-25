extends Node3D
## Low walls can be hopped when driven at; tall ones, bridge edges and scrapes cannot.
var car: Car
var fails := 0
var wall: StaticBody3D
func block(size: Vector3, at: Vector3, basis := Basis.IDENTITY) -> StaticBody3D:
	var b := StaticBody3D.new()
	var c := CollisionShape3D.new()
	c.shape = BoxShape3D.new()
	c.shape.size = size
	b.add_child(c)
	add_child(b)
	b.global_transform = Transform3D(basis, at)
	return b
func run(label: String, h: float, kmh: float, angle: float, ground_behind: bool, want: bool) -> void:
	var parts: Array[Node] = [block(Vector3(400, 1, 60), Vector3(0, -0.5, 0))]
	if ground_behind:
		parts.append(block(Vector3(400, 1, 60), Vector3(0, -0.5, -60.4)))
	parts.append(block(Vector3(400, h, 0.4), Vector3(0, h * 0.5, -30.2)))
	var way := Vector3(sin(angle), 0, -cos(angle))
	var start := Vector3(0, 0, -30.2) - way * (14.0 / maxf(cos(angle), 0.2))
	if absf(start.z) > 28.0 or start.z > 28.0:
		start.z = clampf(start.z, -28.0, 28.0)
	car.place(Transform3D(Basis.looking_at(way), start))
	for i in 50: await get_tree().physics_frame
	car.linear_velocity = way * kmh / 3.6
	Input.action_press("throttle", 0.6)
	var up := 1.0
	for i in 420:
		await get_tree().physics_frame
		up = minf(up, car.global_basis.y.y)
	Input.action_release("throttle")
	var crossed := car.global_position.z < -31.5
	var ok := crossed == want and (up > 0.5 or not want)
	fails += 0 if ok else 1
	print("%s %-34s crossed=%s leaning=%.0f deg speed=%.0f km/h" % ["PASS" if ok else "FAIL", label, crossed, rad_to_deg(acos(clampf(up, -1, 1))), car.speed * 3.6])
	for p in parts: p.queue_free()
	await get_tree().physics_frame
func _ready() -> void:
	Game.wetness = 0.0
	for a in ["throttle", "brake", "handbrake", "steer_left", "steer_right"]: InputMap.add_action(a)
	Game.world = DriveWorld.new()
	car = Car.new()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--car="): car.apply_spec(CarSpec.find(a.trim_prefix("--car=")))
	add_child(car)
	Game.car = car
	await run("kerb 0.2 m at 40", 0.2, 40, 0.0, true, true)
	await run("wall 0.5 m at 50", 0.5, 50, 0.0, true, true)
	await run("wall 0.8 m at 90", 0.8, 90, 0.0, true, true)
	await run("wall 0.8 m at 90, 40 deg", 0.8, 90, 0.7, true, true)
	await run("wall 0.6 m from a standstill", 0.6, 4, 0.0, true, true)
	await run("wall 1.3 m stays solid", 1.3, 80, 0.0, true, false)
	await run("bridge edge 0.8 m stays solid", 0.8, 80, 0.0, false, false)
	await run("bridge edge at 150", 0.8, 150, 0.0, false, false)
	await run("bridge edge at 110, 45 deg", 0.7, 110, 0.78, false, false)
	await run("scraping along 0.8 m", 0.8, 90, 1.4, true, false)
	print("HOP %s %s" % [car.spec.id, "OK" if fails == 0 else "%d FAILED" % fails])
	get_tree().quit(fails)
