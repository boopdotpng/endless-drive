extends Node3D
## Headless checks for the two endless worlds. tools/run.sh cpu res://tests/procedural.tscn [-- --only=highway|city]
## Ray-casts every lane for holes and steps, and checks determinism, self-crossing and lane links.

const Highway := preload("res://src/worlds/highway/endless_highway.gd")
const City := preload("res://src/worlds/city/endless_city.gd")
const HW_CHUNKS := 126        ## 32 km
const STEP := 0.02

var fails := 0

func _ready() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.get_slice("=", 1)
	if only != "city":
		await _highway()
	if only != "highway":
		await _city()
	print("PROCEDURAL ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	get_tree().quit(mini(fails, 1))

func _check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
	print("  ", "ok   " if ok else "FAIL ", what)

func _world(script: GDScript) -> Node3D:
	var w: Node3D = script.new()
	add_child(w)
	w.set_process(false)
	return w

func _build_all(w: Node3D, keys: Array) -> Dictionary:
	var out := {}
	var res := []
	res.resize(keys.size())
	var id := WorkerThreadPool.add_group_task(func(n: int) -> void: res[n] = w.build(keys[n]), keys.size())
	WorkerThreadPool.wait_for_group_task_completion(id)
	for n in keys.size():
		out[keys[n]] = res[n]
	return out

func _body(c: Object, ox: float, oz: float) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.position = Vector3(c.ox - ox, c.oy, c.oz - oz)
	for f: PackedVector3Array in c.shapes:
		var cs := CollisionShape3D.new()
		var sh := ConcavePolygonShape3D.new()
		sh.backface_collision = true
		sh.set_faces(f)
		cs.shape = sh
		b.add_child(cs)
	add_child(b)
	return b

func _ground(p: Vector3) -> float:
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.0, 0), p - Vector3(0, 1.5, 0), 1))
	return hit.position.y if hit else NAN

func _same(a: Object, b: Object) -> bool:
	if a.lanes.size() != b.lanes.size() or hash(a.shapes) != hash(b.shapes) or a.lamps != b.lamps or a.ox != b.ox:
		return false
	for i in a.lanes.size():
		if a.lanes[i].id != b.lanes[i].id or a.lanes[i].points != b.lanes[i].points or a.lanes[i].next != b.lanes[i].next:
			return false
	for i in a.meshes.size():
		if a.meshes[i][0] and a.meshes[i][0].get_aabb() != b.meshes[i][0].get_aabb():
			return false
	return true

## Every lane: unique id, a way out, touching successors, mutual neighbours.
func _links(built: Dictionary, inner: Dictionary) -> void:
	var all := {}
	var dup := 0
	var dead := 0
	var gap := 0.0
	var kink := 0
	var missing := 0
	var bad_side := 0
	var count := 0
	for k in built:
		for l: Lane in built[k].lanes:
			if all.has(l.id):
				dup += 1
			all[l.id] = [l, built[k]]
	for k in inner:
		var c: Object = built[k]
		for l: Lane in c.lanes:
			count += 1
			dead += int(l.next.is_empty())
			var n := l.points.size()
			for id in l.next:
				if not all.has(id):
					missing += 1
					continue
				var o: Lane = all[id][0]
				var oc: Object = all[id][1]
				var off := Vector3(oc.ox - c.ox, oc.oy - c.oy, oc.oz - c.oz)
				gap = maxf(gap, l.points[n - 1].distance_to(o.points[0] + off))
				if (l.points[n - 1] - l.points[n - 2]).normalized().dot((o.points[1] - o.points[0]).normalized()) < 0.93:
					kink += 1
			for side: int in [l.left, l.right]:
				if side < 0:
					continue
				if not all.has(side):
					bad_side += 1
					continue
				var o: Lane = all[side][0]
				var m := n / 2
				var d := o.points[m] - l.points[m]
				var fwd := (l.points[m + 1] - l.points[m - 1]).normalized()
				var is_right := fwd.cross(Vector3.UP).dot(d) > 0.0
				if (o.right if side == l.left else o.left) != l.id or is_right != (side == l.right) or d.length() > 5.0:
					bad_side += 1
	_check(dup == 0, "lane ids unique (%d duplicates)" % dup)
	_check(dead == 0, "%d lanes all lead somewhere (%d dead ends)" % [count, dead])
	_check(missing == 0, "successors exist (%d missing)" % missing)
	_check(gap < 0.05, "successors touch (worst gap %.3f m)" % gap)
	_check(kink == 0, "successors carry on the same way (%d kinks)" % kink)
	_check(bad_side == 0, "left/right links mutual (%d bad)" % bad_side)

## Nothing solid may stand in a lane: rays run along it at bonnet height, a car's half width either side.
func _count_blocked(lanes_at: Array) -> int:
	var hits := 0
	var space := get_world_3d().direct_space_state
	for e: Array in lanes_at:
		var l: Lane = e[0]
		for i in l.points.size() - 1:
			var a: Vector3 = l.points[i] + e[1]
			var b: Vector3 = l.points[i + 1] + e[1]
			var x := (b - a).cross(Vector3.UP).normalized() * 0.95
			for side: float in [-1.0, 1.0]:
				var up := Vector3(0, 0.9, 0) + x * side
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(a + up, b + up, 1))
				if hit:
					hits += 1
					if hits < 6:
						print("    blocked at ", hit.position, " lane ", l.id & 255)
	return hits

