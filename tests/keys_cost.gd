extends Node
## Milliseconds to build roadside stops and Keys chunks on one thread. tools/run.sh cpu res://tests/keys_cost.tscn
func _ready() -> void:
	RoadsideKit.materials()
	for k in ["motel_l", "bait", "gas", "ice_cream", "giant", "motel_l", "bait"]:
		var line := "%-10s" % k
		for lod in 3:
			var t := Time.get_ticks_usec()
			var m := RoadsideKit.to_mesh(RoadsideKit.build(k, "keys", 77 + k.length() * 0, lod))
			line += " lod%d %6.1f ms %d tris" % [lod, (Time.get_ticks_usec() - t) / 1000.0, m.get_faces().size() / 3]
		print(line)
	var d := RouteData.new()
	d.open("res://data/routes/keys")
	var mats := RouteMaterials.make(d.meta)
	mats.build = mats.concrete
	var parts: RefCounted = load("res://src/worlds/keys/keys_parts.gd").new()
	parts.mats = mats
	parts.open(d, "res://data/routes/keys/keys.json")
	for c: int in [20, 60, 200, 360, 370, 395, 430, 600, 628, 629, 630]:
		var t := Time.get_ticks_usec()
		var p = parts.build(c)
		var ms := (Time.get_ticks_usec() - t) / 1000.0
		print("chunk %d %.1f ms, near %d far %d tris, names %d" % [c, ms, p.near.get_faces().size() / 3, p.far.get_faces().size() / 3, p.names.size()])
	get_tree().quit()
