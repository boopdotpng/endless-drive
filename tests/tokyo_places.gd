extends Node
## Prints where every --place= of Tokyo puts the car. tools/run.sh cpu res://tests/tokyo_places.tscn -- --mode=lot
func _ready() -> void:
	var w: Node3D = load("res://src/worlds/tokyo/tokyo.gd").new()
	add_child(w)
	Game.world = w
	await get_tree().process_frame
	for p: String in w.meta.places:
		var at: Dictionary = w.place_lane(p)
		print("PLACE %-17s lane %d at (%.0f, %.1f, %.0f) ground %.1f, %.0f m from the name, lane speed %.0f" % [p, at.id, at.pos.x, at.pos.y, at.pos.z, w.ground_y(at.pos.x, at.pos.z), Vector2(at.pos.x - w.meta.places[p][0], at.pos.z - w.meta.places[p][1]).length(), w.lanes.speed[at.id]])
	get_tree().quit()
