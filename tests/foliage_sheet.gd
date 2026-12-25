extends Node3D
## Contact sheet of the plant kit under the game's own sky.
## tools/run.sh gpu res://tests/foliage_sheet.tscn -- --time=16 --shot=/abs/x.png --names=plane,maple [--season=1] [--dist=0] [--lod=chain|far]
func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	Game.time_of_day = float(args.get("time", "16"))
	Game.day_length_min = 0.0
	Game.wetness = 0.0
	Plants.prepare()
	Plants.set_season(float(args.get("season", "0")))
	var air: Node = load("res://src/atmosphere/atmosphere.gd").new()
	add_child(air)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(3000, 3000)
	ground.mesh = pm
	var g := StandardMaterial3D.new()
	g.albedo_color = Color(0.24, 0.27, 0.13)
	ground.material_override = g
	add_child(ground)
	var names: PackedStringArray = args.names.split(",") if args.has("names") else PackedStringArray(Plants.SPECIES.keys())
	var x := 0.0
	var tall := 0.0
	var tris := ""
	for name in names:
		tall = maxf(tall, Plants.height(name))
	for name in names:
		var p: Dictionary = Plants.SPECIES[name]
		var b := PlantBuild.mesh(p, 0, 0)
		var b1 := PlantBuild.mesh(p, 0, 1)
		tris += "%s %d/%d  " % [name, b.ix.size() / 3, b1.ix.size() / 3]
		var w := maxf(b.reach, 0.8)
		x += w
		var buf := PackedFloat32Array()
		if args.get("lod", "") == "1":
			var mi := MeshInstance3D.new()
			mi.mesh = Plants.mesh(name, 0, 1).duplicate()
			var m: ShaderMaterial = Plants.material(name, 1).duplicate()
			m.set_shader_parameter("lod_in", Vector2(-2, -1))
			mi.mesh.surface_set_material(0, m)
			mi.position = Vector3(x, 0, 0)
			add_child(mi)
		else:
			Plants.put(buf, x, 0, 0, 1.0, 0.7)
			var t := Plants.place(name, buf)
			add_child(t)
		x += w * 1.05
	print("TRIS near/mid ", tris)
	var cam := Camera3D.new()
	cam.fov = 40.0
	var d := maxf(x * 0.5 / tan(deg_to_rad(20.0)) / 1.6, tall * 0.62 / tan(deg_to_rad(20.0))) + float(args.get("dist", "0"))
	cam.position = Vector3(x * 0.5, minf(1.7 + d * 0.03, 4.0), d)
	add_child(cam)
	cam.look_at(Vector3(x * 0.5, minf(tall, x / 1.6) * 0.48, 0))
	cam.make_current()
	if air.has_method("snap"):
		air.snap()
	for i in 40:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	if args.has("shot"):
		get_viewport().get_texture().get_image().save_png(args.shot)
	get_tree().quit()
