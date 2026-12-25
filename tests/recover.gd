extends Node
## Leave the road, press reset: the car must be back on a lane near where it left. -- --mode=NAME
func _ready() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	while not main.released: await get_tree().process_frame
	main.get_node("autopilot").set_active(true)
	for i in 1500: await get_tree().physics_frame
	main.get_node("autopilot").set_active(false)
	var car := Game.car
	var left := car.global_position
	car.place(Transform3D(car.global_basis.rotated(Vector3.UP, 0.9), left + car.global_basis.x * 30.0 + Vector3.UP * 6.0))
	for i in 90: await get_tree().physics_frame
	main.reset_car()
	var back := car.global_position
	var lane := 99.0
	for l in Game.world.get_lanes(back, 40.0):
		for j in l.points.size() - 1:
			lane = minf(lane, Geometry3D.get_closest_point_to_segment(back, l.points[j], l.points[j + 1]).distance_to(back))
	for i in 240: await get_tree().physics_frame
	var ok := back.distance_to(left) < 40.0 and lane < 1.0 and car.wheel_contact.has(true) and car.global_basis.y.y > 0.9
	print("RECOVER %s %s: %.0f m from where it left, %.1f m from a lane centre" % [Game.mode, "OK" if ok else "FAILED", back.distance_to(left), lane])
	get_tree().quit()
