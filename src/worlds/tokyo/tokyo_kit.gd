extends RefCounted
## Tokyo's own materials and props, on top of the shared CityKit. Build once on the main thread.
const DIR := "res://src/worlds/tokyo/shaders/"
const Kit := preload("res://src/worlds/real_city/city_kit.gd")
var mats := {}
var meshes := {}          ## prop kind -> Mesh
var ranges := {"pole": 330.0, "vend": 240.0, "lantern": 220.0, "jsignal": 330.0, "jtank": 430.0}

func _init(kit: Kit, data_dir: String) -> void:
	var cells: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(data_dir + "/signs.json"))
	var atlas: Texture2D = kit.mats.signs.get_shader_parameter("atlas") if kit.mats.signs is ShaderMaterial else null
	for n: String in {"xconc": "conc", "xsteel": "steel", "xpanel": "panel", "xtile": "tile", "xpaint": "paint", "xlight": "light", "xrail": "rail", "xarch": "arch", "tlight": "shopfront", "xsign": "sign"}:
		mats[n] = _mat({"xconc": "conc", "xsteel": "steel", "xpanel": "panel", "xtile": "tile", "xpaint": "paint", "xlight": "light", "xrail": "rail", "xarch": "arch", "tlight": "shopfront", "xsign": "sign"}[n])
	mats.xsign.set_shader_parameter("atlas", atlas)
	mats["tsign"] = mats.xsign
	mats["xroad"] = _road()
	mats["road"] = mats.xroad
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.035, 0.035, 0.04)
	dark.roughness = 0.6
	dark.cull_mode = BaseMaterial3D.CULL_DISABLED
	mats["tcable"] = dark
	mats["tprop"] = dark
	mats["lampdot"] = kit._glow(Color(1.0, 0.52, 0.17), 5.0, 0.0)
	var pm: Material = kit.lamp.surface_get_material(0)
	meshes = {"pole": _pole(kit, pm), "jsignal": _signal(kit, pm), "jtank": _tank(kit, pm), "vend": _vend(kit, atlas, cells), "lantern": _lantern(kit, atlas, cells)}

