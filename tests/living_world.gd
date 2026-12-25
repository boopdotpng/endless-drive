extends Node3D
## Verifies LivingWorld planes, harbour boats, origin shifts, tunnel detection,
## daylight tunnel atmosphere save/restore, and car_audio tunnel acoustics. Runs headless.

var fails := 0

func check(label: String, ok: bool, detail := "") -> void:
	if not ok:
		fails += 1
	print("%s %-38s %s" % ["PASS" if ok else "FAIL", label, detail])

func _ready() -> void:
	Game.day_length_min = 0.0
	Game.time_of_day = 14.0  # Full daylight for tunnel exposure/ambient adaptation check
	Game.wetness = 0.2
	Game.rain = 0.0

	var world: DriveWorld = load("res://src/worlds/test_lot.gd").new()
	add_child(world)
	Game.world = world

	var car := Car.new()
	car.control_enabled = false
	add_child(car)
	Game.car = car
	car.place(Transform3D(Basis.IDENTITY, Vector3(0, 0.5, 0)))

	var air: Node = load("res://src/atmosphere/atmosphere.gd").new()
	air.name = "atmosphere"
	add_child(air)

	var ca: Node = load("res://src/audio/car_audio.gd").new()
	ca.name = "car_audio"
	add_child(ca)

	var lw: Node3D = load("res://src/living/living_world.gd").new()
	lw.name = "living_world"
	add_child(lw)

	while not ca._ready_to_play:
		await get_tree().process_frame

	# 1. Mode change -> Manhattan (planes + boats)
	Game.origin_x = -625.0
	Game.origin_z = 6147.0
	Game.mode = "manhattan"
	Game.mode_changed.emit("manhattan")
	await get_tree().process_frame

	var plane_count: int = lw._planes_mm.multimesh.instance_count
	var boat_count: int = lw._boats_mm.multimesh.instance_count
	var wake_count: int = lw._wakes_mm.multimesh.instance_count
	check("manhattan planes spawned (2..4)", plane_count >= 2 and plane_count <= 4, "count=%d" % plane_count)
	check("manhattan boats spawned (3..6)", boat_count >= 3 and boat_count <= 6 and wake_count == boat_count, "boats=%d wakes=%d" % [boat_count, wake_count])
	check("boats cast_shadow OFF", lw._boats_mm.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and lw._wakes_mm.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

	# Check strobe frequencies are strictly < 1 Hz
	var max_hz := 0.0
	for p: Dictionary in lw._planes:
		max_hz = maxf(max_hz, float(p.hz))
	check("plane strobe < 1 Hz", max_hz > 0.0 and max_hz < 1.0, "max_hz=%.3f" % max_hz)

	# 2. Origin shift consistency (map-space boats & scene-space planes)
	var p0_before: Vector3 = lw._planes[0].anchor
	var b0_before: Vector3 = lw._boats[0].scene_pos
	var shift := Vector3(1200.0, 0.0, -900.0)
	Game.origin_x -= shift.x
	Game.origin_z -= shift.z
	Game.origin_shifted.emit(shift)
	var p0_after: Vector3 = lw._planes[0].anchor
	var b0_after: Vector3 = lw._boats[0].scene_pos
	check("plane origin_shifted exact", p0_after.distance_to(p0_before + shift) < 0.05, "err=%.4f" % p0_after.distance_to(p0_before + shift))
	check("boat scene_pos origin_shifted exact", b0_after.distance_to(b0_before + shift) < 0.05, "err=%.4f" % b0_after.distance_to(b0_before + shift))

	# 3. Route mode (PCH) origin shift must NOT double-shift
	Game.mode = "pch"
	Game.mode_changed.emit("pch")
	await get_tree().process_frame
	var rb_before: Vector3 = lw._boats_root.position + (lw._boats[0].origin as Vector3)
	Game.origin_shifted.emit(shift)
	var rb_after: Vector3 = lw._boats_root.position + (lw._boats[0].origin as Vector3)
	check("pch route boat origin_shifted exact", rb_after.distance_to(rb_before + shift) < 0.05, "err=%.4f" % rb_after.distance_to(rb_before + shift))

	# 4. Tunnel detection, daylight atmosphere modulation, and car_audio reverb/EQ
	Game.mode = "manhattan"
	Game.mode_changed.emit("manhattan")
	air.snap()
	var base_amb: float = air.env.ambient_light_energy
	var base_exp: float = air.env.tonemap_exposure

	# Place a long overhead tunnel roof collider on layer 1 at y = 5.5 m above the car
	var roof := StaticBody3D.new()
	roof.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(30.0, 1.0, 200.0)
	cs.shape = box
	roof.add_child(cs)
	roof.position = Vector3(0.0, 5.5, -80.0)
	add_child(roof)

	# Step ~1.2 s under the roof
	car.place(Transform3D(Basis.IDENTITY, Vector3(0, 0.5, 0)))
	car.linear_velocity = Vector3(0, 0, -25)
	for i in 144:
		await get_tree().physics_frame
	await get_tree().process_frame

	var world_bus := AudioServer.get_bus_index("World")
	var reverb_on := AudioServer.is_bus_effect_enabled(world_bus, 0)
	var eq_on := AudioServer.is_bus_effect_enabled(world_bus, 1)
	check("tunnel_factor rises under roof", lw.tunnel_factor > 0.85, "tf=%.3f" % lw.tunnel_factor)
	check("car_audio reads tunnel_factor", ca.in_tunnel > 0.85, "in_tunnel=%.3f" % ca.in_tunnel)
	check("world bus reverb & eq engaged", reverb_on and eq_on, "rev=%s eq=%s wet=%.2f" % [str(reverb_on), str(eq_on), ca._reverb.wet])
	check("daylight tunnel dims ambient", air.env.ambient_light_energy < base_amb * 0.75, "amb=%.3f base=%.3f" % [air.env.ambient_light_energy, base_amb])

	# Exit tunnel into daylight: verify subtle exposure bloom and clean restore
	roof.queue_free()
	var saw_bloom := false
	for i in 60:
		await get_tree().physics_frame
		await get_tree().process_frame
		if lw._exit_bloom > 0.05 and air.env.tonemap_exposure > base_exp * 1.01:
			saw_bloom = true
	check("tunnel exit daylight bloom", saw_bloom, "bloom=%.3f exp=%.3f base=%.3f" % [lw._exit_bloom, air.env.tonemap_exposure, base_exp])

	# Wait for full decay (~3.6 s) and verify clean restore
	for i in 432:
		await get_tree().physics_frame
	await get_tree().process_frame
	check("tunnel_factor returns to 0", lw.tunnel_factor < 0.02, "tf=%.3f" % lw.tunnel_factor)
	check("world bus effects disengaged", not AudioServer.is_bus_effect_enabled(world_bus, 0) and not AudioServer.is_bus_effect_enabled(world_bus, 1))
	check("atmosphere restored cleanly", lw._mine.is_empty() and absf(air.env.ambient_light_energy - base_amb) < 0.02, "mine=%d amb=%.3f base=%.3f" % [lw._mine.size(), air.env.ambient_light_energy, base_amb])

	print("LIVING WORLD TEST ", "OK" if fails == 0 else "%d FAILED" % fails)
	get_tree().quit(fails)
