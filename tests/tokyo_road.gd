extends Node3D
## Drives rays along every baked Tokyo lane: gaps, steps, walls across the lane and low headroom.
## tools/run.sh cpu res://tests/tokyo_road.tscn -- --part=0/4 [--set=x|street|all] [--step=1.0] [--list=30]
## "x" = expressway and its ramps with the 60 m of street behind them. A step is a height change the road's own slope does not explain.
const Pack := preload("res://src/worlds/real_city/city_pack.gd")
const Lanes := preload("res://src/worlds/real_city/city_lanes.gd")
var args := {}

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_run()

func _run() -> void:
	var t0 := Time.get_ticks_msec()
	var part: PackedStringArray = args.get("part", "0/1").split("/")
	var which: String = args.get("set", "x")
	var step := float(args.get("step", "1.0"))
	var pack := Pack.new("res://data/tokyo/tiles")
	var lanes := Lanes.new(Pack.new("res://data/tokyo/lanes").read("lanes"))
	var first_x := int(JSON.parse_string(FileAccess.get_file_as_string("res://data/tokyo/extra.json")).first_x_lane)
	var ids := PackedInt32Array()
	for id in lanes.width.size():
		if which == "all" or (id >= first_x) == (which == "x"):
			ids.append(id)
	if which == "x":                       # the street ends of the ramps belong to the expressway
		for id in first_x:
			for k in range(lanes.next_start[id], lanes.next_start[id + 1]):
				if lanes.next[k] >= first_x:
					ids.append(id)
		for id in range(first_x, lanes.width.size()):
			for k in range(lanes.next_start[id], lanes.next_start[id + 1]):
				if lanes.next[k] < first_x:
					ids.append(lanes.next[k])
	# Work through the map in strips, so neighbouring lanes share their collision cells.
	var order: Array = []
	for id in ids:
		order.append([lanes.points[lanes.start[id]].x, id])
	order.sort()
	var n := order.size()
	order = order.slice(n * int(part[0]) / int(part[1]), n * (int(part[0]) + 1) / int(part[1]))
	var live := {}
	var bad := {"gap": [], "step": [], "wall": [], "low": [], "off": []}
	var km := 0.0
	var worst := 0.0
	var i := 0
	while i < order.size():
		var batch: Array = order.slice(i, i + 40)
		i += 40
		var need := {}
		for o: Array in batch:
			for p in range(lanes.start[o[1]], lanes.start[o[1] + 1]):
				var q := lanes.points[p]
				for d: Vector2 in [Vector2(-9, -9), Vector2(9, -9), Vector2(-9, 9), Vector2(9, 9)]:
					need["c%d,%d" % [floori((q.x + d.x) / 128.0), floori((q.z + d.y) / 128.0)]] = true
		for k: String in live.keys():
			if not need.has(k) and live.size() > 60:
				live[k].free()
				live.erase(k)
		for k: String in need:
			if not live.has(k) and pack.has(k):
				var c := k.substr(1).split(",")
				var body := StaticBody3D.new()
				var shape := ConcavePolygonShape3D.new()
				shape.backface_collision = true
				shape.set_faces(pack.read(k).f.to_vector3_array())
				var cs := CollisionShape3D.new()
				cs.shape = shape
				body.add_child(cs)
				body.position = Vector3(int(c[0]) * 128.0, 0, int(c[1]) * 128.0)
				add_child(body)
				live[k] = body
		await get_tree().physics_frame
		await get_tree().physics_frame
		var space := get_world_3d().direct_space_state
		for o: Array in batch:
			var id: int = o[1]
			var prev := Vector3.INF
			var slope := 0.0
			var run := 0.0
			for p in range(lanes.start[id], lanes.start[id + 1] - 1):
				var a := lanes.points[p]
				var b := lanes.points[p + 1]
				var l := a.distance_to(b)
				var m := maxi(1, int(l / step))
				km += l / 1000.0
				for s in m:
					var q := a.lerp(b, float(s) / m)
					run += l / m
					var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(q + Vector3.UP * 2.0, q - Vector3.UP * 1.5, 1))
					if hit.is_empty():    # a ray can slip through the hairline between two triangles; a wheel cannot
						hit = space.intersect_ray(PhysicsRayQueryParameters3D.create(q + Vector3(0.02, 2.0, 0.013), q + Vector3(0.02, -1.5, 0.013), 1))
					if hit.is_empty():
						bad.gap.append([id, q])
						prev = Vector3.INF
						continue
					var h: Vector3 = hit.position
					if absf(h.y - q.y) > 0.35:
						bad.off.append([id, q, h.y - q.y])
					if prev != Vector3.INF:
						var flat := Vector2(h.x - prev.x, h.z - prev.z).length()
						var rise := h.y - prev.y
						var jump := absf(rise - slope * flat) if absf(slope) < 0.5 else 0.0
						if jump > 0.02 + 0.03 * flat and absf(rise) > 0.02:
							bad.step.append([id, q, jump])
							worst = maxf(worst, jump)
						slope = rise / maxf(flat, 0.01)
						for y: float in [0.45, 1.2]:
							var w := space.intersect_ray(PhysicsRayQueryParameters3D.create(prev + Vector3.UP * y, h + Vector3.UP * y, 1))
							if not w.is_empty():
								bad.wall.append([id, q, w.normal.x, w.normal.y, w.normal.z])
								break
					else:
						slope = (b.y - a.y) / maxf(Vector2(b.x - a.x, b.z - a.z).length(), 0.01)
					if s == 0:
						var up := space.intersect_ray(PhysicsRayQueryParameters3D.create(h + Vector3.UP * 1.0, h + Vector3.UP * 3.9, 1))
						if not up.is_empty():
							bad.low.append([id, q, up.position.y - h.y])
					prev = h
	print("TOKYO ROAD set=%s part=%s lanes=%d km=%.1f gaps=%d steps=%d (worst %.3f) walls=%d low=%d off=%d ms=%d" % [which, args.get("part", "0/1"), order.size(), km, bad.gap.size(), bad.step.size(), worst, bad.wall.size(), bad.low.size(), bad.off.size(), Time.get_ticks_msec() - t0])
	var cap := int(args.get("list", "12"))
	for k: String in bad:
		var spots: Array = []
		for e: Array in bad[k]:
			if spots.all(func(o: Array) -> bool: return o[1].distance_to(e[1]) > 14.0):
				spots.append(e)
		if not spots.is_empty():
			print("  %s at %d spots: " % [k, spots.size()], ", ".join(spots.slice(0, cap).map(func(e: Array) -> String: return "%d (%.0f, %.1f, %.0f)%s" % [e[0], e[1].x, e[1].y, e[1].z, " %.2f" % e[2] if e.size() == 3 else (" n(%.1f %.1f %.1f)" % [e[2], e[3], e[4]] if e.size() > 3 else "")])))
	get_tree().quit()
