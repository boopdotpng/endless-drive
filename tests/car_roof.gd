extends Node
## Verifies convertible soft-top geometry, animation, headroom, and U / D-pad Up controls.
var fails := 0

func check(label: String, ok: bool, info := "") -> void:
	fails += 0 if ok else 1
	print("%s %s %s" % ["PASS" if ok else "FAIL", label, info])

func wait(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func key_press(k: int) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = k
		e.pressed = down
		Input.parse_input_event(e)
		await wait(4)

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

func switch_car(vis: CarVisual, id: String) -> void:
	var sp := CarSpec.find(id)
	CarVisual.ensure(sp, vis.wheel_style)
	Game.car.apply_spec(sp)
	await wait(4)

func _ready() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	await wait(40)
	var vis := _get_visual()
	check("CarVisual attached", vis != null)

	# 1. Verify non-convertible car (default wedge).
	CarVisual.ensure(CarSpec.find("wedge"), vis.wheel_style)
	await wait(4)
	check("wedge is not convertible", not vis.is_convertible)
	check("wedge has no roof mesh", vis._roof_node.mesh == null and not vis._roof_node.visible)
	await key_press(KEY_U)
	check("U does not toggle non-convertible", not vis.roof_up)

	# 2. Switch to miata and verify soft-top mesh + pivot.
	await switch_car(vis, "miata")
	check("miata is convertible", vis.is_convertible)
	check("miata roof_mesh has TRIM + GLASS surfaces", vis._roof_node.mesh != null and vis._roof_node.mesh.get_surface_count() == 2, str(vis._roof_node.mesh.get_surface_count() if vis._roof_node.mesh else 0))
	check("miata side_glass_mesh built", vis._side_glass_node.mesh != null and vis._side_glass_node.mesh.get_surface_count() == 1)
	check("miata starts top-down", not vis.roof_up and not vis._roof_node.visible and not vis._side_glass_node.visible)

	# 3. Press U to put the roof UP and verify smooth animation + final latch.
	await key_press(KEY_U)
	check("U sets roof_up=true", vis.roof_up)
	await wait(80) # ~0.67s -> mid animation
	var mid_k: float = vis._roof_k
	check("roof animates smoothly mid-cycle", mid_k > 0.15 and mid_k < 0.85 and vis._roof_node.visible, "k=%.2f" % mid_k)
	await wait(160) # > 1.4s total -> fully latched
	check("roof reaches fully latched k=1.0", is_equal_approx(vis._roof_k, 1.0), "k=%.3f" % vis._roof_k)
	check("roof latched at pivot with identity basis", vis._roof_node.position.is_equal_approx(vis._roof_pivot) and vis._roof_node.basis.is_equal_approx(Basis.IDENTITY))
	check("side glass rolled up cleanly", vis._side_glass_node.visible and vis._side_glass_node.basis.is_equal_approx(Basis.IDENTITY))

	# 4. Verify first-person eye clearance below closed roof top.
	if vis._roof_node.mesh != null:
		var aabb: AABB = vis._roof_node.mesh.get_aabb()
		var roof_top_y: float = vis._roof_pivot.y + aabb.end.y
		var headroom: float = roof_top_y - vis.eye.y
		check("miata eye below closed soft-top crown", headroom > 0.14, "headroom=%.3fm" % headroom)
	else:
		check("miata eye below closed soft-top crown", false, "roof_mesh null")

	# 5. L1 + D-pad Up must NOT toggle roof (reserved for music pause).
	joy_button(JOY_BUTTON_LEFT_SHOULDER, true)
	await wait(3)
	await tap_button(JOY_BUTTON_DPAD_UP)
	joy_button(JOY_BUTTON_LEFT_SHOULDER, false)
	await wait(4)
	check("L1 + D-pad Up does not toggle roof", vis.roof_up)

	# 6. Menu open must NOT toggle roof.
	Game.menu_open = true
	await key_press(KEY_U)
	await tap_button(JOY_BUTTON_DPAD_UP)
	Game.menu_open = false
	check("inputs ignored while menu_open", vis.roof_up)

	# 7. D-pad Up without L1 toggles roof DOWN and hides cleanly when stowed.
	await tap_button(JOY_BUTTON_DPAD_UP)
	check("D-pad Up sets roof_up=false", not vis.roof_up)
	await wait(220)
	check("roof stows completely to k=0.0", is_equal_approx(vis._roof_k, 0.0), "k=%.3f" % vis._roof_k)
	check("stowed roof & side glass hidden", not vis._roof_node.visible and not vis._side_glass_node.visible)

	# 8. Switch to s2000 and verify roof mesh, headroom, and toggle.
	await switch_car(vis, "s2000")
	check("s2000 is convertible", vis.is_convertible)
	check("s2000 roof_mesh has TRIM + GLASS surfaces", vis._roof_node.mesh != null and vis._roof_node.mesh.get_surface_count() == 2)
	vis.set_roof(true, true)
	if vis._roof_node.mesh != null:
		var s2k_aabb: AABB = vis._roof_node.mesh.get_aabb()
		var s2k_headroom: float = (vis._roof_pivot.y + s2k_aabb.end.y) - vis.eye.y
		check("s2000 eye below closed soft-top crown", s2k_headroom > 0.14, "headroom=%.3fm" % s2k_headroom)
	else:
		check("s2000 eye below closed soft-top crown", false, "roof_mesh null")
	check("s2000 instant set_roof shows roof + side glass", vis._roof_node.visible and vis._side_glass_node.visible)

	# 9. Switch back to non-convertible r34 and verify roof hides cleanly.
	await switch_car(vis, "r34")
	check("switching to r34 hides roof cleanly", not vis.is_convertible and not vis._roof_node.visible and not vis._side_glass_node.visible)

	print("CAR_ROOF ", "OK" if fails == 0 else "%d FAILED" % fails)
	get_tree().quit(fails)
