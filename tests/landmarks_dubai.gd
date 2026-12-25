extends Node3D
## Dubai landmark checks. tools/run.sh gpu res://tests/landmarks_dubai.tscn -- --view=turn|one|map|lods --ids=a,b --times=12,18.2,19.2,22 --out=/tmp/x
## tools/run.sh cpu res://tests/landmarks_dubai.tscn -- --view=stats   prints triangles, build time, bounds and winding errors.
var args := {}
var cam := Camera3D.new()
var atmo: Node

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var ids: PackedStringArray = args.ids.split(",") if args.has("ids") else PackedStringArray()
	if ids.is_empty():
		for d in DubaiLandmarks.list():
			ids.append(d.id)
	if args.get("view", "stats") == "stats" and not args.has("jobs"):
		_stats(ids)
		get_tree().quit()
		return
	Game.day_length_min = 0.0
	Game.wetness = 0.0
	get_window().size = Vector2i(1728, 1080)
	get_viewport().msaa_3d = Viewport.MSAA_4X
	atmo = load("res://src/atmosphere/atmosphere.gd").new()
	add_child(atmo)
	atmo.weather_locked = true
	atmo.env.fog_enabled = args.get("fog", "1") == "1"
	cam.far = 40000
	cam.near = 1.0
	add_child(cam)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60000, 60000)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.45, 0.38, 0.29)
	ground.material_override = gm
	ground.position.y = -1.2
	add_child(ground)
	# --jobs=view=turn&ids=a,b&out=x+view=szr&... draws several sheets in one run.
	var jobs: Array = (args.jobs as String).split("+") if args.has("jobs") else [""]
	for j: String in jobs:
		for kv in j.split("&", false):
			args[kv.get_slice("=", 0)] = kv.get_slice("=", 1)
		if args.get("ids", "all") != "all":
			ids = args.ids.split(",")
		else:
			ids = PackedStringArray()
			for d in DubaiLandmarks.list():
				ids.append(d.id)
		await _sheet(ids)
	get_tree().quit()

