extends Node
## Compiles and builds every hand-made Miami mesh headless, printing triangle counts and times.
const D := preload("res://src/worlds/miami/dressing.gd")
func _ready() -> void:
	D.Look.warm()
	D.Letters.warm()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/miami/places.json"))
	var t0 := Time.get_ticks_msec()
	var per := [0, 0, 0]
	var n := [0, 0, 0]
	var i := 0
	for h: Dictionary in data.hotels:
		var k := D.Geo.new()
		D.Deco.new().build(k, h, 2.3, i if h.k == 2 else -1)
		if h.k == 2: i += 1
		n[int(h.k)] += 1
		for s: String in k.surfs: per[int(h.k)] += k.surfs[s].idx.size() / 3
	print("hotels %s tris %s in %d ms single-threaded" % [n, per, Time.get_ticks_msec() - t0])
	for v in 3:
		print("palm %d: %d / %d, yacht %d" % [v, tris(D.Props.palm(v, 0)), tris(D.Props.palm(v, 1)), tris(D.Props.yacht(v))])
	for v in D.Props.CARS: print("car %d: %d" % [v, tris(D.Props.car(v))])
	for v in D.Props.TOWERS: print("tower %d: %d" % [v, tris(D.Props.tower(v))])
	print("booth %d coral %d moped %d" % [tris(D.Props.booth()), tris(D.Props.coral()), tris(D.Props.moped())])
	get_tree().quit()
func tris(m: Mesh) -> int: return m.get_faces().size() / 3
