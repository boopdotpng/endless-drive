extends Node
## How long the hand-made meshes take to appear, and the worst main-thread frame. tools/run.sh cpu res://tests/miami_load.tscn -- --mode=miami
func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	var main: Node = load("res://src/core/main.gd").new()
	add_child(main)
	var w: Node = Game.world
	print("world _ready %d ms" % (Time.get_ticks_msec() - t0))
	var drive := 0
	var worst := 0
	var last := Time.get_ticks_msec()
	while not w.dressing.ready_meshes and Time.get_ticks_msec() - t0 < 60000:
		await get_tree().process_frame
		worst = maxi(worst, Time.get_ticks_msec() - last)
		last = Time.get_ticks_msec()
		if drive == 0 and w.is_ready_to_drive(): drive = Time.get_ticks_msec() - t0
	print("drivable %d ms, all meshes %d ms, worst frame %d ms, dressing worst %d us, stats %s" % [drive, Time.get_ticks_msec() - t0, worst, w.dressing.worst_us, w.dressing.stats])
	get_tree().quit()
