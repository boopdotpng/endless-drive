extends Node
## Paints the far cards of the plant kit from its near meshes: src/foliage/textures/cards.png, cards_n.png, cards.json.
## tools/run.sh gpu res://tests/foliage_bake.tscn ; then tools/.venv/bin/python src/foliage/tools/cards.py and tools/run.sh import
const PX := 256                      ## Pixels per cell, painted four times larger.
const COLS := 16
const BIG := 4
var view: SubViewport
var cam: Camera3D
var node: MeshInstance3D
var mat: ShaderMaterial

func _ready() -> void:
	Plants.prepare()
	view = SubViewport.new()
	view.size = Vector2i(PX * BIG, PX * BIG)
	view.transparent_bg = true
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	cam.environment = env
	view.add_child(cam)
	cam.current = true
	node = MeshInstance3D.new()
	view.add_child(node)
	mat = ShaderMaterial.new()
	mat.shader = load("res://src/foliage/shaders/plant_bake.gdshader")
	var names := Plants.SPECIES.keys()
	var rows := ceili(names.size() * Plants.VARIANTS / float(COLS))
	var raw: Array[Image] = []
	for k in 3:
		raw.append(Image.create_empty(COLS * PX, rows * PX, false, Image.FORMAT_RGBA8))
	var info := {"_grid": [COLS, rows]}
	var cell := 0
	for name: String in names:
		var p: Dictionary = Plants.SPECIES[name]
		var w := 0.0
		var h := 0.0
		for v in Plants.VARIANTS:
			# Real extent seen from the front, clumps included.
			var b := PlantBuild.mesh(p, v, 0)
			for i in b.v.size():
				if b.c[i].a > 0.4 and b.c[i].a < 0.6:
					continue
				w = maxf(w, absf(b.v[i].x) + maxf(absf(b.u2[i].x), absf(b.u2[i].y)) * 0.92)
				h = maxf(h, b.v[i].y + maxf(absf(b.u2[i].x), absf(b.u2[i].y)) * 0.92)
		var sink := 0.02 * h
		w = w * 2.0 * 1.03
		h = h * 1.02 + sink
		info[name] = [cell, w, h, sink]
		Plants._paint(mat, p)
		for v in Plants.VARIANTS:
			var m: ArrayMesh = Plants.mesh(name, v, 0).duplicate()
			m.surface_set_material(0, mat)
			node.mesh = m
			cam.size = 2.0
			# Square pixels in, stretched to the cell: scale the view instead of the plant.
			cam.keep_aspect = Camera3D.KEEP_WIDTH
			view.size = Vector2i(PX * BIG, maxi(16, roundi(PX * BIG * h / w)))
			cam.size = w
			cam.position = Vector3(0, h * 0.5 - sink, 120)
			cam.far = 240.0
			var got := []
			for pass_ in 3:
				mat.set_shader_parameter("bake_pass", pass_)
				await get_tree().process_frame
				await get_tree().process_frame
				await RenderingServer.frame_post_draw
				got.append(view.get_texture().get_image())
			var at := Vector2i(cell % COLS, cell / COLS) * PX
			# The background is empty black, so a plain shrink gives colour already weighted by cover.
			for k in 3:
				got[k].convert(Image.FORMAT_RGBA8)
				got[k].resize(PX, PX, Image.INTERPOLATE_TRILINEAR)
				raw[k].blit_rect(got[k], Rect2i(0, 0, PX, PX), at)
			cell += 1
	for k in 3:
		raw[k].save_png("/tmp/plant_cards_%d.png" % k)
	var f := FileAccess.open("res://src/foliage/textures/cards.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(info))
	f.close()
	print("BAKED %d cells, atlas %dx%d" % [cell, COLS * PX, rows * PX])
	get_tree().quit()
