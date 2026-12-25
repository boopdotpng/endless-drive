extends Node3D
## Far cities seen from a dark straight road, a ridge and a causeway.
## tools/run.sh gpu res://tests/skyline.tscn -- --dir=/abs --shots=VIEW:STYLE:KM:HOUR,...  VIEW road|bridge|ridge|air|side
##   --motion=FRAMES --speed=M_S  saves consecutive frames of the first shot   --bench  prints GPU ms with the city off and on
var args := {}
var cam := Camera3D.new()
var atmo: Node
var city: Node3D
var road: Node3D
var sea: Node3D
var land: Node3D

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	Game.day_length_min = 0.0
	Game.mode = args.get("era", "charlotte")
	get_window().size = Vector2i(3456, 2234) if args.has("bench") or args.has("big") else Vector2i(1728, 1117)
	get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_METALFX_TEMPORAL
	get_viewport().scaling_3d_scale = 0.6
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	cam.far = 9000.0
	cam.fov = 62.0
	add_child(cam)
	_ground()
	atmo = load("res://src/atmosphere/atmosphere.gd").new()
	atmo.name = "atmosphere"
	add_child(atmo)
	atmo.weather_locked = true
	var list: PackedStringArray = args.get("shots", "road:miami:6:22").split(",")
	for i in list.size():
		var s := list[i].split(":")
		_scene(s[0], s[1], float(s[2]) * 1000.0, float(s[3]))
		if args.has("bench"):
			await _bench(list[i])
		elif args.has("motion") and i == 0:
			await _motion(int(args.motion), float(args.get("speed", "30")))
		else:
			for f in 60:
				await get_tree().process_frame
			await _save("%s/%s.png" % [args.get("dir", "/tmp"), list[i].replace(":", "_")])
	get_tree().quit()

func _save(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)

func _scene(view: String, style: String, dist: float, hour: float) -> void:
	Game.time_of_day = hour
	Game.wetness = float(args.get("wet", "0.3"))
	Game.rain = float(args.get("rain", "0"))
	if city:
		city.free()
	road.visible = view in ["road", "side"]
	land.visible = road.visible
	sea.visible = view == "bridge"
	var opts := {}
	var t0 := Time.get_ticks_usec()
	var par := {}
	if view == "bridge":
		opts.water_y = 0.0
		cam.look_at_from_position(Vector3(0, 9, 0), Vector3(0, 12 + dist * 0.012, -dist))
	elif view == "ridge":
		cam.look_at_from_position(Vector3(0, 320, 0), Vector3(0, -60, -dist))
	elif view == "air":
		cam.look_at_from_position(Vector3(0, 260, 0), Vector3(0, 60, -dist))
	else:
		cam.look_at_from_position(Vector3(1.8, 7.0 if args.has("high") else 1.6, 0), Vector3(1.8, dist * 0.012 + 3, -dist))
	if style in ["ferris_wheel", "water_tower", "billboard", "overpass", "refinery", "mast", "stadium", "airport"]:
		cam.look_at_from_position(Vector3(0, 6, 0), Vector3(0, 6 + dist * 0.02, -dist))
	if args.has("fov"):
		cam.fov = float(args.fov)
	var list := [[style, 0, -dist, par]]
	if style == "mix":
		list = [["miami", 0, -dist], ["mast", -900, -dist * 0.5], ["refinery", 1500, -dist * 0.5], ["airport", 2600, -dist * 0.7], ["water_tower", -500, -1100],
			["ferris_wheel", 700, -1800], ["town", -3500, -dist * 0.7], ["overpass", 0, -900, {length = 1600}], ["billboard", -60, -420], ["lamp_chain", 0, -300, {path = PackedVector2Array([Vector2(0, 0), Vector2(0, -2500), Vector2(-500, -4500)]), cars = 14.0}]]
	elif style == "valley":
		list = [["carpet", 0, -dist, {size = Vector2(20000, 14000), count = 110000}], ["airport", -3500, -dist * 0.7, {heading = 0.6}], ["los_angeles", 9000, -21000]]
	city = DistantCity.many(list, opts)
	city.threaded = false
	add_child(city)
	print("BUILD %s %.0f ms, %d lights, %d tris" % [style, (Time.get_ticks_usec() - t0) / 1000.0, _count(1), _count(0) / 3])
	atmo.light_dome = Vector3.ZERO
	atmo.snap()
	for i in 20:
		city._light_sky(cam.global_position)
	atmo.snap()
	city.refresh_shared()

func _count(i: int) -> int:
	for c in city.get_children():
		if c is MeshInstance3D and c.material_override == DistantCity._mats[i]:
			return c.mesh.surface_get_array_index_len(0) if i == 0 else c.mesh.surface_get_array_len(0)
	return 0

func _motion(n: int, speed: float) -> void:
	for f in 40:
		cam.position.z -= speed / 120.0
		await get_tree().process_frame
	var shots: Array[Image] = []
	for f in n:
		cam.position.z -= speed / 120.0
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		shots.append(get_viewport().get_texture().get_image())
	for f in n:
		shots[f].save_png("%s/m%03d.png" % [args.get("dir", "/tmp"), f])

func _gpu_ms() -> float:
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	for i in 25:
		await get_tree().process_frame
	var ms := PackedFloat32Array()
	for i in 80:
		await get_tree().process_frame
		ms.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
	ms.sort()
	return ms[20]

func _bench(label: String) -> void:
	var on := [0.0, 0.0]
	for rep in 3:
		for i in 2:
			city.set_process(i == 1)
			city.visible = i == 1
			on[i] += await _gpu_ms() / 3.0
	print("BENCH %s without %.2f ms, with %.2f ms, cost %.2f ms, draws %d" % [label, on[0], on[1], on[1] - on[0], city.get_child_count()])

func _plane(size: Vector2, mat: Material, y: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = size
	pm.subdivide_width = 16
	pm.subdivide_depth = 16
	pm.material = mat
	mi.mesh = pm
	mi.position.y = y
	add_child(mi)
	return mi

func _ground() -> void:
	land = _plane(Vector2(16000, 16000), CityMaterials.terrain(), -0.3)
	sea = _plane(Vector2(16000, 16000), CityMaterials.water(), 0.0)
	road = Node3D.new()
	add_child(road)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for q: Array in [[-7.0, 100.0], [-7.0, -4000.0], [7.0, -4000.0], [-7.0, 100.0], [7.0, -4000.0], [7.0, 100.0]]:
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(q[0], -q[1]))
		st.set_uv2(Vector2(7, 4))
		st.set_color(Color(0, 0, 0))
		st.add_vertex(Vector3(q[0], 0, q[1]))
	st.set_material(CityMaterials.road())
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	road.add_child(mi)
