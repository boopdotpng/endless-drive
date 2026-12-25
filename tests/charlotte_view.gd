extends Node3D
## Looks at Charlotte's own geometry without the city runtime.
## tools/run.sh gpu res://tests/charlotte_view.tscn -- --cam=x,y,z --look=x,y,z --time=22 --fov=60 --shot=/tmp/x.png
func _ready() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args():
		var kv := s.trim_prefix("--").split("=")
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	Game.time_of_day = float(a.get("time", "22"))
	Game.day_length_min = 0.0
	Game.wetness = float(a.get("wet", "0.4"))
	var cam := Camera3D.new()
	cam.far = 12000.0
	cam.fov = float(a.get("fov", "60"))
	add_child(cam)
	cam.look_at_from_position(_vec(a.get("cam", "-900,90,1100")), _vec(a.get("look", "-100,110,100")))
	cam.make_current()
	if ResourceLoader.exists("res://src/atmosphere/atmosphere.gd"):
		add_child(load("res://src/atmosphere/atmosphere.gd").new())
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	ground.mesh.size = Vector2(6112, 6112)
	ground.position.y = 36.0
	ground.material_override = CityMaterials.terrain()
	add_child(ground)
	var x := CharlotteExtras.new()
	add_child(x)
	var t0 := Time.get_ticks_msec()
	while not x.ready_to_drive:
		await get_tree().process_frame
	print("extras ready in %d ms" % (Time.get_ticks_msec() - t0))
	for i in 40:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	if a.has("shot"):
		get_viewport().get_texture().get_image().save_png(a.shot)
	print("draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " tris ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	get_tree().quit()

func _vec(s: String) -> Vector3:
	var p := s.split_floats(",")
	return Vector3(p[0], p[1], p[2])
