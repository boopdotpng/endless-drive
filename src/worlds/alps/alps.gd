extends RouteWorld
## Swiss Alps — Furka Pass (2,429 m): Oberwald & Gletsch -> Hotel Belvedere Hairpin -> Furka Summit -> Tiefenbach -> Realp.
## CLI: --place=belvedere|hotel|summit|gallery|gletsch|tiefenbach|realp|descent or KM, --north faces back.

var _landmarks_node: Node3D
var _window_mat: ShaderMaterial

func _init() -> void:
	folder = "res://data/alps"
	# Alpine conifers: dense spruce & Swiss stone pine below ~2,000 m treeline, alpine rose shrubs up to ~2,200 m.
	plant_species = {
		"conifer": "spruce",
		"pine": "white_pine",
		"broadleaf": "maple",
		"shrub": "rhododendron",
	}

func _ready() -> void:
	# Default atmosphere: crisp golden-hour alpenglow (amber sun grazing snow-capped 3,500 m peaks against violet-blue shadows)
	var cli := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		cli[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if not own_space:
		if not cli.has("time"):
			Game.time_of_day = 17.6
		if not cli.has("wet"):
			Game.wetness = 0.25

	super()
	if data.count == 0:
		return

	# Upgrade terrain material to our painterly Swiss Alpine snow-and-granite shader!
	mats.terrain.shader = load("res://src/worlds/alps/alps_terrain.gdshader")
	mats.terrain.set_shader_parameter("noise_tex", load(RouteMaterials.DIR + "textures/noise.png"))
	mats.terrain.set_shader_parameter("rock_n", load(RouteMaterials.DIR + "textures/rock_n.png"))
	mats.terrain.set_shader_parameter("ground_n", load(RouteMaterials.DIR + "textures/ground_n.png"))
	mats.terrain.set_shader_parameter("sea", 0.0)
	for k: String in data.meta.biome:
		var c: Array = data.meta.biome[k]
		mats.terrain.set_shader_parameter("c_" + k, Vector3(c[0], c[1], c[2]))

	# Extend far clip so distant 3,500 m snow-capped Galenstock & Dammastock peaks remain razor sharp!
	var cam := get_viewport().get_camera_3d()
	if cam:
		cam.far = 36000.0

	# Load & attach hand-modeled Furka Pass landmarks under `root` (moves automatically with origin shifts!)
	_build_landmarks()

func _build_landmarks() -> void:
	var path := data.dir + "landmarks.json"
	if not FileAccess.file_exists(path):
		return
	var lm: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	if lm.is_empty():
		return
	_window_mat = ShaderMaterial.new()
	_window_mat.shader = load("res://src/landmarks/alps/alps_window.gdshader")

	_landmarks_node = Node3D.new()
	_landmarks_node.name = "alps_landmarks"
	_landmarks_node.add_child(AlpineLakes.build(lm.get("lakes", [])))
	_landmarks_node.add_child(HotelBelvedere.build(lm.get("hero", {}), mats.concrete, _window_mat))
	_landmarks_node.add_child(SwissChalets.build(lm, mats.concrete, _window_mat))
	root.add_child(_landmarks_node)

## Worker-thread hook: dresses every road chunk with Swiss granite bollards, avalanche galleries, and stone-arch bridges.
func _road_done(k: RouteRoad.Chunk) -> void:
	_job(AlpsParts.dress.bind(data, k, mats), _alps_road_done, absi(k.id - station / RouteRoad.LEN) < 3)

func _alps_road_done(k: RouteRoad.Chunk) -> void:
	super._road_done(k)

## Authentic Swiss blue-and-white mountain pass signage instead of American neon boards.
func _sign(at: Transform3D, s: Dictionary) -> Node3D:
	if not s.get("swiss", false):
		return super(at, s)
	var n := Node3D.new()
	n.transform = at
	var text: String = s.text
	var sub: String = s.get("sub", "")
	var w := maxf(maxf(text.length() * 0.24, sub.length() * 0.14), 2.4) + 0.9
	var body := RouteMesh.new()
	var steel := Color(0.55, 0.58, 0.62, 0.55)
	var swiss_blue := Color(0.08, 0.24, 0.52, 0.65)
	var border_white := Color(0.92, 0.94, 0.97, 0.60)
	var x0 := -w - 0.5
	for x: float in [x0 + 0.4, -0.9]:
		body.post(Vector3(x, -1.2, 0.0), 4.0, Vector3(0.06, 0.0, 0.0), Vector3(0.0, 0.0, -0.06), steel)
	# White outer frame + crisp Swiss highway blue board
	body.post(Vector3(x0 + w * 0.5, 2.05, 0.0), 1.65, Vector3(w * 0.5 + 0.08, 0.0, 0.0), Vector3(0.0, 0.0, -0.06), border_white)
	body.post(Vector3(x0 + w * 0.5, 2.13, 0.0), 1.49, Vector3(w * 0.5, 0.0, 0.0), Vector3(0.0, 0.0, -0.08), swiss_blue)
	var mesh := ArrayMesh.new()
	body.add_to(mesh, mats.concrete)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.visibility_range_end = 650.0
	n.add_child(mi)
	for face in 2:
		for line in 2:
			var l := Label3D.new()
			l.text = text if line == 0 else sub
			l.font_size = 110 if line == 0 else 64
			l.pixel_size = 0.0042
			l.outline_size = 0
			l.modulate = Color(1.25, 1.28, 1.32) if line == 0 else Color(1.05, 1.12, 1.22)
			l.position = Vector3(x0 + w * 0.5, 3.12 if line == 0 else 2.52, 0.11 if face == 0 else -0.11)
			l.rotation.y = 0.0 if face == 0 else PI
			l.double_sided = false
			l.visibility_range_end = 450.0
			n.add_child(l)
	return n

## Keep lush alpine meadow grass in the valleys (Gletsch & Realp below 2,020 m) and keep snowfields crisp above treeline!
func _stream_grass(mx: float, mz: float, cap: int) -> void:
	if data.y(station) > 2020.0:
		for id: Vector3i in _grass.keys():
			if _grass[id] != null:
				_grass[id].queue_free()
				_grass.erase(id)
		return
	super(mx, mz, cap)

## Keep warm sodium gallery lamps brightly visible inside avalanche galleries even during golden hour / daylight!
func _update_lamps(mx: float, mz: float) -> void:
	var night := maxf(Game.night_amount(), 0.42)
	var found: Array = []
	var here := station / RouteRoad.LEN
	for c in range(here - 1, here + 2):
		var k: RouteRoad.Chunk = _chunks.get(c)
		if k:
			for i in k.lamps.size():
				var p := k.lamps[i].origin + Vector3(k.ox, 0, k.oz)
				found.append([Vector2(p.x - mx, p.z - mz).length(), p, k.lamp_colors[i]])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in _spots.size():
		var l := _spots[i]
		l.visible = i < found.size() and found[i][0] < 210.0
		if l.visible:
			l.position = found[i][1]
			l.light_color = found[i][2]
			l.light_energy = 10.5 * night * smoothstep(210.0, 150.0, found[i][0])
