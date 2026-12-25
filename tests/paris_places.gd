extends Node
## Verifies every named place in data/paris/meta.json snaps cleanly onto a drivable lane.
func _ready() -> void:
	var w: Node3D = load("res://src/worlds/paris/paris.gd").new()
	add_child(w)
	Game.world = w
	await get_tree().process_frame
	for p: String in w.meta.places:
		var at: Dictionary = w.place_lane(p)
		var d := Vector2(at.pos.x - w.meta.places[p][0], at.pos.z - w.meta.places[p][1]).length()
		print("PLACE %-15s lane=%d pos=(%.0f, %.1f, %.0f) gy=%.1f snap_dist=%.1fm" % [p, at.id, at.pos.x, at.pos.y, at.pos.z, w.ground_y(at.pos.x, at.pos.z), d])
	get_tree().quit()
