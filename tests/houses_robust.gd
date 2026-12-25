extends Node
## Builds every real footprint at every lod and checks the result. cpu: res://tests/houses_robust.tscn -- [--region=valley] [--part=0/2]
const Data := preload("res://tests/houses_data.gd")

func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	HouseKit.prepare()
	var region: String = args.get("region", "valley")
	var d := Data.load_area(region, 34.15 if region == "valley" else 25.79, -118.46 if region == "valley" else -80.14, 1e6)
	var t0 := Time.get_ticks_msec()
	var infos := HouseSite.derive(d.buildings, d.roads, region, d.pools)
	print("derive ms ", Time.get_ticks_msec() - t0, " for ", d.buildings.size())
	var part: PackedStringArray = args.get("part", "0/1").split("/")
	var ids := range(int(part[0]), d.buildings.size(), int(part[1]))
	var res := []
	res.resize(ids.size())
	t0 = Time.get_ticks_msec()
	var g := WorkerThreadPool.add_group_task(func(j: int) -> void: res[j] = _check(d.buildings[ids[j]], infos[ids[j]]), ids.size())
	WorkerThreadPool.wait_for_group_task_completion(g)
	var ms := Time.get_ticks_msec() - t0
	var sum := {}
	var bad := {}
	var styles := {}
	for r: Dictionary in res:
		for k: String in r.bad:
			bad[k] = bad.get(k, 0) + 1
			if bad[k] <= 4:
				print("  ", k, " id=", r.id, " ", r.style, " ", r.bad[k])
		var s: Array = styles.get(r.style, [0, 0, 0, 0, 0, 0])
		s[0] += 1
		for k in 3:
			s[k + 1] += r.tris[k]
		s[4] += r.lot
		styles[r.style] = s
	print(region, " built ", res.size(), " x3 lods in ", ms, " ms. problems: ", bad)
	for k: String in styles:
		var s: Array = styles[k]
		print("  %-12s n=%-6d tris full %d shell %d block %d lot %d" % [k, s[0], s[1] / s[0], s[2] / s[0], s[3] / s[0], s[4] / s[0]])
	# Speed, one thread, quiet: every 40th home.
	var us := [0, 0, 0, 0, 0]
	var worst := 0
	var n := 0
	for j in range(0, ids.size(), maxi(1, ids.size() / 500)):
		var b: Dictionary = d.buildings[ids[j]]
		if absf(HouseRoof.area(b.poly)) < 62.0 or b.poly.size() > 40:
			continue
		var into := HouseBatch.new()
		var a0 := Time.get_ticks_usec()
		var p := HouseKit.plan(b.poly, b.height, infos[ids[j]], b.id)
		var a1 := Time.get_ticks_usec()
		HouseKit.emit(p, 0, into)
		var a2 := Time.get_ticks_usec()
		HouseKit.lot(p, 0, into)
		var a3 := Time.get_ticks_usec()
		HouseKit.emit(p, 1, into)
		var a4 := Time.get_ticks_usec()
		HouseKit.emit(p, 2, into)
		var a5 := Time.get_ticks_usec()
		us[0] += a1 - a0; us[1] += a2 - a1; us[2] += a3 - a2; us[3] += a4 - a3; us[4] += a5 - a4
		worst = maxi(worst, a2 - a0)
		n += 1
	print("us per house: plan %d full %d lot %d shell %d block %d; worst plan+full %d (n=%d)" % [us[0] / n, us[1] / n, us[2] / n, us[3] / n, us[4] / n, worst, n])
	get_tree().quit()

func _check(b: Dictionary, info: Dictionary) -> Dictionary:
	var out := {"id": b.id, "bad": {}, "tris": [0, 0, 0], "lot": 0, "style": "none"}
	var p := HouseKit.plan(b.poly, b.height, info, b.id)
	if p.is_empty():
		out.bad.empty_plan = HouseRoof.area(b.poly) if b.poly.size() > 2 else 0.0
		return out
	out.style = p.style
	for lod in 3:
		var h := HouseBatch.new()
		HouseKit.emit(p, lod, h)
		out.tris[lod] = h.triangles()
		var up := 0.0
		for k in HouseBatch.COUNT:
			var s := h.s[k]
			for v in s.v:
				if not v.is_finite() or absf(v.y) > 400.0:
					out.bad["wild_vertex_%d_%d" % [k, lod]] = v
					break
			var flip := 0
			var worst := 0.0
			for j in range(0, s.i.size(), 3):
				var a := s.v[s.i[j]]
				var c := (s.v[s.i[j + 2]] - a).cross(s.v[s.i[j + 1]] - a) # Outward for Godot's clockwise front.
				var ar := c.length()
				var nn := s.n[s.i[j]] + s.n[s.i[j + 1]] + s.n[s.i[j + 2]]
				if ar > 0.004 and c.dot(nn) < -0.02 * ar:
					flip += 1
					worst = maxf(worst, ar)
				if k == HouseBatch.ROOF and c.y > 0.0:
					up += c.y * 0.5
			if flip > 0 and worst > 0.05:
				out.bad["inverted_%d_%d" % [k, lod]] = [flip, worst]
		if up < p.area * 0.97:
			out.bad["roof_open_%d" % lod] = [up / p.area, b.poly.size(), p.r.form]
	var l := HouseBatch.new()
	HouseKit.lot(p, 0, l)
	out.lot = l.triangles()
	for k in HouseBatch.COUNT:
		for v in l.s[k].v:
			if not v.is_finite():
				out.bad.lot_vertex = k
	return out
