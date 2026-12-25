extends RefCounted
## The view from the hills: the rest of the map as a baked aerial, the real mountains around the Valley, and its lights to the horizon.
const Pack := preload("res://src/worlds/real_city/city_pack.gd")
const DIR := "res://src/worlds/valley/shaders/"
var nodes: Array[MeshInstance3D] = []
var _mats: Array[ShaderMaterial] = []
var _clock := 0.0

func _init(world: Node3D, dir: String, mask: Texture2D) -> void:
	var d := Pack.new(dir + "/backdrop").read("all")
	var im := Image.new()
	im.load_png_from_buffer(FileAccess.get_file_as_bytes(dir + "/backdrop_map.dat"))
	im.generate_mipmaps()
	var tex := ImageTexture.create_from_image(im)
	for k: String in ["in", "out"]:
		var m := _mat("far")
		m.set_shader_parameter("inner", 1.0 if k == "in" else 0.0)
		m.set_shader_parameter("aerial", tex)
		m.set_shader_parameter("loaded", mask)
		m.set_shader_parameter("grid", Vector4(-13 * 256.0, -11 * 256.0, 26 * 256.0, 22 * 256.0))
		m.set_shader_parameter("noise_tex", load(CityMaterials.TEXTURES + "noise.res"))
		_node(world, Pack.mesh(d, [k], {k: m}))
	var p: PackedFloat32Array = d.pts.to_float32_array()
	var v := PackedVector3Array()
	var u := PackedVector2Array()
	v.resize(p.size() / 4)
	u.resize(v.size())
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for i in v.size():
		v[i] = Vector3(p[i * 4], p[i * 4 + 1], p[i * 4 + 2])
		u[i] = Vector2(p[i * 4 + 3], rng.randf())
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_TEX_UV] = u
	var pm := ArrayMesh.new()
	pm.add_surface_from_arrays(Mesh.PRIMITIVE_POINTS, a)
	pm.surface_set_material(0, _mat("lights"))
	_node(world, pm)

func _mat(file: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(DIR + file + ".gdshader")
	_mats.append(m)
	return m

func _node(world: Node3D, mesh: Mesh) -> void:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.custom_aabb = AABB(Vector3(-40000, -500, -40000), Vector3(80000, 6000, 80000))
	n.position = Vector3(-Game.origin_x, 0, -Game.origin_z)
	n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	world.add_child(n)
	nodes.append(n)

func step(dt: float, atmosphere: Node) -> void:
	nodes[2].visible = Game.night_amount() > 0.01
	for m in _mats:
		m.set_shader_parameter("origin", Vector2(Game.origin_x, Game.origin_z))
	_clock -= dt
	if _clock > 0.0:
		return
	_clock = 0.2
	if atmosphere:
		var e: Environment = atmosphere.env
		var h: Vector3 = atmosphere.haze_color if "haze_color" in atmosphere else Vector3(e.fog_light_color.r, e.fog_light_color.g, e.fog_light_color.b) * e.fog_light_energy
		for m in _mats:
			m.set_shader_parameter("haze", h)
			m.set_shader_parameter("fog", e.fog_density)
