extends Node
## Round trip of the radio cache: length, level, timing and encode/decode cost.
const Radio := preload("res://src/audio/radio.gd")

func _ready() -> void:
	var n := 44100 * 20 + 123
	var x := PackedVector2Array()
	x.resize(n)
	for i in n:
		x[i] = Vector2(sin(i * 0.05) * 0.5, sin(i * 0.031) * 0.3)
	var t := Time.get_ticks_msec()
	Radio.save_section("user://t.qoa", x)
	var t1 := Time.get_ticks_msec()
	var y := Radio.load_section("user://t.qoa")
	var t2 := Time.get_ticks_msec()
	var bytes := FileAccess.get_file_as_bytes("user://t.qoa").size()
	DirAccess.remove_absolute("user://t.qoa")
	var best := 1e9
	var lag := 0
	for d in range(-8, 9):
		var e := 0.0
		for i in range(5000, 15000):
			e += (x[i] - y[i + d]).length_squared() if y.size() > i + d else 9.0
		if e < best:
			best = e
			lag = d
	var rms := sqrt(best / 10000.0)
	var ok := y.size() == n and lag == 0 and rms < 0.01
	print("size %d/%d lag %d error rms %.5f  %.1f KB/s  save %d ms load %d ms ends %s %s" % [y.size(), n, lag, rms, bytes / 20480.0, t1 - t, t2 - t1, x[n - 1], y[n - 1] if y.size() else Vector2.ZERO])
	print("AUDIO CACHE ", "OK" if ok else "FAILED")
	get_tree().quit(0 if ok else 1)
