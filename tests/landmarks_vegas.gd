extends Node3D
## Real-position mock of the Strip and downtown. Map frame: x east, z south, metres from 36.1147, -115.1728.
## tools/run.sh gpu res://tests/landmarks_vegas.tscn -- --dir=/abs --times=22,18.9,13 --views=strip_s,strip_n   (names below, or "id:<landmark>")
## --seq=<view>,<frames> saves consecutive frames of a drive-past at 25 m/s to look for shimmer. --speed=0 holds still, to judge the patterns alone.
const LAT := 36.1147
const LON := -115.1728
const VIEWS := {
	"strip_s": [Vector3(6, 2.2, 2330), Vector3(-60, 30, 1900)], "strip_s2": [Vector3(6, 2.2, 1660), Vector3(-30, 32, 1300)],
	"cross": [Vector3(4, 2.2, 1560), Vector3(-120, 45, 1380)], "green": [Vector3(-30, 2.2, 1540), Vector3(120, 26, 1400)],
	"strip_m": [Vector3(6, 2.2, 700), Vector3(10, 40, 300)], "lake": [Vector3(-26, 2.6, 330), Vector3(-200, 40, 200)], "paris": [Vector3(-26, 2.6, 470), Vector3(60, 50, 260)],
	"strip_n": [Vector3(4, 2.2, 130), Vector3(-30, 35, -300)], "roman": [Vector3(4, 2.4, -40), Vector3(-160, 30, -190)], "plume": [Vector3(-16, 2.4, -120), Vector3(14, 14, -192)],
	"venice": [Vector3(20, 2.4, -560), Vector3(90, 34, -700)], "north": [Vector3(330, 2.2, -1230), Vector3(640, 60, -1700)], "north2": [Vector3(745, 2.2, -1975), Vector3(900, 70, -2500)],
	"needle": [Vector3(1290, 2.2, -3020), Vector3(1540, 130, -3630)], "sphere": [Vector3(700, 3, -500), Vector3(966, 45, -726)], "sphere2": [Vector3(860, 3, -560), Vector3(966, 60, -726)],
	"fremont": [Vector3(2876, 2.2, -6059), Vector3(2700, 11, -6153)], "fremont2": [Vector3(2800, 2.0, -6100), Vector3(2690, 12, -6158)],
	"aerial": [Vector3(700, 520, 2300), Vector3(0, 60, 300)], "aerial_n": [Vector3(-700, 420, 300), Vector3(600, 60, -1700)], "far": [Vector3(5000, 110, 1600), Vector3(300, 60, -300)], "far_n": [Vector3(3600, 60, -6200), Vector3(600, 80, -1500)],
	"starburst": [Vector3(905, 2.2, -2235), Vector3(945, 24, -2310)], "welcome": [Vector3(-10, 1.8, 3650), Vector3(-4, 5, 3623)], "domes": [Vector3(690, 2.2, -1880), Vector3(690, 22, -1971)],
}
var args := {}
var cam := Camera3D.new()
var atmo: Node
var nodes := {}

static func at(lat: float, lon: float) -> Vector3:
	var a := deg_to_rad(LAT)
	return Vector3((lon - LON) * (111412.84 * cos(a) - 93.5 * cos(3 * a)), 0, -(lat - LAT) * (111132.95 - 559.85 * cos(2 * a)))

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	Game.day_length_min = 0.0
	Game.wetness = float(args.get("wet", "0.5"))
	get_window().size = Vector2i(1728, 1117)
	get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_METALFX_TEMPORAL
	get_viewport().scaling_3d_scale = 0.6
	atmo = load("res://src/atmosphere/atmosphere.gd").new()
	add_child(atmo)
	atmo.set("lock_weather", true)
	atmo.set("weather_locked", true)
	cam.fov = float(args.get("fov", "62"))
	cam.far = 16000
	cam.near = 0.2
	add_child(cam)
	_ground()
	for s in VegasLandmarks.list() + VegasLandmarks.placements():
		var root := Node3D.new()
		root.position = at(s.lat, s.lon)
		root.basis = VegasLandmarks.basis(s.heading)
		add_child(root)
		nodes[s.id] = root
	var ids := nodes.keys()
	var data := []
	data.resize(ids.size() * 3)
	var g := WorkerThreadPool.add_group_task(func(i: int) -> void: data[i] = VegasLandmarks.build(ids[i / 3], i % 3), data.size())
	WorkerThreadPool.wait_for_group_task_completion(g)
	for i in ids.size():
		var d := VegasLandmarks.lod_distances(ids[i])
		for l in 3:
			var mi := MeshInstance3D.new()
			mi.mesh = VegasLandmarks.mesh(ids[i], l, data[i * 3 + l])
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if l < 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.set_meta("lod", l)
			mi.set_meta("d", d)
			nodes[ids[i]].add_child(mi)
	print("READY ", Time.get_ticks_msec())
	if args.has("music"):
		for n: StringName in [&"music_active", &"music_bass", &"music_beat", &"music_level"]:
			RenderingServer.global_shader_parameter_set(n, 0.8)
		var im := Image.create_empty(16, 1, false, Image.FORMAT_RF)
		for i in 16:
			im.set_pixel(i, 0, Color(0.9 - i * 0.04 + 0.1 * sin(i * 2.0), 0, 0))
		Game.spectrum.update(im)
	if args.has("lighttime"):
		await get_tree().create_timer(float(args.lighttime)).timeout
	var dir: String = args.get("dir", "/tmp")
	for t: String in args.get("times", "22").split(","):
		Game.time_of_day = float(t)
		atmo.call("snap")
		if args.has("seq"):
			await _seq(args.seq.split(",")[0], int(args.seq.split(",")[1]), dir)
			break
		for v: String in args.get("views", "strip_s").split(","):
			_look(v)
			for i in 26:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [dir, v.replace(":", "_"), t])
	get_tree().quit()