func _sheet(ids: PackedStringArray) -> void:
	var before := get_children()
	match args.view:
		"turn": _turn(ids)
		"one": _one(ids[0])
		"map": _map(ids)
		"lods": _lods(ids)
	for t: String in args.get("times", "15,18.3,19.3,22").split(","):
		Game.time_of_day = float(t)
		atmo.snap()
		for i in 14:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s_%s.png" % [args.get("out", "/tmp/dxb/sheet"), t])
	print("SHEET %s draws %d tris %d" % [args.get("out", ""), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	for c in get_children():
		if not c in before:
			c.queue_free()

func _entry(id: String) -> Dictionary:
	for d in DubaiLandmarks.list():
		if d.id == id:
			return d
	return {}

func _add(id: String, lod: int, pos: Vector3, rot: float) -> void:
	var m := MeshInstance3D.new()
	m.mesh = DubaiLandmarks.mesh(id, lod)
	m.position = pos
	m.rotation.y = rot
	add_child(m)

## 100 m pole with 10 m bands and a car-sized box.
func _scale_ref(p: Vector3) -> void:
	for i in 10:
		var m := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(2, 10, 2)
		m.mesh = bm
		var sm := StandardMaterial3D.new()
		sm.albedo_color = Color.RED if i % 2 == 0 else Color.WHITE
		sm.emission_enabled = true
		sm.emission = sm.albedo_color * 0.3
		m.material_override = sm
		m.position = p + Vector3(0, 5 + i * 10, 0)
		add_child(m)

## Rows of towers, each shown at several angles.
func _turn(ids: PackedStringArray) -> void:
	var n := int(args.get("angles", "4"))
	var gap := float(args.get("gap", "130"))
	var x := 0.0
	var hmax := 0.0
	for id in ids:
		hmax = maxf(hmax, _entry(id).height)
		for k in n:
			_add(id, int(args.get("lod", "0")), Vector3(x, 0, 0), TAU * k / n + 0.35)
			x += gap
	_scale_ref(Vector3(-gap * 0.55, 0, 0))
	var w := x
	var asp := 1.6
	cam.fov = 20
	var need := maxf(hmax * 1.12, w / asp)
	var dist := need * 0.5 / tan(deg_to_rad(10))
	cam.look_at_from_position(Vector3(w * 0.5 - gap * 0.55, hmax * 0.32, dist), Vector3(w * 0.5 - gap * 0.55, hmax * 0.5, 0))

func _one(id: String) -> void:
	_add(id, int(args.get("lod", "0")), Vector3.ZERO, 0.0)
	var e := Array(args.get("pos", "300,40,500").split_floats(","))
	var t := Array(args.get("aim", "0,120,0").split_floats(","))
	cam.fov = float(args.get("fov", "50"))
	cam.look_at_from_position(Vector3(e[0], e[1], e[2]), Vector3(t[0], t[1], t[2]))

func _lods(ids: PackedStringArray) -> void:
	for i in 3:
		_add(ids[0], i, Vector3((i - 1) * 230.0, 0, 0), 0.35)
	var h: float = _entry(ids[0]).height
	cam.fov = 25
	cam.look_at_from_position(Vector3(0, h * 0.4, maxf(h, 350) * 2.6), Vector3(0, h * 0.5, 0))

## True positions, with the OSM neighbours as plain boxes. eye = lat,lon,height; look = lat,lon,height.
func _map(ids: PackedStringArray) -> void:
	var e := args.get("eye", "25.2045,55.2690,2.0").split_floats(",") as PackedFloat64Array
	var l := args.get("look", "25.2145,55.2775,120").split_floats(",") as PackedFloat64Array
	for id in ids:
		var d := _entry(id)
		var p := _ll(d.lat, d.lon, e)
		var dist := Vector2(p.x, p.z).length()
		var at := DubaiLandmarks.lod_distances(id)
		var lod := 0 if dist < at[0] else (1 if dist < at[1] else 2)
		_add(id, lod, p, -deg_to_rad(d.heading))
	cam.fov = float(args.get("fov", "60"))
	cam.look_at_from_position(Vector3(0, e[2], 0), _ll(l[0], l[1], e) + Vector3.UP * l[2])

static func _ll(lat: float, lon: float, o: PackedFloat64Array) -> Vector3:
	return Vector3((lon - o[1]) * 111320.0 * cos(deg_to_rad(o[0])), 0, -(lat - o[0]) * 110780.0)

func _stats(ids: PackedStringArray) -> void:
	for id in ids:
		var line := "%-15s h %.0f" % [id, _entry(id).height]
		for lod in 3:
			var t0 := Time.get_ticks_usec()
			var a := DubaiLandmarks.build(id, lod)
			var ms := (Time.get_ticks_usec() - t0) / 1000.0
			var tris := 0
			var box := AABB()
			var first := true
			var bad := 0
			var nan := 0
			for k: String in a:
				var v: PackedVector3Array = a[k][Mesh.ARRAY_VERTEX]
				var n: PackedVector3Array = a[k][Mesh.ARRAY_NORMAL]
				var ix: PackedInt32Array = a[k][Mesh.ARRAY_INDEX]
				tris += ix.size() / 3
				if k == "glow":
					continue
				for i in range(0, ix.size(), 3):
					var c := (v[ix[i + 1]] - v[ix[i]]).cross(v[ix[i + 2]] - v[ix[i]])
					if c.length() > 0.01 and c.normalized().dot(n[ix[i]] + n[ix[i + 1]] + n[ix[i + 2]]) > 0.05:
						bad += 1
				for i in v.size():
					if not v[i].is_finite() or not n[i].is_finite():
						nan += 1
					box = AABB(v[i], Vector3.ZERO) if first else box.expand(v[i])
					first = false
			line += " | %d: %6d tris %5.1f ms top %.1f size %.0fx%.0f%s" % [lod, tris, ms, box.end.y, box.size.x, box.size.z, "" if bad + nan == 0 else " BAD %d NAN %d" % [bad, nan]]
		print(line)
