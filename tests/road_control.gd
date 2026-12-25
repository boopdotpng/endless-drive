extends SceneTree
## Two crossing approaches must never both be green or amber.
func _initialize() -> void:
	var bad := 0
	var greens := 0
	for id in [0, 5, 1234, -7]:
		var a: Variant = load("res://src/core/road_control.gd").new()
		var b: Variant = load("res://src/core/road_control.gd").new()
		a.id = id
		b.id = id
		b.phase = 1
		for i in 4000:
			var t := i * 0.05
			greens += 1 if a.state(t) == 0 else 0
			bad += 1 if a.state(t) != 2 and b.state(t) != 2 else 0
	print("CONTROL ", "OK" if bad == 0 and greens > 4000 else "FAILED", " conflicts=", bad)
	quit(bad)
