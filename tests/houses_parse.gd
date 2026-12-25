extends SceneTree
func _init() -> void:
	for f in DirAccess.get_files_at("res://src/houses"):
		if f.ends_with(".gd"): load("res://src/houses/" + f)
	for f in ["houses_view", "houses_data"]: load("res://tests/%s.gd" % f)
	quit()
