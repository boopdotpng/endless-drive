extends Node3D
## Contact sheets of neon lettering and roadside stops.
## tools/run.sh gpu res://tests/roadside_sheet.tscn -- --dir=/abs [--times=18.9,22,12.5] [--items=motel_l:keys:3,...] [--view=front|side|far|close] [--neon]
const DEFAULT := "motel_l:keys:3,motel_two:miami:5,diner_car:appalachia:2,diner_googie:california:4,gas:desert:6,bait:keys:1,drive_in:desert:2,ice_cream:miami:3,laundromat:city:4,liquor:city:5,giant:desert:1,giant:miami:2"
var args := {}
var atmo: Node
var cam := Camera3D.new()

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	Game.day_length_min = 0.0
	Game.wetness = float(args.get("wet", "0.55"))
	get_window().size = Vector2i(1152, 744)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_METALFX_TEMPORAL
	get_viewport().scaling_3d_scale = 0.6
	atmo = load("res://src/atmosphere/atmosphere.gd").new()
	atmo.name = "atmosphere"
	add_child(atmo)
	atmo.set("lock_weather", true)
	cam.fov = 50
	cam.far = 4000
	add_child(cam)
	var dir: String = args.get("dir", "/tmp")
	var times: PackedStringArray = args.get("times", "18.9,22,12.5").split(",")
	if args.has("neon"):
		var sheet: Node = load("res://tests/signs_sheet.gd").new()
		await sheet.show_rows(self, Vector3(0, 100, 0))
		cam.look_at_from_position(Vector3(1.5, 100.3, 15), Vector3(0, 100, 0))
		for t in times:
			_time(float(t))
			(await _shot(40)).save_png("%s/neon_%s.png" % [dir, t])
	# Ground, road and stops along +X, all looking at +Z.
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(4000, 2000)
	pm.material = CityMaterials.terrain()
	ground.mesh = pm
	ground.position = Vector3(800, -0.25, 0)
	add_child(ground)
	_road()
	var spots := []
	var x := 0.0
	var t0 := Time.get_ticks_msec()
	for item: String in args.get("items", DEFAULT).split(","):
		var p := item.split(":")
		var size := RoadsideKit.size_of(p[0])
		x += size.x * 0.5 + 60.0
		var n := RoadsideKit.to_node(p[0], p[1], int(p[2]))
		n.position = Vector3(x, 0.02, -9.0)
		add_child(n)
		spots.append([n.position, size, item])
		x += size.x * 0.5
	print("SHEET %d stops built in %d ms on one thread" % [spots.size(), Time.get_ticks_msec() - t0])
	for t in times:
		if ":" in t:
			args.view = t.get_slice(":", 1)
			t = t.get_slice(":", 0)
		_time(float(t))
		var tiles: Array[Image] = []
		for s: Array in spots:
			_view(s[0], s[1])
			tiles.append(await _shot(14))
		for page in ceili(tiles.size() / 4.0):
			var img := Image.create_empty(1152 * 2, 744 * 2, false, Image.FORMAT_RGB8)
			for i in 4:
				if page * 4 + i < tiles.size():
					img.blit_rect(tiles[page * 4 + i], Rect2i(0, 0, 1152, 744), Vector2i(i % 2 * 1152, i / 2 * 744))
			img.resize(1728, 1116, Image.INTERPOLATE_LANCZOS)
			img.save_png("%s/stops_%s_%s_%d.png" % [dir, args.get("view", "side"), t, page])
	if args.has("cost"):
		_time(22.0)
		await _cost(spots)
	get_tree().quit()

func _time(t: float) -> void:
	Game.time_of_day = t
	atmo.snap()

func _view(p: Vector3, size: Vector2) -> void:
	var c := p + Vector3(0, 2.8, -size.y * 0.42)
	match args.get("view", "side"):
		"front": cam.look_at_from_position(p + Vector3(0, 2.2, size.x * 0.75 + 6.0), c)
		"far": cam.look_at_from_position(p + Vector3(-190, 3.0, 12), p + Vector3(0, 5, -8))
		"close": cam.look_at_from_position(p + Vector3(-size.x * 0.1, 1.7, -2.0), p + Vector3(size.x * 0.1, 2.4, -size.y * 0.7))
		_: cam.look_at_from_position(p + Vector3(-size.x * 0.52 - 3.0, 2.0, 6.0 + size.x * 0.08), p + Vector3(-size.x * 0.02, 3.4, -size.y * 0.33))

func _shot(frames: int) -> Image:
	for i in frames:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	if img.get_size() != Vector2i(1152, 744):
		img.resize(1152, 744, Image.INTERPOLATE_LANCZOS)
	return img

func _cost(spots: Array) -> void:
	var vp := get_viewport().get_viewport_rid()
	get_window().size = Vector2i(3456, 2234)
	RenderingServer.viewport_set_measure_render_time(vp, true)
	for s: Array in spots:
		_view(s[0], s[1])
		var out := []
		for on: bool in [true, false]:
			for c in get_children():
				if c is Node3D and c.get_child_count() == 3 and c != atmo:
					c.visible = on
			for i in 12:
				await get_tree().process_frame
			var ms := 0.0
			for i in 24:
				await get_tree().process_frame
				ms += RenderingServer.viewport_get_measured_render_time_gpu(vp) / 24.0
			out.append(ms)
		print("COST %-24s %.2f ms with, %.2f without, +%.2f ms" % [s[2], out[0], out[1], out[0] - out[1]])

func _road() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(CityMaterials.road())
	var a := Vector3(-400, 0, 4)
	for i in 100:
		for k: Vector2 in [Vector2(0, -1), Vector2(1, 1), Vector2(0, 1), Vector2(0, -1), Vector2(1, -1), Vector2(1, 1)]:
			st.set_normal(Vector3.UP)
			st.set_color(Color(0, 0, 0))
			st.set_uv(Vector2(k.y * 5.5, (i + k.x) * 20.0))
			st.set_uv2(Vector2(5.5, 2))
			st.add_vertex(Vector3(a.x + (i + k.x) * 20.0, 0, -1.0 + k.y * 5.5))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	add_child(mi)
