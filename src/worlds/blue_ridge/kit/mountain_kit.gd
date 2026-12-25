class_name MountainKit extends RefCounted
## Scenery kit for mountain roads: seasons, layered haze, forest, far ridges. Any RouteWorld can use it.
## Usage: var kit := MountainKit.new(folder_with_far_data); kit.adopt_terrain(mats.terrain); then every frame
## kit.update(dt, atmosphere_node). See forest.gd (MountainForest) and ridges() for the two things to add to the scene.

const DIR := "res://src/worlds/blue_ridge/"
const SEASONS := {"summer": 0.0, "early": 0.55, "autumn": 1.0, "late": 1.5, "bare": 2.0}

var season := 1.0:                    ## 0 summer .. 1 peak autumn .. 2 bare. Change it at any time.
	set(v):
		season = clampf(v, 0.0, 2.0)
		_set_all("season", season)
		Plants.set_season(season, 1.0 / 1500.0, 1000.0)
var fir_line := 1640.0                ## Spruce and fir above this height, metres.
var valley_fog := 1.0                 ## Scales the dawn fog.
var tree: ShaderMaterial              ## Near trees, shrubs, ferns.
var card: ShaderMaterial              ## Mid-distance trees.
var ridge: ShaderMaterial             ## Far terrain.
var firefly: ShaderMaterial
var terrain: ShaderMaterial
var materials: Array[ShaderMaterial] = []
var far := {}                         ## far.json
var floor_h: Image
var _tick := 0.0
var _fog_now := 0.0

func _init(folder := "") -> void:
	Plants.prepare("aerial")
	Plants.set_parameter("aerial", "mist_noise", load(DIR + "textures/noise.png"))
	tree = make("tree")
	tree.set_shader_parameter("atlas", load(DIR + "textures/foliage.png"))
	card = make("card")
	if ResourceLoader.exists(DIR + "textures/cards.png"):
		card.set_shader_parameter("cards", load(DIR + "textures/cards.png"))
	ridge = make("ridges")
	firefly = make("firefly")
	if folder != "" and FileAccess.file_exists(folder.path_join("far.json")):
		_load_far(folder)
	season = season

## A material from this folder's shaders that follows the season and the haze.
func make(file: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(DIR + "kit/%s.gdshader" % file)
	return follow(m)

func follow(m: ShaderMaterial) -> ShaderMaterial:
	materials.append(m)
	m.set_shader_parameter("mist_noise", load(DIR + "textures/noise.png"))
	m.set_shader_parameter("season", season)
	return m

## Turn the route engine's terrain material into mountain ground.
func adopt_terrain(m: ShaderMaterial) -> void:
	m.shader = load(DIR + "kit/terrain.gdshader")
	m.set_shader_parameter("canopy", load(DIR + "textures/canopy.png"))
	m.set_shader_parameter("rock_n", load("res://src/worlds/route/textures/rock_n.png"))
	m.set_shader_parameter("ground_n", load("res://src/worlds/route/textures/ground_n.png"))
	m.set_shader_parameter("fir_line", fir_line)
	terrain = follow(m)
	if not far.is_empty():
		m.set_shader_parameter("floor_map", ridge.get_shader_parameter("floor_map"))

func _load_far(folder: String) -> void:
	far = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("far.json")))
	var f := FileAccess.open(folder.path_join("far.bin"), FileAccess.READ)
	var w := int(far.w)
	var h := int(far.h)
	var heights := Image.create_from_data(w, h, false, Image.FORMAT_RH, f.get_buffer(int(far.bytes)).decompress(w * h * 2, FileAccess.COMPRESSION_DEFLATE))
	var fw := int(far.floor_w)
	var fh := int(far.floor_h)
	floor_h = Image.create_from_data(fw, fh, false, Image.FORMAT_RH, f.get_buffer(int(far.floor_bytes)).decompress(fw * fh * 2, FileAccess.COMPRESSION_DEFLATE))
	ridge.set_shader_parameter("heights", ImageTexture.create_from_image(heights))
	ridge.set_shader_parameter("fir_line", fir_line)
	_set_all("floor_map", ImageTexture.create_from_image(floor_h))

func _set_all(p: String, v: Variant) -> void:
	for m in materials:
		m.set_shader_parameter(p, v)
	Plants.set_parameter("aerial", p, v)

## Valley floor height (smoothed over a few kilometres) at a map position.
func floor_at(mx: float, mz: float) -> float:
	if floor_h == null:
		return 0.0
	var s: float = far.cell * 8.0
	return floor_h.get_pixel(clampi(int((mx - far.x0) / s), 0, floor_h.get_width() - 1), clampi(int((mz - far.z0) / s), 0, floor_h.get_height() - 1)).r

