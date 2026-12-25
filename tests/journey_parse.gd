extends Node
## Do the journey scripts compile?
func _ready() -> void:
	for f in ["road_ahead", "passage_kit", "passage", "stage", "place_title", "journey"]:
		var s: GDScript = load("res://src/journey/%s.gd" % f)
		print("PARSE %s %s" % [f, s != null and s.can_instantiate()])
	get_tree().quit()
