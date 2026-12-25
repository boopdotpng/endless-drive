extends Node
## Is there always ground under a fast car when frames are slow? Carries the car along lanes at --kmh (150) and rays down
## under it and 0.4 s ahead on every physics tick, then checks a long jump and a reset.
## Run: tools/run.sh cpu res://tests/city_fast.tscn --fixed-fps 20 -- --mode=manhattan [--kmh=150] [--secs=60] [--starve]
func _ready() -> void:
	var kmh := 150.0
	var secs := 60.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--kmh="): kmh = float(a.trim_prefix("--kmh="))
		if a.begins_with("--secs="): secs = float(a.trim_prefix("--secs="))
	Game.day_length_min = 0.0
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	var t0 := Time.get_ticks_msec()
	while not main.released and Time.get_ticks_msec() - t0 < 30000:
		await get_tree().process_frame
	var w: DriveWorld = Game.world
	var car := Game.car
	car.control_enabled = false
	# --starve: background loading never delivers, so only the last-moment loader is left.
	if "--starve" in OS.get_cmdline_user_args():
		w.solid_async = false
	var frames0 := Engine.get_process_frames()
	var at: Dictionary = w.lanes.nearest(car.global_position.x + Game.origin_x, car.global_position.y, car.global_position.z + Game.origin_z)
	var id: int = at.id
	var k: int = at.i
	var along := 0.0
	var v := kmh / 3.6
	var ticks := int(secs * 120.0)
	var misses := 0
	var first := ""
	var dist := 0.0
	var steps := 0
	var t1 := Time.get_ticks_msec()
	while steps < ticks and Time.get_ticks_msec() - t1 < 45000:
		await get_tree().physics_frame
		steps += 1
		along += v / 120.0
		dist += v / 120.0
		var a: Vector3 = w.lanes.points[k]
		var b: Vector3 = w.lanes.points[k + 1]
		while along > a.distance_to(b):
			along -= a.distance_to(b)
			k += 1
			if k >= w.lanes.start[id + 1] - 1:
				var n0: int = w.lanes.next_start[id]
				var n1: int = w.lanes.next_start[id + 1]
				if n0 == n1:
					break
				# Prefer the exit that keeps going straight, so the run covers distance.
				var best := -2.0
				var dir := (b - a).normalized()
				var pick := -1
				for n in range(n0, n1):
					var c: int = w.lanes.next[n]
					var d: Vector3 = (w.lanes.points[w.lanes.start[c + 1] - 1] - w.lanes.points[w.lanes.start[c]]).normalized()
					if d.dot(dir) > best:
						best = d.dot(dir)
						pick = c
				id = pick
				k = w.lanes.start[id]
			a = w.lanes.points[k]
			b = w.lanes.points[k + 1]
		var o := Vector3(Game.origin_x, 0, Game.origin_z)
		var p := a.lerp(b, clampf(along / maxf(a.distance_to(b), 0.01), 0, 1)) - o
		var dir := (b - a).normalized()
		car.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), p + Vector3.UP * 0.1)
		car.linear_velocity = dir * v
		car.angular_velocity = Vector3.ZERO
		if not _ground(p):
			misses += 1
			if first == "":
				first = "tick %d map (%.0f, %.1f, %.0f)" % [steps, p.x + o.x, p.y, p.z + o.z]
	var fps := 120.0 * (Engine.get_process_frames() - frames0) / maxf(steps, 1)
	# A reset far from anything loaded must still land on ground.
	var far: Transform3D = w.get_reset(car.global_position + Vector3(1500, 0, -1500))
	car.place(far)                     # exactly what main.reset_car does
	var before := Vector3(Game.origin_x, 0, Game.origin_z)
	var reset_ok := true
	for i in 60:
		await get_tree().physics_frame
		if i > 1: reset_ok = reset_ok and _ground(far.origin + before - Vector3(Game.origin_x, 0, Game.origin_z))
	reset_ok = reset_ok and car.global_position.y > far.origin.y - 1.0
	var ok := misses == 0 and reset_ok and steps > 1200
	print("CITYFAST %s %s %.0f km/h at %.0f fps: drove %.0f m, %d ticks, %d without ground%s, %d cells loaded on demand, far reset %s" % [Game.mode, "OK" if ok else "FAILED", kmh, fps, dist, steps, misses, " first " + first if first != "" else "", w.solid_forced, "ok" if reset_ok else "over a hole"])
	get_tree().quit(0 if ok else 1)

func _ground(p: Vector3) -> bool:
	for j: float in [0.0, 0.012]:      # a ray exactly on a shared edge can slip through
		var q := p + Vector3(j, 0, j * 0.7)
		var r := PhysicsRayQueryParameters3D.create(q + Vector3.UP * 1.0, q + Vector3.DOWN * 2.0, 1)
		if not Game.car.get_world_3d().direct_space_state.intersect_ray(r).is_empty():
			return true
	return false
