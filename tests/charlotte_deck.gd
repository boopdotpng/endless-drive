extends Node
## Drives the real car from the street up the parking deck to its roof. tools/run.sh cpu res://tests/charlotte_deck.tscn -- --mode=charlotte --place=deck
func _ready() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	var world: Node = Game.world
	while not (main.released and world.extras.ready_to_drive):
		await get_tree().process_frame
	var car := Game.car
	car.control_enabled = false
	car.freeze = false
	var path: Array[Vector3] = []
	for p: Array in world.extras.meta.deck.path:
		path.append(Vector3(p[0] - Game.origin_x, p[1], p[2] - Game.origin_z))
	var d := (path[1] - path[0]) * Vector3(1, 0, 1)
	car.place(Transform3D(Basis.looking_at(d.normalized()), path[0] + Vector3(0, 0.8, 0)))
	var i := 1
	var steps := 0
	var air := 0
	while i < path.size() and steps < 120 * 130:
		await get_tree().physics_frame
		steps += 1
		var to := (path[i] - car.global_position) * Vector3(1, 0, 1)
		if to.length() < 5.0:
			i += 1
			continue
		var a := (-car.global_basis.z * Vector3(1, 0, 1)).signed_angle_to(to, Vector3.UP)
		car.steer = clampf(-a * 1.8, -1.0, 1.0)
		var want := 11.0 if absf(a) < 0.12 and to.length() > 16.0 else (6.0 if absf(a) < 0.35 else 3.2)
		car.throttle = clampf((want - car.speed) * 0.35, 0.0, 0.6)
		car.brake = clampf((car.speed - want - 1.0) * 0.3, 0.0, 0.6)
		air += 0 if car.wheel_contact.has(true) else 1
	print("DECK reached point %d of %d in %.0f s, %.1f m above the street, airborne %.1f%%" % [i, path.size(), steps / 120.0, car.global_position.y - path[0].y, 100.0 * air / steps])
	if i < path.size():
		print("  stuck at map ", car.global_position + Vector3(Game.origin_x, 0, Game.origin_z), " heading for ", path[i] + Vector3(Game.origin_x, 0, Game.origin_z))
	get_tree().quit()
