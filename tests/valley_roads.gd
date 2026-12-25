extends Node3D
## Ray-casts every lane of the Valley. Usage: tools/run.sh cpu res://tests/valley_roads.tscn -- --part=0/6
## Fails on holes, on steps over 2 cm between neighbouring points, and on walls, trunks or poles standing in a lane.
const Pack := preload("res://src/worlds/real_city/city_pack.gd")
const Lanes := preload("res://src/worlds/real_city/city_lanes.gd")
const Solid := preload("res://src/worlds/valley/solid.gd")
const GAP := 0.6

func _ready() -> void:
	var part := [0, 1]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="):
			part = Array(a.trim_prefix("--part=").split("/")).map(func(s: String) -> int: return int(s))
	var lanes := Lanes.new(Pack.new("res://data/valley/lanes").read("lanes"))
	var tiles := Pack.new("res://data/valley/tiles")
	var pack := Pack.new("res://data/valley/dress")
	var w: float = 6656.0 / part[1]
	var x0: float = -3328.0 + w * part[0]
	for i in range(floori((x0 - 64.0) / 128.0), floori((x0 + w + 260.0) / 128.0) + 1):
		for j in range(-22, 22):
			var t := "%d_%d" % [floori(i / 2.0), floori(j / 2.0)]
			if pack.has(t):
				var b := Solid.cell(pack.read(t), i, j)
				b.position = Vector3(i * 128.0, 0, j * 128.0)
				add_child(b)
			var d := tiles.read("c%d,%d" % [i, j])
			if d.has("f"):
				var b := StaticBody3D.new()
				Solid.shape(b, d.f.to_vector3_array(), Vector3.ZERO)
				b.position = Vector3(i * 128.0, 0, j * 128.0)
				add_child(b)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.new()
	var holes := []
	var steps := []
	var blocked := []
	var n := 0
	var steepest := 0.0
	for id in lanes.width.size():
		var a := lanes.start[id]
		if lanes.points[a].x < x0 or lanes.points[a].x >= x0 + w:
			continue
		var ys := PackedFloat32Array()
		var prev := Vector3.ZERO
		for i in range(a, lanes.start[id + 1] - 1):
			var p := lanes.points[i]
			var q := lanes.points[i + 1]
			var m := maxi(1, roundi(p.distance_to(q) / GAP))
			steepest = maxf(steepest, absf(q.y - p.y) / maxf(Vector2(q.x - p.x, q.z - p.z).length(), 0.3))
			for k in m:
				var at := p.lerp(q, float(k) / m)
				if at.x < x0 - 60.0 or at.x > x0 + w + 250.0:
					ys.clear()
					continue             # another strip tests the rest
				if absf(at.x) > 3320.0 or absf(at.z) > 2800.0:
					continue
				var last := prev
				prev = at
				ray.from = at + Vector3(0, 1.6, 0)
				ray.to = at - Vector3(0, 1.6, 0)
				var hit := space.intersect_ray(ray)
				n += 1
				if hit.is_empty():       # a hairline between two pieces of deck is not a hole
					ray.from += Vector3(0.04, 0, 0.03)
					ray.to += Vector3(0.04, 0, 0.03)
					hit = space.intersect_ray(ray)
				if hit.is_empty():
					holes.append([id, at])
					ys.clear()
					continue
				ys.append(hit.position.y)
				var c := ys.size()
				if c > 2 and m > 1:
					var jump := absf(ys[c - 1] - 2.0 * ys[c - 2] + ys[c - 3])
					if jump > 0.025:          # a bend or a step? close in on it
						var lo := last
						var hi := at
						var yl := ys[c - 2]
						var yh := ys[c - 1]
						while lo.distance_to(hi) > 0.02:
							var mid := (lo + hi) / 2.0
							ray.from = mid + Vector3(0, 1.6, 0)
							ray.to = mid - Vector3(0, 1.6, 0)
							var h2 := space.intersect_ray(ray)
							if h2.is_empty():
								break
							if absf(h2.position.y - yl) > absf(yh - h2.position.y):
								hi = mid
								yh = h2.position.y
							else:
								lo = mid
								yl = h2.position.y
						if absf(yh - yl) > 0.02:
							steps.append([absf(yh - yl), id, at])
				if k % 4 == 0:              # room for a car: sweep across the lane at bumper height
					var s := (q - p).cross(Vector3.UP).normalized() * 1.0
					ray.from = Vector3(at.x, hit.position.y + 0.7, at.z) - s
					ray.to = Vector3(at.x, hit.position.y + 0.7, at.z) + s
					if not space.intersect_ray(ray).is_empty():
						blocked.append([id, at])
	steps.sort_custom(func(p: Array, q: Array) -> bool: return p[0] > q[0])
	print("PART %d samples=%d holes=%d steps=%d blocked=%d steepest=%.2f" % [part[0], n, holes.size(), steps.size(), blocked.size(), steepest])
	for l: Array in [holes, steps, blocked]:
		var seen := {}
		for e: Array in l:
			var id: int = e[-2]
			if not seen.has(id) and seen.size() < 6:
				seen[id] = true
				print("   ", ["hole", "step", "blocked"][[holes, steps, blocked].find(l)], " ", e, " chain ", lanes.chain[id])
	get_tree().quit(1 if holes.size() + steps.size() + blocked.size() > 0 else 0)
