extends Node
## Headless checks of every road-sign data file and the lane matching.
## tools/run.sh cpu res://tests/roadsigns_check.tscn [-- --cities=miami,manhattan]
var fails := 0
func check(ok: bool, what: String) -> void:
	fails += 0 if ok else 1
	if not ok:
		print("  FAIL ", what)

func _ready() -> void:
	SignKit.prepare()
	var list := "manhattan,charlotte,miami,valley,dubai,tokyo,vegas,keys,pch"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--cities="):
			list = a.trim_prefix("--cities=")
	for c in list.split(","):
		_city(c)
	_base()
	print("ROADSIGNS ", "OK" if fails == 0 else "FAILED (%d)" % fails)
	get_tree().quit(1 if fails else 0)

func _base() -> void:
	var c := SignalControl.new()
	c.start = 10.0
	c.green = 40.0
	check(c.state(10.1) == RoadControl.GREEN and c.state(51.0) == RoadControl.AMBER and c.state(54.0) == RoadControl.RED and c.state(9.9) == RoadControl.RED, "sequence")
	c.blinks = true
	c.asleep = true
	check(c.kind == RoadControl.Kind.STOP, "side street stops while blinking")
	c.main_road = true
	c.asleep = true
	check(c.kind == RoadControl.Kind.SIGNAL and c.state(54.0) == RoadControl.GREEN, "main road runs while blinking")

func _city(name: String) -> void:
	var w := DriveWorld.new()
	add_child(w)
	var rc := RoadControls.new()
	w.add_child(rc)
	rc.load(name)
	rc.set_process(false)
	var junction := {}
	for k: Vector2i in rc._approach:
		for r: PackedFloat64Array in rc._approach[k]:
			junction.get_or_add(int(r[21]), []).append(r)
	# Crossing approaches never share green or amber.
	var clash := 0
	var pairs := 0
	var share := 0.0
	var lights := 0
	for id: int in junction:
		var cs := []
		for r: PackedFloat64Array in junction[id]:
			if r[19] > 0.5:
				continue
			var c := SignalControl.new()
			c.start = r[14]
			c.green = r[15]
			c.cycle = r[16]
			cs.append([c, r])
			share += r[15] / r[16] if int(r[20]) & 2 else 0.0
			lights += 1 if int(r[20]) & 2 else 0
		for i in cs.size():
			for j in i:
				var dot: float = absf(cs[i][1][3] * cs[j][1][3] + cs[i][1][4] * cs[j][1][4])
				if dot > cos(deg_to_rad(36.0)):
					continue
				pairs += 1
				for t in 146:
					if cs[i][0].state(t * 0.5) != RoadControl.RED and cs[j][0].state(t * 0.5) != RoadControl.RED:
						clash += 1
						break
	check(clash == 0, "%s: %d crossing pairs green together" % [name, clash])
	# Lanes of the built city, if there is one.
	var found := 0
	var ends := {}
	var baked := FileAccess.file_exists("res://data/%s/lanes.json" % name)
	var wrong := 0
	if baked:
		var L: Object = ResourceLoader.load("res://src/worlds/real_city/city_lanes.gd").new(ResourceLoader.load("res://src/worlds/real_city/city_pack.gd").new("res://data/%s/lanes" % name).read("lanes"))
		Game.origin_x = 0.0
		Game.origin_z = 0.0
		var lanes: Array[Lane] = []
		for i in L.width.size():
			if L.chain[i] >= 0:
				lanes.append(L._make(i, 0.0, 0.0))
		var t := Time.get_ticks_usec()
		for c: SignalControl in rc.get_controls(Vector3.ZERO, 1e6, lanes):
			found += 1
			ends[Vector3i(c.id, roundi(c.direction.x * 4.0), roundi(c.direction.z * 4.0))] = true
			var p := L.points[L.start[c.lane + 1] - 1] as Vector3
			if p.distance_to(c.position) > 0.01:
				wrong += 1
		print("  %s: %d lanes matched against data in %.0f ms" % [name, lanes.size(), (Time.get_ticks_usec() - t) / 1000.0])
		var all := 0
		var hit := 0
		for id: int in junction:
			for r: PackedFloat64Array in junction[id]:
				all += 1
				for a in 27:
					if ends.has(Vector3i(id, roundi(r[3] * 4.0) + a % 3 - 1, roundi(r[4] * 4.0) + (a / 3) % 3 - 1)):
						hit += 1
						break
		check(hit > all * 0.985, "%s: only %d of %d approaches found their lanes" % [name, hit, all])
		check(wrong == 0, "stop lines at lane ends")
	# Posts and signs: beside the traffic they face, and off the lanes.
	var side: float = rc.header.get("side", 1)
	var wrong_side := 0
	var posts := 0
	for id: int in junction:
		for r: PackedFloat64Array in junction[id]:
			if r[19] > 0.5:
				continue
			posts += 1
			var lat: float = (r[5] - r[0]) * -r[4] + (r[7] - r[2]) * r[3]
			if lat * side < 1.0:
				wrong_side += 1
	check(wrong_side <= posts * 0.02, "%s: %d of %d posts on the wrong side" % [name, wrong_side, posts])
	print("  %s: %d approaches, %d crossing pairs, main green %.0f%%, matched lanes %d, signs %d" % [name, posts, pairs, 100.0 * share / maxi(lights, 1), found, int(rc.header.signs)])
	w.free()
