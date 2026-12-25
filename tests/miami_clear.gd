extends Node
## No parked car, palm, booth, wall or hotel porch may stand in a lane. A car is 1.95 m wide; lanes keep 1.1 m each side of centre free.
## tools/run.sh cpu res://tests/miami_clear.tscn
const Pack := preload("res://src/worlds/real_city/city_pack.gd")
const Lanes := preload("res://src/worlds/real_city/city_lanes.gd")
const FREE := 1.1
func _ready() -> void:
	var lanes := Lanes.new(Pack.new("res://data/miami/lanes").read("lanes"))
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/miami/places.json"))
	var obs := []                 # [centre, axis u, half u, half v, kind]
	for c: Array in d.cars: obs.append([Vector2(c[0], c[1]), Vector2(-sin(c[2]), -cos(c[2])), 2.3, 0.9, "car"])
	for p: Array in d.palms: obs.append([Vector2(p[0], p[1]), Vector2.RIGHT, 0.21, 0.21, "palm"])
	for p: Array in d.booths: obs.append([Vector2(p[0], p[1]), Vector2.RIGHT, 0.45, 0.45, "booth"])
	for p: Array in d.wall: obs.append([Vector2(p[0], p[1]), Vector2(-sin(p[2]), -cos(p[2])), 2.0, 0.27, "wall"])
	for h: Dictionary in d.hotels:
		var n := Vector2(h.n[0], h.n[1])
		var out := 0.25 + (clampf(h.gap - 2.3, 1.6, 4.4) + 0.4 if h.k == 2 else 0.0)
		obs.append([Vector2(h.o[0], h.o[1]) + n * (out * 0.5 - 0.7), n, out * 0.5 + 0.7, h.w * 0.5, "hotel"])
	var bad := {}
	var tested := 0
	# Lane centres every half metre, hashed on a 4 m grid.
	var grid := {}
	for id in lanes.width.size():
		for i in range(lanes.start[id], lanes.start[id + 1] - 1):
			var a := lanes.points[i]
			var b := lanes.points[i + 1]
			if absf(a.y - 2.2) > 1.5: continue
			var n := maxi(1, int(a.distance_to(b) / 0.5))
			for s in n:
				var q := Vector2(lerpf(a.x, b.x, float(s) / n), lerpf(a.z, b.z, float(s) / n))
				var c := Vector2i((q / 4.0).floor())
				if not grid.has(c): grid[c] = PackedVector2Array()
				grid[c].append(q)
	for o: Array in obs:
		var reach: float = maxf(o[2], o[3]) + 1.5
		var hit := false
		for cx in range(floori((o[0].x - reach) / 4.0), floori((o[0].x + reach) / 4.0) + 1):
			for cz in range(floori((o[0].y - reach) / 4.0), floori((o[0].y + reach) / 4.0) + 1):
				if hit: break
				for w: Vector2 in grid.get(Vector2i(cx, cz), PackedVector2Array()):
					var q: Vector2 = w - o[0]
					var u := maxf(absf(q.dot(o[1])) - o[2], 0.0)
					var v := maxf(absf(q.dot(Vector2(-o[1].y, o[1].x))) - o[3], 0.0)
					if u * u + v * v < FREE * FREE:
						hit = true
						break
		tested += 1
		if hit:
			if not bad.has(o[4]): bad[o[4]] = []
			bad[o[4]].append(o[0].round())
	for k: String in bad: print("%s in a lane: %d, e.g. %s" % [k, bad[k].size(), bad[k].slice(0, 8)])
	print("MIAMI CLEAR %s: %d obstacles checked" % ["OK" if bad.is_empty() else "FAILED", tested])
	get_tree().quit(0 if bad.is_empty() else 1)
