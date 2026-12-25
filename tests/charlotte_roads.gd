extends Node3D
## Headless check of every drivable lane in Charlotte: ground under each point, no wall across the lane, no steps.
## Also climbs the parking deck by ray. tools/run.sh cpu res://tests/charlotte_roads.tscn
const Pack := preload("res://src/worlds/real_city/city_pack.gd")

var _seams: Array[Vector3] = []

func _ready() -> void:
	var tiles := Pack.new("res://data/charlotte/tiles")
	var d: Dictionary = Pack.new("res://data/charlotte/lanes").read("lanes")
	for key: String in tiles.index:
		if key[0] != "c":
			continue
		var c := key.substr(1).split(",")
		_body(tiles.read(key).f.to_vector3_array(), Vector3(int(c[0]), 0, int(c[1])) * 128.0)
	var x := CharlotteExtras.new()
	add_child(x)
	while not x.ready_to_drive:
		await get_tree().process_frame
	for i in 3:
		await get_tree().physics_frame
	var space := get_world_3d().direct_space_state
	var pts: PackedVector3Array = d.points.to_vector3_array()
	var start: PackedInt32Array = d.start.to_int32_array()
	var holes := 0
	var steps := 0
	var walls := 0
	var steep := 0
	var tight := 0
	var shown := {"hole": 0, "step": 0, "wall": 0, "steep": 0, "tight": 0}
	var used := {}
	for n in d.next.to_int32_array():
		used[n] = true
	var chain: PackedInt32Array = d.chain.to_int32_array()
	for l in start.size() - 1:
		if chain[l] < 0 and not used.has(l):
			continue # An unlinked turn: nothing drives here.
		var last := Vector3.INF
		for i in range(start[l], start[l + 1]):
			var p := pts[i]
			var hit := {}
			for o: Vector3 in [Vector3.ZERO, Vector3(0.04, 0, 0.03), Vector3(-0.03, 0, 0.04)]: # A ray can slip through a hairline seam.
				hit = space.intersect_ray(PhysicsRayQueryParameters3D.create(p + o + Vector3(0, 1.4, 0), p + o - Vector3(0, 1.6, 0), 1))
				if not hit.is_empty():
					break
			if hit.is_empty():
				holes += 1
				_seams.append(p)
				var far := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0, 9, 0), p - Vector3(0, 40, 0), 1))
				_say(shown, "hole", p, "lane %d, next surface %.1f" % [l, far.position.y - p.y if far else NAN])
				last = Vector3.INF
				continue
			if absf(hit.position.y - p.y) > 0.25:
				steps += 1
				if hit.position.y < p.y:
					_seams.append(p)
				_say(shown, "step", p, "off by %.2f %s" % [hit.position.y - p.y, hit.collider.get_parent().name])
			if last != Vector3.INF:
				var g: float = absf(hit.position.y - last.y) / maxf(Vector2(hit.position.x - last.x, hit.position.z - last.z).length(), 0.5)
				if g > 0.2:
					steep += 1
					_say(shown, "steep", p, "%.2f" % g)
				var w := space.intersect_ray(PhysicsRayQueryParameters3D.create(last + Vector3(0, 0.8, 0), hit.position + Vector3(0, 0.8, 0), 1))
				if not w.is_empty():
					walls += 1
					_say(shown, "wall", p, "at %s normal %s lane %d prev %s" % [w.position.snappedf(0.1), w.normal.snappedf(0.1), l, last.snappedf(0.1)])
			if last != Vector3.INF:
				var side: Vector3 = (hit.position - last).cross(Vector3.UP).normalized()
				for w: float in [-1.35, 1.35]:
					var q := space.intersect_ray(PhysicsRayQueryParameters3D.create(hit.position + Vector3(0, 0.55, 0), hit.position + Vector3(0, 0.55, 0) + side * w, 1))
					if not q.is_empty() and absf(q.normal.y) < 0.5:
						tight += 1
						_say(shown, "tight", p, "%.2f m to the side, %s" % [q.position.distance_to(hit.position + Vector3(0, 0.55, 0)), "link" if chain[l] < 0 else "lane"])
			last = hit.position
	# How wide are the seams that rays fall through?
	var widest := 0.0
	for p in _seams:
		for way: Vector3 in [Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0.7, 0, 0.7), Vector3(0.7, 0, -0.7)]:
			var run := 0.0
			for t in range(-50, 51):
				var q := p + way * t * 0.02
				var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(q + Vector3(0, 1.4, 0), q - Vector3(0, 0.6, 0), 1))
				run = run + 0.02 if h.is_empty() else 0.0
				if t == 50 or not h.is_empty():
					continue
				widest = maxf(widest, run)
		if widest > 0.5:
			prints("  gap", p, widest)
			widest = 0.0
	print("SEAMS points=%d widest under half a metre=%.2f" % [_seams.size(), widest])
	print("ROADS lanes=%d points=%d holes=%d steps=%d walls=%d steep=%d tight=%d" % [start.size() - 1, pts.size(), holes, steps, walls, steep, tight])
	# The deck: follow the loop from the street to the roof.
	var path: Array = x.meta.deck.path
	var bad := 0
	var prev := Vector3.INF
	for a in path.size() - 1:
		var p0 := Vector3(path[a][0], path[a][1], path[a][2])
		var p1 := Vector3(path[a + 1][0], path[a + 1][1], path[a + 1][2])
		for t in 24:
			var p := p0.lerp(p1, t / 24.0)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.6, 0), p - Vector3(0, 1.6, 0), 1))
			if hit.is_empty():
				bad += 1
				prints("  deck hole", a, t, p)
				continue
			if prev != Vector3.INF:
				var w := space.intersect_ray(PhysicsRayQueryParameters3D.create(prev + Vector3(0, 0.8, 0), hit.position + Vector3(0, 0.8, 0), 1))
				if not w.is_empty():
					bad += 1
					prints("  deck wall", a, t, w.position, w.collider.get_parent().name)
			prev = hit.position
	print("DECK segments=%d problems=%d top=%.1f m above the street" % [path.size() - 1, bad, prev.y - path[0][1]])
	get_tree().quit()

func _body(faces: PackedVector3Array, at: Vector3) -> void:
	var s := ConcavePolygonShape3D.new()
	s.backface_collision = true
	s.set_faces(faces)
	var c := CollisionShape3D.new()
	c.shape = s
	var b := StaticBody3D.new()
	b.position = at
	b.add_child(c)
	add_child(b)

func _say(shown: Dictionary, k: String, p: Vector3, t: String) -> void:
	shown[k] += 1
	if shown[k] <= 40:
		prints("  " + k, p.snappedf(0.1), t)
