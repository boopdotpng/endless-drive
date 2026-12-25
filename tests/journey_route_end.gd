extends Node
## Verifies:
## 1) Real route-end seamless portals with `every = 0` (Off!) for pch (north -> sf), keys (end -> miami), blue_ridge (end -> charlotte).
## 2) Re-targeting begin(to, true) cleanly during SEEK.
## 3) Turning away from a route-end portal cancels cleanly back to IDLE.
var main: Node

func _ready() -> void:
	var only := "all"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.get_slice("=", 1)
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	var j: Node = main.get_node("journey")
	j.every = 0
	j._verbose = true
	var bad := 0

	# --- Test 1: Re-target during SEEK ---
	if only in ["all", "retarget"]:
		main.start_mode("highway")
		await _wait_ready()
		main.get_node("autopilot").set_active(true)
		for i in 120: await get_tree().physics_frame
		var ok1: bool = j.begin("tokyo", true) and j.state == j.SEEK and j.dest == "tokyo"
		var ok2: bool = j.begin("dubai", true) and j.state == j.SEEK and j.dest == "dubai"
		print("RETARGET %s (ok1=%s ok2=%s state=%d dest=%s)" % ["OK" if ok1 and ok2 else "BAD", ok1, ok2, j.state, j.dest])
		if not (ok1 and ok2):
			bad += 1
		j.abort()

	# --- Test 2: Route-end automatic portals with every = 0 ---
	var cases := [
		["pch", 320, -1, "sf"],
		["keys", 60250, 1, "miami"],
		["blue_ridge", 251220, 1, "charlotte"],
	]
	for c: Array in cases:
		var from: String = c[0]
		if only != "all" and only != from:
			continue
		var st: int = c[1]
		var dir: int = c[2]
		var expect: String = c[3]
		j.every = 0
		main.get_node("autopilot").set_active(false)
		main.start_mode(from)
		await _wait_ready()
		var rw := Game.world as RouteWorld
		rw.teleport(st, dir)
		await _wait_ready()
		main.get_node("autopilot").set_active(true)
		var ticks := 0
		var triggered := false
		while ticks < 120 * 160:
			await get_tree().physics_frame
			ticks += 1
			if j.state != j.IDLE:
				triggered = true
			if triggered and j.state == j.IDLE:
				break
		for i in 60: await get_tree().physics_frame
		var ok: bool = triggered and j.state == j.IDLE and Game.mode == expect
		print("ROUTE_END %s %s(st=%d dir=%d)->%s (got %s, %.1fs)" % ["OK" if ok else "BAD", from, st, dir, expect, Game.mode, ticks / 120.0])
		if not ok:
			bad += 1

	# --- Test 3: Route-end turn-around cancellation ---
	if only in ["all", "turnback"]:
		j.every = 0
		main.get_node("autopilot").set_active(false)
		main.start_mode("pch")
		await _wait_ready()
		var rw2 := Game.world as RouteWorld
		rw2.teleport(300, -1)
		await _wait_ready()
		for i in 10: await get_tree().physics_frame
		var saw_portal: bool = j.state in [j.SEEK, j.APPROACH] and j._from_route_end
		# Turn car around to face away from the north end.
		Game.car.place(rw2.pose(300, 1))
		for i in 300: await get_tree().physics_frame
		var turned_ok: bool = saw_portal and j.state == j.IDLE
		print("TURN_BACK %s (saw_portal=%s end_state=%d)" % ["OK" if turned_ok else "BAD", saw_portal, j.state])
		if not turned_ok:
			bad += 1

	print("ROUTE_END_SUITE %s" % ("OK" if bad == 0 else "%d BAD" % bad))
	get_tree().quit(bad)

func _wait_ready() -> void:
	var t0 := Time.get_ticks_msec()
	while (not main.released or Game.car.freeze) and Time.get_ticks_msec() - t0 < 30000:
		await get_tree().process_frame
	for i in 20:
		await get_tree().physics_frame
