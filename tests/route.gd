extends Node3D
## Ray-casts every station of a route, centreline and both lanes and edges, against the real collision shapes.
## tools/run.sh cpu res://tests/route.tscn -- --route=pch
const BATCH := 14
var data := RouteData.new()
var mats := {}
var fails := 0
var holes := 0
var poke := 0
var worst_off := 0.0
var worst_step := 0.0
var worst_kink := 0.0
var worst_grade := 0.0
var worst_bank := 0.0
var steps := 0
var rays := 0
var gaps := 0
var where := {}

func _ready() -> void:
	var route := "pch"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--route="):
			route = a.get_slice("=", 1)
	Game.car = null
	if not data.open("res://data/routes/" + route):
		get_tree().quit(1)
		return
	mats = RouteMaterials.make(data.meta)
	_run()

func check(label: String, value: float, lo: float, hi: float) -> void:
	var ok := value >= lo and value <= hi
	fails += 0 if ok else 1
	print("%s %-34s %9.3f  [%.3f..%.3f]  %s" % ["PASS" if ok else "FAIL", label, value, lo, hi, where.get(label, "")])

func _work(id: int, out: Array, slot: int) -> void:
	var k := RouteRoad.build(data, id, mats)
	var list := [[k.faces, Vector3i(k.ox, 0, k.oz)]]
	var tiles := {}
	var seen := {}
	var size := float(data.meta.cell) * RouteTerrain.N
	var span := size / RouteTerrain.N * RouteTerrain.PIECE
	for i in range(id * RouteRoad.LEN, mini((id + 1) * RouteRoad.LEN, data.count - 1) + 1):
		var r := data.right(i)
		for u: float in [-9.0, 0.0, 9.0]:
			var x := data.x(i) + r.x * u
			var z := data.z(i) + r.z * u
			var p := Vector2i(floori(x / span), floori(z / span))
			if seen.has(p):
				continue
			seen[p] = true
			var key := RouteData.key(0, floori(x / size), floori(z / size))
			if not data.tiles.has(key) or data.tiles[key][1] == 0:
				continue
			if not tiles.has(key):
				var t := RouteTerrain.Tile.new()
				t.key = key
				t.level = 0
				t.cell = data.meta.cell
				t.ix = floori(x / size)
				t.iz = floori(z / size)
				RouteTerrain.decode(data, t)
				tiles[key] = t
			var t: RouteTerrain.Tile = tiles[key]
			var per := RouteTerrain.N / RouteTerrain.PIECE
			list.append([RouteTerrain.faces(t, posmod(p.x, per), posmod(p.y, per)), Vector3i(t.ix * int(size), 0, t.iz * int(size))])
	out[slot] = list

func _note(label: String, i: int) -> void:
	where[label] = "worst at %.2f km" % (i * data.step / 1000.0)

func _run() -> void:
	var space := get_world_3d().direct_space_state
	var total := RouteRoad.chunk_count(data)
	var lanes := [-data.half + 0.15, -data.lane_x, 0.0, data.lane_x, data.half - 0.15]
	var prev := [INF, INF, INF, INF, INF]
	var prev_slope := [INF, INF, INF, INF, INF]
	for first in range(0, total, BATCH):
		var n := mini(BATCH, total - first)
		var out := []
		out.resize(n)
		var g := WorkerThreadPool.add_group_task(func(q: int) -> void: _work(first + q, out, q), n)
		WorkerThreadPool.wait_for_group_task_completion(g)
		# Everything in a batch sits round one local origin so floats stay exact.
		var m := mini((first + n / 2) * RouteRoad.LEN, data.count - 1)
		var ox := roundi(data.x(m) / 128.0) * 128
		var oz := roundi(data.z(m) / 128.0) * 128
		var holder := Node3D.new()
		add_child(holder)
		for list: Array in out:
			for e: Array in list:
				var s := ConcavePolygonShape3D.new()
				s.backface_collision = true
				s.set_faces(e[0])
				var cs := CollisionShape3D.new()
				cs.shape = s
				var b := StaticBody3D.new()
				b.position = Vector3(e[1].x - ox, 0, e[1].z - oz)
				b.add_child(cs)
				holder.add_child(b)
		await get_tree().physics_frame
		await get_tree().physics_frame
		for i in range(first * RouteRoad.LEN, mini((first + n) * RouteRoad.LEN, data.count - 1)):
			var p := data.rel(i, ox, oz)
			var r := data.right(i)
			var t := data.tangent(i)
			if absf(t.y) > worst_grade:
				worst_grade = absf(t.y)
				_note("steepest grade", i)
			worst_bank = maxf(worst_bank, absf(r.y))
			for half in 2:                # at the station and midway to the next
				for q in 5:
					var want: Vector3 = p + r * lanes[q]
					if half == 1:
						want = (want + data.rel(i + 1, ox, oz) + data.right(i + 1) * lanes[q]) * 0.5
					rays += 1
					var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(want + Vector3.UP * 3.0, want - Vector3.UP * 6.0))
					if hit.is_empty() or hit.position.y < want.y - 0.3:
						holes += 1
						_note("holes", i)
						continue
					var off: float = hit.position.y - want.y
					if off > 0.05:
						poke += 1
						_note("terrain or props on the road", i)
					if absf(off) > worst_off:
						worst_off = absf(off)
						_note("surface error m", i)
					# Step: how far this sample is from the line through the last two.
					var y: float = hit.position.y
					if prev[q] != INF:
						var slope: float = y - prev[q]
						if prev_slope[q] != INF:
							var bend := absf(slope - prev_slope[q])
							if bend > worst_kink:
								worst_kink = bend
								_note("worst step m", i)
							if bend > 0.02:
								steps += 1
						prev_slope[q] = slope
					prev[q] = y
			# Just outside the pavement there must be ground to drop onto, except on bridges.
			if not data.is_bridge(i):
				for side: int in [-1, 1]:
					var e: Vector3 = p + r * side * (data.half + data.shoulder(i, side) * 0.6)
					var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(e + Vector3.UP * 2.0, e - Vector3.UP * 1.0))
					if hit.is_empty() or absf(hit.position.y - e.y) > 0.25:
						gaps += 1
						_note("shoulder gaps", i)
		holder.free()
	print("route: %.1f km, %d rays" % [(data.count - 1) * data.step / 1000.0, rays])
	check("holes", holes, 0, 0)
	check("terrain or props on the road", poke, 0, 0)
	check("surface error m", worst_off, 0.0, 0.02)
	check("worst step m", worst_kink, 0.0, 0.02)
	check("steepest grade", worst_grade, 0.0, 0.12)
	check("steepest bank", worst_bank, 0.0, 0.08)
	check("shoulder gaps", gaps, 0, 0)
	print("ROUTE ", "OK" if fails == 0 else "%d FAILED" % fails)
	get_tree().quit(fails)
