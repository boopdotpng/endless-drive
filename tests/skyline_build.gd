extends Node3D
## Builds every style headless, checks the meshes, origin shifts and the endless variant.
## tools/run.sh cpu res://tests/skyline_build.tscn
var fails := 0

func check(ok: bool, what: String) -> void:
	fails += 0 if ok else 1
	print("PASS " if ok else "FAIL ", what)

func _ready() -> void:
	for s: String in ["downtown", "manhattan", "miami", "charlotte", "los_angeles", "town", "beach", "carpet", "refinery", "airport", "mast",
			"water_tower", "ferris_wheel", "stadium", "billboard", "lamp_chain", "overpass"]:
		var t := Time.get_ticks_usec()
		var c := DistantCity.create(s, 1000, -9000, {water_y = 0.0})
		c.threaded = false
		add_child(c)
		var info := ""
		var bad := false
		for m in c.get_children():
			if m is MeshInstance3D:
				var a: Array = m.mesh.surface_get_arrays(0)
				info += " %d" % a[Mesh.ARRAY_VERTEX].size()
				for v: Vector3 in a[Mesh.ARRAY_VERTEX]:
					bad = bad or not v.is_finite()
		check(not bad and c.get_child_count() > 0 and c.get_child_count() <= 4, "%-13s %4.0f ms, vertices%s" % [s, (Time.get_ticks_usec() - t) / 1000.0, info])
		c.free()
	var c := DistantCity.create("town", 12345, -20000)
	add_child(c)
	Game.origin_x = 3000.0
	Game.origin_z = -6000.0
	c.position += Vector3(-3000, 0, 6000) # As main.gd does to direct children.
	Game.origin_shifted.emit(Vector3(-3000, 0, 6000))
	check(c.global_position.is_equal_approx(Vector3(9345, 0, -14000)), "follows origin shifts")
	for i in 200:
		await get_tree().process_frame
	check(c._parts.size() >= 3, "threaded build arrives")
	c.queue_free()
	var car := Car.new()
	Game.car = car
	add_child(car)
	car.freeze = true
	car.control_enabled = false
	car.process_mode = Node.PROCESS_MODE_DISABLED
	var e := DistantCity.endless(5, func(n: int) -> Vector2: return Vector2(6000 if n % 2 else -6000, -n * 28000.0 - 9000.0))
	add_child(e)
	var most := 0
	for i in 40:
		Game.origin_z -= 5000.0
		for f in 65:
			await get_tree().process_frame
		most = maxi(most, e._live.size())
	check(most in [2, 3], "endless keeps %d cities alive at most" % most)
	print("FAILS ", fails)
	get_tree().quit(fails)
