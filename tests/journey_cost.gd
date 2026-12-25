extends Node
## What each world costs on the main thread to make and to drop. -- --only=a,b
func _ready() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	var list: Array = main.MODES.keys()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="): list = Array(a.trim_prefix("--only=").split(","))
	for m: String in list:
		if not ResourceLoader.exists(main.MODES[m]): continue
		for round in 1:
			var t0 := Time.get_ticks_usec()
			var s: GDScript = load(main.MODES[m])
			var t1 := Time.get_ticks_usec()
			var w: Node = s.new()
			var t2 := Time.get_ticks_usec()
			Game.world.queue_free()
			Game.world = null
			await get_tree().process_frame
			await get_tree().process_frame
			var t3 := Time.get_ticks_usec()
			Game.world = w
			Game.mode = m
			main.released = false
			Game.car.freeze = true
			main.add_child(w)
			var t4 := Time.get_ticks_usec()
			w.add_signs(m)
			var t5 := Time.get_ticks_usec()
			Game.car.place(w.get_spawn())
			Game.mode_changed.emit(m)
			var worst := 0
			var ready := 0.0
			var last := Time.get_ticks_usec()
			var start := last
			for i in 100000:
				await get_tree().process_frame
				var n := Time.get_ticks_usec()
				if i > 1: worst = maxi(worst, n - last)
				last = n
				if ready == 0.0 and w.is_ready_to_drive(): ready = (n - start) / 1e6
				if n - start > 3000000 and ready > 0.0 or n - start > 20000000: break
			var nodes := 0
			var st: Array = [w]
			while not st.is_empty():
				var q: Node = st.pop_back()
				nodes += 1
				st.append_array(q.get_children())
			var lanes: Array = w.get_lanes(Game.car.global_position, 900.0)
			var t6 := Time.get_ticks_usec()
			w.process_mode = Node.PROCESS_MODE_DISABLED
			var t7 := Time.get_ticks_usec()
			print("COST %s #%d load=%.0f new=%.0f ready=%.0f signs=%.0f ms, ground after %.1f s, worst frame %.0f ms, nodes=%d lanes900=%d disable=%.1f mem=%.0fMB sc=%s hour=%.1f" % [m, round, (t1 - t0) / 1e3, (t2 - t1) / 1e3, (t4 - t3) / 1e3, (t5 - t4) / 1e3, ready, worst / 1e3, nodes, lanes.size(), (t7 - t6) / 1e3, OS.get_static_memory_usage() / 1e6, str(w.get_spawn()), Game.time_of_day])
			w.process_mode = Node.PROCESS_MODE_INHERIT
	get_tree().quit()
