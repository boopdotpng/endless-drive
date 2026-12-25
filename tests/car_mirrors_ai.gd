extends Node
## Verifies live mirror rig setup, turn signal controls & auto-cancel, Sync-to-music underglow, and autopilot signaling.
var fails := 0

func check(label: String, ok: bool, info := "") -> void:
	fails += 0 if ok else 1
	print("%s %s %s" % ["PASS" if ok else "FAIL", label, info])

func wait(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func joy_button(b: int, pressed: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = b
	e.pressed = pressed
	Input.parse_input_event(e)

func tap_button(b: int) -> void:
	joy_button(b, true)
	await wait(4)
	joy_button(b, false)
	await wait(4)

func _get_visual() -> CarVisual:
	for c in Game.car.get_children():
		if c is CarVisual:
			return c
	return null

func _ready() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	await wait(40)
	var vis := _get_visual()
	var menu: Node = main.get_node("menu")
	check("CarVisual attached", vis != null)

	# 1. Verify mirror SubViewport, rear Camera3D, and 3-mirror mesh across car shapes.
	check("mirror SubViewport 320x128", vis._mirror_vp != null and vis._mirror_vp.size == Vector2i(320, 128))
	check("mirror SubViewport disabled in headless/chase", vis._mirror_vp.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	check("mirror Camera3D excludes CAR_LAYER", vis._mirror_cam != null and (vis._mirror_cam.cull_mask & CarVisual.CAR_LAYER) == 0 and is_equal_approx(vis._mirror_cam.fov, 82.0))
	for id: String in ["wedge", "miata", "box80"]:
		var sp := CarSpec.find(id)
		CarVisual.ensure(sp, vis.wheel_style)
		Game.car.apply_spec(sp)
		await wait(4)
		var made: Dictionary = CarVisual._cache.get(id, {})
		var mlist: Array = made.get("mirrors", [])
		check("%s mirror mesh + 3 mirrors built" % id, vis._mirrors.mesh != null and mlist.size() == 3, "count=%d" % mlist.size())

	# 2. Verify manual turn signal controls (D-pad Left/Right without L1, blocked with L1 or menu_open).
	check("signal starts off", vis.signal_dir == 0)
	await tap_button(JOY_BUTTON_DPAD_LEFT)
	check("D-pad Left activates left blinker", vis.signal_dir == -1)
	await tap_button(JOY_BUTTON_DPAD_LEFT)
	check("D-pad Left again cancels blinker", vis.signal_dir == 0)
	await tap_button(JOY_BUTTON_DPAD_RIGHT)
	check("D-pad Right activates right blinker", vis.signal_dir == 1)
	joy_button(JOY_BUTTON_LEFT_SHOULDER, true)
	await wait(3)
	await tap_button(JOY_BUTTON_DPAD_LEFT)
	joy_button(JOY_BUTTON_LEFT_SHOULDER, false)
	await wait(4)
	check("L1 + D-pad Left does not change turn signal", vis.signal_dir == 1)
	Game.menu_open = true
	await tap_button(JOY_BUTTON_DPAD_LEFT)
	Game.menu_open = false
	check("menu_open ignores turn signal input", vis.signal_dir == 1)

	# 3. Verify auto-cancel after real steering into turn and straightening.
	Game.car.control_enabled = true
	var rt := InputEventJoypadMotion.new()
	rt.axis = JOY_AXIS_TRIGGER_RIGHT
	rt.axis_value = 0.7
	Input.parse_input_event(rt)
	var st_r := InputEventJoypadMotion.new()
	st_r.axis = JOY_AXIS_LEFT_X
	st_r.axis_value = 0.85
	Input.parse_input_event(st_r)
	await wait(110)
	var st_0 := InputEventJoypadMotion.new()
	st_0.axis = JOY_AXIS_LEFT_X
	st_0.axis_value = 0.0
	Input.parse_input_event(st_0)
	await wait(90)
	var rt_0 := InputEventJoypadMotion.new()
	rt_0.axis = JOY_AXIS_TRIGGER_RIGHT
	rt_0.axis_value = 0.0
	Input.parse_input_event(rt_0)
	check("turn signal auto-cancels after turn", vis.signal_dir == 0, "dir=%d" % vis.signal_dir)

	# 4. Verify Garage Underglow "Sync to music" option & reactive glow blending.
	var glow_row: Dictionary = menu.rows[1][3]
	var music_idx: int = menu.GLOWS.size()
	glow_row.set.call(music_idx)
	await wait(4)
	check("Garage Underglow includes Sync to music", glow_row.text.call() == "Sync to music", glow_row.text.call())
	check("Sync to music enables underglow_music", vis.underglow_music and is_equal_approx(vis.underglow_strength, 0.40))
	Game.time_of_day = 22.0
	var music_node: Node = main.get_node_or_null("music")
	var target_tint := Color(0.10, 0.92, 1.0)
	if music_node:
		music_node.enabled = false
		music_node.connected = true
		music_node.playing = true
		music_node._tint = target_tint
		music_node._tint_to = target_tint
		music_node.beat = 0.85
		for bi in 4:
			music_node.bands[bi] = 0.95
	await wait(100)
	var c0: Color = vis._glow[0].light_color
	var dist_col := Vector3(c0.r - target_tint.r, c0.g - target_tint.g, c0.b - target_tint.b).length()
	check("underglow smoothly blends toward music.tint", dist_col < 0.18 and vis._glow[0].visible, "col=%s energy=%.2f" % [str(c0), vis._glow[0].light_energy])

	# 5. Verify Autopilot triggers purposeful turn signals on turns.
	var ap := Autopilot.new()
	var loop: DriveWorld = load("res://tests/loop_world.gd").new()
	add_child(loop)
	Game.world = loop
	Game.car.place(loop.get_spawn())
	add_child(ap)
	ap.set_active(true)
	var saw_left := false
	var saw_right := false
	for i in 120 * 24:
		await get_tree().physics_frame
		if vis.signal_dir < 0:
			saw_left = true
		elif vis.signal_dir > 0:
			saw_right = true
		if saw_left and saw_right:
			break
	check("autopilot triggers left & right turn signals", saw_left and saw_right, "L=%s R=%s" % [str(saw_left), str(saw_right)])
	ap.set_active(false)
	check("disabling autopilot clears turn signal", vis.signal_dir == 0)

	print("CAR_MIRRORS_AI ", "OK" if fails == 0 else "%d FAILED" % fails)
	get_tree().quit(fails)
