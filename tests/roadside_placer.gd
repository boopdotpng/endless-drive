extends Node3D
## Headless: drives a point 60 km along a winding road both ways and checks spacing, sides, repeatability and lanes.
class Winding extends DriveWorld:
	var lanes: Array[Lane] = []
	func _ready() -> void:
		var mid := PackedVector3Array()
		for i in 6000:
			mid.append(Vector3(900.0 * sin(i * 0.0021) + 120.0 * sin(i * 0.013), 6.0 * sin(i * 0.004), -i * 10.0))
		for part in 120:
			for side: float in [1.0, -1.0]:
				var l := Lane.new()
				l.id = lanes.size()
				for i in range(part * 50, mini(part * 50 + 51, 5999)):
					var d := (mid[i + 1] - mid[maxi(i - 1, 0)]).normalized()
					l.points.append(mid[i] + d.cross(Vector3.UP).normalized() * side * 1.75)
				if side < 0.0: l.points.reverse()
				lanes.append(l)
	func get_lanes(n: Vector3, r: float) -> Array[Lane]:
		var o: Array[Lane] = []
		for l in lanes:
			if l.points[l.points.size() / 2].distance_to(n) < r + 260.0: o.append(l)
		return o
	func shift_origin(o: Vector3) -> void:
		for l in lanes:
			for i in l.points.size(): l.points[i] += o

func _ready() -> void:
	Game.world = Winding.new()
	add_child(Game.world)
	Game.car = Car.new()
	add_child(Game.car)
	Game.car.freeze = true
	Game.car.set_physics_process(false)
	var there := await _run(range(0, 5900, 12))
	var back := await _run(range(5899, 0, -12))
	var same := 0
	for k: String in there:
		same += int(back.has(k))
	print("PLACER 59 km: %d stops out, %d back, %d the same" % [there.size(), back.size(), same])
	print("  ", there.values())
	get_tree().quit()

func _run(order: Array) -> Dictionary:
	var p := RoadsidePlacer.new()
	p.region = "appalachia"
	p.ground = func(_x: float, z: float) -> float: return 6.0 * sin((-(z + Game.origin_z) / 10.0) * 0.004) - 0.2
	Game.world.add_child(p)
	var found := {}
	var worst := 0
	var all := []
	for i: int in order:
		var l: Lane = Game.world.lanes[mini(i / 50, 119) * 2]
		var c := l.points[mini(i % 50, l.points.size() - 1)]
		if Vector2(c.x, c.z).length() > 3000.0:
			var o := Vector3(-roundf(c.x), 0, -roundf(c.z))
			Game.origin_x -= o.x
			Game.origin_z -= o.z
			p.position += o
			Game.world.shift_origin(o)
			c += o
		Game.car.global_position = c
		p._scan = 0.0
		var t0 := Time.get_ticks_usec()
		p._process(0.01)
		worst = maxi(worst, Time.get_ticks_usec() - t0)
		all.append(Time.get_ticks_usec() - t0)
		while not p._queue.is_empty() or not p._todo.is_empty():
			t0 = Time.get_ticks_usec()
			p._process(0.0)
			worst = maxi(worst, Time.get_ticks_usec() - t0)
			all.append(Time.get_ticks_usec() - t0)
		await get_tree().process_frame
		for cell: Vector2i in p.stops:
			found[str(cell)] = p.stops[cell].kind
	all.sort()
	print("  main-thread step: median %.2f, p99 %.2f, worst %.1f ms (loaded machine)" % [all[all.size() / 2] / 1000.0, all[int(all.size() * 0.99)] / 1000.0, worst / 1000.0])
	while p._tasks.size():
		await get_tree().process_frame
	p.queue_free()
	return found
