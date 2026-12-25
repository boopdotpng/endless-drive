extends Node3D
## Casts rays down both lanes of the whole Overseas Highway against the real collision: road, turning circles, terrain, barriers.
## Fails on holes, on steps over 2 cm in half a metre, and on anything standing in a lane. Use tests/keys_holes.sh.
const Parts := preload("res://src/worlds/keys/keys_parts.gd")
const GAP := 0.5

func _ready() -> void:
	var part := 0
	var of := 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="):
			part = int(a.get_slice("=", 1).get_slice("/", 0))
			of = int(a.get_slice("/", 1))
	var d := RouteData.new()
	d.open("res://data/routes/keys")
	var mats := RouteMaterials.make(d.meta)
	mats.build = mats.concrete
	var parts := Parts.new()
	parts.mats = mats
	parts.open(d, "res://data/routes/keys/keys.json")
	var total := RouteRoad.chunk_count(d)
	var c0 := part * total / of
	var c1 := (part + 1) * total / of
	var space := get_world_3d().direct_space_state
	var rays := 0
	var bad := 0
	var worst := 0.0
	var live := {}
	for c in range(c0, c1):
		var mid := mini(c * RouteRoad.LEN + RouteRoad.LEN / 2, d.count - 1)
		var ox := roundi(d.x(mid) / 128.0) * 128
		var oz := roundi(d.z(mid) / 128.0) * 128
		for q in range(maxi(c - 1, 0), mini(c + 2, total)):
			if not live.has(q):
				live[q] = _solid(d, parts, mats, q)
		var tiles := {}
		for i in range(c * RouteRoad.LEN, mini(c * RouteRoad.LEN + RouteRoad.LEN, d.count - 1) + 1, 4):
			for s: float in [-14.0, 0.0, 14.0]:
				var r := d.right(i)
				tiles[RouteData.key(0, floori((d.x(i) + r.x * s) / 128.0), floori((d.z(i) + r.z * s) / 128.0))] = true
		for k: int in tiles:
			if not live.has(k) and d.tiles.has(k) and d.tiles[k][1] > 0:
				live[k] = _terrain(d, k)
		for q: int in live.keys():
			if q < 1 << 20 and q < c - 1 or q > 1 << 20 and not tiles.has(q):
				if live[q]:
					live[q].queue_free()
				live.erase(q)
		for q: int in live:
			if live[q]:
				var at: Vector3 = live[q].get_meta("at")
				live[q].position = at - Vector3(ox, 0, oz)
		await get_tree().physics_frame
		await get_tree().physics_frame
		var i0 := c * RouteRoad.LEN
		var n := int((mini(RouteRoad.LEN, d.count - 1 - i0) + 2) * d.step / GAP)
		for lane: float in [-1.0, 1.0]:
			for off: float in [-0.85, 0.85]:              # wheel tracks
				var last := NAN
				var slope := NAN
				for g in n:
					var s := i0 + g * GAP / d.step
					if s > d.count - 1.01:
						break
					var j := int(s)
					var f := s - j
					var x := lane * d.lane_x + off
					var p := (d.rel(j, ox, oz) + d.right(j) * x).lerp(d.rel(j + 1, ox, oz) + d.right(j + 1) * x, f)
					var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 3.5, p - Vector3.UP * 2.0))
					rays += 1
					var why := ""
					if hit.is_empty():
						why = "hole"
					else:
						var y: float = hit.position.y
						if absf(y - p.y) > 0.03:
							why = "off the road surface by %.3f" % (y - p.y)
						elif not is_nan(last):
							var step := absf(y - last - (slope if not is_nan(slope) else y - last))
							worst = maxf(worst, step)
							if step > 0.02:
								why = "step %.3f" % step
							slope = y - last
						last = y
					if why != "":
						bad += 1
						if bad < 6:
							print("  station %.1f MM %.2f lane %d: %s" % [s, parts.mile0 - s * d.step / 1609.344, lane, why])
	print("%s part %d: chunks %d..%d, %d rays, %d bad, worst step %.1f mm" % ["OK  " if bad == 0 else "FAIL", part, c0, c1 - 1, rays, bad, worst * 1000.0])
	get_tree().quit(0 if bad == 0 else 1)

func _body(faces: PackedVector3Array, at: Vector3) -> StaticBody3D:
	if faces.is_empty():
		return null
	var s := ConcavePolygonShape3D.new()
	s.backface_collision = true
	s.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.shape = s
	var b := StaticBody3D.new()
	b.add_child(cs)
	b.set_meta("at", at)
	add_child(b)
	return b

func _solid(d: RouteData, parts: Parts, mats: Dictionary, c: int) -> StaticBody3D:
	var k := RouteRoad.build(d, c, mats)
	var f := k.faces
	var p := parts.build(c)
	if p.has_meta("k"):
		f.append_array(p.get_meta("k").faces)
		p.remove_meta("k")
	return _body(f, Vector3(k.ox, 0, k.oz))

func _terrain(d: RouteData, key: int) -> StaticBody3D:
	var t := RouteTerrain.Tile.new()
	t.key = key
	t.ix = ((key >> 20) & 0xfffff) - RouteData.TILE_BIAS
	t.iz = (key & 0xfffff) - RouteData.TILE_BIAS
	RouteTerrain.decode(d, t)
	var f := PackedVector3Array()
	for j in 4:
		for i in 4:
			f.append_array(RouteTerrain.faces(t, i, j))
	return _body(f, Vector3(t.ix * 128.0, 0, t.iz * 128.0))
