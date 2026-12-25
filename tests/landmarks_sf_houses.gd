extends Node3D
## San Francisco row houses bench. Jobs separated by "|" in --jobs, keys by "&":
##   grade=0.2 n=20 district=victorian style=.. lod=0 time=14 cam=x,y,z,tx,ty,tz (y above the road there) out=/abs.jpg ladies=1
## The street runs along x and climbs to +x; houses face +z (south side) and -z.
var root: Node3D
var grade := 0.0

func ground(x: float, _z: float) -> float: return x * grade

func _ready() -> void:
	var base := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		base[kv[0]] = kv[1] if kv.size() > 1 else "1"
	Game.day_length_min = 0.0
	Game.wetness = 0.1
	var atmo: Node = load("res://src/atmosphere/atmosphere.gd").new()
	add_child(atmo)
	atmo.set("weather_locked", true)
	HouseKit.prepare()
	var cam := Camera3D.new()
	cam.far = 4000.0
	add_child(cam)
	cam.make_current()
	for job: String in String(base.get("jobs", "")).split("|"):
		var arg := {}
		for kv in job.split("&"):
			arg[kv.get_slice("=", 0)] = kv.get_slice("=", 1)
		Game.time_of_day = float(arg.get("time", "14"))
		grade = float(arg.get("grade", "0.2"))
		root = Node3D.new()
		add_child(root)
		_street(arg)
		var c: PackedFloat64Array = String(arg.get("cam", "-40,1.3,2,20,3,-4")).split_floats(",")
		cam.fov = float(arg.get("fov", "65"))
		cam.look_at_from_position(Vector3(c[0], c[1] + ground(c[0], 0), c[2]), Vector3(c[3], c[4] + ground(c[3], 0), c[5]))
		if DisplayServer.get_name() != "headless" and arg.has("out"):
			atmo.call("snap")
			for i in 20:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg(arg.out, 0.92)
		root.free()
	get_tree().quit()

func _street(arg: Dictionary) -> void:
	var list := []
	var rng := RandomNumberGenerator.new()
	rng.seed = int(arg.get("seed", "3"))
	var n := int(arg.get("n", "20"))
	for side: float in [-1.0, 1.0]:
		var x := -n * 3.8
		for i in n:
			var w := rng.randf_range(6.9, 8.2)
			var z0 := side * 9.5
			var z1 := side * rng.randf_range(24.0, 28.0)
			list.append({"poly": PackedVector2Array([Vector2(x, z0), Vector2(x + w, z0), Vector2(x + w, z1), Vector2(x, z1)]), "height": rng.randf_range(8.5, 13.0), "id": 1000 + list.size() * 37, "year": 1900, "tag": "house", "district": arg.get("district", "victorian")})
			x += w
	var l := n * 4.2
	var roads := [{"points": PackedVector2Array([Vector2(-l, 0), Vector2(l, 0)]), "half": 4.8, "id": 5}]
	var infos := SfHouses.derive(list, roads, ground)
	var b := HouseBatch.new()
	var lod := int(arg.get("lod", "0"))
	var t := Time.get_ticks_usec()
	var worst := 0
	var plans := []
	if arg.has("ladies"):
		for i in 7:
			plans.append(SfHouses.plan(PackedVector2Array([Vector2(i * 7.0 - 25, -9.5), Vector2(i * 7.0 - 18.05, -9.5), Vector2(i * 7.0 - 18.05, -25.5), Vector2(i * 7.0 - 25, -25.5)]), 9.0, {"street": Vector2(0, 1), "ground_at": ground, "setback": 3.6, "roof": ground(i * 7.0 - 21.5, 0) + 9.0, "style": "lady", "colours": SfHouses.LADIES[i].slice(3), "index": i, "tract": 7}, 77 + i))
	else:
		for i in list.size():
			if arg.has("style"):
				infos[i].style = arg.style
			plans.append(SfHouses.plan(list[i].poly, list[i].height, infos[i], list[i].id))
	for p: Dictionary in plans:
		var before := b.triangles()
		SfHouses.emit(p, lod, b)
		worst = maxi(worst, b.triangles() - before)
	var bad := 0
	for s in b.s:
		for v in s.v:
			if not v.is_finite():
				bad += 1
	print("%s grade %.2f lod %d: %d houses, mean %d tris, worst %d, %.2f ms each, bad %d" % [arg.get("style", arg.get("district", "victorian")), grade, lod, plans.size(), b.triangles() / plans.size(), worst, (Time.get_ticks_usec() - t) / 1000.0 / plans.size(), bad])
	root.add_child(b.make_nodes())
	_strip(-4.8, 4.8, 0.0, CityMaterials.road(), true)
	_strip(-9.5, -4.8, 0.12, CityMaterials.sidewalk(), false)
	_strip(4.8, 9.5, 0.12, CityMaterials.sidewalk(), false)

func _strip(z0: float, z1: float, y: float, mat: Material, road: bool) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := []
	for q: Vector2 in [Vector2(-160, z0), Vector2(160, z0), Vector2(160, z1), Vector2(-160, z1)]:
		c.append(q)
	for i: int in [0, 1, 2, 0, 2, 3]:
		var q: Vector2 = c[i]
		st.set_normal(Vector3(-grade, 1, 0).normalized())
		st.set_uv(Vector2(q.y, q.x))
		st.set_uv2(Vector2(4.8, 2) if road else Vector2.ZERO)
		st.set_color(Color(0, 0, 0))
		st.add_vertex(Vector3(q.x, ground(q.x, 0) + y, q.y))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	root.add_child(mi)
