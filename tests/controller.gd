extends Node
## Feeds synthetic joypad events through the real input map. Pass: -- --mode=lot --wet=0
var fails := 0
func check(label: String, ok: bool, info := "") -> void:
	fails += 0 if ok else 1
	print("%s %s %s" % ["PASS" if ok else "FAIL", label, info])
func axis(a: int, v: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = a
	e.axis_value = v
	Input.parse_input_event(e)
func button(b: int) -> void:
	for down: bool in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = b
		e.pressed = down
		Input.parse_input_event(e)
		await wait(4)
func wait(n: int) -> void:
	for i in n: await get_tree().physics_frame
func peak(n: int, r: Node) -> Vector2:
	var p := Vector2.ZERO
	for i in n:
		await get_tree().physics_frame
		p = p.max(Vector2(r.weak, r.strong))
	return p
func _ready() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	await wait(60)
	var r: Node = main.get_node("rumble")
	var menu: Node = main.get_node("menu")
	var car: Car = Game.car
	axis(JOY_AXIS_TRIGGER_RIGHT, 0.45)
	await wait(360)
	check("R2 drives", car.speed > 8.0, "%.1f m/s" % car.speed)
	var calm: Vector2 = await peak(120, r)
	check("no rumble while driving", calm == Vector2.ZERO, str(calm))
	axis(JOY_AXIS_RIGHT_X, 1.0)
	await wait(90)
	var right: float = main.camera.global_basis.z.dot(-car.global_basis.x)
	check("right stick looks right", right > 0.7, "%.2f" % right)
	axis(JOY_AXIS_RIGHT_X, 0.0)
	axis(JOY_AXIS_RIGHT_Y, 1.0)
	await wait(120)
	var behind: float = main.camera.global_basis.z.dot(-car.global_basis.z)
	check("stick down looks behind", behind > 0.85, "%.2f" % behind)
	axis(JOY_AXIS_RIGHT_Y, 0.0)
	await wait(150)
	check("view recentres", main.camera.look.length() < 0.05)
	var r3 := InputEventJoypadButton.new()
	r3.button_index = JOY_BUTTON_RIGHT_STICK
	r3.pressed = true
	Input.parse_input_event(r3)
	await wait(6)
	check("R3 snaps to the rear view", main.camera.global_basis.z.dot(-car.global_basis.z) > 0.95)
	r3 = r3.duplicate()
	r3.pressed = false
	Input.parse_input_event(r3)
	await wait(6)
	check("letting go looks ahead again", main.camera.global_basis.z.dot(-car.global_basis.z) < -0.9)
	axis(JOY_AXIS_LEFT_X, 1.0)
	axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	var e := InputEventJoypadButton.new()
	e.button_index = JOY_BUTTON_A
	e.pressed = true
	Input.parse_input_event(e)
	var slide: Vector2 = await peak(150, r)
	check("no rumble in a slide", slide == Vector2.ZERO, str(slide))
	check("handbrake starts a slide", car.slide > 0.5, "%.2f" % car.slide)
	e = e.duplicate()
	e.pressed = false
	Input.parse_input_event(e)
	axis(JOY_AXIS_LEFT_X, 0.0)
	axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	car.place(Transform3D(Basis(Vector3.BACK, PI), Vector3(0, 1.2, 0)))
	await wait(420)
	check("rolls back onto its wheels", car.global_basis.y.y > 0.9, "%.2f" % car.global_basis.y.y)
	car.place(Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0, 1.0, 0)))
	await wait(420)
	check("and from its side", car.global_basis.y.y > 0.9, "%.2f" % car.global_basis.y.y)
	var wall := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	cs.shape.size = Vector3(40, 6, 1)
	wall.add_child(cs)
	add_child(wall)
	car.place(Transform3D.IDENTITY)
	wall.global_position = Vector3(0, 0, -25)
	await wait(90)
	car.linear_velocity = Vector3(0, 0, -16)
	var crash: Vector2 = await peak(300, r)
	check("crash hits once", crash.y > 0.3, str(crash))
	wall.queue_free()
	await button(JOY_BUTTON_START)
	await wait(4)
	check("Options opens menu", menu._root.visible)
	check("rumble off in menu", r.weak + r.strong == 0.0)
	var film: bool = main.get_node("film_mode").enabled
	menu.page = 0
	var was: int = menu.place
	await button(JOY_BUTTON_DPAD_RIGHT)
	check("D-pad flips postcards", menu.place == (was + 1) % menu.places.size())
	await button(JOY_BUTTON_DPAD_LEFT)
	check("and back", menu.place == was)
	await button(JOY_BUTTON_RIGHT_SHOULDER)
	check("R1 opens the garage", menu.page == 1)
	var id: String = car.spec.id
	await button(JOY_BUTTON_DPAD_RIGHT)
	check("D-pad changes the car", car.spec.id != id, car.spec.id)
	await button(JOY_BUTTON_DPAD_DOWN)
	check("D-pad moves down the list", menu.row[1] == 1)
	await button(JOY_BUTTON_RIGHT_SHOULDER)
	var hour := Game.time_of_day
	await button(JOY_BUTTON_DPAD_RIGHT)
	check("D-pad changes the time", menu.page == 2 and not is_equal_approx(Game.time_of_day, hour))
	await wait(30)
	var bar: Rect2 = menu._view._bars[3][0]
	for step: Array in [[0.2, true], [0.8, true], [0.8, false]]:
		var at := bar.position + Vector2(bar.size.x * step[0], bar.size.y * 0.5)
		var me: InputEventMouse = InputEventMouseMotion.new() if step[0] > 0.5 and step[1] else InputEventMouseButton.new()
		if me is InputEventMouseButton:
			me.button_index = MOUSE_BUTTON_LEFT
			me.pressed = step[1]
		me.position = at
		menu._view._gui_input(me)
		await wait(2)
	check("sliders can be dragged", is_equal_approx(Game.traffic_density, 0.8), str(Game.traffic_density))
	await button(JOY_BUTTON_LEFT_SHOULDER)
	await button(JOY_BUTTON_LEFT_SHOULDER)
	check("L1 goes back to places", menu.page == 0)
	check("game buttons stay quiet in the menu", main.get_node("film_mode").enabled == film and not main.get_node("autopilot").active and main.camera.view == 0)
	await button(JOY_BUTTON_A)
	check("Cross picks the place", not menu._root.visible and not main.get_node("autopilot").active)
	await button(JOY_BUTTON_START)
	await button(JOY_BUTTON_X)
	check("Square drives itself", main.get_node("autopilot").active and not menu._root.visible)
	await button(JOY_BUTTON_START)
	await button(JOY_BUTTON_B)
	check("Circle closes menu", not menu._root.visible)
	await button(JOY_BUTTON_B)
	check("Circle does nothing while driving", not menu._root.visible)
	await button(JOY_BUTTON_TOUCHPAD)
	await wait(4)
	check("Touchpad opens map overlay", menu.map_open and menu.map_tab == 0 and Game.menu_open)
	await button(JOY_BUTTON_RIGHT_SHOULDER)
	await wait(4)
	check("R1 switches map overlay to World Map", menu.map_open and menu.map_tab == 1)
	var was_map_place: int = menu.place
	await button(JOY_BUTTON_DPAD_RIGHT)
	check("D-pad moves pin on World Map overlay", menu.place == (was_map_place + 1) % menu.places.size())
	await button(JOY_BUTTON_LEFT_SHOULDER)
	await wait(4)
	check("L1 switches map overlay back to This Area", menu.map_open and menu.map_tab == 0)
	await button(JOY_BUTTON_TOUCHPAD)
	await wait(4)
	check("Touchpad closes map overlay", not menu.map_open and not Game.menu_open)
	check("Mood page has Quit Game row at end", menu.rows[2][-1].label == "Quit Game" and menu.rows[2][-1].has("run"))
	check("Mood page has Wet roads slider after Traffic", menu.rows[2][4].label == "Wet roads")
	# Verify controller-accessible Quit Game focus on Places, Controls, and Mood
	await button(JOY_BUTTON_START)
	await wait(4)
	menu.page = 3
	await button(JOY_BUTTON_DPAD_DOWN)
	check("Controls D-pad Down focuses Quit Game", menu.quit_focus)
	await button(JOY_BUTTON_DPAD_UP)
	check("Controls D-pad Up leaves Quit Game", not menu.quit_focus)
	menu.page = 2
	menu.row[2] = 0
	await button(JOY_BUTTON_DPAD_UP)
	check("Mood D-pad Up wraps directly to Quit Game row", menu.row[2] == menu.rows[2].size() - 1)
	await button(JOY_BUTTON_B)
	await wait(4)
	# Verify freehand cursor moves with Left Stick on This Area map
	await button(JOY_BUTTON_TOUCHPAD)
	await wait(4)
	var cur0: Vector2 = menu.world_map.cursor_map
	axis(JOY_AXIS_LEFT_X, 0.9)
	await wait(16)
	axis(JOY_AXIS_LEFT_X, 0.0)
	check("Left stick moves freehand map cursor", menu.world_map.cursor_map.distance_to(cur0) > 10.0)
	await button(JOY_BUTTON_TOUCHPAD)
	await wait(4)
	print("CONTROLLER ", "OK" if fails == 0 else "%d FAILED" % fails)
	get_tree().quit(fails)
