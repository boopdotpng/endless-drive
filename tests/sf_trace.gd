extends Node
## Follows the autopilot in San Francisco and prints where it leaves the road. -- --mode=sf [--place=NAME]
func _ready() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	while not main.released:
		await get_tree().process_frame
	main.get_node("autopilot").set_active(true)
	Game.car_reset.connect(func() -> void: print("RESET"))
	for i in 3000:
		await get_tree().physics_frame
		if i % 60 == 0:
			var c := Game.car
			var p := c.global_position
			var x := p.x + Game.origin_x
			var z := p.z + Game.origin_z
			var at: Dictionary = Game.world.lanes.nearest(x, p.y, z)
			print("%5.1f s  map %.0f %.0f  y %.2f ground %.2f lane %.2f off %.1f  v %.1f up %.2f wheels %d" % [i / 120.0, x, z, p.y, Game.world.ground_y(x, z), at.pos.y if at else -99.0, Vector2(at.pos.x - x, at.pos.z - z).length() if at else -1.0, c.linear_velocity.length(), c.global_basis.y.y, c.wheel_contact.count(true)])
	get_tree().quit()
