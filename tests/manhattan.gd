extends Node3D
## Drives rays down every lane of the baked city: no holes, steps or blockages, and every bridge reachable.
## Run: tools/run.sh cpu res://tests/manhattan.tscn [-- --area=x0,z0,x1,z1] [--data=res://data/manhattan]
const Pack := preload("res://src/worlds/real_city/city_pack.gd")
const Lanes := preload("res://src/worlds/real_city/city_lanes.gd")
const REGION := 8                  ## Collision cells per test block side.
const STEP_MAX := 0.02
var lanes: Lanes
var pack: Pack
var counts := {"rays": 0, "hole": 0, "height": 0, "step": 0, "steep": 0, "blocked": 0}
var worst := {}
var spots := {}
var fails := 0

func _ready() -> void:
	var dir := "res://data/manhattan"
	var area := Rect2(-1e6, -1e6, 2e6, 2e6)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): dir = a.trim_prefix("--data=")
		if a.begins_with("--area="):
			var v := a.trim_prefix("--area=").split_floats(",")
			area = Rect2(v[0], v[1], v[2] - v[0], v[3] - v[1])
	pack = Pack.new(dir + "/tiles")
	lanes = Lanes.new(Pack.new(dir + "/lanes").read("lanes"))
	_graph(JSON.parse_string(FileAccess.get_file_as_string(dir + "/meta.json")))
	await _surface(area)
	print("rays %d  holes %d  height>8cm %d  steps>2cm %d  blocked %d" % [counts.rays, counts.hole, counts.height, counts.step, counts.blocked])
	for k: String in spots:
		var s: Dictionary = spots[k]
		var keys := s.keys()
		keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return s[a][0] > s[b][0])
		for i in mini(12, keys.size()):
			print("  %-8s x%d near (%.0f, %.1f, %.0f) worst %.2f" % [k, s[keys[i]][0], s[keys[i]][1].x, s[keys[i]][1].y, s[keys[i]][1].z, s[keys[i]][2]])
	for k: String in ["hole", "step", "blocked"]:
		var share: float = float(counts[k]) / maxf(counts.rays, 1)
		if counts[k] > 0:
			fails += 1
		print("%s %s: %d of %d (%.4f%%)" % ["PASS" if counts[k] == 0 else "FAIL", k, counts[k], counts.rays, share * 100.0])
	print("MANHATTAN ", "OK" if fails == 0 else "%d FAILED" % fails)
	get_tree().quit(mini(fails, 1))

func _reach(from: int, link: Callable) -> PackedByteArray:
	var seen := PackedByteArray()
	seen.resize(lanes.width.size())
	var q := PackedInt32Array([from])
	seen[from] = 1
	while not q.is_empty():
		var i := q[q.size() - 1]
		q.remove_at(q.size() - 1)
		for n: int in link.call(i):
			if n >= 0 and not seen[n]:
				seen[n] = 1
				q.append(n)
	return seen

func _graph(meta: Dictionary) -> void:
	var n := lanes.width.size()
	var back: Array[PackedInt32Array] = []
	back.resize(n)
	var dead := 0
	for i in n:
		if lanes.next_start[i] == lanes.next_start[i + 1]:
			dead += 1
		for k in range(lanes.next_start[i], lanes.next_start[i + 1]):
			back[lanes.next[k]].append(i)
	# Lane changes count as links: neighbours are drivable.
	var fwd := func(i: int) -> Array:
		var a := [lanes.left[i], lanes.right[i]]
		a.append_array(Array(lanes.next.slice(lanes.next_start[i], lanes.next_start[i + 1])))
		return a
	var bwd := func(i: int) -> Array:
		var a := [lanes.left[i], lanes.right[i]]
		a.append_array(Array(back[i]))
		return a
	var home := lanes.nearest(meta.home[0], 5.0, meta.home[1])
	var out := _reach(home.id, fwd)
	var into := _reach(home.id, bwd)
	print("lanes %d, dead ends %d, reachable from FiDi %.1f%%, can reach FiDi %.1f%%" % [n, dead, 100.0 * out.count(1) / n, 100.0 * into.count(1) / n])
	for b: String in meta.bridges:
		var id := int(meta.bridges[b])
		var ok := id >= 0 and out[id] == 1 and into[id] == 1
		if not ok: fails += 1
		print("%s bridge %-13s there and back from FiDi" % ["PASS" if ok else "FAIL", b])

