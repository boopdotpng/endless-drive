extends Node
## tools/run.sh cpu res://tests/landmarks_vegas_count.tscn : builds everything on worker threads, prints triangles and times.
func _ready() -> void:
	var ids: Array = VegasLandmarks.STRIP.keys() + VegasLandmarks.parts()
	var rows := []
	rows.resize(ids.size())
	var t0 := Time.get_ticks_msec()
	var g := WorkerThreadPool.add_group_task(func(i: int) -> void:
		var n := []
		var bad := ""
		var t := Time.get_ticks_msec()
		for l in 3:
			var a := VegasLandmarks.build(ids[i], l)
			n.append(VegasLandmarks.triangles(a))
			for s: String in a:
				for v: Vector3 in a[s][Mesh.ARRAY_VERTEX]:
					if not v.is_finite():
						bad = "NONFINITE " + s
						break
			if l == 0:
				n.append(Time.get_ticks_msec() - t)
		rows[i] = "%-18s lod0 %6d (%4d ms)  lod1 %6d  lod2 %5d  surfaces %d  walls %d  lamps %d %s" % [ids[i], n[0], n[1], n[2], n[3], VegasLandmarks.build(ids[i], 0).size(), VegasLandmarks.collision(ids[i]).size() / 3, VegasLandmarks.lamps(ids[i]).size(), bad], ids.size())
	WorkerThreadPool.wait_for_group_task_completion(g)
	for r: String in rows:
		print(r)
	print("ALL ", Time.get_ticks_msec() - t0, " ms; suppressed ", VegasLandmarks.suppressed_osm().size(), " placements ", VegasLandmarks.placements().size())
	get_tree().quit()
