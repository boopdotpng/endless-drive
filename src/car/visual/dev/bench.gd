extends Node
## Headless build check: time and triangles per car.
func _ready() -> void:
	for s in CarSpec.all():
		var t := Time.get_ticks_usec()
		CarVisual.ensure(s)
		var c: Dictionary = CarVisual._cache[s.id]
		var w: ArrayMesh = CarVisual._cache[CarVisual._wheel_key(s, -1)]
		var wt := w.surface_get_array_index_len(0) / 3
		var a: AABB = c.mesh.get_aabb()
		print("%-8s %4d ms  body %6d  wheel %5d  total %6d  size %.2f x %.2f x %.2f" % [s.id, (Time.get_ticks_usec() - t) / 1000, c.tris, wt, c.tris + wt * 4, a.size.x, a.size.y, a.size.z])
	# Swap every car, preset and wheel on one live car.
	var car := Car.new()
	var v := CarVisual.new()
	car.add_child(v)
	add_child(car)
	car.set_physics_process(false)
	var worst := 0.0
	for s in CarSpec.all():
		var t := Time.get_ticks_usec()
		car.apply_spec(s)
		worst = maxf(worst, (Time.get_ticks_usec() - t) / 1000.0)
	for i in CarVisual.PRESETS.size():
		v.apply_preset(i)
		while v._want != v._shown:
			await get_tree().process_frame
	var t0 := Time.get_ticks_usec()
	for i in 500:
		v._process(0.008)
		v._place_wheels()
	print("swap worst %.2f ms, per frame %.4f ms, wheel %s" % [worst, (Time.get_ticks_usec() - t0) / 500000.0, v.wheel_style])
	get_tree().quit()