func _note(kind: String, p: Vector3, v: float) -> void:
	counts[kind] += 1
	if not spots.has(kind): spots[kind] = {}
	var c := Vector2i(floori(p.x / 60.0), floori(p.z / 60.0))
	var e: Array = spots[kind].get(c, [0, p, 0.0])
	e[0] += 1
	if v > e[2]:
		e[2] = v
		e[1] = p
	spots[kind][c] = e

func _surface(area: Rect2) -> void:
	var blocks := {}
	for i in lanes.width.size():           # runs of points that share a block
		var from := lanes.start[i]
		var last := Vector2i.MAX
		for k in range(lanes.start[i], lanes.start[i + 1]):
			var p := lanes.points[k]
			var b := Vector2i(floori(p.x / (128.0 * REGION)), floori(p.z / (128.0 * REGION)))
			if k > from and (b != last or k == lanes.start[i + 1] - 1):
				if area.has_point(Vector2(p.x, p.z)):
					if not blocks.has(last): blocks[last] = PackedInt32Array()
					blocks[last].append_array([from, k])
				from = k
			last = b
	var ps := PhysicsServer3D
	for b: Vector2i in blocks:
		var bodies: Array[RID] = []
		var off := Vector3(b.x, 0, b.y) * 128.0 * REGION
		for cx in range(b.x * REGION - 2, (b.x + 1) * REGION + 2):
			for cz in range(b.y * REGION - 2, (b.y + 1) * REGION + 2):
				var d := pack.read("c%d,%d" % [cx, cz])
				if d.is_empty(): continue
				var sh := ps.concave_polygon_shape_create()
				ps.shape_set_data(sh, {"faces": d.f.to_vector3_array(), "backface_collision": true})
				var body := ps.body_create()
				ps.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
				ps.body_add_shape(body, sh)
				ps.body_set_state(body, PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(Basis(), Vector3(cx * 128.0, 0, cz * 128.0) - off))
				ps.body_set_space(body, get_world_3d().space)
				bodies.append(body)
				bodies.append(sh)
		await get_tree().physics_frame
		await get_tree().physics_frame
		var space := get_world_3d().direct_space_state
		var runs: PackedInt32Array = blocks[b]
		for i in range(0, runs.size(), 2):
			_lane(space, runs[i], runs[i + 1], off)
		for r in bodies: ps.free_rid(r)

func _lane(space: PhysicsDirectSpaceState3D, from: int, to: int, off: Vector3) -> void:
	var prev := Vector3.INF
	for k in range(from, to):
		var a := lanes.points[k] - off
		var b := lanes.points[k + 1] - off
		var n := maxi(1, ceili(a.distance_to(b) / 2.5))
		for s in n:
			var p := a.lerp(b, float(s) / n)
			var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.2, p + Vector3.DOWN * 1.5))
			counts.rays += 1
			if h.is_empty():               # a ray exactly on a shared edge can slip through: try 1 cm aside
				h = space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0.01, 1.2, 0.007), p + Vector3(0.01, -1.5, 0.007)))
			if h.is_empty():
				_note("hole", p + off, 1.0)
				prev = Vector3.INF
				continue
			var y: float = h.position.y
			if absf(y - p.y) > 0.08: _note("height", p + off, absf(y - p.y))
			var q := Vector3(p.x, y, p.z)
			if prev != Vector3.INF:
				var run := Vector2(q.x - prev.x, q.z - prev.z).length()
				if absf(y - prev.y) > 0.13 * run + STEP_MAX and run > 0.01:
					var j := _jump(space, prev, q)
					if j > STEP_MAX: _note("step", p + off, j)
					else: _note("steep", p + off, absf(y - prev.y) / run)
				elif run > 0.3:
					var f := space.intersect_ray(PhysicsRayQueryParameters3D.create(prev + Vector3.UP * 0.6, q + Vector3.UP * 0.6))
					if not f.is_empty(): _note("blocked", f.position + off, 1.0)
			prev = q

## Bisects towards the largest height change; returns the jump left over 1 cm of travel.
func _jump(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> float:
	while Vector2(b.x - a.x, b.z - a.z).length() > 0.01:
		var m := (a + b) / 2.0
		var top := maxf(a.y, b.y) + 0.7
		var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(m.x, top, m.z), Vector3(m.x, top - 3.0, m.z)))
		if h.is_empty(): return 9.0
		m.y = h.position.y
		if absf(m.y - a.y) > absf(b.y - m.y): b = m
		else: a = m
	return absf(b.y - a.y)