func _look(v: String) -> void:
	var a := Vector3.ZERO
	var b := Vector3.ZERO
	if v.begins_with("id:") or v.begins_with("p:"): # Stand in front (parts: on +z; sites: to the south-east) with a 1.8 m figure for scale.
		var id := v.get_slice(":", 1)
		var n: Node3D = nodes[id]
		var h: float = VegasLandmarks.PARTS[id][0] if VegasLandmarks.PARTS.has(id) else VegasLandmarks.STRIP[id][1]
		var w: float = VegasLandmarks.PARTS[id][1] if VegasLandmarks.PARTS.has(id) else h * 1.5
		var r := maxf(h, w) * float(args.get("dist", "1.25"))
		if id.begins_with("f_"):
			r = 21.0
		b = n.global_position + Vector3.UP * h * 0.47
		a = n.global_transform * (Vector3(0.32, 0, 1) * r if VegasLandmarks.PARTS.has(id) else Vector3(1.0, 0, 0.7) * r) + Vector3.UP * (2.0 if VegasLandmarks.PARTS.has(id) else h * 0.35 + 30.0)
	else:
		a = VIEWS[v][0]
		b = VIEWS[v][1]
	_place(a, b)

func _place(a: Vector3, b: Vector3) -> void:
	cam.look_at_from_position(a, b)
	for id: String in nodes:
		var d := nodes[id].global_position.distance_to(a) as float
		for mi: MeshInstance3D in nodes[id].get_children():
			var l: Array = mi.get_meta("d")
			mi.visible = mi.get_meta("lod") == (0 if d < l[0] else (1 if d < l[1] else 2))

func _seq(v: String, n: int, dir: String) -> void:
	var a: Vector3 = VIEWS[v][0]
	var b: Vector3 = VIEWS[v][1]
	var f := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
	Engine.max_fps = 60
	_place(a, b)
	for i in 30:
		await get_tree().process_frame
	for i in n:
		var o := f * (i * float(args.get("speed", "25")) / 60.0)
		cam.look_at_from_position(a + o, b + o)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/seq_%02d.png" % [dir, i])

func _ground() -> void:
	var g := MeshInstance3D.new()
	var p := PlaneMesh.new()
	p.size = Vector2(24000, 24000)
	g.mesh = p
	g.material_override = CityMaterials.sidewalk()
	g.position.y = -0.06
	add_child(g)
	var lines := [[Vector2(-9, 3900), Vector2(-9, 100), Vector2(-9, -250), Vector2(24, -560), Vector2(130, -860), Vector2(420, -1430), Vector2(560, -1660), Vector2(1160, -2790), Vector2(1370, -3200), Vector2(1560, -3570), Vector2(1920, -4230), Vector2(2300, -4940), Vector2(2886, -6054), Vector2(3100, -6460)],
		[Vector2(2886, -6054), Vector2(2560, -6227)], [Vector2(-900, 1530), Vector2(900, 1530)], [Vector2(-900, 0), Vector2(900, 0)]]
	var hw := [17.0, 8.0, 15.0, 14.0]
	for q in lines.size():
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var l: Array = lines[q]
		var y := 0.0
		for i in l.size():
			var d: Vector2 = (l[mini(i + 1, l.size() - 1)] - l[maxi(i - 1, 0)]).normalized()
			var n := Vector2(-d.y, d.x)
			if i > 0:
				y += l[i].distance_to(l[i - 1])
			for s: float in [-1.0, 1.0]:
				st.set_uv(Vector2(s * hw[q], y))
				st.set_uv2(Vector2(hw[q], 8 if q == 0 else 4))
				st.set_color(Color(0, 0, 0))
				st.set_normal(Vector3.UP)
				st.add_vertex(Vector3(l[i].x + n.x * s * hw[q], 0.02 - q * 0.01, l[i].y + n.y * s * hw[q]))
		for i in l.size() - 1:
			for k: int in [0, 2, 1, 1, 2, 3]:
				st.add_index(i * 2 + k)
		st.generate_tangents()
		var m := MeshInstance3D.new()
		m.mesh = st.commit()
		var mat := CityMaterials.road()
		m.material_override = mat
		add_child(m)
	# A person and a car-sized box near every part, for scale.
	for s in VegasLandmarks.placements():
		var m := MeshInstance3D.new()
		var c := CapsuleMesh.new()
		c.height = 1.8
		c.radius = 0.25
		m.mesh = c
		m.position = at(s.lat, s.lon) + VegasLandmarks.basis(s.heading) * Vector3(3.5, 0.9, 7.0)
		add_child(m)
		var v := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(1.8, 1.4, 4.6)
		v.mesh = b
		v.position = at(s.lat, s.lon) + VegasLandmarks.basis(s.heading) * Vector3(-3.5, 0.7, 9.0)
		var vm := StandardMaterial3D.new()
		vm.albedo_color = Color(0.25, 0.03, 0.04)
		vm.metallic = 0.4
		vm.roughness = 0.2
		v.material_override = vm
		add_child(v)
