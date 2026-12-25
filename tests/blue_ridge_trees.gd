extends Node
## Grows every forest cell the road passes through and measures each tree against the pavement.
## tools/run.sh cpu res://tests/blue_ridge_trees.tscn -- --part=0 --parts=12
func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var world: Node3D = load("res://src/worlds/blue_ridge/blue_ridge.gd").new()
	var d: RouteData = world.data
	d.open("res://data/routes/blue_ridge")
	world.kit = MountainKit.new()
	world.forest.kit = world.kit
	var n := int(args.get("parts", "12"))
	var a := d.count * int(args.get("part", "0")) / n
	var b := d.count * (int(args.get("part", "0")) + 1) / n
	var seen := {}
	var trees := 0
	var bad := 0
	var nearest := INF
	var i := a
	var t0 := Time.get_ticks_msec()
	while i < b and Time.get_ticks_msec() - t0 < 60000:
		var id := Vector2i(floori(d.x(i) / 64.0), floori(d.z(i) / 64.0))
		if not seen.has(id):
			seen[id] = true
			var g: MountainForest.Ground = world._ground_for(id)
			var t: PackedFloat32Array = world.forest._trees(g, id)
			for q in t.size() / 7:
				var x := id.x * 64.0 + t[q * 7]
				var z := id.y * 64.0 + t[q * 7 + 2]
				var j := d.nearest(x, z, i)
				var r := d.right(j)
				var u := (x - d.x(j)) * r.x + (z - d.z(j)) * r.z
				var gap := Vector2(x - d.x(j), z - d.z(j)).length() - d.half - (d.shoulder(j, 1 if u > 0.0 else -1) if not d.is_bridge(j) else 0.0)
				if d.flags[j] & 128:
					continue                 # trees stand on the hill above a tunnel
				trees += 1
				nearest = minf(nearest, gap)
				if gap < 0.8:
					bad += 1
					if bad < 6:
						print("  tree %.1f m from the pavement at mile %.2f" % [gap, world.milepost(j)])
		i += 5
	print("part %d: %.1f km, %d trees, closest %.1f m, TOO CLOSE %d%s" % [int(args.get("part", "0")), (i - a) * 0.003, trees, nearest, bad, "" if i >= b else " (stopped early)"])
	world.forest.free()
	world.root.free()
	world.free()
	get_tree().quit(1 if bad else 0)
