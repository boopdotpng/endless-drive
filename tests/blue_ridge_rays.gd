extends Node
## Ray-casts the drivable surface at both lanes and both edges, for real chunks and terrain built by the runtime code.
## tools/run.sh cpu res://tests/blue_ridge_rays.tscn -- --part=0 --parts=8   (run parts in parallel)
## Fails on holes, steps, ground poking through the road, or anything blocking the way (tunnel mouths, walls, deck edges).
var fails := 0
var worst_step := 0.0

func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	CityMaterials.ensure_globals()
	var d := RouteData.new()
	d.open("res://data/routes/blue_ridge")
	var m := StandardMaterial3D.new()
	var mats := {"road": m, "gravel": m, "concrete": StandardMaterial3D.new(), "glow": StandardMaterial3D.new(), "stone": m, "tunnel_road": m, "terrain": m, "water": m}
	var parts := int(args.get("parts", "8"))
	var part := int(args.get("part", "0"))
	var chunks := RouteRoad.chunk_count(d)
	var world: Node3D = load("res://src/worlds/blue_ridge/blue_ridge.gd").new()   # for its tunnel-mouth filter only
	world.data = d
	for t: Dictionary in d.meta.tunnels if not args.has("control") else []:   # --control must fail: hillsides across the mouths
		world._portals.append([int(t.a), 1.0])
		world._portals.append([int(t.b), -1.0])
	var space := get_viewport().world_3d.space
	var c0 := chunks * part / parts
	var c1 := chunks * (part + 1) / parts
	var rays := 0
	var t0 := Time.get_ticks_msec()
	var tunnels := 0
	for c in range(c0, c1):
		if args.has("only") and not String(args.only).split(",").has(str(c)):
			continue
		var k := RouteRoad.build(d, c, mats)
		ParkwayParts.dress(d, k, mats)
		var bodies: Array[RID] = []
		bodies.append(_body(space, k.faces, Vector3.ZERO))
		# Neighbour chunk for the joint, and the terrain pieces under this one.
		var a := c * RouteRoad.LEN
		var b := mini(a + RouteRoad.LEN, d.count - 1)
		var seen := {}
		world.station = (a + b) / 2
		for i in range(a, b + 1, 4):
			for off: float in [-14.0, 0.0, 14.0]:
				var r := d.right(i)
				var mx := d.x(i) + r.x * off
				var mz := d.z(i) + r.z * off
				var key := Vector2i(floori(mx / 32.0), floori(mz / 32.0))
				if seen.has(key):
					continue
				seen[key] = true
		var tiles := {}
		for key: Vector2i in seen:
			var tk := RouteData.key(0, floori(key.x / 4.0), floori(key.y / 4.0))
			if not d.tiles.has(tk):
				continue
			if not tiles.has(tk):
				var t := RouteTerrain.Tile.new()
				t.key = tk
				t.ix = floori(key.x / 4.0)
				t.iz = floori(key.y / 4.0)
				RouteTerrain.decode(d, t)
				tiles[tk] = t
			var tt: RouteTerrain.Tile = tiles[tk]
			var at := Vector3(tt.ix * 128.0, 0, tt.iz * 128.0)
			var f: PackedVector3Array = world.open_mouths(RouteTerrain.faces(tt, posmod(key.x, 4), posmod(key.y, 4)), at)
			if not f.is_empty():
				bodies.append(_body(space, f, at - Vector3(k.ox, 0, k.oz)))
		await get_tree().physics_frame
		await get_tree().physics_frame
		var st := get_viewport().world_3d.direct_space_state
		var last := {}
		for i in range(a, b):
			var p := d.rel(i, k.ox, k.oz)
			var q := d.rel(i + 1, k.ox, k.oz)
			var r := d.right(i)
			var r1 := d.right(i + 1)
			for x: float in [-3.45, -1.65, 1.65, 3.45]:
				var g := p + r * x
				var h := st.intersect_ray(PhysicsRayQueryParameters3D.create(g + Vector3.UP * 3.0, g - Vector3.UP * 4.0))
				rays += 1
				if h.is_empty():
					_fail(d, i, x, "hole")
					last.erase(x)
					continue
				var e: float = h.position.y - g.y
				if absf(e) > 0.06:
					_fail(d, i, x, "surface %+.2f m from the road" % e)
				if last.has(x):
					var step: float = absf(e - last[x])
					worst_step = maxf(worst_step, step)
				last[x] = e
				# Anything in the way at bumper and roof height?
				for y: float in [0.45, 1.5, 3.6]:
					var o := p + r * x * 0.93 + Vector3.UP * y
					var w := q + r1 * x * 0.93 + Vector3.UP * y
					var hit := st.intersect_ray(PhysicsRayQueryParameters3D.create(o, w))
					rays += 1
					if not hit.is_empty():
						_fail(d, i, x, "blocked at height %.1f" % y)
		for t: Dictionary in d.meta.tunnels:   # inside a bore there must be a roof and two walls
			var i := (int(t.a) + int(t.b)) / 2
			if i >= a and i < b:
				tunnels += 1
				var p := d.rel(i, k.ox, k.oz) + Vector3.UP * 1.5
				for v: Vector3 in [Vector3.UP * 6.0, d.right(i) * 6.0, -d.right(i) * 6.0]:
					if st.intersect_ray(PhysicsRayQueryParameters3D.create(p, p + v)).is_empty():
						_fail(d, i, 0, "tunnel %s is open towards %s" % [t.name, v])
		for body in bodies:
			var shape := PhysicsServer3D.body_get_shape(body, 0)
			PhysicsServer3D.free_rid(body)
			PhysicsServer3D.free_rid(shape)
		if Time.get_ticks_msec() - t0 > 62000:
			print("part %d stopped early at chunk %d of %d..%d" % [part, c, c0, c1])
			c1 = c
			break
	print("part %d/%d: chunks %d..%d, %.1f km, %d rays, %d tunnels, worst step %.3f m, FAILURES %d, %d ms" % [part, parts, c0, c1, (c1 - c0) * RouteRoad.LEN * 0.003, rays, tunnels, worst_step, fails, Time.get_ticks_msec() - t0])
	world.free()
	get_tree().quit(1 if fails else 0)

func _fail(d: RouteData, i: int, x: float, what: String) -> void:
	fails += 1
	if fails <= 25:
		print("  FAIL station %d (chunk %d) x %+.2f flags %d: %s" % [i, i / RouteRoad.LEN, x, d.flags[i], what])

func _body(space: RID, faces: PackedVector3Array, at: Vector3) -> RID:
	var s := PhysicsServer3D.concave_polygon_shape_create()
	PhysicsServer3D.shape_set_data(s, {"faces": faces, "backface_collision": true})
	var b := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(b, PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_add_shape(b, s)
	PhysicsServer3D.body_set_state(b, PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(Basis.IDENTITY, at))
	PhysicsServer3D.body_set_space(b, space)
	return b