## Call every frame. cam is the camera's scene position, atmosphere the node with "env" and "sun".
func update(dt: float, focus: Vector2, cam: Vector3, atmosphere: Node) -> void:
	for m: ShaderMaterial in [tree, card, ridge]:
		m.set_shader_parameter("focus", focus)
	_tick -= dt
	if _tick > 0.0:
		return
	_tick = 0.1
	_set_all("a_wrap", Vector2(fposmod(Game.origin_x, 8192.0), fposmod(Game.origin_z, 8192.0)))
	if not far.is_empty():
		var c := Vector2(far.x0 - Game.origin_x, far.z0 - Game.origin_z)
		_set_all("a_rect", Vector4(c.x, c.y, 1.0 / (far.floor_w * far.cell * 8.0), 1.0 / (far.floor_h * far.cell * 8.0)))
		ridge.set_shader_parameter("h_rect", Vector4(c.x, c.y, 1.0 / (far.w * far.cell), 1.0 / (far.h * far.cell)))
	var haze := Vector3(0.5, 0.65, 0.86)
	var sun_c := Vector3.ZERO
	var sun_d := Vector3.UP
	if atmosphere:
		if "haze_color" in atmosphere:
			haze = atmosphere.haze_color
		elif "env" in atmosphere:
			var fc: Color = atmosphere.env.fog_light_color
			haze = Vector3(fc.r, fc.g, fc.b)
		if "sun" in atmosphere:
			var s: DirectionalLight3D = atmosphere.sun
			sun_d = s.global_basis.z
			sun_c = Vector3(s.light_color.r, s.light_color.g, s.light_color.b) * s.light_energy * 0.32 if s.visible else Vector3.ZERO
	var t := Game.time_of_day
	var night := Game.night_amount()
	var grey := haze.dot(Vector3(0.25, 0.6, 0.15))
	_set_all("a_far", haze.lerp(Vector3(0.62, 0.78, 1.02) * grey, 0.45) * lerpf(0.9, 0.8, night))
	# The famous blue: tree-breathed haze scatters short wavelengths first.
	_set_all("a_near", (Vector3(0.34, 0.60, 1.12) * grey * 0.62).lerp(haze * Vector3(0.45, 0.5, 0.8), 0.2))
	_set_all("a_sun", sun_c)
	_set_all("a_sun_dir", sun_d)
	_set_all("a_density", lerpf(0.000118, 0.00007, night) + 0.00025 * Game.rain)
	# Dawn fog pools from about 4:00, is deepest near 6:30 and lifts by 10:00. A little returns at dusk.
	var fog := maxf(smoothstep(3.0, 5.6, t) * (1.0 - smoothstep(7.8, 10.2, t)), 0.35 * smoothstep(20.0, 23.0, t) + 0.35 * (1.0 - smoothstep(0.0, 4.0, t)))
	fog = clampf(fog * valley_fog + Game.rain * 0.5, 0.0, 1.0)
	var depth := lerpf(150.0, 260.0, smoothstep(6.0, 9.0, t))
	# Down in the valley itself the fog thins, so the road stays readable.
	var over := cam.y - floor_at(cam.x + Game.origin_x, cam.z + Game.origin_z) - depth * 0.5
	_fog_now = fog * lerpf(0.25, 1.0, smoothstep(-40.0, 90.0, over))
	_set_all("a_fog", Vector4(_fog_now, depth, 70.0, fposmod(Time.get_ticks_msec() * 0.001, 90000.0)))
	_set_all("a_fog_col", haze.lerp(Vector3.ONE * grey, 0.4) * lerpf(1.12, 0.7, night) + sun_c * 0.12)

## The far terrain: three nested grids around the car, from 7 km to 98 km. Call place_ridges() as the car moves.
func ridges() -> Node3D:
	var root := Node3D.new()
	root.name = "ridges"
	for r: Array in [[128.0, 7168.0, 16384.0], [256.0, 16384.0, 40960.0], [512.0, 40960.0, 98304.0]]:
		_ring(root, r[0], r[1], r[2])
	place_ridges(root, Vector2.ZERO)
	return root

func place_ridges(root: Node3D, scene: Vector2) -> void:
	var x := roundf((scene.x + Game.origin_x) / 512.0) * 512.0 - Game.origin_x
	var z := roundf((scene.y + Game.origin_z) / 512.0) * 512.0 - Game.origin_z
	root.position = Vector3(x, 0, z)

func _ring(root: Node3D, cell: float, inner: float, outer: float) -> void:
	# Eight blocks round the square, each its own mesh so the camera culls most of them. One cell of overlap hides the seams.
	var o := outer
	var i := inner - cell * 2.0
	for r: Rect2 in [Rect2(-o, -o, o, o - i), Rect2(0, -o, o, o - i), Rect2(-o, i, o, o - i), Rect2(0, i, o, o - i),
			Rect2(-o, -i, o - i, i), Rect2(-o, 0, o - i, i), Rect2(i, -i, o - i, i), Rect2(i, 0, o - i, i)]:
		var nx := roundi(r.size.x / cell)
		var nz := roundi(r.size.y / cell)
		var v := PackedVector3Array()
		var ii := PackedInt32Array()
		v.resize((nx + 1) * (nz + 1))
		ii.resize(nx * nz * 6)
		var a := 0
		for b in nz + 1:
			for c in nx + 1:
				v[a] = Vector3(r.position.x + c * cell, 0, r.position.y + b * cell)
				a += 1
		a = 0
		for b in nz:
			for c in nx:
				var k := b * (nx + 1) + c
				ii[a] = k; ii[a + 1] = k + 1; ii[a + 2] = k + nx + 2
				ii[a + 3] = k; ii[a + 4] = k + nx + 2; ii[a + 5] = k + nx + 1
				a += 6
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_INDEX] = ii
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(0, ridge)
		mesh.custom_aabb = AABB(Vector3(r.position.x, -1500, r.position.y), Vector3(r.size.x, 4000, r.size.y))
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		root.add_child(mi)
