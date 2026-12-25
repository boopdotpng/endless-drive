extends Node3D
## Tokyo landmarks bench. After "--":
##   stats                                 triangles and build times of every id and level (headless is fine)
##   hulls=/abs.json                      convex ground outlines on the map, for checking against OSM footprints
##   sheet ids=a,b time=21.5 lod=0 out=/abs.png [yaw=30] [pitch=6]   turntable row with a 100 m scale pole
##   view cam=x,y,z look=x,y,z time=.. out=.. [fov=60] [lod=auto|0|1|2]   real layout, metres from LAT0/LON0, y above ground
var arg := {}
var stage: Node3D

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		arg[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if arg.has("hulls"):
		hulls(arg.hulls)
		return
	if arg.has("stats"):
		stats()
		return
	Game.time_of_day = float(arg.get("time", "21.5"))
	Game.day_length_min = 0.0
	Game.wetness = float(arg.get("wet", "0.3"))
	var atmo: Node = load("res://src/atmosphere/atmosphere.gd").new()
	add_child(atmo)
	var cam := Camera3D.new()
	cam.far = 30000.0
	cam.near = 0.5
	cam.fov = float(arg.get("fov", "50"))
	add_child(cam)
	cam.make_current()
	get_viewport().msaa_3d = Viewport.MSAA_4X
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40000, 40000)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.10, 0.10, 0.11)
	gm.roughness = 0.6
	ground.material_override = gm
	ground.position.y = -0.3
	add_child(ground)
	# jobs=FILE runs one line of arguments after another in a single window; without it the command line is the one job.
	var jobs := PackedStringArray()
	if arg.has("jobs"):
		jobs = FileAccess.get_file_as_string(arg.jobs).strip_edges().split("\n")
	else:
		jobs = [""]
	var base := arg.duplicate()
	for j in jobs:
		arg = base.duplicate()
		for a in j.split(" ", false):
			var kv := a.split("=", true, 1)
			arg[kv[0]] = kv[1] if kv.size() > 1 else "1"
		if j.begins_with("#"):
			continue
		Game.time_of_day = float(arg.get("time", "21.5"))
		cam.fov = float(arg.get("fov", "50"))
		stage = Node3D.new()
		add_child(stage)
		if arg.has("sheet"):
			sheet(cam)
		else:
			view(cam)
		for i in int(arg.get("frames", "14")):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(arg.out, 0.92)
		stage.free()
	get_tree().quit()

func sheet(cam: Camera3D) -> void:
	var ids: PackedStringArray = arg.ids.split(",")
	var lod := int(arg.get("lod", "0"))
	var yaw := deg_to_rad(float(arg.get("yaw", "30")))
	var x := 0.0
	var top := 0.0
	for id in ids:
		var mi := MeshInstance3D.new()
		mi.mesh = TokyoLandmarks.mesh(id, lod)
		mi.rotation.y = yaw
		var bb := mi.transform * mi.mesh.get_aabb()
		mi.position.x = x - bb.position.x
		mi.position.z = -bb.get_center().z
		x += bb.size.x + 12.0
		top = maxf(top, bb.end.y)
		stage.add_child(mi)
	# Scale pole in 10 m bands at the left end.
	var tall := maxf(ceilf(top / 10.0) * 10.0, 10.0)
	for i in int(tall / 10.0):
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(maxf(top * 0.008, 0.3), 10, maxf(top * 0.008, 0.3))
		b.mesh = bm
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color.WHITE if i % 2 == 0 else (Color.RED if i % 10 != 9 else Color.YELLOW)
		b.material_override = m
		b.position = Vector3(-top * 0.05 - 2, 5 + 10 * i, 0)
		stage.add_child(b)
	var asp := get_viewport().get_visible_rect().size.aspect()
	var t := tan(deg_to_rad(cam.fov / 2))
	var d := maxf((x * 0.5 + top * 0.06) / (t * asp), top * 0.56 / t) * float(arg.get("zoom", "1.08")) + 25.0
	var pitch := deg_to_rad(float(arg.get("pitch", "4")))
	var c := Vector3(x * 0.5 - top * 0.03, top * float(arg.get("aim", "0.48")), 0)
	cam.look_at_from_position(c + Vector3(0, sin(pitch) * d + 0.0, cos(pitch) * d), c)

func v3(s: String) -> Vector3:
	var p := s.split_floats(",")
	return Vector3(p[0], p[1], p[2])

func view(cam: Camera3D) -> void:
	cam.look_at_from_position(v3(arg.cam), v3(arg.look))
	var only: PackedStringArray = arg.ids.split(",") if arg.has("ids") else PackedStringArray()
	for e in TokyoLandmarks.ENTRIES:
		if not only.is_empty() and not only.has(e.id):
			continue
		var t := TokyoLandmarks.xform(e)
		var d := t.origin.distance_to(cam.position)
		var lod := 0 if d < TokyoLandmarks.lod_near(e) else (1 if d < TokyoLandmarks.lod_mid(e) else 2)
		if arg.get("lod", "auto") != "auto":
			lod = int(arg.lod)
		var mi := MeshInstance3D.new()
		mi.mesh = TokyoLandmarks.mesh(e.id, lod)
		mi.transform = t
		stage.add_child(mi)

func stats() -> void:
	var sum := [0, 0, 0]
	for e in TokyoLandmarks.ENTRIES:
		var s := "%-20s" % e.id
		for lod in 3:
			var t := Time.get_ticks_usec()
			var res := [{}]
			var th := WorkerThreadPool.add_task(func() -> void: res[0] = TokyoLandmarks.build(e.id, lod))
			WorkerThreadPool.wait_for_task_completion(th)
			var a: Dictionary = res[0]
			var n := TokyoLandmarks.triangles(a)
			sum[lod] += n
			var top := -1e9
			var bad := 0
			for k: String in a:
				for v: Vector3 in a[k][Mesh.ARRAY_VERTEX]:
					if not v.is_finite():
						bad += 1
					if k == "body":
						top = maxf(top, v.y)
			s += "  L%d %6d tris %5.0f ms" % [lod, n, (Time.get_ticks_usec() - t) / 1000.0]
			if lod == 0:
				s += " top %.1f (h %.1f)%s" % [top, e.h, "" if absf(top - e.h) < 3.0 or e.id == "fuji" else " <<"]
			if bad > 0:
				s += " NOT FINITE %d" % bad
		print(s)
	print("TOTAL ", sum)
	get_tree().quit()

func hulls(path: String) -> void:
	var out := {}
	for e in TokyoLandmarks.ENTRIES:
		if e.id == "fuji":
			continue
		var t := TokyoLandmarks.xform(e)
		var p := PackedVector2Array()
		for v: Vector3 in TokyoLandmarks.build(e.id, 1).body[Mesh.ARRAY_VERTEX]:
			if v.y < 12.0:
				var w := t * v
				p.append(Vector2(w.x, w.z))
		var h := []
		for q in Geometry2D.convex_hull(p):
			h.append([q.x, q.y])
		out[e.id] = {"hull": h, "osm": e.osm, "radius": e.radius, "at": [t.origin.x, t.origin.z]}
	FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify(out))
	get_tree().quit()
