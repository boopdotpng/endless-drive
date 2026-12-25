extends Node
## Lets the autopilot loose at several places and reports where the ride is rough. --mode=charlotte --places=a,b --secs=40
func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	while not main.released:
		await get_tree().process_frame
	var car := Game.car
	Game.car_reset.connect(func() -> void: print("  reset near ", _map()))
	for place: String in str(args.places).split(","):
		Game.world.go(place)
		for i in 60:
			await get_tree().process_frame
		var ap: Node = main.get_node("autopilot")
		ap.set_active(false)
		ap.set_active(true)
		var dist := 0.0
		var top := 0.0
		var air := 0
		var vy := 0.0
		var shown := 0
		var n := int(float(args.get("secs", "40")) * 120.0)
		for i in n:
			await get_tree().physics_frame
			var v := car.linear_velocity
			dist += v.length() / 120.0
			top = maxf(top, v.length())
			if i > 120 and absf(v.y - vy) > 0.6 and shown < 8:
				shown += 1
				print("  jolt %.2f at %s, %.0f km/h" % [v.y - vy, _map(), v.length() * 3.6])
			air += 0 if car.wheel_contact.has(true) else 1
			vy = v.y
		print("WATCH %s drove %.0f m, top %.0f km/h, airborne %.1f%%, ends at %s" % [place, dist, top * 3.6, 100.0 * air / n, _map()])
	get_tree().quit()

func _map() -> Vector3:
	return (Game.car.global_position + Vector3(Game.origin_x, 0, Game.origin_z)).snappedf(0.1)