## Walk rays along a polyline; returns [rays, holes, worst step, worst height error].
func _walk(pts: PackedVector3Array, side: float, acc: Array, where: String) -> void:
	var y0 := NAN
	var y1 := NAN
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var x := (b - a).cross(Vector3.UP).normalized() * side
		var n := maxi(int(a.distance_to(b) / 0.5), 1)
		for q in n:
			var p := a.lerp(b, float(q) / n) + x
			var y := _ground(p)
			if is_nan(y): # A ray can slip exactly along a shared triangle edge; a real gap also swallows its neighbour.
				acc[3] += 1
				y = _ground(p + (b - a).normalized() * 0.004 + x.normalized() * 0.003 + Vector3(0.002, 0, 0.001))
			acc[0] += 1
			if is_nan(y):
				acc[1] += 1
				if acc[1] < 6:
					print("    hole at ", p, " in ", where)
			elif not is_nan(y0) and not is_nan(y1):
				var st := absf(y - 2.0 * y1 + y0)
				if st > STEP and acc[4] < 6:
					acc[4] += 1
					print("    step %.3f at %s in %s" % [st, p, where])
				acc[2] = maxf(acc[2], st)
			y0 = y1
			y1 = y

func _highway() -> void:
	print("highway")
	var w := _world(Highway)
	var keys := range(-6, HW_CHUNKS)
	for k: int in keys:
		w.path.state(k)
	var t0 := Time.get_ticks_msec()
	var built := _build_all(w, keys)
	print("    built %d chunks, %.0f ms each (all threads)" % [keys.size(), (Time.get_ticks_msec() - t0) / float(keys.size())])
	var seen := {}
	for k: int in keys:
		seen[w.path.type_at(k)] = true
	_check(seen.size() == w.Path.TYPES.size(), "all %d section kinds appear" % seen.size())

	var runs := []
	var jams := 0
	var acc := [0, 0, 0.0, 0.0, 0]
	for start in range(-5, HW_CHUNKS - 1, 8):
		var ox: float = built[start].ox
		var oz: float = built[start].oz
		var bodies := []
		for c in range(start - 1, mini(start + 9, HW_CHUNKS)):
			bodies.append(_body(built[c], ox, oz))
		await get_tree().physics_frame
		await get_tree().physics_frame
		# One continuous line per lateral offset, straight over the chunk seams.
		for u: float in [-18.0, -12.7, -5.0, -1.2, 1.2, 3.9, 9.0, 16.0, 19.0]:
			var pts := PackedVector3Array()
			for c in range(start, mini(start + 8, HW_CHUNKS - 1)):
				var s: Object = w.path.samples(c, w.path.state(c))
				for n in range(0 if pts.is_empty() else 1, 65):
					pts.append(s.at(n, u) + Vector3(built[c].ox - ox, 0, built[c].oz - oz))
			_walk(pts, 0.0, acc, "chunk %d" % start)
		for c in range(start, mini(start + 8, HW_CHUNKS - 1)):
			for l: Lane in built[c].lanes:
				runs.append([l, Vector3(built[c].ox - ox, 0, built[c].oz - oz)])
		jams += _count_blocked(runs)
		runs.clear()
		for b in bodies:
			b.free()
	_check(jams == 0, "no lane is blocked (%d)" % jams)
	_check(acc[1] == 0, "%.1f km of road, %d rays, %d holes (%.0f edge grazes)" % [(HW_CHUNKS + 4) * 0.256, acc[0], acc[1], acc[3]])
	_check(acc[2] < STEP, "worst step %.4f m" % acc[2])

	# Fresh world, built in another order.
	var w2 := _world(Highway)
	var some := [90, 7, -5, 41, 63, 2, 118, 20]
	for k: int in some:
		w2.path.state(k)
	var again := _build_all(w2, some)
	var same := true
	for k in some:
		same = same and _same(built[k], again[k])
	_check(same, "same seed gives the same road")

	var pts := PackedVector2Array()
	for c: int in keys:
		var s: Object = w.path.samples(c, w.path.state(c))
		for n in range(0, 64, 4):
			var p: Vector3 = s.p[n + w.Path.EXT]
			pts.append(Vector2(p.x + built[c].ox, p.z + built[c].oz))
	var near := INF
	var worst_h := 0.0
	for i in pts.size():
		for q in range(i + 12, mini(i + 320, pts.size())):
			near = minf(near, pts[i].distance_to(pts[q]))
		if i > 0:
			worst_h = maxf(worst_h, absf((pts[i] - pts[i - 1]).angle_to(Vector2(0, -1))))
	_check(near > 120.0 and worst_h < PI * 0.5, "never crosses itself (closest %.0f m, heading within %.0f deg of north)" % [near, rad_to_deg(worst_h)])
	var inner := {}
	for k: int in range(-5, HW_CHUNKS - 1):
		inner[k] = true
	_links(built, inner)
	w.queue_free()
	w2.queue_free()