func _mat(n: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(DIR + n + ".gdshader")
	for t: String in ["noise", "asphalt"]:
		m.set_shader_parameter(t + "_tex", load("res://src/atmosphere/textures/%s.res" % t))
	return m

## The shared wet road with Japanese lines (white, single) and dry, lamp-lit tunnels (COLOR.b = 1). Follows the shared shader:
## a line that no longer matches is simply left as it is there.
func _road() -> Material:
	var base: ShaderMaterial = CityMaterials.road()
	var code: String = base.shader.code
	code = code.replace("#include \"common.gdshaderinc\"", "#include \"res://src/atmosphere/shaders/common.gdshaderinc\"\n#include \"res://src/worlds/tokyo/shaders/tk.gdshaderinc\"")
	code = code.replace("if (one_way) { yellow += el; } else { white += el; }", "white += el;")
	code = code.replace("yellow = line_aa(abs(bd) - 0.12, 0.055, fx);", "white = line_aa(bd, 0.065, fx) * step(3.75, hw) * (lanes > 2.5 ? 1.0 : pulse_aa(y, 10.0, 5.0, fy));")
	var at := code.find("void fragment() {")
	if at < 0:
		return base
	var head := code.substr(0, at)
	var body := code.substr(at).replace("rain_amount", "rain_here").replace("wetness", "wet_here")
	body = body.replace("void fragment() {", "void fragment() {\n\tfloat cover = clamp(COLOR.b, 0.0, 1.0);\n\tfloat wet_here = wetness * (1.0 - 0.8 * cover);\n\tfloat rain_here = rain_amount * (1.0 - cover);")
	var end := body.rfind("}")
	body = body.substr(0, end) + "\tAO = 1.0 - 0.92 * cover;\n\tEMISSION = col * tunnel_light(UV.y, 1.0) * 0.8 * cover;\n}\n"
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = head + body
	m.shader = sh
	for t: String in ["noise", "asphalt"]:
		m.set_shader_parameter(t + "_tex", base.get_shader_parameter(t + "_tex"))
	return m

# --- props: local -Z points at the road for poles, along the traffic for signals, into the wall for machines and lanterns
func _pole(kit: Kit, m: Material) -> ArrayMesh:
	var st := kit._st()
	var c := Color(0.27, 0.26, 0.24)
	var d := Color(0.13, 0.13, 0.13)
	Kit._prism(st, Vector3.ZERO, 0.17, 0.11, 9.6, 7, c)
	Kit._box(st, Vector3(0, 8.95, 0), Vector3(0.1, 0.1, 1.7), d)
	Kit._box(st, Vector3(0, 8.2, 0), Vector3(0.08, 0.08, 1.2), d)
	for z: float in [-0.7, 0.0, 0.7]:
		Kit._prism(st, Vector3(0, 9.0, z), 0.05, 0.05, 0.16, 5, Color(0.5, 0.5, 0.48))
	Kit._prism(st, Vector3(0.42, 7.05, 0), 0.24, 0.24, 0.85, 8, Color(0.33, 0.34, 0.33))    # transformer
	Kit._box(st, Vector3(-0.28, 6.3, 0), Vector3(0.24, 0.5, 0.3), Color(0.3, 0.3, 0.28))
	Kit._box(st, Vector3(0, 5.35, -0.55), Vector3(0.05, 0.05, 1.0), d)
	Kit._box(st, Vector3(0, 5.3, -1.0), Vector3(0.2, 0.09, 0.62), d)
	Kit._box(st, Vector3(0, 5.23, -1.0), Vector3(0.13, 0.06, 0.54), Color(1, 1, 1, 0))
	Kit._box(st, Vector3(0, 1.1, 0), Vector3(0.37, 1.5, 0.37), Color(0.42, 0.34, 0.03))         # yellow guard sleeve
	return kit._done(st, m)

func _signal(kit: Kit, m: Material) -> ArrayMesh:
	var st := kit._st()
	var pole := Color(0.34, 0.34, 0.33)
	Kit._prism(st, Vector3.ZERO, 0.12, 0.09, 6.0, 7, pole)
	Kit._box(st, Vector3(1.7, 5.75, 0), Vector3(3.4, 0.09, 0.09), pole)
	Kit._box(st, Vector3(2.9, 5.45, 0.05), Vector3(1.28, 0.44, 0.24), Color(0.36, 0.37, 0.36))
	for i in 3:                                                   # from the kerb: green, amber, red
		var x := 2.5 + 0.4 * i
		Kit._box(st, Vector3(x, 5.45, 0.19), Vector3(0.28, 0.28, 0.05), [Color(0.05, 1, 0.6, 0), Color(1, 0.55, 0.03, 0), Color(1, 0.05, 0.03, 0)][i], 3.0 - i)
		Kit._box(st, Vector3(x, 5.62, 0.27), Vector3(0.32, 0.03, 0.22), pole)
	return kit._done(st, m)

func _tank(kit: Kit, m: Material) -> ArrayMesh:
	var st := kit._st()
	var cream := Color(0.55, 0.53, 0.45)
	for p: Vector3 in [Vector3(1.2, 0, 0.8), Vector3(-1.2, 0, 0.8), Vector3(1.2, 0, -0.8), Vector3(-1.2, 0, -0.8)]:
		Kit._box(st, p + Vector3(0, 0.6, 0), Vector3(0.12, 1.2, 0.12), Color(0.2, 0.2, 0.2))
	Kit._box(st, Vector3(0, 2.2, 0), Vector3(3.0, 2.0, 2.0), cream)
	for x: float in [-1.0, 0.0, 1.0]:
		Kit._box(st, Vector3(x, 2.2, 0), Vector3(0.06, 2.06, 2.06), cream * 0.7)
	Kit._box(st, Vector3(0, 2.2, 0), Vector3(3.06, 0.06, 2.06), cream * 0.7)
	Kit._box(st, Vector3(2.9, 1.3, 0.3), Vector3(1.8, 2.6, 2.4), Color(0.30, 0.29, 0.27))          # stair head
	Kit._box(st, Vector3(-2.6, 0.55, -0.4), Vector3(1.3, 1.1, 0.7), Color(0.42, 0.42, 0.40))       # fans
	Kit._box(st, Vector3(-2.6, 0.55, 0.7), Vector3(1.3, 1.1, 0.7), Color(0.42, 0.42, 0.40))
	return kit._done(st, m)

func _prop_mat(atlas: Texture2D, cells: Dictionary, names: Array, sway: float, energy: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(DIR + "prop.gdshader")
	var c: Array[Vector4] = []
	for n: String in names:
		var r: Array = cells[n]
		c.append(Vector4(r[0], r[1], r[2], r[3]))
	m.set_shader_parameter("cells", c)
	m.set_shader_parameter("atlas", atlas)
	m.set_shader_parameter("sway", sway)
	m.set_shader_parameter("energy", energy)
	return m

func _vend(kit: Kit, atlas: Texture2D, cells: Dictionary) -> ArrayMesh:
	var st := kit._st()
	st.set_uv(Vector2.ZERO)               # the first vertex decides which arrays exist
	Kit._box(st, Vector3(0, 0.93, 0), Vector3(1.0, 1.84, 0.74), Color(0.42, 0.42, 0.43))
	_face(st, Vector3(-0.49, 0.03, 0.376), Vector3(0.98, 0, 0), Vector3(0, 1.8, 0), Vector3(0, 0, 1))
	return kit._done(st, _prop_mat(atlas, cells, ["vend0", "vend1", "vend2", "vend0"], 0.0, 3.6))

func _face(st: SurfaceTool, o: Vector3, u: Vector3, v: Vector3, n: Vector3) -> void:
	var p := [o, o + u, o + u + v, o + v]
	var t := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	for i: int in [0, 2, 1, 0, 3, 2]:
		st.set_normal(n)
		st.set_color(Color.WHITE)
		st.set_uv(t[i])
		st.set_uv2(Vector2(1, 0))
		st.add_vertex(p[i])

func _lantern(kit: Kit, atlas: Texture2D, cells: Dictionary) -> ArrayMesh:
	var st := kit._st()
	var rings := [[0.0, 0.13], [0.07, 0.21], [0.35, 0.24], [0.63, 0.21], [0.7, 0.13]]
	for i in 10:
		for k in 4:
			var a := TAU * i / 10.0
			var b := TAU * (i + 1) / 10.0
			var q := [Vector3(cos(a) * rings[k][1], rings[k][0], sin(a) * rings[k][1]), Vector3(cos(b) * rings[k][1], rings[k][0], sin(b) * rings[k][1]), Vector3(cos(b) * rings[k + 1][1], rings[k + 1][0], sin(b) * rings[k + 1][1]), Vector3(cos(a) * rings[k + 1][1], rings[k + 1][0], sin(a) * rings[k + 1][1])]
			var u := [Vector2(1.0 - i / 10.0, 1.0 - rings[k][0] / 0.7), Vector2(1.0 - (i + 1) / 10.0, 1.0 - rings[k][0] / 0.7), Vector2(1.0 - (i + 1) / 10.0, 1.0 - rings[k + 1][0] / 0.7), Vector2(1.0 - i / 10.0, 1.0 - rings[k + 1][0] / 0.7)]
			for j: int in [0, 1, 2, 0, 2, 3]:
				st.set_normal(Vector3(cos((a + b) / 2), 0, sin((a + b) / 2)))
				st.set_color(Color.WHITE)
				st.set_uv(u[j])
				st.set_uv2(Vector2(1, 0))
				st.add_vertex(q[j])
	return kit._done(st, _prop_mat(atlas, cells, ["lan0", "lan1", "lan2", "lan3"], 0.06, 2.6))
