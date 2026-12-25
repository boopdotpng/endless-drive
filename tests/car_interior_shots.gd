extends Node
## Captures first-person interior shots across multiple cars: straight, steering left, and steering right.
## Run via: tools/run.sh gpu res://tests/car_interior_shots.tscn -- --out=/tmp/car_shots
var _out := "/tmp/car_shots"

func _wait_frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	var path := "%s/%s.png" % [_out, name]
	get_viewport().get_texture().get_image().save_png(path)
	print("SHOT ", path)

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(_out)
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	await _wait_frames(8)
	if main.has_node("menu"):
		var m: Node = main.get_node("menu")
		if m.has_method("close"):
			m.close()
		elif m.get("_root"):
			m._root.visible = false
		Game.menu_open = false
	Game.time_of_day = 16.5
	Game.day_length_min = 0.0
	Game.wetness = 0.3
	main.start_mode("pch")
	while not main.released:
		await _wait_frames(2)
	var car: Car = Game.car
	car.freeze = false
	var vis: CarVisual = null
	for c in car.get_children():
		if c is CarVisual:
			vis = c
	car.control_enabled = false
	main.camera.view = 3
	# 1. Wedge: straight, left, right (with real steer & throttle so physics drives steer_angle and rpm!).
	car.apply_spec(CarSpec.find("wedge"))
	while vis._shown != vis._want:
		await _wait_frames(1)
	var spawn := Game.world.get_spawn()
	car.place(spawn)
	car.steer = 0.0
	car.throttle = 0.70
	car.brake = 1.0
	await _wait_frames(20)
	await _snap("fp_wedge_straight")
	var rot_straight: float = vis._steering_wheel.basis.get_euler().z

	car.place(spawn)
	car.steer = -0.85
	car.throttle = 0.85
	car.brake = 1.0
	await _wait_frames(24)
	await _snap("fp_wedge_left")
	var rot_left: float = vis._steering_wheel.basis.get_euler().z

	car.place(spawn)
	car.steer = 0.85
	car.throttle = 0.95
	car.brake = 1.0
	await _wait_frames(24)
	await _snap("fp_wedge_right")
	var rot_right: float = vis._steering_wheel.basis.get_euler().z

	# Assert steering wheel rotation signs: left = CCW (+Z > 0), right = CW (+Z < 0).
	var ok_left := rot_left > 0.8
	var ok_right := rot_right < -0.8
	print("STEER_CHECK straight=%.2f left=%.2f right=%.2f steer_angle=%.2f %s" % [rot_straight, rot_left, rot_right, car.steer_angle, "OK" if (ok_left and ok_right) else "FAIL"])

	# 2. Additional cars (day + night) to verify sightline, mirror, gauges, and wheel framing.
	for cfg: Array in [["miata", 16.5, -0.6], ["p1", 16.5, 0.6], ["tt", 16.5, 0.0], ["box80", 16.5, -0.5], ["wedge", 22.5, -0.6]]:
		Game.time_of_day = cfg[1]
		if main.has_node("atmosphere"):
			main.get_node("atmosphere").snap()
		car.apply_spec(CarSpec.find(cfg[0]))
		while vis._shown != vis._want:
			await _wait_frames(1)
		car.place(spawn)
		car.steer = cfg[2]
		car.throttle = 0.85
		car.brake = 1.0
		await _wait_frames(24)
		var tag := "%s_%s" % [cfg[0], "night" if cfg[1] > 20.0 else "day"]
		await _snap("fp_" + tag)

	get_tree().quit(0 if (ok_left and ok_right) else 1)