func _city() -> void:
	print("city")
	var w := _world(City)
	var keys := []
	var inner := {}
	for i in range(-1, 11): # 10 x 8 inner cells, plus a rim.
		for j in range(-1, 9):
			keys.append(Vector3i(i, j, 0))
			if i >= 0 and i < 10 and j >= 0 and j < 8:
				inner[Vector3i(i, j, 0)] = true
	var t0 := Time.get_ticks_msec()
	var built := _build_all(w, keys)
	print("    built %d cells, %.0f ms each (all threads)" % [keys.size(), (Time.get_ticks_msec() - t0) / float(keys.size())])
	var bodies := []
	for k in keys:
		bodies.append(_body(built[k], 0.0, 0.0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	var by_id := {}
	for k in keys:
		for l: Lane in built[k].lanes:
			by_id[l.id] = [l, built[k]]
	var acc := [0, 0, 0.0, 0.0, 0]
	for k in inner:
		var c: Object = built[k]
		var o := Vector3(c.ox, c.oy, c.oz)
		for l: Lane in c.lanes:
			var pts := PackedVector3Array()
			for p in l.points:
				pts.append(p + o)
			# Run a few metres into the next lane, so every seam is crossed.
			if not l.next.is_empty() and by_id.has(l.next[0]):
				var nx: Array = by_id[l.next[0]]
				for q in range(1, 3):
					pts.append(nx[0].points[q] + Vector3(nx[1].ox, nx[1].oy, nx[1].oz))
			for side: float in [-0.8, 0.0, 0.8]:
				_walk(pts, side, acc, "cell %s lane %d" % [k, l.id & 255])
	_check(acc[1] == 0, "%d cells, %d rays along lanes, %d holes (%.0f edge grazes)" % [inner.size(), acc[0], acc[1], acc[3]])
	_check(acc[2] < STEP, "worst step %.4f m" % acc[2])
	var runs := []
	for k in inner:
		for l: Lane in built[k].lanes:
			runs.append([l, Vector3(built[k].ox, 0, built[k].oz)])
	var blocked := _count_blocked(runs)
	_check(blocked == 0, "no lane is blocked (%d)" % blocked)
	# Drive every garage from the street to the roof: over the apron, across the deck, up the helix.
	var garages := 0
	var up := [0, 0, 0.0, 0.0, 0]
	for k: Vector3i in inner:
		var m: Object = w.CityMap.new(w.map_seed, k.x, k.y)
		if m.block_kind(k.x, k.y) != "parking":
			continue
		garages += 1
		var g: Object = m.garage(k.x, k.y, m.patch(k.x, k.y))
		var o := Vector3(built[k].ox, 0, built[k].oz)
		var pts := PackedVector3Array()
		for a in range(0, 26):
			var x := lerpf(-g.hx - 6.0, g.hx, a / 25.0)
			pts.append(g.p(x, 0, -pow(maxf(-g.hx - x, 0.0) / 14.0, 2.0) * 1.3) + o)
		_walk(pts, 1.5, up, "garage deck %s" % k)
		for radius: float in [7.6, 10.0, 12.4]:
			var climb := PackedVector3Array()
			for a in 4 * 60 + 1:
				climb.append(g.spiral(TAU * a / 60.0, radius) + o)
			_walk(climb, 0.0, up, "garage helix %s" % k)
	_check(garages > 0 and up[1] == 0 and up[2] < STEP, "%d garages drivable to the roof (%d holes, worst step %.3f m)" % [garages, up[1], up[2]])
	# Anywhere at all: something must be under you.
	var holes := 0
	var rays := 0
	for a in 260:
		for b in 220:
			var p := Vector3(40.0 + a * 5.0 + 0.137, 0, 40.0 + b * 4.6 + 0.211)
			rays += 1
			var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0, 30, 0), p - Vector3(0, 40, 0), 1))
			if hit.is_empty():
				holes += 1
				if holes < 5:
					print("    open ground at ", p)
	_check(holes == 0, "%d rays over the whole area, %d open" % [rays, holes])
	var w2 := _world(City)
	var some := [Vector3i(7, 3, 0), Vector3i(0, 0, 0), Vector3i(4, 7, 0), Vector3i(9, 1, 0)]
	var again := _build_all(w2, some)
	var same := true
	for k in some:
		same = same and _same(built[k], again[k])
	_check(same, "same seed gives the same cells")
	_links(built, inner)
	var kinds := {}
	for i in 30:
		for j in 30:
			var m: Object = w.CityMap.new(w.map_seed, i, j)
			kinds[m.block_kind(i, j)] = kinds.get(m.block_kind(i, j), 0) + 1
			kinds[m.district(i, j)] = kinds.get(m.district(i, j), 0) + 1
	print("    mix over 900 cells: ", kinds)
	w.queue_free()
	w2.queue_free()
	for b in bodies:
		b.queue_free()
